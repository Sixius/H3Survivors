"""HoMM3's content that H3 Survivors doesn't use yet, in one list for the Assets
tab (tools/assets_page.py): spells, secondary skills, artifacts, Heroes, Hero
specialties, creatures and Town buildings, each with why it is unused and the
imported pictures of it.

Read from the data files' own status fields (spells.json "unbuilt"/"no_use"/"not_offered",
skills.json "unbuilt", artifacts.json "planned", heroes.json "unused"), and:
- a specialty is unused when its Hero is unused or the spell or skill it
  boosts isn't built;
- a creature is unused as an ally when it belongs to no Town (allies come
  from the Hero's Town), and its ability when tools/project_status.py counts it
  as one and data/abilities.json doesn't have it ("creatures"), or has it only
  for the enemy side ("enemy_creatures");
- a Town building is unused when buildings.json lists it under the Town's
  "unused", or the Town's building icons (town/<town>/icon/) have it and
  buildings.json doesn't. One on "unused" with a cost is built but held back
  (TownRules.use_held_back), and shows what it would cost and give.
"""
import json

from page_server import ART, REPO
from project_status import ABILITY_CREATURES

DATA = REPO / "data"
WORKING = {"enabled", "working"}


def _load(name: str) -> dict:
    return json.loads((DATA / name).read_text(encoding="utf-8"), strict=False)


def _pic(asset_id: str) -> str:
    """The imported picture's path under assets/imported/, or "" when there is none."""
    return asset_id + ".png" if (ART / (asset_id + ".png")).is_file() else ""


def _title(text: str) -> str:
    return text.replace("_", " ").title()


def _item(item_id: str, name: str, pic_id: str, why: list, facts: list, assets: list = (),
          sub: str = "", tags: list = ()) -> dict:
    """One entry: what it is, why it is unused (in sentences, and as short tags), a line
    under its name, facts in rows, and its imported art."""
    shown = [a for a in [pic_id, *assets] if _pic(a)]
    return {"id": item_id, "name": name, "pic": _pic(pic_id), "why": why, "sub": sub, "tags": list(tags),
            "facts": [[k, v] for k, v in facts if v not in (None, "", [])], "assets": list(dict.fromkeys(shown))}


def _spells(spells: list) -> list:
    out = []
    for s in spells:
        if s.get("not_offered"):
            why = ["Built but held back (spells.json \"not_offered\"): no level-up or place teaches it and no "
                   f"scroll casts it. The console's give_spell {s['id']} still teaches it."]
            tag = "held back"
        elif s["status"] in WORKING:
            continue
        elif s["status"] == "unbuilt":
            why, tag = ["Not built yet."], "not built"
        else:
            why, tag = ["Left out: nothing for it to do in this game."], "left out"
        school = _title(s["school"]) if s["school"] != "all" else "Every school"
        out.append(_item(s["id"], s["name"], "spell/" + s["id"], why, [
            ["School", school],
            ["Level", s.get("spell_level")], ["Spell Points", s.get("mana_cost")], ["What it does", s.get("description")]], (),
            f"{school}, level {s.get('spell_level')}", [tag]) | {"school": s["school"], "level": s.get("spell_level")})
    return out


def _skills(skills: list) -> list:
    return [_item(s["id"], s["name"], "skill/" + s["id"], ["Not built yet."],
                  [["What it does", next(iter(s.get("level_descriptions", [])), "")]],
                  ["skill/" + s["id"] + "_advanced", "skill/" + s["id"] + "_expert"], "", ["not built"])
            for s in skills if s["status"] not in WORKING]


def _artifacts(artifacts: list) -> list:
    out = []
    for a in artifacts:
        if a["status"] in WORKING and not a.get("not_offered"):
            continue
        off = a["status"] in WORKING
        bonuses = ", ".join(f"{_title(k)} {v:+}" if isinstance(v, (int, float)) and not isinstance(v, bool)
                            else _title(k) for k, v in (a.get("bonuses") or {}).items())
        out.append(_item(a["id"], a["name"], "artifact/" + a["id"], ["Built but switched off (artifacts.json \"not_offered\"): never found in a run nor forged."
                                                                  if off else "Not built yet (planned)."], [
            ["Class", _title(a["class"])], ["Slot", _title(a["slot"])], ["Bonuses", bonuses]], (),
            f"{_title(a['class'])}, {_title(a['slot'])}", ["switched off" if off else "planned"]))
    return out


