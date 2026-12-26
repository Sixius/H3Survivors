# Places on the map

How the adventure map's places (Windmill, Hill Fort, mines, shrines) work and how to add more. Read this before changing them.

## the design rules

Decided on 2026-11-29. Ask the maintainer before changing any of them.

- Most places work **once** per run.
- Most are **laid with the map** at the start. Small pickups (the Windmill) **drift** in just off screen, as chests do.
- **Touching** a place visits it. No "Visit?" prompt. Touching means the Hero's body (the box round its idle picture's solid pixels, less `rules.hero_top_cut` (20%) off its top) overlaps the place's body (the same for its picture, trimmed by `rules.flag.ring_trim`), shadows left out of both; `rules.reach` (0) widens that by pixels, and a place may set its own.
- Declining, or finding nothing to take, **leaves the place unused**, so the Hero can come back later.
- Shrines offer 3 spells of their level plus **Decline**, by the **level-up's rules**: Wisdom, the spell cap, Town chances, and known spells offered as their next level.
- Mines (all seven of HoMM3's: Sawmill, Ore Pit, Alchemist's Lab, Sulfur Dune, Crystal Cavern, Gem Pond, Gold Mine): stand near while a ring fills around the mine, which drains when the Hero leaves. Each mine adds a share (10%) of the **run's total** of its resource **at the end**, not a daily income. The end screen shows "Mines captured".
- Hill Fort: every ally with an upgrade is upgraded, free, **for 7 Days** from the visit. It is ready again 3 to 6 Weeks later (`refresh_weeks`, rolled per visit), and its message names the Weeks.
- Window text is **written for this game**. The game's text describes other rules, and descriptive game text may not be committed.
- Obelisks (the Grail hunt): always 8 a run, for the Grail or, in runs of a Town that has its Grail building, for the Artifact hunt. The first touch counts one; later touches do nothing. No place stands on the Grail's tile.
- Creature banks (the Griffin Conservatory first): the guard is **one stack**, drawn as one large creature (1.2x, the maintainer's) with a **red count box** that drops as its creatures die. While it sleeps at its post it is **out of reach** (not in `SpatialGrid`), so spells, allies and the Ballista pass it by. It is **leashed** to the bank: it wakes when the Hero comes near (or hurts it from within the leash) and, once the Hero rides past the leash, goes back to its post and **heals its top creature** (the dead stay dead). While it stands the bank only says it is guarded; once it is beaten, touching the bank takes the reward once. The reward creatures join as **guests until the Week ends** (HoMM3 adds them to the army); reward resources are added to what the Hero owns, shown in a row in the window. The Cyclops Stockpile, Dwarven Treasury, Dragon Fly Hive, Imp Cache, Medusa Stores and Naga Bank follow the Conservatory's rules. Levels, odds, guard counts and rewards are HoMM3's (`CRBANKS.TXT`), with guard counts times `rules.bank.guard_scale`. The Crypt, Shipwreck, Derelict Ship and Dragon Utopia (2026-12-02) add two things: a **mixed guard** (a level's `stacks`: one stack of each kind standing evenly around the bank, `rules.bank.post_gap` past its ground, none straight behind it; no guard falls all at once: within `rules.bank.burst_guard.window` a stack loses at most its `share` of its Hit Points, less for higher creature levels and bank levels; the bank opens once all are beaten) and **artifacts** by class (a level's `artifacts`), which hop out by the bank as the Wagon's do. Their guards are never upgraded. The Utopia is meant to be **near unwinnable**: five times HoMM3's dragon counts (its `guard_scale` 5), laid **only on Impossible** (the entry's `difficulties`), and its dragons turn home sooner (`tight_leash` 380 px against 560) unless they were hurt in the last `rules.bank.tight_leash_hold` seconds. The Shipwreck and Derelict Ship are **switched off** (`count` 0; author: ships don't stand on land). Armageddon's Blade and the Vial of Dragon Blood are found only in the **Dragon Utopia**, among its other relics (`found_in` in `data/artifacts.json`).
- Learning Stone: a few are laid with the map (4). Touching one sends **every piece of Experience lying on the map** flying to the Hero, instead of HoMM3's 1000 Experience. No window, so the game goes on. Left unused while none is lying.
- Prison: at most one per run, only while the Hero's Town has a locked Hero. Touching it frees one, two or three of them for later runs (odds 60/30/10, `jingles` in `data/map_objects.json`), with the "faces behind bars" show, which only shows the second and third cells part-way through.
- Boost places: 1 to 3 of each a run (`count_min` 1, `count` 3), each working once for **3 Days**: the **Sanctuary** (no damage taken), the **Magic Well** (+25% mana regen) and the **Stables** (+10% riding speed). No window: a line says what it gives and another when it fades. A second place of the same kind while one lasts starts the 3 Days again; it doesn't add up.
- Wagon: 1 to 4 a run. HoMM3's odds: 20% a Treasure artifact, 20% a Minor one, 50% 2 to 5 of a resource other than Gold, 10% nothing. No window.
- Water Wheel: drifts in **at most once a run** (`per_run`), very likely while the Gold owned is below 1500, less so above, **never from 5000** (`gold_weight`). Gives HoMM3's 500 Gold, a tenth (50) as the banks' gold.
- Seer's Hut: 3 a run, one dig quest each. The first touch marks a spot (`dig_distance` tiles away) and shows the **Seer's map** (the land around it with an X, the way from the Hut, the treasure). Digging within `dig_reach` tiles pays **in the hole**: gold and one resource, more the farther, springing out as many small piles to ride over (`ArtifactDrops.spawn_piles`), and uses the Hut up. The Seer's map is written in the spell book's art (`ui/seer_map_window.gd`). A Seer's dig never uses the Day's Grail dig. Touching the Hut again or the HUD's Seer's map button shows the map again. No minimap marker or arrow (a design choice).
- Primary skill places: one of each a run, small gains near the start and large ones further out. The Mercenary Camp, Marletto Tower, Star Axis and Garden of Revelation give +1 Attack, Defense, Spell Power or Knowledge; the Schools of War and Magic +1 of two for 1000 Gold from what is owned, in the University's window; the Arena +2 Attack or Defense; the Library of Enlightenment +2 to all four from Hero level 10 (8, 6, 4 with Diplomacy). Gains, cost and level are HoMM3's. Too low a level, too little Gold or declining leaves the place for later.
- War Machine Factory ("the Blacksmith map object, same as in the Town"): one a run. It opens the Town Blacksmith's own shop: war machines for the next run, paid from what is owned. Never used up.
- Scholar: one drifts in **every 2 Weeks** (`every_weeks`; as Weeks 3, 5, 7 start), apart from the Windmill's drift and its limit. Touching it raises **one random known spell** a level and the Scholar **goes from the map** (`leaves`). No window: the spell's small icon and "Upgraded" rise over the Hero's head (`spell_upgrade` in `data/feel.json`). With no spell to raise it does nothing and stays. Scholars not yet used stay when the next one comes, so **several can stand on the map**.
- Seven more places, **one of each** a run, laid with the map. HoMM3's rules where this game has the means; in-run text is plain.
  - **Witch Hut**: teaches one secondary skill the Hero doesn't have, at Basic, free; a window names it. With no room or nothing to learn it stays for later.
  - **University**: offers four such skills as cards for **2000 Gold** each from what is owned, one a visit; used up once all four are bought. Skills at both follow the level-up's rules (the class's chances) and a place keeps the ones it first drew.
  - **Idol of Fortune**: +1 Luck on Days 1, 3 and 5 of the Week, +1 Morale on Days 2, 4 and 6, both on Day 7, for 3 Days (made up; HoMM3: until the next battle). **Fills again each Week** (by design).
  - **Mystical Garden**: 5 Gems or 500 Gold (a tenth, as all gold found), half and half; fills again each Week.
  - **Campfire**: 4 to 6 of a resource other than Gold, and 100 Gold for each (a tenth).
  - **Skeleton**: 10% a Treasure artifact, 10% a Minor one, else nothing.
  - **Warrior's Tomb**: always an artifact (30% Treasure, 50% Minor, 15% Major, 5% Relic) and -3 Morale for 3 Days (made up; HoMM3: until the next battle). No question first: touching a place visits it.
