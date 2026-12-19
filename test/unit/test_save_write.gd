extends GutTest
## Writing the save: each process writes its own temp file, and the temp files
## a gone process left are cleared, so the save is only ever replaced whole.


func after_each() -> void:
	SaveData.reset_progress()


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
