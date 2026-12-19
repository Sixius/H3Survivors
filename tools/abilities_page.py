"""A local page for the creatures' abilities (data/abilities.json), a tab of
tools/main_editor.py (python tools/main_editor.py abilities).

An ability has a version for the Hero's creatures and one for enemies, each with
its own numbers, words and creatures. Browse either by ability (what it does,
with its numbers in, and which creatures have it) or by creature (both its lists,
with the lines its card says), or all of them in a table with a note for Claude
on each. Give a creature abilities or take them away, change an ability's
numbers and words, the length of a HoMM3 round and the spell immunities. What an
ability does is the game's code (scripts/allies/ally_abilities.gd,
scripts/enemy_abilities.gd): a new ability id here only shows its name and text
until the code knows it. Save writes only what changed.
"""
from page_server import COMMON, REPO, Tool, check, file_stamp, read, write_changes

DATA = REPO / "data" / "abilities.json"
SCHEMA = REPO / "data" / "schemas" / "abilities.schema.json"
CREATURES = REPO / "data" / "creatures_h3.json"
KEYS = ["round_seconds", "abilities", "creatures", "enemy_abilities", "enemy_creatures", "spell_immunity"]
# Each side: its abilities and which creatures have them.
SIDES = {"abilities": "creatures", "enemy_abilities": "enemy_creatures"}
# The fields of an ability that name creatures, and those that name spells.
CREATURE_LISTS = ["ids", "immune"]
SPELL_LISTS = ["spells", "immune_spells", "vulnerable_spells"]
# What an ability of a kind needs (scripts/data_references.gd).
NEEDS = {"hold": ["slow", "rounds"], "caster": ["every_rounds"], "resistance": ["chance"]}


def _creatures() -> list:
    """The creatures' ids, names, Towns, levels and flags."""
    data = read(CREATURES)
    creatures = data["creatures"] if isinstance(data, dict) else data
    return [{key: c.get(key) for key in ("id", "name", "town", "level", "upgraded", "flags")} for c in creatures]


def state() -> dict:
    """The page's data, with the stamp that tells a later save whether the file changed."""
    data = read(DATA)
    return {"data": {key: data[key] for key in KEYS if key in data}, "schema": read(SCHEMA), "creatures": _creatures(),
            "towns": {t["id"]: t["name"] for t in read(REPO / "data" / "towns.json")["towns"]}, "stamp": file_stamp(DATA)}


def names(side: str) -> dict:
    """{id: name} of one side's abilities, for the notes' headings."""
    return {key: entry.get("name", key) for key, entry in read(DATA).get(side, {}).items()}


def problems(data: dict) -> list:
    """What the game's data check would refuse: ids of creatures, abilities and spells
    that don't exist, and what an ability's kind needs."""
    creatures = {c["id"] for c in _creatures()}
    spells = {s["id"] for s in read(REPO / "data" / "spells.json")["spells"]}
    errors = []

    def known(ids, found, where: str, what: str) -> None:
        errors.extend(f"{where}: no {what} with the id {i}." for i in ids if i not in found)

    for side, owners in SIDES.items():
        known(data[owners], creatures, owners, "creature")
        for creature, abilities in data[owners].items():
            known(abilities, data[side], f"{owners}.{creature}", "ability")
        for ability, entry in data[side].items():
            where = f"{side}.{ability}"
            for field in CREATURE_LISTS:
                known(entry.get(field, []), creatures, f"{where}.{field}", "creature")
            for field in SPELL_LISTS:
                known(entry.get(field, []), spells, f"{where}.{field}", "spell")
            if "creature" in entry:
                known([entry["creature"]], creatures, f"{where}.creature", "creature")
            known(entry.get("immune_to", []), data["enemy_abilities"], f"{where}.immune_to", "enemy ability")
            errors.extend(f"{where}: the kind {entry['kind']} needs {key}."
                          for key in NEEDS.get(entry.get("kind", ""), []) if key not in entry)
    known(data.get("spell_immunity", {}), creatures, "spell_immunity", "creature")
    return errors


def save(body: dict) -> list:
    """Saves the abilities, checked against the schema and the ids they name."""
    if body.get("stamp") != file_stamp(DATA):
        return ["data/abilities.json was changed on disk since this page loaded. Reload to see it (your changes here are lost)."]
    data = read(DATA)
    for key in KEYS:
        if key in body.get("data", {}):
            data[key] = body["data"][key]
    errors = check(read(SCHEMA), data) or problems(data)
    return errors or write_changes(DATA, data)


TOOL = Tool("abilities", "Creature abilities", lambda: (COMMON / "abilities_page.html").read_text(encoding="utf-8"),
            state, save)
