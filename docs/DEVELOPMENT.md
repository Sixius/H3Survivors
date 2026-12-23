# Developing H3 Survivors

How to run the game from source, check it and add content. For what the game is and how to play it, see the [README](../README.md).

## Requirements

- [Godot](https://godotengine.org/) 4 (the project file targets 4.7)
- Python 3.8 or newer, for the rule checker and the asset importer
- For real art and sound: your own HoMM3 Complete install (GOG)

## Getting started

Open `project.godot` in the Godot editor and press F5. Python runs the asset importer here; an exported build carries its own.

On first start the game asks for your HoMM3 folder and converts its art, sound and music into `assets/imported/`. You can go on to the main menu while it runs; New Game waits until it is done. If you skip or the import fails, the main menu offers only Import and Quit. After an update that changes the art, the game imports again by itself from the same folder, redoing only what changed. Details and how to add more assets are in [tools/importer/README.md](../tools/importer/README.md).

Enable the pre-commit hook once per clone:

```sh
git config core.hooksPath tools/hooks
```

All the checks at once, one line each (`-Quick` leaves out the unit and smoke tests; Godot is found by `tools\find-godot.ps1`):

```sh
tools\check.ps1
```

Or one by one, from the repo root (`godot` stands for your Godot executable):

```sh
python tools/check_rules.py
python tools/check_names.py                               # names in docs/SHARED-NAMES.md still exist
godot --headless --path . --import                         # once after cloning
godot --headless --path . --script tools/validate_data.gd
godot --headless --path . -s addons/gut/gut_cmdln.gd      # unit tests (GUT)
tools\unit.ps1                                            # the same, shared out over four Godots (`-Times` lists the slowest files)
godot --headless --fixed-fps 60 --path . --script test/smoke.gd   # game smoke tests, one after another
tools\smoke.ps1 -Godot <path to godot>                     # the same, the groups at once (much quicker)
python -B -m unittest discover test                       # importer tests
```

Unit tests are in `test/unit/` and run with [GUT](https://github.com/bitwes/Gut) 9.7.1 (MIT, in `addons/gut/`). None of the checks touch your save or settings files.

The Godots of `tools\smoke.ps1` and `tools\unit.ps1` share a set number of slots with every other session's (half the logical processors; `H3_GODOT_SLOTS` sets another number), so checks started side by side wait for each other rather than overload the PC (`tools/godot-pool.ps1`). The bot's runs (`tools\autoplay-seeds.ps1`, `tools\autoplay-repeat.ps1`) all start at once and take no slots, unless `H3_GODOT_SLOTS` is set: then they wait for slots too. All of them run below normal priority, so the desktop and anything in a window go first.

`tools\check.ps1 -Changed` runs only the tests that cover what changed since main, for while working: those that name a changed file, and smoke groups by the folder it lies in; a game file no smoke group covers brings them all (`tools/changed-tests.ps1`). Run the full check before merging.

To repeat a run's random sequence, launch with `-- --seed=<number>`.

## Balance tools

A bot plays a run by itself and prints a report: how it ended, the level reached, creatures per Week, and creature count and frame time by Day. It uses an empty save of its own, so yours is left alone.

```sh
godot --headless --fixed-fps 60 --path . -- --autoplay     # a whole run in a few minutes, no frame times
tools\autoplay-seeds.ps1                                   # the same on seeds 1 to 4 at once, one line each (before and after a balance change)
tools\autoplay-seeds.ps1 -Release                          # the same games in about two thirds of the time
godot --path . -- --autoplay=1                             # one Month in a window, in real time, with frame times
godot --path . -- --stress=500                             # 500 creatures at once for 30 seconds
```

`-Release` plays in a release build of the checkout as it stands, uncommitted changes too (`tools/bot-build.ps1`, export preset "Bot"; Godot's export templates are needed). The first run after a change to the game exports it, about 10 seconds; the builds are kept in `.runs/bot-build/`. The same seed plays the same game in both, so a before in one and an after in the other compare. A release build says nothing about a script error and plays on past it, though, so after a change to scripts play at least one seed without `-Release` too.

Options after `--`: `--difficulty=<id>`, `--seed=<n>`, `--hero=<id>` (the first Hero in `heroes.json` unless given), `--god` (the Hero can't die), `--seconds=<n>` (stress test length) and `--slot=<name>` (a save folder of its own, for several bots at once; `autoplay-seeds.ps1` uses it). Stretches below 60 FPS are flagged. The bot's settings are under `autoplay` in `data/balance.json`. `--tune=<key:n,...>` changes those numbers for one run (e.g. `--tune=goal_weight:1.2,sight:400`), to try a setting on several seeds before writing it down. `--hitches=<ms>` prints, in a window, each frame slower than that, with the Day, the script time and the render pipelines prepared (to tell a slow frame of the game's from one Windows or another program caused). `--art-loads` lists every art load on the main thread and the frames they held up; run it in a window with `--fixed-fps 60` before the `--`, so the seed plays the same game each time with its real art.

## UI tools

For a before and after of a change to a screen, window or text:

```sh
tools\ui-shots.ps1 before -Checkout <another checkout>   # pictures of the screens in set states, of the unchanged game
tools\ui-shots.ps1 after                                 # the same of this checkout
python tools/compare_shots.py before after               # one sheet per changed picture, before left and after right (needs Pillow)
tools\text-check.ps1                                     # texts that are cut, overflow or wrap badly, in every window and card
```

`-Sets` takes some of `hud level_up hero end new_game town places spell_book skills spells artifacts options creatures browsers scores menu`. The pictures go to `%TEMP%\h3-ui-shots`, outside the project. `tools/window_shots.gd` with `tools/compare_window_shots.py` lists the labels that moved between two versions.

## Debug commands

Open the console during a run (the `debug_console` key) and type `help` for every command; features register their own (`DebugConsole.register_command()`).

## Debug scenes

Open one in the editor and press F6.

- `ui/ui_test.tscn`: every UI component and button state
- `test/input_test.tscn`: move a stand-in with the movement controls

## Layout

| Path | Contents |
| --- | --- |
| `scenes/`, `scripts/` | Game scenes and scripts. Autoloads are in `scripts/autoload/` |
| `ui/` | Theme, `UIKit` components and screens |
| `data/` | Game content and tuning as JSON ([formats](#data)), with schemas in `data/schemas/` |
| `assets/placeholder/` | Placeholder art |
| `assets/imported/` | Your converted HoMM3 art and sound (gitignored) |
| `scenes/effects/`, `scripts/effects/` | Damage numbers, flashes, bursts and camera shake |
| `scripts/spells/`, `scripts/allies/`, `scripts/creature_behaviors/` | Spells and their behaviors, your creatures, how enemies move |
| `ui/components/` | The `UIKit` parts every screen is built from |
| `test/` | Unit tests (`unit/`), smoke tests, importer tests and debug scenes |
| `addons/gut/` | The GUT test add-on |
| `tools/` | Asset importer (`importer/`), data validator, rule checker, its allow list and the pre-commit hook |
| `docs/` | Contracts, shared names and feature plans |

## Development

The rules the rule check (`tools/check_rules.py`) holds the code to:

- All content and tuning live in JSON under `data/`, each file with its schema.
- Textures go through `AssetDB`, sound through `AudioDB`, UI through `UIKit`; time comes from `GameClock`, randomness from `Rng`, input from Input Map actions, and cross-system signals go through `Events`.
- The game goes online only for the update check (`UpdateCheck`), once a session after the player says yes or when they press Check Now in Options, and to download an update the player asks for. An installed game updates itself: the release's .exe (its size and SHA-256 from GitHub's `digest` checked) goes into the install's `update/` folder and is started with `--finish-update`; it waits for the old game to close, installs over it as the install screen would, and starts the updated game (`GameUpdates`, `ui/update_finish.gd`). A release can only be installed this way when its .exe keeps the build's name, `H3Survivors-beta-<version>.exe` or `H3Survivors-playtest-<version>.exe`.
- Creatures, projectiles, pickups and effects are pooled; creatures use `SpatialGrid`, not physics bodies.
- No HoMM3 files, or anything extracted from them, are ever committed.

[Contracts](CONTRACTS.md) and [Shared names](SHARED-NAMES.md) list the names other scripts, scenes, tests and data files rely on.

## Terminology

HoMM names are used for ids, code and UI text.

| Term | Meaning |
| --- | --- |
| Hero | Player character |
| Spells | Weapons |
| Secondary skills | Passives |
| Primary skills | Attack, Defense, Spell Power, Knowledge |
| Basic / Advanced / Expert | Levels 1 to 3 |
| Creatures | Enemies and allies, grouped by Town, levels 1 to 7 with base and upgraded versions |
| Allies | Your own creatures fighting beside the Hero: attackers, defenders and support |
| Day / Week / Month | Game time: 7 Days to a Week, 4 Weeks to a Month |
| Experience, level-up | What fallen creatures drop, and what enough of it brings |
| Mana | What casts spells; it fills over time at `mana_regen` |
| Town, buildings, dwellings | What resources are spent on; a dwelling gives a creature |
| Resources | Wood, Mercury, Ore, Sulfur, Crystal, Gems, Gold |
| Defeat / Victory | How a run ends |

In code, a spell's `level` 1 to 3 reads the `basic`, `advanced` and `expert` blocks in order, and a creature's `level` is its tier.

## Data

All content and tuning are JSON files in `data/`. Each has a schema of the same name in `data/schemas/` (`<name>.schema.json`), which is the exact list of fields, types and limits. `tools/validate_data.gd` checks every file against its schema and then checks ids, references, spell behaviors and art; debug builds also check on start. Unknown fields are errors, so a new field goes into the schema too.

A `_meta` block says where the numbers come from (`sources`, `homm3`, `design`, `made_up`, `history`). A `null` field means unverified: leave it `null` rather than guessing. The exception is a field its schema marks `nullMeansNone`, such as a Hero's `starting_spell`.

### Content

What each data file holds is listed once in [CONTRACTS.md](CONTRACTS.md#data-files), and each file's exact fields are in its schema in `data/schemas/`. Only entries with `status` `enabled` are offered in play.

### Adding content

After any of these, run `tools/validate_data.gd`; it names the file and field that is wrong. Art and sound the importer doesn't take yet are lines in [asset_map.json](../tools/importer/README.md#adding-more-assets) (raise its `version`; the game then imports the change on its next start). Without them the game still runs, with plain squares and silence.

**Hero.** Every regular HoMM3 Hero is already listed in `heroes.json`, most with `status` `unused`, which keeps them out of the game. Set it to `enabled` to bring one in (and `locked` if a Prison should free them). A creature, war machine or resource specialty is not built yet, so build it, replace it or remove it first. The classes are already in `classes.json`; `starting_spell` must be an enabled spell (or `null`), `starting_skills` must be in `skills.json`, and `specialty` is optional. Use the HoMM3 name in lower case with underscores as the `id`, and the importer's map sprite and portrait match it. A Hero rides with what their Town has built, or its tier 1 creature; a Town with no creatures in `creatures_h3.json` gives none. New Game's pick window then lets that Hero and their Town be chosen; the others stay greyed.

**Spell.** Every HoMM3 spell is already listed in `spells.json`. Set its `status` to `enabled` and add `description`, `behavior`, `base` and `levels` (copy a spell with the same behavior). `effect` also takes `target` (`creatures` or `hero`). The icon is imported already; the effect and cast sound may need `spell/<id>/effect` or `sfx/spell/<id>` lines in `asset_map.json`. Try it with `give_spell <id>`.

**Spell behavior.** A script in `scripts/spells/behaviors/` that extends `SpellBase`, with `needs()` naming the `base` values it reads, and a line in `SpellManager.BEHAVIORS`. A value no behavior has had before also goes into `$defs` in `spells.schema.json`.

**Secondary skill.** One entry in `skills.json`, with a list of modifiers per level and a line of text per level that repeats its numbers. `stat` must be in `stats.base` of `balance.json`; a stat nothing reads yet needs code. Every class in `classes.json` needs a weight for it, which the HoMM3 skills have.

**Creature.** One entry in `creatures_h3.json` with every stat, using the `id`, level and `upgraded` that its Town's roster in `towns.json` gives it. Map sprites and sounds of all creatures are in `asset_map.json`; as are the `ui/creature_small/` and `ui/creature_big/` portraits. `flags` that do something are `flying`, `ranged` and `undead`. Abilities are given in `abilities.json`; a new kind of ability needs code in `ally_abilities.gd`. Try it with `spawn <creature> <count>`. Creatures of no Town have the `town` `neutral`. Every creature in the file can have a [Week](WEEKS.md) and attack; `week_of <creature>` starts one at once.

**Place on the map.** Read [docs/MAP-OBJECTS.md](MAP-OBJECTS.md) first: the design rules, checklists and pitfalls. In short: one entry in `map_objects.json`. An `effect` `type` that exists already (`give_resources`, `upgrade_allies`, `capture`, `learn_spell`) needs no code: copy an entry and change its numbers. The art is a line in the `ui/map_object/` job of `asset_map.json` (find the DEF in the game's `objects.txt`). Try it with `place <id>`; `places` lists where they lie.

**Kind of place.** A script in `scripts/map_objects/behaviors/` that extends `MapObjectBehavior`, with `problems()` naming the effect fields it needs, and a line in `MapObjectManager.BEHAVIORS`. A field no behavior has had before also goes into `effect` in `map_objects.schema.json`. The base class explains the flow: `visit()` returns the window to show, `answered()` hears the choice, `update()` is for places that act over time, `run_bonus()` adds to what the run gathered.

**Town to build in.** An entry in `buildings.json`, with `village_hall` and `fort` (clicking them opens the Town Hall and the Fort) and dwellings named `dwelling_<level>` and `dwelling_<level>_upgraded`, plus its `town/<town>/` art and `text/town/<town>` in `asset_map.json`. With more than one Town in the file, the Towns screen lists them at the right of its panel and opens on the first.

### Tuning

Tuning is in `balance.json` (gameplay), `progression.json` (Experience and level-ups) and `feel.json` (looks and timing only). What every data file holds is listed once, in [CONTRACTS.md](CONTRACTS.md#data-files).

Distances are in pixels, times in seconds of game time. Where things sit on a window's art is layout and stays in the `ui/` scripts; colors, sizes and fonts of controls come from `ui/homm3_theme.tres`.

[towns.json](../data/towns.json) lists HoMM3's 9 Towns.

The save file is `save/save-0.4.json` in the install folder (`user://save/` when not installed; `user_data/save/` in the checkout when run from Godot, so main and each worktree have their own; up to 0.5.7 it lay loose beside the game, and is moved into `save/` on start): high scores, resources, buildings and freed Heroes. Game 0.4 started it anew: saves of 0.3 and before (`save.json`) don't carry over and are left as they are. Until the first 0.4 save is written, the main menu says so in a message box, once a session. Within 0.4 and later, an older save is carried over where it can be; one that can't is kept as `save-0.4.json.reset.bak` and the game starts afresh. Each time the save or the settings are written, the new file is read back before it replaces the old one, and the file replaced is kept as `.bak` beside it (`save-0.4.json.bak`, `settings.json.bak`): the last save before, one step back. Each start also keeps a copy of the save in `save/backups/`, the last 5 different ones. A save that can't be used is read from `.bak` instead, else from the newest backup, and written again; only with no good copy does the game start afresh. An earlier `.reset.bak` is renamed by its date (`save-0.4.json.reset-<date>.bak`), never replaced. Settings are in `save/settings.json` and carry over between versions. Console: `save_files`.

An installed game keeps both files, and the player's imported art, in its own folder instead (`GameFolder`). The first start of an exported .exe offers to install it: in the default place (`%LOCALAPPDATA%\Programs\H3 Survivors`), in a new `H3Survivors` folder inside the HoMM3 folder, or or in a folder the player picks, with Install and Exit only. Installing puts `h3survivors_install.json` there, carries over the save, settings and imported art, and from then on keeps this session's files there; the .exe is copied in the background (Install turns into Proceed While Installing), and a Desktop shortcut is added if asked (off by default). It never writes into the HoMM3 folder itself, deeper inside it, or into a folder holding other files. Not installed, everything stays in `user://` (`%APPDATA%\Godot\app_userdata\H3 Survivors`). Console: `game_folder`, `install_screen`.

In that folder the player's imported art is kept as two files, `imported-art-<n>.pck` and `imported-sound-<n>.pck` (`ArtPack`), not thousands, so the folder copies quickly. The importer writes loose files, which are packed byte for byte (Godot's own pack format, not compressed) once it is done, read straight from the packs, and deleted, with the unpacked Python and importer. A later import redoes only what changed, and the next pack takes the rest from the last one; the number goes up by one each time, as Godot can't let go of a pack it has opened. The project's own `assets/imported/` stays loose, for the editors and tools. Console: `art_pack`.

## Asset IDs

Art, fonts and imported text are asked of `AssetDB` by id, and sound of `AudioDB`. No script names a file. The ids are listed once, in [CONTRACTS.md](CONTRACTS.md#asset-ids).

Each id is looked up in `assets/imported/`, then `assets/placeholder/`. Missing art is drawn as a square (`get_font` gives null and `get_texts` an empty dictionary), and an unknown sound is silent.

An image is `<id>.png`. An animation is a folder `<id>/` with every frame on one `sheet.png` and a `meta.json` giving each group's `fps`, `anchor` (the pixel that sits on the unit's position), frame `size` and `frames`: per frame `[x, y, w, h, left, top]`, its rectangle on the sheet and where that sits on the frame, so see-through edges and repeated frames are stored once or not at all. The groups are `idle`, `move`, `attack`, `hit` and `death`, with optional directional forms such as `move_down_right`. Which game file each id comes from is in [asset_map.json](../tools/importer/asset_map.json).
