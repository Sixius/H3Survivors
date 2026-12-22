# gdlint: disable=max-public-methods
extends Node
## Two versioned JSON files in GameFolder.SAVE_FOLDER (in user:// unless the game
## is installed; loose in that folder up to game 0.5.7, moved in on start).
## The save holds high scores, resources, what has been built in the Towns, the Towns unlocked, the Heroes freed, the Grails
## held, the artifacts collected with their presets, and the war machines bought
## for the next run; the settings file holds Settings.
## Each write is read back before it replaces the file, and keeps the file it
## replaces as <path>.bak (BACKUP), so the last save before is always one step
## back. Each start also keeps the save in BACKUP_FOLDER, the last BACKUPS_KEPT
## different ones. A save that can't be used is kept as <path>.reset.bak
## (RESET_BACKUP; an older one is renamed by its date, never replaced), and the
## newest good copy is taken instead: .bak, then BACKUP_FOLDER. The settings
## fall back to their .bak. Only with no good copy are defaults used.

## Game 0.4 starts a new save file (SAVE_FILE): saves of 0.3 and before don't
## carry over, and their save.json is left as it is, never read, moved or replaced.
## Older saves from MIGRATES_FROM on are carried over; a save of a newer game is
## left as it is, and nothing is written (newer_save_version). 4 is game version 0.2; 5 adds the artifact
## collection, and a version 4 save is carried over with an empty one. 6 adds the
## Towns unlocked; 7 the war machines bought for the next run and the Tavern's
## goals; 8 gives each Town its own artifact collection and presets; 9 the
## Tavern's game length; 10 the difficulties won on; 11 the recent runs; 12 the Mage
## Guilds' research and favored skills; 13 the last siege's Town and the one-time
## notices seen; 14 is the first with Ultimate (docs/ULTIMATE-PLAN.md): every
## Grail building built before it is taken away, so each save goes through
## Ultimate's unlocks from the start. 17 adds the artifacts each Town's collection
## has shown (New Game's Artifacts button says "(new)" for the rest); 18 the
## Secondary Hero chosen for each Hero and whether they join the run (Ultimate
## Heroes); 19 the difficulties opened (balance.json's locked ones start shut);
## 22 the highest Impossible+ tier each Hero has won on; 23 lets a high score
## keep its run's end screen ("review"), which older ones lack.
## Older saves are carried over (see _migrate).
const VERSION := 23
const MIGRATES_FROM := 4
## How many artifact presets each Town has.
const ARTIFACT_PRESETS := 3
## The save's file name in GameFolder since game 0.4. A later break with older
## saves takes a new name, so the old file is left alone.
const SAVE_FILE := "save-0.4.json"
## The save of game 0.3 and before, beside SAVE_FILE or the folder around it: never read or touched; only
## looked for, so the main menu can say it is left behind (old_save_left).
const OLD_SAVE_FILE := "save.json"
## Added to a save or settings file's path for the copy of what a write replaced.
const BACKUP := ".bak"
## Added for the copy of a file that couldn't be used and was reset.
const RESET_BACKUP := ".reset.bak"
## Added, with the count taken, for the copy of the save kept just before an
## Ultimate Prestige; never shown in the game, never replaced or removed.
const PRESTIGE_BACKUP := ".prestige-%d.bak"
## Ends the name of a file being written, before it replaces the real one; the
## process id comes before it, so each process writes its own.
const TEMP := ".tmp"
## How many times a write or a swap is tried before the file is left as it was.
const WRITE_ATTEMPTS := 5
## How long to wait between those tries.
const WRITE_RETRY_MSEC := 20
## In each save folder while a copy of the game uses it: the process id and when
## it last said it was alive. Another copy finding it held writes nothing there.
const LOCK_FILE := "game.lock"
## How often a held lock says it is still alive, in seconds.
const LOCK_BEAT_SEC := 10.0
## A lock not renewed for this long is left over from a copy that was killed
## (its process id may have been given to another program since), in seconds.
const LOCK_STALE_SEC := 45.0
## How long a new lock waits before checking it is still its own, in ms.
const LOCK_SETTLE_MSEC := 50
## The folder beside the save that keeps a copy of it from each start.
const BACKUP_FOLDER := "backups"
## How many copies BACKUP_FOLDER keeps; the oldest goes first.
const BACKUPS_KEPT := 5
## Settings carry over between game versions; raise this only if their format changes,
## or to set a setting anew for everyone once (see _apply_settings). Version 2:
## town_spell_bans turned on. Version 3: ultimate_procs_stacked turned off.
const SETTINGS_VERSION := 3
const BALANCE_PATH := "res://data/balance.json"
const SAVED_SETTINGS: Array[String] = [
	"difficulty", "impossible_plus", "faction", "screen_mode", "max_fps", "vsync", "pause_on_focus_loss", "mute_on_focus_loss",
	"check_updates", "check_updates_asked", "debug_options",
	"damage_numbers", "blocked_hits_shown", "ultimate_procs_recoloured", "ultimate_procs_stacked",
	"spell_charge_percent", "excess_damage_shown", "last_hero", "last_hero_random", "hero_directions", "hero_hp_bar", "camera_shake",
	"spread_animations", "attacks_hold_still", "cast_when_full", "castle_courtyard", "rivers", "less_white_snow", "mountain_hop",
	"held_no_contact",
	"grail_hunt", "class_odds_all_levels", "level_up_spells", "town_spell_bans", "enemy_morale_luck", "town_portal_cancel", "forge_combinations_shown",
	"one_stack_target", "protection_on_creatures", "mass_spells_at", "spell_circles",
	"rapid_sounds_quieter", "new_week_sound", "hoofbeats", "run_music", "skill_place_windows", "minimap_look", "minimap_look_pauses", "minimap_seer_area",
	"scaling", "cursor_size", "player_color", "key_bindings",
	"master_volume", "music_volume", "effects_volume", "muted",
]
## In a run (hold_saves), resources picked up are saved at most this many
## seconds of real time after the first unsaved one, at each Day's start and when
## the run ends, not each time: a whole save takes a few milliseconds.
const HELD_SAVE_SECONDS := 5.0

## Changing either lets go of the lock of a folder neither is in any more.
var path := GameFolder.save_path(SAVE_FILE):
	set(value):
		path = value
		_release_unused_locks()
var settings_path := GameFolder.save_path("settings.json"):
	set(value):
		settings_path = value
		_release_unused_locks()

var _high_scores: Array = []
## The last runs' end-of-run stats (what the Defeat and Victory screens show,
## with their graphs), newest first, up to balance.json recent_runs_kept.
var _recent_runs: Array = []
## Resource -> amount owned.
var _resources: Dictionary = {}
## Town id -> ids of the buildings bought.
var _towns: Dictionary = {}
## Ids of the Towns that can be played, in the order unlocked. Empty until the
## first New Game's Town is chosen.
var _towns_unlocked: Array = []
## Ids of the Heroes unlocked, in order: the first game's chosen Hero, then
## those freed from a Prison.
var _heroes_freed: Array = []
## Ids of the Towns holding a Grail not yet built, one each.
var _grails: Array = []
## Town id -> {artifact id -> copies found}. Each Town keeps its own: only its
## Heroes find them and wear them. Copies never stack; they are only counted.
var _artifacts: Dictionary = {}
## Town id -> ARTIFACT_PRESETS lists of the artifact ids each preset wears.
var _presets: Dictionary = {}
## Town id -> the preset its runs start in.
var _preset: Dictionary = {}
## Ids of the war machines bought at a Blacksmith for the next run.
var _war_machines: Array = []
## War machine id -> {autobuy, in_new_run}: the Blacksmith's two tick boxes,
## both off when missing (WarMachines.OPTIONS).
var _war_machine_options: Dictionary = {}
## The Tavern: {offers: [goal ids], goal: id or "", mode, months: the game's
## length, 0 for balance.json's victory_days} (TavernGoals).
var _tavern: Dictionary = {}
## Ids of the difficulties a run has been won on. Impossible unlocks Impossible+.
var _difficulties_won: Array = []
## Ids of the locked difficulties (balance.json) this save has opened.
var _difficulties_unlocked: Array = []
## Hero id -> the highest Impossible+ tier won with them (0 for Impossible itself).
var _plus_won: Dictionary = {}
## Town id -> ids of the researches bought in its Mage Guild (MageGuild).
var _research: Dictionary = {}
## Town id -> the secondary skill its Heroes favor, picked on New Game.
var _favored_skills: Dictionary = {}
## The Town whose castle the last run started with, so the next run lays another.
var _last_siege_town := ""
## Ids of the one-time notices already shown, such as "impossible_plus".
var _notices_seen: Array = []
## The Town the Towns screen showed last, shown first the next time; "" for none.
var _last_town := ""
## The Town whose Grail building has Ultimate's scroll floating by it: the last
## one built that unlocked something; "" for none.
var _grail_scroll_town := ""
## Whether Ultimate took Grail buildings away and the player hasn't been told yet.
var _grails_crumbled := false
## Town id -> {primary skill -> points bought} (UltimateUpgrades).
var _ultimate_upgrades: Dictionary = {}
## Hero id -> the Town they moved to by the Ultimate Town Portal. A Hero not
## listed belongs to their own Town (heroes.json).
var _hero_towns: Dictionary = {}
## Times this save has taken the Ultimate Prestige.
var _prestige := 0
## Town id -> the artifact ids its collection has shown in the Artifacts screen.
var _artifacts_seen: Dictionary = {}
## "spells" or "skills" -> the ids the player has had at their Ultimate
## level in a run. The spell and skill browsers show what an Ultimate level
## does only for these.
var _ultimate_seen: Dictionary = {}
## Hero id -> the Secondary Hero chosen for them on New Game (Ultimate Heroes).
var _secondary_heroes: Dictionary = {}
## Whether the Secondary Hero walks beside the Hero in a run (only for show).
var _secondary_hero_joins := false
var _applying := false
## The lock files this process holds, renewed until it ends.
var _locks: Array[String] = []
var _lock_beat := 0.0
## The save folder's lock at start, taken only by claim_save(): until then
## nothing is written there, so tests and the bot, which move to their own
## folders, never hold the player's.
var _startup_lock := ""
## newer_save_version(), found by load_save().
var _newer_version := 0
## True when the settings file is a newer game's: then it isn't written.
var _settings_newer := false
var _holding := false
## While save_once() makes its changes: save() leaves the writing to its end.
var _saving_once := false
## Time.get_ticks_msec() of the first change not saved yet while holding; -1 for none.
var _held_since := -1
## The held save being written on a worker thread (WorkerThreadPool's task id), -1 for none.
var _writing := -1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Settings.changed.connect(_on_settings_changed)
	# Only read: the game takes the save with claim_save() (scripts/main.gd).
	_startup_lock = _lock_path(path)
	load_save()
	Events.day_started.connect(func(_day: int) -> void: flush_saves())


