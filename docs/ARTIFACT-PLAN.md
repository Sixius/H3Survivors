# Artifact plan: the planned artifacts' effects

The artifacts in `data/artifacts.json` still `planned` (19 on 2026-12-23): what each could do in this game. HoMM3's effect first, then the proposal. Sizes are made up unless they are HoMM3's own. The artifacts once in a section A (fits a system the game has) are built; their effects are in the data and the table is in git history (before 2026-12-04). Choices made (2026-11-30): combination artifacts are forged in the Artifacts screen; Tomes and Spellbinder's Hat TBD; pendants, Orb of Vulnerability and section C stay unfindable.

## B. Needs a design choice

- **Combination artifacts (13), built:** forged from one copy of each part in the Artifacts screen; they give their parts' effects plus extras (Elixir of Life, Statue of Legion, Bow of the Sharpshooter, Wizard's Well, Ring of the Magi, Cornucopia, Diplomat's Suit). Diplomat's Suit and Ironfist of the Ogre (2026-12-04) are unused in HoMM3's files (no effect); their parts follow Horn of the Abyss. Ironfist of the Ogre puts Haste, Bloodlust, Fire Shield and Counterstrike in the Spellbook at Expert, and Titan's Thunder Titan's Lightning Bolt. Still without extras: Angelic Alliance (Prayer), Cloak of the Undead King (Liches), Armor of the Damned (curses), Power of the Dragon Father (spell immunity). Admiral's Hat can't be forged: its parts are unfindable.
- **Tomes of Fire, Air, Water, Earth Magic, built:** in HoMM3 every spell of the school. Here a worn Tome casts one spell of its school that the Hero doesn't know, every 2 Days, for no mana, at the level of the Hero's skill in that school (`casts` in the data). **Spellbinder's Hat** is to do the same with level 5 spells and is still planned; level 5 spells are built since 2026-12-09, so nothing holds it back now.
- **Pendants:** immunity to a spell in HoMM3. Enemies here cast no spells, but some creatures have abilities, and those land on the Hero (`HeroEffects`), so a pendant can keep one off: Holiness → Curse, Life → Death Cloud, Death → Life Drain, Total Recall → Mana Drain, Free Will → Aging, Negativity → Death Blow, Dispassion → Disease, Second Sight → none left.
- **Orb of Vulnerability:** creatures lose magic resistance. Here only the Hero resists.

## C. No counterpart here

Necklace of Ocean Guidance, Sea Captain's Hat (sea), Recanter's Cloak, Orb of Inhibition (no casting), Shackles of War (no retreat), Sphere of Permanence (Dispel), Spirit of Oppression and Hourglass of the Evil Hour (only drawbacks here: enemies have no morale or luck). Either a new effect is invented for each, or they stay unfindable.
