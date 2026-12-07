"""A local page that draws where each spell reaches and how big its area is, a
tab of tools/main_editor.py (python tools/main_editor.py casting).

Every spell of data/spells.json in a table that sorts and filters by magic
school, level, type (behavior), role (damage, buff, debuff...) and target; the
picked spell drawn round the Hero at the game's scale (1 pixel = 1 game pixel
at the camera's zoom, the 1280x720 screen as a frame) level by level, and its
range and area numbers editable, with the drawing following. Save writes only
what changed.
"""
import re

from page_server import BALANCE, REPO, entries_tool, read

SPELLS = REPO / "data" / "spells.json"


def _code_number(path: str, name: str) -> float:
    """A const of the game's code, so the drawing uses the game's number."""
    found = re.search(rf"const {name} := ([0-9.]+)", (REPO / path).read_text(encoding="utf-8"))
    return float(found.group(1)) if found else 0.0


def _project_size() -> list:
    """The game's window size from project.godot, [width, height]."""
    text = (REPO / "project.godot").read_text(encoding="utf-8")
    width = re.search(r"viewport_width=(\d+)", text)
    height = re.search(r"viewport_height=(\d+)", text)
    return [int(width.group(1)) if width else 1280, int(height.group(1)) if height else 720]


def _extra() -> dict:
    """What the page draws with besides the spells: the feel, the reach, the screen, ray
    width and the allies' sizes."""
    balance = read(BALANCE)
    allies = balance.get("allies", {})
    return {
        "feel": read(REPO / "data" / "feel.json").get("spells", {}),
        "orbit_reach": balance.get("spell_orbit_reach", 1.0),
        "screen": _project_size(),
        "ray_width": _code_number("scripts/spells/behaviors/effect.gd", "RAY_WIDTH"),
        "ally_radius": allies.get("radius", 11),
        "follow_distance": allies.get("follow_distance", 62),
    }


TOOL = entries_tool("casting", "Spell casting", SPELLS, "spells", "spell_casting_page.html", _extra)
