# Weeks

The creatures that can have a Week, by creature level. Made from `data/creatures_h3.json` and `data/towns.json`.

A Week is not tied to a level. Each Week aims at an AI value (`spawner.week_values` in `data/balance.json`) and draws at random one creature, of any level, worth between 0.6 and 1.6 times that (`spawner.week_band`) that has not had a Week yet in the run. Harder difficulties move along the list faster (`spawner.week_pace`), and a Week may have an aim of its own on a difficulty (`spawner.week_aims`): Week 8 on Impossible and Week 9 on Expert aim at 2800, between level 6 and level 7 creatures, and Week 11 on Hard at 3700.

| Week (Normal) | Aims at | Lowest AI value | Highest AI value |
| --- | --- | --- | --- |
| 1 | 45 | any | 72 |
| 2 | 70 | 42 | 112 |
| 3 | 110 | 66 | 176 |
| 4 | 160 | 96 | 256 |
| 5 | 230 | 138 | 368 |
| 6 | 320 | 192 | 512 |
| 7 | 440 | 264 | 704 |
| 8 | 580 | 348 | 928 |
| 9 | 760 | 456 | 1216 |
| 10 | 950 | 570 | 1520 |
| 11 | 1700 | 1020 | 2720 |
| 12 | 4700 | 2820 | 7520 |
| 13 | 6200 | 3720 | 9920 |
| 14 | 8000 | 4800 | any |

Past the list's end (Week 15 on Normal) the aim stays and the lowest AI value drops to 0.8 of itself each Week (`spawner.week_band_widen`), so long games keep drawing creatures that have not come yet. Plain creatures get Weeks at any time; upgraded ones only once the aim reaches `spawner.upgraded_from_value`, which is lower on harder difficulties: 6000 on Easy and Normal (Week 13), 1700 on Hard (Week 10), 440 on Expert (Week 6), and 0 on Impossible (from Week 1). Partway through a Week its creature's upgrade arrives as a mini boss. The four great Dragons are worth far more than any aim, so they only come from the last entry on, and seldom (`spawner.rare_creatures`).

The terrain's creatures that come beside the Week's are worth at least a tenth of the dearest of them that may come that Week (`spawner.terrain_least`), so the weakest drop out late in a run. Level 7 creatures never come alone: after three arrivals of level 7 in a row, single or stacks, the next is of a lower level (`spawner.top_level_run`).

The Ground column is the creature's native terrain. The ground no longer turns to it: a run's map is made once and stays.

The Week's creature brings others of its alignment. Creatures of no Town (Town "none") are a group of their own: they and the neutral Towns (Stronghold, Fortress, Conflux) never come in each other's Weeks, waves or bosses.

## Level 1

| Week of the ... | Mini boss | Town | Alignment | Ground |
| --- | --- | --- | --- | --- |
| Pikeman | Halberdier | Castle | good | grass |
| Centaur | Centaur Captain | Rampart | good | grass |
| Gremlin | Master Gremlin | Tower | good | snow |
| Imp | Familiar | Inferno | evil | lava |
| Skeleton | Skeleton Warrior | Necropolis | evil | dirt |
| Troglodyte | Infernal Troglodyte | Dungeon | evil | subterranean |
| Goblin | Hobgoblin | Stronghold | neutral | rough |
| Gnoll | Gnoll Marauder | Fortress | neutral | swamp |
| Pixie | Sprite | Conflux | neutral | grass |
| Peasant | a great Peasant | none | neutral | unchanged |
| Halfling | a great Halfling | none | neutral | unchanged |

## Level 2

| Week of the ... | Mini boss | Town | Alignment | Ground |
| --- | --- | --- | --- | --- |
| Archer | Marksman | Castle | good | grass |
| Dwarf | Battle Dwarf | Rampart | good | grass |
| Stone Gargoyle | Obsidian Gargoyle | Tower | good | snow |
| Gog | Magog | Inferno | evil | lava |
| Walking Dead | Zombie | Necropolis | evil | dirt |
| Harpy | Harpy Hag | Dungeon | evil | subterranean |
| Wolf Rider | Wolf Raider | Stronghold | neutral | rough |
| Lizardman | Lizard Warrior | Fortress | neutral | swamp |
| Air Elemental | Storm Elemental | Conflux | neutral | grass |
| Boar | a great Boar | none | neutral | unchanged |
| Rogue | a great Rogue | none | neutral | unchanged |

## Level 3

| Week of the ... | Mini boss | Town | Alignment | Ground |
| --- | --- | --- | --- | --- |
| Griffin | Royal Griffin | Castle | good | grass |
| Wood Elf | Grand Elf | Rampart | good | grass |
| Stone Golem | Iron Golem | Tower | good | snow |
| Hell Hound | Cerberus | Inferno | evil | lava |
| Wight | Wraith | Necropolis | evil | dirt |
| Beholder | Evil Eye | Dungeon | evil | subterranean |
| Orc | Orc Chieftain | Stronghold | neutral | rough |
| Serpent Fly | Dragon Fly | Fortress | neutral | swamp |
| Water Elemental | Ice Elemental | Conflux | neutral | grass |
| Mummy | a great Mummy | none | neutral | unchanged |
| Nomad | a great Nomad | none | neutral | unchanged |

## Level 4