def _specialty_text(spec: dict, names: dict) -> str:
    """A Hero's specialty in words, such as "Sorcery, +5% a level"."""
    if not spec:
        return "None"
    if "skill" in spec or "spell" in spec:
        target = spec.get("skill") or spec.get("spell")
        per = spec.get("per_level")
        return names.get(target, _title(target)) + (f", +{per * 100:g}% a level" if per else "")
    if "stat" in spec:
        return f"{spec.get('name') or _title(spec['stat'])} +{spec.get('value')}"
    if "creature" in spec:
        return names.get(spec["creature"], _title(spec["creature"]))
    if "war_machine" in spec:
        return _title(spec["war_machine"])
    if "resource" in spec:
        return f"+{spec.get('amount', 1)} {_title(spec['resource'])} a day"
    return ", ".join(f"{k} {v}" for k, v in spec.items())


def _heroes(heroes: list, spell_status: dict, skill_status: dict, names: dict) -> tuple:
    """The unused Heroes, and the specialties that don't work or whose Hero is unused."""
    out, specs = [], []
    for h in heroes:
        spec = h["specialty"] or {}
        broken = ""
        if "spell" in spec and spell_status.get(spec["spell"]) not in WORKING:
            broken = f"The spell it boosts, {names.get(spec['spell'], spec['spell'])}, isn't built."
        if "skill" in spec and skill_status.get(spec["skill"]) not in WORKING:
            broken = f"The skill it boosts, {names.get(spec['skill'], spec['skill'])}, isn't built."
        spec_text = _specialty_text(spec, names)
        portrait = f"hero/{h['id']}/portrait"
        hero_facts = [["Town", _title(h["town"])], ["Class", _title(h["class"])], ["Specialty", spec_text],
                      ["Starting spell", names.get(h["starting_spell"], h["starting_spell"]) if h["starting_spell"] else ""],
                      ["Starting skills", ", ".join(f"{names.get(s['id'], s['id'])} ({['', 'Basic', 'Advanced', 'Expert'][s['level']]})"
                                                    for s in h.get("starting_skills") or [])]]
        if h["status"] != "enabled":
            why, tags = ["Not playable (heroes.json status \"unused\")."], ["not playable"]
            if broken:
                why.append("Specialty: " + broken)
                tags.append("specialty not built")
            start = h["starting_spell"]
            if start and spell_status.get(start) not in WORKING:
                why.append(f"Its starting spell, {names.get(start, start)}, isn't built.")
                tags.append("starting spell not built")
            out.append(_item(h["id"], h["name"], portrait, why, hero_facts, [f"hero/{h['id']}/portrait_small"],
                             f"{_title(h['town'])}, {_title(h['class'])}", tags))
        if broken or h["status"] != "enabled":
            why, tags = ([broken], ["boosts what isn't built"]) if broken else ([], [])
            if h["status"] != "enabled":
                why.append(f"Its Hero, {h['name']}, isn't playable.")
                tags.append("Hero not playable")
            specs.append(_item(h["id"], spec_text, portrait, why,
                               [["Hero", h["name"]], ["Town", _title(h["town"])], ["Specialty", spec_text]], (),
                               f"{h['name']}, {_title(h['town'])}", tags))
    return out, specs


def _creatures(creatures: list, abilities: dict) -> list:
    has_ability = set(abilities.get("creatures", {})) | set(abilities.get("spell_immunity", []))
    enemy_names = abilities.get("enemy_abilities", {})
    out = []
    for c in creatures:
        why, tags = [], []
        neutral = c["town"] == "neutral"
        as_enemy = [enemy_names.get(a, {}).get("name", _title(a)) for a in abilities.get("enemy_creatures", {}).get(c["id"], [])]
        if neutral:
            why.append("Never your ally: it belongs to no Town, and allies come from the Hero's Town. Only an enemy.")
            tags.append("never an ally")
        if c["id"] in ABILITY_CREATURES and c["id"] not in has_ability:
            if not as_enemy:
                why.append("Its HoMM3 ability isn't built (abilities.json).")
                tags.append("ability not built")
            elif not neutral:  # one that is never an ally needs its ability only as an enemy
                why.append("Its HoMM3 ability works only when it is an enemy, not as your ally (abilities.json).")
                tags.append("ability only as an enemy")
        if why:
            out.append(_item(c["id"], c["name"], "ui/creature_big/" + c["id"], why, [
                ["Town", _title(c["town"])], ["Level", f"{c['level']}{' (upgraded)' if c['upgraded'] else ''}"],
                ["Attack / Defense", f"{c['att']} / {c['def']}"], ["Damage", f"{c['dmg_min']}-{c['dmg_max']}"],
                ["Health", c["hp"]], ["Abilities as an enemy", ", ".join(as_enemy)]], ["ui/creature_small/" + c["id"]],
                f"{_title(c['town'])}, level {c['level']}", tags))
    return out


