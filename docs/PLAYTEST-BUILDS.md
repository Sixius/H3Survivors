# Playtest builds

How a playtest build differs from the stable game, so the next playtest is made the same way.

## What makes a build the playtest

- project.godot on the playtest's branch: `config/playtest=true` under `[application]` (`GameFolder.PLAYTEST_SETTING`). Every build of that branch is then a playtest; main never sets it.
- The code that reads it: `GameFolder.playtest` (on only in an exported build, so the editor and tests are unchanged unless a test sets it), `ui/install_place.gd`, `UpdateCheck.version_url` and `newer_in`, and `scripts/main.gd` (the install screen's look). It is in main since 0.6.0 (2026-12-15).
- Tests: `test/unit/test_game_folder.gd` (the five `test_the_playtest_*` / `test_a_playtest_*` tests) and `test/unit/test_update_check.gd` (`test_the_playtest_asks_its_own_address`, `test_the_playtest_hears_only_of_newer_playtests`).

## How it installs

- **A stable install found** (where it was last installed, its default folder, its folder in HoMM3): the screen offers "Inside Your Install" first, the folder `Playtest` inside that install. A folder inside a stable install that sits in HoMM3 is allowed too.
- **No stable install:** the usual places, under its own name: "H3 Survivors Playtest" (in HoMM3: "H3Survivors Playtest"), so a later stable install never takes it for itself.
- **Save:** a copy of the stable save (and settings) is carried in only when the playtest has none, so a playtest update keeps its own progress. When an uninstalled playtest left its save in the user folder (`Playtest/save/`), the one with more progress is carried in; the kept one stays there, and is also backed up into its `handover/` when it isn't the one used. Its saves always stay in its own folder (no "Saves inside Game Folder" switch). The stable save is never written.
- **Art:** the stable install's imported art is copied in when the playtest has none; any import (newer art) is done in the playtest's own folder.
- **Kept apart:** its marker says `"playtest": true`; it remembers its install in `user://install_playtest.json`, never the stable's `user://install.json`; before it is installed it works in the user folder's `Playtest` folder, never on a stable save kept in the user folder.
- **Its own update check:** once a session, after the player says yes (the switch is in Options; the answer comes over with the copied settings), it asks `playtest_url` in `data/updates.json` and tells only of a newer playtest, a GitHub release tagged `playtest-<version>`. It never tells of a stable version, and the stable game never hears of a playtest. Playtests up to 0.6.0.13 have no check. An installed playtest can download the newer playtest and update itself (as the stable game does: `docs/DEVELOPMENT.md`).

## Before handing one out

- Try it in an exported build, over a real stable install: Inside Your Install, the save copied, the stable game still starting with its own save.
- `tools/build/build_beta.sh` numbers and tags a playtest build as it does main's (`beta-<version>`): pick a version that won't clash with main's next stable build.

## On GitHub

- A pre-release tagged `playtest-<version>`, with the .exe attached, never marked latest: `gh release create playtest-<version> <exe> --prerelease --latest=false --target main`. The playtest's update check finds it by that tag; `tools\update-check-live.ps1 <older version> -Playtest` shows what it finds.
- Only the newest playtest stays there: the older pre-release and its tag are deleted once the new one is up.

## When the preview goes into main

- Drop `config/playtest=true` from project.godot in the merge (main never sets it). Everything that tells a playtest from the stable game reads that one switch (`GameFolder.playtest`); without it the game checks `version_url` (GitHub's latest release) and updates itself from the release's `H3Survivors-beta-<version>.exe`, the name a release uploads.
- Stable installs up to 0.5.20 can't update themselves: their update note opens the release page, so the first stable with self-update is installed by hand; later ones install themselves.
- Installed playtests built before `PlaytestHandover` hear only of newer playtests, never of the stable release. Later ones know when they are over (below). Release one such playtest before the stable game, and keep its pre-release on GitHub until playtesters have moved over, so older playtests still update to it.
- **Release check for the stable game**, so finished playtests can download it ("Get stable") and not only open its page:
  - a normal release: not a draft, not a pre-release;
  - its tag doesn't start with `playtest-` (`beta-<version>`);
  - the .exe attached is named `H3Survivors-beta-<version>.exe`, and GitHub shows its size and SHA-256 (it does for every upload);
  - its version is at least the one the playtest previews (`0.6.0` for `0.6.0.x`).

  Then run `tools\update-check-live.ps1 <newest playtest version> -Playtest` (e.g. `0.6.0.20`): it must say the playtest is over and name that .exe as the download, not "none".
- **Release notes of the first playtest with the hand-over** (a line to put in them): "When the stable 0.6.0 comes out, this playtest offers to move you over to it and lets you keep your playtest save. If you turned off update checks, install the stable game yourself: it offers your playtest save when it starts."

## When a playtest is over

`PlaytestHandover` (`scripts/playtest_handover.gd`), author's choices 2026-12-14. No version is written in the code:

- A playtest `a.b.c.d` previews the stable game `a.b.c`. It is over once a stable `a.b.c` or later is installed (`find_stable`) or released on GitHub: the newest release in `playtest_url`'s list that is no draft, no pre-release and not tagged `playtest-`. A newer playtest always comes first, so a later playtest (`0.7.0.1`, previewing `0.7.0`) starts a new one, and a finished playtest updates to it.
- **In the playtest**, once a session: "No playtest is currently ongoing." With the stable game installed, OK starts it. With only the release, OK downloads its `H3Survivors-beta-<version>.exe` and installs it over the stable install (`--finish-update`), or with none starts it at its install screen. Before either, both saves (the playtest's and the stable game's, with their settings) are copied into the stable save folder's `handover/<time> <playtest|stable> <version>/`. These copies are never removed. Cancel plays on.
- **In the stable game**, once (`install.json`: `playtest_save_asked`, offered again only when the playtest's save has changed since): if the playtest it ends has a save this version can read, the game asks which save to keep playing: "Playtest save" or "Stable save", each with its progress. The one with more progress (Heroes, Towns, difficulties won, high scores), else the one played last, is suggested and has the focus. Choosing the other one, when the save left behind has progress, warns whose progress is lost and asks again ("Are you sure?"); Go back has the focus and returns to the choice. OK backs up both games' saves and settings into `handover/`, then copies in the playtest's save and settings (a settings file the playtest never wrote leaves this game's). The playtest's install and save stay as they were.
- Then, once per finished playtest (`playtest_shortcuts_asked`, its folder and version, so a later playtest in the same folder is asked again; installed games only): shortcuts on the Desktop, in the Start menu and pinned to the taskbar that start the playtest's .exe may be pointed at this game. The Desktop shortcut "H3 Survivors Playtest" is renamed "H3 Survivors", or removed when one of that name is already there.
- Then, once per finished playtest (`playtest_remove_asked`), while its game isn't running: its folder may go to the Recycle Bin, whole; files in it that aren't the game's are named in the question (`Uninstall.foreign_text`). Its save is first backed up into `handover/`. When Windows can't move it, the question comes again at the next start.
- While a finished playtest's save can be read, Options shows "Playtest Progress" (in Ultimate Prestige's place, or Credits' once Prestige is unlocked), which makes the save offer again. Declining the first offer is not final.
- If installing the stable game over the stable install fails, OK starts the playtest again (`--return-to`), not the old stable game. The old stable game has no hand-over.
- A stable game that needs an import first copies the finished playtest's newest art and sound packs (`ArtPack.take_set`), if their number is past every pack the stable install has. The importer then runs only if the asset map changed since, on top of them.
- Playtest scores count as records: `records_from` stays `0.6.0`.
- Only exported games do this (`PlaytestHandover.enabled`). The debug command `playtest_handover` says where things stand; `playtest_handover again` forgets the answers.
- **To try it by hand:** use an exported stable build with the version the playtest previews, a playtest installed inside a stable install, and a shortcut to the playtest on the Desktop. Start the playtest and choose OK: both saves are backed up and the stable game starts. It offers the playtest's save, then the shortcut, then the playtest folder's removal. For the download path, use `tools\update-check-live.ps1` once the stable release is up.
