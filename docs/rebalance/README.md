# 0.6 rebalance: the stages

One document per stage of [the plan](../0.6%20rebalance.md): what was built, how, which numbers and why, how it was tested, and what was left open. Start here when a stage is picked up again. The short reports in [reports/](../reports/) say the same in brief; these are the full account.

| Stage | Document | Commits | Playtest build |
| --- | --- | --- | --- |
| 1. Measure first | [stage-1-measure.md](stage-1-measure.md) | 7079ea8, db22ba5, d9fb49b | (none) |
| 2. Hordes | [stage-2-hordes.md](stage-2-hordes.md) | a1ce006 | 0.6.0.2 |
| 3. Defense, the Hero | [stage-3-defense.md](stage-3-defense.md) | dfd2b49, 8e0a941, 3ea37b7 | 0.6.0.3 |
| 4. Defend, friendly creatures | [stage-4-defend.md](stage-4-defend.md) | 9ea07d5, 61e9368, a046c5c | 0.6.0.4 |
| 5. Attack, Spell Power, Knowledge and mana | [stage-5-attack-mana.md](stage-5-attack-mana.md) | 9f889db | 0.6.0.5 |
| 6. Bosses, banks, sieges | [stage-6-bosses.md](stage-6-bosses.md) | d94d874 (bosses by AI value, brought forward), ff5226f (the rest) | 0.6.0.6 |
| 7. Growth and the last pass | [stage-7-growth.md](stage-7-growth.md) | d13549b | 0.6.0.7 |

## How every stage is measured

- `tools\autoplay-seeds.ps1 -Seeds 1..10 -Difficulty <d> -Town <t> -Export .runs\<name>` for six pairs: Easy/new, Normal/new, Normal/half, Hard/half, Expert/built, Impossible/built_finds (each difficulty with the Town it is meant for; `autoplay.towns` in `data/balance.json`).
- The pairs are run by `.runs/step<N>.ps1 -Name <name>` (git-ignored, like the run folders); its log is `.runs/<name>.log`, one line per seed.
- A run is repeatable: the same seed plays the same game. But any change in play moves the Rng sequence, so later draws (Month 1's boss above all) differ between before and after.
- Compare: the median Day reached, runs to Day 84, runs lost by Day 28, and from the exports (`runs[0].log`) each Week's `hurt_by`, `held_average`, `held_peak`, and `bosses`. `python -I tools/run_report.py <folder> --targets` sets runs against the plan's targets. Players' exports: `tools/run_logs.py --new --mark-seen` keeps only the runs not read before (`exports/seen.json`), and `tools/run_report.py --brief` gives a few lines a run.
- Known noise (stage 3 to stage 4's end): Month 1's boss above Easy decided most runs (a Firebird, Green Dragon or Red Dragon boss ended nearly every one near Day 23). Bosses by AI value and danger (stage 6, brought forward) evened that out; still compare runs by boss (`bosses` in the export) before reading a median.
- `.runs/compare.py <run> <run> ...` prints each pair's median, runs to Day 84, runs lost by Day 28 and stops, and the last run's early losses by Month 1 boss.