def _buildings(buildings: dict, towns: list, names: dict) -> list:
    known = {}
    for t in buildings["towns"]:
        for b in t["buildings"] + t["unused"]:
            if b.get("name"):
                known.setdefault(b["id"], b["name"])
    rosters = {t["id"]: {int(r["tier"]): r for r in t.get("creatures") or []} for t in towns}
    town_names = {t["id"]: t["name"] for t in towns}

    def name_of(town: str, bid: str) -> str:
        if bid.startswith("dwelling_"):
            parts = bid.split("_")
            tier = int(parts[1])
            row = rosters.get(town, {}).get(tier, {})
            creature = row.get("upgraded" if "upgraded" in parts else "base")
            return f"Level {tier} dwelling{' (upgraded)' if 'upgraded' in parts else ''}: {names.get(creature, creature)}"
        return known.get(bid, _title(bid))

    out = []
    for t in buildings["towns"]:
        town = t["id"]
        listed = {b["id"] for b in t["buildings"]} | {b for row in t.get("hall") or [] for b in row} | {d["id"] for d in t["decorations"]}
        on_unused = {b["id"]: b for b in t["unused"]}
        unused = {bid: b.get("name") for bid, b in on_unused.items()}
        icons = ART / "town" / town / "icon"
        for path in sorted(icons.glob("*.png")) if icons.is_dir() else []:
            if path.stem not in listed:
                unused.setdefault(path.stem, None)
        for bid, name in unused.items():
            entry = on_unused.get(bid, {})
            if entry.get("cost"):
                why = ["Built but held back (on the Town's \"unused\" list in buildings.json, with a cost). The "
                       "console's town_held_back switches the held-back buildings on until the game closes."]
                tag = "held back"
            elif entry:
                why, tag = ["On the Town screen's \"unused\" list in buildings.json: shown, but can't be built."], "can't be built"
            else:
                why, tag = ["Its icon is imported, but buildings.json doesn't have it."], "not in buildings.json"
            cost = ", ".join(f"{amount} {_title(resource)}" for resource, amount in entry.get("cost", {}).items())
            gives = entry.get("description", "").replace("{", "").replace("}", "")
            town_name = town_names.get(town, _title(town))
            out.append(_item(f"{town}/{bid}", name or name_of(town, bid), f"town/{town}/icon/{bid}", why,
                             [["Town", town_name], ["Id", bid], ["Cost", cost], ["What it does", gives]],
                             [f"town/{town}/{bid}"], town_name, [tag]))
    return out


def content() -> dict:
    """Every group of unused content, in the order the page shows them."""
    spells = _load("spells.json")["spells"]
    skills = _load("skills.json")["skills"]
    heroes = _load("heroes.json")["heroes"]
    creatures = _load("creatures_h3.json")["creatures"]
    towns = _load("towns.json")["towns"]
    artifacts = _load("artifacts.json")["artifacts"]
    names = {e["id"]: e["name"] for e in spells + skills + creatures}
    unused_heroes, specialties = _heroes(heroes, {s["id"]: s["status"] for s in spells},
                                         {s["id"]: s["status"] for s in skills}, names)
    groups = [
        ("spells", "Spells", "spells.json: not built yet, held back, or left out.", _spells(spells), len(spells)),
        ("skills", "Secondary skills", "skills.json: not built yet.", _skills(skills), len(skills)),
        ("artifacts", "Artifacts", "artifacts.json: planned, or switched off.", _artifacts(artifacts), len(artifacts)),
        ("heroes", "Heroes", "heroes.json: not playable.", unused_heroes, len(heroes)),
        ("specialties", "Hero specialties", "Their Hero isn't playable, or the spell or skill they boost isn't built.",
         specialties, len(heroes)),
        ("creatures", "Creatures", "Never your ally, or their HoMM3 ability isn't built, or only for enemies.",
         _creatures(creatures, _load("abilities.json")), len(creatures)),
        ("buildings", "Town buildings", "Can't be built: held back, on a Town's \"unused\" list, or not in buildings.json.",
         _buildings(_load("buildings.json"), towns, names), None),
    ]
    return {"groups": [{"id": gid, "name": name, "note": note, "items": items, "total": total}
                       for gid, name, note, items, total in groups]}