## The game's start: takes the save folder's lock, then moves saves of the old
## layout in and reads the save again, now able to keep its copies and mend it.
## False when another running copy of the game holds it: then nothing is
## written there, and the main scene says so and closes.
func claim_save() -> bool:
	if not _claim_lock(path):
		return false
	_startup_lock = ""
	GameFolder.move_saves()
	load_save()
	return true


# Every LOCK_BEAT_SEC, rewrites the locks this copy holds with the time now,
# so another copy can tell it is still running.
func _process(delta: float) -> void:
	if _writing >= 0 and WorkerThreadPool.is_task_completed(_writing):
		_finish_writing()
	if _held_since >= 0 and _writing < 0 and Time.get_ticks_msec() - _held_since >= HELD_SAVE_SECONDS * 1000.0:
		_save_in_background()
	_lock_beat += delta
	if _lock_beat >= LOCK_BEAT_SEC:
		_lock_beat = 0.0
		for lock in _locks:
			_write_lock(lock)


# On quitting, the locks are given up so the next start finds the folder free.
func _exit_tree() -> void:
	flush_saves()
	_finish_writing()
	for lock: String in _locks.duplicate():
		_release_lock(lock)


# After path or settings_path moved (a test, an install), the locks of folders
# no longer used are given up.
func _release_unused_locks() -> void:
	for lock: String in _locks.duplicate():
		if lock != _lock_path(path) and lock != _lock_path(settings_path):
			_release_lock(lock)


# Removes the lock file, but only if it is still this process's own.
func _release_lock(lock: String) -> void:
	if _lock_owner(lock) == OS.get_process_id():
		DirAccess.remove_absolute(lock)
	_locks.erase(lock)


## True when another running copy of the game holds the save's folder: then
## nothing is written there by this one.
func held_elsewhere() -> bool:
	var lock := _lock_path(path)
	var owner := _lock_owner(lock)
	return owner != 0 and owner != OS.get_process_id() and _lock_alive(lock)


## The version of the save when a newer game wrote it, else 0. Then this game
## neither reads it nor writes anything, so going back to an older game never
## loses the newer one's progress.
func newer_save_version() -> int:
	return _newer_version


# The version of the first of the files that is a save, when it is newer than
# VERSION; else 0. Files that aren't a save are passed over, so a newer copy
# behind a broken save is found before an older copy could stand in for it.
func _newer_save(files: Array[String]) -> int:
	for file_path in files:
		if not FileAccess.file_exists(file_path):
			continue
		var data: Variant = _read_json(file_path)
		if data is Dictionary and data.get("version") is float:
			return int(data["version"]) if int(data["version"]) > VERSION else 0
	return 0


## Who holds the lock of the save's folder, for the debug console.
func lock_text() -> String:
	var lock := _lock_path(path)
	var owner := _lock_owner(lock)
	if owner == 0:
		return "%s: free" % ProjectSettings.globalize_path(lock)
	return "%s: held by process %d%s" % [ProjectSettings.globalize_path(lock), owner,
			" (this one)" if owner == OS.get_process_id() else (" (alive)" if _lock_alive(lock) else " (left over)")]


# The lock file of the folder file_path is in.
func _lock_path(file_path: String) -> String:
	return file_path.get_base_dir().path_join(LOCK_FILE)


# Whether this process may write file_path: its folder's lock is taken if free.
func _may_write(file_path: String) -> bool:
	var lock := _lock_path(file_path)
	if lock in _locks:
		return true
	return lock != _startup_lock and _claim_lock(file_path)


# Takes the lock of file_path's folder unless another live copy holds it.
func _claim_lock(file_path: String) -> bool:
	var lock := _lock_path(file_path)
	if lock in _locks:
		return true
	var owner := _lock_owner(lock)
	if owner != 0 and owner != OS.get_process_id() and _lock_alive(lock):
		return false
	# Asking Windows about the owner takes a while: another copy may have taken the lock since.
	if not _still_owned_by(lock, owner):
		return false
	DirAccess.make_dir_recursive_absolute(lock.get_base_dir())
	_write_lock(lock)
	# Two copies starting together: only the one whose id stayed in the file has
	# it, after a moment for the other's write to land.
	OS.delay_msec(LOCK_SETTLE_MSEC)
	if _lock_owner(lock) != OS.get_process_id():
		return false
	_locks.append(lock)
	return true


# Whether the lock file still names owner (found gone, or 0 for none), this process or none.
func _still_owned_by(lock: String, owner: int) -> bool:
	return _lock_owner(lock) in [owner, OS.get_process_id(), 0]


# Writes "<process id> <unix time>" into the lock file.
func _write_lock(lock: String) -> void:
	var file := FileAccess.open(lock, FileAccess.WRITE)
	if file != null:
		file.store_string("%d %d" % [OS.get_process_id(), int(Time.get_unix_time_from_system())])
		file.close()


# The process id in a lock file; 0 for none.
func _lock_owner(lock: String) -> int:
	if not FileAccess.file_exists(lock):
		return 0
	var pid := FileAccess.get_file_as_string(lock).get_slice(" ", 0)
	return int(pid) if pid.is_valid_int() else 0


# Whether the copy named in a lock file still runs and renewed it lately.
func _lock_alive(lock: String) -> bool:
	var beat := FileAccess.get_file_as_string(lock).get_slice(" ", 1)
	if not beat.is_valid_int():
		return false
	var age := Time.get_unix_time_from_system() - int(beat)
	return age < LOCK_STALE_SEC and process_running(_lock_owner(lock))


## True when another running copy of the game holds the lock of the folder
## file_path is in; the install screen asks before installing there.
func held_by_other(file_path: String) -> bool:
	var lock := _lock_path(file_path)
	var owner := _lock_owner(lock)
	return owner != 0 and owner != OS.get_process_id() and _lock_alive(lock)


## Whether a process with this id runs. Godot's OS.is_process_running knows on
## Windows only the processes it started itself, so Windows is asked there.
func process_running(pid: int) -> bool:
	if pid <= 0:
		return false
	if pid == OS.get_process_id():
		return true
	if OS.get_name() != "Windows":
		return OS.is_process_running(pid)
	var output: Array = []
	if OS.execute("tasklist", ["/FI", "PID eq %d" % pid, "/NH", "/FO", "CSV"], output) != 0:
		return true  # Can't tell: taken as running, so nothing of it is touched.
	return ("\"%d\"" % pid) in "".join(output)


## Reads the settings file into Settings, then the save at `path`.
func load_save() -> void:
	_finish_writing()
	# What was read replaces anything still waiting to be saved.
	_held_since = -1
	for file_path: String in [path, path + BACKUP, settings_path, settings_path + BACKUP]:
		_remove_stale_temps(file_path)
	_high_scores = []
	_recent_runs = []
	_resources = {}
	_towns = {}
	_towns_unlocked = []
	_heroes_freed = []
	_grails = []
	_artifacts = {}
	_presets = {}
	_preset = {}
	_war_machines = []
	_war_machine_options = {}
	_tavern = _empty_tavern()
	_difficulties_won = []
	_difficulties_unlocked = []
	_plus_won = {}
	_research = {}
	_favored_skills = {}
	_last_siege_town = ""
	_notices_seen = []
	_last_town = ""
	_grail_scroll_town = ""
	_grails_crumbled = false
	_ultimate_upgrades = {}
	_hero_towns = {}
	_prestige = 0
	_artifacts_seen = {}
	_ultimate_seen = {}
	_secondary_heroes = {}
	_secondary_hero_joins = false
	_plus_won = {}
	var copies: Array[String] = [path + BACKUP]
	copies.append_array(backups())
	# A newer game's save: nothing is read, moved or written, so it stays whole for
	# that game; the main scene says so and closes (scripts/main.gd).
	var files: Array[String] = [path]
	files.append_array(copies)
	_newer_version = _newer_save(files)
	if _newer_version > 0:
		push_warning("SaveData: %s is from a newer game (save version %d); nothing is written" % [path, _newer_version])
		return
	_load_settings()
	# Disabled and deleted options hold their value (data/options.json).
	_applying = true
	OptionsData.apply_locks()
	_applying = false
	var missing := not FileAccess.file_exists(path)
	# No save and no copy: a new player.
	if missing and not copies.any(FileAccess.file_exists):
		return
	# A missing save with copies was lost between the old file going and the new
	# one taking its place (a crash, or the file held by another program).
	var why := UIText.t("it is missing") if missing else _read_save(path)
	# Another copy of the game uses the save: read only, nothing moved or copied.
	var writable := _may_write(path)
	if why.is_empty():
		if writable:
			_keep_backup()
		return
	# The save can't be used: the last good copy is taken instead, newest first,
	# and the save is written again from it. Only with none is it started afresh.
	for copy: String in copies:
		if FileAccess.file_exists(copy) and _read_save(copy).is_empty():
			if not missing and writable:
				_back_up(path, why)
			push_warning("SaveData: %s %s; it was read from %s instead." % [path, why, copy])
			save()
			return
	if not missing and writable:
		_back_up(path, why)


