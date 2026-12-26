"""The editing pages (tools/main_editor.py) work on the data the game uses: the same
files, the game's numbers in their previews, and their writers change nothing
but what was edited. No game files needed."""
import base64
import json
import os
import re
import shutil
import sys
import tempfile
import time
import unittest
import unittest.mock
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO / "tools"))

import kept_pictures  # noqa: E402
import page_server  # noqa: E402
import previews  # noqa: E402
import range_preview  # noqa: E402


def game_code() -> str:
    return "\n".join(p.read_text(encoding="utf-8") for folder in ("scripts", "ui")
                     for p in (REPO / folder).rglob("*.gd"))


class SameFilesAsTheGame(unittest.TestCase):
    def test_every_file_an_editor_writes_is_one_the_game_reads(self):
        import main_editor as editors
        import grail_page
        import mage_guild_page
        import siege_shooters_page
        import text_pages
        import town_page
        import abilities_page
        import options_page
        import hero_creature_pages
        import ultimate_notes_page
        import odds_page
        written = {odds_page.CLASSES, ultimate_notes_page.MAP_OBJECTS, hero_creature_pages.CREATURES, hero_creature_pages.HEROES, options_page.DATA, town_page.DATA, grail_page.ULTIMATE, text_pages.SPELLS, text_pages.SKILLS, siege_shooters_page.SIEGE,
                   mage_guild_page.DATA, abilities_page.DATA, REPO / "data" / "tavern.json", REPO / "data" / "ui_texts.json",
                   REPO / "data" / "progression.json", REPO / "data" / "balance.json", REPO / "data" / "feel.json"}
        self.assertEqual({t.name for t in editors.TOOLS} >= {"town", "buildings", "spells", "grail", "shooters"}, True)
        code = game_code()
        for path in written:
            self.assertEqual(path.parent, REPO / "data", path)
            self.assertIn(f'"res://data/{path.name}"', code, f"the game doesn't read {path.name}")
        # The Texts tab writes any data file with texts in it.
        for found in text_pages.texts_state()["files"]:
            self.assertIn(f'"res://data/{found["file"]}"', code, found["file"])

    def test_every_editor_is_a_tab_of_the_main_page(self):
        import importlib
        import main_editor as editors
        listed = {id(tool) for tool in editors.TOOLS}
        names = {tool.name for tool in editors.TOOLS}
        for file in sorted((REPO / "tools").glob("*.py")):
            text = file.read_text(encoding="utf-8")
            if "Tool(" not in text and "_tool(" not in text or file.stem in ("page_server", "main_editor"):
                continue
            module = importlib.import_module(file.stem)
            for value in vars(module).values():
                if isinstance(value, page_server.Tool):
                    self.assertIn(id(value), listed, f"{file.name}: {value.name} isn't a tab of tools/main_editor.py")
            if hasattr(module, "tool"):
                self.assertIn(module.tool().name, names, f"{file.name}: tool() isn't a tab of tools/main_editor.py")
        self.assertEqual(len(names), len(editors.TOOLS), "two tabs share a name")
        self.assertTrue(all(tool.group for tool in editors.TOOLS), "every tab is in a group")

    def test_every_tab_can_load_its_data(self):
        """A tab reads the game's scripts and data as they are now. Assets is left
        out: it reads the whole install, and has tests of its own."""
        import json
        import main_editor as editors
        for tool in editors.TOOLS:
            if tool.state and tool.name != "assets" and not tool.problem():
                with self.subTest(tool.name):
                    json.dumps(tool.state())

    def test_the_play_record_is_where_the_game_writes_it(self):
        import assets_page
        project = (REPO / "project.godot").read_text(encoding="utf-8")
        self.assertEqual(assets_page.LOG.parent, assets_page.user_folder(project))
        plain = 'config/name="Game"\n'
        self.assertEqual(assets_page.user_folder(plain).parts[-3:], ("Godot", "app_userdata", "Game"))
        custom = plain + 'config/use_custom_user_dir=true\nconfig/custom_user_dir_name="Game Preview"\n'
        self.assertEqual(assets_page.user_folder(custom).name, "Game Preview")
        self.assertEqual(assets_page.user_folder(plain + "config/use_custom_user_dir=true\n").name, "Game")
        code = (REPO / "scripts" / "asset_use.gd").read_text(encoding="utf-8")
        self.assertIn(f'const PATH := "user://{assets_page.LOG.name}"', code)


class TheGamesNumbers(unittest.TestCase):
    def test_gold_a_day_is_scaled_as_the_game_scales_it(self):
        # The game's own test of GoldRewards names the values it ends up with.
        test = (REPO / "test" / "unit" / "test_gold_rewards.gd").read_text(encoding="utf-8")
        expected = re.findall(r'TownRules\.building\("(\w+)", "(\w+)"\)\["gold_per_day"\]\), (\d+)\)', test)
        self.assertTrue(expected, "test_gold_rewards.gd no longer names gold_per_day values")
        scale = page_server.gold_scale("buildings.json", "towns.*.buildings.*.gold_per_day")
        towns = {t["id"]: t for t in page_server.read(REPO / "data" / "buildings.json")["towns"]}
        for town, building, value in expected:
            entry = next(b for b in towns[town]["buildings"] if b["id"] == building)
            self.assertEqual(page_server.game_gold(entry["gold_per_day"], scale), int(value), f"{town} {building}")

    def test_spell_casting_draws_with_the_games_sizes(self):
        import spell_casting_page
        extra = spell_casting_page._extra()
        self.assertEqual(extra["orbit_reach"], page_server.read(page_server.BALANCE)["spell_orbit_reach"])
        self.assertIn(f"RAY_WIDTH := {extra['ray_width']}", game_code(), "RAY_WIDTH not read from effect.gd")
        for key in ("projectile_gap", "hero_ring_width"):
            self.assertIn(key, extra["feel"], f"feel.json spells.{key}, which the drawing uses")

    def test_mana_cost_mult_is_the_one_the_game_reads(self):
        code = (REPO / "scripts" / "spells" / "spell_manager.gd").read_text(encoding="utf-8")
        self.assertRegex(code, r'cached_field\(BALANCE_PATH, "mana"\)')
        self.assertIn('mana.get("cost_mult", 1.0)', code)
        balance = page_server.read(REPO / "data" / "balance.json")
        self.assertEqual(page_server.mana_cost_mult(), float(balance["mana"].get("cost_mult", 1.0)))


