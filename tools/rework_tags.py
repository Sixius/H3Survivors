"""Which spells, skills, Hero specialties and creature abilities the author has
tagged for a rework or a rebalance, for the Assets tab's "Rework or rebalance"
list (tools/assets_page.py) and the buttons in the Spells, Spell casting, Skills,
Heroes and Creature abilities tabs (editor_common/rework.js). A reminder only:
the game never reads it.

Kept in docs/REWORK-TAGS.md, one line an entry, under a heading a group:

    - Fireball [fireball]: rework, rebalance (Ultimate only)

A spell or skill is tagged for all of it or for its Ultimate level only, each for
the rework and for the rebalance.
The id in brackets ties the line to its entry. A line whose entry is gone from
the data is kept. What should change goes in the entry's notes box
(tools/change_notes.py), not here.
"""
import re
import threading

import unused_content
from page_server import REPO, read

TAGS_FILE = REPO / "docs" / "REWORK-TAGS.md"
DATA = REPO / "data"
# Held to read the file and over a whole Save: two tabs may tag at the same moment.
LOCK = threading.RLock()
# Tag -> how the file says it. All of an entry covers its Ultimate level, so it has
# one tag a kind at most.
TAGS = {"rework": "rework", "rework_ultimate": "rework (Ultimate only)",
        "rebalance": "rebalance", "rebalance_ultimate": "rebalance (Ultimate only)"}
# Group -> its heading. The ids are content_switches' and unused_content's, so an
# entry has the same key ("spells/fireball") in each of the Assets tab's lists.
GROUPS = {"spells": "Spells", "skills": "Secondary skills", "specialties": "Hero specialties",
          "ally_abilities": "Creature abilities: yours", "enemy_abilities": "Creature abilities: enemies'"}
# The groups with an Ultimate level.
WITH_ULTIMATE = ("spells", "skills")
LINE = re.compile(r"^- (.*) \[([a-z0-9_]+)\]: ([A-Za-z, ()]+?)\s*$")
HEAD = """# Tagged for a rework or a rebalance

The author's reminders of which spells, skills, Hero specialties and creature
abilities still need work, set with the Rework and Rebalance buttons in the
editors (`python tools/main_editor.py assets` lists them), which rewrite this file.
"rework": how it works should change. "rebalance": its numbers should.
"(Ultimate only)": only its Ultimate level, the other levels stay as they are;
without it, every level. What exactly should change, if written down, is in docs/CHANGE-NOTES.md.
"""


def _in_order(tags) -> list:
    """The tags in TAGS' order, without an Ultimate one whose whole entry is tagged."""
    return [tag for tag in TAGS if tag in tags and tag.removesuffix("_ultimate") not in set(tags) - {tag}]


def _parse() -> dict:
    """{"<group>/<id>": (name, [tags])} in the file's order."""
    headings = {heading: group for group, heading in GROUPS.items()}
    found, group = {}, None
    for line in TAGS_FILE.read_text(encoding="utf-8").splitlines() if TAGS_FILE.is_file() else []:
        if line.startswith("## "):
            group = headings.get(line[3:].strip())
        match = LINE.match(line)
        if match and group:
            name, entry, tags = match.groups()
            said = [word.strip() for word in tags.split(",")]
            on = _in_order([tag for tag, words in TAGS.items() if words in said])
            if on:
                found[f"{group}/{entry}"] = (name, on)
    return found


def read_tags() -> dict:
    """{"<group>/<id>": [tags]} of every tagged entry."""
    with LOCK:
        return {key: tags for key, (_, tags) in _parse().items()}


def _item(group: str, entry_id: str, name: str, pic: str, sub: str, facts: list) -> dict:
    return unused_content._item(entry_id, name, pic, [], facts, (), sub) | {"key": f"{group}/{entry_id}"}


def state(switches: dict) -> dict:
    """Every group with its entries. The spells and the creature
    abilities are the switches' own entries (content_switches.state())."""
    skills = read(DATA / "skills.json")["skills"]
    names = {e["id"]: e["name"] for e in read(DATA / "spells.json")["spells"] + skills
             + read(DATA / "creatures_h3.json")["creatures"]}
    items = {group["id"]: group["items"] for group in switches["groups"]}
    items["skills"] = [_item("skills", s["id"], s["name"], "skill/" + s["id"],
                             "" if s["status"] in unused_content.WORKING else "Not built yet",
                             [["What it does", next(iter(s.get("level_descriptions", [])), "")]]) for s in skills]
    items["specialties"] = []
    for hero in read(DATA / "heroes.json")["heroes"]:
        specialty = unused_content._specialty_text(hero["specialty"], names)
        town = unused_content._title(hero["town"])
        items["specialties"].append(_item(
            "specialties", hero["id"], f"{hero['name']}: {specialty}", f"hero/{hero['id']}/portrait",
            town + ("" if hero["status"] == "enabled" else ", not playable"),
            [["Hero", hero["name"]], ["Town", town], ["Specialty", specialty]]))
    return {"groups": [{"id": group, "name": name, "note": "", "items": items[group]} for group, name in GROUPS.items()]}


def problems(changes: dict) -> list:
    """What stops a Save of changes ({"<group>/<id>": [tags as the page loaded them, new tags]})."""
    now = read_tags()
    errors = []
    for key, change in changes.items():
        if key.partition("/")[0] not in GROUPS or not re.fullmatch(r"\w+/[a-z0-9_]+", key) \
                or not isinstance(change, list) or len(change) != 2 \
                or not all(isinstance(tags, list) and all(tag in TAGS for tag in tags) for tags in change):
            return [f"{key}: not a rework or rebalance tag."]
        if len(_in_order(change[1])) != len(set(change[1])):
            return [f"{key}: tagged both for all of it and for its Ultimate only."]
        if key.partition("/")[0] not in WITH_ULTIMATE and any(tag.endswith("_ultimate") for tag in change[1]):
            return [f"{key}: it has no Ultimate level to tag."]
        if set(now.get(key, [])) not in (set(change[0]), set(change[1])):
            errors.append(f"{key}: its tags were changed on disk since this page loaded. Reload to see them.")
    return errors


def write(changes: dict, names: dict) -> None:
    """Writes the changed tags (as problems() takes them, checked first); names is {key: name}."""
    if not changes:
        return
    tagged = _parse()
    for key, (_, new) in changes.items():
        if new:
            name = names.get(key) or tagged.get(key, (key.partition("/")[2],))[0]
            tagged[key] = (name, _in_order(new))
        else:
            tagged.pop(key, None)
    parts = [HEAD]
    for group, heading in GROUPS.items():
        lines = sorted((name.lower(), f"- {name} [{key.partition('/')[2]}]: {', '.join(TAGS[tag] for tag in tags)}")
                       for key, (name, tags) in tagged.items() if key.startswith(group + "/"))
        if lines:
            parts.append(f"## {heading}\n\n" + "\n".join(line for _, line in lines) + "\n")
    TAGS_FILE.write_text("\n".join(parts), encoding="utf-8", newline="\n")