## Reads the save at file_path into SaveData. Returns "" or why it can't be used,
## and then nothing is changed.
func _read_save(file_path: String) -> String:
	var data: Variant = _read_json(file_path)
	if not _is_valid(data):
		return UIText.t("it is corrupt")
	if int(data["version"]) >= MIGRATES_FROM and int(data["version"]) < VERSION:
		data = _migrate(data)
		# Debug builds only: a missing step would reset the player's save below.
		assert(int(data["version"]) == VERSION, "SaveData: no migration from version %s" % data["version"])
	if int(data["version"]) != VERSION:
		return UIText.t("it has version %s, expected %d") % [data["version"], VERSION]
	var resources: Variant = data.get("resources")
	var towns: Variant = data.get("towns")
	var freed: Variant = data.get("heroes_freed")
	# Saves before the Grail hunt have none.
	var grails: Variant = data.get("grails", [])
	var artifacts: Variant = data.get("artifacts")
	var presets: Variant = data.get("artifact_presets")
	var preset: Variant = data.get("artifact_preset")
	var unlocked: Variant = data.get("towns_unlocked")
	var machines: Variant = data.get("war_machines", [])
	var machine_options: Variant = data.get("war_machine_options", {})
	# Saves before the Tavern have none.
	var tavern: Variant = data.get("tavern", _empty_tavern())
	# Saves written before it have won on none.
	var won_on: Variant = data.get("difficulties_won", [])
	var opened: Variant = data.get("difficulties_unlocked", [])
	var recent: Variant = data.get("recent_runs", [])
	# Saves written before the Mage Guild's research have none.
	var research: Variant = data.get("research", {})
	var favored: Variant = data.get("favored_skills", {})
	var last_siege: Variant = data.get("last_siege_town", "")
	var seen: Variant = data.get("notices_seen", [])
	var crumbled: Variant = data.get("grails_crumbled", false)
	var last_town: Variant = data.get("last_town", "")
	var scroll_town: Variant = data.get("grail_scroll_town", "")
	# Saves written before Ultimate Upgrades have none.
	var upgrades: Variant = data.get("ultimate_upgrades", {})
	var hero_towns: Variant = data.get("hero_towns", {})
	var prestige_count: Variant = data.get("prestige", 0.0)
	var artifacts_seen: Variant = data.get("artifacts_seen", {})
	var ultimate_seen: Variant = data.get("ultimate_seen", {})
	var secondary_heroes: Variant = data.get("secondary_heroes", {})
	var secondary_joins: Variant = data.get("secondary_hero_joins", false)
	var plus_won: Variant = data.get("plus_won", {})
	if not (resources is Dictionary and towns is Dictionary and freed is Array
			and resources.values().all(func(v: Variant) -> bool: return v is float)
			and towns.values().all(func(v: Variant) -> bool: return v is Array)
			and freed.all(func(v: Variant) -> bool: return v is String)
			and unlocked is Array and unlocked.all(func(v: Variant) -> bool: return v is String)
			and grails is Array and grails.all(func(v: Variant) -> bool: return v is String)
			and artifacts is Dictionary and artifacts.values().all(func(v: Variant) -> bool:
				return v is Dictionary and v.values().all(func(n: Variant) -> bool: return n is float))
			and presets is Dictionary and presets.values().all(func(v: Variant) -> bool:
				return v is Array and v.size() == ARTIFACT_PRESETS and v.all(func(ids: Variant) -> bool:
					return ids is Array and ids.all(func(id: Variant) -> bool: return id is String)))
			and preset is Dictionary and preset.values().all(func(v: Variant) -> bool:
				return v is float and int(v) >= 0 and int(v) < ARTIFACT_PRESETS)
			and machines is Array and machines.all(func(v: Variant) -> bool: return v is String)
			and machine_options is Dictionary and machine_options.values().all(func(v: Variant) -> bool:
				return v is Dictionary and v.values().all(func(on: Variant) -> bool: return on is bool))
			and _is_tavern(tavern)
			and won_on is Array and won_on.all(func(v: Variant) -> bool: return v is String)
			and opened is Array and opened.all(func(v: Variant) -> bool: return v is String)
			and plus_won is Dictionary and plus_won.values().all(func(v: Variant) -> bool: return v is float)
			and recent is Array and recent.all(func(v: Variant) -> bool: return v is Dictionary)
			and research is Dictionary and research.values().all(func(v: Variant) -> bool:
				return v is Array and v.all(func(id: Variant) -> bool: return id is String))
			and favored is Dictionary and favored.values().all(func(v: Variant) -> bool: return v is String)
			and last_siege is String
			and seen is Array and seen.all(func(v: Variant) -> bool: return v is String)
			and crumbled is bool and prestige_count is float
			and last_town is String and scroll_town is String
			and upgrades is Dictionary and upgrades.values().all(func(v: Variant) -> bool:
				return v is Dictionary and v.values().all(func(n: Variant) -> bool: return n is float))
			and hero_towns is Dictionary and hero_towns.values().all(func(v: Variant) -> bool: return v is String)
			and artifacts_seen is Dictionary and artifacts_seen.values().all(func(v: Variant) -> bool:
				return v is Array and v.all(func(id: Variant) -> bool: return id is String))
			and ultimate_seen is Dictionary and ultimate_seen.values().all(func(v: Variant) -> bool:
				return v is Array and v.all(func(id: Variant) -> bool: return id is String))
			and secondary_heroes is Dictionary
			and secondary_heroes.values().all(func(v: Variant) -> bool: return v is String)
			and secondary_joins is bool):
		return UIText.t("it is corrupt")
	_resources = resources
	for resource: String in _resources:
		_resources[resource] = _capped(int(_resources[resource]))
	_towns = towns
	_towns_unlocked = unlocked
	_heroes_freed = freed
	_grails = grails
	for town_id: String in artifacts:
		_artifacts[town_id] = {}
		for id: String in artifacts[town_id]:
			_artifacts[town_id][id] = int(artifacts[town_id][id])
	_presets = presets
	for town_id: String in preset:
		_preset[town_id] = int(preset[town_id])
	_war_machines = machines
	_war_machine_options = machine_options
	_tavern = tavern
	_difficulties_won = won_on
	_difficulties_unlocked = opened
	_plus_won = {}
	for hero_id: String in plus_won:
		_plus_won[hero_id] = int(plus_won[hero_id])
	_research = research
	_favored_skills = favored
	_recent_runs = recent.map(whole_numbers)
	_last_siege_town = last_siege
	_notices_seen = seen
	_last_town = last_town
	_grail_scroll_town = scroll_town
	_grails_crumbled = crumbled
	_hero_towns = hero_towns
	_prestige = int(prestige_count)
	_artifacts_seen = artifacts_seen
	_ultimate_seen = ultimate_seen
	_secondary_heroes = secondary_heroes
	_secondary_hero_joins = secondary_joins
	for town_id: String in upgrades:
		_ultimate_upgrades[town_id] = {}
		for skill: String in upgrades[town_id]:
			_ultimate_upgrades[town_id][skill] = int(upgrades[town_id][skill])
	_high_scores = data["high_scores"]
	return ""


