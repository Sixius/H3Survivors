# Asset importer

Converts art, sound and music from your own HoMM3 Complete install into `assets/imported/`, which is gitignored. The install is only read, and must be in English: a translated one is refused before anything is written (`install.english` in `asset_map.json` has the names looked for). Python 3.8 or newer, standard library only.

The game runs this on first start, and again by itself after the map's `version` has gone up, while the menus stay usable. You can also run it by hand from the repo root:

```sh
python tools/importer/import_assets.py import                      # find the install and import
python tools/importer/import_assets.py import --game "D:/HoMM3"    # or point to it
python tools/importer/import_assets.py import --only creature/     # just the jobs for one id prefix
python tools/importer/import_assets.py import --only ui/siege/tower/   # every job with an asset under that id, such as one town's castle
python tools/importer/import_assets.py import --full               # redo every job, changed or not
python tools/importer/import_assets.py import --workers 1          # on one process, e.g. for debugging
```

Only jobs that changed are redone. Each job's fingerprint covers its map entry, the importer's code and the install (its folder and the archives' sizes and dates); a job keeps its last output when the report holds the same fingerprint, nothing of it was missing and all its files are still there. Files the map no longer makes are deleted at the end. A first import takes about 5 seconds on 8 cores, an update usually under one. `--full` redoes everything, for instance after replacing a music file, which the fingerprint doesn't cover.

The work is spread over one process per CPU core, up to 16 (one when fewer than 100 assets are redone). Each worker reads the map itself (sent along, it would hold up the main process while each worker starts), builds the same task list and is handed task numbers, four at a time; jobs of a type in `SLOW_TYPES` (a menu word takes about 3 seconds) go first, one per batch, so they don't hold up the end. The report lists files in map order whichever worker wrote them. Workers quit when the main process is gone, as when the game quits during an import. The progress file is written at most 20 times a second.

Most of the time goes to converting pixels in plain Python, so the image code works on whole rows and runs of pixels (`images.py`), PNGs are packed at zlib level 2 (`PNG_LEVEL`: level 6 takes four times as long for files an eighth smaller), and sounds are decoded by Python's `audioop` where it exists (up to Python 3.12, as the bundled one; later ones use the slower loop in `audio.py`, with the same result). Before changing that code, import to two folders with `--out`, old code and new, and compare the pixels.

The game can keep using the old art meanwhile: each file is written beside its place and then swapped in, and the old report stays until the new one replaces it at the end.

`--only` rewrites what the matching jobs make, changed or not, and leaves the rest alone. A job is matched by its `id`, `id_prefix`, `def` or else its `type` (such as `sounds`), or by any of its items' ids (with the job's `id_prefix`), so jobs without a name of their own can be picked too, such as one town's `sprites` and `kitbash` jobs. Patterns take `*` and `?`, and one ending in `/` matches everything starting with it. A matched job is redone whole. A pattern that matches none is an error. The report keeps the last full import's map version, so the game still offers to import after the map has changed. Only an import without `--only` removes files the map no longer makes.

`--previous REPORT` is for the game's own imports (see `ArtPack`): the last import's report, whose files the game keeps in its art packs, not in `--out`. Unchanged jobs count as done without their files being there, so only what changed is written.

`assets/imported/import_report.json` lists what was imported, every id that could not be resolved, how many assets this run redid (`redone`), and per job fingerprint the files and missing ids it made (`jobs`).

## Siege castle previews

For kitbashing a new town's castle without the game or an import. Both read the install directly; pictures go to `assets/imported/siege_preview/` (gitignored, as they hold game art).

```sh
python tools/importer/import_assets.py preview tower                          # the whole castle, as siege.json lays it
python tools/importer/import_assets.py preview tower --shooters --gate-open   # with the tower shooters and lowered bridges
python tools/importer/import_assets.py preview tower --state destroyed --sections bottom --box 500,420,180,200 --zoom 3
python tools/importer/import_assets.py preview castle --courtyard             # over the battle background
python tools/importer/import_assets.py repeat sgtwwa11.pcx                    # where a slanted wall repeats
```

