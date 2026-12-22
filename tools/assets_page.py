"""A local page for browsing the art, sound and music: what was imported, what
the game uses, and what the install has that was never imported. A tab of
tools/main_editor.py (python tools/main_editor.py assets).

- Imported: every file in assets/imported/ (pictures, animations, sounds,
  music, fonts, texts), marked by whether the game names it: "used" (its id is
  written in the code or data, or built by the code from the id of an entry in
  data/ the name speaks of, such as "artifact/" + an artifact's id), "maybe" (it fits a name the code builds, such
  as "town/%s/icon/%s" or "ui/creature_big/" + an id) or "unused" (no sign of
  it). A guess from the text of the code, so "maybe" and "unused" are worth a
  look before acting on them. Sure signs come first: "played" when the play
  record or a bot sweep (tools/asset-sweep.ps1) saw it loaded, "used" when the
  game's own data check (tools/validate_data.gd --asset-ids) leads to it.
- Not imported: every file the importer never reads, in every archive of the
  install (also those it doesn't open, such as a mod's) and every loose art,
  sound or music file in it. Found by running the importer's converters without
  writing anything (half a minute), kept in assets/imported/.browser_sources.json
  until the asset map, the importer or its archives change. Archives that can't be read
  (scrambled ones) are named on the page. A map picture among them names what
  was imported for the same object (by OBJECTS.TXT's class and subtype), such as
  an artifact's icon or a creature's battle animation.
- Categories and their groups, for imported and not imported files alike:
  editor_common/asset_groups.js.
- Not in H3 Survivors yet: HoMM3's spells, skills, artifacts, Heroes,
  specialties, creatures and Town buildings the game doesn't use, from the
  data files (tools/unused_content.py).
- Terminology: the names of the game's own systems and what they mean, from
  docs/TERMINOLOGY.md (tools/terminology.py).
- Enabled in H3S: a checkbox for every spell, artifact and creature ability,
  which switches it on or off in the game's data (tools/content_switches.py).
- Rework or rebalance: spells, skills, Hero specialties and creature abilities
  tagged as a reminder to change them, kept in docs/REWORK-TAGS.md
  (tools/rework_tags.py). The other tabs with these entries have the same
  buttons, saved through this tab (editor_common/rework.js).
- Flags: stars on any entry, on the list import, remove or look, with a note,
  kept in user_data/asset_flags.json for a session to act on (tools/asset_flags.py;
  the Sounds tab's stars are the same ones, editor_common/flags.js).

An animation is one entry: its still picture (beside its folder) and its DEF's
mask are parts of it, not entries of their own.

The list is kept on disk in parts, each made again only when what it was read from
changes: the imported files (assets/imported/.browser_imported.json), the install's
(.browser_install.json beside it) and the whole list (user_data/asset_catalog.json).

Previews are made on request from the install or assets/imported/ and served on
this computer only: nothing of the game's is written anywhere new.
"""
import hashlib
import json
import os
import re
import struct
import subprocess
import sys
import threading
import time
import zlib
from functools import lru_cache
from pathlib import Path
from urllib.parse import unquote

import asset_flags
import content_switches
import rework_tags
import terminology
import unused_content
from homm3_names import HOTA_PROGRAMS, PROGRAMS, Names
from page_server import ART, COMMON, REPO, Tool, godot

sys.path.insert(0, str(REPO / "tools" / "importer"))
import import_assets as importer  # noqa: E402
from converters import snake_case  # noqa: E402
from images import Image  # noqa: E402

CACHE = ART / ".browser_sources.json"
# The imported files' facts, and the install's files as HoMM3 names them: the same for
# every checkout, so kept beside the art.
IMPORTED = ART / ".browser_imported.json"
INSTALL = ART / ".browser_install.json"
# The whole list, which follows this checkout's code and data.
CATALOG = REPO / "user_data" / "asset_catalog.json"


def user_folder(project_text: str) -> Path:
    """Godot's folder for the project's user data (user://), as project.godot sets it:
    %APPDATA%/Godot/app_userdata/<name>, or %APPDATA%/<custom_user_dir_name>."""
    appdata = Path(os.environ.get("APPDATA", Path.home()))
    name = re.search(r'^config/name="([^"]+)"', project_text, re.M).group(1)
    custom = re.search(r'^config/custom_user_dir_name="([^"]+)"', project_text, re.M)
    if re.search(r"^config/use_custom_user_dir=true", project_text, re.M):
        return appdata / (custom.group(1) if custom else name)
    return appdata / "Godot" / "app_userdata" / name


# What the game has loaded while played (scripts/asset_use.gd), in the user folder.
LOG = user_folder((REPO / "project.godot").read_text(encoding="utf-8")) / "asset_use.json"
# What the bot and the window tools loaded (tools/asset-sweep.ps1), one file a run, in this checkout.
BOT_LOGS = REPO / "user_data" / "asset_use"
# Every asset id the data leads to, as the game's own check lists them (tools/validate_data.gd
# --asset-ids), kept until the data or the check changes.
DATA_IDS = REPO / "user_data" / "data_asset_ids.json"
DATA_CHECK = "what the data leads to (scripts/data_references.gd)"
SKIP_TOP = {"shot", "siege_preview"}
CODE_DIRS = ["scripts", "ui", "scenes", "autoload", "src", "game"]
ID_LIKE = re.compile(r"^[a-z0-9_%./-]+$")
WORD = re.compile(r"^[a-z][a-z0-9_]*$")
LITERAL = re.compile(r'"((?:[^"\\\n]|\\.)*)"')
# const ART := "ui/lobby", and ART + "/flag" in the same script.
STRING_CONST = re.compile(r'^\s*const\s+([A-Z][A-Z0-9_]*)\s*(?::\s*String\s*)?:?=\s*"([^"\\\n]*)"\s*(?:#.*)?$')
CONST_JOIN = re.compile(r'\b([A-Z][A-Z0-9_]*)\s*\+\s*"([^"\\\n]*)"')
FUNC = re.compile(r"^\s*(?:static\s+)?func\s+(\w+)\s*\(")
# An expression that can only be one of its words: "a", or "a" if ... else "b".
ONLY_WORDS = re.compile(r'"[^"\\\n]*"(?:\s+if\s+.+?\s+else\s+"[^"\\\n]*")*')
CALL = re.compile(r"(?:[\w.]+\.)?(\w+)\(\)")
PLACEHOLDER = re.compile(r"%(?:0?\d+)?[sd]")
KINDS = {".png": "picture", ".wav": "sound", ".mp3": "music", ".fnt": "font", ".json": "text"}
RAW_KINDS = {"def": "animation", "pcx": "picture", "bmp": "picture", "png": "picture", "wav": "sound",
             "mp3": "music", "smk": "video", "bik": "video", "txt": "text", "fnt": "font"}
# Loose files in the install worth showing (its maps, saves and programs are not).
LOOSE = {"def", "pcx", "bmp", "png", "wav", "mp3", "smk", "bik", "fnt", "msk"}
# What a DEF holds, by the type in its header.
DEF_TYPES = {0x40: "spell", 0x41: "sprite", 0x42: "creature", 0x43: "map object", 0x44: "map hero",
             0x45: "terrain", 0x46: "cursor", 0x47: "interface", 0x48: "sprite frame", 0x49: "battle hero"}
