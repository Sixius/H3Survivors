"""Tabs of tools/main_editor.py for data files of settings and for the map's places:

- Map places: every place on the adventure map (data/map_objects.json objects),
  a list with its words, what it does and where it stands, and every field.
- Map place rules: the rules all places share (map_objects.json rules).
- Hero levels: Experience per level, pickups, level-up cards (progression.json).
- Balance: difficulties, enemies, waves, map, resources and the rest (balance.json).
- Feel: how things look and move: effects, numbers, bars, music (feel.json).

The settings tabs show a file's parts in a list, each with its schema
description, and the chosen part in the shared form with each field's
description under it. Save writes the file, checked against its schema.
"""
from page_server import COMMON, REPO, Tool, entries_tool, file_stamp, read, write_changes

DATA = REPO / "data"


def sections_tool(name: str, title: str, file: str, intro: str, keys: list = None) -> Tool:
    """A tab for the parts of one data file (keys, or all but _meta), one part at
    a time. Save changes only what differs, so the file keeps its look."""
    path = DATA / file
    schema_path = DATA / "schemas" / (path.stem + ".schema.json")

    def parts() -> list:
        return keys or [k for k in read(path) if k != "_meta"]

    def state() -> dict:
        data = read(path)
        return {"title": title, "intro": intro, "file": f"data/{file}", "schema": read(schema_path), "keys": parts(),
                "notes": {}, "data": {k: data[k] for k in parts() if k in data}, "stamp": file_stamp(path)}

    def save(body: dict) -> list:
        if body.get("stamp") != file_stamp(path):
            return [f"data/{file} was changed on disk since this page loaded. Reload to see it (your changes here are lost)."]
        new = body.get("data")
        if not isinstance(new, dict):
            return ["The page sent no data."]
        data = read(path)
        for key in parts():
            if key in new:
                data[key] = new[key]
        return write_changes(path, data, read(schema_path))

    page = lambda: (COMMON / "sections_page.html").read_text(encoding="utf-8").replace("__TITLE__", title)
    return Tool(name, title, page, state, save)


MAP_PLACES = entries_tool("map_places", "Map places", DATA / "map_objects.json", "objects", "map_places_page.html")
MAP_RULES = sections_tool("map_rules", "Map place rules", "map_objects.json",
                          "The rules every place on the adventure map shares: how near the Hero must come, how far apart places stand, the visited tint, flags and creature banks.",
                          ["rules"])
PROGRESSION = sections_tool("hero_levels", "Hero levels", "progression.json",
                            "Experience needed for each Hero level, Experience pickups, and the level-up cards.")
BALANCE = sections_tool("balance", "Balance", "balance.json",
                        "Difficulties, enemies and their waves, the map, resources, chests, allies, Morale and Luck, the Hero's stats, sound mixing and the rest.")
FEEL = sections_tool("feel", "Feel", "feel.json",
                     "How things look and move: hits and deaths, damage numbers, bars, the minimap, spell effects, the camera, messages and music.")