class WindowTexts(unittest.TestCase):
    def test_every_sentence_is_found_and_patterns_are_kept(self):
        import ui_texts_page
        found = ui_texts_page.scan()
        self.assertIn("Return to the Town", found)
        self.assertGreater(len(found), 300)
        self.assertFalse(any(text.startswith(("town/", "ui/", "res://")) for text in found), "ids aren't texts")
        self.assertEqual(ui_texts_page.placeholders("Bought so far: +%d. {Gold}"), ["%d"])
        self.assertEqual(ui_texts_page.words_problem("Earns your kingdom {%d Gold each Day}.", "Gives %d {Gold} a Day."), "",
                         "gold words may be added, moved or taken away")
        self.assertTrue(ui_texts_page.words_problem("Not enough Gold", "Not enough {Gold"), "a { needs its }")
        self.assertTrue(ui_texts_page.words_problem("Not enough Gold", "{Not {enough}} Gold"), "no gold inside gold")
        self.assertTrue(ui_texts_page.words_problem("Page %d of %d", "Page {%d}"), "the holes stay")
        self.assertTrue(ui_texts_page.words_problem("%s: %d%% less", "%d%% less: %s"), "in their order")
        self.assertTrue(ui_texts_page.words_problem("%d%% more", "%d%% (100% more)"), "a lone % breaks a pattern")
        self.assertEqual(ui_texts_page.words_problem("a point counts 60% for damage", "a point counts 60% as damage"), "")

    def test_a_rewrite_must_keep_its_holes(self):
        import ui_texts_page
        stamp = page_server.file_stamp(ui_texts_page.DATA)
        errors = ui_texts_page.save({"stamp": stamp, "texts": {"Bought so far: +%d.": "Owned."}})
        self.assertTrue(errors and "%d" in errors[0])
        self.assertEqual(page_server.file_stamp(ui_texts_page.DATA), stamp, "nothing written")

    def test_a_save_keeps_the_rewordings_the_tab_cannot_send(self):
        import ui_texts_page
        import windows_page
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "ui_texts.json"
            shutil.copy(ui_texts_page.DATA, path)
            data = page_server.read(path)
            data["texts"] = {"Forge": "Smithy", "Return to the Town": "Go home", "Words long gone": "Dead words"}
            page_server.write(path, data)
            with unittest.mock.patch.object(ui_texts_page, "DATA", path), unittest.mock.patch.object(windows_page, "TEXTS", path):
                stamp = page_server.file_stamp(path)
                self.assertEqual(ui_texts_page.save({"stamp": stamp, "texts": {"Not enough Gold": "Too poor"}}), [])
                self.assertEqual(page_server.read(path)["texts"],
                                 {"Forge": "Smithy", "Not enough Gold": "Too poor", "Words long gone": "Dead words"})
                # The Windows tab may still take one away.
                stamps = {"texts": page_server.file_stamp(path)}
                self.assertEqual(windows_page.save({"stamps": stamps, "texts": {"Words long gone": ""}}), [])
                self.assertEqual(list(page_server.read(path)["texts"]), ["Forge", "Not enough Gold"])

    def test_a_drawn_preview_is_kept_until_what_it_shows_changes(self):
        drawn = []

        def draw(what, kind, entry, changes):
            drawn.append(changes)
            return {"card_1.png": b"picture"}

        def ask(changes):
            code = base64.urlsafe_b64encode(json.dumps(changes).encode()).decode().rstrip("=")
            return previews.file(f"preview/cards/spell/fireball/{code}/index.json")

        with tempfile.TemporaryDirectory() as folder, unittest.mock.patch.object(kept_pictures, "FOLDER", Path(folder)), \
                unittest.mock.patch.object(previews, "_draw", draw):
            first = ask({"entry": {"id": "fireball"}})
            self.assertEqual(json.loads(first[0]), ["card_1.png"])
            self.assertEqual(ask({"entry": {"id": "fireball"}}), first)
            self.assertEqual(len(drawn), 1, "shown again without the game")
            ask({"entry": {"id": "fireball", "name": "Other"}})
            self.assertEqual(len(drawn), 2, "a changed entry is drawn")
            with unittest.mock.patch.object(previews, "_source", lambda *_: "changed"):
                ask({"entry": {"id": "fireball"}})
            self.assertEqual(len(drawn), 3, "so is one whose data or code changed")

    def test_a_film_is_kept_through_changes_it_cannot_show(self):
        entry = {"id": "fireball", "behavior": "burst"}
        real_stamp, real_plain = kept_pictures._code_stamp, kept_pictures.plain

        def source(what="effect", code="", data=None, entry=entry):
            """The fingerprint with a changed file of code, or a changed part of a data file."""
            def changed(path):
                return "changed" if code and path.as_posix().endswith(code) else real_stamp(path)

            def plain(path):
                return {**real_plain(path), data[1]: "changed"} if data and path.name == data[0] else real_plain(path)
            with unittest.mock.patch.object(kept_pictures, "_code_stamp", changed), \
                    unittest.mock.patch.object(kept_pictures, "plain", plain):
                return previews._source(what, "spell", {"entry": entry})

        film, card = source(), source("cards")
        for code in ("ui/market_window.gd", "scripts/siege/siege_castle.gd", "scripts/update_check.gd", "behaviors/chain.gd"):
            self.assertEqual(source(code=code), film, code)
        for code in ("scripts/creature.gd", "scripts/hero.gd", "ui/ui_kit.gd", "behaviors/burst.gd", "spell_effect.tscn", previews.SCRIPT):
            self.assertNotEqual(source(code=code), film, code)
        self.assertEqual(source(data=("balance.json", "targets")), film)
        ours = {"id": "bless", "behavior": "effect", "effect": {"base": {"target": "allies"}}}
        for change in ({"code": "allies/ally.gd"}, {"data": ("balance.json", "allies")}):
            self.assertEqual(source(**change), film, "Fireball's film has none of the Hero's creatures")
            self.assertNotEqual(source(**change, entry=ours), source(entry=ours), "Bless's has")
        self.assertNotEqual(source(data=("balance.json", "spell_damage")), film)
        self.assertNotEqual(source("cards", code="ui/info_cards.gd"), card, "a card shows the windows' code")

    def test_what_a_film_leaves_out_is_there(self):
        names = [path.relative_to(page_server.REPO).as_posix() for folder in kept_pictures.CODE
                 for path in (page_server.REPO / folder).rglob("*") if path.suffix in kept_pictures.CODE_TYPES]
        for part in previews.NOT_FILMED + previews.FILMED + previews.ALLIES:
            self.assertTrue(any(name.startswith(part) for name in names), part)
        for file, parts in previews.NOT_FILMED_DATA.items():
            self.assertEqual(set(parts) - set(page_server.read(page_server.REPO / "data" / file)), set(), file)
        art = {"jobs": [{"type": "image", "id": "ui/x"}, {"type": "frames", "items": [{"id": "spell/a"}, {"id": "ui/b"}]},
                        {"type": "frames", "items": [{"id": "ui/c"}]}, {"type": "animations", "id_prefix": "creature/"}]}
        self.assertEqual(previews.filmed_art(art), [{"type": "frames", "items": [{"id": "spell/a"}]}, art["jobs"][3]])

    def test_comments_and_dates_change_no_picture(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "a.gd"
            path.write_text("# One.\nvar a := 1\n", encoding="utf-8")
            first = kept_pictures._code_stamp(path)
            path.write_text("# Another comment.\n\nvar a := 1\n", encoding="utf-8")
            os.utime(path, (1, 1))
            self.assertEqual(kept_pictures._code_stamp(path), first)
            path.write_text("# One.\nvar a := 2\n", encoding="utf-8")
            os.utime(path, (2, 2))
            self.assertNotEqual(kept_pictures._code_stamp(path), first)

    def test_a_creatures_range_is_drawn_once_and_only_by_its_address(self):
        drawn = []

        def draw(entry, changes):
            drawn.append(entry)
            return {"range.png": b"picture", "stats.json": b"{}"}

        with tempfile.TemporaryDirectory() as folder, unittest.mock.patch.object(kept_pictures, "FOLDER", Path(folder)), \
                unittest.mock.patch.object(range_preview, "_draw", draw):
            self.assertEqual(range_preview.file("range/black_dragon//range.png"), (b"picture", "image/png"))
            self.assertEqual(json.loads(range_preview.file("range/black_dragon//index.json")[0]), ["range.png", "stats.json"])
            self.assertEqual(drawn, ["black_dragon"], "drawn once, then kept")
            for wrong in ("range/../x//range.png", "range/black_dragon//other.png", "range/black_dragon/%%/range.png"):
                self.assertIsNone(range_preview.file(wrong), wrong)

    def test_a_tab_keeps_its_last_used_pictures_and_draws_again_when_asked(self):
        with tempfile.TemporaryDirectory() as folder, unittest.mock.patch.object(kept_pictures, "FOLDER", Path(folder)):
            shelf = kept_pictures.Shelf("test", 2)
            self.assertIsNone(shelf.get(["a"], dict), "nothing drawn, nothing kept")
            shelf.get(["a"], lambda: {"shot.png": b"old"})
            self.assertEqual((shelf.get(["a"], dict) / "shot.png").read_bytes(), b"old")
            self.assertEqual((shelf.get(["a"], dict, again=True) / "shot.png").read_bytes(), b"old", "a failure loses nothing")
            again = shelf.get(["a"], lambda: {"shot.png": b"new"}, again=True)
            self.assertEqual((again / "shot.png").read_bytes(), b"new")
            for age, address in ((30, "a"), (20, "b")):
                kept = shelf.get([address], lambda: {"shot.png": b"x"})
                os.utime(kept, (time.time() - age,) * 2)
            shelf.get(["c"], lambda: {"shot.png": b"x"})
            self.assertFalse(again.is_dir(), "the longest unused went")
            self.assertEqual(len(list((Path(folder) / "test").iterdir())), 2)

    def test_a_saved_place_keeps_the_new_game_picture(self):
        """What the page sends stands in for the file, so a Save draws nothing new."""
        import new_game_page
        drawn = []

        def draw(layout):
            drawn.append(layout)
            return {"shot.png": b"picture"}

        layout = {**new_game_page.read(new_game_page.FEEL)["new_game"], "goal_box_change": 3}
        real = kept_pictures.data_files
        with tempfile.TemporaryDirectory() as folder, unittest.mock.patch.object(kept_pictures, "FOLDER", Path(folder)), \
                unittest.mock.patch.object(new_game_page, "_draw", draw):
            new_game_page.shot(layout)

            def saved(*but):
                data = real(*but)
                data["feel.json"]["new_game"] = layout
                return data

            with unittest.mock.patch.object(kept_pictures, "data_files", saved):
                new_game_page.shot(layout)
            self.assertEqual(len(drawn), 1)
            new_game_page.shot({**layout, "goal_box_change": 4})
            self.assertEqual(len(drawn), 2)

    def test_previews_use_the_games_own_words(self):
        """Every sentence a preview looks up with T() is one the game's code has,
        so a rewrite in the Window texts tab reaches the game and the previews alike."""
        import re
        import ui_texts_page
        found = ui_texts_page.scan()
        pages = list((REPO / "tools" / "editor_common").glob("*.html")) + [REPO / "tools" / "mage_guild_page.py"]
        looked_up = set()
        for page in pages:
            for quote, text in re.findall(r"""\bT\((['"])((?:(?!\1)[^\\]|\\.)*)\1\)""", page.read_text(encoding="utf-8")):
                looked_up.add(text.replace("\\'", "'"))
        self.assertGreater(len(looked_up), 10)
        missing = sorted(text for text in looked_up if text not in found)
        self.assertEqual(missing, [], "previews look up words the game doesn't have")

    def test_the_game_reads_the_file_the_tab_writes(self):
        import ui_texts_page
        code = (REPO / "scripts" / "ui_text.gd").read_text(encoding="utf-8")
        self.assertIn(f'const PATH := "res://data/{ui_texts_page.DATA.name}"', code)


class WritersChangeOnlyWhatWasEdited(unittest.TestCase):
    def setUp(self):
        self.folder = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.folder)

    def copy(self, name: str) -> Path:
        target = self.folder / name
        shutil.copy(REPO / "data" / name, target)
        return target

    def test_numbers_and_words_change_in_place(self):
        path = self.copy("siege.json")
        before = path.read_bytes()
        posts = ["towns", "tower", "garrison", "towers", "posts"]
        old = json.loads(before)["towns"]["tower"]["garrison"]["towers"]["posts"][0]["stand"][0]
        errors = page_server.write_values(path, [{"path": posts + [0, "stand", 0], "value": old + 3}])
        self.assertEqual(errors, [])
        after = path.read_bytes()
        self.assertEqual(len(after), len(before) + len(str(old + 3)) - len(str(old)))
        self.assertEqual(json.loads(after)["towns"]["tower"]["garrison"]["towers"]["posts"][0]["stand"][0], old + 3)
        changed = [i for i, (a, b) in enumerate(zip(before, after)) if a != b]
        self.assertLessEqual(changed[-1] - changed[0], 3, "only the number's own bytes")
        # A number can't become words, and words only go where words were.
        self.assertTrue(page_server.write_values(path, [{"path": posts + [0, "stand", 0], "value": "x"}]))
        self.assertTrue(page_server.write_strings(path, [{"path": posts + [0, "cut"], "value": 5}]))

    def test_changes_keep_the_rest_of_the_file(self):
        path = self.copy("spells.json")
        before = path.read_bytes()
        data = json.loads(before)
        data["spells"][0]["mana_cost"] += 1
        data["spells"][0]["a_new_field"] = 1
        data["spells"].append(dict(data["spells"][1], id="a_new_spell"))
        self.assertEqual(page_server.write_changes(path, data), [])
        after = path.read_bytes()
        self.assertEqual(json.loads(after), data)
        # Every line of the file is still there but the edited spell's changed ones.
        old_lines = before.decode("utf-8").splitlines()
        new_lines = set(after.decode("utf-8").splitlines())
        gone = [line for line in old_lines if line not in new_lines]
        self.assertLessEqual(len(gone), 3, gone)
        self.assertEqual(page_server.write_changes(path, json.loads(after)), [])
        self.assertEqual(path.read_bytes(), after, "nothing changed, nothing written")

    def test_one_changed_number_changes_one_line(self):
        for name, path_to in (("balance.json", ("difficulties", "impossible", "heads")),
                              ("map_objects.json", ("rules", "bank", "show"))):
            path = self.copy(name)
            before = path.read_bytes().decode("utf-8").splitlines()
            data = json.loads("\n".join(before))
            place = data
            for key in path_to[:-1]:
                place = place[key]
            place[path_to[-1]] += 1
            self.assertEqual(page_server.write_changes(path, data), [])
            after = path.read_bytes().decode("utf-8").splitlines()
            self.assertEqual(len(before), len(after), name)
            self.assertEqual(sum(a != b for a, b in zip(before, after)), 1, name)

    def test_a_deleted_spell_leaves_the_others_numbers(self):
        path = self.copy("spells.json")
        before = path.read_bytes().decode("utf-8").splitlines()
        # As the browser sends it: 1.0 comes back as 1.
        data = json.loads("\n".join(before), parse_float=lambda s: int(float(s)) if float(s).is_integer() else float(s))
        del data["spells"][3]
        self.assertEqual(page_server.write_changes(path, data), [])
        after = path.read_bytes().decode("utf-8").splitlines()
        self.assertEqual([line for line in after if line not in set(before)], [])

    def test_a_file_written_back_unchanged_keeps_its_bytes(self):
        for name in ("buildings.json", "tavern.json", "ultimate.json", "options.json"):
            path = self.copy(name)
            before = path.read_bytes()
            page_server.write(path, json.loads(before))
            self.assertEqual(path.read_bytes(), before, name)
        for name in ("spells.json", "skills.json", "abilities.json", "siege.json", "balance.json"):
            path = self.copy(name)
            before = path.read_bytes()
            page_server.write_changes(path, json.loads(before))
            self.assertEqual(path.read_bytes(), before, name)


