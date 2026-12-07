"""A local page for the Options window, a tab of tools/main_editor.py
(python tools/main_editor.py options).

It edits data/options.json: the window's tabs and their rows (group titles and
settings, dragged into order or onto another tab), every setting's words (its
title, right-click card, the words and hints of its choices), and each
setting's state:
- shown;
- hidden: not in the window, the player's choice still holds;
- disabled: shown greyed and can't be changed, holding its value;
- deleted: not in the window, holding its value.
A disabled or deleted setting holds `value`, or the game's default when it has
none (the defaults are read from scripts/autoload/settings.gd). Settings the
window doesn't list yet can be added. Beside it is the game's own Options
window: tools/options_shot.gd has the game draw it with the page's data, saved
or not, and this folder's newest save. Run tools\\check.ps1 afterwards.
"""
import base64
import json
import re
import tempfile
import threading
import subprocess
from collections import OrderedDict
from pathlib import Path

from new_game_page import newest_save
from page_server import COMMON, REPO, Tool, check, file_stamp, godot, read, write

DATA = REPO / "data" / "options.json"
SCHEMA = REPO / "data" / "schemas" / "options.schema.json"
SETTINGS = REPO / "scripts" / "autoload" / "settings.gd"
STATES = ["shown", "hidden", "disabled", "deleted"]
# Settings the game keeps for itself (the chosen Hero, Town and difficulty, the
# colour, screens already seen): not offered as new options.
NOT_OPTIONS = {"faction", "difficulty", "impossible_plus", "fullscreen", "last_hero", "last_hero_random", "player_color",
               "forge_combinations_shown", "master_volume", "music_volume", "effects_volume", "muted"}
VAR = re.compile(r"^var (\w+): (bool|int|float|String) = (.+?):?\s*$")


def defaults() -> dict:
    """Settings' own values, by name, as settings.gd starts them: {name: value}."""
    found = {}
    for line in SETTINGS.read_text(encoding="utf-8").splitlines():
        match = VAR.match(line)
        if not match or match.group(1).startswith("_"):
            continue
        name, kind, text = match.groups()
        try:
            value = json.loads(text)
        except ValueError:
            continue
        if kind == "int" and isinstance(value, (int, float)):
            value = int(value)
        found[name] = value
    found["sound"] = found.pop("muted", False)
    return found


def state() -> dict:
    """The page's data, with the stamp that tells a later save whether the file changed.
    Also each setting's default and the settings the window doesn't list."""
    data = read(DATA)
    known = defaults()
    unlisted = sorted(name for name, value in known.items()
                      if name not in data.get("settings", {}) and name not in NOT_OPTIONS and not isinstance(value, float))
    return {"data": data, "defaults": known, "unlisted": unlisted, "states": STATES, "stamp": file_stamp(DATA)}


def problems(data: dict) -> list:
    """What the schema can't say: rows name settings that exist, once each; a
    choice has two boxes; values are of the setting's type."""
    errors = []
    known = defaults()
    settings = data.get("settings", {})
    seen = {}
    ids = set()
    for tab in data.get("tabs", []):
        if tab.get("id") in ids:
            errors.append(f"Two tabs have the id {tab.get('id')}.")
        ids.add(tab.get("id"))
        for row in tab.get("rows", []):
            if ("group" in row) == ("setting" in row):
                errors.append(f"Tab {tab.get('title')}: a row is either a group title or a setting.")
            setting = row.get("setting")
            if setting is None:
                continue
            if setting not in settings:
                errors.append(f"Tab {tab.get('title')}: {setting} isn't in settings.")
            if setting in seen:
                errors.append(f"{setting} is on both {seen[setting]} and {tab.get('title')}.")
            seen[setting] = tab.get("title")
    for name, entry in settings.items():
        if name not in known:
            errors.append(f"{name} isn't a setting of the game (scripts/autoload/settings.gd).")
            continue
        default = known[name]

        def fits(value) -> bool:
            if isinstance(default, bool) or isinstance(value, bool):
                return isinstance(value, bool) and isinstance(default, bool)
            return type(value) is type(default)
        if entry.get("kind") == "switch" and not isinstance(default, bool):
            errors.append(f"{name}: a switch is for an on/off setting.")
        if entry.get("kind") == "choice" and len(entry.get("choices", [])) != 2:
            errors.append(f"{name}: a choice has two boxes, so two choices.")
        if entry.get("kind") in ("choice", "cycle") and len(entry.get("choices", [])) < 2:
            errors.append(f"{name}: give it at least two choices.")
        for option in entry.get("choices", []):
            if not fits(option.get("value")):
                errors.append(f"{name}: the choice {option.get('word')!r} has a value of the wrong kind.")
        if "value" in entry and not fits(entry["value"]):
            errors.append(f"{name}: the value it holds is of the wrong kind.")
        if name != "sound" and entry.get("state") != "deleted" and name not in seen:
            errors.append(f"{name} is on no tab: put it on one, or delete it.")
    return errors


# The game's pictures of the window, by what was drawn: a few kept.
_shots: OrderedDict = OrderedDict()
_shot_lock = threading.Lock()


def shot(data: dict, tab: str, in_run: bool):
    """The game's picture of the Options window with this data on this tab, as
    base64 PNG; "" when Godot can't be run or draws nothing."""
    key = json.dumps([data, tab, in_run], sort_keys=True)
    with _shot_lock:
        if key in _shots:
            _shots.move_to_end(key)
            return _shots[key]
        exe = godot()
        if not exe:
            return ""
        with tempfile.TemporaryDirectory() as folder:
            given = Path(folder) / "options.json"
            out = Path(folder) / "shot.png"
            given.write_text(json.dumps(data), encoding="utf-8")
            try:
                # Off the screen, so no window flashes up.
                subprocess.run([exe, "--path", str(REPO), "--position", "-20000,-20000", "--script", "tools/options_shot.gd",
                                "--", str(out), tab, str(given), newest_save(), "run" if in_run else "menu"],
                               cwd=REPO, capture_output=True, timeout=60)
            except (OSError, subprocess.SubprocessError):
                return ""
            if not out.is_file():
                return ""
            _shots[key] = base64.b64encode(out.read_bytes()).decode("ascii")
        while len(_shots) > 12:
            _shots.popitem(last=False)
        return _shots[key]


def save(body: dict):
    """Saves options.json (fields a setting's kind or state doesn't use dropped), or answers
    a request for the game's picture."""
    # The page asks for the game's picture through here too: only a save may be posted.
    if "preview" in body:
        preview = body["preview"]
        return {"errors": [], "png": shot(preview.get("data", {}), str(preview.get("tab", "")), bool(preview.get("run")))}
    if body.get("stamp") != file_stamp(DATA):
        return ["data/options.json was changed on disk since this page loaded. Reload to see it (your changes here are lost)."]
    data = body.get("data")
    if not isinstance(data, dict):
        return ["Nothing to save."]
    for entry in data.get("settings", {}).values():
        if entry.get("state") not in ("disabled", "deleted"):
            entry.pop("value", None)
        if entry.get("kind") != "switch":
            entry.pop("info", None)
        if entry.get("kind") == "switch":
            entry.pop("choices", None)
    errors = check(read(SCHEMA), data) or problems(data)
    if errors:
        return errors
    write(DATA, data)
    return []


TOOL = Tool("options", "Options", lambda: (COMMON / "options_page.html").read_text(encoding="utf-8"), state, save)

if __name__ == "__main__":
    print(json.dumps(state(), indent=1)[:2000])
