extends GutTest
## Uninstall's checks and its keeping of the save, in test folders. The script that
## removes the folder never runs here (Uninstall.launch is off outside an export).

const PreRun := preload("res://test/support/pre_run.gd")

var _base := GameFolder.clean(ProjectSettings.globalize_path(PreRun.folder + "uninstall/"))


func before_each() -> void:
	_clear(_base)
	DirAccess.make_dir_recursive_absolute(_base)
	# The real user folder is never read or written here.
	GameFolder.outside = _base.path_join("Outside") + "/"
	DirAccess.make_dir_recursive_absolute(GameFolder.outside)


func after_each() -> void:
	GameFolder._root = ""
	GameFolder.outside = "user://"
	GameFolder.playtest = false


func test_a_game_not_installed_has_nothing_to_uninstall() -> void:
	GameFolder._root = "user://"
	assert_false(Uninstall.launch, "the removing script never runs from tests")
	assert_ne(Uninstall.problem(), "", "nothing to remove")
	assert_ne(Uninstall.start(true), "", "and start() says so")


func test_an_install_can_be_uninstalled() -> void:
	GameFolder._root = _fake_install("Game") + "/"
	assert_eq(Uninstall.problem(), "")
	assert_eq(Uninstall.install_folder(), _base.path_join("Game"))


func test_a_homm3_folder_is_never_uninstalled() -> void:
	# A HoMM3 folder that somehow holds the marker and the game itself.
	var folder := _fake_install("HoMM3")
	_touch(folder.path_join(GameFolder.HOMM_EXE))
	DirAccess.make_dir_recursive_absolute(folder.path_join(GameFolder.HOMM_DATA))
	GameFolder._root = folder + "/"
	assert_ne(Uninstall.problem(), "", "refused")


func test_a_folder_without_the_game_is_left_alone() -> void:
	var folder := _fake_install("Game")
	DirAccess.remove_absolute(folder.path_join(GameFolder.EXE_NAME))
	GameFolder._root = folder + "/"
	assert_ne(Uninstall.problem(), "", "no whole install, nothing removed")


func test_kept_saves_go_where_a_new_install_finds_them() -> void:
	var folder := _fake_install("Game")
	_write(folder.path_join(GameFolder.SAVE_FOLDER + SaveData.SAVE_FILE), "progress")
	_write(folder.path_join(GameFolder.SAVE_FOLDER + "settings.json"), "settings")
	_write(folder.path_join(GameFolder.SAVE_FOLDER + GameFolder.VERSIONS_FOLDER + "0.5.20/" + SaveData.SAVE_FILE), "older")
	_write(GameFolder.outside + GameFolder.SAVE_FOLDER + SaveData.SAVE_FILE, "from before the install")
	GameFolder._root = folder + "/"
	assert_eq(Uninstall.start(true), "")
	var kept := Uninstall.kept_saves()
	assert_eq(kept, GameFolder.outside + GameFolder.SAVE_FOLDER)
	assert_eq(FileAccess.get_file_as_string(kept + SaveData.SAVE_FILE), "progress", "the install's save is kept")
	assert_eq(FileAccess.get_file_as_string(kept + "settings.json"), "settings", "with its settings")
	assert_eq(FileAccess.get_file_as_string(kept + GameFolder.VERSIONS_FOLDER + "0.5.20/" + SaveData.SAVE_FILE), "older",
			"and the saves of earlier versions")
	assert_eq(FileAccess.get_file_as_string(kept + Uninstall.BEFORE_FOLDER + SaveData.SAVE_FILE), "from before the install",
			"what was there before is kept apart")


func test_a_save_already_kept_is_asked_about() -> void:
	var folder := _fake_install("Game")
	_write(Uninstall.kept_saves() + SaveData.SAVE_FILE, "another copy's")
	assert_false(Uninstall.replaces_saves(folder), "this one has no save to keep")
	_write(folder.path_join(GameFolder.SAVE_FOLDER + SaveData.SAVE_FILE), "progress")
	assert_true(Uninstall.replaces_saves(folder))
	assert_false(Uninstall.replaces_saves(_fake_install("Away", true)), "its saves are there already")


func test_no_earlier_save_makes_no_before_folder() -> void:
	var folder := _fake_install("Game")
	_write(folder.path_join(GameFolder.SAVE_FOLDER + SaveData.SAVE_FILE), "progress")
	assert_false(Uninstall.replaces_saves(folder))
	assert_true(Uninstall.keep_saves(folder))
	assert_false(DirAccess.dir_exists_absolute(Uninstall.kept_saves() + Uninstall.BEFORE_FOLDER))


