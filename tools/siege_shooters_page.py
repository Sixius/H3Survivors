"""A local page for the shooters on the enemy castles' towers and keep
(data/siege.json, garrison.towers.posts), a tab of tools/main_editor.py
(python tools/main_editor.py shooters).

It draws each Town's castle from the install as the importer's preview does
(tools/importer/siege_preview.py), with the tower shooters and the battlements
over them as SiegeGarrison stands them: feet at stand, again mirrored across
mirror_x unless the post is in the middle, nothing of the shooter drawn below
cut, the covers on top. Drag a shooter to move its stand (its mirror image
moves with it); drag the cut line; move a cover. Save puts only the changed
numbers into data/siege.json, every other byte as it was (its lines are wrapped
by hand). Run tools\\check.ps1 afterwards.
"""
import json
import threading

import assets_page
from page_server import COMMON, REPO, Tool, file_stamp, read, write_values

importer = assets_page.importer
import siege_preview  # noqa: E402  (tools/importer, on the path through assets_page)

SIEGE = REPO / "data" / "siege.json"
SCHEMA = REPO / "data" / "schemas" / "siege.schema.json"
# The part of the battlefield drawn: the castle and its mirror image.
BOX = [380, 0, 840, 640]
_lock = threading.Lock()
_pictures = None
_made: dict = {}


def _art():
    """The siege art, made from the install once."""
    global _pictures
    if _pictures is None:
        _pictures = siege_preview.Pictures(assets_page._game(), importer.load_map())
    return _pictures


def _towns(siege: dict) -> list:
    """The main town, then the other castles' towns."""
    return [siege["town"], *siege.get("towns", {})]


def _posts_path(siege: dict, town: str) -> list:
    """Where the town's posts are written: its own entry, or the file's main
    castle's when it has none of its own (then shared)."""
    own = siege.get("towns", {}).get(town, {}).get("garrison", {}).get("towers", {})
    if town != siege["town"] and "posts" in own:
        return ["towns", town, "garrison", "towers", "posts"]
    return ["garrison", "towers", "posts"]


def state() -> dict:
    """The page's data: each castle's shooter, posts and covers, and which castles share a
    posts list."""
    siege = read(SIEGE)
    towns = []
    for town in _towns(siege):
        rules = siege_preview.town_rules(siege, town)
        towers = rules["garrison"]["towers"]
        with _lock:
            frame, feet = _art().creature(towers["shooter"])
            covers = {}
            for post in towers["posts"]:
                for cover in post["covers"]:
                    art = _art().get(cover["art"])
                    covers[cover["art"]] = [art.width, art.height]
        path = _posts_path(siege, town)
        towns.append({"id": town, "shooter": towers["shooter"], "mirror_x": rules["mirror_x"], "posts": towers["posts"],
                      "path": path, "frame": [frame.width, frame.height], "feet": list(feet), "covers": covers})
    for town in towns:
        town["shared"] = [t["id"] for t in towns if t["path"] == town["path"] and t["id"] != town["id"]]
    return {"towns": towns, "box": BOX, "stamp": file_stamp(SIEGE)}


def _png(key: str, make) -> tuple:
    """A picture made once and kept, as PNG bytes and their type."""
    with _lock:
        if key not in _made:
            _made[key] = make().to_png()
        return _made[key], "image/png"


def file(path: str):
    """base/<town>.png, shooter/<town>.png, cover/<art id>.png."""
    kind, _, rest = path.partition("/")
    name = rest[:-4] if rest.endswith(".png") else rest
    siege = read(SIEGE)
    try:
        if kind == "base" and name in _towns(siege):
            rules = siege_preview.town_rules(siege, name)
            return _png("base/" + name, lambda: siege_preview.compose(rules, _art(), courtyard=True, box=BOX))
        if kind == "shooter" and name in _towns(siege):
            shooter = siege_preview.town_rules(siege, name)["garrison"]["towers"]["shooter"]
            return _png("shooter/" + shooter, lambda: _art().creature(shooter)[0])
        if kind == "cover":
            return _png("cover/" + name, lambda: _art().get(name))
    except (siege_preview.PreviewError, *importer.ASSET_ERRORS) as error:
        return f"Can't draw it: {error}".encode("utf-8"), "text/plain; charset=utf-8"
    return None


def save(body: dict) -> list:
    """Saves changes to the shooters' posts, and nothing else."""
    if body.get("stamp") != file_stamp(SIEGE):
        return ["data/siege.json was changed on disk since this page loaded. Reload to see it (your changes here are lost)."]
    changes = body.get("changes", [])
    for change in changes:
        path = change.get("path", [])
        if "posts" not in path:
            return ["Only the shooters' posts can be changed here."]
    errors = write_values(SIEGE, changes, read(SCHEMA))
    if not errors:
        with _lock:
            _made.clear()
    return errors


def problem() -> str:
    """Why the page can't open: as the Assets page's."""
    return assets_page.problem()


TOOL = Tool("shooters", "Siege shooters", lambda: (COMMON / "siege_shooters_page.html").read_text(encoding="utf-8"),
            state, save, file=file, problem=problem)

if __name__ == "__main__":
    print(json.dumps(state())[:500])
