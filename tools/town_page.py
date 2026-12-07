"""A local page for editing the Towns' buildings (data/buildings.json, towns).

    python tools/town_page.py            # serves the page and opens it
    python tools/town_page.py --no-open
    python tools/main_editor.py town         # the same, among the other editors' tabs

The page draws a Town as the game does: the decorations and the built
buildings back to front by z, an upgrade in place of what it upgrades, a horde
in place of its tier's dwelling. Tick what is built to see any stage. Drag a
building to move it (arrow keys a pixel, Shift for 10); pick one to change its
name, cost, requirements and the rest. The rows of the Town Hall window are
edited below the picture. Save writes data/buildings.json (its `_meta`, war
machines and market are kept as they are). Run tools\\check.ps1 afterwards.
"""
import argparse
import json
import re
import sys

from page_server import ART, COMMON, REPO, Tool, check, gold_scale, read, serve, stamp, write

DATA = REPO / "data" / "buildings.json"
SCHEMA = REPO / "data" / "schemas" / "buildings.schema.json"
PORT = 8138


def state() -> dict:
    """The page's data, with the stamp that tells a later save whether the file changed.
    Also each Town's pictures and the Gold scale."""
    data = read(DATA)
    pictures = {}
    for town in data["towns"]:
        folder = ART / "town" / town["id"]
        pictures[town["id"]] = {
            "art": sorted(p.stem for p in folder.glob("*.png")),
            "outline": sorted(p.stem for p in (folder / "outline").glob("*.png")),
        }
    # The game scales gold_per_day as it loads it (balance.json, gold_rewards).
    scale = gold_scale("buildings.json", "towns.*.buildings.*.gold_per_day")
    return {"towns": data["towns"], "schema": read(SCHEMA), "pictures": pictures, "stamp": stamp(data["towns"]),
            "gold_scale": scale}


def links(town: dict) -> list:
    """What a schema can't check: ids that must name something in the same Town."""
    where = f"{town['id']}: "
    errors = []
    buildings = [b["id"] for b in town["buildings"]]
    known = buildings + [u["id"] for u in town["unused"]]
    for kind, ids in (("building", buildings), ("decoration", [d["id"] for d in town["decorations"]])):
        for each in sorted({i for i in ids if ids.count(i) > 1}):
            errors.append(where + f"the {kind} id {each} is used more than once.")
    for entry in town["buildings"]:
        for need in entry.get("requires", []):
            if need not in buildings:
                errors.append(where + f"{entry['id']} requires {need}, which isn't a building of this Town.")
        if entry.get("upgrades") and entry["upgrades"] not in buildings:
            errors.append(where + f"{entry['id']} upgrades {entry['upgrades']}, which isn't a building of this Town.")
    for entry in town["decorations"]:
        if entry.get("with") and entry["with"] not in buildings:
            errors.append(where + f"the decoration {entry['id']} comes with {entry['with']}, which isn't a building of this Town.")
    hall = [i for row in town["hall"] for i in row]
    for each in hall:
        if each not in known:
            errors.append(where + f"the Town Hall window lists {each}, which is neither a building nor unused.")
    for each in sorted({i for i in hall if hall.count(i) > 1}):
        errors.append(where + f"the Town Hall window lists {each} more than once.")
    return errors


def save(body: dict) -> list:
    """Saves the Towns' buildings, checked against the schema and their links; Towns can't
    be added or removed."""
    data = read(DATA)
    if body.get("stamp") != stamp(data["towns"]):
        return ["data/buildings.json's Towns were changed on disk since this page loaded. Reload to see them (your changes here are lost)."]
    towns = body["towns"]
    if sorted(t.get("id", "") for t in towns) != sorted(t["id"] for t in data["towns"]):
        return ["Towns themselves can't be added or removed here."]
    for town in towns:
        town["hall"] = [row for row in town.get("hall", []) if row]
    data["towns"] = towns
    errors = check(read(SCHEMA), data)
    if not errors:
        for town in towns:
            errors += links(town)
    if errors:
        return errors
    write(DATA, data)
    return []


def problem() -> str:
    """Why the page can't open (no imported Town art), or ""."""
    if not any((ART / "town").glob("*/background.png")):
        return "No imported Town art (assets/imported/town/): run the importer first."
    return ""


TOOL = Tool("town", "Town", lambda: (COMMON / "town_page.html").read_text(encoding="utf-8"), state, save,
            problem=problem)


# The fixed sentences a building's card says, from the game's code: what a
# building's own "description" stands in for.
FIXED = {"market": ("scripts/market_rules.gd", "DESCRIPTION"), "war_machines": ("scripts/war_machines.gd", "DESCRIPTION"),
         "tavern": ("scripts/tavern_goals.gd", "DESCRIPTION"), "mage_guild": ("scripts/mage_guild.gd", "DESCRIPTION")}


def fixed_sentences() -> dict:
    """The fixed sentences the game writes for some buildings, read from the code's
    constants."""
    found = {}
    for kind, (file, name) in FIXED.items():
        match = re.search(rf'^const {name} := "((?:[^"\\]|\\.)*)"', (REPO / file).read_text(encoding="utf-8"), re.M)
        found[kind] = match.group(1) if match else ""
    return found


def buildings_state() -> dict:
    """The Town tab's data, with what the cards say now: HoMM3's words (imported,
    shown only on this computer) and the game's fixed sentences."""
    result = state()
    heroes3 = {}
    for town in result["towns"]:
        file = ART / "text" / "town" / (town["id"] + ".json")
        heroes3[town["id"]] = json.loads(file.read_text(encoding="utf-8")) if file.is_file() else {}
    creatures = read(REPO / "data" / "creatures_h3.json")
    creatures = creatures["creatures"] if isinstance(creatures, dict) else creatures
    # The names the build window gives the creature that joins (ContentFilter's).
    names = {c["id"]: c["name"] for c in creatures}
    result.update({"heroes3": heroes3, "fixed": fixed_sentences(), "creature_names": names})
    return result


BUILDINGS = Tool("buildings", "Buildings", lambda: (COMMON / "buildings_page.html").read_text(encoding="utf-8"),
                 buildings_state, save, problem=problem)


def main() -> None:
    """Serves the page on its own."""
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--no-open", action="store_true", help="don't open the page in the browser")
    args = parser.parse_args()
    if problem():
        sys.exit("town_page: " + problem())
    serve([TOOL], PORT, not args.no_open)


if __name__ == "__main__":
    main()