class SavesOfSeveralFiles(unittest.TestCase):
    """A save that one file refuses leaves every file as it was."""

    def setUp(self):
        self.folder = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.folder)
        shutil.copytree(REPO / "data", self.folder / "data")
        self.data = self.folder / "data"

    def files(self) -> dict:
        return {path.name: path.read_bytes() for path in self.data.glob("*.json")}

    def test_texts(self):
        import text_pages
        buildings = json.loads((self.data / "buildings.json").read_text(encoding="utf-8"))
        path = next(each["path"] for each in page_server.texts(buildings))

        def body(mana_text: str) -> dict:
            return {"files": {
                "buildings.json": {"stamp": page_server.file_stamp(self.data / "buildings.json"),
                                   "changes": [{"path": path, "value": "Other words."}]},
                "mage_guild.json": {"stamp": page_server.file_stamp(self.data / "mage_guild.json"),
                                    "changes": [{"path": ["texts", "mana_text"], "value": mana_text}]}}}

        before = self.files()
        with unittest.mock.patch.object(text_pages, "DATA", self.data):
            self.assertTrue(text_pages._save_files(body("Lost its hole.")))
            self.assertEqual(self.files(), before, "nothing written")
            self.assertEqual(text_pages._save_files(body("Gives %s more.")), [])
        changed = sorted(name for name, content in self.files().items() if content != before[name])
        self.assertEqual(changed, ["buildings.json", "mage_guild.json"])

    def test_windows(self):
        import ui_texts_page
        import windows_page
        size = {"file": "feel.json", "path": ["grail_puzzle", "seer_size", 0]}
        was = windows_page._value(page_server.read(self.data / "feel.json"), size["path"])

        def body(value: int) -> dict:
            return {"stamps": {"texts": page_server.file_stamp(self.data / "ui_texts.json")},
                    "texts": {"Not enough Gold": "Too poor"}, "data": [{**size, "value": value, "was": was}]}

        before = self.files()
        with unittest.mock.patch.multiple(windows_page, DATA=self.data, TEXTS=self.data / "ui_texts.json"), \
                unittest.mock.patch.object(ui_texts_page, "DATA", self.data / "ui_texts.json"):
            self.assertTrue(windows_page.save(body(5)))
            self.assertEqual(self.files(), before, "nothing written")
            self.assertEqual(windows_page.save(body(was + 1)), [])
        changed = sorted(name for name, content in self.files().items() if content != before[name])
        self.assertEqual(changed, ["feel.json", "ui_texts.json"])

    def test_words_never_go_to_a_neighbour(self):
        import windows_page
        skills = page_server.read(self.data / "skills.json")
        path = ["skills", 1, "level_descriptions", 0]
        change = {"file": "skills.json", "path": path, "was": windows_page._value(skills, path), "value": "New words."}
        with unittest.mock.patch.object(windows_page, "DATA", self.data):
            del skills["skills"][0]
            page_server.write_changes(self.data / "skills.json", skills)
            before = self.files()
            errors = windows_page.save({"data": [change]})
            self.assertTrue(errors and "changed on disk" in errors[0], errors)
            self.assertEqual(self.files(), before, "nothing written")
            # Another entry's change doesn't stand in the way.
            path[1] = 0
            self.assertEqual(windows_page.save({"data": [change]}), [])
        self.assertEqual(windows_page._value(page_server.read(self.data / "skills.json"), path), "New words.")


class OptionsTab(unittest.TestCase):
    """The Options tab knows the game's settings and refuses what the game can't read."""

    def test_defaults_are_the_games(self):
        import options_page
        known = options_page.defaults()
        self.assertEqual((known["max_fps"], known["scaling"], known["sound"]), (0, "sharp", False))
        self.assertEqual(options_page.problems(options_page.read(options_page.DATA)), [])

    def test_mistakes_are_refused(self):
        import copy
        import options_page
        data = options_page.read(options_page.DATA)
        broken = copy.deepcopy(data)
        broken["tabs"][0]["rows"].append({"setting": "no_such_setting"})
        broken["settings"]["scaling"]["kind"] = "switch"
        broken["settings"]["rivers"]["value"] = "yes"
        found = " ".join(options_page.problems(broken))
        for words in ("no_such_setting", "scaling: a switch", "rivers: the value"):
            self.assertIn(words, found)
        moved = copy.deepcopy(data)
        moved["tabs"][0]["rows"] = [r for r in moved["tabs"][0]["rows"] if r.get("setting") != "pause_on_focus_loss"]
        self.assertIn("pause_on_focus_loss is on no tab", " ".join(options_page.problems(moved)))
        moved["settings"]["pause_on_focus_loss"]["state"] = "deleted"
        self.assertEqual(options_page.problems(moved), [])
        moved["settings"]["rivers"]["debug_only"] = True
        self.assertEqual(options_page.problems(moved), [])
        moved["settings"]["debug_options"]["debug_only"] = True
        self.assertIn("Debug can't be shown only with Debug on", " ".join(options_page.problems(moved)))


class AbilitiesTab(unittest.TestCase):
    """Both versions of the creatures' abilities (tools/abilities_page.py)."""

    def test_the_files_abilities_pass(self):
        import abilities_page
        self.assertEqual(abilities_page.problems(abilities_page.read(abilities_page.DATA)), [])

    def test_mistakes_are_refused_on_both_sides(self):
        import abilities_page
        for side, owners in abilities_page.SIDES.items():
            data = abilities_page.read(abilities_page.DATA)
            data[owners]["pikeman"] = ["no_such_ability"]
            data[owners]["no_such_creature"] = []
            data[side]["curse"]["kind"] = "resistance"
            data[side]["curse"].pop("chance")
            data[side]["jousting"]["immune"] = ["no_such_creature"]
            self.assertEqual(len(abilities_page.problems(data)), 4, side)

    def test_the_page_fills_texts_with_the_games_words(self):
        import re
        game = (REPO / "scripts" / "ability_text.gd").read_text(encoding="utf-8")
        page = (REPO / "tools" / "editor_common" / "ability_text.js").read_text(encoding="utf-8")
        targets = re.findall(r'^\t("\w+": ".+"),$', game, re.M)
        self.assertEqual(len(targets), 3)
        for target in targets:
            self.assertIn(target, page)


# The page's scripts in Node, with just enough of a browser: a file {text, stamp} behind
# data and save, and a page that keeps the whole of it (whole) or its changes only.
UNDO_SCRIPT = r"""
const fs = require('fs'), vm = require('vm');
const node = () => ({style: {setProperty() {}}, classList: {add() {}, toggle() {}}, dataset: {}, append() {}, replaceChildren(...kids) { this.kids = kids; },
  focus() {}, querySelector: () => null, querySelectorAll: () => []});
const run = async whole => {
  const nodes = {}, file = {text: 'a', stamp: 1}, out = [];
  let moved = false;
  const answer = value => ({ok: true, json: async () => JSON.parse(JSON.stringify(value)), clone() { return this; }});
  const w = {console, setTimeout, setInterval() {}, addEventListener() {}, confirm: () => true, getComputedStyle: () => ({}),
    location: {pathname: '/odd/', hash: ''}, localStorage: {getItem: () => null, setItem() {}, removeItem() {}},
    Response: function (text) { return answer(JSON.parse(text)); },
    document: {body: Object.assign(node(), {inert: false}), head: node(), documentElement: node(), readyState: 'loading', activeElement: null,
      createElement: node, addEventListener() {}, querySelectorAll: () => [], getElementById: id => (nodes[id] ??= node())},
    fetch: async (url, options) => {
      if (url === 'data') return answer(file);
      if (url !== 'save') return answer({});
      const sent = JSON.parse(options.body);
      if (sent.stamp !== file.stamp) return answer({errors: ['changed on disk']});
      file.text = sent.text; file.stamp++;
      return answer(moved ? {errors: [], moved} : {errors: []});
    }};
  w.window = w.parent = w;
  vm.createContext(w);
  for (const name of ['panels.js', 'page.js']) vm.runInContext(fs.readFileSync(process.argv[1] + '/' + name, 'utf8'), w);
  vm.runInContext(whole
    ? `let D = null; const type = text => { D.text = text; Page.dirty(); }; const shown = () => D.text;
       const load = async () => { D = await (await fetch('data')).json(); Page.clean(); };
       Page.init({tool: 'odd', load, body: () => ({stamp: D.stamp, text: D.text})});`
    : `let D = null, change = {}; const type = text => { change = {text}; Page.dirty(); }; const shown = () => change.text ?? D.text;
       const load = async () => { D = await (await fetch('data')).json(); change = {}; Page.clean(); };
       Page.init({tool: 'odd', load, body: () => ({stamp: D.stamp, text: shown()}), snap: () => ({change}),
         stamps: () => ({stamp: D.stamp}), put: value => { change = value.change; }});`, w);
  const rest = () => new Promise(done => setTimeout(done, 5));
  const js = code => vm.runInContext(code, w);
  const type = async text => { js(`type(${JSON.stringify(text)})`); await rest(); };
  const press = async id => { nodes[id].disabled = false; await nodes[id].onclick(); await rest(); };
  const step = async way => { js(`Undo.${way}()`); await rest(); };
  // What the page shows, what the file holds, and whether the Save was refused.
  const save = async () => { await press('save'); const note = nodes.notes.kids?.[0]?.textContent || ''; out.push([js('shown()'), file.text, note.startsWith('Not saved: this step') ? 'old step' : note.startsWith('Saved') ? 'saved' : note]); };
  await rest();
  await type('b'); await save();
  await step('undo'); await type('c'); await save();      // only this page wrote: older steps still save
  await type('d');
  file.text = 'other'; file.stamp += 10;                  // changed elsewhere
  await save();
  await press('revert'); await step('undo'); await save();  // back at d: to look at only
  await type('d2'); await save();                         // nor what is typed on it
  await press('revert'); await type('e'); await save();
  moved = true;                                           // another of its files was changed meanwhile
  await type('f'); await save();
  await step('undo'); if (js('shown()') === 'other') await step('undo');
  await type('g'); await save();
  return out;
};
(async () => console.log(JSON.stringify([await run(true), await run(false)])))();
"""


