# Stage 5: Attack, Spell Power, Knowledge and mana

Built 2026-12-07 on `preview-0.6.0`. Report: [2026-12-07-rebalance-attack-mana.md](../reports/2026-12-07-rebalance-attack-mana.md). Playtest build 0.6.0.5.

## What

The plan's step 5:
- Attack counts 1 for 1, as Defense does.
- The Ballista is cut so the doubled Attack doesn't double it.
- The regeneration is split among the spells still filling.
- The difficulties' mana penalties are gone.
- Spell Power cuts bordered creatures' resistance to Blind and Berserk.

Knowledge (0.5 mana a second a point), Spell Power's damage (0.7 scale, full up to 12 points) and Cure are left as they are until the split has been seen in the maintainer's runs.

## How

### Attack 1 for 1

- `stats.primary_skills.attack[0].per_point` 0.5 → 1 in `data/balance.json`. The stat `attack` is what `Ally.attack_now()` adds to every creature and what the Ballista's damage is multiplied by (`WarMachines`: roll x (Attack + 1)), so both now count every point.
- The Attack card says "Each point adds 1 to the Attack of your creatures and your Ballista." (`InfoCards.PRIMARY`).

### The Ballista

- The author's runs (`exports/merged/runs-all.json`, 54 runs) show its share of all damage: Pyre 36 to 58%, Torosar 30 to 40%, other Heroes with Artillery 12 to 33%, many runs 0.
- The doubled Attack multiplies it by about 1.8 (Attack + 1 at a typical 10 points: 6 → 11). Creatures gain too (+5% damage a point, 2.5% before).
- To land a typical Artillery run near a fifth, its output per second at the same Attack comes down to about 0.4. The author's shape (Advanced and Expert fire waves of 3, `skills.json` `_meta`) is kept. The interval goes from 6 to 9 s (x0.67) and the damage from HoMM3's 2-3 to 1-2 (x0.6), for x0.4 in all. With the doubled Attack that is about 0.73 of today's output.
- Estimate for a run with creatures 47%, spells 27% and Ballista 26 to 30% today: about 21% after. Pyre's 58% run: about 50%. He is the Ballista's specialist.
- The Artillery and Blacksmith texts say "every 9 seconds".

### The mana split

- `mana.split` (1): in `separate` mode each spell still filling gets the regeneration / (spells filling ^ split). A spell whose meter is full takes none, whether it waits for a target, its last buff, or the shortest gap. With every meter full the income is lost and counted to the spells in equal parts (`mana_wasted`). 0 turns it off (every spell gets the whole regeneration).
- `SpellManager._cast_from_own_meters`, `filling_count()`, `filling_share()`. `shared` mode is unchanged. Which mode to keep is still the maintainer's call (TASK-NOTES).
- The debug overlay's Mana line shows the spells filling and each one's share.
- The Knowledge card says the spells still filling share the mana.
- On paper, a caster with 6 spells, about 12 mana a second and 4 to 5 spells filling (buffs sit full while working) casts Lightning Bolt (cost 30 x 0.85) about every 9 to 10 s, and every 7 s at 17 a second. The plan's target is 6 to 11 s.

### Mana by difficulty

- `difficulties.hard/expert/impossible.mana_regen` -0.5 / -1 / -2 → 0. Easy keeps +2. Impossible+ keeps its per-tier `mana_regen` key (0) as the dial the plan allows.

### Spell Power against resistance

- `enemies.resist_cut` (`per_spell_power` 0.02, `most` 0.6, made up): Blind and Berserk cast by the Hero cut a bordered creature's resistance (`bordered_resist`: Hard 0.2, Expert 0.3, Impossible 0.4) by 2% of itself a point, at most 60%.
- Example: Spell Power 15 on Impossible gives 0.4 x 0.7 = 0.28.
- `EnemyFactory.resist_cut(spell_power)`. `Creature.blind(duration, resist_cut)` and `go_berserk(..., resist_cut)` take the cut. `effect.gd` passes it from the Hero's Spell Power (the spell's school filter). A creature's own Blinding ability passes none.
- Slowing (the Slow spell) is left out: its resistance is taken in `Creature.resisted()` over every slowing source together.
- The Spell Power card mentions it.

## Numbers

