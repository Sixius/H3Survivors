"""A local page for the game's sounds and music by the moment that plays them,
a tab of tools/main_editor.py (python tools/main_editor.py sounds).

The moments come from the code: every AudioDB call in scripts/ and ui/ (with
the sound ids it names, its script's consts, and the ids its pattern fits), and
from the data fields the calls read (a map place's sound, the siege catapult's
sounds, the battle music). EVENTS says in words what each call is; a call the
list doesn't know shows as its script and function.

Each sound plays as the game has it now (assets/imported/) and as any sound or
music of the install would. Choosing another puts the install's file in
tools/importer/asset_map.json (its version raised): in the sounds and music
jobs' items, or a creature's "sounds" in its animations item. Save also writes
the new files into assets/imported/ as the importer does, so the game has them
at its next start (or after the debug command sounds_reload). Nothing of the
game's is copied anywhere else.
"""
import json
import re
import threading

import assets_page
from page_server import ART, COMMON, REPO, Tool, _parse, file_stamp, read

importer = assets_page.importer

MAP = REPO / "tools" / "importer" / "asset_map.json"
CODE_DIRS = ("scripts", "ui", "scenes")
# The game's own sound and the stand-ins, after the import (AudioDB's roots).
OWN_ROOTS = [REPO / "assets" / "audio", REPO / "assets" / "placeholder"]
EXTENSIONS = (".ogg", ".wav", ".mp3")
CALL = re.compile(r"AudioDB\.(play_sfx|play_music|play_playlist|play_music_layer|play_jingle_over|play_jingle"
                  r"|set_ambient|set_ride)\((.*)")
FUNC = re.compile(r"^\s*(?:static\s+)?func\s+(\w+)\s*\(")
LITERAL = re.compile(r'"((?:[^"\\\n]|\\.)*)"')
CONST = re.compile(r"^\s*const\s+([A-Z][A-Z0-9_]*)\b[^=]*=\s*(.+)$")
SOUND_ID = re.compile(r"^(?:sfx|music)/[a-z0-9_/%]*$")
GROUPS = ["Battle", "Hero", "Spells and skills", "Siege", "Adventure map", "Towns and windows", "Music", "Other"]