# The Windows tab's own page in Node, over a server that keeps one place, the code's
# rewritten words and one data text. Prints what the files hold after each Save.
WINDOWS_UNDO_SCRIPT = r"""
const fs = require('fs'), vm = require('vm');
const nothing = new Proxy(function () {}, {get: (_, name) => name === Symbol.toPrimitive ? () => '' : nothing, set: () => true, apply: () => nothing});
const node = () => ({style: {setProperty() {}}, classList: {add() {}, toggle() {}}, dataset: {}, options: [], value: '', append() {}, addEventListener() {},
  replaceChildren(...kids) { this.kids = kids; if (kids[0] && kids[0].textContent && 'value' in kids[0]) this.options = kids; },
  focus() {}, blur() {}, setAttribute() {}, getContext: () => nothing, querySelector: () => null, querySelectorAll: () => []});
const nodes = {}, out = [];
const file = {place: 10, texts: {}, words: 'Old words'};
const answer = value => ({ok: true, json: async () => JSON.parse(JSON.stringify(value))});
const w = {console, setTimeout, clearTimeout, setInterval() {}, addEventListener() {}, confirm: () => true, getComputedStyle: () => ({}),
  URLSearchParams, Image: function () {}, btoa: () => '', unescape: x => x, Choice: {buttons() {}}, Response: function (text) { return answer(JSON.parse(text)); },
  location: {pathname: '/windows/', hash: ''}, localStorage: {getItem: () => null, setItem() {}, removeItem() {}},
  document: {body: Object.assign(node(), {inert: false}), head: node(), documentElement: node(), readyState: 'loading', activeElement: null,
    createElement: node, addEventListener() {}, querySelectorAll: () => [], getElementById: id => (nodes[id] ??= node())},
  fetch: async (url, options) => {
    if (url === 'data') return answer({windows: [{id: 'forge', name: 'Forge', places: {exit: {x: file.place, y: 0}}}],
      texts: file.texts, extras: {}, stamps: {layouts: file.place, texts: JSON.stringify(file.texts), extras: 0}});
    if (url !== 'save') return answer({});
    const sent = JSON.parse(options.body);
    for (const d of sent.data) if (file.words !== d.was && file.words !== d.value) return answer({errors: ['changed on disk']});
    for (const p of sent.places) file.place = p.value;
    for (const [code, words] of Object.entries(sent.texts)) { if (words) file.texts[code] = words; else delete file.texts[code]; }
    for (const d of sent.data) file.words = d.value;
    return answer({errors: []});
  }};
w.window = w.parent = w;
vm.createContext(w);
const common = process.argv[1] + '/';
for (const name of ['panels.js', 'page.js']) vm.runInContext(fs.readFileSync(common + name, 'utf8'), w);
const html = fs.readFileSync(common + 'windows_page.html', 'utf8');
const pieces = [...html.matchAll(/<script>([\s\S]*?)<\/script>/g)].map(m => m[1]);
vm.runInContext(pieces[pieces.length - 1], w);
const rest = () => new Promise(done => setTimeout(done, 5));
const js = code => vm.runInContext(code, w);
const step = async way => { js(`Undo.${way}()`); await rest(); };
const save = async () => { nodes.save.disabled = false; await nodes.save.onclick(); await rest(); out.push([file.place, file.texts.Forge ?? 'Forge', file.words]); };
// Types into the box of the code's word, and into that of the data text, as the game's picture names them.
const type = async (box, text) => { js(`{ const box = ${box}[1]; box.value = ${JSON.stringify(text)}; box.oninput(); }`); await rest(); };
const code = `codeField('Forge')`, data = `dataField(said.words[0].data[0])`;
(async () => {
  await rest();
  js(`said = {size: [1, 1], heard: [], words: [{text: '', code: '', data: [{file: 'buildings.json', path: ['a'], text: 'Old words'}]}]}`);
  js(`places().exit.x = 20; touched()`); await rest();
  await type(code, 'Smithy');
  await type(data, 'New words');
  await save();
  await step('undo'); await save();
  await step('undo'); await save();
  await step('undo'); await save();
  await step('redo'); await step('redo'); await step('redo'); await save();
  await type(data, 'Newer words'); await save();
  await step('undo'); await save();
  console.log(JSON.stringify(out));
  process.exit(0);
})();
"""


# The Texts or Sounds tab's own page in Node, over a server that keeps one text and
# one sound. Prints what the file holds after each Save.
PLAIN_UNDO_SCRIPT = r"""
const fs = require('fs'), vm = require('vm');
const boxes = [], nodes = {}, out = [];
const node = () => ({style: {setProperty() {}}, classList: {add() {}, toggle() {}}, dataset: {}, options: [], value: '', textContent: '',
  lastChild: {replaceWith() {}}, append() {}, addEventListener() {}, replaceChildren() {}, focus() {}, blur() {}, setAttribute() {},
  querySelector: () => null, querySelectorAll: () => []});
const tab = process.argv[2], file = {words: 'A.wav'};
const answer = value => ({ok: true, json: async () => JSON.parse(JSON.stringify(value))});
const w = {console, setTimeout, clearTimeout, setInterval() {}, addEventListener() {}, confirm: () => true, getComputedStyle: () => ({}),
  requestAnimationFrame() {}, URLSearchParams, Audio: function () { return node(); }, Choice: {buttons() {}}, Flags: {load: async () => {}},
  location: {pathname: '/' + tab + '/', hash: ''}, localStorage: {getItem: () => null, setItem() {}, removeItem() {}},
  document: {body: Object.assign(node(), {inert: false}), head: node(), documentElement: node(), readyState: 'loading', activeElement: null,
    createElement: name => { const n = node(); if (name === 'textarea') boxes.push(n); return n; },
    addEventListener() {}, querySelectorAll: () => [], getElementById: id => (nodes[id] ??= node())},
  fetch: async (url, options) => {
    if (url === 'data') return answer(tab === 'texts'
      ? {files: [{file: 'a.json', texts: [{path: ['a'], label: 'A', value: file.words}]}], stamps: {'a.json': file.words}}
      : {ids: {'sfx/a': {kind: 'sound', name: file.words}}, events: [], stamp: file.words});
    if (url !== 'save') return answer({});
    const sent = JSON.parse(options.body);
    if (tab === 'texts') for (const f of Object.values(sent.files)) for (const c of f.changes) file.words = c.value;
    else file.words = sent.changes['sfx/a'] ?? file.words;
    return answer({errors: []});
  }};
w.window = w.parent = w;
vm.createContext(w);
const common = process.argv[1] + '/';
for (const name of ['panels.js', 'page.js']) vm.runInContext(fs.readFileSync(common + name, 'utf8'), w);
const pieces = [...fs.readFileSync(common + tab + '_page.html', 'utf8').matchAll(/<script>([\s\S]*?)<\/script>/g)].map(m => m[1]);
vm.runInContext(pieces[pieces.length - 1], w);
const js = code => vm.runInContext(code, w);
if (tab === 'sounds') js('list = show = picker = files = starred = modeButtons = () => {}');
const rest = () => new Promise(done => setTimeout(done, 5));
const step = async way => { js(`Undo.${way}()`); await rest(); };
const save = async () => { nodes.save.disabled = false; await nodes.save.onclick(); await rest(); out.push(file.words); };
const change = async text => {
  if (tab === 'texts') { const box = boxes[boxes.length - 1]; box.value = text; box.oninput(); }
  else js(`picking = 'sfx/a'; choose('${text}')`);
  await rest();
};
(async () => {
  await rest();
  await change('B.wav'); await save();
  await step('undo'); await save();
  await step('redo'); await save();
  await change('C.wav'); await save();
  await step('undo'); await step('undo'); await save();
  console.log(JSON.stringify(out));
  process.exit(0);
})();
"""


class UndoPastASave(unittest.TestCase):
    @unittest.skipUnless(shutil.which("node"), "needs node")
    def test_texts_and_sounds_put_the_old_one_back(self):
        import subprocess
        for tab in ("texts", "sounds"):
            answer = subprocess.run(["node", "-e", PLAIN_UNDO_SCRIPT, str(page_server.COMMON), tab], capture_output=True, text=True, timeout=30)
            self.assertTrue(answer.stdout, answer.stderr)
            self.assertEqual(json.loads(answer.stdout), ["B.wav", "A.wav", "B.wav", "C.wav", "A.wav"], tab)

    @unittest.skipUnless(shutil.which("node"), "needs node")
    def test_windows_puts_the_words_back_in_the_files(self):
        import subprocess
        answer = subprocess.run(["node", "-e", WINDOWS_UNDO_SCRIPT, str(page_server.COMMON)], capture_output=True, text=True, timeout=30)
        self.assertTrue(answer.stdout, answer.stderr)
        self.assertEqual(json.loads(answer.stdout), [
            [20, "Smithy", "New words"], [20, "Smithy", "Old words"], [20, "Forge", "Old words"], [10, "Forge", "Old words"],
            [20, "Smithy", "New words"], [20, "Smithy", "Newer words"], [20, "Smithy", "New words"]])


class UndoAfterAForeignChange(unittest.TestCase):
    """Undo (editor_common/panels.js) shows a step from before a file was changed elsewhere,
    and Save (page.js) refuses it."""

    @unittest.skipUnless(shutil.which("node"), "needs node")
    def test_an_older_step_is_shown_but_not_saved(self):
        import subprocess
        answer = subprocess.run(["node", "-e", UNDO_SCRIPT, str(page_server.COMMON)], capture_output=True, text=True, timeout=30)
        self.assertTrue(answer.stdout, answer.stderr)
        for steps in json.loads(answer.stdout):
            self.assertEqual(steps, [
                ["b", "b", "saved"], ["c", "c", "saved"], ["d", "other", "changed on disk"], ["d", "other", "old step"],
                ["d2", "other", "old step"], ["e", "e", "saved"], ["f", "f", "saved"], ["g", "f", "old step"]])

    def test_every_page_tells_the_files_states(self):
        for page in sorted(page_server.COMMON.glob("*.html")) + [page_server.COMMON / name for name in ("entries.js", "assets_controls.js")]:
            code = page.read_text(encoding="utf-8")
            snap = re.search(r"\bsnap: .*", code)
            if snap:
                self.assertTrue(re.search(r"stamps?\b", snap.group(0)) or re.search(r"\bstamps: ", code), page.name)

    def test_windows_tells_a_changed_extra_row(self):
        import windows_page
        folder = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, folder)
        shutil.copytree(REPO / "data", folder / "data")
        with unittest.mock.patch.object(windows_page, "DATA", folder / "data"):
            before = windows_page.state()["stamps"]
            row = next(row for rows in windows_page.EXTRAS.values() for row in rows)
            path = folder / "data" / row["file"]
            data = page_server.read(path)
            windows_page._value(data, row["path"])[0] += 1
            page_server.write(path, data)
            after = windows_page.TOOL.stamps()["stamps"]
        self.assertEqual([key for key in before if before[key] != after[key]], ["extras"])


class Server(unittest.TestCase):
    """The editors' server (tools/page_server.py)."""

    @unittest.skipUnless(os.name == "nt", "only Windows lets two servers share a port")
    def test_a_second_server_cannot_share_the_port(self):
        first = page_server.EditorServer(("127.0.0.1", 0), None)
        try:
            with self.assertRaises(OSError):
                page_server.EditorServer(first.server_address, None).server_close()
        finally:
            first.server_close()

    def test_pictures_are_kept_and_a_broken_tab_says_why(self):
        import contextlib
        import http.client
        import io
        import sys
        import threading
        import page_server

        def broken() -> dict:
            sys.exit("the file is gone")

        servers = []
        real = page_server.EditorServer

        def made(*args):
            servers.append(real(("127.0.0.1", 0), args[1]))
            return servers[-1]

        page_server.EditorServer = made
        tool = page_server.Tool("odd", "Odd", lambda: "", broken, lambda body: [], lambda path: (b"picture", "image/png"),
                                posts={"flags": lambda body: ["no"]}, stamps=lambda: {"stamps": {"a": 1, "b": 2}})
        try:
            with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
                thread = threading.Thread(target=page_server.serve, args=([tool], 0, False), daemon=True)
                thread.start()
                while not servers:
                    thread.join(0.01)
                line = http.client.HTTPConnection("127.0.0.1", servers[0].server_address[1], timeout=10)

                def ask(method: str, path: str, headers: dict) -> tuple:
                    line.request(method, path, b"{}" if method == "POST" else None, headers)
                    answer = line.getresponse()
                    return answer.status, answer.read(), answer.getheader("ETag")

                code, body, tag = ask("GET", "/odd/a.png", {})
                self.assertEqual((code, body), (200, b"picture"))
                self.assertEqual(ask("GET", "/odd/a.png", {"If-None-Match": tag})[:2], (304, b""))
                code, body, _ = ask("GET", "/odd/data", {})
                self.assertEqual(code, 500)
                self.assertIn(b"the file is gone", body)
                self.assertEqual(ask("POST", "/odd/save", {})[0], 403)
                self.assertEqual(ask("POST", "/odd/save", {"X-Tool": "odd"})[:2], (200, b'{"errors": []}'))
                # A Save based on another state of any of its files says so.
                for based, reply in (({"stamps": {"a": 1, "b": 2}}, b'{"errors": []}'),
                                     ({"stamps": {"a": 1, "b": 1}}, b'{"errors": [], "moved": true}')):
                    line.request("POST", "/odd/save", json.dumps({"based": based}), {"X-Tool": "odd"})
                    self.assertEqual(line.getresponse().read(), reply)
                self.assertEqual(ask("POST", "/odd/flags", {"X-Tool": "odd"})[:2], (200, b'{"errors": ["no"]}'))
                self.assertEqual(ask("POST", "/odd/flags", {})[0], 403)
                # Another site's name that leads to this computer.
                port = servers[0].server_address[1]
                for host, code in ((f"localhost:{port}", 200), (f"evil.example:{port}", 403)):
                    self.assertEqual(ask("GET", "/odd/a.png", {"Host": host})[0], code, host)
                    self.assertEqual(ask("POST", "/odd/save", {"Host": host, "X-Tool": "odd"})[0], code, host)
                line.close()
                servers[0].shutdown()
                thread.join(10)
        finally:
            page_server.EditorServer = real
            for server in servers:
                server.server_close()


