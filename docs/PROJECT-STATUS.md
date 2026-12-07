# Project status

*Last updated 07 December 2026. Made by `tools/project_status.py` from the data files; edit that script, not this page.*

**Latest build:** beta 0.5.19, made 07 December 2026

## At a glance

You can play as **9 of the 9 Towns** (Castle, Rampart, Tower, Inferno, Necropolis, Dungeon, Stronghold, Fortress and Conflux), with **119 Heroes** to choose from. All 141 creatures can appear as enemies. 37 of the 60 battle spells work, and 97% of the skills and 82% of the artifacts are done.

```
Specialties        ████████████████████  144 of 144  100%
Towns              ████████████████████    9 of 9    100%
Skills             ███████████████████▍   31 of 32    97%
Allies             █████████████████▊░░  126 of 141   89%
Heroes             ████████████████▌░░░  119 of 144   83%
Artifacts          ████████████████▍░░░  112 of 136   82%
Battle spells      ████████████▎░░░░░░░   37 of 60    62%
Creature abilities ██████████░░░░░░░░░░   52 of 103   50%
Adventure spells   ██░░░░░░░░░░░░░░░░░░    1 of 10    10%
```

## Done

- **Enemies:** all 141 creatures, in Weeks, waves and as bosses.
- **Skills:** all 4 primary skills, and 27 of the 28 secondary skills. Only Navigation is left.
- **Morale and luck**
- **War machines:** First Aid Tent, Ammo Cart, Ballista and Catapult.
- **The Grail:** all 4 stages.
- **Difficulty levels:** all 5.

## Partly done

### Towns: 9 of 9

| Town | Playable | Siege castle | Town screen | Heroes |
| :--- | :---: | :---: | :---: | ---: |
| Castle | ✅ | ✅ | ✅ | 14 |
| Rampart | ✅ | ✅ | ✅ | 12 |
| Tower | ✅ | ✅ | ✅ | 13 |
| Inferno | ✅ | ✅ | ✅ | 13 |
| Necropolis | ✅ | ✅ | ✅ | 13 |
| Dungeon | ✅ | ✅ | ✅ | 12 |
| Stronghold | ✅ | ✅ | ✅ | 15 |
| Fortress | ✅ | ✅ | ✅ | 13 |
| Conflux | ✅ | ✅ | ✅ | 14 |

### Heroes: 119 of 144

- **Castle:** Adelaide, Orrin, Rion, Valeska, Edric, Lord Haart, Sorsha, Christian, Tyris, Adela, Cuthbert, Ingham, Loynis and Caitlin
- **Rampart:** Mephala, Ufretin, Jenova, Ryland, Thorgrim, Ivor, Clancy, Kyrre, Coronius, Uland, Elleshar and Malcom
- **Tower:** Piquedram, Thane, Josephine, Neela, Torosar, Fafner, Rissa, Iona, Halon, Theodorus, Solmyr, Cyra and Aine
- **Inferno:** Fiona, Rashka, Marius, Ignatius, Octavia, Calh, Pyre, Nymus, Olema, Calid, Ash, Zydar and Xarfax
- **Necropolis:** Sandro, Septienna, Clavius, Straker, Vokial, Moandor, Charna, Tamika, Isra, Galthran, Nimbus, Xsi and Vidomina
- **Dungeon:** Lorelei, Arlach, Dace, Ajit, Damacon, Gunnar, Synca, Shakti, Jaegar, Malekith, Geon and Darkstorn
- **Stronghold:** Yog, Gurnisson, Jabarkas, Shiva, Gretchin, Krellion, Crag Hack, Tyraxor, Gird, Vey, Dessa, Terek, Zubin, Gundula and Saurug
- **Fortress:** Bron, Drakon, Wystan, Tazar, Alkin, Korbac, Gerwulf, Broghild, Mirlanda, Rosic, Merist, Styg and Tiva
- **Conflux:** Pasis, Thunar, Ignissa, Lacus, Monere, Erdamon, Fiur, Kalt, Brissa, Ciele, Labetha, Inteus, Aenain and Grindan

The other 25 Heroes are already imported. **7 of them are ready to go**, because their specialty and starting spell are built. 7 of those are from a playable Town, so they could be switched on now. The others wait for their Town.

**Specialties:** 144 of 144 work: skill, spell, stat, creature, resource and war machine ones.

### Your own creatures: 126 of 141

You can recruit the creatures of the Towns with a Town screen, 14 per Town. Each new Town adds 14 more. Creatures also join from Prisons and the Griffin Conservatory.

### Creature abilities: 52 of 103

Counted from the creatures with an ability in the game's creature table. 51 of the Hero's creatures use theirs: Marksman, Zombie, Wraith, Vampire, Vampire Lord, Lich, Power Lich, Black Knight, Dread Knight, Ghost Dragon, Crusader, Cavalier, Champion, Angel, Archangel, Grand Elf, Dendroid Guard, Dendroid Soldier, Unicorn, War Unicorn, Genie, Master Genie, Titan, Green Dragon, Gold Dragon, Magog, Cerberus, Efreeti, Efreet Sultan, Devil, Arch Devil, Minotaur, Minotaur King, Scorpicore, Red Dragon, Black Dragon, Wolf Raider, Thunderbird, Behemoth, Ancient Behemoth, Dragon Fly, Basilisk, Greater Basilisk, Mighty Gorgon, Wyvern Monarch, Hydra, Chaos Hydra, Psychic Elemental, Magic Elemental, Firebird and Phoenix. Enemy Dragons also let low-level spells pass by.