# What each call plays at, by "<script>:<function>": (group, words, sounds).
# sounds, when given, take the place of what the call's own text names: id
# patterns ("*" is one part of an id) or data fields ("data/<file>:<path>",
# "*" one step of the path; "?<key>=<value>" or "?<key>!=<value>" keeps the
# entries of the path's first list whose key has, or hasn't, that value).
EVENTS = {
    "scripts/allies/ally.gd:_attack": ("Battle", "One of the Hero's creatures attacks or shoots",
                                       ["sfx/creature/*/attack", "sfx/creature/*/shoot"]),
    "scripts/allies/ally_manager.gd:show_effect": ("Battle", "Morale or luck shows over one of the Hero's creatures",
                                                   ["sfx/good_morale", "sfx/bad_morale", "sfx/good_luck"]),
    "scripts/creature.gd:take_damage": ("Battle", "A creature dies", None),
    "scripts/creature_behaviors/creature_behavior.gd:_strike": ("Battle", "An enemy creature strikes the Hero", None),
    "scripts/creature_behaviors/creature_behavior.gd:rampage": ("Battle", "A berserk creature strikes another", None),
    "scripts/creature_behaviors/creature_behavior.gd:_shoot": ("Battle", "An enemy shooter shoots, a castle's too", None),
    "scripts/effects/feel_effects.gd:creature_hit": ("Battle", "A creature is hit: it winces, or defends (bosses, mighty "
                                                     "creatures, stacks, bank guards)",
                                                     ["sfx/creature/*/wince", "sfx/creature/*/defend"]),
    "scripts/allies/ally_manager.gd:show_lightning": ("Battle", "A Thunderbird's hit calls down lightning",
                                                      ["data/feel.json:shots.sky_bolt.sound"]),
    "scripts/shot_art.gd:land": ("Battle", "A shot with a sound of its own lands", ["data/feel.json:shots.impacts.*.sound"]),
    "scripts/hero.gd:take_damage": ("Hero", "The Hero is hurt", None),
    "scripts/effects/feel_effects.gd:_on_hero_blocked": ("Hero", "The Hero's Defense stops half of a blow or more",
                                                         ["data/feel.json:hero_block.sound"]),
    "scripts/hero.gd:resists": ("Hero", "Resistance: a blow slides off the Hero", None),
    "scripts/hero.gd:resists_effects": ("Hero", "Resistance: an enemy's effect does nothing to the Hero", None),
    "scripts/hoofbeats.gd:follow": ("Hero", "The Hero rides: a loop for each terrain, off the road and on it",
                                    ["sfx/hoof/*"]),
    "scripts/experience_manager.gd:gain": ("Hero", "The Hero gains a level", None),
    "scripts/spells/spell_base.gd:play_cast_sound": ("Spells and skills", "A spell is cast (each spell its own sound)",
                                                     ["sfx/spell/{data/spells.json:spells.*.id}"]),
    "scripts/skills/ballista.gd:_wave": ("Spells and skills", "The Ballista shoots", None),
    "scripts/skills/field_catapult.gd:fire": ("Spells and skills", "The Hero's Catapult throws",
                                              ["data/balance.json:skills.field_catapult.sound_throw"]),
    "scripts/skills/field_catapult.gd:_land": ("Spells and skills", "The Hero's Catapult's stone lands",
                                               ["data/balance.json:skills.field_catapult.sound_hit"]),
    "scripts/skills/necromancy.gd:raise": ("Spells and skills", "Necromancy raises a Skeleton", None),
    "scripts/skills/spell_scrolls.gd:read": ("Spells and skills", "A spell scroll is read", None),
    "scripts/skills/tactics.gd:_process": ("Spells and skills", "Tactics ends", None),
    "scripts/siege/siege_garrison.gd:_shoot_towers": ("Siege", "The castle's towers shoot", ["sfx/creature/*/shoot"]),
    "scripts/siege/siege_garrison.gd:_shoot_own": ("Siege", "Your shooters shoot from a taken castle's towers", ["sfx/creature/*/shoot"]),
    "scripts/siege/siege_catapults.gd:place": ("Siege", "A siege catapult is set up", ["data/siege.json:catapult.sound_place"]),
    "scripts/siege/siege_catapults.gd:_throw": ("Siege", "A siege catapult throws", ["data/siege.json:catapult.sound_throw"]),
    "scripts/siege/siege_catapults.gd:_land": ("Siege", "A siege catapult's stone hits or misses the wall",
                                               ["data/siege.json:catapult.sound_hit", "data/siege.json:catapult.sound_miss"]),
    "scripts/siege/siege_castle.gd:_swing": ("Siege", "A gate's drawbridge comes down or goes up", ["data/siege.json:bridges.sound"]),
    "scripts/siege/siege_mines.gd:set_off": ("Siege", "A land mine goes off",
                                             ["data/siege.json:mines.sound", "data/siege.json:towns.*.mines.sound"]),
    "scripts/map_objects/map_object_manager.gd:visit": ("Adventure map", "The Hero visits a map place",
                                                        ["data/map_objects.json:objects.*.sound?effect.type!=capture"]),
    "scripts/map_objects/behaviors/capture.gd:update": ("Adventure map", "The Hero flags a mine",
                                                        ["data/map_objects.json:objects.*.sound?effect.type=capture"]),
    "scripts/map_objects/map_object_manager.gd:_process": ("Adventure map", "Near a map place: its looping sound",
                                                           ["data/map_objects.json:objects.*.ambient"]),
    "scripts/map_objects/map_object_manager.gd:_play_removal": ("Adventure map", "A used-up place is taken away",
                                                                ["data/map_objects.json:objects.*.removal_sounds.*"]),
    "scripts/resource_manager.gd:sweep": ("Adventure map", "Resources are picked up (the sounds in turn)", None),
    "scripts/resource_manager.gd:take_pile": ("Adventure map", "A resource pile is picked up (the sounds in turn)", None),
    "scripts/chest_manager.gd:_open": ("Adventure map", "The Hero opens a treasure chest", None),
    "scripts/grail_hunt.gd:dig": ("Adventure map", "The Hero digs; the Grail or a buried find comes up", None),
    "scripts/run.gd:_announce_artifact": ("Adventure map", "An artifact is found", None),
    "scripts/run.gd:_on_day_started": ("Adventure map", "A new Week begins (Option: New Week sound)", None),
    "scripts/run.gd:_on_goal_met": ("Adventure map", "A Tavern victory goal is met", None),
    "ui/prison_show.gd:_process": ("Adventure map", "Prison: a click in the show", None),
    "ui/prison_show.gd:_another_cell": ("Adventure map", "Prison: the next cell opens", None),
    "ui/prison_show.gd:_reveal": ("Adventure map", "Prison: the Hero is set free", None),
    "ui/prison_show.gd:_explode": ("Adventure map", "Prison: fireworks", None),
    "ui/prison_show.gd:_rain_coins": ("Adventure map", "Prison: coins rain down", None),
    "ui/puzzle_window.gd:_ready": ("Adventure map", "The puzzle map opens", None),
    "ui/components/homm_button.gd:_init": ("Towns and windows", "Any button is pressed", None),
    "ui/towns.gd:_buy": ("Towns and windows", "A building is built in the Town", None),
    "ui/towns.gd:_on_view_input": ("Towns and windows", "A click on the Town picture", None),
    "ui/blacksmith_window.gd:buy": ("Towns and windows", "Blacksmith: a war machine is bought", None),
    "ui/hero_select.gd:toggle_war_machine": ("Towns and windows", "New Game: a war machine is bought", None),
    "ui/mage_guild_window.gd:research": ("Towns and windows", "Mage Guild: research", None),
    "ui/mage_guild_window.gd:buy_upgrade": ("Towns and windows", "Mage Guild: an upgrade is bought", None),
    "ui/tavern_window.gd:choose": ("Towns and windows", "Tavern: a victory goal is chosen", None),
    "ui/tavern_window.gd:reroll": ("Towns and windows", "Tavern: the goals are rerolled", None),
    "ui/university_window.gd:buy": ("Towns and windows", "University: a skill is bought", None),
    "ui/market_window.gd:make_trade": ("Towns and windows", "Marketplace: a trade", None),
    "ui/artifact_market_window.gd:buy": ("Towns and windows", "Market of Wishes: a wish is bought", None),
    "ui/recruit_window.gd:recruit": ("Towns and windows", "Creatures are recruited", None),
    "ui/artifacts_screen.gd:forge": ("Towns and windows", "Artifacts screen: an artifact is forged", None),
    "ui/forge_window.gd:forge": ("Towns and windows", "Forge: an artifact is forged", None),
    "ui/forge_window.gd:forge_combination": ("Towns and windows", "Forge: a combination artifact is forged", None),
    "ui/ultimate_scrolls.gd:burn_replaced": ("Towns and windows", "A Grail building's window: Ultimate Prestige's scroll burns the first one",
            ["{data/ultimate.json:scroll_look.burn.sound}"]),
    "ui/forge_window.gd:trash": ("Towns and windows", "Forge: an artifact is thrown away", None),
    "ui/forge_window.gd:_on_filter_input": ("Towns and windows", "Forge: the filter steps back (right-click)", None),
    "ui/level_up_screen.gd:show_offers": ("Towns and windows", "Level-up cards: reroll or banish", None),
    "ui/level_up_screen.gd:_on_card_input": ("Towns and windows", "Level-up cards: a card is picked", None),
    "ui/main_menu.gd:_ready": ("Music", "The main menu", None),
    "scripts/main.gd:_show_lobby": ("Music", "The New Game screen", None),
    "scripts/main.gd:_show_town_pick": ("Music", "The first New Game's choice of Town", None),
    "scripts/main.gd:_show_hero_pick": ("Music", "The choice of a Town's Hero", None),
    "ui/towns.gd:_ready": ("Music", "A Town (each Town its own)", ["music/town/{data/towns.json:towns.*.id}"]),
    "ui/towns.gd:select_town": ("Music", "Another Town is chosen", ["music/town/{data/towns.json:towns.*.id}"]),
    "ui/towns.gd:leave": ("Music", "Back from the Towns to the main menu", None),
    "scripts/run_music.gd:_play_combat_music": ("Music", "A run: the battle music, in turn", ["data/feel.json:combat_music.tracks.*"]),
    "scripts/run_music.gd:follow_run_music": ("Music", "A run with Options' Run music on Terrain: the ground under the Hero",
                                            ["data/feel.json:combat_music.terrain.*"]),
    "scripts/run_music.gd:follow_boss_music": ("Music", "A boss is on the field", ["data/feel.json:combat_music.boss"]),
    "scripts/run_music.gd:follow_siege_music": ("Music", "A siege: the castle's theme over the battle music",
                                              ["data/siege.json:music.siege"]),
    "scripts/run.gd:_on_castle_taken": ("Music", "An enemy castle is taken", ["data/siege.json:music.won"]),
    "scripts/run_music.gd:play_ending": ("Music", "Victory or Defeat",
                                         ["data/feel.json:combat_music.victory", "data/feel.json:combat_music.defeat"]),
    "ui/prison_show.gd:_ready": ("Music", "Prison: the show's jingle",
                                 ["data/map_objects.json:objects.*.effect.jingles.*.music"]),
}
_lock = threading.Lock()


