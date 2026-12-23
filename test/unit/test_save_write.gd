extends GutTest
## Writing the save: each process writes its own temp file, and the temp files
## a gone process left are cleared, so the save is only ever replaced whole.

## The settings as each test found them: reading a file back here brings the
## values it was written with, as a difficulty an earlier test file was on.
var _before: Dictionary = {}


func before_each() -> void:
	for id: String in SaveData.SAVED_SETTINGS:
		_before[id] = Settings.get(id)


func after_each() -> void:
	SaveData.reset_progress()
	for id: String in _before:
		Settings.set(id, _before[id])


func test_a_write_leaves_no_temp_file() -> void:
	SaveData.save()
	SaveData.save()
	assert_eq(_temps(), [] as Array[String])
	assert_true(FileAccess.file_exists(SaveData.path + SaveData.BACKUP), "the save before is kept")


func test_temp_files_of_gone_processes_are_cleared() -> void:
	# No process has id 2^31-2 on a desktop; the old shared name had no id at all.
	for name: String in [".2147483646" + SaveData.TEMP, SaveData.TEMP, SaveData.BACKUP + ".2147483646" + SaveData.TEMP]:
		var file := FileAccess.open(SaveData.path + name, FileAccess.WRITE)
		file.store_string("{half a sa")
		file.close()
	var own := "%s.%d%s" % [SaveData.path, OS.get_process_id(), SaveData.TEMP]
	var file := FileAccess.open(own, FileAccess.WRITE)
	file.close()
	SaveData.load_save()
	assert_eq(_temps(), [own.get_file()] as Array[String], "only a running process's own temp file stays")
	DirAccess.remove_absolute(own)


# Half-written saves left beside the save.
func _temps() -> Array[String]:
	var found: Array[String] = []
	for file in DirAccess.get_files_at(SaveData.path.get_base_dir()):
		if file.ends_with(SaveData.TEMP):
			found.append(file)
	return found


func test_a_missing_save_is_taken_from_its_copy() -> void:
	SaveData.add_resource("gold", 777)
	SaveData.save()  # the copy one write back holds the gold too
	DirAccess.remove_absolute(SaveData.path)
	SaveData.load_save()
	assert_eq(int(SaveData.resources().get("gold", 0)), 777, "the gold comes back from the copy")
	assert_true(FileAccess.file_exists(SaveData.path), "and the save is written again")


func test_a_newer_games_save_is_left_as_it_is() -> void:
	var text := JSON.stringify({"version": SaveData.VERSION + 1, "resources": {"gold": 5}})
	_write(SaveData.path, text)
	SaveData.load_save()
	assert_eq(SaveData.newer_save_version(), SaveData.VERSION + 1)
	SaveData.add_resource("gold", 100)
	SaveData.save()
	assert_eq(FileAccess.get_file_as_string(SaveData.path), text, "nothing is written over it")
	assert_false(FileAccess.file_exists(SaveData.path + SaveData.RESET_BACKUP), "nor is it moved away")
	_clear_newer()


func test_a_newer_copy_behind_a_broken_save_is_not_passed_over() -> void:
	_write(SaveData.path, "{half a sa")
	_write(SaveData.path + SaveData.BACKUP, JSON.stringify({"version": SaveData.VERSION + 1}))
	SaveData.load_save()
	assert_eq(SaveData.newer_save_version(), SaveData.VERSION + 1, "an older copy never stands in for it")
	assert_eq(FileAccess.get_file_as_string(SaveData.path), "{half a sa")
	_clear_newer()


func test_a_newer_games_settings_are_left_as_they_are() -> void:
	var text := JSON.stringify({"version": SaveData.SETTINGS_VERSION + 1, "settings": {}})
	_write(SaveData.settings_path, text)
	SaveData.load_save()
	SaveData.save_settings()
	assert_eq(FileAccess.get_file_as_string(SaveData.settings_path), text, "nothing is written over them")
	assert_false(FileAccess.file_exists(SaveData.settings_path + SaveData.RESET_BACKUP), "nor are they moved away")
	DirAccess.remove_absolute(SaveData.settings_path)
	SaveData.load_save()
	SaveData.save_settings()