- Seven Morale and Luck places, **one of each** a run, laid with the map, each ready again **1 to 4 Weeks** after a visit (rolled per visit). Points are HoMM3's; they last 3 Days (made up; HoMM3: until the next battle).
  - **Temple**: +1 Morale, +2 on Day 7. **Faerie Ring**: +1 Luck. **Fountain of Fortune**: -1, +1, +2 or +3 Luck, rolled by the run's seed.
  - **Fountain of Youth** (+1 Morale), **Oasis** (+1 Morale) and **Rally Flag** (+1 Morale and Luck) heal the Hero 1 HP a second for 10 seconds in place of HoMM3's extra movement, wasted at full HP.
  - **Swan Pond**: +2 Luck; in place of ending the Hero's day, riding is 60% slower for 4 seconds (made up).
- Look and sound (2026-12-03, from HoMM3: VCMI's `config/objects` for sounds, the game's `objects.txt` for art): each place plays HoMM3's visit sound (`sound`). The Campfire, the Prison and the Scholar go from the map once used (`leaves`); the Campfire and the Scholar with one of the pickup sounds (`removal_sounds`). Mines fly a grey flag until captured, then the player's colour (`rules.flag`; the importer's `flag_mask` writes `<art>_flag`). Places of one kind start their animation at different frames. Places with an `ambient` loop play it while the Hero is within 3 tiles of their ground, louder the nearer (`rules.ambient`, VCMI's 20% at most and 100/90/60/30% by tile), one loop of each sound at its nearest place's level, stopping with the run.
- Scholar research: with the Mage Guild's Scholar research bought in the Hero's Town, **one more Scholar turns up as the run starts** (the entry's `day_one_research`), besides those of every 2 Weeks.
- Market of Wishes (behind the Ultimate unlock `market`): one a map, using HoMM3's cut Market of Time's art (`AVXmktt0.def`). It becomes the shop the Hero wishes for and opens at once.
  - Its wishes, each granted once a run; the places only wished for have count 0: the **Weaponsmith** (the Blacksmith's shop selling a second of each war machine: a second Tent or Cart adds its stats again, a second Ballista rides on the other side, a second Catapult sets up one more), the **Shrines of Magic** (the market becomes the 1st level one and the other three stand around the Hero), the University, the **Cartographer** (free: the whole map on the minimap, the whole puzzle map, and green arrows round the Hero toward every buried treasure, the Grail and every Seer's, its Hut visited or not (`MapObjectManager.bury_treasures`), with an X on each spot: `TreasureArrows`), **Pandora's Box** (opened, a horde for the rest of the run: `spawner.pandora` in `data/balance.json`, up to 800 enemies, 40 more each half second whatever their AI value; each Day from then on counts 3 times in the score), the **Black Market** (HoMM3's Artifact Merchants window; 3 Treasure, 3 Minor, 1 Major and 2 Relic artifacts, new each Month, at 2 times their cost in Gold or in any resource at half its value), the **Forest of Knowledge** (10 levels, free, once), the **Trading Post** (the Marketplace as five Marketplaces) and the **Freelancer's Guild** (HoMM3's recruit window: 3 kinds of creatures of other Towns than the Hero's and the enemy castle's, rolled once, filled up each Week, tiers rising with the Weeks, at HoMM3's Gold price from `data/creature_costs.json`; hired for the rest of the run as guests that don't grow, `AllyManager.add_hired`). A Week after a wish a new Market of Wishes stands elsewhere on the map while wishes are left (`return_days`, `MapObjectManager.return_later`).

