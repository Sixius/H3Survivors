"""How far a creature's blow reaches the Hero, as the game draws it, in the
Creatures tab (tools/range_shot.gd): the creature where its blow just reaches
the Hero, beside, below and above them, with the hitboxes debug view's circles,
and the numbers behind it. Unsaved changes to the entry are drawn too.

    range/<id>/<changes as base64 JSON>/<range.png|stats.json|index.json>

Kept (kept_pictures.py) until the entry, the data in READ or the game's code changes.
"""
import base64
import json
import re
import subprocess
import tempfile
from pathlib import Path

import hidden_game
import kept_pictures
from page_server import REPO, godot

SHELF = kept_pictures.Shelf("creature_ranges", 300)
SCRIPT = "tools/range_shot.gd"
ASKED = re.compile(r"range/([a-z0-9_]+)/([A-Za-z0-9_-]*)/((?:range\.png|stats\.json|index\.json))")
KINDS = {".png": "image/png", ".json": "application/json"}
READ = ["balance.json", "abilities.json", "creatures_h3.json", "heroes.json"]


def _draw(entry: str, changes: dict) -> dict:
    """{file name: bytes} as the game draws them, {} when it can't."""
    exe = godot()
    if not exe:
        return {}
    with tempfile.TemporaryDirectory() as folder:
        out = Path(folder) / "out"
        out.mkdir()
        given = Path(folder) / "changes.json"
        given.write_text(json.dumps(changes), encoding="utf-8")
        try:
            failed = hidden_game.run(exe, ["--script", SCRIPT, "--", entry, out, given, "--seed=1"], timeout=90)
        except (OSError, subprocess.SubprocessError):
            return {}
        if failed:
            return {}
        return {f.name: f.read_bytes() for f in sorted(out.iterdir())}


def file(path: str):
    """(bytes, content type) of a range picture's file, or None."""
    found = ASKED.fullmatch(path)
    if not found:
        return None
    entry, code, name = found.groups()
    try:
        changes = json.loads(base64.urlsafe_b64decode(code + "=" * (-len(code) % 4))) if code else {}
    except ValueError:
        return None
    if not isinstance(changes, dict):
        return None
    source = kept_pictures.source(SCRIPT, [kept_pictures.plain(REPO / "data" / each) for each in READ])
    folder = SHELF.get([entry, code, source], lambda: _draw(entry, changes))
    if folder is None:
        return None
    if name == "index.json":
        return json.dumps(sorted(each.name for each in folder.iterdir())).encode("utf-8"), KINDS[".json"]
    wanted = folder / name
    return (wanted.read_bytes(), KINDS[wanted.suffix]) if wanted.is_file() else None


def with_ranges(tool):
    """The tool, its page also given the range pictures."""
    tool.file = file
    return tool
