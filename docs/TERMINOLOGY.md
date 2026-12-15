# Terminology

The terms made for H3 Survivors. HoMM3's own words are left out, also where this game uses them. The editors' Assets tab shows this list under Terminology, each term with its picture from the game.

One line a term: the name in bold, its names in the code or data in brackets where it has any, then what it means. Numbers stay in `data/`. The picture is taken by the part of `tools/terms_shot.gd` named as the term (Pandora's horde: `pandora_s_horde`); a new term needs one.

## Enemies

- **Mustering** (`spawner.stacks`): waves sending fewer, stronger bodies in place of many creatures. Part of a wave above Normal arrives as Warbands and Warhosts.
- **Warband** (`blue`): five weaker creatures in one body with a blue border.
- **Warhost** (`red`): ten or more weaker creatures in one body with a red border. It grows with the Weeks, the difficulty and Impossible+.
- **Mini boss** (`mini_boss`): the Week's creature upgraded, arriving partway through its Week ("A mighty ... approaches"). Blue border, but a single creature.
- **Boss** (`boss`): the Month's great creature, in its last Week. Gold, pulsing border.
- **Escort** (`enemies.boss.escort`): the Warhosts that come with a boss.
- **Pandora's horde** (`spawner.pandora`): the endless crowd that comes for the rest of a run once Pandora's Box is opened.

## Fighting

- **Defend** (`defend`): how well a stack stops or slows the enemies touching it, weight against weight. A stopped enemy shows its defending pose.
- **Guest** (`add_guest`, `add_week_guest`, `add_spell_guest`): a creature that fights for the Hero for a while only, from a bank, a place or a spell.
- **Molasses** (`shove`): the crowd pressing on the Hero slows their riding.
- **Pressing** (`collision`): the small damage the creatures touching the Hero deal, apart from their blows.
- **One-shot protection** (`cheaty_oneshot_protection`): strong enemies take only part of a very great blow, and show their defending pose.

## The run

- **Impossible+** (`plus`): the tiers above Impossible, each harder than the last.
- **Tavern quest** (`VictoryGoal`, `TavernGoals`): the goal chosen in the Tavern for the next run.
- **Seer's treasure** (`dig_quest`): the buried reward a Seer's Hut sends the Hero to dig up.
- **Artifact hunt** (`ARTIFACT_HUNT`): the hunt with Obelisks in a Town that has its Grail building, with artifacts in place of the Grail.
- **Tactical retreat** (`retreat`): riding home with Town Portal. It ends the run as neither Victory nor Defeat.

## The Town and the endgame

- **Research** (`mage_guild.json`): the Mage Guild's lasting upgrades.
- **Ultimate** (`Ultimate`): the endgame, whose parts open as more Towns get their Grail building.
- **Twinfact** (`ArtifactForge`): two artifacts of one slot forged into one.
- **Quarterfact** (`ArtifactForge`): four artifacts of one slot forged into one.
- **Secondary Hero** (`SecondaryHero`): the second Hero who joins a run in Ultimate Heroes.
- **Prestige** (`prestige`): giving up every unlock for a count on a badge.
