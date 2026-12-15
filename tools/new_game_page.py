"""A local page for three places on the New Game screen (data/feel.json
new_game), a tab of tools/main_editor.py (python tools/main_editor.py new_game).

It draws the screen's two pictures from assets/imported/ui/lobby/ as the game
lays them, with:
- the mini Tavern in the starting bonus box: drag it anywhere (new_game.tavern);
- the box of the chosen difficulty's changes: drag it up or down only
  (new_game.difficulty_text_y);
- the Victory and Loss boxes: drag either one's top edge; both grow or shrink
  by the same amount, the Hero box above gives or takes the room and everything
  below stays (new_game.goal_box_change).
Behind them is the game's own New Game window: tools/new_game_shot.gd has the
game draw it (with the page's places, saved or not, and a copy of this folder's
save) and the page asks for a new picture a moment after each change; the
plain pictures stand in while it comes. Save puts only the changed numbers into
data/feel.json. The places below are ui/hero_select.gd's constants and are kept
in step with it by hand. Run tools\\check.ps1 afterwards.
"""
import base64
import json
import subprocess
import tempfile
from pathlib import Path

import hidden_game
import kept_pictures
from page_server import COMMON, REPO, Tool, file_stamp, godot, read, write_values

FEEL = REPO / "data" / "feel.json"
SCHEMA = REPO / "data" / "schemas" / "feel.schema.json"
ART = REPO / "assets" / "imported" / "ui"
# ui/hero_select.gd: the window's size, where the right page's picture goes,
# the starting bonus box, the Tavern's overhang, the difficulty text box (cut
# off at DIFFICULTY_BOTTOM), and
# the right page's boxes on its picture (HERO_BOX, VICTORY_BOX, LOSS_BOX,
# INFO_MARBLE, BOX_MARGIN).
LAYOUT = {
    "size": [763, 585], "info_at": [393, 0],
    "bonus_box": [54 + 271, 122 + 2, 48, 32], "tavern_over": 7,
    "difficulty_text": [63, 340, 316, 170], "difficulty_bottom": 518,
    "hero_box": [17, 124, 338, 147], "victory_box": [17, 276, 338, 57], "loss_box": [17, 332, 338, 58],
    "marble": [17, 72, 338, 48], "box_margin": 4,
}
PICTURES = {"options.png": ART / "lobby" / "options.png", "info.png": ART / "lobby" / "info.png",
            "tavern.png": ART / "map_object" / "tavern.png"}


def state() -> dict:
    """The page's data, with the stamp that tells a later save whether the file changed."""
    schema = read(SCHEMA)["properties"]["new_game"]["properties"]
    limits = {key: [schema[key].get("minimum"), schema[key].get("maximum")]
              for key in ["difficulty_text_y", "goal_box_change"]}
    return {"new_game": read(FEEL)["new_game"], "layout": LAYOUT, "limits": limits, "stamp": file_stamp(FEEL)}


SHELF = kept_pictures.Shelf("new_game", 100)
SCRIPT = "tools/new_game_shot.gd"


def newest_save() -> str:
    """The newest dated save in user_data/save, or ""."""
    saves = sorted((REPO / "user_data" / "save").glob("save-*.json"), key=lambda p: p.stat().st_mtime, reverse=True)
    return str(saves[0]) if saves else ""


def save_stamp() -> str:
    """A fingerprint of newest_save()'s content, "" for none."""
    newest = newest_save()
    return file_stamp(Path(newest)) if newest else ""


def shot(layout: dict):
    """The game's picture of the New Game window with these places; None when
    Godot can't be run or draws nothing."""
    given = json.dumps(layout, sort_keys=True)
    data = kept_pictures.data_files()
    # The places sent stand in for the file's own.
    data[FEEL.name]["new_game"] = {**data[FEEL.name]["new_game"], **layout}
    folder = SHELF.get([save_stamp(), kept_pictures.source(SCRIPT, data)], lambda: _draw(given))
    return (folder / "shot.png").read_bytes() if folder else None


def _draw(layout: str) -> dict:
    """{"shot.png": bytes}, {} when the game can't draw it."""
    exe = godot()
    if not exe:
        return {}
    with tempfile.TemporaryDirectory() as folder:
        places = Path(folder) / "layout.json"
        out = Path(folder) / "shot.png"
        places.write_text(layout, encoding="utf-8")
        try:
            hidden_game.run(exe, ["--script", SCRIPT, "--", out, places, newest_save()], timeout=60)
        except (OSError, subprocess.SubprocessError):
            return {}
        return {out.name: out.read_bytes()} if out.is_file() else {}


def file(path: str):
    """The game's picture with the places sent (shot/<base64 JSON>.png), or one of the
    screen's pictures."""
    # shot/<the places as base64 JSON>.png: the game's picture.
    if path.startswith("shot/") and path.endswith(".png"):
        try:
            layout = json.loads(base64.urlsafe_b64decode(path[5:-4] + "=" * (-len(path[5:-4]) % 4)))
        except ValueError:
            return None
        picture = shot(layout) if isinstance(layout, dict) else None
        return (picture, "image/png") if picture else None
    picture = PICTURES.get(path)
    if picture is None or not picture.exists():
        return None
    return picture.read_bytes(), "image/png"


def save(body: dict) -> list:
    """Saves changes to feel.json's new_game, and nothing else."""
    if body.get("stamp") != file_stamp(FEEL):
        return ["data/feel.json was changed on disk since this page loaded. Reload to see it (your changes here are lost)."]
    changes = body.get("changes", [])
    for change in changes:
        if change.get("path", [None])[0] != "new_game":
            return ["Only new_game can be changed here."]
    return write_values(FEEL, changes, read(SCHEMA))


def problem() -> str:
    """Why the page can't open (the pictures aren't imported), or ""."""
    if not PICTURES["options.png"].exists():
        return "The New Game pictures aren't imported yet (assets/imported/ui/lobby/): run the importer first."
    return ""


TOOL = Tool("new_game", "New Game", lambda: (COMMON / "new_game_page.html").read_text(encoding="utf-8"),
            state, save, file=file, problem=problem)

if __name__ == "__main__":
    print(json.dumps(state()))