# The better of two statuses, for an entry made of several files.
RANK = {"unused": 0, "maybe": 1, "used": 2, "played": 3}
# Kinds checked against what HoMM3 itself names (its texts and fonts are not art).
JUDGED = {"picture", "animation", "sound", "music", "video", "font"}
# Seconds after the hub starts until the catalog is made ready: the first tab answers first.
WARM_UP_AFTER = 3.0
_lock = threading.Lock()
_catalog = None
_catalog_keys: dict = {}  # what the catalog was made from (_keys)
_install = None
_sources: list = []  # what raw/<n>/ reads from: archives and Loose folders, None until _source() opens it
_places: list = []  # where each of _sources is: {"path", "files": a Loose folder's file names, else None}
_unreadable: list = []


# ---------------------------------------------------------------- what the importer reads

def _stamp() -> str:
    """The asset map's version and the importer's code stamp: a change means the install
    catalog must be read again."""
    asset_map = importer.load_map()
    return f"{asset_map.get('version')}-{importer.code_stamp()}"


def _game():
    """The HoMM3 install, opened once."""
    global _install
    if _install is None:
        asset_map = importer.load_map()
        _install = importer.Game(importer.find_game(None, asset_map), asset_map)
    return _install


def _stat(path: Path) -> str:
    """A file's size and time, "-" when there is none."""
    try:
        found = path.stat()
    except OSError:
        return "-"
    return f"{found.st_size}:{found.st_mtime_ns}"


def _digest(parts) -> str:
    return hashlib.sha1("\n".join(map(str, parts)).encode("utf-8")).hexdigest()


def _write_json(path: Path, value) -> None:
    """Writes a kept file whole or not at all: two hubs may share it."""
    path.parent.mkdir(parents=True, exist_ok=True)
    part = path.with_name(f"{path.name}.{os.getpid()}.part")
    part.write_text(json.dumps(value), encoding="utf-8")
    try:
        part.replace(path)
    except OSError:  # another hub is reading it: it is made again next time
        part.unlink(missing_ok=True)


def _kept(path: Path, key) -> dict:
    """What was kept at path under this key, or {}."""
    try:
        found = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return {}
    return found if isinstance(found, dict) and found.get("key") == key else {}


def _code_files() -> list:
    """The scripts and scenes searched for asset names."""
    files = []
    for folder in [REPO / name for name in CODE_DIRS] + [REPO]:
        if folder.is_dir():
            files += [file for file in (folder.rglob("*") if folder != REPO else folder.glob("*"))
                      if file.suffix in (".gd", ".tscn", ".tres") and not {"test", "tools", "addons", ".godot"} & set(file.parts)]
    return files


def _install_files(game) -> list:
    """The install's files this page reads or reads names from, without _left_out's and
    this game's own install inside the HoMM3 folder."""
    wanted = {"." + ext for ext in LOOSE} | {".lod", ".snd", ".vid", ".h3m"}
    programs = {name.lower() for name in PROGRAMS + HOTA_PROGRAMS}
    art = ART.resolve()
    found = []
    for folder, folders, files in os.walk(game.folder):
        here = Path(folder)
        if importer.INSTALL_MARKER in files or here.resolve() == art:
            folders.clear()
            continue
        for name in files:
            path = here / name
            if here == game.folder and name.lower() in programs or path.suffix.lower() in wanted \
                    and not _left_out(path.relative_to(game.folder).as_posix()):
                found.append(path)
    return sorted(found)


def _keys() -> dict:
    """What each part of the catalog is read from, as fingerprints: a part whose key is
    the same needs no reading again."""
    game = _game()
    here = Path(__file__).resolve()
    tool = _digest(hashlib.sha1(p.read_bytes()).hexdigest() for p in (here, here.with_name("homm3_names.py")))
    asset_map = importer.load_map()
    importing = _digest([json.dumps(asset_map, sort_keys=True), importer.code_stamp(),
                         importer.install_stamp(game.folder, asset_map)])
    code = _code_files() + sorted((REPO / "data").glob("*.json"))
    logs = [LOG] + (sorted(BOT_LOGS.glob("*.json")) if BOT_LOGS.is_dir() else [])
    return {"importing": importing, "imported": _digest([tool, _stat(ART / importer.REPORT)]),
            "install": _digest([tool, importing, game.folder] + [f"{p}:{_stat(p)}" for p in _install_files(game)]),
            "code and data": _digest(f"{p}:{_stat(p)}" for p in code),
            "play record": _digest(f"{p}:{_stat(p)}" for p in logs)}


def changed() -> list:
    """What changed since the catalog was made, in the words of _keys; [] when nothing did."""
    now = _keys()
    return [name for name in now if _catalog_keys and now[name] != _catalog_keys.get(name)]


def sources(key: str, full: bool = False) -> dict:
    """{"read": install names the importer reads, "made": {file: [names]}}; full runs the
    importer's converters again even when nothing they depend on changed."""
    stamp = _stamp()
    if CACHE.is_file() and not full:
        cached = json.loads(CACHE.read_text(encoding="utf-8"))
        # A file from before it had a key goes by its stamp.
        if cached.get("stamp") == stamp and cached.get("key", key) == key:
            if "key" not in cached:
                _write_json(CACHE, {**cached, "key": key})
            return cached
    asset_map = importer.load_map()
    base = _game()
    reading: list = []

    class Recording(importer.Game):
        def __init__(self):
            self.folder, self.music_dir, self.archives = base.folder, base.music_dir, base.archives

        def read(self, kind, name):
            reading.append(name.lower())
            return super().read(kind, name)

        def read_music(self, name):
            reading.append("music:" + name.lower())
            return super().read_music(name)

    class Nowhere(importer.Output):
        def write(self, relative, data):
            self.files.append(relative)

    output = Nowhere(ART)
    tasks, _missing, _slow, _owners = importer.build_tasks(Recording(), output, list(enumerate(asset_map["jobs"])))
    made: dict = {}
    for _asset_id, work in tasks:
        reading.clear()
        start = len(output.files)
        try:
            work()
        except importer.ASSET_ERRORS:
            pass
        for file in output.files[start:]:
            made.setdefault(file, sorted(set(reading)))
    every = sorted({name for names in made.values() for name in names})
    result = {"stamp": stamp, "key": key, "read": every, "made": made}
    _write_json(CACHE, result)
    return result


# ---------------------------------------------------------------- what the game names