func test_saves_kept_outside_stay_where_they_are() -> void:
	var folder := _fake_install("Game", true)
	_write(GameFolder.outside + GameFolder.SAVE_FOLDER + SaveData.SAVE_FILE, "progress")
	assert_true(Uninstall.keep_saves(folder))
	assert_eq(FileAccess.get_file_as_string(GameFolder.outside + GameFolder.SAVE_FOLDER + SaveData.SAVE_FILE), "progress")
	assert_false(DirAccess.dir_exists_absolute(Uninstall.kept_saves() + Uninstall.BEFORE_FOLDER), "nothing copied")


func test_the_playtest_keeps_its_saves_in_its_own_place() -> void:
	GameFolder.playtest = true
	assert_eq(Uninstall.kept_saves(), GameFolder.outside + GameFolder.PLAYTEST_FOLDER + "/" + GameFolder.SAVE_FOLDER)
	assert_true(Uninstall.user_data().ends_with("/" + GameFolder.PLAYTEST_FOLDER), "and removes only its own data")


func test_a_playtest_inside_the_install_is_named() -> void:
	var folder := _fake_install("Game")
	assert_eq(Uninstall.playtest_inside(folder), "")
	var inside := _fake_install("Game/" + GameFolder.PLAYTEST_FOLDER)
	_write(inside.path_join(GameFolder.MARKER), JSON.stringify({"version": "0.6.0.1", GameFolder.PLAYTEST_KEY: true}))
	assert_eq(Uninstall.playtest_inside(folder), inside)


func test_the_save_of_a_playtest_inside_is_kept_too() -> void:
	var folder := _fake_install("Game")
	_write(folder.path_join(GameFolder.SAVE_FOLDER + SaveData.SAVE_FILE), "stable progress")
	var inside := _fake_install("Game/" + GameFolder.PLAYTEST_FOLDER)
	_write(inside.path_join(GameFolder.MARKER), JSON.stringify({"version": "0.6.0.1", GameFolder.PLAYTEST_KEY: true}))
	_write(inside.path_join(GameFolder.SAVE_FOLDER + SaveData.SAVE_FILE), "playtest progress")
	var kept := Uninstall.kept_saves(true)
	assert_ne(kept, Uninstall.kept_saves())
	_write(kept + SaveData.SAVE_FILE, "an earlier playtest's")
	assert_true(Uninstall.keep_saves(folder))
	assert_eq(FileAccess.get_file_as_string(kept + SaveData.SAVE_FILE), "playtest progress")
	assert_eq(FileAccess.get_file_as_string(kept + Uninstall.BEFORE_FOLDER + SaveData.SAVE_FILE), "an earlier playtest's",
			"what was there before is kept apart")
	assert_eq(FileAccess.get_file_as_string(Uninstall.kept_saves() + SaveData.SAVE_FILE), "stable progress",
			"and the stable game's goes where it did")


func test_a_playtest_inside_is_kept_when_the_stable_saves_are_outside() -> void:
	var folder := _fake_install("Game", true)
	var inside := _fake_install("Game/" + GameFolder.PLAYTEST_FOLDER)
	_write(inside.path_join(GameFolder.MARKER), JSON.stringify({"version": "0.6.0.1", GameFolder.PLAYTEST_KEY: true}))
	_write(inside.path_join(GameFolder.SAVE_FOLDER + SaveData.SAVE_FILE), "playtest progress")
	assert_true(Uninstall.keep_saves(folder))
	assert_eq(FileAccess.get_file_as_string(Uninstall.kept_saves(true) + SaveData.SAVE_FILE), "playtest progress")


func test_a_replaced_game_left_behind_is_the_games_own() -> void:
	assert_true(Uninstall.is_own(GameFolder.EXE_NAME + GameFolder.REPLACED_SUFFIX))


func test_the_script_gets_the_folder_and_the_user_data_only_when_not_kept() -> void:
	var folder := _fake_install("Game")
	var places: Array[String] = [folder]
	var kept := Uninstall.arguments("C:/Temp/x.ps1", folder, true, places)
	var gone := Uninstall.arguments("C:/Temp/x.ps1", folder, false, places)
	assert_eq(kept[kept.find("-Folder") + 1], folder.replace("/", "\\"), "the install folder, with backslashes")
	assert_eq(kept.find("-UserData"), -1, "kept: the user folder stays")
	assert_eq(gone[gone.find("-UserData") + 1], Uninstall.user_data().replace("/", "\\"), "not kept: it goes too")
	assert_eq(kept[kept.find("-Wait") + 1], str(OS.get_process_id()), "it waits for this game to close")