func test_older_settings_get_the_town_spell_bans_on_once() -> void:
	_write(SaveData.settings_path, JSON.stringify({"version": 1, "settings": {"town_spell_bans": false, "grail_hunt": false}}))
	SaveData.load_save()
	assert_true(Settings.town_spell_bans, "turned on")
	assert_false(Settings.grail_hunt, "the rest is kept")
	Settings.town_spell_bans = false
	SaveData.load_save()
	assert_false(Settings.town_spell_bans, "the player's own choice holds from then on")
	Settings.town_spell_bans = true
	Settings.grail_hunt = Settings.default_value("grail_hunt")


func test_older_settings_get_the_stacked_symbols_off_once() -> void:
	_write(SaveData.settings_path, JSON.stringify({"version": 2, "settings": {"ultimate_procs_stacked": true,
			"ultimate_procs_recoloured": false, "town_spell_bans": false}}))
	SaveData.load_save()
	assert_false(Settings.ultimate_procs_stacked, "turned off")
	assert_false(Settings.ultimate_procs_recoloured or Settings.town_spell_bans, "the rest is kept")
	Settings.ultimate_procs_stacked = true
	SaveData.load_save()
	assert_true(Settings.ultimate_procs_stacked, "the player's own choice holds from then on")
	for id: String in ["ultimate_procs_stacked", "ultimate_procs_recoloured", "town_spell_bans"]:
		Settings.set(id, Settings.default_value(id))


# No save and no backup, so none is newer than this game.
func _clear_newer() -> void:
	for file: String in [SaveData.path, SaveData.path + SaveData.BACKUP]:
		DirAccess.remove_absolute(file)
	SaveData.load_save()
	assert_eq(SaveData.newer_save_version(), 0)


func _write(file_path: String, text: String) -> void:
	var file := FileAccess.open(file_path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func test_the_copy_one_write_back_is_the_save_before() -> void:
	SaveData.add_resource("gold", 11)
	var before := FileAccess.get_file_as_string(SaveData.path)
	SaveData.add_resource("gold", 22)
	assert_eq(FileAccess.get_file_as_string(SaveData.path + SaveData.BACKUP), before)
	var written: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SaveData.path))
	assert_eq(int(written["resources"]["gold"]), int(JSON.parse_string(before)["resources"]["gold"]) + 22)
	assert_eq(FileAccess.get_file_as_string(SaveData.path), JSON.stringify(SaveData._save_data(), "\t"),
			"the file is the whole save, as text")


# A folder where the temp file goes stands in for a disk that can't be written.
func test_a_write_that_cannot_be_made_keeps_the_save_and_its_copy_as_they_were() -> void:
	SaveData.add_resource("gold", 11)
	SaveData.add_resource("gold", 11)
	var before := FileAccess.get_file_as_string(SaveData.path)
	var copy_before := FileAccess.get_file_as_string(SaveData.path + SaveData.BACKUP)
	var temp := "%s.%d%s" % [SaveData.path, OS.get_process_id(), SaveData.TEMP]
	DirAccess.make_dir_recursive_absolute(temp)
	SaveData.add_resource("gold", 500)
	assert_push_error("was not written whole")
	DirAccess.remove_absolute(temp)
	assert_eq(FileAccess.get_file_as_string(SaveData.path), before, "the save on disk is the one before")
	assert_eq(FileAccess.get_file_as_string(SaveData.path + SaveData.BACKUP), copy_before, "and so is its copy")
	assert_eq(_temps(), [] as Array[String])
	SaveData.save()
	assert_eq(FileAccess.get_file_as_string(SaveData.path), JSON.stringify(SaveData._save_data(), "\t"),
			"the next write that can be made holds the change")


# A folder with something in it where the copy goes: it can't be replaced.
func test_a_copy_that_cannot_be_kept_does_not_stop_the_write() -> void:
	SaveData.save()
	var copy := SaveData.path + SaveData.BACKUP
	DirAccess.remove_absolute(copy)
	DirAccess.make_dir_recursive_absolute(copy)
	_write(copy.path_join("in_the_way"), "x")
	SaveData.add_resource("gold", 33)
	assert_push_error("cannot keep a copy")
	assert_eq(FileAccess.get_file_as_string(SaveData.path), JSON.stringify(SaveData._save_data(), "\t"))
	DirAccess.remove_absolute(copy.path_join("in_the_way"))
	DirAccess.remove_absolute(copy)
	assert_eq(_temps(), [] as Array[String])