def usage() -> tuple:
    """({literal: [where]}, [(split pattern, literal)], [(prefix, literal)], words,
    {collection: (ids, data file)}) from the game's code and data."""
    found: dict = {}
    words: set = set()
    collections: dict = {}
    # What fills a built name in, each place it is built: [expression or None per
    # placeholder], or None when that place can't be read.
    fills: dict = {}
    functions: dict = {}  # name -> [the expressions it returns, None if one can't be read]
    deep: set = set()  # folders the code adds more than one part to ("ui/puzzle/" + town + "/" + n)

    def add(text: str, where: str) -> None:
        if "/" in text and ID_LIKE.match(text) and not text.startswith(("res:", "user:", "/", ".")):
            found.setdefault(text, []).append(where)
            # "outline/" + id and the like: the folder's name is a word too.
            words.update(p for p in text.split("/") if WORD.match(p))
        elif WORD.match(text):
            words.add(text)

    for file in _code_files():
        lines = file.read_text(encoding="utf-8", errors="replace").splitlines()
        consts = {m.group(1): m.group(2) for m in map(STRING_CONST.match, lines) if m}
        if file.suffix == ".gd":
            _read_functions(lines, functions)
        script = file.relative_to(REPO).as_posix()
        for number, line in enumerate(lines, 1):
            where = f"{script}:{number}"
            for literal in LITERAL.finditer(line):
                text = literal.group(1)
                add(text, where)
                after = line[literal.end():]
                if text.endswith(("/", "_")) and re.match(r"\s*\+", after) \
                        and any("/" in each for each in LITERAL.findall(after)):
                    deep.add(text)
                if "%" in text:
                    args = _format_args(line[literal.end():])
                    fills.setdefault(text, []).append(args)
                    # A script's const among the fills is part of the name: "%s%s/%02d" % [ART, ...].
                    built = _with_consts(text, args, consts)
                    if built:
                        add(built[0], where)
                        fills.setdefault(built[0], []).append(built[1])
            for name, value in consts.items():
                if value.endswith(("/", "_")) and re.search(rf"{name}\s*\+.*\"[^\"]*/", line):
                    deep.add(value)
            for name, text in CONST_JOIN.findall(line):
                if name in consts:
                    add(consts[name] + text, where)
                    if "%" in consts[name] + text:
                        fills.setdefault(consts[name] + text, []).append(None)

    def walk(value, where: str) -> None:
        if isinstance(value, str):
            add(value, where)
            if "%" in value:
                fills.setdefault(value, []).append(None)
            if WORD.match(value):
                words.add(value)
        elif isinstance(value, dict):
            for key, each in value.items():
                if key != "_meta":
                    if WORD.match(key):
                        words.add(key)
                    walk(each, where)
        elif isinstance(value, list):
            for each in value:
                walk(each, where)

    def gather(value, where: str) -> None:
        """A list of entries with ids, such as "artifacts": [{"id": ...}], is a collection."""
        if isinstance(value, dict):
            for key, each in value.items():
                if key == "_meta":
                    continue
                if isinstance(each, list) and each and all(isinstance(e, dict) and isinstance(e.get("id"), str) for e in each):
                    ids, files = collections.setdefault(key, (set(), []))
                    ids.update(e["id"] for e in each)
                    if where not in files:
                        files.append(where)
                gather(each, where)
        elif isinstance(value, list):
            for each in value:
                gather(each, where)

    for file in sorted((REPO / "data").glob("*.json")):
        data = json.loads(file.read_text(encoding="utf-8"))
        walk(data, f"data/{file.name}")
        gather(data, f"data/{file.name}")
    # The importer's own lists the game reads (ui/scenery/catalog.json): the
    # names in them stand for pictures in the same folder.
    for file in ART.rglob("catalog.json"):
        folder = file.parent.relative_to(ART).as_posix()
        names: set = set()

        def collect(value) -> None:
            if isinstance(value, str) and (WORD.match(value) or ID_LIKE.match(value)):
                names.add(value.rsplit("/", 1)[-1])
            elif isinstance(value, dict):
                names.update(k for k in value if WORD.match(k))
                for each in value.values():
                    collect(each)
            elif isinstance(value, list):
                for each in value:
                    collect(each)

        collect(json.loads(file.read_text(encoding="utf-8")))
        for name in names:
            found.setdefault(f"{folder}/{name}", []).append(f"assets/imported/{folder}/catalog.json")
    patterns = []
    prefixes = []
    for text in found:
        if "%" in text:
            patterns.append((text.split("/"), text))
        elif text.endswith(("/", "_")):
            prefixes.append((text, text))
    allowed = {text: [_resolve(args, functions) for args in places] for text, places in fills.items()}
    # Names whose last %s may stand for several parts: built somewhere we can't read
    # (a const, data), or with a "/" in what fills it ("area/" + art).
    deep |= {text for text, places in fills.items()
             if any(args is None or (args and any("/" in each for each in LITERAL.findall(args[-1]))) for args in places)}
    return found, patterns, prefixes, words, collections, allowed, deep


def _with_consts(text: str, args, consts: dict):
    """(the name with the script's string consts put in, the fills left), or None."""
    holders = PLACEHOLDER.findall(text)
    if not args or len(args) != len(holders) or not any(a in consts for a in args):
        return None
    pieces = PLACEHOLDER.split(text)
    out, left = pieces[0], []
    for holder, arg, piece in zip(holders, args, pieces[1:]):
        if holder == "%s" and arg in consts:
            out += consts[arg].replace("%", "%%")
        else:
            out += holder
            left.append(arg)
        out += piece
    return out, left


def _read_functions(lines: list, functions: dict) -> None:
    """What each function of a script returns: its return expressions."""
    name = None
    for line in lines:
        start = FUNC.match(line)
        if start:
            name = start.group(1)
            functions.setdefault(name, [])
        elif line and not line[0].isspace():
            name = None
        elif name and line.strip().startswith("return "):
            functions[name].append(line.strip()[7:].strip())


def _format_args(rest: str):
    """The expressions after `"..." % `: [a, b] or a single one; None when there are none."""
    found = re.match(r"\s*%\s*", rest)
    if not found:
        return None
    rest = rest[found.end():]
    bracket = rest.startswith("[")
    args, current, depth, quoted = [], "", 0, False
    for ch in rest[1:] if bracket else rest:
        if ch == '"':
            quoted = not quoted
        elif not quoted and ch in "([{":
            depth += 1
        elif not quoted and ch in ")]}":
            if depth == 0:
                break
            depth -= 1
        elif not quoted and ch == "," and depth == 0:
            if not bracket:
                break
            args.append(current.strip())
            current = ""
            continue
        current += ch
    args.append(current.strip())
    return args


def _resolve(args, functions: dict):
    """For each placeholder, the only words that can fill it, or None when any can."""
    if args is None:
        return None
    sets = []
    for expression in args:
        words = None
        if ONLY_WORDS.fullmatch(expression):
            words = set(LITERAL.findall(expression))
        else:
            call = CALL.fullmatch(expression)
            returns = functions.get(call.group(1)) if call else None
            if returns and all(ONLY_WORDS.fullmatch(r) for r in returns):
                words = {w for r in returns for w in LITERAL.findall(r)}
        sets.append(words)
    return sets


def _allowed(asset_id: str, text: str, allowed: dict) -> bool:
    """Whether an id can be what the code builds from text, by the words that can fill it."""
    places = allowed.get(text)
    if not places or any(p is None for p in places):
        return True
    holders = PLACEHOLDER.findall(text)
    pieces = PLACEHOLDER.split(text)
    regex = re.escape(pieces[0])
    for i, holder in enumerate(holders):
        regex += (r"(\d+)" if holder.endswith("d") else "(.+)" if i == len(holders) - 1 else "(.+?)") + re.escape(pieces[i + 1])
    match = re.fullmatch(regex, asset_id)
    if not match:
        return True
    values = match.groups()
    return any(len(place) == len(values) and all(w is None or v in w for v, w in zip(values, place))
               for place in places)


def _filled(parts: list, pattern: list) -> list:
    """The parts an id fills in for a pattern's whole %s parts, None if a part
    is only partly built ("knob_%d"); the pattern already fits."""
    if pattern[-1] == "%s" and len(parts) > len(pattern):
        parts = parts[:len(pattern) - 1] + [parts[-1]]
    values = []
    for part, rule in zip(parts, pattern):
        if rule in ("%s", "%d"):
            values.append((part, [p for p in pattern if "%" not in p]))
        elif "%s" in rule:
            return None
        # A part with only numbers built in ("knob_%d") needs no id.
    return values


def _id_source(values: list, collections: dict) -> str:
    """The data file every filled-in part is an entry id of, in the collection the
    name's own words point to ("artifact/" + id: an id of "artifacts"), or ""."""
    files = []
    for value, literals in values:
        pieces = {piece for text in literals for piece in re.split(r"[/_]", text) if piece}
        hits = [where for name, (ids, where) in collections.items()
                if value in ids and any(name in (piece, piece + "s", piece + "es") for piece in pieces)]
        if not hits:
            return ""
        files += [f for f in hits[0] if f not in files]
    return ", ".join(files)


