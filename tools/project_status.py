#!/usr/bin/env python3
"""Writes docs/PROJECT-STATUS.md from the status fields in data/*.json.

Run from the repo root: python tools/project_status.py
tools/build/build_beta.sh runs it after every build.
The prose lives here: edit this file, not the generated page.
"""
import datetime
import json
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "docs" / "PROJECT-STATUS.md"
WORKING_SPECIALTIES = {"skill", "spell", "stat", "war_machine", "resource", "creature"}
SCHOOLS = [("fire", "Fire"), ("water", "Water"), ("air", "Air"), ("earth", "Earth"), ("all", "Any school")]
ARTIFACT_CLASSES = ["treasure", "minor", "major", "relic"]
# The "Adventure Spells" part of the game's SPTRAITS.TXT; the rest are its "Combat Spells".
ADVENTURE_SPELLS = {
    "summon_boat", "scuttle_boat", "visions", "view_earth", "disguise", "view_air", "fly",
    "water_walk", "dimension_door", "town_portal",
}
# Creatures with an ability in the game's CRTRAITS.TXT ("Ability Text"), leaving out
# "Undead." and "Ranged attacker." alone, which the game already handles everywhere.
ABILITY_CREATURES = [
    "marksman", "griffin", "royal_griffin", "crusader", "zealot", "cavalier", "champion", "angel",
    "archangel", "dwarf", "battle_dwarf", "grand_elf", "pegasus", "silver_pegasus",
    "dendroid_guard", "dendroid_soldier", "unicorn", "war_unicorn", "green_dragon", "gold_dragon",
    "stone_golem", "iron_golem", "mage", "arch_mage", "genie", "master_genie", "naga", "naga_queen",
    "giant", "titan", "familiar", "magog", "cerberus", "pit_lord", "efreeti", "efreet_sultan",
    "devil", "arch_devil", "zombie", "wight", "wraith", "vampire", "vampire_lord", "lich",
    "power_lich", "black_knight", "dread_knight", "bone_dragon", "ghost_dragon", "troglodyte",
    "infernal_troglodyte", "harpy", "harpy_hag", "beholder", "evil_eye", "medusa", "medusa_queen",
    "minotaur", "minotaur_king", "scorpicore", "red_dragon", "black_dragon", "wolf_raider",
    "ogre_mage", "thunderbird", "cyclops", "cyclops_king", "behemoth", "ancient_behemoth",
    "serpent_fly", "dragon_fly", "basilisk", "greater_basilisk", "mighty_gorgon", "wyvern_monarch",
    "hydra", "chaos_hydra", "sprite", "air_elemental", "storm_elemental", "water_elemental",
    "ice_elemental", "fire_elemental", "energy_elemental", "earth_elemental", "magma_elemental",
    "psychic_elemental", "magic_elemental", "firebird", "phoenix", "halfling", "rogue", "mummy",
    "nomad", "sharpshooter", "troll", "gold_golem", "diamond_golem", "enchanter", "faerie_dragon",
    "rust_dragon", "crystal_dragon", "azure_dragon",
]

# Built but not judged in play yet.
TO_TRY = [
    "Changing the keys, and playing with a gamepad",
    "The Tavern's victory goals",
    "The enemy castles' stronger garrisons",
    "The Heroes' specialties and the reworked spells",
    "The bosses' Hit Points, and how the waves grow above Normal",
    "The rules of Impossible+",
    "Which mana mode to keep",
]


def load(name):
    """A data file, parsed (control characters allowed in strings)."""
    return json.loads((ROOT / "data" / name).read_text(encoding="utf-8"), strict=False)


def join(names):
    """Names as "a, b and c"."""
    names = list(names)
    if len(names) < 2:
        return "".join(names)
    return ", ".join(names[:-1]) + " and " + names[-1]


def bar(done, total, width=20):
    """A progress bar of block characters, to an eighth of a block."""
    fill = done / total * width
    full = int(fill)
    eighths = int((fill - full) * 8)
    text = "█" * full + (" ▏▎▍▌▋▊▉"[eighths] if full < width and eighths else "")
    return text.ljust(width, "░")


def pct(done, total):
    """done as a whole percentage of total."""
    return round(100 * done / total)


def latest_build():
    """The newest build in builds/ and the day it was made, or "none yet"."""
    builds = sorted((ROOT / "builds").glob("H3Survivors-*.exe"), key=lambda p: p.stat().st_mtime)
    if not builds:
        return "none yet"
    newest = builds[-1]
    when = datetime.date.fromtimestamp(newest.stat().st_mtime)
    name = newest.stem.removeprefix("H3Survivors-").replace("-noart", " (no art)").replace("-", " ")
    return f"{name}, made {when:%d %B %Y}"


