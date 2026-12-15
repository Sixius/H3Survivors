# Stage 1: Measure first

Built 2026-12-06 on `preview-0.6.0`. Report: [2026-12-06-rebalance-measure.md](../reports/2026-12-06-rebalance-measure.md).

## What

Tools to judge every later stage, before any balance change:

- **Run log format 9** (`scripts/run_log.gd`): sieges (`siege_fight`: Day, seconds, garrison and its AI value, Hero hurt), bank fights (`bank_fights`), seconds slowed and by how much (`slowed`: molasses and enemy effects), enemies held by friendly creatures, enemies alive and heads at each Week's end, mana regenerated and wasted while full (`mana`). Format 9, not 8: this branch's enemy abilities already took 8.
- **Bot Town profiles** (`autoplay.towns` in `data/balance.json`; `--town=<id>` for the bot, `-Town` for `autoplay-seeds.ps1`): `new`, `half`, `built`, `built_finds`, copied from the maintainer's exports for Sandro's Necropolis (the bot's Hero): buildings, artifacts, primary skills, stacks. Grail left out (Ultimate is outside the plan); Mage Guild research and war machines not copied.
- **Exports** (`--export=<folder>`, `-Export`): each bot run written as a player's export, for `tools/run_report.py`.
- **Targets** (`targets` in `data/balance.json`): per difficulty the Town it is meant for, enemies alive in the last Month, lowest Hit Points, danger Months, boss seconds, wins for a good player; `good_players` names the maintainer's export id. `run_report.py --targets` prints runs against them, each player apart.
- **Difficulty tab** in the editors (`tools/difficulty_page.py`, `tools/editor_common/difficulty_page.html`): heads and AI value by Week per difficulty, stack share, boss Hit Points, targets beside them; edited in place.

## Calibration

`python -I tools/run_report.py exports .runs/calibration --targets --calibrate`: the bot plays today's game with the Town profiles, 10 seeds per pair, set beside the exports.

| Pair | Bot wins | Good players |
| --- | --- | --- |
| Normal/half | 50% | 50% |
| Hard/half | 10% | 70% |
| Expert/built | 20% | 60% |
| Impossible/built_finds | 0% | 72% |

One gap for all would have driven every win target above Normal to 0, so (round 2) each difficulty carries its own calibration (`targets.by_difficulty.<id>.bot`: `wins_gap`, `lowest_gap`, `days_today`). Where the moved win target is 0 or less (Hard, Expert, Impossible), the bot is judged by survival: its median Day against today's (Hard 62, Expert 66, Impossible 54) and runs lost before the first danger Month.

## Tests

- `test/test_run_report.py` (targets, calibration), `test/smoke/run.gd` (log format 9 fields).
- Bot runs: `.runs/calibration/` (git-ignored).

## Open

- The Difficulty tab's heads are an estimate (AI value over the Week's aim).
- The bot's calibration is redone after the beta, against the maintainer's runs.