def _fits(parts: list, pattern: list, words: set, deep: bool = True) -> bool:
    """Whether an id's parts fit a name the code builds: a part that is only
    %s or %d stands for one id from data/ (or a number), a part with %s in it
    for anything in that part."""
    # A last %s may stand for a few parts ("outline/" + id), ending in a word.
    if pattern[-1] == "%s" and len(parts) > len(pattern):
        if not deep:
            return False
        rest = parts[len(pattern) - 1:]
        if not all(p in words for p in rest):
            return False
        parts = parts[:len(pattern) - 1] + [rest[-1]]
    if len(parts) != len(pattern):
        return False
    for part, rule in zip(parts, pattern):
        if rule in ("%s", "%d"):
            if part not in words and not part.isdigit():
                return False
        elif "%" in rule:
            body = re.sub(r"%(?:0?\d+)?[sd]", "[^/]*", re.escape(rule).replace("\\%", "%"))
            if not re.fullmatch(body, part):
                return False
        elif part != rule:
            return False
    return True


# Variants the game picks by itself: the player's colour, an upgrade's picture,
# a mirrored one, a numbered frame or piece, a picture button's states.
VARIANT = re.compile(r"(_player\d+|_upgraded|_mirrored|_\d+|_normal|_hover|_pressed|_disabled)$")


def _used(asset_id: str, names: tuple) -> tuple:
    """(status, the name it is known by, the data file whose ids build that name)."""
    best = _named(asset_id, names)
    base = VARIANT.sub("", asset_id)
    # A variant goes with what it varies: as used as the base, if better known.
    while best[0] != "used" and base != asset_id:
        found = _named(base, names)
        if RANK[found[0]] > RANK[best[0]]:
            best = found
        asset_id, base = base, VARIANT.sub("", base)
    return best


def _named(asset_id: str, names: tuple) -> tuple:
    """Whether the code or data names an asset: ("used", the name, where its id comes from),
    ("maybe", the closest name built with it), or ("unused", "", "")."""
    found, patterns, prefixes, words, collections, allowed, deep = names
    for candidate in (asset_id, asset_id + ".png", asset_id + ".wav", asset_id + ".mp3"):
        if candidate in found:
            return "used", candidate, ""
    parts = asset_id.split("/")
    # A sub-folder the code puts in front of a used name ("area/" + art in
    # town/castle/area/blacksmith, of town/castle/blacksmith): used too.
    for i in range(1, len(parts) - 1):
        if parts[i] + "/" in found:
            whole = "/".join(parts[:i] + parts[i + 1:])
            for candidate in (whole, whole + ".png"):
                if candidate in found:
                    return "used", candidate, ""
    fits = []  # (name the code builds, what it fills in)
    # A folder or name start the code adds an id to: "ui/creature_big/" + id,
    # "ui/map_object/hole_" + terrain.
    for prefix, text in prefixes:
        rest = asset_id[len(prefix):]
        # The code adds one part to a folder ("sfx/" + kind), more only when it adds a "/" too.
        if "/" in rest and prefix not in deep:
            continue
        if asset_id.startswith(prefix) and rest and all(p in words or p.isdigit() for p in rest.split("/")):
            fits.append((text, [(rest, [prefix])] if "/" not in rest else None))
    fits += [(text, _filled(parts, pattern)) for pattern, text in patterns
             if _fits(parts, pattern, words, text in deep) and _allowed(asset_id, text, allowed)]
    # Built from entry ids of the data the name speaks of ("artifact/" + an artifact's id): used.
    for text, values in fits:
        if values == [] or values and all(v.isdigit() for v, _ in values):
            return "used", text, "a number the code counts"
        source = _id_source(values, collections) if values else ""
        if source:
            return "used", text, source
    # Otherwise the closest of them: the most written out ("artifact/" + id before "%s/%s").
    if fits:
        return "maybe", max((text for text, _ in fits), key=lambda text: len(re.sub(r"%(?:0?\d+)?[sd]", "", text))), ""
    return "unused", "", ""


# ---------------------------------------------------------------- the catalog

def play_log() -> dict:
    """The files the game has loaded while played, from its log: {files: {file: when},
    since}."""
    if LOG.is_file():
        try:
            data = json.loads(LOG.read_text(encoding="utf-8"))
            return {"files": data.get("files", {}), "since": data.get("since", "")}
        except ValueError:
            pass
    return {"files": {}, "since": ""}


def bot_log() -> dict:
    """{"files": {file: date first seen}, "runs": n} from every run of tools/asset-sweep.ps1."""
    files: dict = {}
    runs = 0
    for log in sorted(BOT_LOGS.glob("*.json")) if BOT_LOGS.is_dir() else []:
        try:
            data = json.loads(log.read_text(encoding="utf-8"))
        except ValueError:
            continue
        runs += 1
        for file, date in data.get("files", {}).items():
            files[file] = min(files.get(file, date), date)
    return {"files": files, "runs": runs}


def data_ids() -> list:
    """Every asset id the data leads to, by the game's own check (a Godot run of
    about five seconds when the data or the check changed); [] when Godot can't run."""
    watched = sorted((REPO / "data").glob("*.json")) + [REPO / "scripts" / "data_references.gd"]
    stamp = ",".join(f"{p.name}:{p.stat().st_mtime_ns}" for p in watched)
    if DATA_IDS.is_file():
        try:
            cached = json.loads(DATA_IDS.read_text(encoding="utf-8"))
            if cached.get("stamp") == stamp:
                return cached["ids"]
        except (ValueError, KeyError):
            pass
    exe = godot()
    if not exe:
        return []
    out = DATA_IDS.with_suffix(".tmp")
    try:
        subprocess.run([exe, "--headless", "--path", str(REPO), "--script", "tools/validate_data.gd", "--",
                        f"--asset-ids={out}"], cwd=REPO, capture_output=True, timeout=120)
        ids = json.loads(out.read_text(encoding="utf-8"))
    except (OSError, subprocess.SubprocessError, ValueError):
        return []
    finally:
        out.unlink(missing_ok=True)
    DATA_IDS.parent.mkdir(parents=True, exist_ok=True)
    DATA_IDS.write_text(json.dumps({"stamp": stamp, "ids": ids}), encoding="utf-8")
    return ids


def _png_size(path: Path) -> tuple:
    """A PNG's width and height, from its header; (0, 0) for another file."""
    with open(path, "rb") as stream:
        head = stream.read(24)
    return struct.unpack(">II", head[16:24]) if head[:8] == b"\x89PNG\r\n\x1a\n" else (0, 0)


def _wav_seconds(path: Path) -> float:
    """How long a PCM WAV plays, from its size and byte rate."""
    with open(path, "rb") as stream:
        head = stream.read(64)
    if head[:4] != b"RIFF":
        return 0.0
    byte_rate = struct.unpack("<I", head[28:32])[0]
    return round((path.stat().st_size - 44) / byte_rate, 2) if byte_rate else 0.0


SYNC = bytes([255])
MP3_RATES = [0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320]


def _mp3_seconds(head: bytes, size: int) -> float:
    """Length from the first frame's bit rate (MPEG-1 Layer III, as the music is)."""
    at = 0
    if head[:3] == b"ID3" and len(head) >= 10:
        at = 10 + ((head[6] & 0x7F) << 21 | (head[7] & 0x7F) << 14 | (head[8] & 0x7F) << 7 | (head[9] & 0x7F))
    at = head.find(SYNC, at)
    while 0 <= at < len(head) - 3:
        if head[at + 1] & 0xE0 == 0xE0:
            rate = (head[at + 2] >> 4) & 0x0F
            if 0 < rate < len(MP3_RATES):
                return round((size - at) * 8 / (MP3_RATES[rate] * 1000), 1)
        at = head.find(SYNC, at + 1)
    return 0.0