# ---------------------------------------------------------------- what makes each sound

def known(asset_map: dict, has=None) -> dict:
    """{sound id: where it comes from}, from the asset map and the game's own
    files. has(name) says whether the install has a sound; without it every
    creature sound the map names counts."""
    ids: dict = {}
    for number, job in enumerate(asset_map["jobs"]):
        if job.get("type") == "sounds":
            for asset_id, name in job["items"].items():
                ids[asset_id] = {"kind": "sound", "job": number, "name": name + ".wav"}
        elif job.get("type") == "music":
            for asset_id, name in job["items"].items():
                ids[asset_id] = {"kind": "music", "job": number, "name": name + ".mp3"}
        elif job.get("type") == "animations" and "sound_prefix" in job:
            for key, item in job["items"].items():
                if "sound" not in item and "sounds" not in item:
                    continue
                for action, suffix in job["sound_suffixes"].items():
                    default = f"{item.get('sound', '')}{suffix}.wav"
                    own = item.get("sounds", {}).get(action)
                    name = f"{own}.wav" if own else default
                    if own or has is None or has(name):
                        ids[f"{job['sound_prefix']}{key}/{action}"] = {
                            "kind": "sound", "job": number, "item": key, "action": action, "name": name,
                            "default": default}
    rules = read(REPO / "data" / "balance.json").get("audio", {})
    for asset_id, mix in rules.get("mixes", {}).items():
        ids[asset_id] = {"kind": "mix", "layers": [layer["id"] for layer in mix.get("layers", [])]}
    for root in OWN_ROOTS:
        for file in sorted(root.rglob("*")) if root.is_dir() else []:
            if file.suffix in EXTENSIONS:
                asset_id = file.relative_to(root).with_suffix("").as_posix()
                ids.setdefault(asset_id, {"kind": "own", "file": file.relative_to(REPO).as_posix()})
    return ids


