"""What can be switched on or off in H3 Survivors, for the Assets tab's "Enabled in
H3S" checkboxes (tools/assets_page.py): every spell, every artifact, and every
creature ability, as the Hero's creatures and as the enemies have it.

A switch is one key in the entry, there only while the entry is off:
- spells.json and artifacts.json "not_offered": the game never brings it by
  itself (SpellData.is_offered, ArtifactManager.is_offered). A Hero who starts
  with the spell, an artifact that casts it and copies already owned still do;
- abilities.json "off", in "abilities" and "enemy_abilities": no creature of
  that side has the ability (AllyAbilities.is_on, EnemyAbilities.is_on).

What isn't built yet has no switch, as there is nothing to turn on: its box is
greyed, with why. Save writes only the entries that changed.
"""
import re

from page_server import REPO, file_stamp, read, write_changes
from unused_content import WORKING, _pic, _title

DATA = REPO / "data"
SPELLS = DATA / "spells.json"
ARTIFACTS = DATA / "artifacts.json"
ABILITIES = DATA / "abilities.json"
# Group -> (its file, where its entries are, the key that switches one off).
GROUPS = {
    "spells": (SPELLS, "spells", "not_offered"),
    "artifacts": (ARTIFACTS, "artifacts", "not_offered"),
    "ally_abilities": (ABILITIES, "abilities", "off"),
    "enemy_abilities": (ABILITIES, "enemy_abilities", "off"),
}
TARGETS = {"hero": "you", "creatures": "your creatures nearby", "both": "you and your creatures nearby"}


def _entries(data: dict, where: str) -> dict:
    """id -> entry, of a file's list or map of entries."""
    found = data[where]
    return found if isinstance(found, dict) else {entry["id"]: entry for entry in found}


def _locked(group: str, entry: dict) -> str:
    """Why the entry has no switch, or ""."""
    if group == "spells":
        if entry["status"] not in WORKING:
            return "Not built yet." if entry["status"] == "unbuilt" else "Left out: nothing for it to do in this game."
        if entry.get("artifact_only"):
            return "Only a worn artifact casts it: switch that artifact instead."
    if group == "artifacts" and entry["status"] not in WORKING:
        return "Not built yet (planned)."
    return ""


def _words(entry: dict, round_seconds: float) -> str:
    """An ability's text with its numbers in, as AbilityText.fill gives it."""
    def seconds(value: float) -> str:
        return f"{round(value, 2):g} second{'' if value == 1 else 's'}"

    def fill(match) -> str:
        key = match.group(1)
        if key in ("round", "seconds", "every"):
            rounds = {"round": 1, "seconds": entry.get("rounds", 0), "every": entry.get("every_rounds", 0)}[key]
            return seconds(rounds * round_seconds)
        if key == "target":
            return TARGETS.get(entry.get("lands_on", "hero"), "")
        path, form = re.fullmatch(r"(.*?)([+-]?%|)", key).groups()
        found = entry
        for part in path.split("."):
            found = found.get(part) if isinstance(found, dict) else None
        if not isinstance(found, (int, float)):
            return match.group(0)
        number = {"": found, "%": found * 100, "+%": (found - 1) * 100, "-%": (1 - found) * 100}[form]
        return f"{round(number, 2):g}" + ("%" if form else "")

    return re.sub(r"\{([^{}]*)\}", fill, entry.get("text", ""))


def _item(group: str, item_id: str, entry: dict, pic: str, sub: str, facts: list) -> dict:
    locked = _locked(group, entry)
    return {"id": item_id, "key": f"{group}/{item_id}", "name": entry["name"], "pic": _pic(pic), "sub": sub,
            "locked": locked, "why": [locked] if locked else [], "tags": [],
            "facts": [[k, v] for k, v in facts if v not in (None, "", [])], "assets": [pic] if _pic(pic) else []}


def _spells(data: dict) -> list:
    starters: dict = {}
    for hero in read(DATA / "heroes.json")["heroes"]:
        if hero["status"] == "enabled" and hero["starting_spell"]:
            starters.setdefault(hero["starting_spell"], []).append(hero["name"])
    casters: dict = {}
    for artifact in read(ARTIFACTS)["artifacts"]:
        for spell in artifact.get("casts_spells", []):
            casters.setdefault(spell, []).append(artifact["name"])
    out = []
    for spell_id, s in _entries(data, "spells").items():
        school = _title(s["school"]) if s["school"] != "all" else "Every school"
        out.append(_item("spells", spell_id, s, "spell/" + spell_id, f"{school}, level {s.get('spell_level')}", [
            ["What it does", s.get("description")],
            ["Even when off", "; ".join(filter(None, [
                "the starting spell of " + ", ".join(starters[spell_id]) if spell_id in starters else "",
                "cast by " + ", ".join(casters[spell_id]) if spell_id in casters else ""]))]])
            | {"school": s["school"], "level": s["spell_level"]})
    return out