def _imported_files(key: str, full: bool) -> list:
    """Every file in assets/imported/ with its size and facts, an animation as one entry;
    from disk while the last import is the same."""
    kept = {} if full else _kept(IMPORTED, key)
    if kept:
        return kept["items"]
    items = []
    animations = {p.parent for p in ART.rglob("meta.json") if (p.parent / "sheet.png").is_file()}
    for file in sorted(ART.rglob("*")):
        relative = file.relative_to(ART).as_posix()
        top = relative.split("/")[0]
        if not file.is_file() or top in SKIP_TOP or file.name.startswith(".") or "/" not in relative \
                or file.suffix == ".part":
            continue
        if file.parent in animations:
            if file.name != "meta.json":
                continue
            folder = file.parent
            asset_id = folder.relative_to(ART).as_posix()
            meta = json.loads(file.read_text(encoding="utf-8"))
            groups = {name: len(group.get("frames", [])) for name, group in meta.items() if isinstance(group, dict)}
            w, h = next((tuple(g.get("size", (0, 0))) for g in meta.values() if isinstance(g, dict)), (0, 0))
            still = folder.parent / (folder.name + ".png")
            item = {"id": asset_id, "kind": "animation", "w": w, "h": h, "frames": sum(groups.values()),
                    "groups": groups, "bytes": (folder / "sheet.png").stat().st_size + file.stat().st_size,
                    "still": f"{asset_id}.png" if still.is_file() else f"{asset_id}/sheet.png",
                    "files": [f"{asset_id}/meta.json", f"{asset_id}/sheet.png"]}
        else:
            kind = KINDS.get(file.suffix, "other")
            item = {"id": relative.rsplit(".", 1)[0], "kind": kind, "bytes": file.stat().st_size,
                    "ext": file.suffix[1:], "files": [relative]}
            if kind == "picture":
                item["w"], item["h"] = _png_size(file)
            elif kind == "sound":
                item["seconds"] = _wav_seconds(file)
            elif kind == "music":
                with open(file, "rb") as stream:
                    item["seconds"] = _mp3_seconds(stream.read(65536), item["bytes"])
        items.append(item)
    _write_json(IMPORTED, {"key": key, "items": items})
    return items


def catalog(rescan: bool = False, full: bool = False) -> dict:
    """Every imported asset with its size, use, whether it was played and what it was made
    from, and what the install has besides. Made once; rescan makes again the parts whose
    files changed, full every part."""
    global _catalog, _catalog_keys
    with _lock:
        if _catalog is not None and not rescan and not full:
            return _catalog
        keys = _keys()
        whole = {} if full else _kept(CATALOG, keys)
        if whole:
            _open_places(whole["places"], whole["catalog"]["unreadable"])
            _catalog, _catalog_keys = whole["catalog"], keys
            return _catalog
        names = usage()
        # What the data leads to counts as written in the data.
        data_leads_to = data_ids()
        for asset_id in data_leads_to:
            names[0].setdefault(asset_id, []).append(DATA_CHECK)
        made = sources(keys["importing"], full)
        played = play_log()
        bot = bot_log()
        items = _imported_files(keys["imported"], full)
        for item in items:
            files = item["files"]
            item["status"], item["named_as"], item["id_from"] = _used(item["id"], names)
            seen = sorted(played["files"].get(f, "") for f in files if f in played["files"])
            by_bot = sorted(bot["files"].get(f, "") for f in files if f in bot["files"])
            if seen:
                item["status"], item["seen"] = "played", seen[0]
            elif by_bot:
                item["status"], item["seen"], item["seen_by"] = "played", by_bot[0], "bot"
            where = names[0].get(item["named_as"], [])
            item["where"], item["named"] = where[:12], len(where)
            item["origin"] = "HoMM3"
            item["from"] = sorted({s for f in files for s in made["made"].get(f, [])})
            item["top"] = item["id"].split("/")[0]
            item["folder"] = item["id"].rsplit("/", 1)[0]
        items = _fold_stills(items)
        install = _install_half(keys["install"], set(made["read"]), full)
        _mark_homm3(items, install)
        items += install["items"]
        _link_same_things(items)
        # What HoMM3 calls the map object it shows.
        for item in items:
            art = [item["id"]] if item["status"] == "not imported" else item["from"]
            called = next((install["objects"][f] for f in art if f in install["objects"]), "")
            if called and item["kind"] in ("picture", "animation"):
                item["object"] = called
        # An imported animation's DEF type, from the DEF it was made from.
        types = install["def_types"]
        for item in items:
            if "def_type" not in item and item.get("from"):
                item["def_type"] = next((types[f] for f in item["from"] if f in types), "")
        _catalog = {"items": items, "log": {"since": played.get("since", ""), "files": len(played["files"]),
                                            "path": str(LOG), "bot_files": len(bot["files"]), "bot_runs": bot["runs"]},
                    "unreadable": install["unreadable"]}
        _catalog_keys = keys
        # Without what the data leads to (Godot couldn't run) it is only good for now.
        if data_leads_to:
            _write_json(CATALOG, {"key": keys, "places": install["places"], "catalog": _catalog})
        return _catalog


# ---------------------------------------------------------------- the install's own files

def _fold_stills(items: list) -> list:
    """An imported animation's still picture beside its folder is part of it."""
    animations = {item["id"]: item for item in items if item["kind"] == "animation"}
    kept = []
    for item in items:
        whole = animations.get(item["id"]) if item["kind"] == "picture" else None
        if whole is None:
            kept.append(item)
            continue
        whole["files"] = item["files"] + whole["files"]
        whole["bytes"] += item["bytes"]
        whole["from"] = sorted(set(whole["from"]) | set(item["from"]))
        if RANK.get(item["status"], -1) > RANK.get(whole["status"], -1):
            for key in ("status", "named_as", "id_from", "where", "named", "seen", "seen_by"):
                if key in item:
                    whole[key] = item[key]
    return kept


def _install_half(key: str, read: set, full: bool) -> dict:
    """What depends only on the install and the asset map, from disk while they are the
    same: {"items": the files never read, "def_types": {DEF name: type}, "named": {file the
    importer reads: where HoMM3 names it}, "effects": {file: its battle effect}, "objects":
    {map picture: its object's name in HoMM3}, "places",
    "unreadable"}."""
    kept = {} if full else _kept(INSTALL, key)
    if kept:
        _open_places(kept["places"], kept["unreadable"])
        return kept
    def_types: dict = {}
    items = _install_items(read, def_types)
    result = {"key": key, "items": items, "def_types": def_types, "objects": _object_names(_game()), **_homm3_names(items, read),
              "places": list(_places), "unreadable": list(_unreadable)}
    _write_json(INSTALL, result)
    return result


