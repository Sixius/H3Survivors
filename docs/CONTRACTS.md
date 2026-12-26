# Contracts

The names that several parts of the project depend on. Grep it for what you touch (it is not read whole). Change a name here only with the maintainer's approval, and update this file when you do.

What is not listed here (a script's other functions and signals) is free to change; the code documents it.

## Autoloads

All in `scripts/autoload/`.

| Autoload | Purpose |
| --- | --- |
| `Events` | signal bus for cross-system signals |
| `Settings` | player settings, with a `changed` signal |
| `ScreenScaler` | enlarges the finished picture to the window as `Settings.scaling` asks (`sharp`, `xbr`, `smooth` or `nearest`); off when headless |
| `AssetDB` | textures, animated frames, fonts and imported text |
| `AudioDB` | sound effects and music |
| `GameClock` | pausable game time |
| `Rng` | seeded random numbers |
| `SpatialGrid` | creature queries |
| `ContentFilter` | Reads towns and creatures |
| `Calendar` | Day, Week and Month |
| `SaveData` | versioned save file and a separate settings file |
| `DebugConsole`, `DebugOverlay` | debug tools |

## Signals on `Events`

`run_started`, `run_ended` (`result` is `defeat` or `victory`; its `stats` keys are under "Data keys" in SHARED-NAMES), `creature_died`, `hero_damaged`, `level_up`, `day_started`, `week_started`, `month_started`, `upgrade_chosen`, `console_used`. Signatures are in `scripts/autoload/events.gd`.

Signals the run wires on single nodes: `Creature.hurt`, `ExperienceManager.collected_at`, `ChestManager.opened`, `MapObjectManager.window_requested`, `Run.creature_spawned`, `ResourceManager.picked_up`, `Run.towns_requested` (`MainMenu.open_towns()` opens Towns as its button does).

## Shared names

The shared functions, fields, data keys and debug commands are listed in [SHARED-NAMES.md](SHARED-NAMES.md), by class. They bind like the names here. Don't read that file whole: grep it for the classes you touch. Only names that another script, scene, test or data file relies on are shared: `Events` signals, autoloads, data keys, asset ids, debug commands, and functions or fields one script calls on another. A name used only inside its own script or window (its buttons, labels, constants, helpers) is not listed and needs no approval.

New shared names go in there as they are made. New save fields and autoloads need the maintainer's approval first.

## Fixed names

- **Settings** (defaults in `scripts/autoload/settings.gd`): `faction`, `difficulty`, `camera_shake`, `hero_directions`, `fullscreen`, `master_volume`, `music_volume`, `effects_volume`, `muted`, `scaling`, `key_bindings` (the keys and gamepad buttons the player changed, `InputBindings`), `rapid_sounds_quieter`, `grail_hunt`, `level_up_spells`, `new_week_sound`, `hoofbeats`, `skill_place_windows`, `player_color` (0 to 7 in HoMM3's order), `rivers`, `screen_mode` (`window`, `borderless`, `full_screen`; `fullscreen` is worked out from it and not saved), `max_fps` (0 for no limit), `vsync`, `pause_on_focus_loss`, `mute_on_focus_loss`, `class_odds_all_levels`, `check_updates`, `check_updates_asked`, `damage_numbers`, `last_hero`, `last_hero_random`, `cursor_size` (`normal`, `large`, `huge`).
- **Resources:** `wood`, `mercury`, `ore`, `sulfur`, `crystal`, `gems`, `gold`, in that order (`TownRules.RESOURCES`).
- **Input actions:** `move_up`, `move_down`, `move_left`, `move_right`, `confirm`, `cancel`, `pause`, `info` (held: tells about what is pointed at), `map_click` (Dimension Door), `hero_screen`, `spell_book`, `puzzle`, `dig`, `quick_buy` (held: a click on a building, war machine, research or upgrade buys it without its window), `toggle_fullscreen`, `toggle_hero_directions`, `debug_overlay`, `debug_console`.

## Asset IDs

Through `AssetDB` (art, fonts, text) and `AudioDB` (sound); `<id>` and `<town>` are the data files' ids. The id families below; `tools/importer/asset_map.json` has every id and the game file behind it, and the [README](DEVELOPMENT.md#asset-ids) the file formats.

- **Content:** `creature/<id>`, `artifact/<id>`, `spell/<id>` (`/effect`, `/area`, `/hit`, `/small`), `skill/<id>` (`_advanced`, `_expert`, `/small`), `hero/<id>` (`/portrait`, `/portrait_small`).
- **Towns:** `town/<id>`, `town/<town>/<building>` (also under `icon/`, `outline/`, `area/`; `grail` among them), `town/<town>/<piece>` (`background`, `hall_bg`, `creature_bg`, `portrait`, `guild_view`), `ui/mage_guild/<piece>`.
- **Map:** `ui/ground/<terrain>` (`_<n>`: later steps of a glowing terrain), `ui/ground/edges/<terrain>`, `ui/ground/shroud` and `ui/ground/shroud_edge` (HoMM3's shroud, one row of tiles each), `ui/road/<kind>_<frame>`, `ui/river/<kind>_<frame>`, `ui/scenery/<def name>`, `ui/scenery/catalog` (tiles per piece and terrain), `ui/map_object/<place id>` (and `hole_<terrain>`), `ui/resource_pile/<name>`, `ui/chest`, `ui/path/arrow_<way>` and `ui/path/cross` (a Hero's green path), `ui/puzzle/...` (`pieces.json`: each piece's `[x, y, rank]`), `ui/dig_*`.
- **Siege and war machines:** `ui/siege/<town>/<piece>` (`_damaged`, `_destroyed`; `bridge_half`, `chain`; `corner_tower` is kitbashed by the importer), `ui/siege/catapult`, `stone`, `wall_hit`, `flag`, `tower/mine`, `tower/mine_blast`, `ui/war_machine/ballista`, `bolt`.
- **UI:** `ui/<window>` (`hero_screen`, `creature_card`, `system_options`, `spell_book`, `high_scores`, `lobby`, `loading`), `ui/adventure/<piece>`, `ui/town/<piece>`, `ui/resource/<name>`, `ui/resource_small/<name>`, `ui/primary/<name>` (with `experience`, `spell_points`), `ui/creature_small/<id>`, `ui/creature_big/<id>`, `ui/morale/0`..`6`, `ui/luck/0`..`6` (and `_small`; -3 to +3), `ui/effect/good_morale`, `bad_morale`, `good_luck`, `death_stare`, `acid_breath`, `shot/death_cloud_hit`, `ui/font/<size>` (`tiny`, `small`, `medium`, `big`, `hiscore`), `ui/app_icon` (the window's icon, from `Heroes3.exe`).
- **Sound:** `sfx/<place id>`, `sfx/creature_bank`, `sfx/dig`, `sfx/grail_found`, `sfx/siege/...`, `sfx/war_machine/ballista/shoot`, `sfx/good_morale`, `bad_morale`, `good_luck`, `sfx/death_cloud`, `sfx/spell/<id>`, `sfx/creature/<id>/attack` (`shoot`, `wince`, `death`), `sfx/magic_resist`, `sfx/tactics_end`, `sfx/scroll`, `sfx/necromancy`, `music/town/<town>`, `music/siege/defend_castle`, `music/boss`.
- **Text** (imported, never in the repo): `text/town/<town>`, `text/credits`, `text/heroes`, `text/university`, `text/general` (HoMM3's lines used word for word, through `GameText.line`).

## Data files

In `data/`, each with a schema of the same name in `data/schemas/` (the exact list of its fields). [README](DEVELOPMENT.md#data) explains adding content; keys other code depends on are under "Data keys" in [SHARED-NAMES.md](SHARED-NAMES.md).

- **Content:** `towns.json`, `creatures_h3.json` (`flags`: `flying`, `ranged`, `undead`, `non_living`, which Necromancy can't raise), `heroes.json`, `classes.json`, `spells.json`, `skills.json`, `abilities.json`, `artifacts.json`.
- **Towns:** `town_unlocks.json` (`unlockable`, `siegable`), `buildings.json` (buildings, Town Hall layout, Blacksmith), `tavern.json` (victory goals), `mage_guild.json` (research), `ultimate.json` (unlocks by Grail buildings, scrolls, Forge, Upgrades, Town Portal).
- **Map:** `map_objects.json` (places and shared `rules`), `siege.json` (the enemy castle; `towns` lays each Town's over the default).
- **Tuning:** `balance.json` (gameplay; gold rewards are written as HoMM3 numbers and scaled on load by `gold_rewards`), `progression.json` (Experience, pickups, level-ups), `feel.json` (looks and timing only).
- **Texts:** `ui_texts.json` (the windows' rewritten words, `UIText`).
- **Windows:** `window_layouts.json` (where things go in the game's windows, `WindowLayout`; the main editor's Windows tab).
- **Updates:** `updates.json` (`version_url`: GitHub's latest release of the game, `playtest_url`: its list of releases, for the playtest, `timeout_sec`, `download_timeout_sec`, `download_stall_sec`, `finish_wait_sec`, `remove_download_sec`; `UpdateCheck`).

**Sources.** Take HoMM stats, names and other info from the user's own install first (read-only): the text tables in the `.lod` archives and the tables in `Heroes3.exe`. heroes.thelazy.net is a development reference only, for what the game files don't have; the game, its tools and its data never depend on it. Base HoMM3 Complete values; where HoMM3 leaves a part of its own unfinished or unbalanced (cut artifacts, spell research), Horn of the Abyss's balance of it may guide ours. Nothing only Horn of the Abyss has (its Towns, creatures, spells, art or sound) goes in. Record each file's sources in its `_meta` block. Only stats and names go into the repo; descriptive game text stays in `assets/imported/`.
