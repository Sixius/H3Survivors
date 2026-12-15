# Stage 4: Defend, friendly creatures

Built 2026-12-07 on `preview-0.6.0` (9ea07d5; round 2 below). Report: [2026-12-07-rebalance-defend.md](../reports/2026-12-07-rebalance-defend.md). Playtest build 0.6.0.4 (round 1).

## What

The plan's step 4 ("Blocking"), called Defend as in HoMM3's combat: a friendly stack stops the enemies touching it that it outweighs, and slows the rest. A wall buys time, never safety.

## How

### Weight against weight

- **A stack's Defend** (`AllyManager.defend_weight(creature, count, defense)`, `Ally.defend()`): count x Hit Points x (1 + `per_defense` x Defense) x the role's share. Defense is `Ally.defense_now()`: the creature's own plus the Hero's, spells', the Vial's and a specialty's.
- **An enemy's weight** (`Creature.weight()`): its Hit Points left in HoMM3's units (`hp / enemies.hp_scale`), so a stack weighs its whole count and a wounded one less.
- **Each frame** (`Ally._defend`, in place of `_slow_enemies`): the enemies touching the stack (`radius + slow_reach`), sorted lightest first (serial breaks ties, so runs repeat), are stopped while their weight together stays within the stack's Defend (`Ally._hold`); the rest are slowed as before (`slow_strength`: `slow_per_defense`, `defender_slow_bonus`).
- **Who is never stopped** (`Creature.may_be_held`): bosses, mini bosses, blue and red stacks (`is_guarded`), bank guards (`BankGuardBehavior`), a siege's garrison (`GarrisonBehavior`). An enemy more than `levels_above` levels above the stack's creature is only slowed.
- **Flyers:** an airborne flyer passes over a ground stack (only Air Shield's `flyer_slow` touches it). A flying stack forces it down, as before, and may stop it. A flyer that has landed by the Hero can be stopped by any stack.

### The hold

- `Creature.hold(break_seconds, linger, free_seconds)`: speed 0 (`speed_mult`) for `slow_linger` (0.3 s), renewed each frame the stack still touches it. A held melee enemy strikes only what is in reach (the Hero, if they ride into it); held shooters still shoot. Same path as Quicksand's stop.
- **Wearing through:** the hold breaks after `least` x (stack weight / weight held up to and with this enemy) ^ `power` seconds, at most `most`: 3 s when barely heavier, about 8.5 s at twice, 24 s at four times, 40 s at most. A hold cut short and taken up again within that time continues the same clock.
- **After breaking free** no stack can stop it for `free_seconds` (3).

### Using the hold

- **Held enemies are struck first:** attackers and shooters count a stopped enemy `held_first` (80) px nearer when choosing (`AllyTargeting.pick`).
- **Defenders stand toward the thickest crowd:** `AllyManager.crowd_heading()` (once a frame) sums the direction to each enemy within `crowd_reach` (260 px) of the Hero, weighted by its weight and nearness. Its length, 0 to 1, says how one-sided the crowd is; defenders spread from `defender_spread` (one-sided) to the whole round (all round) (`Ally._defender_spread(gathered)`).
- **The bot stays by its defenders** (`autoplay.defender_weight` 1, `defender_near` 110): with enemies in sight, each direction costs `defender_weight` for each `defender_near` past that distance from the defenders' middle (up to twice).

### Shown

- Creature card: "Defend: N." (the stack in a run, one creature in town) with the slowing of the rest (`CreatureCard._describe`). Role card: "Defends with N% of its weight." Hero screen: the army's status bar line "Pikemen, Defend 340"; the Defense card's row "Their Defend +N%". The creatures editor tab mirrors the card.
- Debug command `defend`: each stack's Defend, enemies stopped now, the crowd's heading.
- The run log's `held_average` and `held_peak` count stopped enemies (slowed ones before).

## Numbers (`allies.defend` in `data/balance.json`)

| Key | Value | Source |
| --- | --- | --- |
| `per_defense` | 0.05 | author (5% a point) |
| `role.defender` | 3 | made up ("rises" from x2) |
| `role.attacker` | 0.25 | author (about a quarter) |
| `role.support` | 0 | author (shooters hold none) |
| `levels_above` | 0, then 2, then 3 | made up, then author (3, 2026-12-07) |
| `break` | least 3, power 1.5, most 40 | made up |
| `free_seconds` | 3 | made up |
| `held_first` | 80 | made up |
| `crowd_reach` | 260 | made up |

Week 1 check (the plan's "felt from the start"): one Pikeman defender at Defense 5 has Defend 10 x 1.25 x 3 = 37.5, enough to stop three Week 1 creatures of 10 Hit Points.

## Tests

- `test/unit/test_defend.gd`: weight by count, Defense and role; an enemy's weight by Hit Points left; the hold, its renewal, wearing through, the free time; bosses, mini bosses and stacks never held.
- `test/unit/test_info_cards.gd`: the Defense card's Defend row. `test/test_editors.py`: the card's words exist in the game.
- Bot runs, 10 seeds per pair, against stage 3's `.runs/step3b`:

| Pair | 3b median | 4a (levels 0) | 4b (levels 2) | 3b lost by Day 28 | 4b lost by Day 28 | 4b stopped at once (avg / peak) |
| --- | --- | --- | --- | --- | --- | --- |
| Easy/new | 65.5 | 24.5 | 27.5 | 2 | 5 | 0.1 / 4 |
| Normal/new | 35 | 27.5 | 35 | 4 | 5 | 0.3 / 7 |
| Normal/half | 78.5 | 37.5 | 55 | 2 | 2 | 0.2 / 3 |
| Hard/half | 33 | 40 | 24 | 5 | 7 | 0.5 / 10 |
| Expert/built | 45.5 | 39.5 | 25 | 4 | 6 | 1.4 / 13 |
| Impossible/built_finds | 25.5 | 26.5 | 25 | 6 | 6 | 1.8 / 18 |

- **Reading it:** the medians follow Month 1's boss draw. Across all pairs, runs lost by Day 28 by that boss: Firebird 7/9 (3b), 6/7 (4b); Green Dragon 4/5, 7/7; Red Dragon 4/5, 7/7; Giant 1/12, 2/10; Bone Dragon 0/8, 1/6. The same boss gives the same rate before and after; 4b simply drew more of the deadly three.
- **A/B on Easy (4a):** the bot's `defender_weight` at 0 and `held_first` at 0 each left the early deaths unchanged, so neither caused them.
- **Why stops were rare:** with `levels_above` 0, level 1 to 3 defenders could stop almost none of the level 4 to 7 Weeks. With 2, still few enemies ever touched a stack: defenders stood 70 px out (`guard_distance`) and met an enemy only inside that, so the crowd reached the Hero past them.

## Round 2 (2026-12-07)

- **Defenders go out to meet the crowd** (`AllyMovement.guard`): toward the crowd's heading, each defender's place is `guard_distance` out at its spread angle; it walks into the enemy nearest that place within `guard_radius` (170 px) of the Hero, instead of waiting for one to come within 70 px. A trailing defender still hurries back first.
- **`levels_above` 3.**
- **Measured** (`.runs/step4c`):

| Pair | 3b median | 4b | 4c | 4c lost by Day 28 | 4c to Day 84 | 4c stopped at once (avg / peak) |
| --- | --- | --- | --- | --- | --- | --- |
| Easy/new | 65.5 | 27.5 | 33 | 4 | 2 | 0.1 / 4 |
| Normal/new | 35 | 35 | 51 | 4 | 0 | 0.4 / 8 |
| Normal/half | 78.5 | 55 | 79 | 2 | 2 | 0.2 / 4 |
| Hard/half | 33 | 24 | 35 | 5 | 0 | 0.8 / 11 |
| Expert/built | 45.5 | 25 | 30.5 | 5 | 0 | 1.5 / 13 |
| Impossible/built_finds | 25.5 | 25 | 27 | 6 | 0 | 1.8 / 28 |

- Month 1's boss still decides early losses (4c, lost by Day 28): Firebird 7/8, Green Dragon 4/4, Red Dragon 5/5, Angel 3/6, Bone Dragon 3/8; Giant 0/7, Behemoth 1/12, Hydra 0/4. Normal and Hard are back at or above stage 3; Easy's median stays low with its boss draws (2 runs to Day 84, as in 3b's 1).
- **Stops are still few** (at most 28 at once on Impossible) because contact, not weight, is the limit: a stack's body touches only a few enemies at a time, and the bot's Necropolis army has at most two defender stacks (Walking Dead and Wights, their Attack equal to their Defense, levels 2 and 3). A mid-run Walking Dead stack's Defend (about 15 x 15 x 1.75 x 3, near 1,200) could stop far more than it ever touches.
- **Open for the maintainer:** a reach for Defend wider than touching (a zone round the stack), or defenders' bodies larger, if the wall should hold more; and Month 1's boss (step 6).

## Round 3 (2026-12-07): a zone round the stack

- **How:** `allies.defend.zone` (16 px, made up): `Ally._defend` gathers enemies within `zone` pixels past touching; those may be stopped by the same weight rule, and only those touching are slowed. An airborne flyer in the zone is left to flying stacks, as when touching.
- **Measured** (`.runs/step4d`, `python .runs/compare.py step3b step4c step4d`):

| Pair | 3b median | 4c | 4d | 4d lost by Day 28 | 4d stopped at once (avg / peak) | 4c stopped (avg / peak) |
| --- | --- | --- | --- | --- | --- | --- |
| Easy/new | 65.5 | 33 | 60.5 | 3 | 0.2 / 7 | 0.1 / 4 |
| Normal/new | 35 | 51 | 26.5 | 7 | 0.5 / 10 | 0.4 / 8 |
| Normal/half | 78.5 | 79 | 23 | 7 | 1.0 / 7 | 0.2 / 4 |
| Hard/half | 33 | 35 | 24 | 8 | 1.9 / 19 | 0.8 / 11 |
| Expert/built | 45.5 | 30.5 | 29 | 5 | 4.5 / 32 | 1.5 / 13 |
| Impossible/built_finds | 25.5 | 27 | 29 | 5 | 5.1 / 32 | 1.8 / 28 |

- Stops rose two to three times. The medians swung with Month 1's boss again (4d, lost by Day 28: Green Dragon 9/10, Firebird 8/8, Red Dragon 5/5, Angel 4/5; Giant 0/9, Hydra 0/7), so the next step brings stage 6's Month boss scaling forward: see [stage 6, bosses](stage-6-bosses.md).

## Round 4 (2026-12-09): guarding the Hero

Report: [2026-12-09-friendly-guarding.md](../reports/2026-12-09-friendly-guarding.md). The author found the creatures' choice of enemy random and the defenders rarely in the way of enemies close to the Hero.

- **What was wrong:**
  - A defender walked to the enemy nearest a place 70 px out on the crowd's side, up to 170 px from the Hero. That is past `defender_trail_distance` (105 px), where a riding Hero makes it give up and hurry back, so it went out and back. An enemy coming from another side was not its concern.
  - A defender moved at its creature's own pace: Walking Dead, Pikemen, Dwarves and Dendroids (90 to 96 px a second) are slower than the Hero (120), so with the Hero riding they trailed behind instead of guarding.
  - An enemy another stack was after counted 480 px or more farther to every other stack, more than the whole hunting range, and the defender's own enemy counted as taken too. So one stack went for an enemy at the Hero and the rest looked elsewhere, and `held_first` (80 px) never outweighed it: held enemies were not struck first.
- **Defenders** (`AllyMovement.guard`, `AllyTargeting.pick_threat`, `AllyMovement.guard_spot`): of the enemies within `guard_radius`, a defender guards against the one that would reach the Hero soonest at its own pace, measured to where the Hero will be `look_ahead` seconds on. It stands on that enemy's way, `guard_distance` out, and touches it from the Hero's side once it is nearer. Seconds are added for an enemy it can only slow and for the side another defender guards, and taken off for the crowd's side (`AllyManager.crowd_heading`, the maintainer's "toward the thickest crowd", now a lean) and for the enemy it guards against already. Flyers overhead and enemies another stack has stopped are left. `allies.defender_front` went: the look ahead does its work.
- **A defender is never slower than a hurry** (`AllyMovement.walk`, `allies.hurry` x the Hero's speed), so creature Speed no longer decides whether a defender can guard a riding Hero.
- **Attackers and shooters** (`AllyTargeting.pick`, `AllyTargeting.taken`): an enemy within `hero_threat.all_within` (60 px) of the Hero is everyone's, bosses and bordered stacks excepted (those never draw them all); an enemy a defender guards against is not taken.
- **Numbers** (`allies.guard`, all made up): `look_ahead` 0.5 s, `unheld_seconds` 0.5, `apart_seconds` 1, `crowd_seconds` 0.5, `switch_seconds` 0.4; `hero_threat.all_within` 60.
- **Tests:** `test/unit/test_ally_guard.gd`.
- **Measured** (`.runs/ally-before-*`, `.runs/ally-after-*`, seeds 1 to 10):

| Pair | Median Day | Lost by Day 28 | Plain creatures' blows on the Hero a Day | Half seconds a Week a defender had enemies in reach | Stopped at once (avg) |
| --- | --- | --- | --- | --- | --- |
| Hard/half before | 43 | 0 | 0.34 | 28.1 | 0.53 |
| Hard/half after | 49.5 | 0 | 0.25 | 36.5 | 0.68 |
| Normal/new before | 37.5 | 2 | 0.52 | no defenders | 0.05 |
| Normal/new after | 37.5 | 2 | 0.54 | no defenders | 0.03 |

- Normal's new Necropolis has only Skeletons, attackers: seven of ten seeds played the same game, so the change there is the attackers' alone and small.

## Round 5 (2026-12-09): stronger first, heavier Defend

- **Attackers go for the stronger enemies first** (`AllyTargeting.strong_pull`, `allies.strong_first.pull` 150 px): the strongest of those an attacker may choose counts that much nearer, the others by their share of its full Hit Points (`Creature.max_hp`, a stack's whole count). `hero_threat.pull` 100 → 200, so one at the Hero still comes first. Defenders and shooters choose as before.
- **Defend's shares** (`allies.defend.role`): defender 0.25 → 0.5, attacker 0.02 → 0.125 (a quarter of a defender, the plan's ratio). A lone Week 1 defender stops one Week 1 creature again (stage 4's "felt from the start", lost in stage 7).
- **Measured** (`.runs/ally-strong-*`, `.runs/ally-defend-*`, seeds 1 to 10; "guarding" is round 4):

| Pair | Step | Median Day | Lost by Day 28 | Plain blows on the Hero a Day | Stopped at once (avg / peak) |
| --- | --- | --- | --- | --- | --- |
| Hard/half | guarding | 49.5 | 0 | 0.25 | 0.68 / 6 |
| Hard/half | stronger first | 42 | 1 | 0.27 | 0.69 / 8 |
| Hard/half | heavier Defend | 51 | 0 | 0.27 | 1.57 / 14 |
| Normal/new | guarding | 37.5 | 2 | 0.54 | 0.03 / 5 |
| Normal/new | stronger first | 34.5 | 2 | 0.73 | 0.05 / 6 |
| Normal/new | heavier Defend | 44 | 3 | 0.53 | 0.52 / 7 |
| Easy/new, Adelaide | stronger first | 73 | 1 | 0.06 | 0.17 / 4 |
| Easy/new, Adelaide | heavier Defend | 63.5 | 2 | 0.05 | 0.34 / 4 |

- On Hard a defender stack now has about three times what the enemies in its reach ask for on average (need / count 0.66 → 0.32), so contact, not weight, is the limit there.