## How it fits together

| Part | Role |
| --- | --- |
| `data/map_objects.json` | One entry per place, plus shared `rules` |
| `scripts/map_objects/map_object_manager.gd` | Lays places with the map (`layout`), drifts some in, checks reach, shows windows, sums run bonuses. `BEHAVIORS` maps effect type to script |
| `scripts/map_objects/map_object_behavior.gd` | Base class: what a kind of place does |
| `scripts/map_objects/behaviors/<type>.gd` | `give_resources`, `upgrade_allies`, `capture`, `learn_spell`, `free_hero` (the Prison), `raise_primary` (primary skill places), `reveal_puzzle` (the Obelisk), `creature_bank` (its guard is `scripts/creature_behaviors/bank_guard.gd`), `pull_experience` (the Learning Stone), `timed_boost` (Sanctuary, Magic Well, Stables; the time is kept by `MapObjectManager.boost()`), `loot` (the Wagon), `dig_quest` (the Seer's Hut; its dig goes through `GrailHunt.dig_up`), `open_shop` (the War Machine Factory; the run shows the shop for the request's `show`), `raise_spell` (the Scholar; the run shows the spell through the manager's `spell_upgraded`), `learn_skill` (the Witch Hut and the University; the skills come from `LevelUpPool.skill_offers()`), `wish_shop` (the Market of Wishes: it turns into another entry, keeping its ground, and opens it; a wish of several lays the rest round the Hero through `lay_near`), `reveal_map` (the Cartographer, through the manager's `reveal_map`), `open_pandora` (Pandora's Box, through `open_pandora`), `buy_level` (the Forest of Knowledge), `sell_artifacts` (the Black Market, `ui/artifact_market_window.gd`; a bought artifact hops out through `drop_artifact`), `hire_creatures` (the Freelancer's Guild, `ui/recruit_window.gd`). `open_shop` also serves the Trading Post (`market`, `ui/market_window.gd`) and the Weaponsmith (`copies`). `loot` also serves the Campfire, Skeleton, Mystical Garden and Warrior's Tomb (an outcome's `gold`, the effect's `refresh` and `boost`); `timed_boost` the Idol of Fortune (`points`, `stats_by_weekday`) and the Morale and Luck places (`stats`, `points_by_weekday`, `points_choices`, `regen`, `slow`, `refresh_weeks`) |
| `scripts/map_objects/map_site.gd` | One place in the world: picture, used/owned state, the drawn flag |
| `ui/map_object_window.gd` | The window every place uses, except the Prison and the Obelisk |
| `ui/prison_show.gd` | The Prison's show, which a request with `"show": "prison"` opens instead of the window |
| `ui/puzzle_window.gd` | The Obelisk's puzzle map, which a request with `"show": "puzzle"` opens instead of the window; also opened by its key |
| `scripts/run.gd` | Queues place windows with level-ups and chests, pauses, pays run bonuses in `_end_run` |