def _homm3_names(items: list, read: set) -> dict:
    """Sets "homm3" on the install's own art and sound: where HoMM3 names it, or ""
    when nothing in HoMM3 does (likely cut content). Of those, "hota" says where
    Horn of the Abyss names it: brought back by HotA, or HotA's own loose file.
    Returns the same of the files the importer reads: {"named", "effects"}."""
    game = _game()
    archives = [s for s in _sources if not isinstance(s, Loose)
                and _origin(s.path.relative_to(game.folder).as_posix()) == "HoMM3"]
    names = Names(game.folder, archives)
    hota = Names(game.folder, [], HOTA_PROGRAMS, maps=False)
    for item in items:
        if item.get("origin") != "HoMM3" or item["kind"] not in JUDGED:
            continue
        # Which spell or ability's battle effect it is in HoMM3, by its program's name for it.
        effect = names.effect_of(item["id"])
        if effect:
            item["homm3_effect"] = effect
        item["homm3"] = names.named(item["id"])
        if not item["homm3"] and hota.named(item["id"]):
            if isinstance(_sources[item["src"]], Loose):
                item["origin"] = "HotA"  # HotA's own music beside HoMM3's
                del item["homm3"]
            else:
                item["hota"] = hota.named(item["id"])
    return {"named": {name: names.named(name.removeprefix("music:")) for name in sorted(read)},
            "effects": {name: effect for name in sorted(read) if (effect := names.effect_of(name))}}


def _mark_homm3(items: list, install: dict) -> None:
    """Sets "homm3" and "homm3_effect" on the imported art and sound, from what they were
    made from."""
    for item in items:
        if item["kind"] not in JUDGED or not item.get("from"):
            continue
        effect = next((install["effects"][f] for f in item["from"] if f in install["effects"]), "")
        if effect:
            item["homm3_effect"] = effect
        # Only the art or sound it was made from: a palette read beside it doesn't count.
        art = [f for f in item["from"] if RAW_KINDS.get(f.rsplit(".", 1)[-1]) in JUDGED]
        if art:
            item["homm3"] = next((w for w in (install["named"].get(f, "") for f in art) if w), "")


class Loose:
    """A folder of the install read like an archive: file name -> file."""

    def __init__(self, path: Path, files: list):
        self.path = path
        self.entries = {f.name.lower(): f for f in files}

    def read(self, name: str) -> bytes:
        return self.entries[name.lower()].read_bytes()


def _head(source, stream, name: str, length: int) -> bytes:
    """The first bytes of an entry, unpacked, without reading all of it."""
    if isinstance(source, Loose):
        with open(source.entries[name], "rb") as each:
            return each.read(length)
    offset, size, packed = source.entries[name]
    stream.seek(offset)
    data = stream.read(min(packed or size, length + 256))
    if packed:
        try:
            return zlib.decompressobj().decompress(data, length)
        except zlib.error:
            return b""
    return data[:length]


def _facts(source, stream, name: str, ext: str) -> dict:
    """Size, frames, DEF type or length, from the start of the file."""
    try:
        if ext == "def":
            head = _head(source, stream, name, 16)
            kind, width, height, count = struct.unpack_from("<IIII", head)
            if count > 400:
                return {}
            head = _head(source, stream, name, 784 + 16 * count + 4000)
            groups, at = {}, 784
            for _ in range(count):
                group, frames = struct.unpack_from("<II", head, at)
                at += 16 + 17 * frames
                if frames:
                    groups[str(group)] = frames
            return {"w": width, "h": height, "frames": sum(groups.values()), "groups": groups,
                    "def_type": DEF_TYPES.get(kind, hex(kind))}
        if ext == "pcx":
            _size, width, height = struct.unpack_from("<III", _head(source, stream, name, 12))
            return {"w": width, "h": height} if width < 10000 and height < 10000 else {}
        if ext == "bmp":
            head = _head(source, stream, name, 26)
            if head[:2] == b"BM":
                width, height = struct.unpack_from("<ii", head, 18)
                return {"w": width, "h": abs(height)}
        if ext == "png":
            head = _head(source, stream, name, 24)
            if head[:8] == b"\x89PNG\r\n\x1a\n":
                width, height = struct.unpack(">II", head[16:24])
                return {"w": width, "h": height}
        if ext == "mp3":
            size = source.entries[name].stat().st_size if isinstance(source, Loose) else source.entries[name][1]
            return {"seconds": _mp3_seconds(_head(source, stream, name, 65536), size)}
        if ext == "wav":
            head = _head(source, stream, name, 64)
            size = source.entries[name].stat().st_size if isinstance(source, Loose) else source.entries[name][1]
            if head[:4] == b"RIFF":
                byte_rate = struct.unpack_from("<I", head, 28)[0]
                return {"seconds": round((size - 44) / byte_rate, 2)} if byte_rate else {}
    except (struct.error, OSError):
        pass
    return {}


def _origin(relative: str) -> str:
    """Whose files these are: the game's own, a mod's or other."""
    text = relative.lower()
    if text.startswith("_hd3_data") or "/hd_" in "/" + text:
        return "HD mod"
    if text.startswith(("data/", "mp3")):
        return "HoMM3"
    return "Other"


def _left_out(relative: str) -> bool:
    """Horn of the Abyss's files, which are never opened: its makers ask that its
    art and sound not be used. Its music lies loose with HoMM3's, named after
    its Towns, terrains and campaign."""
    text = relative.lower()
    return "hota" in text or (text.startswith("mp3/") and any(
        name in text.rsplit("/", 1)[-1]
        for name in ("cove", "factory", "bulwark", "highlands", "wasteland", "dargem")))


def _find_sources(game) -> None:
    """Every archive in the install (the importer's first, in its order) and
    every folder holding loose art, sound or music, but none of _left_out's."""
    _read.cache_clear()
    _sources.clear()
    _unreadable.clear()
    opened = set()
    for archives in game.archives.values():
        for archive in archives:
            _sources.append(archive)
            opened.add(archive.path.resolve())
    loose: dict = {}
    for path in _install_files(game):
        ext = path.suffix.lower()
        if ext in (".lod", ".snd", ".vid") and path.resolve() not in opened:
            try:
                archive = importer.open_archive(path)
            except (importer.ArchiveError, struct.error, OSError, ValueError) as error:
                _unreadable.append(f"{path.relative_to(game.folder).as_posix()} ({error})")
                continue
            if archive.entries:
                _sources.append(archive)
        elif ext[1:] in LOOSE:
            loose.setdefault(path.parent, []).append(path)
    for folder, files in loose.items():
        _sources.append(Loose(folder, files))
    _places[:] = [{"path": str(s.path), "files": [f.name for f in s.entries.values()] if isinstance(s, Loose) else None}
                  for s in _sources]


def _open_places(places: list, unreadable: list) -> None:
    """_find_sources from what was kept: the same places in the same order, as raw/<n>/
    counts them, each opened when first asked for."""
    _read.cache_clear()
    _places[:] = places
    _sources[:] = [None] * len(places)
    _unreadable[:] = unreadable


def _source(index: int):
    """The archive or folder raw/<index>/ reads from."""
    if _sources[index] is None:
        place = _places[index]
        path = Path(place["path"])
        _sources[index] = importer.open_archive(path) if place["files"] is None \
            else Loose(path, [path / name for name in place["files"]])
    return _sources[index]