**Not used yet (51):** Griffin, Royal Griffin, Zealot, Dwarf, Battle Dwarf, Pegasus, Silver Pegasus, Stone Golem, Iron Golem, Mage, Arch Mage, Naga, Naga Queen, Giant, Familiar, Pit Lord, Wight, Bone Dragon, Troglodyte, Infernal Troglodyte, Harpy, Harpy Hag, Beholder, Evil Eye, Medusa, Medusa Queen, Ogre Mage, Cyclops, Cyclops King, Serpent Fly, Sprite, Air Elemental, Storm Elemental, Water Elemental, Ice Elemental, Fire Elemental, Energy Elemental, Earth Elemental, Magma Elemental, Halfling, Rogue, Mummy, Nomad, Sharpshooter, Troll, Gold Golem, Diamond Golem, Enchanter, Faerie Dragon, Rust Dragon and Crystal Dragon. Some are left out on purpose, as there is nothing for them to act on here: the note in [abilities.json](../data/abilities.json) says which.

### Battle spells: 37 of 60

| School | Working | To do |
| :--- | ---: | ---: |
| Fire | 10 | 6 |
| Water | 10 | 4 |
| Air | 9 | 5 |
| Earth | 7 | 8 |
| Any school | 1 | — |

**Working:** Magic Arrow, Lightning Bolt, Fireball, Death Ripple, Fire Shield, Haste, Slow, Frost Ring, Stone Skin, Shield, Air Shield, Bless, Curse, Bloodlust, Precision, Weakness, Disrupting Ray, Prayer, Blind, Forgetfulness, Cure, Slayer, Ice Bolt, Fire Wall, Land Mine, Destroy Undead, Chain Lightning, Fortune, Mirth, Quicksand, Force Field, Misfortune, Sorrow, Berserk, Teleport, Hypnotize and Clone.

**Still to do (23):** Earthquake, Implosion, Inferno, Meteor Shower, Armageddon, Protection from Air, Protection from Fire, Prot. from Water, Prot. from Earth, Anti-Magic, Dispel, Magic Mirror, Resurrection, Animate Dead, Sacrifice, Frenzy, Titan's Lightning Bolt, Counterstrike, Remove Obstacle, Fire Elemental, Earth Elemental, Water Elemental and Air Elemental.

### Adventure spells: 1 of 10

**Working:** Town Portal.

**Left out (9):** Summon Boat, Scuttle Boat, Visions, View Earth, Disguise, View Air, Fly, Water Walk and Dimension Door. These have nothing to do in this game.

### Artifacts: 112 of 136

| Kind | Working | To do |
| :--- | ---: | ---: |
| Treasure | 29 | 8 |
| Minor | 21 | — |
| Major | 33 | 6 |
| Relic | 29 | 10 |

Combination artifacts can be forged from their parts. Tomes are still to come.

### On the map

- **65 places to visit:** Windmill, Water Wheel, Scholar, Witch Hut, University, Idol of Fortune, Temple, Fountain of Youth, Oasis, Faerie Ring, Swan Pond, Fountain of Fortune, Rally Flag, Mystical Garden, Campfire, Skeleton, Warrior's Tomb, Hill Fort, Griffin Conservatory, Cyclops Stockpile, Dwarven Treasury, Dragon Fly Hive, Imp Cache, Medusa Stores, Naga Bank, Crypt, Shipwreck, Derelict Ship, Dragon Utopia, Prison, Learning Stone, Sanctuary, Magic Well, Market of Wishes, Cartographer, Pandora's Box, Black Market, Forest of Knowledge, Weaponsmith, Trading Post, Freelancer's Guild, War Machine Factory, Stables, Wagon, Seer's Hut, Obelisk, Ore Pit, Sawmill, Alchemist's Lab, Sulfur Dune, Crystal Cavern, Gem Pond, Gold Mine, Shrine of Magic Incantation, Shrine of Magic Gesture, Shrine of Magic Thought, Shrine of Magic Mastery, Mercenary Camp, Marletto Tower, Star Axis, Garden of Revelation, School of War, School of Magic, Arena and Library of Enlightenment.
- **Creature banks:** Griffin Conservatory, Cyclops Stockpile, Dwarven Treasury, Dragon Fly Hive, Imp Cache, Medusa Stores, Naga Bank, Crypt, Shipwreck, Derelict Ship and Dragon Utopia: all of HoMM3's.
- **Terrain:** lava is animated. Water and rivers are imported but not used yet.

## What's next, biggest first

1. **23 more spells, and 51 creature abilities**
2. **The last 24 artifacts, and Tomes**

## Still to be tried by playing

These are built, but nobody has judged them in play yet:

- The Ultimate's numbers
- Whether the difficulty levels feel different enough
- How fast you can afford Town buildings
- Creature banks' guards
- The siege castles
- Creature ability numbers
- Unit sizes
- Which mana mode to keep

---

<sub>Details are in [WEEKS.md](WEEKS.md) and [ARTIFACT-PLAN.md](ARTIFACT-PLAN.md).</sub>