**The flow:** each frame the manager calls `behavior.update(site, near, delta)` for every unused place. By default that calls `manager.visit(site)` when the Hero is near. `visit()` returns a window request (or `{}` for none), the run shows it, and the answer comes back to `answered(site, choice)`. Call `site.use_up()` when the place is spent.

**Window request:** `{title, text, icon, caption, decline, choices: [{id, icon, name, detail, description}]}`. The answer is a choice's `id`, or `""` for OK or Decline. Build one with `MapObjectBehavior.message(site, text, icon, caption)`, then add `choices` and `decline`.

## Checklist: a new place using an existing behavior

Worked example: a **Water Wheel** that gives Gold once.

1. **Find the art.** Extract the object table outside the project, then find the row by its class number (column 6; column 7 is the subtype):
   ```sh
   python tools/importer/import_assets.py extract objects.txt --out <scratch folder>
   awk '$6==109' <scratch folder>/objects.txt     # 109 = Water Wheel; first column is the DEF
   ```
   Several rows mean terrain variants (`...dr0` dirt, `...sn0` snow, `...sw0` swamp, and so on).
2. **Add the art and sound** in `tools/importer/asset_map.json`:
   - Art: a line in the `effects` job that holds `ui/map_object/...`, for example `"ui/map_object/water_wheel": {"def": "avmwwhl0.def", "fps": 6, "anchor": "bottom"}`. Use `effects`, never `layers`: `layers` lays each frame over frame 0, so moving parts leave ghosts.
   - Sound: the visit sound in the `sounds` job, for example `"sfx/water_wheel": "genie"`. The game's sound names are in `python tools/importer/import_assets.py list "*.wav"`.
   - **Raise `version`.**
