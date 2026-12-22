"""Two tabs of tools/main_editor.py for the supplied data files: Creatures
(data/creatures_h3.json: each creature's stats, and its blow's reach as the
game draws it, tools/range_preview.py; python tools/main_editor.py creatures)
and Heroes (data/heroes.json: specialty, primary skills, starting spell and
skills, python tools/main_editor.py heroes).

Entries can be changed, not added or removed (each needs its art from the
install). A null stays null. Save writes only what changed, and refuses a
specialty that names a skill, spell, creature or war machine the game doesn't
have, as the game's data check (scripts/data_references.gd) would.
"""
from page_server import BALANCE, REPO, entries_tool, read
from range_preview import with_ranges

DATA = REPO / "data"
CREATURES = DATA / "creatures_h3.json"
HEROES = DATA / "heroes.json"


def _towns() -> dict:
    """Town names by id."""
    return {t["id"]: t["name"] for t in read(DATA / "towns.json")["towns"]}


def _creature_extra() -> dict:
    """What the Creatures tab shows beside the stats: abilities (the Hero's side and as an enemy), specialists and the allies'
    rules."""
    abilities = read(DATA / "abilities.json")
    balance = read(BALANCE)
    names = {key: entry.get("name", key) for key, entry in abilities["abilities"].items()}
    enemy_names = {key: entry.get("name", key) for key, entry in abilities["enemy_abilities"].items()}
    specialists: dict = {}
    for hero in read(HEROES)["heroes"]:
        creature = (hero.get("specialty") or {}).get("creature")
        if creature:
            specialists.setdefault(creature, []).append(hero["name"])
    return {"towns": _towns(),
            "abilities": {creature: [names.get(a, a) for a in own] for creature, own in abilities["creatures"].items()},
            "enemy_abilities": {creature: [enemy_names.get(a, a) for a in own]
                                for creature, own in abilities["enemy_creatures"].items()},
            "immune": sorted(abilities.get("spell_immunity", {})),
            "specialists": specialists,
            "allies": {key: balance["allies"].get(key, 0)
                       for key in ("defender_ties_up_to_level", "defender_slow_bonus", "slow_per_defense", "defend")},
            "max_slow": balance.get("enemy_behavior", {}).get("max_slow", 1.0)}


def _hero_extra() -> dict:
    """What the Heroes tab picks from: skills, spells, creatures, war machines and stats."""
    balance = read(BALANCE)
    creatures = read(CREATURES)["creatures"]
    return {
        "towns": _towns(),
        # levels: what Basic, Advanced and Expert give, for what a specialty in it adds.
        "skills": [{"id": s["id"], "name": s["name"], "status": s.get("status", "enabled"), "levels": s.get("levels", [])[:3]}
                   for s in read(DATA / "skills.json")["skills"]],
        "spells": [{key: s.get(key) for key in ("id", "name", "status", "target", "behavior", "school", "spell_level")}
                   for s in read(DATA / "spells.json")["spells"]],
        "creatures": [{key: c.get(key) for key in ("id", "name", "town", "level", "upgraded", "att", "def")} for c in creatures],
        "war_machines": [{key: w.get(key) for key in ("id", "name", "skill")}
                         for w in read(DATA / "buildings.json")["war_machines"]],
        "stats": sorted(balance["stats"]["base"]),
        "creature_specialty": balance["allies"]["specialty"],
        "specialties": balance.get("specialties", {}),
        "specialty_weeks": balance["resources"].get("specialty_weeks", 0),
    }


def _hero_errors(heroes: list) -> list:
    """What scripts/data_references.gd would refuse in the specialties."""
    skills = {s["id"] for s in read(DATA / "skills.json")["skills"]}
    spells = {s["id"] for s in read(DATA / "spells.json")["spells"]}
    creatures = {c["id"]: c["town"] for c in read(CREATURES)["creatures"]}
    machines = {w["id"] for w in read(DATA / "buildings.json")["war_machines"]}
    stats = set(read(BALANCE)["stats"]["base"])
    errors = []
    for hero in heroes:
        name = hero.get("name", hero.get("id"))
        spec = hero.get("specialty")
        if spec is not None:
            kinds = [k for k in ("skill", "spell", "stat", "war_machine", "creature", "resource") if k in spec]
            if len(kinds) != 1:
                errors.append(f"{name}: a specialty has one of skill, spell, stat, war_machine, creature or resource.")
            elif kinds[0] in ("skill", "spell") and "per_level" not in spec:
                errors.append(f"{name}: a {kinds[0]} specialty needs per_level.")
            elif kinds[0] == "stat" and ("per_level" in spec) == ("value" in spec):
                errors.append(f"{name}: a stat specialty needs per_level or value, not both.")
            elif kinds[0] == "stat" and not ("name" in spec and "icon" in spec):
                errors.append(f"{name}: a stat specialty needs a name and an icon.")
            elif kinds[0] == "stat" and spec["stat"] not in stats:
                errors.append(f"{name}: no stat {spec['stat']} in balance.json.")
            elif kinds[0] == "skill" and spec["skill"] not in skills:
                errors.append(f"{name}: no skill {spec['skill']}.")
            elif kinds[0] == "spell" and spec["spell"] not in spells:
                errors.append(f"{name}: no spell {spec['spell']}.")
            elif kinds[0] == "war_machine" and spec["war_machine"] not in machines:
                errors.append(f"{name}: no war machine {spec['war_machine']}.")
            elif kinds[0] == "creature" and creatures.get(spec["creature"]) != hero.get("town"):
                errors.append(f"{name}: {spec['creature']} is not a creature of the Hero's Town.")
            elif "value" in spec and kinds[0] != "stat":
                errors.append(f"{name}: only a stat specialty has value.")
        if hero.get("starting_spell") is not None and hero["starting_spell"] not in spells:
            errors.append(f"{name}: no spell {hero['starting_spell']} to start with.")
        for skill in hero.get("starting_skills") or []:
            if skill.get("id") not in skills:
                errors.append(f"{name}: no skill {skill.get('id')} to start with.")
    return errors


def _with_check(tool, check):
    """The tool, its Save refusing what check(entries) finds first."""
    plain = tool.save

    def save(body: dict) -> list:
        entries = body.get("entries")
        errors = check(entries) if isinstance(entries, list) else []
        return errors or plain(body)

    tool.save = save
    return tool


CREATURES_TOOL = with_ranges(entries_tool("creatures", "Creatures", CREATURES, "creatures", "creatures_page.html",
                                           _creature_extra))
HEROES_TOOL = _with_check(entries_tool("heroes", "Heroes", HEROES, "heroes", "heroes_page.html", _hero_extra),
                          _hero_errors)
