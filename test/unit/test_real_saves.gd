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