func test_a_save_another_install_uses_stays() -> void:
	var folder := _fake_install("Game")
	var other := _fake_install("Other", true)
	var places: Array[String] = [folder, other]
	assert_true(Uninstall.user_data_shared(folder, places))
	assert_eq(Uninstall.arguments("C:/Temp/x.ps1", folder, false, places).find("-UserData"), -1, "the other game's save stays")
	assert_false(Uninstall.user_data_shared(other, places), "its own, and the first keeps its save inside")


func test_only_the_games_own_files_are_sent_away() -> void:
	var folder := _fake_install("Game")
	for own: String in ["save/save-0.4.json", "logs/godot.log", "imported/import_report.json", "imported-art-3.pck",
			"LICENSE.txt", "override.cfg", "python/python.exe", "update/x.exe", "exports/runs.json", "import_log.txt",
			"import_progress.tmp", "import_previous.json.part"]:
		_touch(folder.path_join(own))
	for other: String in ["My notes.txt", "Screenshots/one.png", "H3 Survivors backup.exe"]:
		_touch(folder.path_join(other))
	var own_names: Array = Uninstall.own_paths(folder).map(func(path: String) -> String: return path.get_file())
	for own: String in [GameFolder.EXE_NAME, GameFolder.MARKER, "save", "logs", "imported", "imported-art-3.pck",
			"LICENSE.txt", "override.cfg", "python", "update", "exports"]:
		assert_has(own_names, own, "the game's own")
	assert_eq(Uninstall.foreign(folder), [folder.path_join("H3 Survivors backup.exe"), folder.path_join("My notes.txt"),
			folder.path_join("Screenshots")], "the rest stays")
	var list := Uninstall.list_text(folder).split("\n", false)
	var cut := list.find(Uninstall.LIST_BREAK)
	assert_eq(cut, Uninstall.own_paths(folder).size(), "the paths to send away, then the break")
	assert_false(Array(list).slice(0, cut).has(folder.replace("/", "\\")), "never the install folder itself")
	assert_eq(Array(list).slice(cut + 1), [folder.replace("/", "\\")], "which goes only once empty")


func test_a_playtest_inside_is_gone_through_likewise() -> void:
	var folder := _fake_install("Game")
	var inside := _fake_install("Game/" + GameFolder.PLAYTEST_FOLDER)
	_write(inside.path_join(GameFolder.MARKER), JSON.stringify({"version": "0.6.0.1", GameFolder.PLAYTEST_KEY: true}))
	_touch(inside.path_join("save/save-0.4.json"))
	_touch(inside.path_join("keep me.txt"))
	assert_has(Uninstall.own_paths(folder), inside.path_join("save"))
	assert_does_not_have(Uninstall.own_paths(folder), inside, "not the playtest's folder as a whole")
	assert_eq(Uninstall.foreign(folder), [inside.path_join("keep me.txt")])
	assert_eq(Uninstall.folders_to_empty(folder), [inside, folder], "the playtest's emptied first")


func test_a_folder_named_like_the_games_elsewhere_is_not_its_own() -> void:
	assert_true(Uninstall.is_own("SAVE"), "Windows ignores case")
	assert_true(Uninstall.is_own("settings.json.bak"))
	assert_false(Uninstall.is_own("savegames"))
	assert_false(Uninstall.is_own("Heroes3.exe"))


# A folder that looks like an install: its marker and exe.
func _fake_install(folder_name: String, saves_outside := false) -> String:
	var folder := _base.path_join(folder_name)
	_write(folder.path_join(GameFolder.MARKER), JSON.stringify({"version": "0.6.0", "installed": "2026-12-15T12:00:00",
			GameFolder.SAVES_OUTSIDE_KEY: saves_outside}))
	_touch(folder.path_join(GameFolder.EXE_NAME))
	return folder


func _write(file_path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(file_path.get_base_dir())
	var file := FileAccess.open(file_path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _touch(file_path: String) -> void:
	_write(file_path, "x")


func _clear(folder: String) -> void:
	if not DirAccess.dir_exists_absolute(folder):
		return
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	for sub in DirAccess.get_directories_at(folder):
		_clear(folder.path_join(sub))
	DirAccess.remove_absolute(folder)
