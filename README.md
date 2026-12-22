# H3 Survivors

A Survivors-like built on Heroes of Might and Magic III (HoMM3): its Heroes, Towns, creatures, Spells and skills, in a run where the land throws ever more creatures at you.

> Unofficial fan project, not affiliated with or endorsed by Ubisoft. Heroes of Might and Magic and Might and Magic are trademarks of Ubisoft Entertainment; all other names belong to their owners. No game files are included: the game converts art and sound from your own copy of HoMM3 Complete.

## The game

Pick a Town and a Hero, and survive 84 Days (about 15 minutes) as the Weeks bring stronger creatures. Your Spells strike on their own; you move, pick up what the fallen leave and choose at each level-up, with HoMM3's odds for skills and Spells.

- **9 Towns and 119 Heroes,** each with their specialty and starting Spell
- **All 141 creatures** as enemies, in Weeks, waves and as bosses, and your own creatures fighting beside you
- **Spells and skills** at Basic, Advanced and Expert; artifacts, morale and luck, war machines
- **Map places** to visit: mines, shrines, creature banks, the Prison and the Grail
- **Sieges:** a castle on the map, in the style of one of the 9 Towns, with its walls, moat and garrison; take it for gold and artifacts
- **Victory goals** from the Tavern, such as raiding creature banks or capturing a Town, beside surviving or in place of it
- **Between runs,** spend what you found on your Town: buildings, dwellings, the Mage Guild and more
- **5 difficulty levels**
- **Keyboard and mouse, or a gamepad**

