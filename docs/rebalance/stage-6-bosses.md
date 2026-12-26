# Stage 6: bosses, banks, sieges

Built 2026-12-07 on `preview-0.6.0` in three rounds: Month bosses by AI value first, brought forward (round 1, d94d874), then the rest of the stage (round 2, ff5226f), then the maintainer's softening of Impossible's mini bosses and Month 1 boss blows (round 3). Report for round 2: [2026-12-07-rebalance-bosses-banks-sieges.md](../reports/2026-12-07-rebalance-bosses-banks-sieges.md); round 1's: [2026-12-07-rebalance-bosses.md](../reports/2026-12-07-rebalance-bosses.md). Playtest build 0.6.0.6.

## Round 3, 2026-12-07: Impossible's mini bosses and Month 1 blows

### What

The author's answer to round 2's open item: on Impossible the group of mini bosses together lives 20 to 30 s (not each one), and Month 1's boss hits softer.

### How

- `enemies.life.mini_boss_seconds.impossible` 20 → 6: four mini bosses at 6 s each make 24 s for the group.
- New `enemies.boss.by_value.blows_by_month` (difficulty id → one factor per Month, the last standing for later Months; 1 where a difficulty is left out). `EnemyFactory.blows_mult(month)` reads it, and `scale_boss` multiplies it into the boss's blows after the AI-value ratio. Values (made up): Normal, Hard and Expert 0.75 in Month 1, Impossible 0.65; 1.0 from Month 2. Easy is not listed, so it is unchanged.

### Tests

