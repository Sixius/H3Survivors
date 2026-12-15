"""The game's own pictures of a spell or skill beside its words, in the Spells
and Skills tabs: its cards as the game draws them, and a spell cast in a run as
a short film with its numbers (tools/preview_shot.gd; editor_common/previews.js
shows them). Unsaved changes are drawn too; nothing is written.

    preview/<cards|effect>/<spell|skill>/<id>/<changes as base64 JSON>/<file>

index.json lists a preview's files. The first file asked for has the game draw
them all, unseen (hidden_game.py). They are kept (kept_pictures.py) until the
entry, the data in READ or the game's code changes.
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

SHELF = kept_pictures.Shelf("spells_skills", 200)
SCRIPT = "tools/preview_shot.gd"
ASKED = re.compile(r"preview/(cards|effect)/(spell|skill)/([a-z0-9_]+)/([A-Za-z0-9_-]*)/([a-z0-9_]+\.(?:png|webp|json))")
KINDS = {".png": "image/png", ".webp": "image/webp", ".json": "application/json"}
# What a preview is drawn from besides its entry, which comes with the address:
# a change on disk asks for a new one.
READ = ["balance.json", "feel.json", "ui_texts.json", "creatures_h3.json"]


def _draw(what: str, kind: str, entry: str, changes: dict) -> dict:
    """{file name: bytes} as the game draws the preview, {} when it can't."""
    exe = godot()
    if not exe:
        return {}
    with tempfile.TemporaryDirectory() as folder:
        out = Path(folder) / "out"
        out.mkdir()
        given = Path(folder) / "changes.json"
        given.write_text(json.dumps(changes), encoding="utf-8")
        try:
            # One seed, so two levels of a spell are filmed on the same ground.
            failed = hidden_game.run(exe, ["--fixed-fps", "30", "--script", SCRIPT, "--",
                                           what, kind, entry, out, given, "--seed=1"], timeout=120)
        except (OSError, subprocess.SubprocessError):
            return {}
        if failed:
            return {}
        return {f.name: f.read_bytes() for f in sorted(out.iterdir())}


def _source(kind: str, changes: dict) -> str:
    """A fingerprint of all a preview is drawn from but its address."""
    names = list(READ) if isinstance(changes.get("entry"), dict) else [*READ, f"{kind}s.json"]
    return kept_pictures.source(SCRIPT, [kept_pictures.plain(REPO / "data" / name) for name in names])


def file(path: str):
    """(bytes, content type) of a preview's file, or None."""
    found = ASKED.fullmatch(path)
    if not found:
        return None
    what, kind, entry, code, name = found.groups()
    if what == "effect" and kind != "spell":
        return None
    try:
        changes = json.loads(base64.urlsafe_b64decode(code + "=" * (-len(code) % 4))) if code else {}
    except ValueError:
        return None
    if not isinstance(changes, dict):
        return None
    folder = SHELF.get([what, kind, entry, code, _source(kind, changes)], lambda: _draw(what, kind, entry, changes))
    if folder is None:
        return None
    if name == "index.json":
        return json.dumps(sorted(each.name for each in folder.iterdir())).encode("utf-8"), KINDS[".json"]
    wanted = folder / name
    return (wanted.read_bytes(), KINDS[wanted.suffix]) if wanted.is_file() else None


def with_previews(tool):
    """The tool, its page also given the previews' files."""
    tool.file = file
    return tool