class DifficultyTab(unittest.TestCase):
    """The Difficulty tab's page gets every number it works with."""

    def test_the_page_is_sent_what_it_reads(self):
        import difficulty_page
        state = difficulty_page.state()
        page = (page_server.COMMON / "difficulty_page.html").read_text(encoding="utf-8")
        for block in ("enemies", "spawner"):
            read = set(re.findall(rf"\bD\.{block}\.(\w+)", page))
            self.assertGreater(len(read), 3, block)
            self.assertEqual(sorted(read - set(state[block])), [], f"the page reads {block} keys it isn't sent")
        self.assertTrue(all("speed" in creature for creature in state["creatures"]))
        self.assertIn("hero_speed", state)


class MageGuildTab(unittest.TestCase):
    """The Mage Guild tab takes the file as it is."""

    def test_the_files_researches_pass(self):
        import mage_guild_page
        given = page_server.read(mage_guild_page.DATA)
        # The pictures come from an install: they aren't what is tested.
        with tempfile.TemporaryDirectory() as folder:
            for research in given["researches"]:
                icon = Path(folder) / (research["icon"] + ".png")
                icon.parent.mkdir(parents=True, exist_ok=True)
                icon.write_bytes(b"")
            with unittest.mock.patch.object(mage_guild_page, "ART", Path(folder)):
                errors, researches = mage_guild_page.check(given["tiers"], given["researches"])
        self.assertEqual(errors, [])
        self.assertEqual([list(r.items()) for r in researches], [list(r.items()) for r in given["researches"]])
        self.assertNotIn("unlock", mage_guild_page.effects(), "not something a research gives")


class HeroesTab(unittest.TestCase):
    """The Heroes tab refuses the specialties the game's data check refuses."""

    def test_the_files_heroes_pass(self):
        import hero_creature_pages
        self.assertEqual(hero_creature_pages._hero_errors(page_server.read(hero_creature_pages.HEROES)["heroes"]), [])

    def test_mistakes_are_refused(self):
        import copy
        import hero_creature_pages
        heroes = page_server.read(hero_creature_pages.HEROES)["heroes"]
        stamp = page_server.file_stamp(hero_creature_pages.HEROES)
        wrong = {"creature": {"creature": "pikeman"}, "skill": {"skill": "nonesuch", "per_level": 0.05},
                 "spell": {"spell": "fireball"}, "stat": {"stat": "gold_per_day", "value": 5, "per_level": 0.1,
                                                          "name": "Gold", "icon": "ui/resource/gold"}}
        for kind, specialty in wrong.items():
            changed = copy.deepcopy(heroes)
            hero = next(h for h in changed if h["town"] != "castle")
            hero["specialty"] = specialty
            errors = hero_creature_pages.HEROES_TOOL.save({"stamp": stamp, "entries": changed})
            self.assertTrue(errors, kind)
        self.assertEqual(page_server.file_stamp(hero_creature_pages.HEROES), stamp, "nothing written")