func test_a_settings_file_is_one_of_this_version_or_older_with_a_table_of_settings() -> void:
	assert_true(SaveData._is_settings({"version": float(SaveData.SETTINGS_VERSION), "settings": {}}))
	assert_true(SaveData._is_settings({"version": 1.0, "settings": {"max_fps": 60.0}}))
	for broken: Variant in [null, [], "settings", {}, {"settings": {}}, {"version": 1.0},
			{"version": "1", "settings": {}}, {"version": 1.0, "settings": []}, {"version": 0.0, "settings": {}},
			{"version": SaveData.SETTINGS_VERSION + 1.0, "settings": {}}]:
		assert_false(SaveData._is_settings(broken), JSON.stringify(broken))


func test_a_setting_of_the_wrong_kind_is_passed_over_and_the_rest_read() -> void:
	var fps: int = Settings.max_fps
	var volume: float = Settings.music_volume
	var shake: bool = Settings.camera_shake
	var other := 37.0 if volume != 37.0 else 38.0
	_write(SaveData.settings_path, JSON.stringify({"version": SaveData.SETTINGS_VERSION, "settings": {
			"max_fps": "fast", "camera_shake": 1.0, "music_volume": other, "not_a_setting": true}}))
	SaveData.load_save()
	assert_eq(Settings.max_fps, fps, "a text is no frame rate")
	assert_eq(Settings.camera_shake, shake, "a number is no yes or no")
	assert_eq(Settings.music_volume, other, "the rest is read")
	assert_false(FileAccess.file_exists(SaveData.settings_path + SaveData.RESET_BACKUP), "the file is not reset for it")
	Settings.music_volume = volume
	SaveData.save_settings()


func test_many_changes_in_one_save_write_the_file_once() -> void:
	SaveData.add_resource("gold", 5)
	var before := FileAccess.get_file_as_string(SaveData.path)
	SaveData.save_once(func() -> void:
		SaveData.add_resource("gold", 7)
		SaveData.save_once(func() -> void: SaveData.add_resource("wood", 3))
		assert_eq(FileAccess.get_file_as_string(SaveData.path), before, "nothing is written until the last change"))
	assert_eq(FileAccess.get_file_as_string(SaveData.path + SaveData.BACKUP), before, "one write: the copy is the save before")
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SaveData.path))
	assert_eq([int(saved["resources"]["gold"]), int(saved["resources"]["wood"])], [12, 3])
	SaveData.add_resource("gold", 1)
	assert_ne(FileAccess.get_file_as_string(SaveData.path), JSON.stringify(saved, "\t"), "and later changes save at once again")
	assert_eq(int(JSON.parse_string(FileAccess.get_file_as_string(SaveData.path))["resources"]["gold"]), 13)


func test_missing_settings_are_taken_from_their_copy() -> void:
	var copy := JSON.stringify({"version": SaveData.SETTINGS_VERSION, "settings": {"music_volume": 37.0}})
	var volume := Settings.music_volume
	DirAccess.remove_absolute(SaveData.settings_path)
	_write(SaveData.settings_path + SaveData.BACKUP, copy)
	SaveData.load_save()
	assert_eq(Settings.music_volume, 37.0)
	assert_true(FileAccess.file_exists(SaveData.settings_path), "and they are written again")
	assert_eq(FileAccess.get_file_as_string(SaveData.settings_path + SaveData.BACKUP), copy, "the copy stays whole")
	Settings.music_volume = volume


func test_a_newer_games_settings_copy_is_left_as_it_is() -> void:
	var copy := JSON.stringify({"version": SaveData.SETTINGS_VERSION + 1, "settings": {}})
	DirAccess.remove_absolute(SaveData.settings_path)
	_write(SaveData.settings_path + SaveData.BACKUP, copy)
	SaveData.load_save()
	SaveData.save_settings()
	assert_false(FileAccess.file_exists(SaveData.settings_path), "nothing is written")
	assert_eq(FileAccess.get_file_as_string(SaveData.settings_path + SaveData.BACKUP), copy)
	DirAccess.remove_absolute(SaveData.settings_path + SaveData.BACKUP)
	SaveData.load_save()
	SaveData.save_settings()