- `test_enemy_factory`: `test_month_one_boss_blows_are_softer` (Month 1's factor, the last for later Months, 1 on a difficulty not listed); the Hard boss test's blows include `blows_mult(1)`.

### Measured

`.runs/step6f`, 10 seeds per pair, against `step5a` and `step6e`. Command: `python -I .runs/compare.py step5a step6e step6f`.

| Pair | 5a median | 6e | 6f | 5a lost by Day 28 | 6e | 6f | 6f bosses slain, Month 1 life |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Normal/new | 40.5 | 30.5 | 34 | 0 | 3 | 2 | 4/10, 125 s |
| Normal/half | 83.5 | 74.5 | 74.5 | 1 | 1 | 1 | 18/23, 21 s |
| Hard/half | 46.5 | 34.5 | 40.5 | 2 | 4 | 2 | 9/11, 29 s |
| Expert/built | 39 | 38 | 38 | 4 | 3 | 2 | 10/10, 21 s |
| Impossible/built_finds | 28 | 24 | 31.5 | 5 | 9 | 4 | 8/10, 26 s |

- Impossible is past stage 5 (median 31.5, 4 lost by Day 28), and the Hero's harm from the boss fell (median 40).
- Hard is back to stage 5's 2 early losses; Expert has the fewest yet.
- Normal/new still loses 2 runs to a slow Month 1 boss (125 s against a new Town's army).

### Open

- Normal/new's Month 1 (`boss_seconds.normal[0]` 30) if the maintainer finds new Towns' first boss too long.
- The rest of round 2's open items stand.

## Round 2, 2026-12-07: the rest of stage 6

### What

The plan's step 6:
- **Bosses:** Hit Points from the logs (the damage a typical army deals a boss that Month, times the seconds it should live), and an escort of red stacks from Month 2.
- **Mini bosses:** scaled the same way, for 20 seconds of life, with no escort. Above Normal several come at once from different sides.
- **The great-blow guard** stays on bosses, mini bosses and bank guards. It goes from plain blue and red stacks.
- **Banks:** a guard is worth at least a set number of the Week's waves. HoMM3's guard list stays the floor and the make-up.
- **Sieges:** the garrison's level follows the difficulty's Week pace and its size the difficulty's heads, and more of it comes upgraded.

Rewards of banks and sieges are unchanged. The plan's siege decision "no growth while left, no full waves during it" was already the rule: the trickle runs only while the Hero is near, and waves come at `wave_share` (0.5) then.

### How

#### Boss and mini boss life

- `EnemyFactory.life_hit_points(raw, kind, week)` = `army_dps(week)` x the kind's seconds (`enemies.life.boss_seconds` per Month, `mini_boss_seconds`) / `danger(raw)` x Impossible+'s `bordered_hp_per_tier` growth. It gives 0 on a difficulty `life` doesn't list (Easy), which keeps the old rule.
- `EnemyFactory.army_dps(week)`: `life.army_dps[difficulty]` holds one number per Month, at its boss's Week (4, 8, 12), with straight lines between. Week 1 is at `week_one` of Month 1's number, and past Week 12 the line is flat.
- `scale_boss(stats, raw, month, upgraded, week)`: the boss's Hit Points come from `life_hit_points` where `life` lists the difficulty, otherwise from x `boss_ratio` as in round 1. Blows still go by `boss_ratio ^ damage_power`: a boss hits as hard as in round 1 and only its life changes.
- `scale_mini_boss(stats, raw, week)`: the Hit Points come from `life_hit_points`. Blows stay the mini boss's x1.2.
- `danger(raw)` (round 1's factor) also shortens a deadly boss's life now: a Green Dragon boss lives half as long as a Behemoth.
- **Where `army_dps` comes from:** the median of Hit Points over seconds lived for the bosses slain in the 54 exported runs (the maintainer and two other players, game 0.5.15 to 0.5.17), by difficulty and Month. Those were the old x12 bosses on the old balance (Attack 0.5, free mana) and mostly the maintainer's armies. They are about twice what the bot deals (Hard Month 1: 31 a second against the bot's 14).
- The Difficulty tab (`armyDps`, `lifeHp` in `tools/editor_common/difficulty_page.html`) shows the same Hit Points.

#### Escorts

- `WeekMonthEvents.send_boss(raw, upgraded)` spawns the boss, then `_send_escort`. The Month's boss and the debug command `spawn_boss` both use it.
- `escort_count(month)`: `enemies.boss.escort.by_difficulty[difficulty]` from `from_month` (2) on. A difficulty not listed (Easy) gets none.
- `escort_creatures(raw)`: the boss's own Town's plain creatures up to `top_level` (3). A neutral boss is escorted by creatures of no Town.
- Each escort is a red stack (`EnemyFactory.create_stack`) as large as the Week's red stacks (`Spawner.stack_count("red")`). Its hit is its own creature's x the red tier's damage, not tied to the Week's creature, so a Pikemen escort never hits like a level 7. The stacks are set `spread` (70 px) round where the boss comes in.

#### Several mini bosses

- `WeekMonthEvents.send_mini_bosses(raw)` sends `mini_boss_count()` mini bosses, each at its own `Spawner.edge_position()`.
- The count is `enemies.mini_boss.count.by_difficulty` (1 where not listed), plus one for every `plus_every` (3) Impossible+ tiers.
- Debug command `spawn_mini_boss <creature id>`.

#### The great-blow guard

- `Creature.oneshot_rules()` returns `enemy_behavior.cheaty_oneshot_protection`, or nothing when `stacks` is false and the creature has a `stack_tier` (a wave's blue or red stack, Pandora's, an escort).
- These keep the guard:
  - plain level 6 and 7 creatures (`from_level`);
  - bosses, mini bosses and bank guards (`is_guarded`, `stack_size`).
- Defend is unchanged: blue and red stacks are still never held (`may_be_held`).

#### Banks

- `creature_bank.gd` `guard_stacks()` takes HoMM3's counts (x `guard_scale`, grown each Week) and sums the guard's AI value. When that is below `least_worth()`, every stack's count is raised by the same factor (rounded up), so the make-up stays HoMM3's. A standing guard grows to the new floor each Week (`_grow_guards`).
- `least_worth(effect, bank_level, rules, week)` = the bank's `least_waves` x (1 + `rules.bank.least_waves_per_level` x its level counted from 0) x `Spawner.wave_worth(week)`.
- `Spawner.wave_worth(week)` is one wave's budget (`wave_budget` at the difficulty's pace) x the difficulty's heads, leaving out the castle's share and overtime.

#### Sieges

- `SiegeGarrison.paced_week()`: the Week moved on at `spawner.week_pace` (Hard 1.2, Expert 1.4, Impossible 1.6), as the Weeks' creatures are.
- `top_level()` reads `level_by_week` at the paced Week and adds `level_by_difficulty`.
- The upgrade chance grows by `upgraded_per_week` along the paced Week, plus `upgraded_by_difficulty`.
- `heads_factor()` = (the difficulty's heads this Week / Normal's) ^ `heads_power`, never below 1, so Easy keeps Normal's garrison. It multiplies `full_size()` and its most, within `size_cap`.

### Numbers

`data/balance.json`:

| Key | Value | Source |
| --- | --- | --- |
| `enemies.life.army_dps` | Normal 13/34/54, Hard 31/55/107, Expert 39/86/169, Impossible 61/84/195 | the exported runs (above) |
| `enemies.life.week_one` | 0.25 | made up |
| `enemies.life.boss_seconds` (Month 1, then on) | Normal 30/60, Hard 25/45, Expert 25/45, Impossible 18/60 | Months 2 on: the low end of the plan's targets; Month 1: made up, near round 1's Hit Points ("danger comes later") |
| `enemies.life.mini_boss_seconds` | 20 on every difficulty listed | the low end of the plan's 20 to 30 |
| `enemies.boss.escort` | from Month 2; Normal 2, Hard 2, Expert 3, Impossible 4; up to level 3; 70 px | author (2 to 4, more by difficulty); Normal's count, the level and the spread made up |
| `enemies.mini_boss.count` | Hard 2, Expert 3, Impossible 4, +1 per 3 Impossible+ tiers | author; `plus_every` made up |
| `enemy_behavior.cheaty_oneshot_protection.stacks` | false | author |

`data/map_objects.json`, `least_waves` per bank. The author gave the ends (about 5 to 30); the rest are made up, in the order of their HoMM3 guards' worth:

| Bank | least_waves |
| --- | --- |
| Imp Cache, Crypt, Shipwreck | 5 |
| Dwarven Treasury, Dragon Fly Hive | 7 |
| Derelict Ship | 8 |
| Medusa Stores | 10 |
| Griffin Conservatory | 12 |
| Naga Bank | 14 |
| Cyclops Stockpile | 16 |
| Dragon Utopia | 30 |

`rules.bank.least_waves_per_level` is 0.25 (made up): a level 4 bank asks 1.75 times what its level 1 asks.

`data/siege.json` `garrison` (all made up):
- `level_by_difficulty`: Expert +1, Impossible +1.
- `upgraded_by_difficulty`: Hard 0.1, Expert 0.2, Impossible 0.3.
- `heads_power` 1.
- `size_cap` 240.

What these give, on paper:
- **Bosses, Month 1:** Hard: a Behemoth 775 Hit Points (977 in round 1), a Green Dragon 388 (357). Impossible: 1,098 and 549 (1,303 and 476).
- **Bosses, Month 3 on Hard:** 4,815 for a danger-1 boss (Titan 1,713 in round 1 on Normal).
- **Banks:** at Week 6 a Crypt's HoMM3 guard is worth about 1.2 waves on Hard and 0.4 on Impossible, so the floor of 5 raises it about 4 and 12 times. The Dragon Utopia (143 waves on Hard at Week 6) is never raised. Late on Impossible the floor is very large: at Week 12, 5 waves are worth about 590,000 AI value, nearly 12,000 Imps in one stack.
- **Sieges, Week 4:** Normal fields up to level 3 with 34 defenders. Impossible fields up to level 5 (paced Week 5, +1) with about 85 defenders (heads 2.5 times Normal's), up to 30% more of them upgraded.

### Tests

- `test/unit/test_enemy_factory.gd`:
  - `test_bosses_and_mini_bosses_live_as_long_as_the_difficulty_says`: the army's damage curve (Week 1, the boss Weeks, flat after); a boss's Hit Points = damage x seconds; blows still by AI value; a deadly boss living shorter; later Months longer; the mini boss; Easy keeping the old rule.
  - `test_harder_difficulties_send_more_mini_bosses_and_a_larger_escort`.
  - `test_month_bosses_are_scaled_by_ai_value_and_difficulty`: its Hit Points check moved to Easy.
- `test/unit/test_spawner.gd` `test_late_bosses_come_upgraded`: counts bosses apart from their escorts, and checks that the escorts come.
- `test/unit/test_collision_damage.gd` `test_a_waves_blue_or_red_stack_takes_great_blows_in_full_a_bank_stack_not`.
- `test/unit/test_creature_bank.gd` `test_a_guard_is_worth_at_least_its_waves_homm3s_make_up_kept`.
- `test/unit/test_siege_towns.gd` `test_the_garrison_follows_the_difficultys_week_pace_and_heads`.
- `.runs/stage6.py <run> ...` (git-ignored): each pair's bosses slain, their median life by Month, the Hero's hurt from them, bank fights and sieges.

### Measured

10 seeds per pair, `.runs/step6r.ps1 -Name <run> [-Only 'normal,hard,...']`, against stage 5's `.runs/step5a`. Commands: `python -I .runs/compare.py step5a step6d step6e` and `python -I .runs/stage6.py step6e`.

| Pair | 5a median | 6d | 6e | 5a lost by Day 28 | 6d | 6e | 6e bosses slain, Month 1 life |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Easy/new | 79 | 79 | (as 6d) | 0 | 0 | | unchanged (no `life`, no escort, 1 mini boss) |
| Normal/new | 40.5 | 30 | 30.5 | 0 | 3 | 3 | 2/10, 128 s |
| Normal/half | 83.5 | 79 | 74.5 | 1 | 1 | 1 | 18/23, 21 s |
| Hard/half | 46.5 | 24.5 | 34.5 | 2 | 6 | 4 | 8/10, 29 s |
| Expert/built | 39 | 35 | 38 | 4 | 4 | 3 | 10/10, 21 s |
| Impossible/built_finds | 28 | 24 | 24 | 5 | 10 | 9 | 5/10, 33 s |

- **6d** (one life per difficulty, Normal 60, Hard and Expert 45, Impossible 60 s, Month 1 included): the boss lottery came back. Month 1's boss decided nearly every run above Easy: Normal/new and Impossible slew none of their 10. The author's damage a second is about twice the bot's, so a 45 s boss lived 90 s or more against the bot.
- **6e** (Month 1 short, Normal 30, Hard and Expert 25, Impossible 18 s): Hard and Expert are back near stage 5, with fewer early losses on Expert.
- **Normal/new** still loses 3 runs near Day 25 to 30. Its Month 1 bosses have round 1's Hit Points or fewer (195 to 390), but a new Town's army takes 90 to 270 s on them. Round 1's 6c had the same 3 early losses, so most of it is the Month 1 draw and the new Town.
- **Impossible** loses 9 by Day 28. Its Month 1 bosses have fewer Hit Points than in round 1 (549 for a Red Dragon, 493 before), yet 5 of 10 kill the Hero within 13 to 26 s. The harm is the boss's blows (unchanged) on top of four mini bosses a Week: harm from mini bosses in Weeks 3 and 4 rose from 1 to 123 across the 10 runs.
- **Banks and sieges** hardly show in the bot's runs: it fights a bank in 0 to 4 runs per pair and seldom takes a siege. Judge them from the maintainer's runs (`bank_fights`, `siege_fight` in the log).

### Open

- **Impossible's early losses (for the maintainer):** four mini bosses of 20 s each come every Week. Knobs: a shorter `mini_boss_seconds` on Impossible (the group living 20 to 30 s rather than each one), fewer at once in Month 1, or less of `boss.by_value` in Month 1 blows (`damage_power`).
- **Normal/new:** a new Town's bot loses 3 of 10 to Month 1's boss (the same as round 1). Normal's Month 1 seconds (30) is the knob.
- **`army_dps`** is the maintainer's old-balance damage. Re-read it from the maintainer's 0.6 beta runs (bosses' `hit_points` / `lived`) and set `boss_seconds` for Months 2 on against it.
- **Bank floors late on Impossible** are very large (thousands of creatures in one stack). Judge them in play. `least_waves` or a cap on the floor are the knobs.
- **Sieges:** the garrison's new size and level are untested by the bot. Watch the frame rate with 200+ defenders on Impossible+.

## Round 1, 2026-12-07: Month bosses by AI value (brought forward)

Built ahead of the rest of stage 6.

### Why

Since stage 3, Month 1's boss decided most bot runs above Easy, and so hid every stage's effect at 10 seeds. Which boss came decided the run: lost by Day 28 across stages 3b to 4d, a Firebird, Green Dragon or Red Dragon boss ended nearly every run; a Giant, Hydra or Behemoth seldom did. Every boss had the same x12 Hit Points and x1.5 damage on every difficulty, whatever its creature.

AI value alone would not fix it: the Town level 7s run from Behemoth 3,162 to Devil 5,101, and the deadly three sit in the middle (Firebird 4,547, Red Dragon 4,702, Green Dragon 4,872). They are fast flyers with breath or fire, which AI value barely sees. So a danger factor per creature is added beside it.

### How

- `EnemyFactory.boss_ratio(raw, month, upgraded)`: the mean AI value of the Towns' level 7 creatures (base, or upgraded once bosses come upgraded from `spawner.upgraded_bosses_from_month`) x the difficulty's factor for the Month, over the creature's own AI value x its danger, clamped to `least` and `most`.
- `EnemyFactory.scale_boss(stats, raw, month, upgraded)`: Hit Points x the ratio, blows x the ratio ^ `damage_power` (blows are capped by the Hero's `most_share` anyway).
- Applied to the Month's boss in `WeekMonthEvents._send_boss` and to the debug command `spawn_boss` (which now prints its Hit Points and ratio). Mini bosses, bank guards and stacks are unchanged.
- The Difficulty tab's boss Hit Points use the same ratio (`bossRatio` in `tools/editor_common/difficulty_page.html`).
- Impossible+ still multiplies a boss's Hit Points by its tiers' growth (`bordered_hp_per_tier`, stage 2).

### Numbers (`enemies.boss.by_value` in `data/balance.json`, all made up)

| Difficulty | Month 1 | Month 2 | Month 3 on |
| --- | --- | --- | --- |
| Easy | 0.5 | 0.8 | 1.0 |
| Normal | 0.45 | 0.9 | 1.0 |
| Hard | 0.75 | 1.0 | 1.1 |
| Expert | 0.9 | 1.1 | 1.2 |
| Impossible | 1.0 | 1.2 | 1.3 |

- `damage_power` 1, `least` 0.15, `most` 3.
- `danger`, from the bot's losses to each Month 1 boss: Firebird, Phoenix, Green, Gold, Red and Black Dragon 2.0; Angel and Archangel 1.5; Devil and Arch Devil 1.3; all others 1.
- The reference: mean AI value 4,292 (base) and 7,138 (upgraded).
- What it gives in Month 1 (Hit Points and blows alike):

| Boss | Normal | Hard | Expert |
| --- | --- | --- | --- |
| Green Dragon | 0.20 | 0.33 | 0.40 |
| Red Dragon | 0.21 | 0.34 | 0.41 |
| Firebird | 0.21 | 0.35 | 0.42 |
| Angel | 0.26 | 0.43 | 0.51 |
| Devil | 0.29 | 0.49 | 0.58 |
| Hydra | 0.47 | 0.78 | 0.94 |
| Giant | 0.52 | 0.87 | 1.04 |
| Bone Dragon | 0.57 | 0.95 | 1.14 |
| Behemoth | 0.61 | 1.02 | 1.22 |

- A great neutral Dragon (a Week of a creature of no Town) is cut to `least` (Crystal Dragon 0.15).

### Tests

- `test/unit/test_enemy_factory.gd` `test_month_bosses_are_scaled_by_ai_value_and_difficulty`: a dear, deadly boss weaker than a cheap one; stronger on harder difficulties and later Months; Hit Points and blows scaled; the floor for a great neutral Dragon.

### Measured

10 seeds per pair (`.runs/step6.ps1 -Name <run>`; `python .runs/compare.py step3b step6a step6b step6c`), against stage 3's `.runs/step3b` and stage 4's last round `.runs/step4d`:

| Pair | 3b median | 4d | 6a | 6b | 6c | 3b lost by Day 28 | 6b/6c lost by Day 28 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Easy/new | 65.5 | 60.5 | 66 | 84 | | 2 | 2 |
| Normal/new | 35 | 26.5 | 27 | 29.5 | 36.5 | 4 | 3 |
| Normal/half | 78.5 | 23 | 78 | 79 | 79 | 2 | 1 |
| Hard/half | 33 | 24 | 24 | 31.5 | | 5 | 5 |
| Expert/built | 45.5 | 29 | 35 | 42 | | 4 | 3 |
| Impossible/built_finds | 25.5 | 29 | 31.5 | 32.5 | | 6 | 1 |

- **6a** (danger 1.6 and below, `damage_power` 0.5, Normal 0.6): Green and Red Dragon bosses still ended 8 of 10 and 5 of 5 runs early. Their losses were the boss alone (a Red Dragon boss of 308 Hit Points took 107 from the Hero in 24 s): the deadly three are fast flyers the bot can't outride, while Behemoths, Hydras and Giants are left behind. So the cut must go into blows, not only Hit Points.
- **6b** (danger 2.0 / 1.5 / 1.3, `damage_power` 1): lost by Day 28 by Month 1 boss: Firebird 0/8 (was 8/8), Green Dragon 3/10, Red Dragon 3/5, Angel 3/5, Giant 1/9, Hydra 0/7. Early losses fell on every pair but Normal/new.
- **6c** (Normal Month 1 0.45, Normal pairs only): Normal/new's early losses are one Angel boss and two runs where the bot rode into a siege in Weeks 2 and 4 (storm elementals' shots, the moat); Normal/half's one early loss is a siege trip too.

### Open

- Normal plays about as before by median (Normal/new 36.5, was 35; Normal/half 79, was 78.5), with fewer runs lost to Month 1's boss. Normal's Month 1 factor (0.45) is the knob, for the maintainer's beta runs to judge.
- The bot rides into a siege far too early with a new Town (a bot habit, not balance).
- The rest of stage 6: boss Hit Points from the logs, escorts from Month 2, mini bosses, banks, sieges.
