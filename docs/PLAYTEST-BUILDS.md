# Playtest builds

How a playtest build differs from the stable game, so the next playtest is made the same way. Owner's choices, 2026-12-06 (first used for the 0.6 rebalance on branch `preview-0.6.0`).

## What makes a build the playtest

- project.godot on the playtest's branch: `config/playtest=true` under `[application]` (`GameFolder.PLAYTEST_SETTING`). Every build of that branch is then a playtest; main never sets it.
- The code that reads it: `GameFolder.playtest` (on only in an exported build, so the editor and tests are unchanged unless a test sets it), `ui/install_place.gd`, `UpdateCheck.can_check`, `OptionsData.state`, and `scripts/main.gd` (the install screen's look). It was built on `preview-0.6.0` in commits 113e1ef and eb66d44; a playtest from another branch needs those brought over first (git cherry-pick) if the branch lacks them.
- Tests: `test/unit/test_game_folder.gd` (the five `test_the_playtest_*` / `test_a_playtest_*` tests) and `test/unit/test_update_check.gd` (`test_the_playtest_never_checks`).

## How it installs

- **A stable install found** (where it was last installed, its default folder, its folder in HoMM3): the screen offers "Inside Your Install" first, the folder `Playtest` inside that install. A folder inside a stable install that sits in HoMM3 is allowed too.
- **No stable install:** the usual places, under its own name: "H3 Survivors Playtest" (in HoMM3: "H3Survivors Playtest"), so a later stable install never takes it for itself.
- **Save:** a copy of the stable save (and settings) is carried in only when the playtest has none, so a playtest update keeps its own progress. Its saves always stay in its own folder (no "Saves inside Game Folder" switch). The stable save is never written.
- **Art:** the stable install's imported art is copied in when the playtest has none; any import (newer art) is done in the playtest's own folder.
- **Kept apart:** its marker says `"playtest": true`; it remembers its install in `user://install_playtest.json`, never the stable's `user://install.json`; before it is installed it works in the user folder's `Playtest` folder, never on a stable save kept in the user folder.
- **No update check:** it never goes online or asks, and Options hides "Check for updates" (the releases it would read are the stable game's).

## Before handing one out

- Try it in an exported build, over a real stable install: Inside Your Install, the save copied, the stable game still starting with its own save.
- `tools/build/build_beta.sh` numbers and tags a playtest build as it does main's (`beta-<version>`): pick a version that won't clash with main's next stable build.