class AssetBrowser(unittest.TestCase):
    """The Assets tab lists an animation once and reads the install's files' facts."""

    def test_an_animations_still_is_part_of_it(self):
        import assets_page
        items = [{"id": "creature/imp", "kind": "animation", "status": "maybe", "files": ["creature/imp/meta.json"],
                  "bytes": 10, "from": ["cimp.def"], "where": []},
                 {"id": "creature/imp", "kind": "picture", "status": "played", "seen": "2026-12-03",
                  "files": ["creature/imp.png"], "bytes": 5, "from": ["cimp.def"], "where": []},
                 {"id": "spell/haste", "kind": "picture", "status": "unused", "files": ["spell/haste.png"],
                  "bytes": 3, "from": [], "where": []}]
        kept = assets_page._fold_stills(items)
        self.assertEqual([i["id"] for i in kept], ["creature/imp", "spell/haste"])
        self.assertEqual(kept[0]["kind"], "animation")
        self.assertEqual(kept[0]["status"], "played", "the better status of its files")
        self.assertEqual(kept[0]["files"], ["creature/imp.png", "creature/imp/meta.json"])
        self.assertEqual(kept[0]["bytes"], 15)

    def test_a_still_only_the_bot_saw_says_so(self):
        import assets_page
        items = [{"id": "creature/imp", "kind": "animation", "status": "unused", "id_from": "", "files": [], "bytes": 0, "from": []},
                 {"id": "creature/imp", "kind": "picture", "status": "played", "seen": "2026-12-03", "seen_by": "bot",
                  "id_from": "creature/", "files": [], "bytes": 0, "from": []}]
        kept = assets_page._fold_stills(items)[0]
        self.assertEqual((kept["seen"], kept.get("seen_by"), kept["id_from"]), ("2026-12-03", "bot", "creature/"))

    def test_facts_from_the_start_of_install_files(self):
        import struct
        import assets_page
        with tempfile.TemporaryDirectory() as folder:
            folder = Path(folder)
            header = struct.pack("<IIII", 0x42, 96, 64, 2) + bytes(768)
            group = lambda number, frames: struct.pack("<IIII", number, frames, 0, 0) + bytes(17 * frames)
            (folder / "cfake.def").write_bytes(header + group(0, 6) + group(2, 0))
            (folder / "fake.pcx").write_bytes(struct.pack("<III", 12, 40, 30))
            rate = 22050 * 2
            (folder / "fake.wav").write_bytes(b"RIFF" + bytes(24) + struct.pack("<I", rate) + bytes(12) + bytes(rate * 2))
            source = assets_page.Loose(folder, list(folder.iterdir()))
            facts = assets_page._facts(source, None, "cfake.def", "def")
            self.assertEqual((facts["w"], facts["h"], facts["frames"], facts["def_type"]), (96, 64, 6, "creature"))
            self.assertEqual(facts["groups"], {"0": 6}, "empty groups are left out")
            self.assertEqual(assets_page._facts(source, None, "fake.pcx", "pcx"), {"w": 40, "h": 30})
            self.assertEqual(assets_page._facts(source, None, "fake.wav", "wav"), {"seconds": 2.0})

    def test_every_term_is_named_once_and_its_code_names_exist(self):
        import terminology
        groups = terminology.terms()
        names = [term["name"] for group in groups for term in group["terms"]]
        self.assertGreater(len(names), 10)
        self.assertEqual(len(names), len(set(names)))
        # Each has the part that takes its picture, and no part is left over.
        script = (REPO / terminology.SCRIPT).read_text(encoding="utf-8")
        ids = {term["id"] for group in groups for term in group["terms"]}
        self.assertEqual(ids, set(re.findall(r'"(\w+)"', re.search(r"const PARTS := \[(.*?)\]", script, re.S)[1])))
        for term_id in ids:
            self.assertIn(f"func _{term_id}(", script)
        known = game_code() + "\n".join(p.read_text(encoding="utf-8") + p.name for p in (REPO / "data").glob("*.json"))
        for group in groups:
            for term in group["terms"]:
                for code in term["code"]:
                    self.assertIn(code.split(".")[-1], known, f"{term['name']}: nothing is called {code}")

    def test_terms_that_could_not_be_drawn_again_say_so(self):
        import terminology
        drawn = [{"blue.png": b"old"}, {}, {"blue.png": b"new"}]
        with tempfile.TemporaryDirectory() as folder, unittest.mock.patch.object(kept_pictures, "FOLDER", Path(folder)), \
                unittest.mock.patch.object(terminology, "_draw", lambda: drawn.pop(0)):
            said = [terminology.file("terms/" + name)[0] for name in ("draw", "again", "draw", "again")]
        self.assertEqual(said, [b"true", b"false", b"true", b"true"])
        self.assertEqual(drawn, [])

    def test_unused_content_tells_held_back_and_enemy_only_apart(self):
        import unused_content as unused
        spell = {"id": "fire", "name": "Fire", "school": "fire", "status": "enabled"}
        shown = unused._spells([spell, {**spell, "id": "held", "not_offered": True}, {**spell, "id": "todo", "status": "unbuilt"}])
        self.assertEqual([(i["id"], i["tags"]) for i in shown], [("held", ["held back"]), ("todo", ["not built"])])
        creature = {"name": "", "level": 1, "upgraded": False, "att": 1, "def": 1, "dmg_min": 1, "dmg_max": 1, "hp": 1}
        rows = [{**creature, "id": cid, "town": town} for cid, town in
                (("medusa", "dungeon"), ("griffin", "castle"), ("gold_golem", "neutral"), ("titan", "tower"))]
        abilities = {"creatures": {"titan": ["x"]}, "enemy_abilities": {"gaze": {"name": "Stone gaze"}},
                     "enemy_creatures": {"medusa": ["gaze"], "gold_golem": ["gaze"]}}
        self.assertEqual({i["id"]: i["tags"] for i in unused._creatures(rows, abilities)},
                         {"medusa": ["ability only as an enemy"], "griffin": ["ability not built"], "gold_golem": ["never an ally"]})
        towns = {"towns": [{"id": "nowhere", "buildings": [], "decorations": [], "unused": [
            {"id": "pond", "name": "Pond", "cost": {"gold": 5}, "description": "{One} gem."}, {"id": "shipyard", "name": "Shipyard"}]}]}
        pond, shipyard = unused._buildings(towns, [], {})
        self.assertEqual((pond["tags"], shipyard["tags"]), (["held back"], ["can't be built"]))
        self.assertIn(["What it does", "One gem."], pond["facts"])

    def test_switches_turn_entries_off_and_back_on(self):
        import content_switches as switches
        with tempfile.TemporaryDirectory() as folder:
            copies = {}
            for path in (switches.SPELLS, switches.ARTIFACTS, switches.ABILITIES):
                copies[path] = Path(folder) / path.name
                copies[path].write_bytes(path.read_bytes())
            groups = {g: (copies[p], where, key) for g, (p, where, key) in switches.GROUPS.items()}
            was = {path: path.read_bytes() for path in copies.values()}
            stamp = {path.name: page_server.file_stamp(path) for path in copies.values()}
            keys = ["spells/fireball", "artifacts/centaurs_axe", "ally_abilities/breath", "enemy_abilities/breath"]
            with unittest.mock.patch.object(switches, "GROUPS", groups):
                self.assertEqual(switches.save({"on": {k: False for k in keys}, "stamp": stamp}), [])
                for key in keys:
                    group, item_id = key.split("/")
                    path, where, switch = groups[group]
                    self.assertIs(switches._entries(page_server.read(path), where)[item_id][switch], True, key)
                self.assertTrue(switches.save({"on": {keys[0]: True}, "stamp": stamp}), "the file changed since")
                stamp = {path.name: page_server.file_stamp(path) for path in copies.values()}
                self.assertEqual(switches.save({"on": {k: True for k in keys}, "stamp": stamp}), [])
                self.assertEqual({path: path.read_bytes() for path in copies.values()}, was, "back as it was, to the byte")
                stamp = {path.name: page_server.file_stamp(path) for path in copies.values()}
                self.assertTrue(switches.save({"on": {"spells/earthquake": True}, "stamp": stamp}), "not built: no switch")

    def test_rework_tags_round_trip(self):
        import rework_tags as tags
        with tempfile.TemporaryDirectory() as folder, \
                unittest.mock.patch.object(tags, "TAGS_FILE", Path(folder) / "REWORK-TAGS.md"):
            self.assertEqual(tags.read_tags(), {})
            changes = {"spells/fireball": [[], ["rebalance", "rework"]], "specialties/sandro": [[], ["rework"]]}
            self.assertEqual(tags.problems(changes), [])
            tags.write(changes, {"spells/fireball": "Fireball", "specialties/sandro": "Sandro: Sorcery, +5% a level"})
            self.assertEqual(tags.read_tags(), {"spells/fireball": ["rework", "rebalance"], "specialties/sandro": ["rework"]})
            self.assertIn("- Fireball [fireball]: rework, rebalance", tags.TAGS_FILE.read_text(encoding="utf-8"))
            self.assertTrue(tags.problems({"spells/fireball": [[], ["rework"]]}), "changed since the page loaded")
            self.assertTrue(tags.problems({"spells/fireball": [["rework", "rebalance"], ["other"]]}), "no such tag")
            tags.write({"spells/fireball": [["rework", "rebalance"], []]}, {})
            self.assertEqual(tags.read_tags(), {"specialties/sandro": ["rework"]})

    def test_rework_tags_of_the_ultimate_only(self):
        import rework_tags as tags
        with tempfile.TemporaryDirectory() as folder, \
                unittest.mock.patch.object(tags, "TAGS_FILE", Path(folder) / "REWORK-TAGS.md"):
            new = ["rework_ultimate", "rebalance"]
            self.assertEqual(tags.problems({"spells/fireball": [[], new]}), [])
            tags.write({"spells/fireball": [[], new]}, {"spells/fireball": "Fireball"})
            self.assertIn("- Fireball [fireball]: rework (Ultimate only), rebalance\n", tags.TAGS_FILE.read_text(encoding="utf-8"))
            self.assertEqual(tags.read_tags(), {"spells/fireball": new})
            self.assertTrue(tags.problems({"spells/fireball": [new, ["rework", "rework_ultimate"]]}), "both at once")
            self.assertTrue(tags.problems({"specialties/sandro": [[], ["rework_ultimate"]]}), "no Ultimate level")

    def test_rework_tags_set_at_once_are_all_kept(self):
        from concurrent.futures import ThreadPoolExecutor
        import assets_page
        import rework_tags as tags
        keys = ["spells/fireball", "spells/slow", "skills/offense", "specialties/sandro", "ally_abilities/breath", "enemy_abilities/breath"]
        with tempfile.TemporaryDirectory() as folder, \
                unittest.mock.patch.object(tags, "TAGS_FILE", Path(folder) / "REWORK-TAGS.md"), ThreadPoolExecutor(6) as pool:
            answers = list(pool.map(lambda key: assets_page.save({"on": {}, "stamp": {}, "tags": {key: [[], ["rework"]]}}), keys))
            self.assertEqual(answers, [[]] * len(keys))
            self.assertEqual(sorted(tags.read_tags()), sorted(keys))

    def test_rework_tags_list_every_entry_once(self):
        import content_switches
        import rework_tags as tags
        groups = tags.state(content_switches.state())["groups"]
        self.assertEqual([g["id"] for g in groups], list(tags.GROUPS))
        keys = [item["key"] for group in groups for item in group["items"]]
        self.assertEqual(len(keys), len(set(keys)))
        for key in ("spells/fireball", "skills/offense", "specialties/sandro", "ally_abilities/breath", "enemy_abilities/breath"):
            self.assertIn(key, keys)

    def test_music_length_from_its_bit_rate(self):
        import assets_page
        frame = bytes([255, 0xFB, 0x90, 0x00])  # MPEG-1 Layer III, 128 kbit/s
        self.assertEqual(assets_page._mp3_seconds(frame + bytes(100), 128000 // 8 * 60), 60.0)

    def test_whose_files_they_are(self):
        import assets_page
        self.assertEqual(assets_page._origin("Data/Heroes3.snd"), "HoMM3")
        self.assertEqual(assets_page._origin("_HD3_Data/Common"), "HD mod")

    def test_horn_of_the_abyss_files_are_never_opened(self):
        import assets_page
        self.assertTrue(assets_page._left_out("Data/HotA.lod"))
        self.assertTrue(assets_page._left_out("HotA_lng/Data/HotA_lng.snd"))
        self.assertTrue(assets_page._left_out("Mp3/CoveTown.mp3"))
        self.assertTrue(assets_page._left_out("Mp3/FactoryCampaign.mp3"))
        self.assertTrue(assets_page._left_out("Mp3/WASTELAND.mp3"))
        self.assertFalse(assets_page._left_out("Data/Heroes3.snd"))
        self.assertFalse(assets_page._left_out("Mp3/CstleTown.mp3"))


class AssetNames(unittest.TestCase):
    """What the Assets tab finds an install file by."""

    def test_map_pictures_are_called_as_homm3_calls_them(self):
        import assets_page
        tables = {"objects.txt": "3\r\nAVA.def 1 0 1 0 5 1 4 0\r\nAVW.def 1 0 1 0 2 0 4 0\r\nAVN.def 1 0 1 0 1 0 4 0",
                  "objnames.txt": "Nothing\t\r\n\t\r\nAltar of Sacrifice\t\r\n\r\n\r\nArtifact\t", "artraits.txt": "\tHero Slots\r\nName\tCost\r\nSpell Book\t0\r\nSpell Scroll\t2500"}

        def read(_archives: str, name: str) -> bytes:
            if name not in tables:
                raise KeyError(name)
            return tables[name].encode("cp1252")

        self.assertEqual(assets_page._object_names(unittest.mock.Mock(read=read)),
                         {"ava.def": "Spell Scroll (Artifact)", "avw.def": "Altar of Sacrifice"}, "class 1 has no name")

    @unittest.skipUnless(shutil.which("node"), "needs node")
    def test_search_words(self):
        import subprocess
        items = [{"id": "ui/boat", "text": "ui/boat avxboat.def", "kind": "picture", "status": "unused", "folder": "ui", "from": ["avxboat.def"], "w": 64, "h": 32},
                 {"id": "ab01_.def", "text": "ab01_.def boat", "kind": "animation", "status": "not imported", "folder": "Data/H3sprite.lod", "from": [], "w": 96, "h": 64, "frames": 45},
                 {"id": "sfx/guide", "text": "sfx/guide", "kind": "sound", "status": "played", "folder": "sfx", "from": [], "seconds": 3.5}]
        asked = {"": [0, 1, 2], "boat": [0, 1], "boat -ui": [1], "-boat": [2], "kind:sound": [2], "-kind:sound": [0, 1], "kind:": [0, 1, 2], "w>": [0, 1, 2],
                 "status:unused": [0], "status:not": [1], "status:seen": [2], "in:ui": [0], "in:h3sprite": [1], "from:avxboat": [0], "from:ab01": [1],
                 "w>64": [1], "w>=64 h<=32": [0], "frames>1": [1], "-frames>1": [0, 2], "seconds=3.5": [2], "BOAT W<90": [0], "foo:bar": [], "-": [0, 1, 2]}
        script = "const {searchTests} = require(process.argv[1]); const [items, asked] = JSON.parse(require('fs').readFileSync(0, 'utf8'));" \
            "console.log(JSON.stringify(asked.map(a => items.flatMap((item, n) => searchTests(a).every(t => t(item)) ? [n] : []))))"
        answer = subprocess.run(["node", "-e", script, str(REPO / "tools" / "editor_common" / "asset_search.js")], input=json.dumps([items, list(asked)]),
                                capture_output=True, text=True, timeout=30)
        self.assertEqual(dict(zip(asked, json.loads(answer.stdout or answer.stderr))), asked)

    def test_asset_groups(self):
        import subprocess
        install = {"kind": "picture", "status": "not imported", "ext": "pcx", "origin": "HoMM3"}
        asked = [
            ({"id": "ui/scenery/avlrr05", "status": "used", "kind": "picture"}, ["Map objects", "Scenery"]),
            ({"id": "town/castle/icon/fort", "status": "used", "kind": "picture"}, ["Towns", "Castle"]),
            ({"id": "ui/siege/tower/keep_roof", "status": "used", "kind": "picture"}, ["Battlefields", "Siege: Tower"]),
            ({"id": "ui/luck_small/0", "status": "used", "kind": "picture"}, ["Interface", "Luck"]),
            ({"id": "sfx/creature/imp/attack", "status": "used", "kind": "sound"}, ["Sounds", "Creatures"]),
            ({**install, "id": "avmgold.def", "def_type": "map object", "object": "Gold Mine (Mine)"}, ["Map objects", "Mines"]),
            ({**install, "id": "AVLfake.def", "def_type": "map object"}, ["Map objects", "No name in HoMM3"]),
            ({**install, "id": "ara_cobl.pcx"}, ["Campaigns", "Map regions"]),
            ({**install, "id": "n1cd_co.pcx"}, ["Campaigns", "Map regions"]),
            ({**install, "id": "Boart000.pcx"}, ["Campaigns", "Starting bonuses"]),
            ({**install, "id": "box46x32.pcx"}, ["Interface", "Other, not imported"]),
            ({**install, "id": "obdino1.def", "def_type": "interface"}, ["Battlefields", "Obstacles"]),
            ({**install, "id": "camp1fwx.pcx", "origin": "HD mod"}, ["Interface", "HD mod"]),
            ({**install, "id": "game.pal", "kind": "other", "ext": "pal"}, ["Other files", "Pal"]),
        ]
        script = "const {CATS, placeOf} = require(process.argv[1]); const items = JSON.parse(require('fs').readFileSync(0, 'utf8'));" \
            "console.log(JSON.stringify([CATS, items.map(placeOf)]))"
        answer = subprocess.run(["node", "-e", script, str(REPO / "tools" / "editor_common" / "asset_groups.js")],
                                input=json.dumps([item for item, _ in asked]), capture_output=True, text=True, timeout=30)
        self.assertEqual(answer.returncode, 0, answer.stderr)
        categories, places = json.loads(answer.stdout)
        for (item, wanted), place in zip(asked, places):
            self.assertEqual(place, wanted, item["id"])
            self.assertIn(place[0], categories)

    def test_asset_names_and_colours(self):
        import subprocess
        install = {"kind": "picture", "status": "not imported", "top": "Data/H3bitmap.lod", "w": 48, "h": 88}
        imported = {"kind": "picture", "status": "used", "top": "ui", "w": 8, "h": 8}
        asked = [
            ({**imported, "id": "ui/market/bg"}, "Market: background"),
            ({**imported, "id": "ui/market/bg_player3", "status": "played"}, "Market: background, green"),
            ({**imported, "id": "ui/market/bg_player4", "status": "unused"}, "Market: background, orange"),
            ({**imported, "id": "ui/creature_big/red_dragon"}, "Red dragon"),
            ({**imported, "id": "town/castle/icon/town_hall"}, "Castle: town hall, icon"),
            ({**imported, "id": "ui/scenery/avlct5d0", "object": "Crater"}, "Crater"),
            ({**install, "id": "ara_core.pcx"}, "Region ARA, conquered, red"),
            ({**install, "id": "ara_cobl.pcx"}, "Region ARA, conquered, blue"),
            ({**install, "id": "ara_cogr.pcx", "w": 9}, "Region ARA, conquered, green"),
            ({**install, "id": "avwangl.def", "object": "Angel (Monster)"}, "Angel"),
            ({**install, "id": "mainmenu.pcx"}, ""),
        ]
        script = "const {families, nameOf} = require(process.argv[1]); const items = JSON.parse(require('fs').readFileSync(0, 'utf8'));" \
            "const found = families(items); console.log(JSON.stringify([items.map(nameOf), items.map(i => found.get(i) || '')]))"
        answer = subprocess.run(["node", "-e", script, str(REPO / "tools" / "editor_common" / "asset_names.js")],
                                input=json.dumps([item for item, _ in asked]), capture_output=True, text=True, timeout=30)
        self.assertEqual(answer.returncode, 0, answer.stderr)
        names, found = json.loads(answer.stdout)
        self.assertEqual(names, [name for _, name in asked])
        self.assertEqual([bool(family) for family in found], [True, True, False, False, False, False, True, True, False, False, False],
                         "the red original and its colours together; not another use or size, nor one alone")
        self.assertEqual((found[0], found[6]), (found[1], found[7]))

    def test_cyan_of_a_bmp_is_see_through(self):
        import struct
        import assets_page
        head = lambda bits, start, size: b"BM" + struct.pack("<IIIIiiHHIIiiII", start + size, 0, start, 40, 2, 2, 1, bits, 0, size, 0, 0, 0, 0)
        cyan, red = b"\xff\xff\x00", b"\x00\x00\xff"  # blue, green, red
        wanted = [(255, 0, 0, 255), (0, 255, 255, 0), (0, 255, 255, 0), (255, 0, 0, 255)]  # from the top
        full = head(24, 54, 16) + cyan + red + b"\0\0" + red + cyan + b"\0\0"
        table = (cyan + b"\0" + red + b"\0").ljust(1024, b"\0")
        indexed = head(8, 54 + 1024, 8) + table + b"\0\1\0\0" + b"\1\0\0\0"
        for data in (full, indexed):
            picture = assets_page._bmp(data)
            self.assertEqual([tuple(picture.pixels[at:at + 4]) for at in range(0, 16, 4)], wanted)
        self.assertIsNone(assets_page._bmp(full[:60]), "cut short: left to the browser")


class AssetFlags(unittest.TestCase):
    """The stars of the Assets and Sounds tabs (tools/asset_flags.py)."""

    ITEMS = [{"id": "ab01_.def", "top": "Data/H3sprite.lod", "folder": "Data/H3sprite.lod", "status": "not imported", "kind": "animation",
              "from": [], "def_type": "map object", "w": 96, "h": 64, "frames": 45, "bytes": 9, "same_as": [{"id": "hero/boat", "status": "used"}]},
             {"id": "sfx/chest", "top": "sfx", "folder": "sfx", "status": "unused", "kind": "sound", "from": ["chest.wav"]}]

    def setUp(self):
        import asset_flags
        self.flags = asset_flags
        folder = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, folder, True)
        fake = unittest.mock.patch.object(asset_flags, "FLAGS_FILE", folder / "user_data" / "asset_flags.json")
        fake.start()
        self.addCleanup(fake.stop)

    def test_flags_round_trip_with_what_an_import_needs(self):
        key = "Data/H3sprite.lod/ab01_.def"
        self.assertIsNone(self.flags.read_flags(), "no file yet: the page brings the browser's old stars")
        self.assertIsNone(self.flags.refresh(self.ITEMS))
        self.assertIn("never", self.flags.LISTS)
        self.assertEqual(self.flags.change({"set": {key: {"list": "import", "note": "a boat – blue"}}}, self.ITEMS), [])
        self.assertEqual(self.flags.read_flags(), {key: {
            "list": "import", "note": "a boat – blue", "id": "ab01_.def", "kind": "animation", "status": "not imported",
            "def_type": "map object", "w": 96, "h": 64, "frames": 45, "source": "Data/H3sprite.lod", "same_as": ["hero/boat"]}})
        self.assertEqual(self.flags.change({"set": {key: None}}, self.ITEMS), [])
        self.assertEqual(self.flags.read_flags(), {}, "a file with no flags is not an old browser's")

    def test_a_star_set_before_the_list_is_ready_gets_its_facts_later(self):
        for key in ("sfx/chest", "Data/Heroes3.snd/chest.wav"):
            self.assertEqual(self.flags.change({"set": {key: {"list": "look", "note": ""}}}, []), [])
        self.assertEqual(self.flags.read_flags()["sfx/chest"], {"list": "look", "note": "", "id": "sfx/chest"})
        now = self.flags.refresh(self.ITEMS)
        self.assertEqual(now["sfx/chest"]["from"], ["chest.wav"])
        self.assertEqual(now["Data/Heroes3.snd/chest.wav"]["same_as"], ["sfx/chest"], "imported already")
        self.assertEqual(self.flags.read_flags(), now)

    def test_mistakes_are_refused(self):
        for wrong in ({}, {"set": {"a": {"list": "eat", "note": ""}}}, {"set": {"a": {"list": "look"}}},
                      {"set": {"a": {"list": "look", "note": "x" * 2001}}}):
            self.assertTrue(self.flags.change(wrong, self.ITEMS), wrong)
        self.assertIsNone(self.flags.read_flags())
        self.flags.FLAGS_FILE.parent.mkdir()
        self.flags.FLAGS_FILE.write_text("{mistyped", encoding="utf-8")
        self.assertTrue(self.flags.change({"set": {"sfx/chest": None}}, self.ITEMS))
        self.assertEqual(self.flags.FLAGS_FILE.read_text(encoding="utf-8"), "{mistyped", "never written over")


class AssetCatalogKept(unittest.TestCase):
    """The Assets tab's list kept on disk: the same as a fresh one, made again when what it
    was read from changes. A made-up install and import, no game files."""

    def setUp(self):
        import assets_page
        self.page = assets_page
        folder = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, folder, True)
        self.install, self.art = folder / "install", folder / "art"
        wav = b"RIFF" + bytes(24) + (44100).to_bytes(4, "little") + bytes(12) + bytes(44100)
        for name in ("Mp3/a.wav", "Mp3/b.wav", "Mp3/CoveTown.mp3", "ONLINE/c.wav", "Data/HotA.lod"):
            (self.install / name).parent.mkdir(parents=True, exist_ok=True)
            (self.install / name).write_bytes(wav)
        (self.art / "sfx").mkdir(parents=True)
        (self.art / "sfx" / "bell.wav").write_bytes(wav)
        (self.art / "import_report.json").write_text("{}", encoding="utf-8")
        game = unittest.mock.Mock(folder=self.install, music_dir="Mp3", archives={})
        game.read.side_effect = KeyError("no archive")
        asset_map = {"version": 1, "music_dir": "Mp3", "archives": {}, "jobs": []}
        self.fakes = [unittest.mock.patch.object(assets_page, name, value) for name, value in {
            "ART": self.art, "CACHE": self.art / ".s.json", "IMPORTED": self.art / ".i.json",
            "INSTALL": self.art / ".n.json", "CATALOG": folder / "c.json", "LOG": folder / "log.json",
            "_game": lambda: game, "data_ids": lambda: ["sfx/bell"], "_catalog": None, "_catalog_keys": {}}.items()]
        self.fakes.append(unittest.mock.patch.object(assets_page.importer, "load_map", lambda: asset_map))
        for fake in self.fakes:
            fake.start()
            self.addCleanup(fake.stop)

    def again(self):
        """The catalog as a hub started now would make it."""
        self.page._catalog, self.page._catalog_keys = None, {}
        self.page._sources.clear()
        return self.page.catalog()

    def names(self, catalog):
        return [item["id"] for item in catalog["items"]]

    def test_a_kept_list_is_the_fresh_one(self):
        fresh = json.loads(json.dumps(self.page.catalog()))
        self.assertEqual(self.names(fresh), ["sfx/bell", "a.wav", "b.wav", "c.wav"])
        places = [str(source.path) for source in self.page._sources]
        sound = next(item for item in fresh["items"] if item["id"] == "c.wav")
        with unittest.mock.patch.object(self.page, "usage", side_effect=AssertionError("read again")):
            self.assertEqual(self.again(), fresh)
        self.assertEqual([place["path"] for place in self.page._places], places, "raw/<n>/ counts them in this order")
        self.assertEqual(self.page._source(sound["src"]).path.name, "ONLINE", "opened when asked for")
        self.assertEqual(self.page.changed(), [])
        # Only the parts under it kept: the same list still.
        self.page.CATALOG.unlink()
        with unittest.mock.patch.object(self.page, "_find_sources", side_effect=AssertionError("read again")):
            self.assertEqual(json.loads(json.dumps(self.again())), fresh)

    def test_what_changed_is_read_again(self):
        self.page.catalog()
        (self.install / "ONLINE" / "d.wav").write_bytes(b"RIFF")
        self.assertEqual(self.page.changed(), ["install"])
        self.assertIn("d.wav", self.names(self.page.catalog(rescan=True)))
        shutil.copy(self.art / "sfx" / "bell.wav", self.art / "sfx" / "horn.wav")
        (self.art / "import_report.json").write_text('{"files": []}', encoding="utf-8")
        self.assertEqual(self.page.changed(), ["imported"])
        self.assertIn("sfx/horn", self.names(self.page.catalog(rescan=True)))
        self.assertEqual(self.page.changed(), [])

    def test_horn_of_the_abyss_stays_out_of_a_kept_list(self):
        self.page.catalog()
        kept = self.again()
        self.assertFalse([name for name in self.names(kept) if "cove" in name.lower()])
        self.assertFalse([place for place in self.page._places if "hota" in place["path"].lower()])
        (self.install / "Data" / "HotA.lod").write_bytes(b"another")
        self.assertEqual(self.page.changed(), [], "not looked at, so not a change")

    def test_a_full_rescan_reads_all_of_it(self):
        self.page.catalog()
        with unittest.mock.patch.object(self.page, "_find_sources", wraps=self.page._find_sources) as found:
            self.page.catalog(rescan=True)
            self.assertFalse(found.called, "nothing changed")
            self.page.catalog(full=True)
            self.assertTrue(found.called)

    def test_an_imported_file_is_answered_from_disk(self):
        self.assertEqual(self.page.file("file/sfx/bell.wav"), ((self.art / "sfx" / "bell.wav").resolve(), "audio/wav"))
        self.assertIsNone(self.page.file("file/../install/Mp3/a.wav"), "nothing outside the art")