def _creature_sound_job(asset_map: dict, asset_id: str):
    """(job number, item, action) of the animations item that would make a
    creature's sound, or None."""
    for number, job in enumerate(asset_map["jobs"]):
        prefix = job.get("sound_prefix")
        if job.get("type") != "animations" or not prefix or not asset_id.startswith(prefix):
            continue
        key, _, action = asset_id[len(prefix):].partition("/")
        if key in job["items"] and action in job.get("sound_suffixes", {}):
            return number, key, action
    return None


# ---------------------------------------------------------------- where the game plays them

def _path_regex(pattern: str) -> re.Pattern:
    """A data path or sound id pattern: "*" is one step (between dots, or slashes)."""
    sep = "/" if "/" in pattern else "."
    return re.compile("^" + re.escape(pattern).replace(r"\*", f"[^{re.escape(sep)}]+") + "$")


def _walk(value, path: list, out: list) -> None:
    """Every leaf of a JSON value as (path, value), _meta left out."""
    if isinstance(value, dict):
        for key, each in value.items():
            if key != "_meta":
                _walk(each, path + [key], out)
    elif isinstance(value, list):
        for i, each in enumerate(value):
            _walk(each, path + [i], out)
    else:
        out.append((path, value))


def _label(data, path: list) -> str:
    """Words for where in a data file a value is: the names of the entries on
    its way ("Windmill"), and the field."""
    words, at = [], data
    for step in path[:-1]:
        at = at[step]
        if isinstance(step, int) and isinstance(at, dict) and (at.get("name") or at.get("id")):
            words.append(str(at.get("name") or at.get("id")))
    last = path[-1]
    words.append(f"{path[-2]} {last + 1}" if isinstance(last, int) and len(path) > 1 else str(last))
    return " · ".join(words)


