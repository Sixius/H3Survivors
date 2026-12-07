extends "res://addons/gut/hook_script.gd"
## Before any test: point the save and settings at throwaway files, since changing
## a setting writes them. Your own save is not touched.

## Each run gets its own files (the project folder's hash, then the process id),
## so runs at the same time, from one folder or several, never share a save.
const ROOT := "user://unit_test/"
static var folder := ROOT + "%s-%d/" % [ProjectSettings.globalize_path("res://").md5_text().left(8), OS.get_process_id()]
static var save_path := folder + "save.json"
static var settings_path := folder + "settings.json"


func run() -> void:
	_remove_left_folders()
	DirAccess.make_dir_recursive_absolute(folder)
	var save: Node = gut.get_tree().root.get_node("SaveData")
	save.path = save_path
	save.settings_path = settings_path
	for file_path: String in [save_path, settings_path]:
		if FileAccess.file_exists(file_path):
			DirAccess.remove_absolute(file_path)
	save.load_save()
	# Settings read from the real save would otherwise change what tests see.
	var settings: Node = gut.get_tree().root.get_node("Settings")
	settings.difficulty = "normal"
	settings.faction = "castle"


# A run that stopped before post_run.gd leaves its folder: removed once its process is gone.
func _remove_left_folders() -> void:
	if not DirAccess.dir_exists_absolute(ROOT):
		return
	for name in DirAccess.get_directories_at(ROOT):
		var pid := name.get_slice("-", 1)
		var save: Node = gut.get_tree().root.get_node("SaveData")
		if name.get_slice_count("-") == 2 and pid.is_valid_int() and not save.process_running(int(pid)):
			remove_folder(ROOT + name)


## Removes a folder with everything in it.
static func remove_folder(dir: String) -> void:
	for name in DirAccess.get_directories_at(dir):
		remove_folder(dir.path_join(name))
	for name in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(name))
	DirAccess.remove_absolute(dir)