def _artifacts(data: dict) -> list:
    entries = _entries(data, "artifacts")
    return [_item("artifacts", artifact_id, a, "artifact/" + artifact_id, f"{_title(a['class'])}, {_title(a['slot'])}", [
        ["Found", "Never: forged from its parts" if a.get("parts") else ""],
        ["Parts", ", ".join(entries[p]["name"] for p in a.get("parts", []))],
        ["Part of", ", ".join(b["name"] for b in entries.values() if artifact_id in b.get("parts", []))]])
        for artifact_id, a in entries.items()]


def _abilities(group: str, data: dict, names: dict) -> list:
    owners = data["creatures" if group == "ally_abilities" else "enemy_creatures"]
    out = []
    for ability_id, a in data[GROUPS[group][1]].items():
        holders = [creature for creature, abilities in owners.items() if ability_id in abilities]
        out.append(_item(group, ability_id, a, "ui/creature_big/" + holders[0] if holders else "",
                         f"{len(holders)} creature{'' if len(holders) == 1 else 's'}", [
            ["What it does", _words(a, data["round_seconds"])],
            ["Creatures", ", ".join(names.get(c, c) for c in holders)]]))
    return out


def stamps() -> dict:
    """The stamps of the files the switches are in."""
    return {"stamp": {path.name: file_stamp(path) for path in (SPELLS, ARTIFACTS, ABILITIES)}}


def state() -> dict:
    """Every group with its entries, which are on, and the files' stamps."""
    data = {path: read(path) for path in (SPELLS, ARTIFACTS, ABILITIES)}
    names = {c["id"]: c["name"] for c in read(DATA / "creatures_h3.json")["creatures"]}
    on = {f"{group}/{item_id}": not _locked(group, entry) and not entry.get(key, False)
          for group, (path, where, key) in GROUPS.items() for item_id, entry in _entries(data[path], where).items()}
    groups = [
        ("spells", "Spells", "Off: no level-up or place teaches it and no scroll, Tome or Faerie Dragon casts it.",
         _spells(data[SPELLS])),
        ("artifacts", "Artifacts", "Off: never found in a run nor forged. Copies already owned still work.",
         _artifacts(data[ARTIFACTS])),
        ("ally_abilities", "Creature abilities: yours", "Off: none of the Hero's creatures has it.",
         _abilities("ally_abilities", data[ABILITIES], names)),
        ("enemy_abilities", "Creature abilities: enemies'", "Off: no enemy creature has it.",
         _abilities("enemy_abilities", data[ABILITIES], names)),
    ]
    return {"groups": [{"id": gid, "name": name, "note": note, "items": items} for gid, name, note, items in groups],
            "on": on, **stamps()}


def save(body: dict) -> list:
    """Switches the entries whose box changed ({on: {"<group>/<id>": bool}, stamp}).
    Returns the errors; nothing is written when there are some."""
    changed: dict = {}
    errors = []
    for key, on in body["on"].items():
        group, _, item_id = key.partition("/")
        if group not in GROUPS or not isinstance(on, bool):
            return [f"{key}: not a switch."]
        path, where, switch = GROUPS[group]
        data = changed.setdefault(path, {"data": read(path), "touched": False})
        entry = _entries(data["data"], where).get(item_id)
        if entry is None:
            errors.append(f"{key}: not in data/{path.name}.")
            continue
        if _locked(group, entry):
            if on:
                errors.append(f"{entry['name']}: {_locked(group, entry)}")
            continue
        if on == (not entry.get(switch, False)):
            continue
        data["touched"] = True
        if on:
            del entry[switch]
        else:
            # Beside the name, where it is seen first.
            rest = dict(entry)
            entry.clear()
            for field, value in rest.items():
                if field != switch:
                    entry[field] = value
                if field == "name":
                    entry[switch] = True
    for path, data in changed.items():
        if data["touched"] and body.get("stamp", {}).get(path.name) != file_stamp(path):
            errors.append(f"data/{path.name} was changed on disk since this page loaded. Reload to see it (your changes here are lost).")
    if errors:
        return errors
    for path, data in changed.items():
        if data["touched"]:
            errors += write_changes(path, data["data"], read(DATA / "schemas" / (path.stem + ".schema.json")))
    return errors
