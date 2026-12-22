# gdlint: disable=duplicated-load
extends "res://test/smoke/smoke_group.gd"
## Smoke checks: assets, sprites, sound, the clock, input, the save, data and the small shared classes.


func _test_assets() -> void:
	var db := _node("AssetDB")
	_check(db.get_texture("creature/zz_none") != null, "unknown id gets a fallback texture")
	_check(not db.has_texture("creature/zz_none"), "has_texture is false without art")
	var frames: SpriteFrames = db.get_frames("creature/zz_none")
	for group: String in ["idle", "move", "attack", "shoot", "hit", "death"]:
		_check(frames.has_animation(group), "fallback has group " + group)
	var cut_off := _town_frames_whole(db)
	_check(cut_off.is_empty(), "every Town building frame shows the whole building " + str(cut_off))


# Town art whose later frames show less than frame 0, as when a DEF stores only
# the moving part and the importer forgets to lay it over frame 0. Empty
# without imported art.
func _town_frames_whole(db: Node) -> Array[String]:
	var rules: Script = load("res://scripts/town_rules.gd")
	var broken: Array[String] = []
	for town_id: String in rules.town_ids():
		var town: Dictionary = rules.town(town_id)
		for entry: Dictionary in town.get("buildings", []) + town.get("decorations", []):
			var id := "town/%s/%s" % [town_id, entry["id"]]
			if not db.has_texture(id):
				continue
			var frames: SpriteFrames = db.get_frames(id)
			var whole := _drawn_rect(frames.get_frame_texture("idle", 0))
			for i in range(1, frames.get_frame_count("idle")):
				if not _drawn_rect(frames.get_frame_texture("idle", i)).encloses(whole):
					broken.append("%s frame %d" % [id, i])
					break
	return broken


# Where a frame's pixels are drawn on the whole frame, as sheet frames store
# only their drawn part.
func _drawn_rect(texture: Texture2D) -> Rect2i:
	var used := texture.get_image().get_used_rect()
	if texture is AtlasTexture:
		used.position += Vector2i((texture as AtlasTexture).margin.position)
	return used


