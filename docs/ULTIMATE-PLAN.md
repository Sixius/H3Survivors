# Ultimate (endgame) plan

Codename **Ultimate**, planned for 0.5. Four parts: Ultimate Skills, Ultimate Spells, Ultimate Artifacts, Ultimate Heroes. Status: in main since beta 0.5.0 (see [What is built](#what-is-built)). Lines marked **Decided** are decided; lines marked **Proposal** or **Open** are not.

## What is built

In main since beta 0.5.0.

| Part | Unlock | State |
|---|---|---|
| Unlock count, reset, scrolls | 1 | Built |
| Artifact Forge, Twinfacts, Trash Artifact | 2 | Built |
| Ultimate Skills | 3 | Built |
| Ultimate Spells | 4 | Built for all 50 spells with levels; Town Portal and Titan's Lightning Bolt have none; Town Portal is Ultimate once this is unlocked |
| Quarterfacts | 5 | Built |
| Ultimate Heroes: a Secondary Hero on New Game, see [Ultimate Heroes](#ultimate-heroes) | 6 | Built |
| Ultimate Upgrades | 7 | Built |
| Market of Wishes: a place on the map that becomes the shop wished for (Weaponsmith, Shrines of Magic, University, Cartographer, Pandora's Box, Black Market, Forest of Knowledge, Trading Post, Freelancer's Guild), each once a run | 8 | Built |
| Ultimate Prestige: a button in the main menu's Options gives up every unlock (high scores, recent runs and settings stay) for a count on a badge in the main menu; hidden until unlocked | 9 | Built |

Each spell's Ultimate level, as built (numbers are made up; damage is never raised):

| Spell | At Ultimate |
|---|---|
| Magic Arrow | Flies through every enemy in its path |
| Lightning Bolt | Forks to 2 more enemies near the first struck, for half |
| Ice Bolt | Shatters on its target into 5 shards flying on, for half each |
| Chain Lightning | Two chains from the first enemy struck, 7 more enemies each |
| Fireball | The ground burns for 3 seconds after, a quarter of the damage each second |
| Frost Ring | The ring starts at the Hero and spreads out to 1.5 times its size, striking each enemy once; Water Magic's size counts half for it (twice before) |
| Death Ripple | One wave that runs out far over the ground from the Hero, striking each enemy as it gets there |
| Fire Shield | A fifth flame. When its time is up the flames fly outward through every enemy in their way |
| Fire Wall | A ring of 10 flames round the Hero |
| Land Mine | A blast sets off the mines within 80 px, each hurting all near it |
| Destroy Undead | A constant aura: one cast lasts for good, a wave every 2 seconds at the undead near. It destroys every undead that is no boss, guard or stack; those take the damage |
| Inferno | 2 blasts on the same spot, each 50% wider |
| Titan's Lightning Bolt | None: only Titan's Thunder casts it |
| Bless | Next tier: +20% damage |
| Fortune | A lucky blow or shot also hits the enemies touching its target |
| Mirth | Each enemy the Hero's creatures defeat adds 1 second, up to 30 seconds left |
| Stone Skin | Blows of 1 damage or less do nothing (was 3) |
| Haste | For good; stacks that come later get it too |
| Bloodlust | The Hero's own Attack on top, and 50% faster blows |
| Precision | The Hero's own Attack on top, and the shots fly on through every enemy in their way |
| Frenzy | Every stack, and 50% faster blows |
| Slayer | +12 Attack and +8 damage for each creature, against every level 7 creature, for 20 seconds (+12 and 20 seconds 2026-12-20) |
| Prayer | The Hero's own Attack and Defense on top |
| Shield | The first 3 blows after each cast do nothing |
| Air Shield | Flying enemies near the Hero are 50% slower |
| Cure | Takes enemy spells and abilities off the Hero and their creatures, and is cast for that alone (the lower levels no longer do) |
| Blind | The two biggest groups |
| Slow | Slowed enemies also strike half as often |
| Curse | When a cursed enemy dies, the curse jumps to the 2 nearest enemies |
| Weakness | Weakened enemies can't slow the Hero |
| Misfortune | The Hero's creatures get luck +2 against unlucky enemies |
| Sorrow | An enemy that skips an attack stands frozen for 1 second |
| Counterstrike | At each hit on the Hero one random stack strikes back, at every enemy touching the Hero, with no limit a second (every stack before) |
| Resurrection | When the time is up, 1 creature stays for good, once a Week |
| Animate Dead | +20 Hit Points for each enemy that died near the Hero in the last 10 seconds |
| Forgetfulness | The two biggest groups, for good |
| Berserk | Those a berserk enemy strikes go berserk too |
| Disrupting Ray | The ray sweeps across a wide cone, every enemy it passes |
| Hypnotize | Two enemies |
| Clone | "Clones": cast once each Day, each copy stays 3 Days |
| Teleport | Becomes Dimension Door: left click a spot on the map when its mana is full |
| Quicksand | Catches flyers too |
| Force Field | Its 2 walls (since Expert) throw back those who touch them, sliding in the Defend pose |
| Town Portal | Asks which unlocked Town to ride to, in HoMM3's own Town list window, with no Cancel unless the option Town Portal can be cancelled is on; the Hero belongs to it from then on. The run ends as a Tactical retreat, which the regular Town Portal now is too |


To try it: the console's `grail_buildings <0 to 9>` sets how many Grail buildings stand, `ultimate` lists what is unlocked, `crumble_grails` does the reset; `secondary_hero <hero> <hero|none|list>` and `secondary_joins <on|off>` choose a Secondary Hero.

## Ultimate Heroes

Built as decided (2026-12-04):

- New Game gets a second row under the player's, for the **Secondary Hero**: of the other kind than the Hero (Might or Magic, whatever the Town names its classes), never the same class, from the Hero's own Town, and only one already freed. Chosen freely: the arrows step through them and None, the box opens the Town's pick window. Each Hero remembers their own Secondary Hero (save field `secondary_heroes`).
- The run gets everything of both: primary skills added up; both Heroes' starting skills, a skill both have one level above the better of the two (to Ultimate once Ultimate Skills is unlocked); both spells; both specialties. The Hero's class still sets the level-up odds.
- The HUD's skill grid always shows its third row then, the Secondary Hero's picture in its 9th box (a Hero has at most 8 secondary skills); boxes not researched in the Mage Guild stand dimmed. Right-clicking the picture, here or on New Game, shows how the two Heroes add up.
- With the random Hero (the Tavern's, or Random in the Hero pick window), the choice is Random or None: Random when the last run had a Secondary Hero (the run stats' `secondary_hero`), else None. Random draws one who may join the drawn Hero. A restart keeps the run's Secondary Hero.
- The Secondary row has one tall box where the player row has three (name, who plays, handicap).
- The tick box "This hero joins the run (cosmetic choice)", off by default and remembered (`secondary_hero_joins`): ticked, the Secondary Hero rides beside the Hero, only for show (`feel.json` `secondary_hero`).
- Nothing of it shows before the 6th Grail building.

Parked ideas, not proposals yet: a second specialty; the specialty scaling past its cap; starting with a skill at Ultimate; an Ultimate form earned per Hero by a Victory with that Hero.

## Wisdom

**Decided** (2026-12-04): Ultimate Wisdom raises every spell two levels (Expert Wisdom one, never past Expert), up to the spell's Ultimate level once Ultimate Spells are unlocked.
