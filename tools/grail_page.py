"""A local page for the Grail building's window and Ultimate's scrolls, served as
a tab by tools/main_editor.py (python tools/main_editor.py grail).

It draws a Town's Grail building window as the game does once the Grail is
built, with Ultimate's scrolls strewn round it. Drag a scroll to move its spot
(data/ultimate.json, scroll_look.spots); change a scroll's words, an unlock's
Grail count and the scrolls' look; see them as they are opened to read. The
Grail building itself (name, tooltip, Gold, growth) is each Town's `grail` in
data/buildings.json. Save writes both; run tools\\check.ps1 afterwards.
"""
import json

import town_page
from page_server import ART, COMMON, REPO, Tool, check, read, stamp, write

ULTIMATE = REPO / "data" / "ultimate.json"
SCHEMA = REPO / "data" / "schemas" / "ultimate.schema.json"
KEYS = ["unlocks", "scroll_look"]


def state() -> dict:
    """The page's data: Ultimate's scroll settings and the Towns' Grail buildings, with
    HoMM3's own words for them."""
    ultimate = read(ULTIMATE)
    towns = town_page.state()
    heroes3 = {}
    for town in towns["towns"]:
        file = ART / "text" / "town" / (town["id"] + ".json")
        heroes3[town["id"]] = json.loads(file.read_text(encoding="utf-8")).get("grail", "") if file.is_file() else ""
    part = {key: ultimate[key] for key in KEYS}
    return {"ultimate": part, "ustamp": stamp(part), "uschema": read(SCHEMA), "towns": towns["towns"],
            "stamp": towns["stamp"], "pictures": towns["pictures"], "heroes3": heroes3, "gold_scale": towns["gold_scale"]}


def save(body: dict) -> list:
    """Saves ultimate.json's part and the Towns' buildings, each only if it is as the page
    loaded it."""
    ultimate = read(ULTIMATE)
    if body.get("ustamp") != stamp({key: ultimate[key] for key in KEYS}):
        return ["data/ultimate.json was changed on disk since this page loaded. Reload to see it (your changes here are lost)."]
    if body.get("stamp") != stamp(read(town_page.DATA)["towns"]):
        return ["data/buildings.json's Towns were changed on disk since this page loaded. Reload to see them (your changes here are lost)."]
    for key in KEYS:
        ultimate[key] = body["ultimate"][key]
    errors = check(read(SCHEMA), ultimate)
    if errors:
        return ["ultimate.json: " + error for error in errors]
    errors = town_page.save({"towns": body["towns"], "stamp": body["stamp"]})
    if errors:
        return errors
    write(ULTIMATE, ultimate)
    return []


TOOL = Tool("grail", "Grail & Ultimate", lambda: (COMMON / "grail_page.html").read_text(encoding="utf-8"), state, save,
            problem=town_page.problem)