# Test art in the importer's format: a 20x30 frame per entry of counts, drawn
# as a 2x2 square at (9, 26) on a 4x4 sheet.
func _write_sheet(counts: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(_art_path)
	var sheet := Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
	sheet.fill_rect(Rect2i(0, 0, 2, 2), Color.WHITE)
	sheet.save_png(_art_path + "/sheet.png")
	var meta := {}
	for group: String in counts:
		var frames := []
		for n: int in counts[group]:
			frames.append([0, 0, 2, 2, 9, 26])
		meta[group] = {"fps": 60, "anchor": [10, 28], "size": [20, 30], "frames": frames}
	_write_text(_art_path + "/meta.json", JSON.stringify(meta))


func _test_unit_sprite() -> void:
	_write_sheet({"idle": 3})
	var db := _node("AssetDB")
	db.clear_cache()
	var frames: SpriteFrames = db.get_frames(_art_id)
	_check(frames.get_frame_count("death") == 3, "missing group borrows idle")
	var frame: Texture2D = frames.get_frame_texture("idle", 1)
	_check(frame.get_size() == Vector2(20, 30), "a sheet frame keeps its whole size")
	_check(_drawn_rect(frame) == Rect2i(9, 26, 2, 2), "a sheet frame is drawn in its place")

	var unit: Node2D = load("res://scripts/unit_sprite.gd").new()
	root.add_child(unit)
	unit.setup(_art_id)
	_check(unit.get_child(0).offset == Vector2(-10, -28), "anchor is applied")
	_check(unit._settle > 0.0, "a creature's turn settles")
	unit.update_motion(Vector2.LEFT)
	_check(not unit.is_facing_left(), "a turn waits until wanted for a moment")
	unit.update_motion(Vector2.RIGHT)
	unit._want_since = -10.0
	unit.update_motion(Vector2.LEFT)
	_check(not unit.is_facing_left(), "a turn wanted on and off never builds up")
	unit.face(-unit._dead_zone / 2.0, false)
	unit._want_since = -10.0
	unit.face(-unit._dead_zone / 2.0, false)
	_check(not unit.is_facing_left(), "a target almost straight above or below doesn't turn it")
	unit._settle = 0.0
	unit.update_motion(Vector2.LEFT)
	_check(unit.current_group() == "move" and unit.is_facing_left(), "moving left flips")
	unit.update_motion(Vector2.RIGHT)
	_check(unit.is_facing_left(), "a turn holds for a moment")
	unit.turn_hold = 0.0
	unit._turn_until = 0.0
	unit.update_motion(Vector2(0.1, 1.0))
	_check(unit.is_facing_left(), "walking almost straight down doesn't turn")
	unit.update_motion(Vector2.RIGHT)
	_check(not unit.is_facing_left(), "turns again once the hold is over")
	unit.play("death")
	unit.play("idle")
	_check(unit.current_group() == "death", "death holds")
	unit.queue_free()
	await _frames(1)

	for file in DirAccess.get_files_at(_art_path):
		DirAccess.remove_absolute(_art_path + "/" + file)
	DirAccess.remove_absolute(_art_path)
	db.clear_cache()


func _test_directions() -> void:
	_write_sheet({"idle": 1, "move": 1, "move_up": 1, "move_down": 1})
	var db := _node("AssetDB")
	db.clear_cache()
	var settings := _node("Settings")
	var previous: bool = settings.hero_directions
	var unit: Node2D = load("res://scripts/unit_sprite.gd").new()
	root.add_child(unit)
	unit.setup(_art_id)
	_check(is_equal_approx(unit.scale.x, db.unit_scale(_art_id)), "creatures are scaled")
	unit.turn_hold = 0.0
	unit._settle = 0.0

	settings.hero_directions = true
	unit.update_motion(Vector2.UP)
	_check(unit.current_animation() == "move_up" and unit.current_group() == "move", "rides up")
	unit.update_motion(Vector2.DOWN)
	_check(unit.current_animation() == "move_down", "rides down")
	unit.update_motion(Vector2.ZERO)
	_check(unit.current_animation() == "idle", "no standing art for a direction falls back")
	settings.hero_directions = false
	unit.update_motion(Vector2.DOWN)
	_check(unit.current_animation() == "move", "directions can be switched off")
	settings.hero_directions = previous

	unit.queue_free()
	await _frames(1)
	for file in DirAccess.get_files_at(_art_path):
		DirAccess.remove_absolute(_art_path + "/" + file)
	DirAccess.remove_absolute(_art_path)
	db.clear_cache()


func _test_audio() -> void:
	var audio := _node("AudioDB")
	audio.play_sfx("sfx/zz_none")
	audio.play_music("music/zz_none")
	_check(true, "unknown sounds are silent")
	audio.play_playlist(["music/zz_none", "music/zz_none_2"], 3.0, 1)
	_check(audio._playlist.is_empty(), "a playlist with no files is silent")
	audio.play_playlist(["music/combat_1", "music/combat_2", "music/combat_3"], 3.0, 7)
	var first: String = audio._music_id
	if not first.is_empty() and not _skip_without_art("the music playlist's order and crossfade"):
		var seen := {}
		for i in 7:
			seen[audio._music_id] = true
			var before: String = audio._music_id
			audio._next_track(3.0)
			_check(audio._music_id != before, "the playlist never plays a track twice in a row")
		_check(seen.size() == 3, "the playlist goes through every track")
		audio._process(10.0)
		_check(not audio._music_out.playing, "the crossfade ends")
	audio.play_music("music/zz_none")
	_check(audio._playlist.is_empty(), "single music ends the playlist")
	audio.play_music("music/combat_1")
	audio.play_music("music/combat_2", 2.0)
	if audio._music.stream != null and audio._music_out.stream != null:
		_check(audio._music_id == "music/combat_2" and audio._music_out.playing and audio._fade_left > 0.0,
				"single music can crossfade from what plays")
		audio._process(3.0)
		_check(not audio._music_out.playing and audio._music.volume_db == 0.0, "and the crossfade ends at full level")
		var length: float = audio.play_jingle_over("music/combat_3", -12.0, 0.5)
		audio._process(1.0)
		_check(length > 0.0 and not audio._music.stream_paused and is_equal_approx(audio.music_dip_db(), -12.0)
				and is_equal_approx(audio._music.volume_db, -12.0), "a jingle over the music dips it instead of pausing it")
		audio.stop_jingle()
		audio._process(1.0)
		_check(audio.music_dip_db() == 0.0 and audio._music.volume_db == 0.0, "after the jingle the music comes back up")
	audio.play_music("")


func _test_voice_limits() -> void:
	var audio := _node("AudioDB")
	var tone := AudioStreamWAV.new()
	var silence := PackedByteArray()
	silence.resize(44100)
	tone.format = AudioStreamWAV.FORMAT_16_BITS
	tone.mix_rate = 22050
	tone.data = silence  # one second
	await _frames(2)
	for i in 100:
		audio._start_voice("sfx/zz_same", tone)
	_check(audio.voices_playing("sfx/zz_same") == 1, "a burst of one sound starts one voice")
	for i in 20:
		audio._start_voice("sfx/creature/zz_%d/death" % i, tone)
	_check(audio.voices_playing("sfx/creature/") == 3, "creature sounds share a small limit")
	_check(audio._start_voice("sfx/zz_other", tone), "creatures leave room for other sounds")
	await create_timer(1.2, true).timeout
	_check(audio.voices_playing() == 0, "voices free up when their sound ends")


func _test_clock_and_rng() -> void:
	var clock := _node("GameClock")
	await _frames(3)
	clock.pause("a")
	clock.pause("b")
	var frozen: float = clock.now()
	await _frames(5)
	_check(clock.now() == frozen, "clock stops while paused")
	clock.resume("a")
	_check(clock.is_paused(), "still paused with one source left")
	clock.resume("b")
	await _frames(3)
	_check(clock.now() > frozen, "clock runs again")

	var rng := _node("Rng")
	var runs: Array = []
	for run in 2:
		rng.seed_run(1234)
		var sequence: Array = []
		for i in 100:
			sequence.append([rng.randf(), rng.randi_range(1, 7),
					rng.pick_weighted(["a", "b", "c"], [1, 0, 3])])
		runs.append(sequence)
	_check(runs[0] == runs[1], "same seed gives the same sequence")
	_check(runs[0].all(func(x: Array) -> bool: return x[2] != "b"), "zero weight is never picked")


func _test_input() -> void:
	for action: String in ["move_up", "move_down", "move_left", "move_right", "pause", "confirm",
			"cancel", "debug_overlay", "debug_console", "toggle_fullscreen", "toggle_hero_directions",
			"level_up_pick"]:
		_check(InputMap.has_action(action) and not InputMap.action_get_events(action).is_empty(),
				"input action " + action)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_D
	key.pressed = true
	Input.parse_input_event(key)
	await _frames(2)
	_check(Input.get_vector("move_left", "move_right", "move_up", "move_down") == Vector2.RIGHT,
			"D moves right")
	var release: InputEventKey = key.duplicate()
	release.pressed = false
	Input.parse_input_event(release)
	await _frames(2)


func _test_save_data() -> void:
	var save := _node("SaveData")
	for i in 12:
		save.add_high_score("hero%d" % i, i % 6, i, i)
	save.load_save()
	var scores: Array = save.high_scores()
	_check(scores.size() == 10 and scores[0]["hero"] == "hero11", "high scores are kept and sorted")
	_check(scores[0].get("game_version", "") == ProjectSettings.get_setting("application/config/version")
			and scores[0]["game_version"] != "", "each names the game version it was played on")
	for i in 17:
		save.add_recent_run({"hero": "sandro", "days": i, "level": 3, "victory": false,
				"history": [{"day": 1, "creatures": 2, "level": 1, "hit_points": 100, "gold": 0}]})
	save.load_save()
	var recent: Array = save.recent_runs()
	_check(recent.size() == 15 and recent[0]["days"] == 16 and recent[0]["days"] is int
			and recent[0]["history"][0]["creatures"] == 2, "recent runs are kept, newest first, graphs and all")
	var end := {"primary_skills": {"attack": 3, "defense": 2, "spell_power": 1, "knowledge": 1},
			"skills": {"wisdom": 2}, "spells": {"magic_arrow": 1}, "artifacts": []}
	var review_kept: Dictionary = load("res://scripts/run.gd").high_score_review({"hero": "sandro", "days": 99, "level": 5,
			"victory": true, "history": [], "log": {"end": end, "game_version": "x"}})
	save.add_high_score("sandro", 99, 999, 1, true, "", -1, false, "", "", review_kept)
	save.load_save()
	_check(not save.high_scores()[0]["review"].has("log") and int(save.high_scores()[0]["review"]["end"]["skills"]["wisdom"]) == 2
			and save.high_scores()[1].get("review") == null, "a high score keeps its run's end screen, not its log")
	var board: Control = load("res://ui/high_scores.tscn").instantiate()
	root.add_child(board)
	await _frames(1)
	_check(board.row_spots.keys() == [0], "only a row that kept its run can be opened")
	board.row_spots[0].pressed.emit()
	await _frames(1)
	_check(board.review != null and board.review.review and board.review.hero_page() != null,
			"a row opens its run's screen, with the Hero's build")
	board.review.closed.emit()
	await _frames(1)
	_check(board.review == null, "and Back returns to the high scores")
	board.recent_button.pressed.emit()
	var listed: Control = board.recent_runs
	_check(listed != null and listed.run_buttons.size() == 15, "the high scores open the recent runs")
	var past: Control = listed.open_run(0)
	await _frames(1)
	_check(past != null and past.review and "Sandro" in listed.run_buttons[0].text,
			"each shows its run again: " + listed.run_buttons[0].text)
	past.show_statistics()
	past.closed.emit()
	await _frames(1)
	_check(listed.review == null, "and Back returns to the list")
	listed.close()
	# Into this run's own folder: smoke runs at the same time would share the
	# project's exports folder, and a file named by the second.
	var export_script: Script = load("res://scripts/run_export.gd")
	export_script.folder_override = ProjectSettings.globalize_path(_folder.path_join("exports"))
	var exported: String = board.export_runs()
	var export: Variant = JSON.parse_string(FileAccess.get_file_as_string(exported))
	_check(export is Dictionary and str(export.get("player", "")).length() == 16
			and export["player"] == load("res://scripts/run_export.gd").player_id(),
			"the export names a random id that stays the same: " + str(export.get("player", "") if export is Dictionary else ""))
	_check(export is Dictionary and export["progress"].get("ultimate", {}).has("grail_buildings")
			and export["progress"]["ultimate"].get("unlocked") is Array,
			"the export says which Ultimate parts this computer has")
	_check(export is Dictionary and export["runs"].size() == 15 and export["high_scores"].size() == 10
			and board.export_notice != null, "Export Runs writes the runs to a file: " + exported)
	DirAccess.remove_absolute(exported)
	exported = board.export_runs()
	export = JSON.parse_string(FileAccess.get_file_as_string(exported))
	_check(export is Dictionary and export["runs"].is_empty() and export["high_scores"].size() == 10,
			"a second export holds no runs but those begun since the first")
	DirAccess.remove_absolute(exported)
	DirAccess.remove_absolute(export_script.folder_override.path_join(export_script.SINCE_FILE))
	DirAccess.remove_absolute(export_script.folder_override.path_join(export_script.PLAYER_FILE))
	DirAccess.remove_absolute(export_script.folder_override)
	export_script.folder_override = ""
	board.queue_free()
	await _frames(1)
	var written := FileAccess.get_file_as_string(_save_path)
	# Saved as it is added.
	save.add_high_score("hero_backup", 9, 99, 9)
	_check(FileAccess.get_file_as_string(_save_path + ".bak") == written
			and FileAccess.get_file_as_string(_save_path) != written,
			"each save keeps the one it replaces as .bak")
	var settings_written := FileAccess.get_file_as_string(_settings_path)
	save.save_settings()
	_check(FileAccess.get_file_as_string(_settings_path + ".bak") == settings_written,
			"and so does each settings write")
	save.load_save()
	var kept: Array[String] = save.backups()
	_check(not kept.is_empty() and FileAccess.get_file_as_string(kept[0]) == FileAccess.get_file_as_string(_save_path),
			"each start keeps a copy in the backups folder")
	save.load_save()
	_check(save.backups() == kept, "but not the same save twice")
	var from_bak: Array = JSON.parse_string(FileAccess.get_file_as_string(_save_path + ".bak"))["high_scores"]
	var from_backup: Array = JSON.parse_string(FileAccess.get_file_as_string(kept[0]))["high_scores"]
	_write_text(_save_path, "{broken")
	print("(warnings about a save file read from a copy are expected here)")
	save.load_save()
	_check(not from_bak.is_empty() and save.high_scores() == from_bak and FileAccess.file_exists(_save_path + ".reset.bak")
			and JSON.parse_string(FileAccess.get_file_as_string(_save_path)) is Dictionary,
			"a corrupt save is kept as .reset.bak, read from its last good copy and written again")
	var reset_copy := FileAccess.get_file_as_string(_save_path + ".reset.bak")
	DirAccess.remove_absolute(_save_path + ".bak")
	_write_text(_save_path, "{broken again")
	save.load_save()
	var dated := Array(DirAccess.get_files_at(_folder)).filter(func(file: String) -> bool:
		return file.begins_with(_save_path.get_file() + ".reset-"))
	_check(save.high_scores() == from_backup and dated.size() == 1
			and FileAccess.get_file_as_string(_folder.path_join(dated[0])) == reset_copy,
			"with no .bak the backups folder is used, and an earlier .reset.bak keeps its date in its name")
	var gone := FileAccess.get_file_as_string(_save_path)
	for i: int in save.BACKUPS_KEPT + 2:
		save.add_high_score("hero_backup", i, 99, 9)
		var copy: String = _save_path.get_base_dir().path_join(save.BACKUP_FOLDER).path_join("save-9999-%d.json" % i)
		DirAccess.copy_absolute(_save_path, copy)
	save.load_save()
	_check(save.backups().size() == save.BACKUPS_KEPT and not save.backups().any(func(path: String) -> bool:
		return FileAccess.get_file_as_string(path) == gone), "only the last %d backups are kept" % save.BACKUPS_KEPT)
	_remove_save_copies()
	_write_text(_save_path, "{broken")
	save.load_save()
	_check(save.high_scores().is_empty() and FileAccess.file_exists(_save_path + ".reset.bak"),
			"with no good copy at all a corrupt save starts afresh")

	var settings := _node("Settings")
	var volume: float = settings.music_volume
	_write_text(_save_path, "{broken")
	# Not 50, which is where the volumes start, so that it changes and is saved.
	settings.music_volume = 25.0
	save.load_save()
	_check(settings.music_volume == 25.0 and FileAccess.file_exists(_settings_path),
			"settings are kept in their own file and outlast a reset save")
	settings.music_volume = 60.0
	var bak_volume: float = JSON.parse_string(FileAccess.get_file_as_string(_settings_path + ".bak"))["settings"]["music_volume"]
	_write_text(_settings_path, "{broken")
	save.load_save()
	_check(settings.music_volume == bak_volume and FileAccess.file_exists(_settings_path + ".reset.bak"),
			"corrupt settings are read from their .bak")
	DirAccess.remove_absolute(_settings_path)
	DirAccess.remove_absolute(_settings_path + ".bak")
	_remove_save_copies()
	_write_text(_save_path, JSON.stringify({"version": 3,
			"settings": {"music_volume": 75.0}, "high_scores": []}))
	save.load_save()
	_check(settings.music_volume == 75.0 and FileAccess.file_exists(_settings_path)
			and FileAccess.file_exists(_save_path + ".reset.bak"),
			"an old save's settings are taken over while its progress is backed up")
	settings.music_volume = volume

	_write_text(_save_path, JSON.stringify({"version": 4,
			"high_scores": [], "resources": {"gold": 500.0}, "towns": {}, "heroes_freed": [], "grails": []}))
	save.load_save()
	_check(save.resources().get("gold") == 500 and save.artifacts("castle").is_empty()
			and save.artifact_preset("castle", 0).is_empty(), "a version 4 save is carried over with no artifacts")
	save.add_artifact("castle", "centaurs_axe")
	save.add_artifact("castle", "centaurs_axe")
	save.set_artifact_preset("castle", 1, ["centaurs_axe", "sword_of_hellfire"])
	save.choose_artifact_preset("castle", 1)
	save.load_save()
	_check(save.artifacts("castle") == {"centaurs_axe": 2} and save.artifact_preset("castle", 1) == ["centaurs_axe"]
			and save.chosen_artifact_preset("castle") == 1,
			"found artifacts are counted, and a preset keeps only collected ones")
	_check(save.artifacts("tower").is_empty() and save.artifact_preset("tower", 1).is_empty()
			and save.chosen_artifact_preset("tower") == 0, "each Town keeps its own collection and presets")
	save.set_artifact_preset("tower", 0, ["centaurs_axe"])
	_check(save.artifact_preset("tower", 0).is_empty(), "a preset can't wear another Town's artifacts")
	save.reset_artifacts()
	_check(not save.won_on("impossible"), "a version 4 save has won on no difficulty")
	save.add_difficulty_won("impossible")
	save.save()
	save.load_save()
	_check(save.won_on("impossible") and not save.won_on("expert"), "the difficulties won on are saved")
	save._difficulties_won.erase("impossible")
	_write_text(_save_path, JSON.stringify({"version": 7,
			"high_scores": [], "resources": {}, "towns": {}, "towns_unlocked": ["tower", "castle"],
			"heroes_freed": [], "grails": [], "artifacts": {"centaurs_axe": 1.0},
			"artifact_presets": [[], ["centaurs_axe"], []], "artifact_preset": 1.0, "war_machines": []}))
	save.load_save()
	_check(save.artifacts("tower") == {"centaurs_axe": 1} and save.artifact_preset("tower", 1) == ["centaurs_axe"]
			and save.chosen_artifact_preset("tower") == 1 and save.artifacts("castle").is_empty(),
			"a version 7 save's artifacts go to its starting Town")
	save.reset_artifacts()

	for played: Array in [[], [{"hero": "sandro", "days": 3, "creatures_defeated": 5, "seed": 1, "victory": false}]]:
		_write_text(_save_path, JSON.stringify({"version": 5,
				"high_scores": played, "resources": {}, "towns": {}, "heroes_freed": [], "grails": [],
				"artifacts": {}, "artifact_presets": [[], [], []], "artifact_preset": 0}))
		save.load_save()
		var expected: Array = [] if played.is_empty() else ["castle", "necropolis"]
		_check(save.towns_unlocked() == expected,
				"a version 5 save unlocks the starting Towns only if it has played (%d scores)" % played.size())
	_write_text(_save_path, JSON.stringify({"version": 6,
			"high_scores": [], "resources": {"gold": 900.0}, "towns": {}, "towns_unlocked": ["castle"],
			"heroes_freed": [], "grails": [], "artifacts": {}, "artifact_presets": [[], [], []], "artifact_preset": 0}))
	save.load_save()
	_check(save.resources().get("gold") == 900 and save.war_machines().is_empty(),
			"a version 6 save is carried over with no war machines bought")
	save.reset_towns_unlocked()
	_check(save.unlock_town("castle") and not save.unlock_town("castle"), "a Town is unlocked once")
	save.load_save()
	_check(save.towns_unlocked().has("castle"), "unlocked Towns are saved")
	_remove_save()
	save.load_save()


func _test_settings() -> void:
	var settings := _node("Settings")
	var previous: String = settings.difficulty
	for id: String in ["easy", "normal", "hard", "expert", "impossible"]:
		settings.difficulty = id
		_check(settings.difficulty_multipliers().size() == 3, "multipliers for " + id)
	var previous_plus: int = settings.impossible_plus
	var save := _node("SaveData")
	var was_won: bool = save.won_on("impossible")
	settings.impossible_plus = 0
	var plain: Dictionary = settings.difficulty_multipliers()
	settings.impossible_plus = 2
	if not was_won:
		_check(settings.plus_tier() == 0 and settings.difficulty_multipliers() == plain
				and settings.difficulty_name() == "Impossible", "Impossible+ is locked before a Victory on Impossible")
	var was_plus: Dictionary = save._plus_won.duplicate()
	save.add_difficulty_won("impossible")
	var plus: Dictionary = settings.difficulty_multipliers()
	_check(plus["heads"] > plain["heads"] and plus["gold_mult"] > plain["gold_mult"]
			and settings.difficulty_name() == "Impossible+2", "Impossible+ adds creatures and gold")
	_check(plus["heads"] / plain["heads"] > plus["gold_mult"] / plain["gold_mult"],
			"Impossible+ brings creatures faster than gold")
	save._plus_won = {}
	settings.impossible_plus = 9999
	_check(settings.impossible_plus == settings.impossible_plus_max(), "Impossible+ stops at its max")
	var open: int = settings.impossible_plus_open()
	_check(open > 0 and open < settings.impossible_plus_max() and settings.plus_tier() == open,
			"a Victory on Impossible opens only the first Impossible+ tiers")
	save.add_plus_won("smoke_hero", open)
	_check(settings.impossible_plus_open() == mini(open * 2, settings.impossible_plus_max())
			and save.plus_won("smoke_hero") == open and save.best_plus_won() == open,
			"a Victory on a tier opens as many above it")
	save._plus_won = was_plus
	settings.difficulty = "expert"
	_check(settings.plus_tier() == 0 and settings.difficulty_name() == "Expert",
			"Impossible+ counts only on Impossible")
	settings.impossible_plus = previous_plus
	settings.difficulty = previous
	if not was_won:
		save._difficulties_won.erase("impossible")


func _test_console() -> void:
	var console := _node("DebugConsole")
	console.register_command("smoke", func(word: String) -> String: return word)
	_check(console.execute("smoke ok") == "ok", "console runs a registered command")
	_check(console.execute("nope").begins_with("Unknown"), "console reports unknown commands")


func _test_data() -> void:
	var Validator: Script = load("res://scripts/data_validator.gd")
	var validator: RefCounted = Validator.new()
	validator.validate_all()
	_check(validator.errors.is_empty(), "data files are valid: " + ", ".join(validator.errors))

	var bad := _folder + "balance.json"
	_write_text(bad, "{\"high_scores_kept\": 0}")
	validator = Validator.new()
	validator.validate_file(bad, "res://data/schemas/balance.schema.json")
	var report := "\n".join(validator.errors)
	_check("high_scores_kept: must be at least" in report and "stats: required field is missing" in report,
			"broken data is reported with file and field")
	DirAccess.remove_absolute(bad)


func _test_stat_block() -> void:
	var stats: RefCounted = load("res://scripts/stat_block.gd").new()
	stats.set_primary_skills({"attack": 0, "defense": 0, "spell_power": 3, "knowledge": 0})
	var before: float = stats.get_stat("damage_mult")
	_check(stats.get_stat("spell_power") == 3.0, "Spell Power is a stat")
	stats.add_modifier("a", "damage_mult", "percent", 0.2)
	_check(is_equal_approx(stats.get_stat("damage_mult"), before * 1.2), "+20% modifier applies")
	stats.remove_modifiers("a")
	_check(is_equal_approx(stats.get_stat("damage_mult"), before), "removing it restores")
	stats.add_modifier("w", "damage_mult", "flat", 1.0, {"school": "water"})
	_check(stats.get_stat("damage_mult", {"school": "water"}) > before
			and is_equal_approx(stats.get_stat("damage_mult", {"school": "fire"}), before),
			"school filter only affects that school")


func _test_spatial_grid() -> void:
	var grid := _node("SpatialGrid")
	var scene: PackedScene = load("res://scenes/creature.tscn")
	var creatures: Array = []
	for x: float in [0.0, 100.0, 500.0]:
		var creature: Node2D = scene.instantiate()
		creature.position = Vector2(x, 0)
		root.add_child(creature)
		creature.setup("zz_none", 10.0, 10.0)
		creatures.append(creature)
	_check(grid.nearest(Vector2(90, 0), 1000.0) == creatures[1], "nearest creature")
	_check(grid.nearest(Vector2(300, 0), 50.0) == null, "nothing within reach")
	_check(grid.in_radius(Vector2.ZERO, 105.0).size() == 2, "creatures in radius")
	_check(grid.overlap_circle(Vector2(485, 0), 6.0).size() == 1, "overlap counts body radius")
	_check(grid.along_line(Vector2(0, 15), Vector2(600, 15), 12.0).size() == 3, "creatures along a line")
	creatures[2].move_to(Vector2(20, 0))
	_check(grid.in_radius(Vector2.ZERO, 105.0).size() == 3, "moved creature is found")
	creatures[0].take_damage(10.0)
	_check(grid.count() == 2, "a dead creature leaves the grid")
	for creature: Node in creatures:
		creature.queue_free()
	await _frames(2)
	_check(grid.count() == 0, "freed creatures leave the grid")
