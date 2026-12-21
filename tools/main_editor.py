"""All the local editing pages in one, with tabs to switch between them.

    python tools/main_editor.py              # serves them and opens the first tab
    python tools/main_editor.py town         # opens on that tab
    python tools/main_editor.py --no-open

Tabs, by group:
- Town: Town (buildings' places and the Town Hall window), Buildings (a table:
  names, tooltips, costs, income), Mage Guild (research), Tavern (victory
  goals, game lengths), Marketplace & Blacksmith (resource values, war
  machines), Grail & Ultimate (the Grail building's window, Ultimate's scrolls).
- Magic and creatures: Spells and Skills (every field, with their cards),
  Spell casting (each spell's range and area drawn round the Hero, sortable by
  school, type and role, its range and area numbers), Creature abilities (who has which, their numbers, spell immunities),
  Creatures (each creature's stats, with its card), Heroes (specialty, primary skills, starting spell and skills,
  with the Hero card), Odds and roles (tables of each Hero class's skill
  weights and each Town's spell chances, with their shares, and a Town's Might or
  Magic Heroes, each Town's creatures as attacker, defender or support), Ultimate notes (browse the Ultimate Spells, Skills and
  unlocks, the Market of Wishes, artifacts, the Artifacts screen and the Forge,
  and write change notes to docs/ULTIMATE-CHANGES.md; the Market of
  Wishes' and the Forge window's words are edited there too).
- Siege: Siege dwellings (where each castle dwelling stands, which are
  mirrored), Siege shooters (where the tower and keep shooters stand).
- Runs: Map places (every place on the adventure map: its words, what it does,
  where and how many), Map place rules (what all places share), Hero levels
  (Experience per level, pickups, level-up cards), Balance (difficulties,
  enemies, waves, the map, resources, stats), Feel (effects, numbers, bars,
  the minimap, the camera, music); each field's description is shown under it.
  Difficulty (each difficulty's waves by Week: AI value, heads, stacks, bosses'
  Hit Points, beside the 0.6 rebalance's targets; the numbers changed in place).
- Everything: Texts (every text the game shows from data/), Window texts
  (every sentence the code writes, rewritten in data/ui_texts.json), Assets (imported
  and unimported art, sound and music, used or not; spells, artifacts and creature
  abilities switched on or off; spells, skills, specialties and abilities tagged
  for a rework or rebalance), Sounds (every sound and
  music by the moment the game plays it, heard as it is and swapped for another
  of the install's in tools/importer/asset_map.json), New Game (the mini Tavern,
  the difficulty text, the Victory and Loss boxes' height), Windows (the game's
  windows as it draws them: their places and words), Options (the
  Options window's tabs, rows and words; each setting shown, hidden, disabled
  or deleted, with the game's own picture of the window).
Spells, Skills, Heroes (the specialty), Creatures and Creature abilities have a
box for change notes on each entry, kept in docs/CHANGE-NOTES.md.
Each tab keeps its unsaved changes while another is shown; a dot marks the
ones not saved. The header has Save, Revert, Undo, Redo and the tab's History,
Gold (Ctrl+G) puts {braces} round
the selected words of a text box, which the game writes in gold, and Aa sets the
interface and text size. Saving writes the data file, checked against its
schema; run tools\\check.ps1 afterwards.

Serves on this computer only (127.0.0.1); see tools/page_server.py.
"""
import argparse
import sys
import threading

import abilities_page
import assets_page
import change_notes
import difficulty_page
import grail_page
import hero_creature_pages
import mage_guild_page
import new_game_page
import odds_page
import options_page
import siege_dwelling_page
import settings_pages
import siege_shooters_page
import sounds_page
import spell_casting_page
import text_pages
import town_page
import ui_texts_page
import windows_page
import ultimate_notes_page
from page_server import REPO, json_tool, read, serve

PORT = 8136

TAVERN = json_tool(
    "tavern", "Tavern", REPO / "data" / "tavern.json", ["offers", "months", "reroll_cost", "modes", "goals"],
    "The Tavern's victory goals for the next run and the game lengths it offers.",
    {"offers": "How many goals a built Tavern shows at once.",
     "months": "The game lengths offered, in Months of 28 Days.",
     "goals": "text takes the count with %d where it has one; icon is a picture id (shown beside it)."})

MARKET = json_tool(
    "market", "Marketplace & Blacksmith", REPO / "data" / "buildings.json", ["market", "war_machines"],
    "What a Marketplace trades at and what a Blacksmith sells.",
    {"market": "values: each resource's worth in Gold; effectiveness: the rate for one Marketplace.",
     "war_machines": "Bought for the next run only, one of each. effects work as artifacts' do."})



def _names(file: str, key: str):
    """{id: name} of a data file's list, read when a Save needs the headings."""
    return lambda: {e["id"]: e.get("name", e["id"]) for e in read(REPO / "data" / file)[key]}


