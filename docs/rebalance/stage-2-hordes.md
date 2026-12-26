# Stage 2: Hordes

Built 2026-12-07 on `preview-0.6.0` (a1ce006). Report: [2026-12-07-rebalance-hordes.md](../reports/2026-12-07-rebalance-hordes.md). Playtest build 0.6.0.2.

## What and how

- **Heads, not just pace.** Difficulty's one `spawn_rate` split into `difficulties.<id>.heads` (how many come) and the existing `week_pace` (how strong). `Settings.heads(week)`: Week 1's heads grown by `heads_per_week` each later Week (0.15 Hard, 0.25 Expert, 0.35 Impossible; Easy and Normal 0, so they play seed for seed as before). The spawner (`scripts/spawner.gd`) buys a wave's budget times the heads.
- **Stacks carry the excess.** Past `spawner.single_limit` (350) single enemies, everything bought comes as a stack (`Spawner.crowded()`), red by `crowded_red` (0.35), so Hit Points on the field rise while bodies and frame rate hold. Blue and red chances doubled to tripled above Normal.
- **Stack sizes.** Up to a Throng (100) through Impossible; Swarm, Zounds, Legion from Impossible+4, +8, +12 (`spawner.stacks.red_count.most_by_plus`).
- **Bordered resistance** (`enemies.bordered_resist`: 0.2 / 0.3 / 0.4 Hard to Impossible): blue and red stacks and bosses shrug off that share of slowing and of Blind and Berserk (`Creature.slow_resist_floor`, `control_resist`).
- **From all round.** `spawner.ahead_chance` (40 / 50 / 60%) and `ahead_spread` (70 / 85 / 100 degrees) per difficulty: more of a wave ahead of the way the Hero rides and on the flanks.
- **The crowd's ticks.** `enemy_behavior.collision.crowd`: each enemy within `reach` (60 px) of the space round the Hero adds `growth` (0.06 / 0.1 / 0.15) to the pressing (`Hero.crowd_factor`).
- **Experience** per creature falls as heads rise (`Spawner.xp_factor`, `xp_heads_power` 0.8), so level by Day stays near equal.
- **Pandora's Box** multiplies the difficulty's heads (`Spawner.horde_size`).
- **Impossible+** compounded: `plus.heads_mult` and `bordered_hp_mult` 1.12 a tier (a straight line since 2026-12-25: `heads_per_tier` and `bordered_hp_per_tier` 0.2, [report](../reports/2026-12-25-plus-linear.md)), `score_mult` 1.1, which still compounds; tiers open 5 above the best won (`open_above`; `SaveData.plus_won`, save version 22); High Scores show the tier (`difficulty` field). `Settings.impossible_plus_open`, `plus_mult`, `plus_name`.
- **New Game** names the Town a difficulty is meant for (`difficulties.<id>.town_note`) on its card and the status bar.

## Tests

- `test/unit/test_spawner.gd`, `test_collision_damage.gd`, `test_save_migration.gd` (fixture `save-v22.json`), `test/smoke/core.gd`.
- Bot: `.runs/step2a` against `.runs/calibration`. Easy and Normal the same runs exactly. Above Normal the bot dies sooner: median Day Hard 50 (was 62), Expert 44 (66), Impossible 34 (54). Peak alive 60 to 320 (was 30 to 190). Harm still came from blows and shots; the crowd's ticks were under 10% even on Impossible.

## Open

- Heads, the ramp and crowd harm to tune once Defense (stage 3) cuts the blows.
- Frame rate at 350 singles plus stacks on the maintainer's machine (45 FPS rule) not measured; `single_limit` never reached in the bot's runs.
