# Stage 3: Defense, the Hero

Built 2026-12-07 on `preview-0.6.0` (dfd2b49, 8e0a941; round 2 3ea37b7). Report: [2026-12-07-rebalance-defense.md](../reports/2026-12-07-rebalance-defense.md). Playtest build 0.6.0.3.

## What and how

- **HoMM3's rule against the attacker** (`hero_defense` in `data/balance.json`, `Hero.defense_mult(attack, defense_left)`): 2.5% less damage for each point the Hero's Defense is above the creature's Attack (`above`, down to `most_cut` 70%), 5% more for each point below (`below`, up to `most_mult`). `Hero.take_damage(..., attacker)` applies it to blows and shots (`EnemyShots.fire`'s `attack`, `Creature.attack`). The old flat 3% a point capped at 75% is gone.
- **Round 2:** `most_mult` per difficulty, x1.25 Easy, x1.5 Normal, x2 from Hard; `most_share` 0.35, so one blow or shot never takes more than 35% of the most Hit Points, before Armorer (`Hero.most_blow`, `Hero.for_difficulty`).
- **Floor and order:** at least `least_blow` 1 a blow (not the crowd's ticks); then Armorer, artifacts and spells last (`Hero.damage_cut`), Armorer on the crowd's ticks too.
- **Answered by nothing:** siege towers, the moat, mines and enemy spells skip the rule (`Hero.NO_ATTACK`); Armorer and the like still cut them. A Behemoth's sight through Defense: `EnemyAbilities.through_defense` (`defense_left`).
- **Molasses by weight** (`Hero.molasses`): every enemy touching the Hero, all round, drags by the crowd's Hit Points against `enemy_behavior.shove.half_weight` (15), which the Hero's Defense raises by `per_defense` (0.05) a point: limit x weight / (weight + half).
- **One slow limit** (`enemy_behavior.hero_slow_limit`, 0.55 Easy and Normal, 0.65 Hard, 0.72 Expert, 0.8 Impossible): molasses and enemy abilities' slowing add up to it (`Hero.slow_limit`, `slow_now`, `speed_now`); enemy slowing no longer lowers the `move_speed` stat.
- **Options' collision damage switch** removed (`collision_damage` setting gone; old settings files keep an ignored key).
- **The bot** rides away from a dragging crowd (`autoplay.slowed_weight` 2).
- **Hero screen:** the Defense card shows the rule's rows, the blow limit, Armorer, how much less crowds drag (`ui/info_cards.gd`).

## Tests

- `test/unit/test_hero_defense.gd`, `test_collision_damage.gd`, `test_enemy_abilities.gd`, `test_info_cards.gd`, `test/smoke/allies.gd`, `test/smoke/run.gd`.
- Bot, round 1 (`.runs/step3a` against `.runs/step2a`), median Day: Easy 30.5 (74), Normal/new 34 (36), Normal/half 78.5 (82), Hard 24.5 (50.5), Expert 45.5 (44), Impossible 25.5 (34.5). Bosses' blows killed most runs: a Month 1 boss's Attack 17 to 30 against Defense 0 to 4 about doubled its blows.
- Round 2 (`.runs/step3b`): Easy 65.5, Normal/new 35, Normal/half 78.5 (3 to Day 84), Hard 33, Expert 45.5, Impossible 25.5. Largest hit in any run 35. Easy and Normal back within noise.

## Open

- Month 1's boss above Normal ends 4 to 6 runs of 10 near Day 23 (step 6).