def _get(value, dotted: str):
    """A value by its dotted path ("a.b.c"), None where it isn't."""
    for step in dotted.split("."):
        value = value.get(step) if isinstance(value, dict) else None
    return value


def data_values(selector: str, cache: dict) -> list:
    """[(value, label)] of a "data/<file>:<path>[?key=value]" selector."""
    file, _, rest = selector.partition(":")
    pattern, _, keep = rest.partition("?")
    if file not in cache:
        cache[file] = read(REPO / file)
    data = cache[file]
    regex = _path_regex(pattern)
    found = []
    values: list = []
    _walk(data, [], values)
    for path, value in values:
        if not isinstance(value, str) or not regex.match(".".join(map(str, path))):
            continue
        if keep:
            key, equal, wanted = re.match(r"([\w.]+)(!?=)(.*)", keep).groups()
            first = next(i for i, step in enumerate(path) if isinstance(step, int))
            entry = data
            for step in path[:first + 1]:
                entry = entry[step]
            if (str(_get(entry, key)) == wanted) != (equal == "="):
                continue
        found.append((value, _label(data, path)))
    return found


def _scripts():
    """The game's scripts that may call AudioDB (AudioDB and the console's commands left out)."""
    for folder in CODE_DIRS:
        for file in sorted((REPO / folder).rglob("*.gd")) if (REPO / folder).is_dir() else []:
            if file.name not in ("audio_db.gd", "debug_console.gd", "game_commands.gd"):
                yield file


def calls() -> list:
    """Every AudioDB call that plays something: {key, where, ids} with the
    sound ids (or id patterns) its own text names."""
    texts = {file: file.read_text(encoding="utf-8").splitlines() for file in _scripts()}
    consts: dict = {}  # every script's string consts, by name
    for lines in texts.values():
        for line in lines:
            match = CONST.match(line)
            if match:
                consts.setdefault(match.group(1), match.group(2))
    found = []
    for file, lines in texts.items():
        own = {m.group(1): m.group(2) for m in map(CONST.match, lines) if m}
        function = ""
        for number, line in enumerate(lines, 1):
            match = FUNC.match(line)
            if match:
                function = match.group(1)
            match = CALL.search(line)
            if not match or match.group(2).startswith(("{})", '"")')):
                continue
            expression = match.group(2)
            texts_named = LITERAL.findall(expression)
            for name in re.findall(r"\b([A-Z][A-Z0-9_]{2,})\b", expression):
                texts_named += LITERAL.findall(own.get(name) or consts.get(name, ""))
            ids = []
            for text in texts_named:
                if not SOUND_ID.match(text):
                    continue
                pattern = re.sub(r"%(?:0?\d+)?[sd]", "*", text)
                # "music/town/" + id: one more part of an id.
                if pattern.endswith(("/", "_")):
                    pattern += "*"
                ids.append(pattern)
            relative = file.relative_to(REPO).as_posix()
            found.append({"key": f"{relative}:{function}", "where": f"{relative}:{number}", "ids": ids})
    return found


