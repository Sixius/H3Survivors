"""A local page for the game's windows, a tab of tools/main_editor.py (python
tools/main_editor.py windows): pick a window, see the game's own picture of it,
move its places and change its words.

The picture: tools/window_shot.gd has the game open the window (in a run, on the
Town screen or on its own) and draw it with the page's unsaved changes; the
page asks for a new one a moment after each change and keeps the last until it
comes. It also says what the window shows: each word with its box, and the
code's words it asked UIText for.
- Places: data/window_layouts.json (WindowLayout), drawn over the picture to
  drag: boxes, spots and lines of corners. Only windows whose script asks
  WindowLayout have places.
- Words: each word is traced to where it is written: the code's words (kept
  rewritten in data/ui_texts.json, as the Window texts tab does), or a text in a
  data file, found as it is or as a pattern with %s or %d. Words the game puts
  together from numbers and names have no one place and are only shown. The
  supplied files (heroes.json, creatures_h3.json, towns.json) are left alone.
- Some windows have more to set: EXTRAS (the Seer's land picture's size).
Save writes only what changed. Run tools\\check.ps1 afterwards.
"""
import base64
import json
import re
import subprocess
import tempfile
from pathlib import Path
from typing import Optional

import ui_texts_page
import hidden_game
import kept_pictures
from page_server import COMMON, REPO, Tool, changed_values, file_stamp, godot, read, stamp, write

LAYOUTS = REPO / "data" / "window_layouts.json"
LAYOUTS_SCHEMA = REPO / "data" / "schemas" / "window_layouts.schema.json"
TEXTS = REPO / "data" / "ui_texts.json"
DATA = REPO / "data"
# The supplied files (scripts/data_validator.gd SUPPLIED_FILES) and the words' own file.
SKIP_DATA = {"heroes.json", "creatures_h3.json", "towns.json", "ui_texts.json", "window_layouts.json"}
SEED = 7
# tools/window_shot.gd's windows, in the order of the page's list, with what each
# can show (its "show" choice).
WINDOWS = {
    "seer_map": {"name": "Seer's map", "show": {"": "First visit", "again": "Opened again"}},
    "map_place": {"name": "Map place (Witch Hut and the like)", "show": {
        "": "Witch Hut", "shrine_of_magic_incantation": "Shrine of Magic Incantation", "mercenary_camp": "Mercenary Camp",
        "idol_of_fortune": "Idol of Fortune", "obelisk": "Obelisk"}},
    "university": {"name": "University"},
    "recruit": {"name": "Recruit (Freelancer's Guild)"},
    "prison": {"name": "Prison (the show)"},
    "puzzle": {"name": "Puzzle map"},
    "town_portal": {"name": "Town Portal"},
    "level_up": {"name": "Level-up"},
    "hero_screen": {"name": "Hero screen"},
    "artifacts_screen": {"name": "Artifacts screen"},
    "forge": {"name": "Artifact Forge"},
    "town_hall": {"name": "Town Hall"},
    "build": {"name": "Build (a building's window)"},
    "fort": {"name": "Fort"},
    "market": {"name": "Marketplace"},
    "blacksmith": {"name": "Blacksmith"},
    "mage_guild": {"name": "Mage Guild"},
}
# Numbers in other files that belong with a window: shown and saved with it.
EXTRAS = {
    "seer_map": [{"label": "Land picture size", "file": "feel.json", "path": ["grail_puzzle", "seer_size"],
                  "about": "How big the game draws the land round the dig spot (also the minimap's Seer area); "
                           "a larger picture is shrunk into the map box, a smaller one sits in its middle.",
                  "follows": "map"}],
}


def _strings(value, path, out):
    """Every string of a JSON value as (path, text), _meta left out."""
    if isinstance(value, str):
        out.append((path, value))
    elif isinstance(value, dict):
        for key, each in value.items():
            if key != "_meta":
                _strings(each, path + [key], out)
    elif isinstance(value, list):
        for i, each in enumerate(value):
            _strings(each, path + [i], out)


