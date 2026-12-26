class_name RunExport
extends RefCounted
## Writes the runs SaveData keeps (the High Scores and the Recent Runs, each
## with its RunLog) to a JSON file in the game's exports folder, to balance
## the game from, and opens that folder for the player. Nothing leaves the computer.
## Each export holds only the Recent Runs begun after the last one exported
## from this folder, so files sent one after another don't repeat runs.

## 2: player, a random id for this computer's exports.
## 3: progress' ultimate.
## 4: since; only the runs begun after it; no history beside a log; no indents.
const FORMAT := 4
const FOLDER := "exports"
## Holds the id, in the exports folder.
const PLAYER_FILE := "player-id.txt"
## Holds when the newest run exported began, in the exports folder.
const SINCE_FILE := "last-export.txt"

## A start time before every run's.
const EARLIEST := "0000-00-00T00:00:00"
## How many runs the last file written holds.
static var written_runs := 0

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
		+ "week's hurt_by is what the Hero took that Week, by source. Since log format 8: enemy_abilities " \
		+ "(hatred added, effects landed, what each ability did). Since log format 9: siege_fight (the Day " \
		+ "the garrison woke, its size, AI value and top level, seconds near the castle and Hit Points lost " \
		+ "there, took: seconds from waking to taken), bank_fights (each bank's level, guards' AI value, " \
		+ "seconds awake, Hit Points lost meanwhile, beaten), slowed (seconds the Hero was slowed by enemies " \
		+ "and the average share of speed taken, in all, by shoving through them and by their abilities), " \
		+ "mana (regenerated, and wasted on full meters by spell), and each week's slowed_seconds, " \
		+ "slowed_average, held_average and held_peak (enemies slowed by the Hero's creatures), " \
		+ "alive_at_end and heads_at_end (enemies on the field as the Week ended, sleeping bank guards left out: a stack one body, or all its creatures). " \
		+ "Since log format 10: each week's defend, by tier: the army stack's creature, its average count and " \
		+ "need (the creatures it would take to stop every enemy in its Defend's reach that may be stopped), " \
		+ "peak need, and samples (half seconds a crowd was in reach). " \
		+ "Since log format 11: days holds every Day of the first Week and of the last 28 Days before the " \
		+ "end, and between them each Week's last Day and the Day of the lowest Hit Points. " \
		+ "since: runs begun after this were exported (the earlier ones went in an earlier file; \"\" for all); " \
		+ "a run with a log has no history (the log's days hold it). " \
		+ "progress: what this computer has now, " \
		+ "with ultimate as it stands (Grail buildings, unlocks, Prestige). " \
		+ "Runs from before the log existed have none."


## What of NOTE tells of Ultimate, left out while hides_ultimate().
const ULTIMATE_NOTES: Array[String] = [
	" ultimate (Grail buildings, unlocks, Prestige and the Secondary Hero as it began; Twinfacts, Quarterfacts, Ultimate "
			+ "skills, spells and Upgrades used; wishes: the places a Market of Wishes became; moved_from after a "
			+ "Town Portal),",
	"Since log format 5: ultimate's secondary_hero and wishes. Since log format 6: pandora (opened, "
			+ "the Day it was opened, 0 while shut, and score_mult). ",
	", with ultimate as it stands (Grail buildings, unlocks, Prestige)",
]


## Whether the file leaves Ultimate out: none of it was ever unlocked in this
## save, and nothing may hint at it before.
static func hides_ultimate() -> bool:
	return Ultimate.unlocked().is_empty() and SaveData.prestige() <= 0


# A run's log without what tells of Ultimate, all of it empty while it is locked.
static func _without_ultimate(run_log: Dictionary) -> Dictionary:
	var shown := run_log.duplicate()
	for part: String in ["ultimate", "pandora"]:
		shown.erase(part)
	for part: Array in [["settings", "town_portal_cancel"], ["data_md5", "ultimate"]]:
		if shown.get(part[0]) is Dictionary:
			shown[part[0]] = (shown[part[0]] as Dictionary).duplicate()
			shown[part[0]].erase(part[1])
	return shown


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


## What the file holds: the runs begun after since ("" for every run), a
## run with a log without its history (the log's days hold the same and more).
static func data(since := "") -> Dictionary:
	var towns := {}
	for town: String in SaveData.towns_unlocked():
		towns[town] = SaveData.built(town)
	var note := NOTE
	var progress := {"towns": towns, "heroes_freed": SaveData.heroes_freed(), "resources": SaveData.resources()}
	if hides_ultimate():
		for told in ULTIMATE_NOTES:
			note = note.replace(told, "")
	else:
		progress["ultimate"] = {"grail_buildings": Ultimate.grail_buildings(), "prestige": SaveData.prestige(),
				"unlocked": Ultimate.unlocked().map(func(entry: Dictionary) -> String: return entry["id"])}
	return {"format": FORMAT, "note": note, "player": player_id(),
			"game_version": String(ProjectSettings.get_setting("application/config/version", "")),
			"exported": Time.get_datetime_string_from_system(),
			"progress": progress,
			"high_scores": SaveData.high_scores(), "since": since, "runs": runs_since(since)}


## The Recent Runs begun after since, newest first; "" for all of them. A run
## from before the log existed has no start time and goes only with all.
static func runs_since(since: String) -> Array:
	var runs := []
	var hides := hides_ultimate()
	for run: Dictionary in SaveData.recent_runs():
		var run_log: Dictionary = run.get("log", {})
		if not since.is_empty() and str(run_log.get("started", "")) <= since:
			continue
		run = run.duplicate()
		if not run_log.is_empty():
			run.erase("history")
			if hides:
				run["log"] = _without_ultimate(run_log)
		runs.append(run)
	return runs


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


## Writes the file, opens its folder, and returns its path, or "" when it
## couldn't be written. Holds only the runs begun since the last file written
## here, unless every_run.
static func write(every_run := false) -> String:
	var folder := folder_path()
	var since_path := folder.path_join(SINCE_FILE)
	var since := "" if every_run or not FileAccess.file_exists(since_path) \
			else FileAccess.get_file_as_string(since_path).strip_edges()
	DirAccess.make_dir_recursive_absolute(folder)
	var stamp := Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	var file_path := folder.path_join("runs-%s.json" % stamp)
	var file := FileAccess.open(file_path, FileAccess.WRITE)
	if file == null:
		push_error("RunExport: cannot write %s (%s)" % [file_path, error_string(FileAccess.get_open_error())])
		return ""
	var written := data(since)
	file.store_string(JSON.stringify(written))
	file.close()
	written_runs = written["runs"].size()
	# Before every run when none named its start, so the next export still
	# holds only runs begun after this one.
	var newest := since if not since.is_empty() else EARLIEST
	for run: Dictionary in written["runs"]:
		newest = _later(newest, str(run.get("log", {}).get("started", "")))
	var mark := FileAccess.open(since_path, FileAccess.WRITE)
	if mark != null:
		mark.store_string(newest)
		mark.close()
	return file_path


# The later of two start times (they sort as text).
static func _later(a: String, b: String) -> String:
	return b if b > a else a