def _install_items(read: set, def_types: dict) -> list:
    """Every file of the install's archives and folders the importer never reads;
    def_types gets the type of every DEF in the importer's archives."""
    game = _game()
    _find_sources(game)
    music = importer.child(game.folder, game.music_dir).resolve()
    primary = {a.path for archives in game.archives.values() for a in archives}
    items, taken = [], set()
    for index, source in enumerate(_sources):
        label = source.path.relative_to(game.folder).as_posix()
        is_primary = source.path in primary
        is_music = isinstance(source, Loose) and source.path.resolve() == music
        stream = None if isinstance(source, Loose) else open(source.path, "rb")
        try:
            masks = {}
            for name in sorted(source.entries):
                ext = name.rsplit(".", 1)[-1] if "." in name else ""
                if is_primary and ext == "def":
                    facts = _facts(source, stream, name, ext)
                    def_types.setdefault(name, facts.get("def_type", ""))
                was_read = ("music:" + name if is_music else name) in read
                # The game reads the first archive holding a name; a later copy is a spare.
                if was_read and (is_primary or is_music) or is_primary and name in taken:
                    continue
                if is_primary:
                    taken.add(name)
                base = name.rsplit(".", 1)[0]
                if ext == "msk" and (base + ".def") in source.entries:
                    masks[base + ".def"] = name
                    continue
                if ext == "msk" and (base + ".def") in read:
                    continue
                size = source.entries[name].stat().st_size if isinstance(source, Loose) else source.entries[name][1]
                item = {"id": name, "kind": RAW_KINDS.get(ext, "other"), "status": "not imported", "bytes": size,
                        "ext": ext, "top": label, "folder": label, "src": index, "origin": _origin(label),
                        "from": [], "files": [], "where": []}
                item.update(facts if is_primary and ext == "def" else _facts(source, stream, name, ext))
                if ext == "def" and item.get("frames") == 1:
                    item["kind"] = "picture"
                items.append(item)
            for item in items:
                if item.get("src") == index and item["id"] in masks:
                    item["parts"] = [masks[item["id"]]]
        finally:
            if stream:
                stream.close()
    return items


# ---------------------------------------------------------------- the same thing, imported from another file

# HoMM3's object classes whose subtype says which artifact, creature or resource.
ARTIFACT, MONSTER, RESOURCE, SPELL_SCROLL = 5, 54, 79, 93
# The tables that name the subtypes of some classes: {class: (table, rows before the names)}.
SUBTYPE_NAMES = {ARTIFACT: ("artraits.txt", 2), 17: ("crgen1.txt", 0), 20: ("crgen4.txt", 0), 53: ("minename.txt", 0),
                 MONSTER: ("crtraits.txt", 2), RESOURCE: ("restypes.txt", 0), 98: ("towntype.txt", 0)}
SPELL_SCROLL_ARTIFACT = 1  # the Spell Scroll's row in artraits.txt
# Scenery classes: their subtype doesn't tell one thing from another (every tree
# is class 118, subtype 0), so their pictures aren't tied to each other.
SCENERY = set(range(116, 162)) | set(range(177, 212)) | set(range(222, 232))
SAME_SHOWN = 8  # the most ids named for one file


def _table_names(game, table: str, skip: int) -> list:
    """The first column of a game text table, as the importer's ids spell it."""
    return [snake_case(name) for name in _first_column(game, table, skip)]


def _first_column(game, table: str, skip: int) -> list:
    """The first column of a game text table, without its empty rows."""
    rows = game.read("bitmaps", table).decode("cp1252").split("\r\n")[skip:]
    return [r.split("\t")[0].strip() for r in rows if r.split("\t")[0].strip()]


def _object_names(game) -> dict:
    """{a map picture's DEF: what HoMM3 calls its object}: the class by OBJNAMES.TXT (a line a
    class, by its number), after the subtype's own name where a table has it: "Basilisk Pit
    (Creature Generator 1)". A class with no name is left out."""
    try:
        objects = _objects(game)
        classes = [line.split("\t")[0].strip() for line in game.read("bitmaps", "objnames.txt").decode("cp1252").split("\r\n")]
    except importer.ASSET_ERRORS:
        return {}
    subtypes = {}
    for kind, (table, skip) in SUBTYPE_NAMES.items():
        try:
            subtypes[kind] = _first_column(game, table, skip)
        except importer.ASSET_ERRORS:
            pass
    found = {}
    for name, (kind, subtype) in objects.items():
        if kind < len(classes) and classes[kind]:
            own = subtypes.get(kind, [])
            found[name] = f"{own[subtype]} ({classes[kind]})" if subtype < len(own) else classes[kind]
    return found


def _objects(game) -> dict:
    """OBJECTS.TXT: map picture's DEF name -> (object class, subtype)."""
    found = {}
    for line in game.read("bitmaps", "objects.txt").decode("latin-1").splitlines()[1:]:
        parts = line.split()
        if len(parts) >= 7 and parts[5].isdigit() and parts[6].isdigit():
            found.setdefault(parts[0].lower(), (int(parts[5]), int(parts[6])))
    return found


def _link_same_things(items: list) -> None:
    """Gives a map picture the importer never reads "same_as": the imported ids
    of the same object (OBJECTS.TXT's class and subtype), whether made from
    another of its map pictures or from an icon or a battle animation (an
    artifact's icon in artifact.def, a creature's battle DEF, a resource's icon)."""
    game = _game()
    try:
        objects = _objects(game)
    except importer.ASSET_ERRORS:
        return
    imported = {item["id"]: item for item in items if item["status"] != "not imported"}
    made_from: dict = {}
    for item in imported.values():
        for name in item.get("from", []):
            made_from.setdefault(name, []).append(item["id"])
    of_key: dict = {}
    for name, key in objects.items():
        of_key.setdefault(key, []).append(name)
    asset_map = importer.load_map()
    jobs = asset_map["jobs"]
    artifacts = next((j for j in jobs if j.get("type") == "named_icons" and j.get("id_prefix") == "artifact/"), None)
    artifact_ids = []
    if artifacts:
        try:
            names = _table_names(game, artifacts["table"], artifacts.get("skip_rows", 0))
            artifact_ids = [artifacts["id_prefix"] + artifacts.get("rename", {}).get(n, n) for n in names]
        except importer.ASSET_ERRORS:
            pass
    try:
        creature_ids = ["creature/" + n for n in _table_names(game, "crtraits.txt", 2)]
    except importer.ASSET_ERRORS:
        creature_ids = []
    resource_ids = {}
    for job in jobs:
        if job.get("type") == "frames" and str(job.get("def", "")).lower() == "resource.def":
            resource_ids = {frame: asset_id for asset_id, frame in job["items"].items()}

    def by_index(ids, index):
        return [ids[index]] if 0 <= index < len(ids) else []

    for item in items:
        if item["status"] != "not imported" or item["id"] not in objects:
            continue
        kind, subtype = objects[item["id"]]
        same = []
        if kind == ARTIFACT:
            same += by_index(artifact_ids, subtype)
        elif kind == SPELL_SCROLL:
            same += by_index(artifact_ids, SPELL_SCROLL_ARTIFACT)
        elif kind == MONSTER:
            same += by_index(creature_ids, subtype)
        elif kind == RESOURCE and subtype in resource_ids:
            same.append(resource_ids[subtype])
        if kind not in SCENERY:
            for other in of_key[(kind, subtype)]:
                if other != item["id"]:
                    same += made_from.get(other, [])
        same = [i for i in dict.fromkeys(same) if i in imported]
        if same:
            item["same_as"] = [{"id": i, "status": imported[i]["status"]} for i in same[:SAME_SHOWN]]
            item["same_more"] = max(0, len(same) - SAME_SHOWN)


# ---------------------------------------------------------------- previews of the install's files

# The strip of one group's frames, side by side, kept no wider than this.
STRIP_WIDTH = 16384
# The colour HoMM3 leaves out when it draws a picture.
SEE_THROUGH = bytes((0, 255, 255))


@lru_cache(maxsize=64)
def _read(index: int, name: str) -> bytes:
    return _source(index).read(name)


@lru_cache(maxsize=4000)
def _decoded(path: str):
    """raw() for a picture drawn from a DEF or PCX, kept: the list asks for the same
    ones each time it is drawn. A rescan forgets them."""
    return raw(path)