def data_texts() -> list:
    """[(file, path, text)] of every text in the data files the page may change."""
    out = []
    for file in sorted(DATA.glob("*.json")):
        if file.name in SKIP_DATA:
            continue
        found: list = []
        _strings(read(file), [], found)
        out += [(file.name, path, text) for path, text in found if re.search(r"[A-Za-z]{2,}.*\s|\s.*[A-Za-z]{2,}", text)
                or text[:1].isupper()]
    return out


def _as_regex(text: str):
    """A text with %s or %d as a pattern that matches it filled in; None without them."""
    if not re.search(r"%[sd]", text):
        return None
    pieces = re.split(r"%[sd]", text)
    return re.compile(r"(?:.+?)".join(re.escape(p) for p in pieces))


def sources(words: list, heard: list, changes: dict) -> list:
    """Each word shown, with where it can be changed: {text, x, y, w, h, code, data: [{file, path, text}]}.
    The picture has the unsaved changes, so words are looked up by them; code and text are as saved."""
    code = ui_texts_page.scan()
    rewritten = {**read(TEXTS).get("texts", {}), **changes.get("texts", {})}
    written = {new: old for old, new in rewritten.items() if old in code}
    unsaved = {(c["file"], json.dumps(c["path"])): c["value"] for c in changes.get("data", []) if isinstance(c["value"], str)}
    # (file, path, the text as saved, the text as the picture has it)
    everything = [(f, p, t, unsaved.get((f, json.dumps(p)), t)) for f, p, t in data_texts()]
    patterns = [(*each, _as_regex(each[3])) for each in everything]
    heard_patterns = [(text, _as_regex(rewritten.get(text, text))) for text in heard if text in code]
    out = []
    for word in words:
        text = word["text"]
        entry = dict(word)
        entry["code"] = text if text in code else written.get(text) or next(
            (h for h, rx in heard_patterns if rx is not None and rx.search(text)), "")
        exact = [{"file": f, "path": p, "text": t} for f, p, t, now in everything if now == text]
        # Texts put together: each part found inside, as a pattern or as it is.
        inside = [{"file": f, "path": p, "text": t} for f, p, t, now, rx in patterns
                  if (rx.search(text) if rx is not None else len(now.strip()) > 12 and now.strip() in text)
                  and len(now) > 6] if not exact else []
        entry["data"] = (exact or inside)[:6]
        out.append(entry)
    return out


def _extras() -> dict:
    """The extra rows, with their values."""
    return {window: [dict(row, value=_value(read(DATA / row["file"]), row["path"])) for row in rows]
            for window, rows in EXTRAS.items()}


def _stamps(extras: Optional[dict] = None) -> dict:
    """The files' stamps; of the extra rows' files only the rows."""
    return {"stamps": {"layouts": file_stamp(LAYOUTS), "texts": file_stamp(TEXTS),
                       "extras": stamp(_extras() if extras is None else extras)}}


def state() -> dict:
    """The page's data: the windows with their places, the rewritten words and the extra
    rows."""
    extras = _extras()
    return {"windows": [dict(info, id=wid, places=read(LAYOUTS)["windows"].get(wid, {}).get("places", {}))
                        for wid, info in WINDOWS.items()],
            "texts": read(TEXTS).get("texts", {}), "extras": extras,
            **_stamps(extras)}


def _value(data, path):
    """The value at a path into a JSON value."""
    for key in path:
        data = data[key]
    return data


SHELF = kept_pictures.Shelf("windows", 100)
SCRIPT = "tools/window_shot.gd"


def shot(window: str, changes: dict):
    """(png, {size, words, heard}) as the game draws the window with these changes; None when it can't."""
    if window not in WINDOWS:
        return None
    given = json.dumps(changes, sort_keys=True)
    folder = SHELF.get([window, given, str(SEED), kept_pictures.source(SCRIPT, kept_pictures.data_files())],
                       lambda: _draw(window, given))
    if folder is None:
        return None
    said = json.loads((folder / "shot.json").read_text(encoding="utf-8"))
    said["words"] = sources(said["words"], said["heard"], changes)
    return (folder / "shot.png").read_bytes(), said