# Change notes (docs/CHANGE-NOTES.md, tools/change_notes.py) in these tabs.
change_notes.with_notes(text_pages.SPELLS_TOOL, {"spell": _names("spells.json", "spells")})
change_notes.with_notes(text_pages.SKILLS_TOOL, {"skill": _names("skills.json", "skills")})
change_notes.with_notes(hero_creature_pages.HEROES_TOOL, {"hero": _names("heroes.json", "heroes")})
change_notes.with_notes(hero_creature_pages.CREATURES_TOOL, {"creature": _names("creatures_h3.json", "creatures")})
change_notes.with_notes(abilities_page.TOOL, {"ability": lambda: abilities_page.names("abilities"),
                                              "enemy_ability": lambda: abilities_page.names("enemy_abilities"),
                                              "creature": _names("creatures_h3.json", "creatures")})

# Every editing page, by group, in the order of the tabs. test/test_editors.py
# checks that each Tool made in tools/ is listed here.
GROUPS = {
    "Town": [town_page.TOOL, town_page.BUILDINGS, mage_guild_page.TOOL, TAVERN, MARKET, grail_page.TOOL],
    "Magic and creatures": [text_pages.SPELLS_TOOL, spell_casting_page.TOOL, text_pages.SKILLS_TOOL,
                            abilities_page.TOOL, hero_creature_pages.CREATURES_TOOL, hero_creature_pages.HEROES_TOOL,
                            odds_page.TOOL, ultimate_notes_page.TOOL],
    "Siege": [siege_dwelling_page.tool(), siege_shooters_page.TOOL],
    "Runs": [settings_pages.MAP_PLACES, settings_pages.MAP_RULES, settings_pages.PROGRESSION, settings_pages.BALANCE,
             settings_pages.FEEL, difficulty_page.TOOL],
    "Everything": [text_pages.TEXTS, ui_texts_page.TOOL, assets_page.TOOL, sounds_page.TOOL, new_game_page.TOOL,
                   windows_page.TOOL, options_page.TOOL],
}
# The line under each tab's name in the side menu.
ABOUT = {
    "town": "Buildings' places on the Town picture, the Town Hall window",
    "buildings": "Names, tooltips, costs, income, requirements",
    "mage_guild": "Research: permanent upgrades and their texts",
    "tavern": "Victory goals for the next run, game lengths",
    "market": "Resource values, war machines",
    "grail": "The Grail building's window, Ultimate's scrolls",
    "spells": "Every field and text, with the game's cards",
    "casting": "Each spell's range and area drawn round the Hero",
    "skills": "Secondary skills: every field and text, with cards",
    "abilities": "Who has which ability, their numbers, immunities",
    "creatures": "Each creature's stats and flags, with its card",
    "heroes": "Specialty, primary skills, starting spell and skills",
    "odds": "Skills by Hero class, spells by Town, Might/Magic Heroes, creature roles",
    "ultimate": "Ultimate, wishes, artifacts, Forge: browse, notes; Market and Forge words",
    "siege": "Where each castle dwelling stands, which are mirrored",
    "shooters": "Where the tower and keep shooters stand",
    "map_places": "Every place on the adventure map: words, effect, where",
    "map_rules": "What all map places share: reach, spacing, flags, banks",
    "hero_levels": "Experience per level, pickups, level-up cards",
    "balance": "Difficulties, enemies, waves, map, resources, stats",
    "feel": "Effects, damage numbers, bars, minimap, camera, music",
    "difficulty": "Waves by Week and difficulty, bosses, beside the targets",
    "texts": "Every text the game shows from data/",
    "ui_texts": "The code's sentences, rewritten in ui_texts.json",
    "assets": "Enable or disable spells, artifacts, creature abilities; tag what needs a rework or rebalance; install art, sound and music, used or not; the terms",
    "sounds": "Every sound and music by the moment it plays; hear, swap",
    "new_game": "The mini Tavern, difficulty text, Victory and Loss boxes",
    "windows": "Windows drawn by the game: move their places, change their words",
    "options": "The Options window: rows, words; show, hide, disable, delete",
}
TOOLS = []
for _group, _tools in GROUPS.items():
    for _tool in _tools:
        _tool.group = _group
        _tool.about = _tool.about or ABOUT.get(_tool.name, "")
        TOOLS.append(_tool)


def main() -> None:
    """Serves every tab, opening on the one named."""
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("tab", nargs="?", default="", help="the tab to open on, with what to show in it after a # (assets#id=creature/pikeman): "
                        + ", ".join(t.name for t in TOOLS))
    parser.add_argument("--no-open", action="store_true", help="don't open the page in the browser")
    args = parser.parse_args()
    if args.tab and args.tab.split("#")[0] not in [t.name for t in TOOLS]:
        sys.exit(f"main_editor: no tab {args.tab}; there are " + ", ".join(t.name for t in TOOLS))
    threading.Thread(target=assets_page.warm_up, daemon=True).start()
    serve(TOOLS, PORT, not args.no_open, args.tab)


if __name__ == "__main__":
    main()