class UltimateNotes(unittest.TestCase):
    def test_notes_come_back_as_written(self):
        import ultimate_notes_page as notes
        names = {"spell:fireball": "Fireball", "skill:offense": "Offense"}
        written = {"general": "First this.\n\n## not a heading", "spell:fireball": "Burns longer:\n- 5 s", "skill:offense": "  "}
        back = notes.read_notes(notes.write_notes(written, names))
        self.assertEqual(back, {"general": written["general"], "spell:fireball": written["spell:fireball"]})

    def test_a_note_whose_entry_is_gone_stays_and_a_heading_is_refused(self):
        import ultimate_notes_page as notes
        with tempfile.TemporaryDirectory() as folder:
            old = notes.NOTES
            notes.NOTES = Path(folder) / "ULTIMATE-CHANGES.md"
            try:
                notes.NOTES.write_text(notes.HEAD + "\n## Spell: Gone [gone_spell]\n\nKeep me.\n", encoding="utf-8")
                kept = notes.state()["notes"]
                self.assertEqual(notes.save({"stamp": notes._text_stamp(), "notes": {**kept, "general": "Hello."}}), [])
                self.assertEqual(notes.read_notes(notes._text_stamp()), {"general": "Hello.", "spell:gone_spell": "Keep me."})
                split = {"general": "One\n## Spell: Haste [haste]\nTwo"}
                self.assertEqual(len(notes.save({"stamp": notes._text_stamp(), "notes": split})), 1)
            finally:
                notes.NOTES = old

    def test_every_ultimate_spell_and_skill_is_listed(self):
        import ultimate_notes_page as notes
        entries = notes.state()["entries"]
        self.assertEqual(sum(e["has_ultimate"] for e in entries if e["kind"] == "spell"), 50)
        self.assertTrue(any(e["kind"] == "skill" and e["has_ultimate"] for e in entries))
        keys = {e["key"] for e in entries}
        self.assertTrue({"unlock:market", "wish:cartographer", "artifact:centaurs_axe", "screen:artifacts"} <= keys)
        # Every picture belongs to an entry the tab lists.
        self.assertTrue(set(notes.SHOTS.values()) <= keys)
        names = {e["key"]: e["name"] for e in entries}
        back = notes.read_notes(notes.write_notes({key: "x" for key in keys}, names))
        self.assertEqual(set(back), keys, "a heading the file can't read back")

    def test_the_words_it_edits_are_the_games(self):
        import ultimate_notes_page as notes
        data = page_server.read(notes.MAP_OBJECTS)
        market = notes.market_texts()
        self.assertGreater(len(market), 3)
        for item in market:
            value = data
            for step in item["path"]:
                value = value[step]
            self.assertEqual(value, item["value"])
        found = {f["text"] for f in notes.forge_texts()}
        self.assertIn("Leave the Forge", found)
        self.assertNotIn("wishes: no place '%s'", found, "a data check's message isn't the Forge window's")
        state = notes.state()
        refused = notes.save({"notes": {}, "stamp": state["stamp"], "market": {"objects/0/id": "x"}})
        self.assertTrue(refused, "only the Market of Wishes' words can be written")