![Month 1: Orrin's army meets a wave of undead](docs/screenshots/run_early.png)

![Month 2: deep in the horde, with a Hydra boss closing in](docs/screenshots/run_horde.png)

![Castle, built up](docs/screenshots/town_castle.png)

The screenshots show HoMM3's art as the game converts it from your copy; it is not part of this repository's licence.

It is in beta: a run plays from start to finish, and parts are still to come. What is built and what is next: [docs/PROJECT-STATUS.md](docs/PROJECT-STATUS.md).

## Playing

You need Windows and your own copy of **Heroes of Might and Magic III Complete** (for example from GOG), in English: other languages can't be imported yet. Nothing else: the game carries what it needs.

1. Download the latest build from [Releases](https://github.com/Sixius/H3Survivors/releases) and start it.
2. On first start it offers to install itself, then asks for your HoMM3 folder and converts its art, sound and music. This takes a few minutes; you can look round the main menu meanwhile.
3. Updates: the game can check for a new version once a session, if you let it. When an update changes the art, it imports again by itself, redoing only what changed.

## Controls

| Action | Keyboard | Gamepad |
| --- | --- | --- |
| Move and navigate menus | WASD or arrows | Left stick or D-pad |
| Confirm | Enter or Space | A |
| Cancel | Escape | B |
| Move the pointer | Mouse | Right stick |
| Click | Left mouse button | Right trigger |
| Information on what is pointed at (hold) | Right mouse button | Left trigger |
| Information on what is selected (hold) | I | Y |
| Hero screen (in a run; or click the portrait) | H | Back |
| Spell Book (in a run) | B | X |
| Puzzle map (in a run; or click the Obelisk on the panel) | G | LB |
| Dig (in a run) | Space | RB |
| Choose, Reroll, Banish (level-up) | E or F, R, T | A, LB, RB |
| Buy at once, without the window (hold, in a Town) | Ctrl | LB |
| System Options (pause) | Escape or P | Start |
| Fullscreen | F11 | |
| Hero riding directions on/off | F2 | |
| Debug overlay | F3 | |
| Debug console (type `help`) | F4 or the key left of 1 | |

Most keys and gamepad buttons can be changed under Options, Keys.

## Running from source

Open `project.godot` in [Godot](https://godotengine.org/) 4.7 and press F5; the importer needs Python 3.8 or newer there. Checks, tools, the data formats and how to add content: [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md).

## HoMM3 content and copyright

No HoMM3 game files, or anything extracted from them, belong in this repo, apart from the README's screenshots (`docs/screenshots/`). Only placeholder art will ship. Real art and sound are converted locally from your own copy into `assets/imported/`, which is gitignored. Only stats and names, entered by hand, may come from HoMM3 sources.

## Kitbashed art

The game needs a few pictures that HoMM3 doesn't have. They are kitbashed: put together from pieces of HoMM3's own pictures. Nothing is drawn by hand or by AI. The importer does this on your PC as it converts your copy of HoMM3.

**Siege castles.** In HoMM3's siege battles, the bottom of the screen cuts the castle off. In this game the whole castle stands on the map, so its bottom corners and bottom wall had to be added.

![Castle's bottom-left corner: in HoMM3 (left) and in this game (right)](docs/screenshots/siege_kitbash.png)

This is the same castle taken apart. **Gold** outlines mark HoMM3's originals. **Blue** outlines mark the parts that were added. Each one is a copy of a piece of the original: the dashed blue line with the same number shows where it was copied from.

![Castle taken apart: the original in gold, the added parts in blue, and arrows from each place copied to its copy](docs/screenshots/siege_exploded.png)

1. **Tower:** HoMM3 shows only the top of this tower. The rest is copied from the castle's top wall (1a and 1b are stones, 1c is the pale edge at the foot) and darkened towards the sides so the tower looks round. In the other eight Towns it is copied from the tower at the top of the castle.
2. **Side wall:** the wall stopped too early, so its last piece is repeated until it reaches the foot of the tower.
3. **Bottom wall:** a copy of the castle's top wall.
4. **Moat:** three pieces of the side moat and its stones (4a to 4c), continued around the corner and along the bottom wall. 4b is bent to go round the corner, because HoMM3 has no corner piece. Tower's castle has no moat, so it needs none.

**Main menu.** HoMM3 has no Towns or Options button. They are made from its Load Game and Credits buttons, with the words replaced. The new letters are copied from HoMM3's other menu buttons: the N and W, for example, come from New Game.

![HoMM3's Load Game and Credits buttons (left) and the Towns and Options buttons made from them (right)](docs/screenshots/menu_kitbash.png)

The recipes are the `kitbash` and `menu_words` jobs in [tools/importer/asset_map.json](tools/importer/asset_map.json), and [the importer's README](tools/importer/README.md#job-types) explains their steps.

## Thanks

- [VCMI](https://vcmi.eu), the open-source HoMM3 engine, used for inspiration.
- [Horn of the Abyss](https://h3hota.com), for balance ideas.
- New World Computing and 3DO, who made Heroes of Might and Magic III.

## Made with AI

The code is written with [Claude Code](https://claude.com/claude-code) under human direction and review.

AI is not used to make art, sound or music. The game's pictures, sound and music are HoMM3's own, converted from your copy. The few stand-in pictures in this repository are plain shapes drawn by a script ([tools/make_placeholder_ui.py](tools/make_placeholder_ui.py)), and the game's icon is Lorc's "Crenulated shield" from game-icons.net (see below).

## Licence

H3 Survivors is free software: you can share and change it under the [GNU General Public License, version 3](LICENSE), or (at your option) any later version. It comes with no warranty.

That covers this game's own code and data only. Heroes of Might and Magic III's art, sound, music and text are not part of it and stay the property of their owners; the game reads them from your own copy.

The game is built with other people's work, which keeps its own licence. [THIRD-PARTY.txt](THIRD-PARTY.txt) has their copyrights and licence texts; released builds carry it and `LICENSE`, and write both beside the installed game.

| Part | Licence | Licence text |
| --- | --- | --- |
| [Godot Engine](https://godotengine.org), and the parts it is made of | MIT (its parts: MIT, BSD, zlib, Apache and others) | [THIRD-PARTY.txt](THIRD-PARTY.txt); every part's notice at the end of the game's Credits and in [Godot's COPYRIGHT.txt](https://github.com/godotengine/godot/blob/master/COPYRIGHT.txt) |
| Hyllian's xBR-lv2 shader (Options' HD scaling) | MIT | [THIRD-PARTY.txt](THIRD-PARTY.txt), [ui/screen_xbr.gdshader](ui/screen_xbr.gdshader), the Credits |
| [VCMI](https://vcmi.eu)'s data tables: terrain edge frames, siege and Town screen spots, map places' sounds and flag colours | GPL, version 2 or later (used under version 3) | [THIRD-PARTY.txt](THIRD-PARTY.txt), the Credits |
| ["Crenulated shield"](https://game-icons.net/1x1/lorc/crenulated-shield.html) icon by Lorc, recoloured (the game's icon) | [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/) | [THIRD-PARTY.txt](THIRD-PARTY.txt), the Credits |
| [Python](https://www.python.org), which runs the art importer | Python Software Foundation License | `LICENSE.txt` inside the build's Python, [python.org](https://docs.python.org/3/license.html) |
| [GUT](https://github.com/bitwes/Gut), the test framework | MIT | [addons/gut/LICENSE.md](addons/gut/LICENSE.md) |
| GUT's fonts (Anonymous Pro, Courier Prime, Lobster Two) | SIL Open Font License 1.1 | [addons/gut/fonts/OFL.txt](addons/gut/fonts/OFL.txt) |
