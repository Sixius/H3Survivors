"""The dwellings in the enemy castles' courtyards (data/siege.json, dwellings):
where each creature level's dwelling stands and which are mirrored. A tab of
tools/main_editor.py (python tools/main_editor.py siege).

    python tools/siege_dwelling_page.py      # opens the editors on this tab

The page draws a town's courtyard as the importer's preview does (with
tools/siege_shooters_page.py's drawing), and its dwellings at their spots as
SiegeCastle.raise_dwellings stands them: the picture's top-left corner at the
spot, the importer's mirrored picture when mirrored. Drag a dwelling to move
it; double-click (or M) mirrors it about its foot, so its foot stays put. Save
writes the town's spots and mirrored levels: the main castle's into
dwellings, another town's into its own towns.<town>.dwellings (given one when
it differs from the main castle's), every other part of the file as it was.

Needs the imported art (assets/imported/) and the HoMM3 install.
"""
import struct
import zlib
from functools import lru_cache
from pathlib import Path

import siege_shooters_page as shooters
from page_server import ART as IMPORTED, COMMON, REPO, Tool, file_stamp, read, write_changes

SIEGE = REPO / "data" / "siege.json"
SCHEMA = REPO / "data" / "schemas" / "siege.schema.json"
CREATURES = REPO / "data" / "creatures_h3.json"
ART = IMPORTED / "ui" / "map_object" / "dwelling"
# The battlefield area drawn (x, y, width, height): the courtyard and the walls round it.
BOX = (399, 24, 802, 620)
# A pixel this opaque is building, not shadow.
SOLID = 230


def read_png(path: Path):
    """(width, height, RGBA bytes) of a PNG as the importer writes them: 8-bit
    RGBA, not interlaced, every row unfiltered."""
    data = path.read_bytes()
    width, height, depth, kind = struct.unpack(">IIBB", data[16:26])
    if (depth, kind) != (8, 6):
        raise ValueError(f"{path}: not an 8-bit RGBA picture")
    packed = b""
    at = 8
    while at < len(data):
        length, tag = struct.unpack(">I4s", data[at:at + 8])
        if tag == b"IDAT":
            packed += data[at + 8:at + 8 + length]
        at += 12 + length
    raw = zlib.decompress(packed)
    stride = width * 4 + 1
    if any(raw[row * stride] for row in range(height)):
        raise ValueError(f"{path}: filtered rows, not one of the importer's pictures")
    return width, height, b"".join(raw[row * stride + 1:(row + 1) * stride] for row in range(height))


@lru_cache(maxsize=None)
def foot_middle(path: Path, changed: float):
    """(width, height, the middle column of the solid pixels): the building
    without its shadow, as SiegeCastle._foot_middle finds it. changed is the
    file's time, so a new import is read again."""
    width, height, pixels = read_png(path)
    columns = [x for x in range(width) if any(pixels[(y * width + x) * 4 + 3] >= SOLID for y in range(height))]
    if not columns:
        return width, height, width / 2
    return width, height, (columns[0] + columns[-1] + 1) / 2


def castle_rules(siege: dict, town: str) -> dict:
    """A castle's dwelling rules: the main town's, with the town's own laid over them."""
    if town == siege["town"]:
        return siege["dwellings"]
    return {**siege["dwellings"], **siege["towns"][town].get("dwellings", {})}


def _creatures() -> list:
    """The game's creature list."""
    creatures = read(CREATURES)
    return creatures["creatures"] if isinstance(creatures, dict) else creatures


def state() -> dict:
    """The page's data: for each castle, its dwelling spots and each creature level's art."""
    siege = read(SIEGE)
    creatures = _creatures()
    towns = []
    for town in [siege["town"], *siege["towns"]]:
        rules = castle_rules(siege, town)
        items = []
        for creature in sorted(creatures, key=lambda each: each["level"]):
            if creature["town"] != town or creature["upgraded"]:
                continue
            level = creature["level"]
            name = rules["art"].rsplit("/", 1)[-1] % creature["id"]
            path = ART / f"{name}.png"
            if not path.exists() or level > len(rules["spots"]):
                continue
            width, height, middle = foot_middle(path, path.stat().st_mtime)
            items.append({"level": level, "name": creature["name"], "art": name, "w": width, "h": height,
                          "middle": middle, "mirrored_art": (ART / f"{name}_mirrored.png").exists()})
        towns.append({"id": town, "spots": rules["spots"], "flipped": sorted(int(level) for level in rules.get("flipped", [])),
                      "own": town == siege["town"] or "dwellings" in siege["towns"][town], "items": items})
    return {"stamp": file_stamp(SIEGE), "box": BOX, "main": siege["town"], "towns": towns}


def save(body: dict) -> list:
    """Saves the spots and mirrored levels that changed, into the castle's own rules or the
    main town's."""
    if body.get("stamp") != file_stamp(SIEGE):
        return ["data/siege.json was changed on disk since this page loaded. Reload to see it (your changes here are lost)."]
    siege = read(SIEGE)
    main = siege["town"]
    for town, sent in body.get("towns", {}).items():
        if town != main and town not in siege["towns"]:
            return [f"There is no town {town} in data/siege.json."]
        spots = [[int(round(x)), int(round(y))] for x, y in sent["spots"]]
        flipped = sorted({int(level) for level in sent["flipped"]})
        rules = castle_rules(siege, town)
        if spots == rules["spots"] and flipped == sorted(int(level) for level in rules.get("flipped", [])):
            continue
        if town == main:
            siege["dwellings"]["spots"] = spots
            siege["dwellings"]["flipped"] = flipped
        else:
            own = siege["towns"][town].setdefault("dwellings", {})
            own["spots"] = spots
            own["flipped"] = flipped
    return write_changes(SIEGE, siege, read(SCHEMA))


def file(path: str):
    """base/<town>.png: the town's courtyard and walls, with the tower shooters."""
    kind, _, rest = path.partition("/")
    name = rest[:-4] if rest.endswith(".png") else rest
    siege = read(SIEGE)
    if kind != "base" or name not in [siege["town"], *siege["towns"]]:
        return None
    try:
        rules = shooters.siege_preview.town_rules(siege, name)
        box = list(BOX)
        return shooters._png("dwellings/" + name, lambda: shooters.siege_preview.compose(
            rules, shooters._art(), courtyard=True, shooters=True, box=box))
    except (shooters.siege_preview.PreviewError, *shooters.importer.ASSET_ERRORS) as error:
        return f"Can't draw it: {error}".encode("utf-8"), "text/plain; charset=utf-8"


def problem() -> str:
    """Why the page can't open (no imported art), or ""."""
    if not ART.is_dir():
        return "No imported art (assets/imported/): run the importer first."
    return shooters.problem()


def tool() -> Tool:
    """The page as a tab of the editors."""
    return Tool("siege", "Siege dwellings", lambda: (COMMON / "siege_dwellings_page.html").read_text(encoding="utf-8"),
                state, save, file=file, problem=problem)


def main() -> None:
    """Opens the editors on this tab."""
    import main_editor
    from page_server import serve
    serve(main_editor.TOOLS, main_editor.PORT, True, "siege")


if __name__ == "__main__":
    main()