`preview` draws a town's pieces from `data/siege.json` (its `towns` entry laid over the rest, as the game does) at their battlefield spots and mirrored across `mirror_x`: flat pieces first, the rest in their listed order, then with `--shooters` the town's shooter in each tower, cut at `cut`, with its covers. Pictures are made by the map's own `sprites`, `kitbash` and `image` recipes, so an edited recipe shows on the next run. `--state` sets how the breakable sections look (only those in `--sections`, if given); `--box` is a battlefield area `x,y,w,h`; `--zoom` enlarges each pixel; `--out` writes elsewhere. `--courtyard` lays the whole battle background, not only the part inside the walls the game draws.

`repeat` compares a sprite PCX with itself shifted (`--dx`, `--dy` ranges, `--box` to limit the area) and lists the best shifts by colour difference, then draws the first `--show` of them run on three times, side by side. The score alone can't tell a wall's repeat from half of it (merlons repeat twice as often as stones; Castle's 18, 27 and 9, 13 score the same), so choose by eye. It prints the `paste` step for the best one.

```sh
python tools/importer/import_assets.py faults rampart                         # gaps, straight cuts, copies and mirrored parts
```

`faults` lists what tends to look wrong in a kitbashed castle, each with its `--box` for `preview`, and draws frames round the places: ground shut in between wall and moat (`gap`), a flat piece's edge running dead level or upright (`straight cut`), and a part seen again within 130 px, as it is (`copy`) or turned left to right (`mirror`). It lists only what reaches below row 505, where the kitbashing begins; `--all` adds HoMM3's own part, which has some too. `--state destroyed` looks at the breached walls. It points at places; whether they show is for the eye, and a straight edge inside a breach shows only in `preview --state destroyed --sections bottom`.

### Bending a moat

The `bend` step ([moat_bend.py](moat_bend.py)) makes a castle's `moat`, `bank`, `bottom_moat` and `bottom_bank` from the side moat alone. The moat's outer edge, smoothed, is a path; the new stretch has a path down the slope, round an arc and level along the closing wall, and each of its pixels is the old one at the same distance in from the edge. Stretches of the old moat follow one another, each cut to the one before where the two differ least, and one used just before is avoided. The bottom is one picture (`whole` in `siege.json`), so nothing in it is mirrored.

All settings are battlefield pixels, under the job's `shared` so the four pictures agree:

| Setting | Meaning |
| --- | --- |
| `layers` | the moat's and the bank's PCX, each with its spot |
| `rows` | the rows the outer edge is followed over; `edge` the layers it is read from (default all); `smooth` how many rows either side it is evened over (70) |
| `join` | the row where the new stretch begins; its cut lies in the `overlap` (36) below it, which must be above HoMM3's last row, 555 |
| `from` | the rows the stretches are taken from (leave the gate's kink out); `piece` their greatest length (190) |
| `outside`, `width` | how far out and in from the edge the moat reaches |
| `bottom`, `bend` | the outer edge's row along the bottom, and the corner's radius |
| `seam_x`, `mirror_x` | where the side's picture ends and the bottom's begins, past the bend |
| `fill`, `fill_from` | where ground shows that far in, the moat from so many pixels further out, tried in turn |
| `inner` | for a bank with rocks at the wall's foot too, which run straight on instead of bending: `from` (how far in they begin), `step` (the shift their rows repeat at), `last_row` (the first row not used), `until` (the point they end at, behind the tower) |
| `water` | patches of unturned water that refill the turned one: `boxes`, `blend`, `row_step` (how far on in the list each row begins), `from` (the point they are counted from) |

The step itself has `layer`, `corner` (the canvas's top left) and `part`: `side`, `bottom`, or `all` for a `fade_away` mask.

For a new castle: copy a Town's settings, raise or lower `bottom` until the wall's foot is covered, run `faults`, then look at the breached wall.

## Adding more assets

First find the file in the game, then add it to `asset_map.json`.

```sh
python tools/importer/import_assets.py list "*.def"                          # browse the archives
python tools/importer/import_assets.py extract cprsmall.def --out D:/browse  # look at one
```

`extract` writes PNG frames (named `<group>_<frame>`) for DEF files, PNG for PCX, playable WAV for sounds, and everything else unchanged, including videos. Extract outside the project, so game files can't be committed.

Raise `version` in `asset_map.json` after a change, so the game imports again on its next start; only the changed jobs are redone.

### Job types

| `type` | Takes | Writes |
| --- | --- | --- |
| `animations` | `id_prefix`, `groups`, `fps`, `own_crop` (groups cropped round their own frames, anchored at the same point, so the others keep their shared crop), `items: {name: {def, sound?, sounds?, groups?, launch_row?}}`, `launch_table` (with `launch_row`), `sound_prefix`, `sound_suffixes: {action: suffix}` | `<id>/sheet.png`, `<id>/meta.json` (with `launch_row`: the shooter's `launch` points and `climax` frame from CRANIM.TXT), `<id>.png`, creature sounds `<sound_prefix><name>/<action>.wav` from `<sound><suffix>.wav`, or from `sounds: {action: sound name}` where that names another (the Sounds editor tab writes it) |
| `heroes` | `table`, `groups`, `fps`, optional `anchor: [x, y]`, `classes: [{class, def, code, first_hero, first_portrait}]` | Per hero: rider animation as `hero/<name>`, portrait as `hero/<name>/portrait` |
| `named_icons` | `def`, `table` (a game text file whose first column names the icons) | One `<id>.png` per name |
| `frames` | `def`, `items: {id: frame number}`, optional `trim`, `player_color` | `<id>.png` |
| `scenery` | `table` (the object table), `prefix`, `id_prefix`, `tile`, `family_size`, `fps`, `terrain_order` (the editor mask's terrains, in order), `terrains`, `kinds: {kind: [object classes]}` | Map scenery found in the table: the first frame of each piece as `<id_prefix><def name>.png` (and, for animated pieces, all frames as the animation `<id_prefix><def name>/` at `fps`), and `<id_prefix>catalog.json` with each terrain's pieces: kind, set, size and the tiles each covers |
| `menu_words` | `backdrop`, `pressed_shift`, `buttons: {DEF: [x, y] on the backdrop}`, `letters: {letter: {def, box, erase?}}`, `words: [{def, word, top, id}]` | Main-menu buttons with another word in letters cut from the other buttons: `<id>_normal.png`, `<id>_pressed.png`, `<id>_hover.png` |
| `fonts` | `items: {id: FNT name}` | A bitmap font as `<id>.fnt` and `<id>.png` |
| `layers` | `items: {id: DEF name}`, `fps` | Every frame on the DEF's whole canvas, laid over frame 0 as the game draws them (some DEFs store only the moving part after frame 0), for scene pieces: `<id>/sheet.png`, `<id>/meta.json`, `<id>.png` |
| `effects` | `items: {id: {def, fps, anchor?: "bottom", anchor_at?: [x, y] in the DEF's frame, rotate?, trim? (cuts off the empty border the frames share), player_color?, shift_hues?: {from: [low, high], to} in degrees (palette colors in that hue range get the new hue)}}` | `<id>/sheet.png`, `<id>/meta.json`, `<id>.png` |
| `tiles` | `def`, `frames`, `columns`, optional `palette_cycle: [[first, length], ...]`, `shadow_colors: [palette entries]` | The frames in a grid as one `<id>.png`, the `shadow_colors` drawn as a shadow's edge (marker colours left over in the art); with `palette_cycle` (HoMM3's turning palette entries, as on water and lava) also `<id>_<n>.png` for each later step until it repeats |
| `cycled_frames` | `def`, `id_prefix`, optional `palette_cycle` and `fps` | Each DEF frame as `<id_prefix><frame>.png`; with `palette_cycle`, also the animation `<id_prefix><frame>/` of its steps at `fps` (rivers) |
| `video` | `items: {id: SMK name}` (Smacker 2, from the video archives; `smacker.py`) | `<id>/sheet.png`, `<id>/meta.json`: every frame as one `idle` group at the video's speed |
| `keyed` | `key: [r, g, b]`, `items: {id: PCX name}` | `<id>.png` with that color see-through |
| `sprites` | `items: {id: PCX name}` | `<id>.png` with the sprite marker colors see-through and shadow |
| `kitbash` | `items: {id: {base: PCX name and/or size: [w, h] (the base sits top left on a larger canvas); steps}}`. Steps, in order: `paste` (`source`, `box`, `at`, optional `turn` quarter turns clockwise and `flip`), `stack` (`source`, `boxes` laid one under another to the bottom, `at`), `shade_round` (`columns`, `rows`, `light` -1 left to 1 right, `dark`), `round_foot` (`columns`, `sag`), `erase` (`boxes`), `retexture` (`source`, `boxes` taken in turn, `blend`, `area`: keeps the shape, refills the colors), `settle` (`area`, `line`, `ramp`, `smooth`: lowers each column onto one line), `fade_away` (`mask`: `base` and/or `steps` built on a canvas of the same size, `full`, `fade`: keeps the picture within `full` pixels of the mask and fades it out over the next `fade`), `bend` (a moat run on round the castle's corner: "Bending a moat" above). A step's `shared` names settings in the job's own `shared`, laid under it | `<id>.png` put together from pieces of sprite PCXs, for art the game never drew |
| `texts` | `id`, `tables: {file: {key: row}}` | `<id>.json` with each row's description |
| `level_texts` | `id`, `source` (a table with Basic, Advanced and Expert text columns), `items: {key: name}` | `<id>.json` with each name's three texts |
| `program_icon` | `id`, `source` (a program in the install, such as `Heroes3.exe`) | Its largest icon as `<id>.png` (the window's icon) |
| `document` | `id`, `key`, `source` (a game text file) | The whole text as `<id>.json` under `key` |
| `image` | `id`, `source` (PCX), optional `crop: [x, y, w, h]`, `clear_from: [x, y]` (empties the black area there), `clear_tile: {fill, at, box, within}` (empties the bare leather in `box`), `player_color` | `<id>.png` |
| `window_frame` | `def` with border pieces, `fill` (or `size`, for the border alone round a see-through middle that wide), `margin`, optional `fill_like: {source, box, at}` (the fill in that window's colours) | Nine-slice `<id>.png` |
| `recolored_tile` | `fill`, `source` (a PCX painted from it), `box` (a bare part of it), `at` | The whole `fill` in the colours of `source` |
| `blank_buttons` | `def`, `fill`, `margin`, `box` (a bare part), `items: {id: [frame, at]}` | Nine-slice buttons without their word or sign |
| `bevel` | `fill`, `margin`, `brightness`, `edge`, `border` | A nine-slice button or panel with the whole `fill` inside its `margin`, so it repeats without a seam |
| `sounds` | `items: {id: sound name}` | `<id>.wav` |
| `music` | `items: {id: MP3 name}` | `<id>.mp3` |

The `margin` of `window_frame` and of `bevel` must be the `UIKit` margins in `ui/homm3_theme.tres`.

HoMM3 painted its windows, brown and blue, from one 256x256 leather tile, `diboxbck.pcx`, each from another place in it. `at` is the tile's pixel in the picture's top left corner; with it the leather can be run on exactly where a box is covered or a window grows.

For a new kind of asset, add a function to `converters.py` with `@converter("name")` and use that name as a job `type`.

## Files

| File | Role |
| --- | --- |
| `import_assets.py` | Command line, install detection, worker processes, report |
| `asset_map.json` | Our ids mapped to game file names. The only place game names belong |
| `converters.py` | One function per job type |
| `archives.py` | `.lod`, `.snd` and `.vid` readers |
| `images.py` | DEF and PCX decoders, PNG writer |
| `relettering.py` | New words on main-menu buttons, for `menu_words` |
| `siege_preview.py` | Siege castle previews and the repeat finder, for `preview` and `repeat` |
| `moat_bend.py` | The `bend` step |
| `siege_faults.py` | What `faults` looks for |
| `audio.py` | ADPCM to PCM |

## Limits

- **Horn of the Abyss:** its art and sound are never imported or used, by request of its makers; the map has no jobs for it.
- **Videos:** not converted, and not planned. `extract` can still unpack them.

The format notes are at the top of each reader. The DEF decoder follows [VCMI](https://github.com/vcmi/vcmi)'s `CDefFile.cpp`.
