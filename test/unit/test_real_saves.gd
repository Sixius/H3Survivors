extends GutTest
## Saves the game really wrote, one per save version (test/fixtures/saves/
## save-v<version>.json), are read whole by this game: carried over to
## SaveData.VERSION, never reset, their resources and Towns kept. When
## SaveData.VERSION goes up, add a save the new version wrote, so the next
## version is tried against it too.

const FIXTURES := "res://test/fixtures/saves/"

var _path := ""
var _folder := ProjectSettings.globalize_path("user://unit_test/%s/real_saves/" % \
		ProjectSettings.globalize_path("res://").md5_text().left(8))


func before_each() -> void:
	_path = SaveData.path
	_clear()
	DirAccess.make_dir_recursive_absolute(_folder)


func after_each() -> void:
	SaveData.path = _path
	SaveData.load_save()
	_clear()


func test_there_is_a_save_of_this_version() -> void:
	assert_true(FileAccess.file_exists(FIXTURES + "save-v%d.json" % SaveData.VERSION),
			("No save of version %d in %s: copy one this game wrote (user_data/save/%s, after a run) " +
			"to save-v%d.json, so the next version's migration is tried on it.") % [
			SaveData.VERSION, FIXTURES, SaveData.SAVE_FILE, SaveData.VERSION])


func test_every_real_save_is_read_whole() -> void:
	var files := _fixtures()
	assert_gt(files.size(), 0)
	for file in files:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIXTURES + file))
		var copy := _folder.path_join(SaveData.SAVE_FILE)
		DirAccess.remove_absolute(copy + SaveData.RESET_BACKUP)
		DirAccess.copy_absolute(ProjectSettings.globalize_path(FIXTURES + file), copy)
		SaveData.path = copy
		SaveData.load_save()
		assert_false(FileAccess.file_exists(copy + SaveData.RESET_BACKUP), "%s is not reset" % file)
		assert_eq(SaveData.newer_save_version(), 0, file)
		var cap := SaveData.resource_cap()
		for resource: String in data.get("resources", {}):
			var saved := int(data["resources"][resource])
			assert_eq(int(SaveData.resources().get(resource, -1)), mini(saved, cap) if cap >= 0 else saved,
					"%s keeps its %s (up to the cap)" % [file, resource])
		for town: Variant in data.get("towns_unlocked", []):
			assert_true(town in SaveData.towns_unlocked(), "%s keeps %s unlocked" % [file, town])
		SaveData.path = _path


# The kept saves of each version (save-vN.json).
func _fixtures() -> Array[String]:
	var found: Array[String] = []
	for file in DirAccess.get_files_at(FIXTURES):
		if file.begins_with("save-v") and file.get_extension() == "json":
			found.append(file)
	return found


# Empties the test's folder.
func _clear() -> void:
	if not DirAccess.dir_exists_absolute(_folder):
		return
	for sub in DirAccess.get_directories_at(_folder):
		for file in DirAccess.get_files_at(_folder.path_join(sub)):
			DirAccess.remove_absolute(_folder.path_join(sub).path_join(file))
		DirAccess.remove_absolute(_folder.path_join(sub))
	for file in DirAccess.get_files_at(_folder):
		DirAccess.remove_absolute(_folder.path_join(file))


# What a real save written before a field existed is given for it, from that
# save's own data: the field's entry in save_data.gd's head and _migrate's
# comment. A field added later needs its line here.
func _given(field: String, data: Dictionary) -> Variant:
	match field:
		"prestige":
			return 0
		"artifacts_seen":
			# What is in the collections already counts as seen.
			var seen := {}
			for town: String in data["artifacts"]:
				seen[town] = data["artifacts"][town].keys()
			return seen
		"secondary_heroes", "war_machine_options", "ultimate_seen", "plus_won":
			return {}
		"secondary_hero_joins":
			return false
		"difficulties_unlocked":
			# Saves from before the difficulty lock keep every difficulty open.
			return Settings.difficulty_ids()
	return null


# Every number a float and every key in order, whatever wrote it.
func _text(value: Variant) -> String:
	return JSON.stringify(JSON.parse_string(JSON.stringify([value])))


# Reads the save through SaveData.load_save and writes it again; what the file
# then holds, as text.
func _read_and_written(text: String) -> String:
	var copy := _folder.path_join(SaveData.SAVE_FILE)
	_clear()
	var file := FileAccess.open(copy, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	SaveData.path = copy
	SaveData.load_save()
	assert_false(FileAccess.file_exists(copy + SaveData.RESET_BACKUP), "it is not reset")
	SaveData.save()
	var written := FileAccess.get_file_as_string(copy)
	SaveData.path = _path
	return written


# The whole chain on each real save: read, carried over, written. Every field
# the save held is in the file again as it was (resources up to the cap), and
# each field it lacked has what a save of its version is given. The expectation
# comes from the fixture itself, not from a copy of what the game wrote, so it
# holds while VERSION moves and says which field changed.
func test_every_real_save_is_written_again_with_each_field_as_it_was() -> void:
	var cap := SaveData.resource_cap()
	for file in _fixtures():
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIXTURES + file))
		var written: Dictionary = JSON.parse_string(_read_and_written(JSON.stringify(data)))
		assert_eq(int(written["version"]), SaveData.VERSION, file)
		for field: String in written:
			if field == "version":
				continue
			var expected: Variant = data.get(field, _given(field, data))
			assert_not_null(expected, "%s gains %s: say in _given what a save without it is given" % [file, field])
			if field == "resources" and cap >= 0:
				expected = expected.duplicate()
				for resource: String in expected:
					expected[resource] = minf(expected[resource], cap)
			assert_eq(_text(written[field]), _text(expected), "%s: %s" % [file, field])
		for field: String in data:
			assert_true(written.has(field), "%s: %s is written again" % [file, field])


func test_a_save_this_game_wrote_is_written_the_same_again() -> void:
	for file in _fixtures():
		var once := _read_and_written(FileAccess.get_file_as_string(FIXTURES + file))
		assert_eq(_read_and_written(once), once, "%s, read and written a second time" % file)


# The real saves hold no runs: with the runs and High Scores of every earlier
# game put in, those are written again as they were too.
func test_old_runs_and_high_scores_in_a_real_save_are_written_again_as_they_were() -> void:
	var old: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://test/fixtures/runs/old-runs.json"))
	for file in _fixtures():
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIXTURES + file))
		data["recent_runs"] = old["runs"]
		data["high_scores"] = old["high_scores"]
		var written: Dictionary = JSON.parse_string(_read_and_written(JSON.stringify(data)))
		assert_eq(_text(written["high_scores"]), _text(old["high_scores"]), "%s: high scores" % file)
		assert_eq(_text(written["recent_runs"]), _text(old["recent_runs"] if old.has("recent_runs") else old["runs"]),
				"%s: recent runs" % file)