| Week of the ... | Mini boss | Town | Alignment | Ground |
| --- | --- | --- | --- | --- |
| Swordsman | Crusader | Castle | good | grass |
| Pegasus | Silver Pegasus | Rampart | good | grass |
| Mage | Arch Mage | Tower | good | snow |
| Demon | Horned Demon | Inferno | evil | lava |
| Vampire | Vampire Lord | Necropolis | evil | dirt |
| Medusa | Medusa Queen | Dungeon | evil | subterranean |
| Ogre | Ogre Mage | Stronghold | neutral | rough |
| Basilisk | Greater Basilisk | Fortress | neutral | swamp |
| Fire Elemental | Energy Elemental | Conflux | neutral | grass |
| Sharpshooter | a great Sharpshooter | none | neutral | unchanged |

## Level 5

| Week of the ... | Mini boss | Town | Alignment | Ground |
| --- | --- | --- | --- | --- |
| Monk | Zealot | Castle | good | grass |
| Dendroid Guard | Dendroid Soldier | Rampart | good | grass |
| Genie | Master Genie | Tower | good | snow |
| Pit Fiend | Pit Lord | Inferno | evil | lava |
| Lich | Power Lich | Necropolis | evil | dirt |
| Minotaur | Minotaur King | Dungeon | evil | subterranean |
| Roc | Thunderbird | Stronghold | neutral | rough |
| Gorgon | Mighty Gorgon | Fortress | neutral | swamp |
| Earth Elemental | Magma Elemental | Conflux | neutral | grass |
| Troll | a great Troll | none | neutral | unchanged |
| Gold Golem | a great Gold Golem | none | neutral | unchanged |

## Level 6

| Week of the ... | Mini boss | Town | Alignment | Ground |
| --- | --- | --- | --- | --- |
| Cavalier | Champion | Castle | good | grass |
| Unicorn | War Unicorn | Rampart | good | grass |
| Naga | Naga Queen | Tower | good | snow |
| Efreeti | Efreet Sultan | Inferno | evil | lava |
| Black Knight | Dread Knight | Necropolis | evil | dirt |
| Manticore | Scorpicore | Dungeon | evil | subterranean |
| Cyclops | Cyclops King | Stronghold | neutral | rough |
| Wyvern | Wyvern Monarch | Fortress | neutral | swamp |
| Psychic Elemental | Magic Elemental | Conflux | neutral | grass |
| Diamond Golem | a great Diamond Golem | none | neutral | unchanged |
| Enchanter | a great Enchanter | none | neutral | unchanged |

## Level 7

| Week of the ... | Mini boss | Town | Alignment | Ground |
| --- | --- | --- | --- | --- |
| Angel | Archangel | Castle | good | grass |
| Green Dragon | Gold Dragon | Rampart | good | grass |
| Giant | Titan | Tower | good | snow |
| Devil | Arch Devil | Inferno | evil | lava |
| Bone Dragon | Ghost Dragon | Necropolis | evil | dirt |
| Red Dragon | Black Dragon | Dungeon | evil | subterranean |
| Behemoth | Ancient Behemoth | Stronghold | neutral | rough |
| Hydra | Chaos Hydra | Fortress | neutral | swamp |
| Firebird | Phoenix | Conflux | neutral | grass |
| Faerie Dragon | a great Faerie Dragon | none | neutral | unchanged |
| Rust Dragon | a great Rust Dragon | none | neutral | unchanged |
| Crystal Dragon | a great Crystal Dragon | none | neutral | unchanged |
| Azure Dragon | a great Azure Dragon | none | neutral | unchanged |

## Stacks (above Normal)

On Hard, Expert and Impossible a wave may buy a stack in place of a single creature (`spawner.stacks` and `enemies.stacks` in `data/balance.json`): several of one creature in one body, as a HoMM3 stack, named by HoMM3's stack sizes. It has the Hit Points and gives the Experience of all its creatures, and costs the wave the AI value of them all. Its hit is set from the Week's creature, not its own, so a stack of weak creatures is dangerous without killing the Hero outright.

| Border | Name | Count | HoMM3 name | Hits for | From |
| --- | --- | --- | --- | --- | --- |
| Steady blue | Warband | 5 | Several | 1.25 of the Week's creature | Week 2 |
| Steady red | Warhost | 10 to 100 | Pack (10), Lots (20), Horde (50), Throng (100) | 2 to 3 of the Week's creature | Week 4 |

A Warhost starts at 10 (Hard), 12 (Expert) or 15 (Impossible) creatures and grows 15% each Week after Week 4 and 10% for each level of Impossible+, up to 100 (250, 500 and 1000 from Impossible+4, +8 and +12). Only weak creatures form stacks: a whole Warband may be worth at most 4 of the Week's creature on Hard and 6 on Expert and Impossible, a whole Warhost at most 8; one too dear for its Week comes smaller, of the weakest creature.

The chance of each creature bought to be a Warband grows by the Week, up to a limit (`blue_growth`); on Impossible a Warhost's does too (`red_growth`).

| Difficulty | Warband | A Week more | At most | Warhost |
| --- | --- | --- | --- | --- |
| Hard | 13% | 2.2% | 33% | 1.5% |
| Expert | 20% | 3.3% | 50% | 2.5% |
| Impossible | 28% | 5.5% | 72% | 4%, 1% more a Week, at most 12% |

On Impossible, once 200 single creatures are out, stacks come in place of more of them (`spawner.crowded`).

The Months' bosses wear a pulsing gold line; the Weeks' mighty creatures a steady blue one (`outlines` in `data/feel.json`).