# Step by step to VERSION. A version 4 save has no artifacts: it starts with none,
# and empty presets. A version 5 save has no Towns unlocked: one that has played
# keeps the Towns and Heroes it could start with, and one that never has chooses
# them on New Game. A version 6 save has no war machines bought and no Tavern:
# nothing chosen, offers drawn when it is first opened. A version 7 save has one
# artifact collection for every Town: it goes to the starting Town. A version 8
# save has no game length chosen at the Tavern: the usual one. A version 9 save
# has won on no difficulty, so Impossible+ starts locked. A version 10 save has
# no recent runs kept. A version 11 save has no Mage Guild research. A version 12
# save has no last siege Town and has seen no notices, except Impossible+'s when
# it is unlocked already; for a while two kinds of save were written as version
# 12, so what one of them holds already is kept. A version 13 save has never
# seen Ultimate: its Grail buildings are unbuilt (a Grail held and not yet built
# stays), and grails_crumbled says so until the player has been told. A version
# 18 save keeps every difficulty open: only new saves start with some locked.
# A version 19 save has no war machine ticked to be bought each run or shown on
# New Game. A version 20 save has seen no spell or skill at its Ultimate level.
func _migrate(data: Dictionary) -> Dictionary:
	var result := data.duplicate(true)
	if int(result["version"]) == 4:
		result["artifacts"] = {}
		result["artifact_presets"] = _empty_presets()
		result["artifact_preset"] = 0.0
		result["version"] = 5.0
	if int(result["version"]) == 5:
		var played: bool = result.get("high_scores") is Array and not result["high_scores"].is_empty()
		# Only the Towns of the Heroes it could pick: Tower came later.
		var first_towns := HeroData.first_free().map(func(id: String) -> String: return HeroData.find(id)["town"])
		result["towns_unlocked"] = HeroData.starting_towns().filter(
				func(id: String) -> bool: return id in first_towns) if played else []
		if played and result.get("heroes_freed") is Array:
			for id: String in HeroData.first_free():
				if not id in result["heroes_freed"]:
					result["heroes_freed"].append(id)
		result["version"] = 6.0
	if int(result["version"]) == 6:
		result["war_machines"] = []
		result["tavern"] = _empty_tavern()
		result["version"] = 7.0
	if int(result["version"]) == 7:
		var home := _starting_town(result)
		var artifacts: Variant = result.get("artifacts")
		var presets: Variant = result.get("artifact_presets")
		var preset: Variant = result.get("artifact_preset")
		result["artifacts"] = {}
		result["artifact_presets"] = {}
		result["artifact_preset"] = {}
		if not home.is_empty():
			if artifacts is Dictionary and not artifacts.is_empty():
				result["artifacts"][home] = artifacts
			if presets is Array:
				result["artifact_presets"][home] = presets
			if preset is float:
				result["artifact_preset"][home] = preset
		result["version"] = 8.0
	if int(result["version"]) == 8:
		if result.get("tavern") is Dictionary:
			result["tavern"]["months"] = 0.0
		result["version"] = 9.0
	if int(result["version"]) == 9:
		result["difficulties_won"] = []
		result["version"] = 10.0
	if int(result["version"]) == 10:
		result["recent_runs"] = []
		result["version"] = 11.0
	if int(result["version"]) == 11:
		result["research"] = {}
		result["favored_skills"] = {}
		result["version"] = 12.0
	if int(result["version"]) == 12:
		if not result.has("research"):
			result["research"] = {}
		if not result.has("favored_skills"):
			result["favored_skills"] = {}
		if not result.has("last_siege_town"):
			result["last_siege_town"] = ""
		if not result.has("notices_seen"):
			var won: Variant = result.get("difficulties_won")
			result["notices_seen"] = ["impossible_plus"] if won is Array and "impossible" in won else []
		result["version"] = 13.0
	if int(result["version"]) == 13:
		var crumbled := false
		var towns: Variant = result.get("towns")
		if towns is Dictionary:
			for town_id: Variant in towns:
				if towns[town_id] is Array and TownRules.GRAIL in towns[town_id]:
					towns[town_id].erase(TownRules.GRAIL)
					crumbled = true
		result["grails_crumbled"] = crumbled
		result["version"] = 14.0
	if int(result["version"]) == 14:
		# The Towns screen's last Town and the Town of the floating Grail scroll.
		result["last_town"] = ""
		result["grail_scroll_town"] = ""
		result["version"] = 15.0
	if int(result["version"]) == 15:
		# Saves written before the Ultimate Prestige have taken none.
		result["prestige"] = 0.0
		result["version"] = 16.0
	if int(result["version"]) == 16:
		# What is in the collections already counts as seen.
		var seen := {}
		var held: Variant = result.get("artifacts")
		if held is Dictionary:
			for town_id: Variant in held:
				if held[town_id] is Dictionary:
					seen[town_id] = (held[town_id] as Dictionary).keys()
		result["artifacts_seen"] = seen
		result["version"] = 17.0
	if int(result["version"]) == 17:
		# Saves written before Ultimate Heroes have no Secondary Heroes chosen.
		result["secondary_heroes"] = {}
		result["secondary_hero_joins"] = false
		result["version"] = 18.0
	if int(result["version"]) == 18:
		# Saves written before the difficulty lock keep every difficulty open.
		result["difficulties_unlocked"] = Settings.difficulty_ids()
		result["version"] = 19.0
	if int(result["version"]) == 19:
		result["war_machine_options"] = {}
		result["version"] = 20.0
	if int(result["version"]) == 20:
		result["ultimate_seen"] = {}
		result["version"] = 21.0
	if int(result["version"]) == 21:
		# Which Hero won on Impossible before isn't known: Impossible+ opens
		# from tier 0 again, as after a Victory on Impossible.
		result["plus_won"] = {}
		result["version"] = 22.0
	if int(result["version"]) == 22:
		# Older high scores keep no review: their rows open nothing.
		result["version"] = 23.0
	return result


# The Tavern as a new save has it: nothing offered, no goal, the usual length.
func _empty_tavern() -> Dictionary:
	return {"offers": [], "goal": "", "mode": "instead", "months": 0}


# Whether data has the shape of the save's "tavern" block.
func _is_tavern(data: Variant) -> bool:
	return data is Dictionary and data.get("offers") is Array \
			and data["offers"].all(func(v: Variant) -> bool: return v is String) \
			and data.get("goal") is String and data.get("mode") is String \
			and (data.get("months") is float or data.get("months") is int) and int(data["months"]) >= 0


# The first Town unlocked, or else the first Hero's; empty if neither is known.
func _starting_town(data: Dictionary) -> String:
	var unlocked: Variant = data.get("towns_unlocked")
	if unlocked is Array and not unlocked.is_empty() and unlocked[0] is String:
		return unlocked[0]
	var freed: Variant = data.get("heroes_freed")
	if freed is Array and not freed.is_empty() and freed[0] is String:
		return String(HeroData.find(freed[0]).get("town", ""))
	return ""


# ARTIFACT_PRESETS empty presets.
func _empty_presets() -> Array:
	var result := []
	for i in ARTIFACT_PRESETS:
		result.append([])
	return result


## Writes the whole save (not the settings) to `path`, safely: see _write_json.
## Every method that changes progress calls it, unless it says otherwise.
func save() -> void:
	if _saving_once:
		return
	_held_since = -1
	_write_json(path, _save_data())


## Makes many changes that would each save (unlock_all), and saves once, after
## the last. They must all be made before `changes` returns: nothing to await.
func save_once(changes: Callable) -> void:
	if _saving_once:
		changes.call()
		return
	_saving_once = true
	changes.call()
	_saving_once = false
	save()


# A held save during a run (hold_saves): copied here, turned into text and
# written to disk on a worker thread, so the frame waits for neither (the recent
# runs make the text long). Any other write or read of the files waits for it first.
func _save_in_background() -> void:
	_held_since = -1
	if _ready_to_write(path):
		_writing = WorkerThreadPool.add_task(_store_data.bind(path, _held_data()), false, "SaveData")


# What save() writes, copied so that play can go on changing it meanwhile. The
# recent runs and high scores, nearly all of it, are only copied as lists: their
# entries never change once added.
func _held_data() -> Dictionary:
	var data := _save_data()
	for key: String in data:
		if data[key] is Array or data[key] is Dictionary:
			data[key] = data[key].duplicate(key not in ["recent_runs", "high_scores"])
	return data


# On a worker thread: the text of data (_held_data), then its writing.
func _store_data(file_path: String, data: Dictionary) -> void:
	_store_json(file_path, JSON.stringify(data, "	"))


# Waits until the held save being written on a worker thread is on disk.
func _finish_writing() -> void:
	if _writing >= 0:
		WorkerThreadPool.wait_for_task_completion(_writing)
		_writing = -1


# What save() writes.
func _save_data() -> Dictionary:
	return {"version": VERSION, "high_scores": _high_scores,
			"resources": _resources, "towns": _towns, "towns_unlocked": _towns_unlocked,
			"heroes_freed": _heroes_freed,
			"grails": _grails, "artifacts": _artifacts, "artifact_presets": _presets,
			"artifact_preset": _preset, "war_machines": _war_machines,
			"war_machine_options": _war_machine_options, "tavern": _tavern,
			"difficulties_won": _difficulties_won,
			"difficulties_unlocked": _difficulties_unlocked, "plus_won": _plus_won, "recent_runs": _recent_runs,
			"research": _research, "favored_skills": _favored_skills,
			"last_siege_town": _last_siege_town, "notices_seen": _notices_seen,
			"last_town": _last_town, "grail_scroll_town": _grail_scroll_town,
			"grails_crumbled": _grails_crumbled, "ultimate_upgrades": _ultimate_upgrades,
			"hero_towns": _hero_towns, "prestige": _prestige, "artifacts_seen": _artifacts_seen,
			"ultimate_seen": _ultimate_seen,
			"secondary_heroes": _secondary_heroes, "secondary_hero_joins": _secondary_hero_joins}


## Writes the settings named in SAVED_SETTINGS to `settings_path`.
func save_settings() -> void:
	var settings := {}
	for key in SAVED_SETTINGS:
		settings[key] = Settings.get(key)
	_write_json(settings_path, {"version": SETTINGS_VERSION, "settings": settings})