3. **Add the entry** to `data/map_objects.json`. Copy the Windmill, change `id`, `name`, `art` and `sound`, and set `effect` to `{"type": "give_resources", "resources": ["gold"], "amount": [500, 1000], "text": "..."}`. Choose `placement`: `map` needs `count` and `distance` (add `count_min` for a number from `count_min` to `count` each run); `drift` needs `weight` (add `per_run` to limit how often it comes in a run, `gold_weight` to make it rarer as Gold is owned), or `every_weeks` in its place for one each time that many Weeks have passed. `leaves` takes a place off the map once it is used up, with one of `removal_sounds` if it has them. A place with an owner's flag (as the mines) adds `"flag_mask": true` to its art. Mark new numbers as made up in `_meta`.
4. **Import and check:** `python tools/importer/import_assets.py import`, then the data validator. It names any field the behavior needs.
5. **Try it:** `place water_wheel` in the F4 console.
6. **Test it:** a line in `test_the_rarest_places_are_always_laid` if it is rare, and a smoke check if it does something new.
7. **Write it up:** in the commit message, naming its made-up numbers.

## Checklist: a new kind of place (a new behavior)

1. Add a script in `scripts/map_objects/behaviors/` that `extends MapObjectBehavior`. Override:
   - `static problems(effect)`: the effect fields it needs (the validator calls this)
   - `visit()` and `answered()` for a window
   - `update()` for something over time
   - `run_bonus()` for something added at the run's end
   - `can_appear()` to keep its places out of a run (asked once, at the start)
   - `run_count()` to lay more or fewer than the entry's `count` in this run
2. Register it with a line in `MapObjectManager.BEHAVIORS`.
3. Add each **new effect field** under `objects.items.effect.properties` in `data/schemas/map_objects.schema.json`. Unknown fields fail validation.
4. If the run's state needs a new hook (allies, spells, resources), add a small public function on that manager, as `AllyManager.upgrade_until_week()` does, and list it in `docs/SHARED-NAMES.md`.
5. Add unit tests in `test/unit/test_map_objects.gd`, and add the type to `test_every_behavior_names_what_it_misses`.
6. Run the rule check, the validator, the unit tests and the smoke tests ([DEVELOPMENT](DEVELOPMENT.md#getting-started)).

## Pitfalls

- **Revisits.** `manager.visit()` sets `site.leave_first`. The place isn't offered again until the Hero leaves its reach. Don't clear that flag in a behavior, or the window reopens every frame while the Hero stands there.
- **Rolls.** Use `manager.roll(site.number, "key")`, never `Rng`. Rng's sequence drives the creatures, and a place must not change what spawns.
- **Smoke tests.** `test/smoke.gd` and its groups in `test/smoke/` (places are in `map_objects.gd`) compile before the autoloads exist, so they must not name `MapObjectManager` (or any class that uses `Rng`, `GameClock`, and so on) directly. Call through the run: `run.map_objects.find(id)`, `run.map_objects.place(...)`.
- **IDE errors.** "Could not find type MapObjectWindow" in the editor after adding a `class_name` is a stale cache. Run `godot --headless --path . --import`; the headless checks are what count.
- **Autoplay bot.** Every window must be answerable without a person: the bot answers place windows in `scripts/debug/autoplay_bot.gd` (first card, or OK) and skips the Prison's show. A new window type needs a line there, or the bot stalls paused.
- **Creatures of a place** (a bank's guard) come through `manager.spawn` and are pooled. A handler on their `died` signal must check that the creature is still one it set (in `site.state["guards"]`), since a pooled node is used again; `Creature.setup()` clears `stack_size` and hides the count box.
- **Pausing.** A window pauses through `GameClock` (`PLACE_SOURCE` in `run_places.gd`). Don't pause or resume anywhere else for a place.
- **Ore and small amounts.** Per-pickup percentages round to nothing on piles of 1 to 3. That's why mines pay at the end.