def _expand(pattern: str, cache: dict) -> list:
    """[(id, label)] of "prefix/{data/<file>:<path>}" (one id per value found)."""
    match = re.match(r"^(.*)\{([^}]+)\}(.*)$", pattern)
    if not match:
        return [(pattern, "")]
    return [(match.group(1) + value + match.group(3), label.rsplit(" · ", 1)[0])
            for value, label in data_values(match.group(2), cache)]


def events(ids: dict) -> list:
    """The moments sounds are played at, each with its sounds: {group, when,
    where, rows: [{id, label}]}, in the order of GROUPS."""
    cache: dict = {}
    creatures = {c["id"]: c.get("name") or c["id"] for c in read(REPO / "data" / "creatures_h3.json")["creatures"]}
    by_key: dict = {}
    for call in calls():
        group, when, sounds = EVENTS.get(call["key"], ("Other", call["key"].replace(":", " › "), None))
        event = by_key.setdefault(call["key"], {"key": call["key"], "group": group, "when": when, "where": [],
                                                "patterns": sounds if sounds is not None else []})
        event["where"].append(call["where"])
        if sounds is None:
            event["patterns"] += [p for p in call["ids"] if p not in event["patterns"]]
    out = []
    for event in by_key.values():
        rows = []
        for pattern in event.pop("patterns"):
            if pattern.startswith("data/"):
                rows += [{"id": value, "label": label} for value, label in data_values(pattern, cache)]
            elif "{" in pattern:
                rows += [{"id": i, "label": label} for i, label in _expand(pattern, cache)]
            elif "*" in pattern:
                regex = _path_regex(pattern)
                rows += [{"id": i, "label": ""} for i in sorted(ids) if regex.match(i)]
            else:
                rows.append({"id": pattern, "label": ""})
        seen = set()
        event["rows"] = []
        for row in rows:
            if (row["id"], row["label"]) in seen:
                continue
            seen.add((row["id"], row["label"]))
            event["rows"].append(row)
        out.append(event)
    # What a built sound is made of.
    mixes = [{"id": layer, "label": f"part of {asset_id}"} for asset_id, info in ids.items() if info["kind"] == "mix"
             for layer in info["layers"]]
    if mixes:
        out.append({"key": "audio.mixes", "group": "Music", "when": "Parts of a sound built from others "
                    "(audio.mixes in data/balance.json)", "where": ["data/balance.json"], "rows": mixes})
    reached = {row["id"] for event in out for row in event["rows"]}
    left = [{"id": i, "label": ""} for i in sorted(ids) if i not in reached]
    if left:
        out.append({"key": "unreached", "group": "Other", "when": "Played by nothing found in the code or data",
                    "where": [], "rows": left})
    for event in out:
        for row in event["rows"]:
            parts = row["id"].split("/")
            if not row["label"] and parts[:2] == ["sfx", "creature"] and len(parts) == 4:
                row["label"] = f"{creatures.get(parts[2], parts[2])} · {parts[3]}"
    out.sort(key=lambda e: GROUPS.index(e["group"]))
    return out


# ---------------------------------------------------------------- the page's data

def _now_file(asset_id: str):
    """The file the game plays for an id now, as AudioDB looks for it."""
    for root in [ART, *OWN_ROOTS]:
        for ext in EXTENSIONS:
            file = root / (asset_id + ext)
            if file.is_file():
                return file
    return None


