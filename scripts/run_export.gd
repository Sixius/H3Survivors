class_name RunExport
extends RefCounted
## Writes the runs SaveData keeps (the High Scores and the Recent Runs, each
## with its RunLog) to a JSON file in the game's exports folder, to balance
## the game from, and opens that folder for the player. Nothing leaves the computer.

## 2: player, a random id for this computer's exports.
## 3: progress' ultimate.
const FORMAT := 3
const FOLDER := "exports"
## Holds the id, in the exports folder.
const PLAYER_FILE := "player-id.txt"

## A folder used in place of the exports folder when set (an absolute path): the
## smoke tests write into their own run's folder, so runs at the same time don't
## meet in one file.
static var folder_override := ""
const NOTE := "H3 Survivors run data, for balancing. player: a random id made on this computer, to tell " \
		+ "files from several players apart; it says nothing about who they are. runs: the last runs, newest " \
		+ "first; each run's log holds its settings, the Hero's build at the start and the end, ultimate (Grail " \
		+ "buildings, unlocks, Prestige and the Secondary Hero as it began; Twinfacts, Quarterfacts, Ultimate " \
		+ "skills, spells and Upgrades used; wishes: the places a Market of Wishes became; moved_from after a " \
		+ "Town Portal), picks (taken and offered), kills by creature, hurt by source (contact/<creature>, shot/<creature>, moat, mine), " \
		+ "last_hits before the end, weeks, and days (one sample as each Day ends; dealt, hurt, healed, " \
		+ "experience and kills add up over the run; hit_points_low is the Day's lowest). Each log names its " \
		+ "game_version and format. A run with left (quit or restart) was given up from System Options. " \
		+ "Since log format 3: healed_by and experience_by (by source), casts (per spell: casts, mana spent, " \
		+ "full_seconds holding its whole cost without casting), bosses (lived: seconds; hero_hurt: lost " \
		+ "meanwhile, from anything), picks' passed (offers drawn again or banished), redraws, banished, " \
		+ "artifacts_found and visits (with their Day), and each week's dealt_by (by source). " \
		+ "Since log format 5: ultimate's secondary_hero and wishes. Since log format 6: pandora (opened, " \
		+ "the Day it was opened, 0 while shut, and score_mult). Since log format 7: creatures in hurt, " \
		+ "last_hits and hurt_by are named <id>/<kind> when not plain (boss, mini_boss, blue or red stack, " \
		+ "guard of a creature bank, garrison of a besieged castle), collision/<creature> splits being crushed " \
		+ "by who pressed, spawned and slain count each creature and kind that came and died, and each " \
		+ "week's hurt_by is what the Hero took that Week, by source. progress: what this computer has now, " \
		+ "with ultimate as it stands (Grail buildings, unlocks, Prestige). " \
		+ "Runs from before the log existed have none."


## A random id for this computer's exports, made once and kept in the exports
## folder, so files from several players can be told apart. It is drawn from
## nothing about the player or the computer.
static func player_id() -> String:
	var folder := folder_path()
	var file_path := folder.path_join(PLAYER_FILE)
	var id := FileAccess.get_file_as_string(file_path).strip_edges() if FileAccess.file_exists(file_path) else ""
	if id.is_empty():
		id = Crypto.new().generate_random_bytes(8).hex_encode()
		DirAccess.make_dir_recursive_absolute(folder)
		var file := FileAccess.open(file_path, FileAccess.WRITE)
		if file != null:
			file.store_string(id)
			file.close()
	return id


## What the file holds.
static func data() -> Dictionary:
	var towns := {}
	for town: String in SaveData.towns_unlocked():
		towns[town] = SaveData.built(town)
	return {"format": FORMAT, "note": NOTE, "player": player_id(),
			"game_version": String(ProjectSettings.get_setting("application/config/version", "")),
			"exported": Time.get_datetime_string_from_system(),
			"progress": {"towns": towns, "heroes_freed": SaveData.heroes_freed(),
					"resources": SaveData.resources(),
					"ultimate": {"grail_buildings": Ultimate.grail_buildings(), "prestige": SaveData.prestige(),
							"unlocked": Ultimate.unlocked().map(func(entry: Dictionary) -> String: return entry["id"])}},
			"high_scores": SaveData.high_scores(), "runs": SaveData.recent_runs()}


## The exports folder, inside the H3 Survivors folder: the install folder of an
## installed game, the project folder when run from Godot, else Godot's user folder.
static func folder_path() -> String:
	if not folder_override.is_empty():
		return folder_override
	if not GameFolder.is_installed() and not OS.has_feature("template"):
		return ProjectSettings.globalize_path("res://").path_join(FOLDER)
	return GameFolder.path(FOLDER)


## Opens the exports folder in the system's file browser. Not in headless runs (tests).
static func open_folder() -> void:
	if DisplayServer.get_name() == "headless":
		return
	OS.shell_open(ProjectSettings.globalize_path(folder_path()))


## Writes the file, opens its folder, and returns its path, or "" when it couldn't be written.
static func write() -> String:
	var folder := folder_path()
	DirAccess.make_dir_recursive_absolute(folder)
	var stamp := Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	var file_path := folder.path_join("runs-%s.json" % stamp)
	var file := FileAccess.open(file_path, FileAccess.WRITE)
	if file == null:
		push_error("RunExport: cannot write %s (%s)" % [file_path, error_string(FileAccess.get_open_error())])
		return ""
	file.store_string(JSON.stringify(data(), "\t"))
	file.close()
	return file_path
