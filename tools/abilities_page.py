"""A local page for the creatures' abilities (data/abilities.json), a tab of
tools/main_editor.py (python tools/main_editor.py abilities).

Browse by ability (what it does, its numbers, which creatures have it) or by
creature (Town by Town and level, with the line its card says). Give a creature
abilities or take them away, change an ability's numbers and name, the length
of a HoMM3 round and the spell immunities. What an ability does is the game's
code (scripts/allies/ally_abilities.gd): a new ability id here only shows its
name until the code knows it. Save writes only what changed.
"""
from page_server import COMMON, REPO, Tool, check, file_stamp, read, write_changes

DATA = REPO / "data" / "abilities.json"
SCHEMA = REPO / "data" / "schemas" / "abilities.schema.json"
CREATURES = REPO / "data" / "creatures_h3.json"
KEYS = ["round_seconds", "abilities", "creatures", "spell_immunity"]
# The fields of an ability that name creatures.
CREATURE_LISTS = ["ids", "immune"]


def _creatures() -> list:
    """The creatures' ids, names, Towns, levels and flags."""
    data = read(CREATURES)
    creatures = data["creatures"] if isinstance(data, dict) else data
    return [{key: c.get(key) for key in ("id", "name", "town", "level", "upgraded", "flags")} for c in creatures]


def state() -> dict:
    """The page's data, with the stamp that tells a later save whether the file changed."""
    data = read(DATA)
    towns = [t["id"] for t in read(REPO / "data" / "towns.json")["towns"]] if (REPO / "data" / "towns.json").is_file() else []
    return {"data": {key: data[key] for key in KEYS if key in data}, "schema": read(SCHEMA), "creatures": _creatures(),
            "towns": towns, "stamp": file_stamp(DATA)}


def save(body: dict) -> list:
    """Saves the abilities, checked against the schema and the creature ids."""
    if body.get("stamp") != file_stamp(DATA):
        return ["data/abilities.json was changed on disk since this page loaded. Reload to see it (your changes here are lost)."]
    data = read(DATA)
    for key in KEYS:
        if key in body.get("data", {}):
            data[key] = body["data"][key]
    errors = check(read(SCHEMA), data)
    ids = {c["id"] for c in _creatures()}
    for creature, abilities in data["creatures"].items():
        if creature not in ids:
            errors.append(f"creatures: no creature with the id {creature}.")
        for ability in abilities:
            if ability not in data["abilities"]:
                errors.append(f"{creature}: no ability {ability}.")
    for creature in data.get("spell_immunity", {}):
        if creature not in ids:
            errors.append(f"spell_immunity: no creature with the id {creature}.")
    for ability, entry in data["abilities"].items():
        for field in CREATURE_LISTS:
            for creature in entry.get(field, []):
                if creature not in ids:
                    errors.append(f"{ability}.{field}: no creature with the id {creature}.")
    if errors:
        return errors
    return write_changes(DATA, data)


TOOL = Tool("abilities", "Creature abilities", lambda: (COMMON / "abilities_page.html").read_text(encoding="utf-8"),
            state, save)
