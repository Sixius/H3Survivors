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
        self.assertIn("Return to the town", found)
        self.assertGreater(len(found), 300)
        self.assertFalse(any(text.startswith(("town/", "ui/", "res://")) for text in found), "ids aren't texts")
        self.assertEqual(ui_texts_page.placeholders("Bought so far: +%d. {Gold}"), ["%d"])
        self.assertEqual(ui_texts_page.words_problem("Earns your kingdom {%d Gold each Day}.", "Gives %d {Gold} a Day."), "",
                         "gold words may be added, moved or taken away")
        self.assertTrue(ui_texts_page.words_problem("Not enough Gold", "Not enough {Gold"), "a { needs its }")
        self.assertTrue(ui_texts_page.words_problem("Not enough Gold", "{Not {enough}} Gold"), "no gold inside gold")
        self.assertTrue(ui_texts_page.words_problem("Page %d of %d", "Page {%d}"), "the holes stay")

    def test_a_rewrite_must_keep_its_holes(self):
        import ui_texts_page
        stamp = page_server.file_stamp(ui_texts_page.DATA)
        errors = ui_texts_page.save({"stamp": stamp, "texts": {"Bought so far: +%d.": "Owned."}})
        self.assertTrue(errors and "%d" in errors[0])
        self.assertEqual(page_server.file_stamp(ui_texts_page.DATA), stamp, "nothing written")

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


class Server(unittest.TestCase):
    """The editors' server (tools/page_server.py)."""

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
        real = page_server.ThreadingHTTPServer

        def made(*args):
            servers.append(real(("127.0.0.1", 0), args[1]))
            return servers[-1]

        page_server.ThreadingHTTPServer = made
        tool = page_server.Tool("odd", "Odd", lambda: "", broken, lambda body: [], lambda path: (b"picture", "image/png"))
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
                line.close()
                servers[0].shutdown()
                thread.join(10)
        finally:
            page_server.ThreadingHTTPServer = real
            for server in servers:
                server.server_close()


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


class UltimateNotes(unittest.TestCase):
    def test_notes_come_back_as_written(self):
        import ultimate_notes_page as notes
        names = {"spell:fireball": "Fireball", "skill:offense": "Offense"}
        written = {"general": "First this.\n\n## not a heading", "spell:fireball": "Burns longer:\n- 5 s", "skill:offense": "  "}
        back = notes.read_notes(notes.write_notes(written, names))
        self.assertEqual(back, {"general": written["general"], "spell:fireball": written["spell:fireball"]})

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
        path = REPO / "data" / "progression.json"
        before = path.read_bytes()
        try:
            state = settings_pages.PROGRESSION.state()
            state["data"]["skill_choices"] = state["data"]["skill_choices"] + 1
            self.assertEqual(settings_pages.PROGRESSION.save({"stamp": state["stamp"], "data": state["data"]}), [])
            changed = [line for line in path.read_bytes().decode("utf-8").splitlines() if line not in before.decode("utf-8").splitlines()]
            self.assertEqual(len(changed), 1, changed)
            state = settings_pages.PROGRESSION.state()
            state["data"]["skill_choices"] = -1
            self.assertTrue(settings_pages.PROGRESSION.save({"stamp": state["stamp"], "data": state["data"]}), "the schema refuses it")
            self.assertTrue(settings_pages.PROGRESSION.save({"stamp": "old", "data": state["data"]}), "a stale page is refused")
        finally:
            path.write_bytes(before)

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
                change_notes.write({"creature": {"pikeman": ["First strike.", ""]}}, names)
                self.assertNotIn("pikeman", change_notes.of_kind("creature"))
            finally:
                change_notes.NOTES = old