def _bmp(data: bytes):
    """An uncompressed BMP of 8, 24 or 32 bits as an Image with HoMM3's cyan see-through;
    None for any other, which the browser then draws as it is."""
    if len(data) < 54 or data[:2] != b"BM":
        return None
    start, header, width, height, _planes, bits, packed = struct.unpack_from("<IIiiHHI", data, 10)
    step, tall = (width * bits // 8 + 3) // 4 * 4, abs(height)
    if packed or bits not in (8, 24, 32) or header < 40 or width <= 0 or not tall or len(data) < start + step * tall:
        return None
    lines = [data[start + step * row:start + step * row + width * bits // 8] for row in range(tall)]
    body = b"".join(reversed(lines) if height > 0 else lines)
    pixels = bytearray(b"\xff" * (width * tall * 4))
    if bits == 8:
        table = data[14 + header:start].ljust(1024, b"\0")
        blue, green, red = (body.translate(table[channel:1024:4]) for channel in range(3))
    else:
        blue, green, red = (body[channel::bits // 8] for channel in range(3))
    pixels[0::4], pixels[1::4], pixels[2::4] = red, green, blue
    for at, color in enumerate(zip(red, green, blue)):
        if color == tuple(SEE_THROUGH):
            pixels[at * 4 + 3] = 0
    return Image(width, tall, pixels)


def raw(path: str):
    """raw/<source>/<name>/info, .../thumb.png, .../strip/<group>.png (the
    group's frames side by side), .../<group>/<frame>.png, or raw/<source>/<name>
    itself as png, wav, mp3 or text. <source> is the number of an archive or
    folder in _sources."""
    parts = path.split("/")
    if len(parts) < 2 or not parts[0].isdigit() or int(parts[0]) >= len(_sources):
        return None
    source = _source(int(parts[0]))
    name = parts[1].lower()
    if name not in source.entries:
        return None
    data = _read(int(parts[0]), name)
    ext = name.rsplit(".", 1)[-1]
    if ext == "mp3":
        return data, "audio/mpeg"
    if ext == "def":
        sprite = importer.Def(data, name)
        if parts[2:] == ["info"]:
            groups = {str(group): len(offsets) for group, offsets in sprite.groups.items()}
            return json.dumps({"groups": groups}).encode("utf-8"), "application/json"
        colors = importer.sprite_colors(sprite.palette)
        if parts[2:] == ["thumb.png"]:
            group = next((g for g, offsets in sorted(sprite.groups.items()) if offsets), None)
            return (sprite.frame(group, 0, colors).to_png(), "image/png") if group is not None else None
        if len(parts) == 4 and parts[2] == "strip":
            group = int(parts[3].split(".")[0])
            frames = [sprite.frame(group, i, colors) for i in range(len(sprite.groups.get(group, [])))]
            if not frames:
                return None
            width = frames[0].width
            frames = frames[:max(1, STRIP_WIDTH // max(1, width))]
            strip = Image(width * len(frames), max(f.height for f in frames))
            for i, each in enumerate(frames):
                strip.paste(each, i * width, 0)
            return strip.to_png(), "image/png"
        if len(parts) == 4:
            return sprite.frame(int(parts[2]), int(parts[3].split(".")[0]), colors).to_png(), "image/png"
        return None
    if ext == "pcx":
        return importer.decode_pcx(data, name, key=SEE_THROUGH).to_png(), "image/png"
    if ext == "wav":
        return importer.to_pcm_wav(data), "audio/wav"
    if ext in ("txt", "msg"):
        return data.decode("latin-1").encode("utf-8"), "text/plain; charset=utf-8"
    if ext == "bmp":
        picture = _bmp(data)
        return (picture.to_png(), "image/png") if picture else (data, "image/bmp")
    if ext == "png":
        return data, "image/png"
    return None


TYPES = {".png": "image/png", ".wav": "audio/wav", ".mp3": "audio/mpeg", ".json": "application/json",
         ".fnt": "application/octet-stream"}


def file(path: str):
    """The page's other requests: rescan, whether something changed since (fresh), a raw install file, or an imported file; None for
    anything else."""
    path = unquote(path)
    if path == "content":
        return json.dumps(content(), ensure_ascii=False).encode("utf-8"), "application/json"
    if path.startswith("terms/"):
        return terminology.file(path)
    if path == "tags":
        return json.dumps(rework_tags.read_tags()).encode("utf-8"), "application/json"
    if path == "flags":
        return json.dumps({"flags": asset_flags.read_flags()}, ensure_ascii=False).encode("utf-8"), "application/json"
    if path in ("rescan", "rescan/full"):
        catalog(rescan=True, full=path == "rescan/full")
        _decoded.cache_clear()
        return b"{}", "application/json"
    if path == "fresh":
        return json.dumps({"changed": changed()}).encode("utf-8"), "application/json"
    if path.startswith("raw/"):
        picture = path.endswith(".png") or path.lower().endswith(".pcx")
        try:
            return (_decoded if picture else raw)(path[4:])
        except (*importer.ASSET_ERRORS, struct.error, ValueError, KeyError) as error:
            return f"Can't show it: {error}".encode("utf-8"), "text/plain; charset=utf-8"
    if path.startswith("file/"):
        target = (ART / path[5:]).resolve()
        if ART.resolve() in target.parents and target.is_file():
            return target, TYPES.get(target.suffix, "application/octet-stream")
    return None


def content() -> dict:
    """HoMM3's content the game doesn't use yet, what can be switched on or off, the
    rework and rebalance tags, and the terms."""
    switches = content_switches.state()
    return {"content": unused_content.content(), "switches": switches, "tags": rework_tags.state(switches),
            "terms": terminology.terms()}


def save(body: dict) -> list:
    """Writes the changed switches, then the changed tags (body["tags"], as
    rework_tags.problems takes them). Returns the errors; nothing is written when there are some."""
    tags = body.get("tags", {})
    with rework_tags.LOCK:
        errors = rework_tags.problems(tags) or content_switches.save(body)
        if not errors and tags:
            groups = rework_tags.state(content_switches.state())["groups"]
            rework_tags.write(tags, {item["key"]: item["name"] for group in groups for item in group["items"]})
    return errors


def save_flags(body: dict) -> list:
    """Writes flags at once (asset_flags.change), with the catalog's facts when it is ready: a star in
    the Sounds tab doesn't wait for it, and state() fills them in."""
    return asset_flags.change(body, (_catalog or {}).get("items", []))


def warm_up() -> None:
    """Makes the catalog ready a little after the hub starts (tools/main_editor.py runs it
    beside the server), unless it needs the importer's half minute: that waits for the tab."""
    time.sleep(WARM_UP_AFTER)
    if not problem() and _kept(CACHE, _keys()["importing"]):
        catalog()


def state() -> dict:
    """The page's data: the catalog, the game's content, the flags, and this checkout's folder
    (for links that open the code)."""
    found = catalog()
    try:
        flags, broken = asset_flags.refresh(found["items"]), ""
    except (ValueError, KeyError, TypeError) as error:
        flags, broken = {}, f"user_data/{asset_flags.FLAGS_FILE.name} can't be read ({error}): mend or delete it."
    return {**found, **content(), "flags": flags, "flags_broken": broken, "repo": REPO.as_posix()}


def problem() -> str:
    """Why the page can't open (no import, no install), or ""."""
    if not ART.is_dir():
        return "No imported assets (assets/imported/): run the importer first."
    try:
        _game()
    except importer.ImportFailed as error:
        return f"The HoMM3 install wasn't found: {error}"
    return ""


TOOL = Tool("assets", "Assets", lambda: (COMMON / "assets_page.html").read_text(encoding="utf-8"), state,
            save, file=file, posts={"flags": save_flags}, problem=problem,
            stamps=content_switches.stamps)