def _install() -> dict:
    """The install's sounds and music, and where the Assets tab says each one is."""
    game = assets_page._game()
    sounds = sorted({name for archive in game.archives["sounds"] for name in archive.entries if name.endswith(".wav")})
    folder = importer.child(game.folder, game.music_dir)
    music = sorted(p.name for p in folder.iterdir() if p.suffix.lower() == ".mp3") if folder.is_dir() else []
    # Where the Assets tab says each file is ("Data/Heroes3.snd"): its stars name a file as <where>/<name>.
    where = {}
    for archive in game.archives["sounds"]:
        label = archive.path.relative_to(game.folder).as_posix()
        for name in archive.entries:
            where.setdefault(name.lower(), label)
    if folder.is_dir():
        # The folder's name as it is on disk, as the Assets tab finds it (the map's may differ in case).
        label = next((p.name for p in folder.parent.iterdir() if p.name.lower() == folder.name.lower()), folder.name)
        if folder.parent != game.folder:
            label = folder.parent.relative_to(game.folder).as_posix() + "/" + label
        where.update({name.lower(): label for name in music})
    return {"sounds": sounds, "music": music, "where": where}


def state() -> dict:
    """The page's data: the moments with their sounds, what each id is now, and the
    install's choice."""
    asset_map = importer.load_map()
    with _lock:
        game = assets_page._game()
        ids = known(asset_map, lambda name: game.has("sounds", name))
        install = _install()
    listed = events(ids)
    for event in listed:
        for row in event["rows"]:
            ids.setdefault(row["id"], {"kind": "none"})
    for asset_id, info in ids.items():
        file = _now_file(asset_id)
        info["now"] = bool(file)
        if file is not None and file.suffix == ".wav":
            info["seconds"] = assets_page._wav_seconds(file)
        if info["kind"] == "none":
            # What a chosen sound would go in: a creature's own animations item, else the sounds job.
            info["music"] = asset_id.startswith("music/")
    return {"events": listed, "ids": ids, "install": install, "version": asset_map["version"], "stamp": file_stamp(MAP)}


def apply(asset_map: dict, changes: dict) -> list:
    """Puts each {sound id: install file name} into the map; the errors."""
    ids = known(asset_map)
    errors = []
    jobs = asset_map["jobs"]
    sounds = next((job for job in jobs if job.get("type") == "sounds"), None)
    music = next((job for job in jobs if job.get("type") == "music"), None)
    for asset_id, name in changes.items():
        info = ids.get(asset_id, {"kind": "none"})
        is_music = name.lower().endswith(".mp3")
        # The boss tune is one of the install's sounds, not its music: it stays a WAV,
        # which the game would go on finding before an MP3 of the same id.
        wants_music = info["kind"] == "music" or info["kind"] == "none" and asset_id.startswith("music/")
        stem = name.rsplit(".", 1)[0]
        if info["kind"] in ("mix", "own"):
            errors.append(f"{asset_id} isn't the install's: it is {'built from other sounds' if info['kind'] == 'mix' else 'the game’s own file'}.")
        elif is_music != wants_music:
            errors.append(f"{asset_id}: {'music' if wants_music else 'a sound'} takes "
                          f"{'an MP3' if wants_music else 'a WAV'}, not {name}.")
        elif is_music:
            music["items"][asset_id] = stem
        elif info["kind"] == "sound" and "item" in info or _creature_sound_job(asset_map, asset_id):
            number, key, action = (info["job"], info["item"], info["action"]) if "item" in info \
                else _creature_sound_job(asset_map, asset_id)
            item = jobs[number]["items"][key]
            own = item.setdefault("sounds", {})
            if f"{item.get('sound', '')}{jobs[number]['sound_suffixes'][action]}.wav" == name:
                own.pop(action, None)
            else:
                own[action] = stem
            if not own:
                item.pop("sounds")
        else:
            sounds["items"][asset_id] = stem
    return errors


