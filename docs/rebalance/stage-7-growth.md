# Stage 7: growth and the last pass

Built 2026-12-07 on `preview-0.6.0`. Report: [2026-12-07-rebalance-growth.md](../reports/2026-12-07-rebalance-growth.md). Playtest build 0.6.0.7.

## What

The plan's step 7:
- **Weekly growth tuned against Defend:** the count a stack needs to hold the Week's crowd should be just out of reach without growth buildings.
- **Seldom-taken skills get higher numbers**, each one asked of the maintainer first.
- **Old scores** stay in High Scores and Recent Runs, marked with their game version; records count from 0.6.
- **Normal** checked against its earlier seeds.
- Left as they are: Overtime, Gold by difficulty, starting artifacts.

## How

### Measuring what Defend asks for

- `Ally.pressing`: each frame `Ally._defend` adds up the weight of the enemies in its reach (touching plus `allies.defend.zone`) that a heavy enough stack could stop. Those are the ones `Ally._may_hold` allows: `Creature.may_be_held`, not more than `levels_above` levels stronger, and not a flyer in the air passing over a stack that can't fly. `_hold` uses the same check, so play is unchanged (the baseline `step7a` matched stage 6's `step6f` seed for seed).
- **Run log format 10:** each Week's `defend` holds, by tier, the army stack's `id`, average `count`, average `need` (pressing / one creature's Defend), `peak` need and `samples`. Samples are half seconds with a crowd in reach. `RunLog._count_defend` runs beside `_count_held`.
- `.runs/defend_need.py <root> <run>` (git-ignored, like `compare.py`) prints each pair's count/need by tier and Week, as medians over the seeds.

### What it showed (`step7a`, stage 6's numbers)

Growth was already ten to twenty times what holding asked for:

| Pair | Defender stack | Month 1 need / count | Month 2 | Month 3 |
| --- | --- | --- | --- | --- |
| Normal/half | Walking Dead | 0.1 / 5 | 0.4 / 8 | 0.4 / 12 |
| Normal/half | Wights | 0.1 / 4 | 0.3 / 6 | 0.5 / 11 |
| Hard/half | Walking Dead | 0.2 / 4 | 0.4 / 8 | 0.3 / 12 |
| Expert/built | Zombies | 0.1 / 9 | 0.3 / 15 | |

Peaks were at most about 1 creature. Only a few enemies touch a stack at once (stage 4's finding), and a defender's weight was x3. No growth number could make holding "just out of reach without growth buildings". Attacker stacks (Skeletons, a quarter weight) needed 4 to 15, more than they had in Month 1.

### Defend about 12 times lighter

- The author's choice: `allies.defend.role` `defender` 3 → 0.25 and `attacker` 0.25 → 0.02 (support stays 0). Growth (`growth.per_keep_level`) is unchanged.
- After it (`step7b`), a defender stack needs about what Fort-only growth gives, and less than Citadel's:

| Pair | Stack | Week 4 need / count | Week 8 | Fort-only count, Week 4 / 8 |
| --- | --- | --- | --- | --- |
| Normal/half | Walking Dead (tier 2) | 2 / 5 | 5 / 10 | 3 / 5.7 |
| Normal/half | Wights (tier 3) | 2 / 4 | 3 / 8 | 2.5 / 4.5 |
| Hard/half | Wights | 2 / 4 | 7 / 8 | 2.5 / 4.5 |
| Expert/built | Wraiths | 4 / 6 | 6 / 12 | 2.5 / 4.5 |

  Fort-only count is 1 + (Week - 1) x `per_keep_level` (tier 2 2/3, tier 3 1/2). So the Week's crowd sits at or just past what a Fort alone grows, and Citadel, Castle and hordes make the wall. Peaks run about twice the averages.
- Attackers now hold little: Skeletons need 30 to 300 times their count.

### Skills (author, one at a time)

Taken when first offered in the maintainer's 28 exported runs: Diplomacy 0 of 16, Learning 0 of 17, Armorer 0 of 10, Intelligence 2 of 21, Leadership 2 of 9, Luck 3 of 15.

- **Diplomacy:** join chance doubled, 10/20/30/40% (`join_chance` in `data/skills.json`).
- **Learning:** Basic to Expert unchanged (+10/20/30% Experience). Ultimate keeps +40% and adds `xp_growth_cut` 0.06: each level past the table (12) needs 1.14 times the one before, not 1.2 (`progression.json` `experience.growth_after`). That is about 7 levels more by level 30 than Expert Learning when taken near level 22. The author chose 1.14 after 1.16 was offered.
  - `ExperienceManager.growth()` is `growth_after` less the stat, never below 1. `threshold(level, by)` takes an optional growth.
  - `_keep_progress()` (in `gain` and each frame) moves `experience` when the growth changes, so the share of the present level already done stays the same and taking the skill brings no sudden level-ups.
  - New stat `xp_growth_cut` in `stats.base` (0).
- **Armorer:** unchanged at HoMM3's 5/10/15% (20% Ultimate), step 3's choice.
- **Intelligence:** Basic to Expert unchanged (+25/50/75%). Ultimate captures mines and the Siege keep at once: `interact_speed` +99900% (x1000), a fraction of a second.
- **Leadership and Luck (an experiment):** from `morale_luck.triple_from` (4, which only the Ultimate skill reaches), `triple_share` (0.5) of good morale's wins strike three times, and that share of lucky strikes deal `triple_luck_mult` (x3).
  - `MoraleLuck.morale_roll` returns 2 for a triple. `luck_mult` returns `triple_luck_mult`. `triple_share(points)` gives the share.
  - The triple is the lower part of the same winning roll, so no extra `Rng` draw is made and runs below +4 play as before.
  - `Ally` queues two follow-up strikes, `extra_strike_gap` apart. Enemies stay capped at +3, so they never triple.
- **Not asked yet:** in the maintainer's runs Scouting (1 of 15), Tactics, First Aid, Eagle Eye, Archery, Scholar, Earth and Water Magic are also taken under a third of the time.

### Old scores

- `balance.json` `records_from` "0.6.0". `SaveData.is_record(game_version)`: played on that version or later (playtest builds 0.6.0.x count). A run with no version is older.
- High Scores: `SaveData._is_better` puts records first, then score, then creatures. `high_scores()` sorts on reading, so a save's old order is redone, and older runs drop off first past `high_scores_kept`. An older run's Rank cell shows its version, or "Old" with none (`high_scores.gd` `rank`).
- Recent Runs: `recent_runs.gd` `line` ends an older run with " (0.5.17)", from its log's `game_version`, or " (an older game)" when it has no log.
- Impossible+ records (`plus_won`, save version 22) began on this branch, so they already count from 0.6.

## Tests

- `test_skill_effects`: `test_from_four_morale_and_luck_some_strikes_come_triple`, `test_diplomacy_wins_twice_as_many_creatures`, `test_ultimate_intelligence_captures_at_once`; the Diplomacy guest test's chances doubled.
- `test_experience`: `test_ultimate_learning_lowers_the_growth_past_the_table_and_keeps_the_level`.
- `test_records` (new): records from `records_from`, older runs ranked after and marked, Recent Runs' marks.

## Measured

`.runs/step7a` (stage 6's play, with the new measure) against `.runs/step7b` (every change), 10 seeds per pair. `.runs/step7c`: Easy with stage 4's Defend shares and every other change. Command: `python -I .runs/compare.py step7a step7b`.

| Pair | 7a median | 7b median | 7a lost by Day 28 | 7b | Enemies alive at the end, 7a / 7b |
| --- | --- | --- | --- | --- | --- |
| Easy/new | 79 | 46.5 (7c: 79) | 0 | 2 | |
| Normal/new | 34 | 36 | 2 | 2 | |
| Normal/half | 74.5 | 79 | 1 | 0 | 28 / 48 |
| Hard/half | 40.5 | 47.5 | 2 | 2 | 121 / 156 |
| Expert/built | 38 | 43.5 | 2 | 0 | 124 / 142 |
| Impossible/built_finds | 31.5 | 34 | 4 | 3 | 282 / 240 |

- Above Easy, every pair is at or past stage 6 with the lighter Defend. Fewer holds may keep the bot's army striking more and the crowd moving into its blows. Enemies held at once fell by half (Impossible 5.8 → 3.1 on average).
- **Normal** is where it was (Normal/new 34 to 36 since stage 2, Normal/half 74.5 to 83.5), so no retune.
- **Easy** fell: four runs were lost by Day 30, all to Month 1 bosses (Angel twice, Green and Red Dragon). With stage 4's shares (`step7c`) Easy is back at 79, so the cut costs Easy. Its new Town has only Skeletons, an attacker stack, which now holds next to nothing. That also undoes stage 4's "felt from the start": a Week 1 defender no longer stops a creature alone.
- The bot can't reach Ultimate levels (no Grail buildings in its Towns), so the skill changes it sees are Diplomacy's only.

### Easy's shorter Month 1 boss

Easy was the one difficulty that `enemies.life` didn't list, so its Month 1 boss kept the ratio rule and had more Hit Points than Normal's (Angel 342 against 260, the Dragons 246 against 195). `enemies.life` now lists Easy for Month 1 only: `army_dps.easy` [13] (Normal's Month 1) and `boss_seconds.easy` [20, 0]. That gives 20 s against Normal's 30 and about half the Hit Points it had (Angel 173, Dragons 130, Behemoth and Giant 260). The 0 for Month 2 on keeps `boss.by_value`'s ratio for later Months, and blows are unchanged.

`.runs/step7d` (Easy only, 10 seeds) against `step7b`: median Day 46.5 → 61.5, and seeds 2, 6, 7 and 9 went from Days 26-51 to Days 51-79. Two runs were still lost by Day 28. On seed 4 a Red Dragon of 130 Hit Points killed the Hero in the same 54 s as before, from its blows, not its life. On seed 10 the Angel was slain and the crowd ended the run on Day 27. A shorter life can't help either one. That would take softer Easy blows (`blows_by_month` doesn't list Easy) or lighter Week 1 heads. Stage 4's shares (`step7c`) gave 80.

## Open

- **Easy** after the lighter Defend: with its shorter Month 1 boss, median 61.5 (stage 6: 79). Two of 10 runs are still lost by Day 28, to a boss's blows and to the crowd: softer Easy Month 1 blows or lighter Week 1 heads, for the maintainer.
- **"Felt from the start"** (stage 4) no longer holds with defender 0.25.
- **The other seldom-taken skills** (Scouting, Tactics, First Aid, Eagle Eye, Archery, Scholar, Earth and Water Magic), each to be asked.
- **Ultimate Leadership and Luck's triple** (share 0.5, x3) and Ultimate Learning's 1.14: to judge by playing.
- `run_report.py` doesn't print `defend` yet; `.runs/defend_need.py` does.
