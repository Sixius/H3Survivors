"""A tab of tools/main_editor.py (python tools/main_editor.py odds): what each
Hero and Town can get on level-up, as tables of odds.

- Skills by class: each Hero class's secondary skill weights
  (data/classes.json, skill_weights), with each skill's share of the class's
  total, or its chance to be among a first level-up's cards.
- Spells by Town: each spell's chance by Town (data/spells.json, chance), with
  its share of the spells of its level, as the game draws one level at a time,
  or its chance to be among a shrine's choices. A chance of 0 means the Town
  bans the spell, or that its Mage Guild can't hold the level (then it is always
  offered, at banned_spell_weight); the page shows the odds with the Town spell bans option on
  (banned spells never offered) or off (offered at progression.json's
  banned_spell_weight).
- Banned skills: a weight of 0 means the class is never offered the skill
  (HoMM3's bans, such as Necromancy outside Necropolis); they are marked
  "banned" in the tables and listed for each class and Hero.
- Town: Might or Magic: one class (a Town's Might or Magic Heroes, all offered
  the same), its skills, banned skills and its Town's spells, with its Heroes
  and what each starts with; a Hero picked counts their starting skills and
  spell.
- Creature roles: each Town's creatures, tier by tier, as the Hero's allies
  play them (AllyManager.role_for): shooters support, otherwise Attack against
  Defense decides, a tie by level (balance.json, allies.defender_ties_up_to_level).
  Shown only; Attack and Defense are changed in the Creatures tab.

The numbers can be changed in the tables. Save writes only what changed. The
share leaves out skills and spells not in the game (status), as the game does;
the Mage Guild's favored skill and Luck change the odds during a run and are
not counted here.
"""
from page_server import COMMON, REPO, Tool, check, file_stamp, read, write_changes

DATA = REPO / "data"
CLASSES = DATA / "classes.json"
SPELLS = DATA / "spells.json"


def state() -> dict:
    """The page's data: the classes' skill weights, the spells' odds, the Towns, Heroes and
    creatures."""
    progression = read(DATA / "progression.json")
    return {
        "classes": [{"id": c["id"], "name": c["name"], "skill_weights": c["skill_weights"]}
                    for c in read(CLASSES)["classes"]],
        "skills": [{"id": s["id"], "name": s["name"], "status": s.get("status", "enabled")}
                   for s in read(DATA / "skills.json")["skills"]],
        "spells": [{key: s.get(key) for key in ("id", "name", "status", "school", "spell_level", "chance", "always_offered", "not_offered", "artifact_only")}
                   for s in read(SPELLS)["spells"]],
        "towns": [{"id": t["id"], "name": t["name"], "hero_classes": t.get("hero_classes") or {}, "guild_top": t["mage_guild_max_level"],
                   "creatures": t.get("creatures") or []} for t in read(DATA / "towns.json")["towns"]],
        "heroes": [{key: h.get(key) for key in ("id", "name", "class", "town", "status", "starting_spell", "starting_skills")}
                   for h in read(DATA / "heroes.json")["heroes"]],
        "creatures": [{key: c.get(key) for key in ("id", "name", "town", "level", "upgraded", "att", "def", "flags")}
                      for c in read(DATA / "creatures_h3.json")["creatures"]],
        "rules": {key: progression.get(key) for key in ("skill_choices", "skill_cap", "spell_cap", "owned_weight", "banned_spell_weight")}
        | shrine_rules(),
        "ties_up_to_level": read(DATA / "balance.json")["allies"]["defender_ties_up_to_level"],
        "stamps": {"classes": file_stamp(CLASSES), "spells": file_stamp(SPELLS)},
    }


def shrine_rules() -> dict:
    """How many spells a shrine shows (the most any does), and the spell levels shrines teach."""
    effects = [entry.get("effect", {}) for entry in read(DATA / "map_objects.json")["objects"]]
    shrines = [e for e in effects if e.get("type") == "learn_spell"]
    return {"shrine_choices": max((e["choices"] for e in shrines), default=1),
            "shrine_levels": sorted({e["spell_level"] for e in shrines})}


def save(body: dict) -> list:
    stamps = body.get("stamps", {})
    if stamps.get("classes") != file_stamp(CLASSES) or stamps.get("spells") != file_stamp(SPELLS):
        return ["data/classes.json or data/spells.json was changed on disk since this page loaded. "
                "Reload to see it (your changes here are lost)."]
    errors = []
    classes = read(CLASSES)
    weights = body.get("weights", {})
    for entry in classes["classes"]:
        for skill, value in weights.get(entry["id"], {}).items():
            if skill not in entry["skill_weights"]:
                errors.append(f"{entry['id']}: no skill weight {skill}.")
            else:
                entry["skill_weights"][skill] = value
    spells = read(SPELLS)
    chances = body.get("chances", {})
    for spell in spells["spells"]:
        for town, value in chances.get(spell["id"], {}).items():
            if town not in spell["chance"]:
                errors.append(f"{spell['id']}: no chance for {town}.")
            else:
                spell["chance"][town] = value
    if errors:
        return errors
    # Both checked before either is written.
    errors = ["classes.json: " + e for e in check(read(DATA / "schemas" / "classes.schema.json"), classes)]
    errors += ["spells.json: " + e for e in check(read(DATA / "schemas" / "spells.schema.json"), spells)]
    return errors or write_changes(CLASSES, classes) or write_changes(SPELLS, spells)


TOOL = Tool("odds", "Odds and roles", lambda: (COMMON / "odds_page.html").read_text(encoding="utf-8"), state, save)