def write_map(path, new: dict) -> list:
    """Writes the changed map, every byte of the file but the changed values as
    it was (its long lines are packed by hand): a value takes the place of the
    old, an object on one line is written anew on one line, new keys of an
    object on several lines go after its last, one a line."""
    text = path.read_bytes().decode("utf-8")
    old = json.loads(text)
    _seen, spans, keys = _parse(text)
    edits = []

    def diff(was, now, where: tuple) -> None:
        if was == now:
            return
        start, end = spans[where]
        if isinstance(was, dict) and isinstance(now, dict) and set(was) <= set(now) and was \
                and "\n" in text[start:end]:
            for key in was:
                diff(was[key], now[key], where + (key,))
            last = where + (list(was)[-1],)
            line = text.rfind("\n", 0, keys[last]) + 1
            indent = text[line:keys[last]]
            added = "".join(f",\n{indent}{json.dumps(key)}: {json.dumps(now[key], ensure_ascii=False)}"
                            for key in now if key not in was)
            if added:
                edits.append((spans[last][1], spans[last][1], added))
        elif isinstance(was, list) and isinstance(now, list) and len(was) == len(now) and "\n" in text[start:end]:
            for index, each in enumerate(was):
                diff(each, now[index], where + (index,))
        else:
            edits.append((start, end, json.dumps(now, ensure_ascii=False)))

    diff(old, new, ())
    for start, end, replacement in sorted(edits, reverse=True):
        text = text[:start] + replacement + text[end:]
    if json.loads(text) != new:
        return [f"{path.name}: the changes couldn't be put in its text as they are; nothing was written."]
    path.write_bytes(text.encode("utf-8"))
    return []


def save(body: dict) -> object:
    """Puts the chosen install sounds in asset_map.json (its version raised) and converts
    them at once, so the game has them before the next import."""
    if body.get("stamp") != file_stamp(MAP):
        return ["tools/importer/asset_map.json was changed on disk since this page loaded. Reload to see it "
                "(your changes here are lost)."]
    changes = body.get("changes", {})
    if not changes:
        return []
    asset_map = read(MAP)
    install = _install()
    names = {name.lower() for name in install["sounds"] + install["music"]}
    for name in changes.values():
        if name.lower() not in names:
            return [f"The install has no {name}."]
    errors = apply(asset_map, changes)
    if errors:
        return errors
    asset_map["version"] += 1
    errors = write_map(MAP, asset_map)
    if errors:
        return errors
    # As the importer writes them, so the game has them without an import.
    written = []
    with _lock:
        game = assets_page._game()
        for asset_id, name in changes.items():
            if name.lower().endswith(".mp3"):
                data, target = game.read_music(name), ART / (asset_id + ".mp3")
            else:
                data, target = importer.to_pcm_wav(game.read("sounds", name)), ART / (asset_id + ".wav")
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(data)
            written.append(asset_id)
    return {"errors": [], "written": written, "version": asset_map["version"]}


def file(path: str):
    """now/<sound id>: what the game plays now; install/<name>: a sound or
    music of the install."""
    from urllib.parse import unquote
    path = unquote(path)
    kind, _, rest = path.partition("/")
    if kind == "now":
        target = _now_file(rest)
        if target is not None:
            return target.read_bytes(), assets_page.TYPES.get(target.suffix, "audio/ogg")
    elif kind == "install":
        try:
            with _lock:
                game = assets_page._game()
                if rest.lower().endswith(".mp3"):
                    return game.read_music(rest), "audio/mpeg"
                if rest.lower().endswith(".wav"):
                    return importer.to_pcm_wav(game.read("sounds", rest)), "audio/wav"
        except importer.ASSET_ERRORS as error:
            return f"Can't play it: {error}".encode("utf-8"), "text/plain; charset=utf-8"
    return None


def problem() -> str:
    """Why the page can't open: as the Assets page's."""
    return assets_page.problem()


TOOL = Tool("sounds", "Sounds", lambda: (COMMON / "sounds_page.html").read_text(encoding="utf-8"), state, save,
            file=file, problem=problem)

if __name__ == "__main__":
    for each in events(known(importer.load_map())):
        print(f"{each['group']:18} {each['when'][:60]:60} {len(each['rows'])}")