# Reads the settings file into Settings. A broken or missing file falls back to
# its .bak; a newer game's file is left alone and the defaults are used.
func _load_settings() -> void:
	_settings_newer = false
	if FileAccess.file_exists(settings_path):
		var data: Variant = _read_json(settings_path)
		if _is_settings(data):
			_apply_settings(data["settings"], int(data["version"]))
			return
		# A newer game's settings: the defaults are used, and the file is left whole.
		if data is Dictionary and data.get("version") is float and int(data["version"]) > SETTINGS_VERSION:
			push_warning("SaveData: %s is from a newer game; the default settings are used" % settings_path)
			_settings_newer = true
			return
		if _may_write(settings_path):
			_back_up(settings_path, UIText.t("it is corrupt or of another version"))
		var copy: Variant = _read_json(settings_path + BACKUP) if FileAccess.file_exists(settings_path + BACKUP) else null
		if _is_settings(copy):
			push_warning("SaveData: %s was read from %s%s instead." % [settings_path, settings_path, BACKUP])
			_apply_settings(copy["settings"], int(copy["version"]))
			save_settings()
		return
	# Lost between the old file going and the new one taking its place, as a save can be.
	if FileAccess.file_exists(settings_path + BACKUP):
		var left: Variant = _read_json(settings_path + BACKUP)
		if _is_settings(left):
			push_warning("SaveData: %s is missing; it was read from %s%s instead." % [settings_path, settings_path, BACKUP])
			_apply_settings(left["settings"], int(left["version"]))
			save_settings()
			return
		if left is Dictionary and left.get("version") is float and int(left["version"]) > SETTINGS_VERSION:
			push_warning("SaveData: %s%s is from a newer game; the default settings are used" % [settings_path, BACKUP])
			_settings_newer = true
			return
	# Saves before game version 0.2 held the settings; take them over once.
	var old: Variant = _read_json(path) if FileAccess.file_exists(path) else null
	if old is Dictionary and old.get("settings") is Dictionary:
		_apply_settings(old["settings"], 1)
		save_settings()


# Whether data is a settings file of this SETTINGS_VERSION or an older one.
func _is_settings(data: Variant) -> bool:
	return data is Dictionary and data.get("settings") is Dictionary and data.get("version") is float \
			and int(data["version"]) >= 1 and int(data["version"]) <= SETTINGS_VERSION


## The copies in BACKUP_FOLDER, newest first.
func backups() -> Array[String]:
	var folder := path.get_base_dir().path_join(BACKUP_FOLDER)
	var prefix := path.get_file().get_basename() + "-"
	var found: Array[String] = []
	if not DirAccess.dir_exists_absolute(folder):
		return found
	for file in DirAccess.get_files_at(folder):
		if file.begins_with(prefix) and file.get_extension() == path.get_extension():
			found.append(folder.path_join(file))
	found.sort()
	found.reverse()
	return found


# Keeps the save as it is now in BACKUP_FOLDER, named by the time, unless the
# newest copy there is the same; then only the last BACKUPS_KEPT are kept.
func _keep_backup() -> void:
	_finish_writing()
	var text := FileAccess.get_file_as_string(path)
	var kept := backups()
	if kept.is_empty() or FileAccess.get_file_as_string(kept[0]) != text:
		var folder := path.get_base_dir().path_join(BACKUP_FOLDER)
		DirAccess.make_dir_recursive_absolute(folder)
		# To the millisecond, so two starts close together keep two copies.
		var now := Time.get_unix_time_from_system()
		var stamp := "%s-%03d" % [Time.get_datetime_string_from_unix_time(int(now)).replace(":", "-").replace("T", "_"),
				int(fmod(now, 1.0) * 1000)]
		var copy := folder.path_join("%s-%s.%s" % [path.get_file().get_basename(), stamp, path.get_extension()])
		if not FileAccess.file_exists(copy) and DirAccess.copy_absolute(path, copy) == OK:
			kept.push_front(copy)
	for old: String in kept.slice(BACKUPS_KEPT):
		DirAccess.remove_absolute(old)


## The parsed file, or null if it isn't JSON. One another program holds for a
## moment is tried again, so it isn't taken for a broken one.
func _read_json(file_path: String) -> Variant:
	var text := FileAccess.get_file_as_string(file_path)
	for attempt in WRITE_ATTEMPTS - 1:
		if FileAccess.get_open_error() == OK or not FileAccess.file_exists(file_path):
			break
		OS.delay_msec(WRITE_RETRY_MSEC)
		text = FileAccess.get_file_as_string(file_path)
	var json := JSON.new()
	if json.parse(text) != OK:
		return null
	return json.data


## Whether a save of game 0.3 or before lies beside the save while this
## version's hasn't been written yet: a player coming from 0.3 starts afresh.
func old_save_left() -> bool:
	return not FileAccess.file_exists(path) and _old_save_paths().any(FileAccess.file_exists)


# Where a save of game 0.3 or before may lie: beside the save, or (since
# GameFolder.SAVE_FOLDER) in the folder around it.
func _old_save_paths() -> Array[String]:
	return [path.get_base_dir().path_join(OLD_SAVE_FILE), path.get_base_dir().get_base_dir().path_join(OLD_SAVE_FILE)]


# The copies kept before each Ultimate Prestige that are there, those with a date
# in their name (take_prestige) and those from before a reset too.
func _prestige_backups() -> Array[String]:
	var found: Array[String] = []
	var folder := path.get_base_dir()
	if not DirAccess.dir_exists_absolute(folder):
		return found
	var prefix := path.get_file() + PRESTIGE_BACKUP.get_slice("%", 0)
	for file in DirAccess.get_files_at(folder):
		if file.begins_with(prefix) and file.ends_with(BACKUP):
			found.append(folder.path_join(file))
	return found


## The save's and the settings' files and their copies, those there or not, for
## the debug console.
func files_text() -> String:
	var lines: PackedStringArray = []
	for file_path: String in [path, path + BACKUP, path + RESET_BACKUP, settings_path, settings_path + BACKUP,
			settings_path + RESET_BACKUP] + backups() + _prestige_backups() + _old_save_paths():
		lines.append("%s %s" % [ProjectSettings.globalize_path(file_path),
				"(%d bytes)" % FileAccess.get_file_as_bytes(file_path).size() if FileAccess.file_exists(file_path)
				else "(none)"])
	return "\n".join(lines)


# The safe write behind save() and save_settings(): nothing is written while
# another copy holds the folder or the files are a newer game's; otherwise the
# text goes to a temp file, is read back, the old file is kept as .bak, and
# only then does the temp file take the real one's place.
func _write_json(file_path: String, data: Dictionary) -> void:
	_finish_writing()
	if _ready_to_write(file_path):
		_store_json(file_path, JSON.stringify(data, "	"))


# Whether file_path may be written now; its folder is then there.
func _ready_to_write(file_path: String) -> bool:
	if not _may_write(file_path):
		if _lock_path(file_path) != _startup_lock:
			push_warning("SaveData: %s is not written: another copy of the game uses it" % file_path)
		return false
	if _newer_version > 0 or (_settings_newer and file_path == settings_path):
		push_warning("SaveData: %s is not written: it or the save is from a newer game" % file_path)
		return false
	DirAccess.make_dir_recursive_absolute(file_path.get_base_dir())
	return true


# The disk part of _write_json. It touches nothing of SaveData's own, so it may
# run on a worker thread (_save_in_background).
func _store_json(file_path: String, text: String) -> void:
	# Written beside the real file first, so a crash can't leave it half written.
	# The temp file is this process's own: a second copy of the game (or a test
	# run) writing the same folder can't change it between the write and the check.
	var temp := _temp_path(file_path)
	var whole := false
	for attempt in WRITE_ATTEMPTS:
		if _write_whole(temp, text):
			whole = true
			break
		OS.delay_msec(WRITE_RETRY_MSEC)
	# Cut short (the disk full, say): the file there now stays as it is.
	if not whole:
		push_error("SaveData: %s was not written whole; %s is kept as it was" % [temp, file_path])
		DirAccess.remove_absolute(temp)
		return
	# What is there now is kept, a copy one write back; the old one goes. Copied
	# whole first, then swapped in, so the copy is never half a file either.
	if FileAccess.file_exists(file_path):
		var copy_temp := _temp_path(file_path + BACKUP)
		var copied := DirAccess.copy_absolute(file_path, copy_temp)
		if copied != OK or not _replace(copy_temp, file_path + BACKUP):
			push_error("SaveData: cannot keep a copy of %s (%s)" % [file_path, error_string(copied)])
			DirAccess.remove_absolute(copy_temp)
	if not _replace(temp, file_path):
		# Godot's rename on Windows takes the old file away first: if the new one
		# didn't follow, it is copied in instead (the temp file was read back whole).
		if not FileAccess.file_exists(file_path) and DirAccess.copy_absolute(temp, file_path) == OK:
			push_warning("SaveData: %s was copied in, as it could not be moved" % file_path)
		else:
			push_error("SaveData: cannot replace %s; the next start falls back to %s%s if it is gone" % [
					file_path, file_path, BACKUP])
		DirAccess.remove_absolute(temp)