def _draw(window: str, changes: str) -> dict:
    """{file name: bytes}: the window's picture and what it says, {} when the game can't."""
    exe = godot()
    if not exe:
        return {}
    with tempfile.TemporaryDirectory() as folder:
        given = Path(folder) / "changes.json"
        out = Path(folder) / "shot.png"
        given.write_text(changes, encoding="utf-8")
        try:
            hidden_game.run(exe, ["--script", SCRIPT, "--", window, out, given, f"--seed={SEED}"], timeout=120)
        except (OSError, subprocess.SubprocessError):
            return {}
        told = out.with_suffix(".json")
        if not out.is_file() or not told.is_file():
            return {}
        return {each.name: each.read_bytes() for each in (out, told)}


def file(path: str):
    """The game's picture of a window with the changes sent (shot/<window>/<base64>.png), or
    what it shows (.json)."""
    # shot/<window>/<changes as base64 JSON>.png, or .json for what it shows.
    found = re.fullmatch(r"shot/([a-z_]+)/([A-Za-z0-9_-]*)\.(png|json)", path)
    if not found:
        return None
    window, code, kind = found.groups()
    try:
        changes = json.loads(base64.urlsafe_b64decode(code + "=" * (-len(code) % 4))) if code else {}
    except ValueError:
        return None
    made = shot(window, changes if isinstance(changes, dict) else {})
    if made is None:
        return None
    return (made[0], "image/png") if kind == "png" else (json.dumps(made[1]).encode("utf-8"), "application/json")


def save(body: dict) -> list:
    """body: {stamps, places: [{window, place, key, value}], texts: {code's words: new words or ""},
    data: [{file, path, value, was}]}. was: what the page knows the file to hold there."""
    stamps = body.get("stamps", {})
    places = body.get("places", [])
    texts = body.get("texts", {})
    data = body.get("data", [])
    if places and stamps.get("layouts") != file_stamp(LAYOUTS):
        return ["data/window_layouts.json was changed on disk since this page loaded. Reload to see it."]
    for change in data:
        if change.get("file") in SKIP_DATA or not (DATA / str(change.get("file"))).is_file() or "/" in str(change.get("file")):
            return [f"{change.get('file')} can't be changed here."]
        # A path holds places in lists, which a change made elsewhere may have moved.
        try:
            now = _value(read(DATA / change["file"]), change["path"])
        except (KeyError, IndexError, TypeError):
            now = None
        if now not in (change.get("was"), change["value"]):
            return [f"data/{change['file']} was changed on disk since this page loaded: {'.'.join(map(str, change['path']))} "
                    "now says something else. Reload to see it (your changes here are lost)."]
    errors: list = []
    reworded: dict = {}
    if texts:
        merged = dict(read(TEXTS).get("texts", {}))
        for text, words in texts.items():
            if words and words != text:
                merged[text] = words
            else:
                merged.pop(text, None)
        errors, reworded = ui_texts_page.rewordings({"stamp": stamps.get("texts"), "texts": merged})
    # All the files are checked before the first is written: a refused one leaves none half saved.
    made: dict = {}
    if places:
        wrong, made[LAYOUTS] = changed_values(LAYOUTS, [{"path": ["windows", c["window"], "places", c["place"], *c["key"]],
                                                         "value": c["value"]} for c in places], read(LAYOUTS_SCHEMA))
        errors += wrong
    by_file: dict = {}
    for change in data:
        by_file.setdefault(change["file"], []).append({"path": change["path"], "value": change["value"]})
    for name, changes in by_file.items():
        schema = DATA / "schemas" / (name[:-5] + ".schema.json")
        wrong, made[DATA / name] = changed_values(DATA / name, changes, read(schema) if schema.is_file() else None)
        errors += wrong
    if errors:
        return errors
    if texts:
        write(TEXTS, reworded)
    for path, content in made.items():
        path.write_bytes(content)
    return []


TOOL = Tool("windows", "Windows", lambda: (COMMON / "windows_page.html").read_text(encoding="utf-8"), state, save,
            file=file, stamps=_stamps)

if __name__ == "__main__":
    print(json.dumps(state())[:2000])