def main():
    """Counts what is done from the data files and writes docs/PROJECT-STATUS.md."""
    towns = load("towns.json")["towns"]
    unlocks = load("town_unlocks.json")["towns"]
    buildings = load("buildings.json")
    screens = {t["id"] for t in buildings["towns"]}
    heroes = load("heroes.json")["heroes"]
    creatures = load("creatures_h3.json")["creatures"]
    names = {c["id"]: c["name"] for c in creatures}
    spells = load("spells.json")["spells"]
    spell_status = {s["id"]: s["status"] for s in spells}
    skills = load("skills.json")["skills"]
    primary = load("balance.json")["stats"]["primary_skills"]
    difficulties = load("balance.json")["difficulties"]
    artifacts = load("artifacts.json")["artifacts"]
    abilities = load("abilities.json")
    objects = load("map_objects.json")["objects"]

    playable = [t for t in towns if unlocks.get(t["id"], {}).get("unlockable")]
    playable_ids = {t["id"] for t in playable}
    enabled = [h for h in heroes if h["status"] == "enabled"]
    unused = [h for h in heroes if h["status"] != "enabled"]

    def kind(h):
        return next(iter(h["specialty"]), "none") if h["specialty"] else "none"

    def spell_ok(h):
        return h["starting_spell"] is None or spell_status.get(h["starting_spell"]) == "enabled"

    ready = [h for h in unused if kind(h) in WORKING_SPECIALTIES and spell_ok(h)]
    ready_now = [h for h in ready if h["town"] in playable_ids]
    specialties = sum(1 for h in heroes if kind(h) in WORKING_SPECIALTIES)
    allies = [c for c in creatures if c["town"] in screens]
    gifted = [names[c] for c in abilities["creatures"]]
    with_ability = set(abilities["creatures"]) | set(abilities["spell_immunity"])
    abil_done = [c for c in ABILITY_CREATURES if c in with_ability]
    abil_todo = [names[c] for c in ABILITY_CREATURES if c not in with_ability]
    sec_done = [s for s in skills if s["status"] == "enabled"]
    sec_left = [s["name"] for s in skills if s["status"] != "enabled"]
    skills_done, skills_total = len(sec_done) + len(primary), len(skills) + len(primary)
    battle = [s for s in spells if s["id"] not in ADVENTURE_SPELLS]
    battle_done = [s for s in battle if s["status"] == "enabled"]
    battle_todo = [s for s in battle if s["status"] == "unbuilt"]
    adventure = [s for s in spells if s["id"] in ADVENTURE_SPELLS]
    adv_done = [s for s in adventure if s["status"] == "enabled"]
    adv_todo = [s for s in adventure if s["status"] == "unbuilt"]
    adv_out = [s for s in adventure if s["status"] == "no_use"]
    arts_done = [a for a in artifacts if a["status"] == "working"]
    arts_todo = len(artifacts) - len(arts_done)
    banks = [o["name"] for o in objects if (o.get("effect") or {}).get("type") == "creature_bank"]

    bars = sorted([
        ("Skills", skills_done, skills_total),
        ("Artifacts", len(arts_done), len(artifacts)),
        ("Specialties", specialties, len(heroes)),
        ("Towns", len(playable), len(towns)),
        ("Battle spells", len(battle_done), len(battle)),
        ("Adventure spells", len(adv_done), len(adventure)),
        ("Creature abilities", len(abil_done), len(ABILITY_CREATURES)),
        ("Allies", len(allies), len(creatures)),
        ("Heroes", len(enabled), len(heroes)),
    ], key=lambda b: -b[1] / b[2])

    out = []
    w = out.append
    w("# Project status\n")
    w(f"*Last updated {datetime.date.today():%d %B %Y}. Made by `tools/project_status.py` from the data files; edit that script, not this page.*\n")
    w(f"**Latest build:** {latest_build()}\n")
    w("## At a glance\n")
    w(f"You can play as **{len(playable)} of the {len(towns)} Towns** ({join(t['name'] for t in playable)}), "
      f"with **{len(enabled)} Heroes** to choose from. All {len(creatures)} creatures can appear as enemies. "
      f"{len(battle_done)} of the {len(battle)} battle spells work, and {pct(skills_done, skills_total)}% of the skills and "
      f"{pct(len(arts_done), len(artifacts))}% of the artifacts are done.\n")
    w("```")
    for name, done, total in bars:
        w(f"{name:<19}{bar(done, total)}  {done:>3} of {total:<3}  {pct(done, total):>3}%")
    w("```\n")

    w("## Done\n")
    w(f"- **Enemies:** all {len(creatures)} creatures, in Weeks, waves and as bosses.")
    left = f" Only {join(sec_left)} is left." if sec_left else ""
    w(f"- **Skills:** all {len(primary)} primary skills, and {len(sec_done)} of the {len(skills)} secondary skills.{left}")
    w("- **Morale and luck**")
    w(f"- **War machines:** {join(m['name'] for m in buildings['war_machines'])}.")
    w("- **The Grail:** all 4 stages.")
    w(f"- **Difficulty levels:** all {len(difficulties)}.\n")

    w("## Partly done\n")
    w(f"### Towns: {len(playable)} of {len(towns)}\n")
    w("| Town | Playable | Siege castle | Town screen | Heroes |")
    w("| :--- | :---: | :---: | :---: | ---: |")
    for t in playable + [t for t in towns if t not in playable]:
        u = unlocks.get(t["id"], {})
        mark = lambda ok: "✅" if ok else "—"
        count = sum(1 for h in enabled if h["town"] == t["id"])
        w(f"| {t['name']} | {mark(u.get('unlockable'))} | {mark(u.get('siegable'))} | {mark(t['id'] in screens)} | {count or '—'} |")
    w("")

    w(f"### Heroes: {len(enabled)} of {len(heroes)}\n")
    for t in playable:
        w(f"- **{t['name']}:** {join(h['name'] for h in enabled if h['town'] == t['id'])}")
    w(f"\nThe other {len(unused)} Heroes are already imported. **{len(ready)} of them are ready to go**, because their "
      f"specialty and starting spell are built. {len(ready_now)} of those are from a playable Town, so they could be "
      f"switched on now. The others start with a spell that isn't built or has no use here.\n")
    w(f"**Specialties:** {specialties} of {len(heroes)} work: skill, spell, stat, creature, resource and "
      f"war machine ones.\n")

    w(f"### Your own creatures: {len(allies)} of {len(creatures)}\n")
    w("You can recruit the creatures of the Towns with a Town screen, 14 per Town. Others join for a while from "
      "places on the map, such as the Griffin Conservatory.\n")

    w(f"### Creature abilities: {len(abil_done)} of {len(ABILITY_CREATURES)}\n")
    w(f"Counted from the creatures with an ability in the game's creature table. {len(gifted)} of the Hero's "
      f"creatures use theirs: {join(gifted)}. Enemy Dragons also let low-level spells pass by.\n")
    w(f"**Not used yet ({len(abil_todo)}):** {join(abil_todo)}. Some are left out on purpose, as there is "
      f"nothing for them to act on here: the note in [abilities.json](../data/abilities.json) says which.\n")

    w(f"### Battle spells: {len(battle_done)} of {len(battle)}\n")
    w("| School | Working | To do |")
    w("| :--- | ---: | ---: |")
    for school, label in SCHOOLS:
        c = Counter(s["status"] for s in battle if s["school"] == school)
        w(f"| {label} | {c['enabled'] or '—'} | {c['unbuilt'] or '—'} |")
    w(f"\n**Working:** {join(s['name'] for s in battle_done)}.\n")
    w(f"**Still to do ({len(battle_todo)}):** {join(s['name'] for s in battle_todo)}.\n")
    battle_out = [s for s in battle if s["status"] == "no_use"]
    if battle_out:
        w(f"**Left out ({len(battle_out)}):** {join(s['name'] for s in battle_out)}. "
          "These have nothing to act on in this game.\n")

    w(f"### Adventure spells: {len(adv_done)} of {len(adventure)}\n")
    w(f"**Working:** {join(s['name'] for s in adv_done) or 'none'}.\n")
    if adv_todo:
        w(f"**Still to do ({len(adv_todo)}):** {join(s['name'] for s in adv_todo)}.\n")
    w(f"**Left out ({len(adv_out)}):** {join(s['name'] for s in adv_out)}. These have nothing to do in this game.\n")

    w(f"### Artifacts: {len(arts_done)} of {len(artifacts)}\n")
    w("| Kind | Working | To do |")
    w("| :--- | ---: | ---: |")
    for cls in ARTIFACT_CLASSES:
        c = Counter(a["status"] for a in artifacts if a["class"] == cls)
        w(f"| {cls.title()} | {c['working'] or '—'} | {c['planned'] or '—'} |")
    w("\nCombination artifacts can be forged from their parts. A worn Tome casts spells of its school.\n")

    w("### On the map\n")
    w(f"- **{len(objects)} places to visit:** {join(o['name'] for o in objects)}.")
    w(f"- **Creature banks:** {join(banks) or 'none'}: all of HoMM3's.")
    w("- **Terrain:** lava is animated. Rivers run across the land. Water is imported but not used yet.\n")

    w("## What's next, biggest first\n")
    nxt = []
    if len(towns) > len(playable):
        nxt.append(f"**{len(towns) - len(playable)} more Towns.** Each needs its Heroes, a Town screen and a siege castle.")
    nxt.append(f"**{len(battle_todo) + len(adv_todo)} more spells, and {len(abil_todo)} creature abilities**")
    nxt.append(f"**The last {arts_todo} artifacts**")
    for i, line in enumerate(nxt, 1):
        w(f"{i}. {line}")
    w("")

    w("## Still to be tried by playing\n")
    w("These are built, but nobody has judged them in play yet:\n")
    for item in TO_TRY:
        w(f"- {item}")
    w("\n---\n")
    w("<sub>Details are in [WEEKS.md](WEEKS.md) and [ARTIFACT-PLAN.md](ARTIFACT-PLAN.md).</sub>")

    OUT.write_text("\n".join(out) + "\n", encoding="utf-8", newline="\n")
    print(f"Wrote {OUT.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
