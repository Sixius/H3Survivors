"""The list of terms the Assets tab (tools/assets_page.py) shows under Terminology,
read from docs/TERMINOLOGY.md: a heading a group, a line a term:

    - **Warband** (`blue`): five weaker creatures in one body ...

The brackets (the term's names in the code or data) may be left out.

Each term's picture is taken in the game by the part of tools/terms_shot.gd named
as its id. They are drawn together, unseen (hidden_game.py), the first time one is
asked for, and kept (kept_pictures.py) until that script, the list or the imported
art changes: a change of the game's code alone doesn't ask for new ones, the page's
button does.

    terms/draw, terms/again   has them drawn if need be, or anew
    terms/<id>.png            one of them
"""
import re
import subprocess
import tempfile
from pathlib import Path

import hidden_game
import kept_pictures
from page_server import REPO, godot

PATH = REPO / "docs" / "TERMINOLOGY.md"
SHELF = kept_pictures.Shelf("terms", 2)
SCRIPT = "tools/terms_shot.gd"
LINE = re.compile(r"^- (\*\*.+?\*\*)(?: \((`[^)]*`)\))?: (.+)$")


def _id(name: str) -> str:
    return re.sub(r"[^a-z0-9]+", "_", name.lower()).strip("_")


def terms() -> list:
    """Every group in the file's order: {"id", "name", "terms": [{"id", "name", "code", "text"}]}."""
    groups = []
    if not PATH.is_file():
        return groups
    for number, line in enumerate(PATH.read_text(encoding="utf-8").splitlines(), 1):
        if line.startswith("## "):
            name = line[3:].strip()
            groups.append({"id": _id(name), "name": name, "terms": []})
        elif line.startswith("- "):
            found = LINE.match(line)
            if not found or not groups:
                raise ValueError(f"docs/TERMINOLOGY.md line {number} isn't \"- **Term** (`code`): meaning\"")
            name = found[1].replace("**", "")
            groups[-1]["terms"].append({"id": _id(name), "name": name, "code": re.findall(r"`([^`]+)`", found[2] or ""),
                                        "text": found[3][0].upper() + found[3][1:].replace("`", "")})
    return groups


def _draw() -> dict:
    """{file name: bytes} of every term's picture, {} when the game can't draw them."""
    exe = godot()
    if not exe:
        return {}
    with tempfile.TemporaryDirectory() as folder:
        try:
            failed = hidden_game.run(exe, ["--script", SCRIPT, "--", folder, "--seed=1"], timeout=240)
        except (OSError, subprocess.SubprocessError):
            return {}
        return {} if failed else {f.name: f.read_bytes() for f in Path(folder).glob("*.png")}


def file(path: str):
    """(bytes, content type) of a page's request under terms/, or None."""
    if not path.startswith("terms/"):
        return None
    name = path.removeprefix("terms/")
    about = [(REPO / each).read_text(encoding="utf-8") for each in (SCRIPT, kept_pictures.ART)]
    ids = [term["id"] for group in terms() for term in group["terms"]]
    drew = []

    def draw() -> dict:
        drew.append(_draw())
        return drew[-1]

    folder = SHELF.get([kept_pictures.stamp([ids, about, kept_pictures.imported()])], draw, again=name == "again")
    if name in ("draw", "again"):
        # Asked for anew, the old ones still kept aren't an answer.
        done = folder and (name == "draw" or any(drew))
        return (b"true" if done else b"false"), "application/json"
    wanted = folder / name if folder and name.removesuffix(".png") in ids else None
    return (wanted.read_bytes(), "image/png") if wanted and wanted.is_file() else None