| Key | Before | After | Source |
| --- | --- | --- | --- |
| `stats.primary_skills.attack.per_point` | 0.5 | 1 | author (1 for 1) |
| `skills.ballista.interval` | 6 | 9 | made up, aim the maintainer's (a fifth) |
| `skills.ballista.damage_min` / `damage_max` | 2 / 3 (HoMM3) | 1 / 2 | as above |
| `mana.split` | (none) | 1 | author (equal shares) |
| `difficulties.hard/expert/impossible.mana_regen` | -0.5 / -1 / -2 | 0 | author |
| `enemies.resist_cut` | (none) | 0.02 a point, most 0.6 | made up |

## Tests

- `test/unit/test_mana_split.gd`:
  - Equal shares among the filling spells.
  - A full spell takes none.
  - One spell filling gets the whole regeneration.
  - Attack 1 for 1.
  - `resist_cut` and its top.
  - Blind's and Berserk's time with the cut.
- `test/unit/test_info_cards.gd`, smoke `artifacts`, `info`, `spells`: moved to Attack 1 for 1 and the split. Spells: in separate mode two spells now share the regeneration.
- `.runs/shares.py <run> ...` (git-ignored): each pair's damage shares (creatures, spells, war machines), the median seconds between casts of each damage spell, the spells cast and the regeneration.

## Measured

10 seeds per pair, `.runs/step5.ps1 -Name step5a`, against stage 6's `.runs/step6b` (`step6c` for the Normal pairs, after their last change). Commands: `python -I .runs/compare.py step6b step6c step5a` and `python -I .runs/shares.py step6b step6c step5a`.

| Pair | Before median | 5a median | 5a to Day 84 (before) | 5a lost by Day 28 (before) | Spells' share before → after | Damage spell gap before → after |
| --- | --- | --- | --- | --- | --- | --- |
| Easy/new | 84 | 79 | 2 (7) | 0 (2) | 59% → 21% | 6 → 32 s |
| Normal/new | 36.5 | 40.5 | 0 (0) | 0 (3) | 46% → 18% | 14 → 57 s |
| Normal/half | 79 | 83.5 | 5 (4) | 1 (1) | 20% → 7% | 5 → 7.5 s |
| Hard/half | 31.5 | 46.5 | 0 (0) | 2 (5) | 12% → 3% | 9 → 27 s |
| Expert/built | 42 | 39 | 0 (0) | 4 (3) | 8% → 1% | 3 → 4 s |
| Impossible/built_finds | 32.5 | 28 | 0 (0) | 5 (1) | 5% → 4% | 8.5 → 15 s |

- **War machines** stay 0 to 7% in the bot's runs: its Necropolis Towns seldom have Artillery. The Ballista cut is judged from the maintainer's runs (above), not the bot.
- **Creatures' share** rose everywhere (Attack 1 for 1). Above Normal they now deal 95% or more of the bot's damage.
- **Easy:** most runs now end near Day 80 instead of 84: 2 of 10 reach the end (7 before), none lost by Day 28. Its new Town's Hero picks about 5 spells, so the split cuts its spell damage by two thirds. Its late deaths come from the crowd of Month 3 (shots, golems, the Month 3 boss), not a single great blow.
- **Easy at +4 mana** (`.runs/step5b`, Easy only): median 64.5, none to Day 84. Two runs ended in the bot's early siege trips (the moat, storm elementals), and spells' share rose only to 29%. No better, so Easy was put back at +2.
- **Normal and Hard** are at or above stage 6. **Expert and Impossible** a little below. Month 1's boss still differs between runs (the Rng moves with every change in play): Impossible's early losses came with a Giant, a Red Dragon and an Angel boss, and one run with no boss logged (Day 15).

## Open

- **Easy (for the maintainer):** the split costs the Easy bot's spell-heavy Hero most of its spell damage. Easy's +2 mana did not fix it at +4. Knobs: `mana.split` below 1 (shares less than equal, against the maintainer's "equal shares"), a larger Easy mana bonus, or leaving Easy harder late in a run. The plan expected Easy Heroes to know 1 to 3 spells, and the bot learns about 5.
- **The bot's damage spells** above Normal now fire every 15 to 27 s with 2 spells known. The 6-spell target (6 to 11 s) can't be measured with the bot's Towns (they cast 1.5 to 2 spells). Judge it from the maintainer's runs: the log's `casts` and `mana`.
- **Spell numbers:** the plan's pass over each spell's numbers by its share of damage, asked of the maintainer one spell at a time, comes after the maintainer's runs with the split.
- **Slowing:** Spell Power doesn't cut bordered creatures' resistance to the Slow spell. Say if it should.
- **Ballista:** check its share in the maintainer's exported runs with Artillery (`run_report.py`).