class SettingsTabs(unittest.TestCase):
    """Map places, Hero levels, Balance and Feel: every part shown, a change written in place."""

    def test_every_part_has_its_description(self):
        import settings_pages
        for tool in (settings_pages.PROGRESSION, settings_pages.BALANCE, settings_pages.FEEL):
            state = tool.state()
            missing = [k for k in state["keys"] if "description" not in state["schema"]["properties"][k]]
            self.assertEqual(missing, [], tool.name)

    def test_a_number_changes_in_place(self):
        import settings_pages
        # On a copy: the game's own tests read the real file at the same time.
        with tempfile.TemporaryDirectory() as folder:
            shutil.copytree(REPO / "data", Path(folder) / "data")
            path = Path(folder) / "data" / "progression.json"
            with unittest.mock.patch.object(settings_pages, "DATA", path.parent):
                tool = settings_pages.sections_tool("copy", "Copy", "progression.json", "")
            before = path.read_bytes()
            state = tool.state()
            state["data"]["skill_choices"] = state["data"]["skill_choices"] + 1
            self.assertEqual(tool.save({"stamp": state["stamp"], "data": state["data"]}), [])
            changed = [line for line in path.read_bytes().decode("utf-8").splitlines() if line not in before.decode("utf-8").splitlines()]
            self.assertEqual(len(changed), 1, changed)
            state = tool.state()
            state["data"]["skill_choices"] = -1
            self.assertTrue(tool.save({"stamp": state["stamp"], "data": state["data"]}), "the schema refuses it")
            self.assertTrue(tool.save({"stamp": "old", "data": state["data"]}), "a stale page is refused")

    def test_map_places_are_every_place(self):
        import settings_pages
        state = settings_pages.MAP_PLACES.state()
        self.assertEqual(len(state["entries"]), len(json.loads((REPO / "data" / "map_objects.json").read_text(encoding="utf-8"))["objects"]))


class Sounds(unittest.TestCase):
    """The Sounds tab knows every moment the code plays a sound at, and writes
    its choices where the importer reads them."""

    def test_every_sound_call_is_described(self):
        import sounds_page
        keys = {call["key"] for call in sounds_page.calls()}
        self.assertEqual(sorted(keys - set(sounds_page.EVENTS)), [],
                         "AudioDB calls without words in sounds_page.EVENTS")
        self.assertEqual(sorted(set(sounds_page.EVENTS) - keys), [], "sounds_page.EVENTS names calls that are gone")
        for key, (group, _when, _sounds) in sounds_page.EVENTS.items():
            self.assertIn(group, sounds_page.GROUPS, key)

    def test_every_moment_finds_its_sounds(self):
        import sounds_page
        asset_map = json.loads(sounds_page.MAP.read_text(encoding="utf-8"))
        for event in sounds_page.events(sounds_page.known(asset_map)):
            self.assertTrue(event["rows"], event["when"])

    def test_choices_go_where_the_importer_reads_them(self):
        import sounds_page
        asset_map = {"version": 1, "jobs": [
            {"type": "animations", "id_prefix": "creature/", "sound_prefix": "sfx/creature/",
             "sound_suffixes": {"attack": "attk", "death": "kill", "shoot": "shot"},
             "items": {"imp": {"def": "cimp.def", "sound": "impp"}, "golem": {"def": "cg.def", "sound": "glm",
                                                                         "sounds": {"death": "boom"}}}},
            {"type": "sounds", "items": {"sfx/button": "button"}},
            {"type": "music", "items": {"music/boss": "AITheme0"}}]}
        errors = sounds_page.apply(asset_map, {"sfx/button": "chest.wav", "sfx/creature/imp/attack": "dragattk.wav",
                                               "sfx/creature/imp/shoot": "lcrsshot.wav", "sfx/creature/golem/death": "glmkill.wav",
                                               "sfx/spell/haste": "haste.wav", "music/boss": "COMBAT01.mp3"})
        self.assertEqual(errors, [])
        jobs = asset_map["jobs"]
        self.assertEqual(jobs[0]["items"]["imp"]["sounds"], {"attack": "dragattk", "shoot": "lcrsshot"})
        self.assertNotIn("sounds", jobs[0]["items"]["golem"], "HoMM3's own sound again: no override left")
        self.assertEqual(jobs[1]["items"], {"sfx/button": "chest", "sfx/spell/haste": "haste"})
        self.assertEqual(jobs[2]["items"]["music/boss"], "COMBAT01")
        self.assertTrue(sounds_page.apply(asset_map, {"music/boss": "chest.wav"}), "music takes an MP3")
        known = sounds_page.known(asset_map)
        self.assertEqual(known["sfx/creature/imp/attack"]["name"], "dragattk.wav")
        self.assertEqual(known["sfx/creature/imp/death"]["name"], "imppkill.wav")

    def test_the_boss_tune_stays_a_sound(self):
        import sounds_page
        asset_map = {"version": 1, "jobs": [{"type": "sounds", "items": {"music/boss": "battle05"}},
                                            {"type": "music", "items": {"music/victory": "Win Scenario"}}]}
        self.assertTrue(sounds_page.apply(asset_map, {"music/boss": "COMBAT01.mp3"}), "the game would still find the WAV")
        self.assertEqual(sounds_page.apply(asset_map, {"music/boss": "battle02.wav"}), [])
        self.assertEqual([job["items"] for job in asset_map["jobs"]],
                         [{"music/boss": "battle02"}, {"music/victory": "Win Scenario"}])

    def test_the_map_keeps_its_layout(self):
        import sounds_page
        text = ('{\n  "version": 3,\n\n  "jobs": [\n    {"type": "animations", "items": {\n'
                '      "imp": {"def": "cimp.def", "sound": "impp"}\n    }},\n'
                '    {"type": "sounds", "items": {\n      "sfx/a": "a", "sfx/b": "b",\n      "sfx/c": "c"\n    }}\n  ]\n}\n')
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "asset_map.json"
            path.write_bytes(text.encode("utf-8"))
            new = json.loads(text)
            new["version"] = 4
            new["jobs"][0]["items"]["imp"]["sounds"] = {"death": "boom"}
            new["jobs"][1]["items"]["sfx/b"] = "bee"
            new["jobs"][1]["items"]["sfx/d"] = "d"
            self.assertEqual(sounds_page.write_map(path, new), [])
            after = path.read_bytes().decode("utf-8")
            self.assertEqual(json.loads(after), new)
            self.assertIn('\n\n  "jobs"', after, "the blank line stays")
            self.assertIn('"sfx/a": "a", "sfx/b": "bee",', after, "a packed line stays packed")
            self.assertIn('"imp": {"def": "cimp.def", "sound": "impp", "sounds": {"death": "boom"}}', after)
            self.assertIn('      "sfx/c": "c",\n      "sfx/d": "d"\n', after, "a new key on a line of its own")


if __name__ == "__main__":
    unittest.main()


class ChangeNotes(unittest.TestCase):
    def test_notes_round_trip_and_keep_what_no_tab_knows(self):
        import change_notes
        with tempfile.TemporaryDirectory() as folder:
            old = change_notes.NOTES
            change_notes.NOTES = Path(folder) / "CHANGE-NOTES.md"
            try:
                change_notes.NOTES.write_text(change_notes.HEAD + "\n## Wonder: Odd [odd]\n\nKeep me.\n", encoding="utf-8")
                names = {"creature": {"pikeman": "Pikeman"}}
                changes = {"creature": {"pikeman": ["", "First strike."], "future_beast": ["", "Later."]}}
                self.assertEqual(change_notes.problems(changes, names), [])
                change_notes.write(changes, names)
                self.assertEqual(change_notes.of_kind("creature"), {"pikeman": "First strike.", "future_beast": "Later."})
                self.assertIn("## Wonder: Odd [odd]", change_notes.NOTES.read_text(encoding="utf-8"))
                # A tab that loaded before the note was written can't overwrite it.
                stale = {"creature": {"pikeman": ["", "Other."]}}
                self.assertEqual(len(change_notes.problems(stale, names)), 1)
                split = {"creature": {"pikeman": ["First strike.", "One\n## Creature: Archer [archer]"]}}
                self.assertEqual(len(change_notes.problems(split, names)), 1)
                change_notes.write({"creature": {"pikeman": ["First strike.", ""]}}, names)
                self.assertNotIn("pikeman", change_notes.of_kind("creature"))
            finally:
                change_notes.NOTES = old