# Writes text to file_path and reads it back; true if what is there is whole.
func _write_whole(file_path: String, text: String) -> bool:
	var file := FileAccess.open(file_path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(text)
	var written := file.get_error()
	file.close()
	return written == OK and FileAccess.get_file_as_string(file_path) == text


# Moves from over to, trying again a few times: on Windows a virus scanner or
# another process reading the file can hold it for a moment.
func _replace(from: String, to: String) -> bool:
	for attempt in WRITE_ATTEMPTS:
		if DirAccess.rename_absolute(from, to) == OK:
			return true
		OS.delay_msec(WRITE_RETRY_MSEC)
	return false


# This process's temp file for file_path.
func _temp_path(file_path: String) -> String:
	return "%s.%d%s" % [file_path, OS.get_process_id(), TEMP]


# Removes temp files beside file_path left by a process that is gone (a crash
# between the write and the swap); the real file was never touched by them.
func _remove_stale_temps(file_path: String) -> void:
	var folder := file_path.get_base_dir()
	if not DirAccess.dir_exists_absolute(folder):
		return
	var prefix := file_path.get_file() + "."
	for file in DirAccess.get_files_at(folder):
		if not (file.begins_with(prefix) and file.ends_with(TEMP)):
			continue
		var middle := file.trim_prefix(prefix).trim_suffix(TEMP)
		var pid := middle.get_slice(".", middle.get_slice_count(".") - 1)
		if not pid.is_valid_int() or not process_running(int(pid)):
			DirAccess.remove_absolute(folder.path_join(file))


## The most of one resource that can be held (balance.json's resource_cap).
func resource_cap() -> int:
	# Cached: asked on every resource gained, and re-reading balance.json cost
	# about as much as a tenth of the save's own write.
	var cap: Variant = JsonFile.cached_field(BALANCE_PATH, "resource_cap")
	return int(cap) if cap != null else -1


# The amount, no more than resource_cap() (which -1 means there is none).
func _capped(amount: int) -> int:
	var cap := resource_cap()
	return mini(amount, cap) if cap >= 0 else amount


## {resource: amount}, for every resource owned so far.
func resources() -> Dictionary:
	var result := {}
	for resource: String in _resources:
		result[resource] = int(_resources[resource])
	return result


## Adds (or with a negative amount takes) a resource, never below 0 or above the cap.
func add_resource(resource: String, amount: int) -> void:
	_resources[resource] = _capped(maxi(int(_resources.get(resource, 0)) + amount, 0))
	if not _holding:
		save()
	elif _held_since < 0:
		_held_since = Time.get_ticks_msec()


## During a run (on), add_resource leaves saving for a little later
## (HELD_SAVE_SECONDS); off saves what waits. Every other change saves at once,
## and saves what waits with it.
func hold_saves(on: bool) -> void:
	_holding = on
	if not on:
		flush_saves()


## Saves now if a change waits (hold_saves), and lets a held save being
## written finish.
func flush_saves() -> void:
	_finish_writing()
	if _held_since >= 0:
		save()


## Whether a change waits to be saved (hold_saves).
func has_unsaved() -> bool:
	return _held_since >= 0


## A trade: one resource out, another in, in one save.
func exchange(give: String, give_amount: int, get_resource: String, get_amount: int) -> void:
	_resources[give] = maxi(int(_resources.get(give, 0)) - give_amount, 0)
	_resources[get_resource] = _capped(int(_resources.get(get_resource, 0)) + get_amount)
	save()


## Ids of the buildings bought in a Town.
func built(town_id: String) -> Array:
	return _towns.get(town_id, []).duplicate()


## Pays the cost and records the building, in one save.
func add_building(town_id: String, building_id: String, cost: Dictionary) -> void:
	for resource: String in cost:
		_resources[resource] = maxi(int(_resources.get(resource, 0)) - int(cost[resource]), 0)
	if not _towns.has(town_id):
		_towns[town_id] = []
	if not building_id in _towns[town_id]:
		_towns[town_id].append(building_id)
	save()


## Debug: unbuilds one building of a Town, with nothing paid back.
func remove_building(town_id: String, building_id: String) -> void:
	if _towns.has(town_id) and building_id in _towns[town_id]:
		_towns[town_id].erase(building_id)
		save()


## Ids of the Towns that can be played; empty before the first New Game's choice.
func towns_unlocked() -> Array:
	return _towns_unlocked.duplicate()


## False when the Town was unlocked already.
func unlock_town(town_id: String) -> bool:
	if town_id in _towns_unlocked:
		return false
	_towns_unlocked.append(town_id)
	save()
	return true


## Ids of the Heroes unlocked: the chosen starting Hero and those freed from a Prison.
func heroes_freed() -> Array:
	return _heroes_freed.duplicate()


## Unlocks a Hero: the starting Hero, or one freed from a Prison. False if they
## were free already.
func free_hero(hero_id: String) -> bool:
	if hero_id in _heroes_freed:
		return false
	_heroes_freed.append(hero_id)
	save()
	return true


## Whether a Town holds a Grail it hasn't built yet.
func holds_grail(town_id: String) -> bool:
	return town_id in _grails


## Records a Grail brought home to a Town. A Town holds one at most.
func add_grail(town_id: String) -> void:
	if not town_id in _grails:
		_grails.append(town_id)
		save()


## Takes a Town's held Grail away: built as its Grail building, or by debug.
func remove_grail(town_id: String) -> void:
	_grails.erase(town_id)
	save()


## A Town's artifact collection, kept between runs: artifact id -> copies found.
func artifacts(town_id: String) -> Dictionary:
	return _artifacts.get(town_id, {}).duplicate()


## Whether the Town's collection holds an artifact its Artifacts screen hasn't
## shown yet.
func has_unseen_artifacts(town_id: String) -> bool:
	var seen: Array = _artifacts_seen.get(town_id, [])
	return _artifacts.get(town_id, {}).keys().any(func(id: String) -> bool: return not id in seen)


## The Town's Artifacts screen has shown everything in its collection.
func see_artifacts(town_id: String) -> void:
	if not has_unseen_artifacts(town_id):
		return
	_artifacts_seen[town_id] = _artifacts.get(town_id, {}).keys()
	save()


## Records a copy of an artifact found by one of the Town's Heroes.
func add_artifact(town_id: String, artifact_id: String) -> void:
	if not _artifacts.has(town_id):
		_artifacts[town_id] = {}
	_artifacts[town_id][artifact_id] = int(_artifacts[town_id].get(artifact_id, 0)) + 1
	save()


## The artifact ids one of a Town's presets wears.
func artifact_preset(town_id: String, index: int) -> Array:
	if index < 0 or index >= ARTIFACT_PRESETS:
		return []
	return _presets.get(town_id, _empty_presets())[index].duplicate()


## Sets what one of a Town's presets wears. Only artifacts in its collection are kept.
func set_artifact_preset(town_id: String, index: int, artifact_ids: Array) -> void:
	if index < 0 or index >= ARTIFACT_PRESETS:
		return
	var owned := artifacts(town_id)
	if not _presets.has(town_id):
		_presets[town_id] = _empty_presets()
	_presets[town_id][index] = artifact_ids.filter(func(id: String) -> bool: return owned.has(id))
	save()


## The war machines bought for the next run.
func war_machines() -> Array:
	return _war_machines.duplicate()


## Pays for a war machine for the next run and records it, in one save.
func add_war_machine(id: String, cost: Dictionary) -> void:
	for resource: String in cost:
		_resources[resource] = maxi(int(_resources.get(resource, 0)) - int(cost[resource]), 0)
	if not id in _war_machines:
		_war_machines.append(id)
	save()


## Gives back what a war machine bought for the next run cost and takes it off
## the list, in one save. False, and nothing changes, if it isn't on the list.
func refund_war_machine(id: String, cost: Dictionary) -> bool:
	if not id in _war_machines:
		return false
	for resource: String in cost:
		_resources[resource] = _capped(int(_resources.get(resource, 0)) + int(cost[resource]))
	_war_machines.erase(id)
	save()
	return true


## One of a war machine's Blacksmith tick boxes (WarMachines.OPTIONS); off
## until ticked.
func war_machine_option(id: String, option: String) -> bool:
	return bool(_war_machine_options.get(id, {}).get(option, false))


## Ticks or unticks one of a war machine's Blacksmith boxes: saved now.
func set_war_machine_option(id: String, option: String, on: bool) -> void:
	if not _war_machine_options.has(id):
		_war_machine_options[id] = {}
	_war_machine_options[id][option] = on
	save()


## The war machines bought for the run starting now; none are left after.
func take_war_machines() -> Array:
	var taken := _war_machines.duplicate()
	if not taken.is_empty():
		_war_machines.clear()
		save()
	return taken


## The preset a Town's runs start in.
func chosen_artifact_preset(town_id: String) -> int:
	return int(_preset.get(town_id, 0))


## Sets the preset a Town's runs start in: saved now.
func choose_artifact_preset(town_id: String, index: int) -> void:
	if index >= 0 and index < ARTIFACT_PRESETS:
		_preset[town_id] = index
		save()


## Makes a combination artifact from one copy of each part in a Town's
## collection, which are used up (_take_artifact). False if a part is missing.
func forge_artifact(town_id: String, artifact_id: String) -> bool:
	# Loaded, not named: the checks run scripts where class names aren't known yet.
	var manager: Script = load("res://scripts/artifact_manager.gd")
	var owned: Dictionary = _artifacts.get(town_id, {})
	if not manager.can_forge(artifact_id, owned):
		return false
	for part: String in manager.find(artifact_id)["parts"]:
		_take_artifact(town_id, part)
	owned[artifact_id] = int(owned.get(artifact_id, 0)) + 1
	save()
	return true


## Ultimate's Forge (ArtifactForge, which checks the rules): one copy of each
## part in the Town's collection and the cost are used up (_take_artifact), and
## the forged item is added. False if a copy or a resource is short.
func forge_ultimate_artifact(town_id: String, part_ids: Array, forged_id: String, cost: Dictionary) -> bool:
	var owned: Dictionary = _artifacts.get(town_id, {})
	for part: String in part_ids:
		if int(owned.get(part, 0)) < part_ids.count(part):
			return false
	for resource: String in cost:
		if int(_resources.get(resource, 0)) < int(cost[resource]):
			return false
	for resource: String in cost:
		_resources[resource] = int(_resources.get(resource, 0)) - int(cost[resource])
	for part: String in part_ids:
		_take_artifact(town_id, part)
	owned[forged_id] = int(owned.get(forged_id, 0)) + 1
	save()
	return true


## Destroys one copy of an artifact in a Town's collection (the Forge's Trash
## Artifact, for Ultimate Artifacts). False if the Town has none.
func trash_artifact(town_id: String, artifact_id: String) -> bool:
	if int(_artifacts.get(town_id, {}).get(artifact_id, 0)) < 1:
		return false
	_take_artifact(town_id, artifact_id)
	save()
	return true


# One copy less. While more of the Town's presets wear it than copies are left, it
# comes off the last of them, the chosen preset's only when no other wears it.
func _take_artifact(town_id: String, artifact_id: String) -> void:
	var owned: Dictionary = _artifacts[town_id]
	var left := maxi(int(owned[artifact_id]) - 1, 0)
	owned[artifact_id] = left
	if left == 0:
		owned.erase(artifact_id)
	var presets: Array = _presets.get(town_id, [])
	var wearing := range(presets.size()).filter(func(i: int) -> bool: return artifact_id in presets[i])
	var chosen := chosen_artifact_preset(town_id)
	if chosen in wearing:
		# First, so it is the last to lose it.
		wearing.erase(chosen)
		wearing.push_front(chosen)
	for i: int in wearing.slice(left):
		presets[i].erase(artifact_id)


## Forgets all progress: high scores and recent runs, resources, what the Towns have built, the
## Towns and Heroes unlocked, the Grails held, the artifacts with their
## presets, the Mage Guilds' research, the war machines bought for the next run
## and the Tavern's goal and game length (its building goes too). The settings
## and the war machines' tick boxes stay. The next New Game asks for a starting Town and Hero.
func reset_progress(keep_prestige := false) -> void:
	if not keep_prestige:
		_high_scores = []
		_recent_runs = []
	_resources = {}
	_towns = {}
	_towns_unlocked = []
	_heroes_freed = []
	_grails = []
	_artifacts = {}
	_presets = {}
	_preset = {}
	_difficulties_won = []
	_difficulties_unlocked = []
	_plus_won = {}
	_research = {}
	_favored_skills = {}
	_last_siege_town = ""
	_notices_seen = []
	_last_town = ""
	_grail_scroll_town = ""
	_grails_crumbled = false
	_ultimate_upgrades = {}
	_hero_towns = {}
	_artifacts_seen = {}
	_ultimate_seen = {}
	_secondary_heroes = {}
	_secondary_hero_joins = false
	_war_machines = []
	_tavern = _empty_tavern()
	if not keep_prestige:
		_prestige = 0
	save()


## Times the Ultimate Prestige has been taken.
func prestige() -> int:
	return _prestige


## The Ultimate Prestige (docs/ULTIMATE-PLAN.md): every unlock is given up, as
## reset_progress does, for one more to the count the main menu's badge shows.
## High scores and recent runs stay: they are a record, not an unlock.
## The save as it was is kept first as PRESTIGE_BACKUP, with the date before its
## ".bak" when a copy of that name is there (from before a reset).
func take_prestige() -> void:
	save()
	var copy := prestige_backup(_prestige + 1)
	if FileAccess.file_exists(copy):
		var dated := "%s-%s" % [copy.trim_suffix(BACKUP),
				Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")]
		copy = dated + BACKUP
		var count := 2
		while FileAccess.file_exists(copy):
			copy = "%s-%d%s" % [dated, count, BACKUP]
			count += 1
	if DirAccess.copy_absolute(path, copy) != OK:
		push_error("SaveData: could not keep %s" % copy)
	_prestige += 1
	reset_progress(true)


## Where the copy of the save from before the given Ultimate Prestige is kept.
func prestige_backup(count: int) -> String:
	return path + PRESTIGE_BACKUP % count


## Debug: sets how many times the Ultimate Prestige counts as taken.
func set_prestige(count: int) -> void:
	_prestige = maxi(count, 0)
	save()


## Whether a run has been won on this difficulty.
func won_on(difficulty_id: String) -> bool:
	return difficulty_id in _difficulties_won


## A run was won on this difficulty, which opens the next one up. Saved with
## the next save.
func add_difficulty_won(difficulty_id: String) -> void:
	if not difficulty_id in _difficulties_won:
		_difficulties_won.append(difficulty_id)
	var ids := Settings.difficulty_ids()
	var next := ids.find(difficulty_id) + 1
	if next > 0 and next < ids.size():
		unlock_difficulty(ids[next])


## A Victory on Impossible+ tier (0 for Impossible itself) with this Hero: kept
## if it is their highest. Saved with the next save.
func add_plus_won(hero_id: String, tier: int) -> void:
	if tier > int(_plus_won.get(hero_id, -1)):
		_plus_won[hero_id] = tier


## The highest Impossible+ tier won with this Hero (0 for Impossible itself);
## -1 for none.
func plus_won(hero_id: String) -> int:
	return int(_plus_won.get(hero_id, -1))


## The highest Impossible+ tier won with any Hero; -1 for none.
func best_plus_won() -> int:
	var best := -1
	for tier: int in _plus_won.values():
		best = maxi(best, tier)
	return best


## Whether this save has opened the difficulty; see Settings.difficulty_unlocked
## for the ones never locked.
func difficulty_opened(difficulty_id: String) -> bool:
	return difficulty_id in _difficulties_unlocked


## Opens a locked difficulty for good. Saved with the next save.
func unlock_difficulty(difficulty_id: String) -> void:
	if not difficulty_id in _difficulties_unlocked:
		_difficulties_unlocked.append(difficulty_id)


## The Secondary Hero chosen for this Hero on New Game; "" for none.
func secondary_hero(hero_id: String) -> String:
	return String(_secondary_heroes.get(hero_id, ""))


## Chooses the Secondary Hero for this Hero ("" for none): saved now.
func set_secondary_hero(hero_id: String, secondary_id: String) -> void:
	if secondary_id.is_empty():
		_secondary_heroes.erase(hero_id)
	else:
		_secondary_heroes[hero_id] = secondary_id
	save()


## Whether the Secondary Hero walks beside the Hero in a run (only for show).
func secondary_hero_joins() -> bool:
	return _secondary_hero_joins


## Saved now.
func set_secondary_hero_joins(on: bool) -> void:
	_secondary_hero_joins = on
	save()


## The Town whose castle the last run started with; empty for none.
func last_siege_town() -> String:
	return _last_siege_town


## A run started with this Town's castle. Saved with the next save.
func set_last_siege_town(town_id: String) -> void:
	_last_siege_town = town_id


## The Town the Towns screen showed last; "" for none.
func last_town() -> String:
	return _last_town


## The Towns screen shows this Town: saved now.
func set_last_town(town_id: String) -> void:
	if town_id != _last_town:
		_last_town = town_id
		save()


## The Town whose Grail building has Ultimate's scroll floating by it; "" for none.
func grail_scroll_town() -> String:
	return _grail_scroll_town


## Ultimate's scroll floats by this Town's Grail building from now on ("" for
## none): saved now.
func set_grail_scroll_town(town_id: String) -> void:
	if town_id != _grail_scroll_town:
		_grail_scroll_town = town_id
		save()


## Whether a one-time notice has been shown.
func notice_seen(notice_id: String) -> bool:
	return notice_id in _notices_seen


## A one-time notice was shown: saved now, so it never shows again.
func mark_notice_seen(notice_id: String) -> void:
	if not notice_id in _notices_seen:
		_notices_seen.append(notice_id)
		save()


## Whether the player has had a spell ("spells") or secondary skill ("skills")
## at its Ultimate level in a run; until then the browsers hide what that
## level does.
func ultimate_seen(kind: String, id: String) -> bool:
	return id in _ultimate_seen.get(kind, [])


## A spell or skill reached its Ultimate level in a run: saved now.
func mark_ultimate_seen(kind: String, id: String) -> void:
	if ultimate_seen(kind, id):
		return
	if not _ultimate_seen.has(kind):
		_ultimate_seen[kind] = []
	_ultimate_seen[kind].append(id)
	save()


## Debug: forget which spells and skills were seen at their Ultimate level.
func reset_ultimate_seen() -> void:
	_ultimate_seen = {}
	save()


## The Town a Hero moved to by the Ultimate Town Portal; "" for their own.
func hero_town(hero_id: String) -> String:
	return String(_hero_towns.get(hero_id, ""))


## Moves a Hero to a Town for good, or with "" back to their own.
func set_hero_town(hero_id: String, town_id: String) -> void:
	if town_id.is_empty():
		_hero_towns.erase(hero_id)
	else:
		_hero_towns[hero_id] = town_id
	save()


## The points of each primary skill a Town has bought (UltimateUpgrades):
## primary skill -> points.
func ultimate_upgrades(town_id: String) -> Dictionary:
	return _ultimate_upgrades.get(town_id, {}).duplicate()


## Pays the cost and adds one point of a primary skill to a Town, in one save.
func add_ultimate_upgrade(town_id: String, skill: String, cost: Dictionary) -> void:
	for resource: String in cost:
		_resources[resource] = maxi(int(_resources.get(resource, 0)) - int(cost[resource]), 0)
	if not _ultimate_upgrades.has(town_id):
		_ultimate_upgrades[town_id] = {}
	_ultimate_upgrades[town_id][skill] = int(_ultimate_upgrades[town_id].get(skill, 0)) + 1
	save()


## Debug: forget every Town's Ultimate Upgrades.
func reset_ultimate_upgrades() -> void:
	_ultimate_upgrades = {}
	save()


## Whether Ultimate took this save's Grail buildings away and the player hasn't
## been told yet (Ultimate.CRUMBLED).
func grails_crumbled() -> bool:
	return _grails_crumbled


## The player has been told that the Grail buildings crumbled: saved now.
func mark_grails_crumbled_told() -> void:
	if _grails_crumbled:
		_grails_crumbled = false
		save()


## Unbuilds every Town's Grail building, as a save that had never seen Ultimate
## has it done once (a Grail held and not yet built stays). True if any stood;
## the player is then still to be told (grails_crumbled).
func crumble_grails() -> bool:
	var any := false
	for town_id: String in _towns:
		if TownRules.GRAIL in _towns[town_id]:
			_towns[town_id].erase(TownRules.GRAIL)
			any = true
	if any:
		_grails_crumbled = true
		save()
	return any


## Debug: forget every artifact found in every Town, and empty the presets.
func reset_artifacts() -> void:
	_artifacts = {}
	_presets = {}
	_preset = {}
	save()


## Debug: lock every Town again, so the next New Game asks for a starting Town.
func reset_towns_unlocked() -> void:
	_towns_unlocked = []
	save()


## Debug: lock every Hero again, the starting one too.
func reset_heroes_freed() -> void:
	_heroes_freed = []
	save()


## Debug: forget what a Town has built and researched.
func reset_town(town_id: String) -> void:
	_towns.erase(town_id)
	_research.erase(town_id)
	_favored_skills.erase(town_id)
	save()


## Ids of the researches bought in a Town's Mage Guild.
func researched(town_id: String) -> Array:
	return _research.get(town_id, []).duplicate()


## Pays the cost and records the research, in one save.
func add_research(town_id: String, research_id: String, cost: Dictionary) -> void:
	for resource: String in cost:
		_resources[resource] = maxi(int(_resources.get(resource, 0)) - int(cost[resource]), 0)
	if not _research.has(town_id):
		_research[town_id] = []
	if not research_id in _research[town_id]:
		_research[town_id].append(research_id)
	save()


## The secondary skill a Town's Heroes favor; "" for none.
func favored_skill(town_id: String) -> String:
	return String(_favored_skills.get(town_id, ""))


## Sets the secondary skill a Town's Heroes favor ("" for none): saved now.
func set_favored_skill(town_id: String, skill_id: String) -> void:
	if skill_id.is_empty():
		_favored_skills.erase(town_id)
	else:
		_favored_skills[town_id] = skill_id
	save()


## The Tavern's goal ids on offer for the next run (TavernGoals.offers() draws
## them when empty).
func tavern_offers() -> Array:
	return _tavern["offers"].duplicate()


## The goals the Tavern offers until one is taken: saved now.
func set_tavern_offers(goal_ids: Array) -> void:
	_tavern["offers"] = goal_ids.duplicate()
	save()


## {goal, mode}: the goal chosen for the next run ("" for none) and how it wins.
func tavern_goal() -> Dictionary:
	return {"goal": _tavern["goal"], "mode": _tavern["mode"]}


## Chooses the Tavern's goal for the next run and how it wins: saved now.
func set_tavern_goal(goal_id: String, mode: String) -> void:
	_tavern["goal"] = goal_id
	_tavern["mode"] = mode
	save()


## The game's length chosen at the Tavern, in Months; 0 for the usual one.
func tavern_months() -> int:
	return int(_tavern["months"])


## Sets the game's length in Months (0 for the usual one): saved now.
func set_tavern_months(months: int) -> void:
	_tavern["months"] = maxi(months, 0)
	save()


## Best first. Each entry: hero, days, creatures_defeated, seed, victory,
## game_version (the game it was played on; older entries have
## none), and optionally goal (its name), score (what it ranks by in place of days: a
## goal's reward and an Impossible+ tier multiply it), secondary_hero (the
## Secondary Hero's id) and difficulty (its name with the tier, "Impossible+3";
## older entries have none). Records (is_record) come first, older runs after.
func high_scores() -> Array:
	var result := _high_scores.duplicate(true)
	result.sort_custom(_is_better)
	return result


## Whether a run, from its game_version, counts as a record: played on
## balance.json's records_from or later. Runs with no version are older.
static func is_record(game_version: String) -> bool:
	if game_version.is_empty():
		return false
	var first := str(JsonFile.cached(BALANCE_PATH).get("records_from", ""))
	return first.is_empty() or not GameFolder.version_newer(first, game_version)


## Records a finished run in the high scores, keeps them best first and drops
## those past balance.json's high_scores_kept. review: what the run's end screen
## shows (its stats without the run log, with the Hero's build as "end"), so
## the High Scores can open it again; {} for none.
func add_high_score(hero_id: String, days: int, creatures_defeated: int, run_seed: int,
		victory := false, goal := "", score := -1, retreat := false, secondary_hero := "", difficulty := "",
		review := {}) -> void:
	var entry := {
		"hero": hero_id,
		"days": days,
		"creatures_defeated": creatures_defeated,
		"seed": run_seed,
		"victory": victory,
		"game_version": String(ProjectSettings.get_setting("application/config/version", "")),
	}
	# A Tactical retreat (Town Portal) is neither Victory nor Defeat.
	if retreat:
		entry["retreat"] = true
	if not goal.is_empty():
		entry["goal"] = goal
	if score >= 0:
		entry["score"] = score
	if not secondary_hero.is_empty():
		entry["secondary_hero"] = secondary_hero
	if not difficulty.is_empty():
		entry["difficulty"] = difficulty
	if not review.is_empty():
		entry["review"] = review.duplicate(true)
	_high_scores.append(entry)
	_high_scores.sort_custom(_is_better)
	var kept: Variant = JsonFile.load_field(BALANCE_PATH, "high_scores_kept")
	if kept != null:
		_high_scores = _high_scores.slice(0, int(kept))
	save()


## The last runs' stats, newest first: what Events.run_ended's stats hold (with
## "history", the graphs' samples), plus "victory".
func recent_runs() -> Array:
	return _recent_runs.duplicate(true)


## Keeps a finished run's stats for the High Scores' Recent Runs, dropping the
## oldest past balance.json recent_runs_kept.
func add_recent_run(stats: Dictionary) -> void:
	_recent_runs.push_front(stats.duplicate(true))
	var kept: Variant = JsonFile.load_field(BALANCE_PATH, "recent_runs_kept")
	_recent_runs = _recent_runs.slice(0, int(kept) if kept != null else 10)
	save()


## JSON keeps every number as a float: whole ones come back as ints, as the run
## had them, so the screens show "24", not "24.0".
static func whole_numbers(value: Variant) -> Variant:
	if value is float and is_equal_approx(value, roundf(value)) and absf(value) < 1e15:
		return int(value)
	if value is Dictionary:
		var result := {}
		for key: Variant in value:
			result[key] = whole_numbers(value[key])
		return result
	if value is Array:
		return value.map(whole_numbers)
	return value


# High scores' order: records before older runs; then the higher score (or Days
# survived) first; on a tie, the one that defeated more creatures.
func _is_better(a: Dictionary, b: Dictionary) -> bool:
	var a_record := is_record(str(a.get("game_version", "")))
	if a_record != is_record(str(b.get("game_version", ""))):
		return a_record
	var a_score := int(a.get("score", a["days"]))
	var b_score := int(b.get("score", b["days"]))
	if a_score != b_score:
		return a_score > b_score
	return int(a["creatures_defeated"]) > int(b["creatures_defeated"])


# The least a file must hold to be read as a save at all: a version and a list
# of well-formed high scores. _read_save checks the rest after migrating.
func _is_valid(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	if not (data.get("version") is float and data.get("high_scores") is Array):
		return false
	for entry: Variant in data["high_scores"]:
		if not (entry is Dictionary and entry.get("hero") is String and entry.get("days") is float
				and entry.get("creatures_defeated") is float and entry.get("seed") is float):
			return false
	return true


# Puts saved values into Settings, skipping any of the wrong type. _applying
# stops each change from writing the settings file again while this runs.
func _apply_settings(settings: Dictionary, version: int) -> void:
	_applying = true
	for key in SAVED_SETTINGS:
		var value: Variant = settings.get(key)
		# JSON has no whole numbers.
		if value is float and Settings.get(key) is int and is_equal_approx(value, roundf(value)):
			value = int(value)
		if value != null and typeof(value) == typeof(Settings.get(key)):
			Settings.set(key, value)
	# Settings from before screen_mode kept only fullscreen, the borderless way.
	if not settings.has("screen_mode") and settings.get("fullscreen") == true:
		Settings.screen_mode = "borderless"
	# Off was only the old default: on once for everyone, and the next save of the
	# settings keeps what the player makes of it.
	if version < 2:
		Settings.town_spell_bans = true
	# On was only the old default (off since 2026-12-22): off once for everyone.
	if version < 3:
		Settings.ultimate_procs_stacked = false
	_applying = false


# Any setting changed by the player is written at once.
func _on_settings_changed() -> void:
	if not _applying:
		save_settings()


# Moves a file that can't be used aside as <file>.reset.bak, so it is never
# lost, before a good copy or the defaults take its place.
func _back_up(file_path: String, reason: String) -> void:
	push_warning("SaveData: %s was reset because %s. A copy is in %s%s" % [file_path, reason, file_path, RESET_BACKUP])
	# An earlier reset's copy may be the one with the progress: it keeps its date in its name.
	if FileAccess.file_exists(file_path + RESET_BACKUP):
		var stamp := Time.get_datetime_string_from_unix_time(FileAccess.get_modified_time(file_path + RESET_BACKUP))
		var dated := "%s.reset-%s.bak" % [file_path, stamp.replace(":", "-").replace("T", "_")]
		if not FileAccess.file_exists(dated):
			DirAccess.rename_absolute(file_path + RESET_BACKUP, dated)
	var error := DirAccess.rename_absolute(file_path, file_path + RESET_BACKUP)
	if error != OK:
		push_error("SaveData: could not back up %s (%s)" % [file_path, error_string(error)])
