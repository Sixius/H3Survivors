extends GutTest

const INSTALL_PLACE := "res://ui/install_place.gd"
## GameFolder's install checks: a HoMM3 folder itself, deeper inside one, or a
## folder holding other files is refused, so installing never touches HoMM3.
## The install screen offers Install and Exit, and its places fill the folder box.
## Only begin_install() is tried, into a test folder; no .exe is copied.

var _base := GameFolder.clean(ProjectSettings.globalize_path("user://unit_test/%s/game_folder/" % \
		ProjectSettings.globalize_path("res://").md5_text().left(8)))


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


func test_the_playtest_goes_inside_the_stable_install_with_a_copy_of_its_save() -> void:
	var stable := _fake_install("Stable", "0.5.18")
	_write(stable.path_join(GameFolder.SAVE_FOLDER + SaveData.SAVE_FILE), "stable save")
	_write(stable.path_join("imported/" + GameFolder.IMPORT_REPORT), "report")
	_write(stable.path_join("imported/hero/sheet.png"), "art")
	GameFolder.playtest = true
	var folder := GameFolder.playtest_in(stable)
	assert_eq(folder, stable.path_join(GameFolder.PLAYTEST_FOLDER))
	assert_eq(GameFolder.problem(folder), "", "a Playtest folder inside the install is allowed")
	assert_eq(GameFolder.begin_install(folder, stable, true), "")
	var marker: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join(GameFolder.MARKER)))
	assert_eq(marker[GameFolder.PLAYTEST_KEY], true, "its marker says it is the playtest")
	assert_eq(marker[GameFolder.SAVES_OUTSIDE_KEY], false, "its saves always stay in its own folder")
	assert_eq(FileAccess.get_file_as_string(folder.path_join(GameFolder.SAVE_FOLDER + SaveData.SAVE_FILE)), "stable save",
			"with a copy of the stable save")
	assert_eq(FileAccess.get_file_as_string(folder.path_join("imported/hero/sheet.png")), "art", "and of its art")
	assert_eq(FileAccess.get_file_as_string(stable.path_join(GameFolder.SAVE_FOLDER + SaveData.SAVE_FILE)), "stable save",
			"the stable save is left as it was")
	assert_eq(GameFolder.root(), folder + "/", "from then on the playtest's own folder, imports and all")


func test_a_playtest_update_keeps_its_own_save() -> void:
	var stable := _fake_install("Stable", "0.5.18")
	_write(stable.path_join(GameFolder.SAVE_FOLDER + SaveData.SAVE_FILE), "stable save")
	GameFolder.playtest = true
	var folder := GameFolder.playtest_in(stable)
	assert_eq(GameFolder.begin_install(folder, stable), "")
	_write(folder.path_join(GameFolder.SAVE_FOLDER + SaveData.SAVE_FILE), "playtest progress")
	_touch(folder.path_join(GameFolder.EXE_NAME))
	assert_eq(GameFolder.begin_install(folder, stable), "")
	assert_eq(FileAccess.get_file_as_string(folder.path_join(GameFolder.SAVE_FOLDER + SaveData.SAVE_FILE)),
			"playtest progress", "the stable save is copied only the first time")


func test_the_stable_game_is_never_taken_for_a_playtest_and_back() -> void:
	var stable := _fake_install("Stable", "0.5.18")
	GameFolder.playtest = true
	var folder := GameFolder.playtest_in(stable)
	assert_eq(GameFolder.begin_install(folder, stable), "")
	_touch(folder.path_join(GameFolder.EXE_NAME))
	assert_true(GameFolder.is_playtest_install(folder))
	assert_false(GameFolder.is_playtest_install(stable))
	assert_eq(GameFolder.find_install([folder, stable]), folder)
	assert_eq(GameFolder.last_install_file(), GameFolder.PLAYTEST_LAST_INSTALL,
			"the playtest remembers its install apart from the stable game's")
	assert_eq(GameFolder.default_folder().get_file(), GameFolder.PLAYTEST_NAME, "with no stable install, its own name")
	GameFolder.playtest = false
	assert_eq(GameFolder.last_install_file(), GameFolder.LAST_INSTALL)
	assert_eq(GameFolder.default_folder().get_file(), GameFolder.FOLDER_NAME)
	assert_false(GameFolder.is_playtest_place(folder), "only the playtest may go inside an install")


func test_the_playtest_may_go_inside_a_stable_install_in_homm() -> void:
	var homm := _fake_homm()
	_write(homm.path_join("H3Survivors").path_join(GameFolder.MARKER), "{}")
	_touch(homm.path_join("H3Survivors").path_join(GameFolder.EXE_NAME))
	GameFolder.playtest = true
	assert_eq(GameFolder.problem(homm.path_join("H3Survivors/Playtest")), "")
	assert_eq(GameFolder.in_homm(homm), homm.path_join(GameFolder.PLAYTEST_HOMM_NAME))
	assert_ne(GameFolder.problem(homm.path_join("H3Survivors/Other")), "", "but no other folder")


func test_the_playtest_screen_offers_the_stable_installs_folder_first() -> void:
	var stable := _fake_install("Stable", "0.5.18")
	_write_save(stable, SaveData.VERSION)
	GameFolder.playtest = true
	var screen: Control = autofree(load(INSTALL_PLACE).new())
	screen.look_for_install = false
	screen.stable = stable
	screen.can_install = true
	add_child(screen)
	assert_eq(screen.place, "playtest")
	assert_eq(GameFolder.clean(screen.path_edit.text), GameFolder.playtest_in(stable))
	assert_false(screen.path_edit.editable)
	assert_eq(screen.install_button.text, "Install")
	assert_false(screen.saves_button.visible, "its saves always stay in its own folder")
	assert_true(screen.saves_inside())
	assert_true(screen.save_row.visible, "the stable save is found")
	assert_eq(screen.save_row.tooltip_text, screen.PLAYTEST_SAVE_HINT, "and copied")
	assert_eq(screen.find_children("*", "HommWindow", true, false)[0].title, screen.PLAYTEST_TITLE)


func after_all() -> void:
	_clear(_base)


func test_not_installed_in_the_editor() -> void:
	assert_eq(GameFolder.root(), "user://")
	assert_false(GameFolder.is_installed())
	assert_false(GameFolder.should_offer(), "only an exported game offers to install")
	# The tests' own save (test/support/pre_run.gd) stands in for the game's here.
	var checkout := ProjectSettings.globalize_path("res://")
	assert_eq(GameFolder.save_path(SaveData.SAVE_FILE), checkout + "user_data/save/save-0.4.json",
			"run from Godot, each checkout keeps its own save: 0.4's, not 0.3's save.json")
	assert_true(FileAccess.file_exists(checkout + "user_data/.gdignore"), "which Godot never imports")
	assert_true(SaveData.SAVE_FILE in GameFolder.CARRIED_FILES, "an install carries over this version's save")


func test_a_new_or_empty_folder_is_fine() -> void:
	assert_eq(GameFolder.problem(_base.path_join("New")), "")
	DirAccess.make_dir_recursive_absolute(_base.path_join("Empty"))
	assert_eq(GameFolder.problem(_base.path_join("Empty")), "")


func test_a_folder_with_other_files_is_refused() -> void:
	_touch(_base.path_join("Busy/notes.txt"))
	assert_ne(GameFolder.problem(_base.path_join("Busy")), "")


func test_an_earlier_install_can_be_updated() -> void:
	_touch(_base.path_join("Old").path_join(GameFolder.MARKER))
	_touch(_base.path_join("Old/save.json"))
	assert_eq(GameFolder.problem(_base.path_join("Old")), "")


func test_relative_and_empty_paths_are_refused() -> void:
	assert_ne(GameFolder.problem(""), "")
	assert_ne(GameFolder.problem("Games/H3"), "")
	assert_ne(GameFolder.problem("user://game"), "")


func test_homm_itself_and_deeper_inside_are_refused() -> void:
	var homm := _fake_homm()
	assert_true(GameFolder.is_homm(homm))
	assert_ne(GameFolder.problem(homm), "", "never into HoMM3's own folder")
	assert_ne(GameFolder.problem(homm.path_join("Data/H3Survivors")), "", "nor its Data folder")
	assert_eq(GameFolder.in_homm(homm), homm.path_join("H3Survivors"))
	assert_eq(GameFolder.problem(GameFolder.in_homm(homm)), "", "a new folder inside is fine")
	assert_ne(GameFolder.problem(homm.path_join("Foo")), "", "but no other new folder")
	_touch(homm.path_join("H3 Survivors").path_join(GameFolder.MARKER))
	assert_eq(GameFolder.problem(homm.path_join("H3 Survivors")), "", "an install already there can be updated")
	assert_eq(GameFolder.homm_above(homm.path_join("Maps/Deep")), homm)
	assert_eq(GameFolder.homm_above(_base), "")



func test_folders_are_cleaned() -> void:
	assert_eq(GameFolder.clean("  \"C:\\Games\\HoMM 3\\\"  "), "C:/Games/HoMM 3", "Copy as path's quotes")
	assert_eq(GameFolder.clean("'C:/Games/'"), "C:/Games")
	assert_eq(GameFolder.clean("C:\\"), "C:/", "a drive keeps its slash")
	assert_eq(GameFolder.clean("C:"), "C:/")
	assert_eq(GameFolder.clean("C:/Games//"), "C:/Games")
	assert_eq(GameFolder.in_homm("C:/"), "C:/H3Survivors")
	assert_eq(GameFolder.problem("\"%s\"" % _base.path_join("New")), "", "quotes are taken off")
	assert_ne(GameFolder.problem(_base.path_join("New?")), "", "a character Windows refuses")


func test_the_default_folder_is_named_for_the_game() -> void:
	assert_eq(GameFolder.default_folder().get_file(), GameFolder.FOLDER_NAME)
	assert_true(GameFolder.default_folder().is_absolute_path())


func test_begin_install_moves_this_session_into_the_folder() -> void:
	var folder := _base.path_join("Install")
	assert_eq(GameFolder.begin_install(folder), "")
	assert_true(FileAccess.file_exists(folder.path_join(GameFolder.MARKER)))
	assert_eq(GameFolder.root(), folder + "/")
	assert_eq(GameFolder.problem(folder), "", "installing again over it is allowed")
	GameFolder._root = ""
	assert_eq(GameFolder.root(), "user://", "the editor goes back to the user folder")


func test_begin_install_refuses_homm_without_writing() -> void:
	var homm := _fake_homm()
	var before := DirAccess.get_files_at(homm)
	assert_ne(GameFolder.begin_install(homm), "")
	assert_eq(DirAccess.get_files_at(homm), before)
	assert_eq(GameFolder.root(), "user://")


func test_the_screen_offers_install_and_exit_only() -> void:
	var screen: Control = autofree(load(INSTALL_PLACE).new())
	screen.look_for_install = false
	add_child(screen)
	assert_true(screen.install_button.disabled, "not in the editor")
	assert_eq(screen.exit_button.text, "Exit")
	assert_false(screen.shortcut_button.button_pressed, "no Desktop shortcut unless asked")
	assert_string_contains(screen.shortcut_button.text, "Desktop")
	var shown := 0
	for button in screen.find_children("*", "HommButton", true, false):
		if button.visible and not button in screen.place_buttons.values() and button.text != "Browse":
			shown += 1
	assert_eq(shown, 4, "Install, Exit, and the Desktop Shortcut and Saves switches")


func test_the_screen_fills_each_place() -> void:
	var screen: Control = autofree(load(INSTALL_PLACE).new())
	screen.look_for_install = false
	add_child(screen)
	assert_eq(GameFolder.clean(screen.path_edit.text), GameFolder.default_folder())
	screen.choose("elsewhere")
	assert_eq(screen.path_edit.text, "")
	screen.choose("homm")
	assert_true(screen.place_buttons["homm"].button_pressed)
	assert_false(screen.place_buttons["default"].button_pressed)
	assert_string_contains(screen._note.text, "Nothing of Heroes III is changed")
	screen._picked(_fake_homm())
	assert_eq(GameFolder.clean(screen.path_edit.text), GameFolder.in_homm(_fake_homm()))
	screen.choose("elsewhere")
	_touch(_base.path_join("Games/other.txt"))
	screen._picked(_base.path_join("Games"))
	assert_eq(GameFolder.clean(screen.path_edit.text), _base.path_join("Games").path_join(GameFolder.FOLDER_NAME))


func test_the_homm_folder_itself_is_enough_under_any_place() -> void:
	var homm := _fake_homm()
	var screen: Control = autofree(load(INSTALL_PLACE).new())
	screen.look_for_install = false
	add_child(screen)
	screen.choose("elsewhere")
	screen._picked(homm)
	assert_eq(screen.place, "homm", "picking HoMM3 under Elsewhere")
	assert_eq(GameFolder.clean(screen.path_edit.text), GameFolder.in_homm(homm))
	# Its own folder picked under In HoMM3 Folder.
	screen._picked(GameFolder.in_homm(homm))
	assert_eq(GameFolder.clean(screen.path_edit.text), GameFolder.in_homm(homm))
	# Typed, with a trailing backslash, under Default.
	screen.choose("default")
	screen.path_edit.text = homm.replace("/", "\\") + "\\"
	screen.install()
	assert_eq(screen.place, "homm")
	assert_eq(GameFolder.clean(screen.path_edit.text), GameFolder.in_homm(homm))
	assert_string_contains(screen.status.text, "Only the exported game", "only the editor stops it")
	# Deeper inside, picked under Elsewhere, or typed under In HoMM3 Folder.
	screen.choose("elsewhere")
	_touch(homm.path_join("Maps/map.h3m"))
	screen._picked(homm.path_join("Maps"))
	assert_eq(screen.place, "homm")
	assert_eq(GameFolder.clean(screen.path_edit.text), GameFolder.in_homm(homm))
	screen.path_edit.text = homm.path_join("Foo")
	screen.install()
	assert_eq(GameFolder.clean(screen.path_edit.text), GameFolder.in_homm(homm), "only H3Survivors inside")
	# Not inside HoMM3 under In HoMM3 Folder.
	screen.path_edit.text = _base.path_join("Elsewhere")
	screen.install()
	assert_string_contains(screen.status.text, "Pick your HoMM3 folder")


func test_a_typed_folder_with_files_gets_a_new_folder_inside() -> void:
	var screen: Control = autofree(load(INSTALL_PLACE).new())
	screen.look_for_install = false
	add_child(screen)
	screen.choose("elsewhere")
	_touch(_base.path_join("Games/other.txt"))
	screen.path_edit.text = "\"%s\"" % _base.path_join("Games")
	screen.install()
	assert_eq(GameFolder.clean(screen.path_edit.text), _base.path_join("Games").path_join(GameFolder.FOLDER_NAME))
	assert_string_contains(screen.status.text, "Only the exported game", "only the editor stops it")


func test_the_playtest_never_goes_over_the_stable_game() -> void:
	var stable := _fake_install("Stable", "0.5.18")
	var before := FileAccess.get_file_as_string(stable.path_join(GameFolder.MARKER))
	GameFolder.playtest = true
	assert_string_contains(GameFolder.problem(stable), GameFolder.playtest_in(stable))
	assert_ne(GameFolder.begin_install(stable), "")
	assert_eq(FileAccess.get_file_as_string(stable.path_join(GameFolder.MARKER)), before, "its marker is unchanged")
	DirAccess.remove_absolute(stable.path_join(GameFolder.EXE_NAME))
	assert_ne(GameFolder.problem(stable), "", "nor over one cut short")
	var own := GameFolder.playtest_in(stable)
	assert_eq(GameFolder.begin_install(own), "")
	assert_eq(GameFolder.problem(own), "", "over its own folder it may")
	GameFolder.playtest = false
	assert_eq(GameFolder.problem(own), "", "and the stable game may mend a folder a playtest took")


func test_a_folder_with_files_gets_the_playtests_own_folder_inside() -> void:
	GameFolder.playtest = true
	var screen: Control = autofree(load(INSTALL_PLACE).new())
	screen.look_for_install = false
	add_child(screen)
	screen.choose("elsewhere")
	_touch(_base.path_join("Games/other.txt"))
	assert_eq(screen._target(_base.path_join("Games")), _base.path_join("Games").path_join(GameFolder.PLAYTEST_NAME))


func test_the_import_screen_finds_homm_around_the_folder() -> void:
	var homm := _fake_homm()
	var screen: Control = autofree(load("res://ui/first_run.gd").new())
	assert_eq(screen._homm_for(homm.path_join("Data")), homm)
	assert_eq(screen._homm_for("\"%s\\\"" % homm.replace("/", "\\")), homm)
	assert_eq(screen._homm_for(GameFolder.in_homm(homm)), homm)
	assert_eq(screen._homm_for(_base.path_join("Games")), _base.path_join("Games"))


func test_enter_in_the_import_screens_folder_line_imports() -> void:
	var screen: Control = autofree(load("res://ui/first_run.gd").new())
	screen.importer = autofree(BackgroundImport.new())
	add_child(screen)
	screen._python = ["python"]
	screen._path.text = _base.path_join("No HoMM3 here")
	screen._path.text_submitted.emit(screen._path.text)
	assert_eq(screen._status.text, "That folder does not exist.", "Enter didn't try the folder")


func test_continue_after_the_install_goes_on_to_the_game() -> void:
	var installer: BackgroundInstall = autofree(BackgroundInstall.new())
	var screen: Control = autofree(load(INSTALL_PLACE).new())
	screen.look_for_install = false
	screen.installer = installer
	add_child(screen)
	installer.finished.emit()
	assert_eq(screen.install_button.text, "Continue")
	watch_signals(screen)
	screen.install()
	assert_signal_emitted(screen, "closed", "Continue doesn't install again")
	assert_false(installer.is_running())


func test_an_earlier_install_is_found_with_its_version() -> void:
	var old := _fake_install("Old", "0.4.0")
	_touch(_base.path_join("Half").path_join(GameFolder.MARKER))
	assert_true(GameFolder.is_install(old))
	assert_false(GameFolder.is_install(_base.path_join("Half")), "no game in it")
	assert_eq(GameFolder.find_install([_base.path_join("None"), _base.path_join("Half"), old]), old)
	assert_eq(GameFolder.find_install([_base.path_join("None")]), "")
	assert_eq(GameFolder.install_version(old), "0.4.0")


func test_updating_keeps_the_first_install_date() -> void:
	var old := _fake_install("Old", "0.4.0")
	assert_eq(GameFolder.begin_install(old), "")
	var marker: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(old.path_join(GameFolder.MARKER)))
	assert_eq(marker["installed"], "2026-11-30T12:00:00")
	assert_true(marker.has("updated"))
	assert_eq(marker["version"], ProjectSettings.get_setting("application/config/version", ""))


func test_a_new_install_takes_an_earlier_installs_save_settings_and_art() -> void:
	var old := _fake_install("Old", "0.5.0")
	for file: String in [SaveData.SAVE_FILE, "settings.json", "imported/" + GameFolder.IMPORT_REPORT, "imported/hero/sheet.png"]:
		_write(old.path_join(file), "old " + file)
	var folder := _base.path_join("New")
	assert_eq(GameFolder.begin_install(folder, old), "")
	for file: String in [SaveData.SAVE_FILE, "settings.json", "imported/hero/sheet.png"]:
		var into := folder.path_join(file if file.begins_with("imported/") else GameFolder.SAVE_FOLDER + file)
		assert_eq(FileAccess.get_file_as_string(into), "old " + file, "%s from the earlier install" % file)


func test_a_new_install_takes_saves_from_an_earlier_installs_save_folder() -> void:
	var old := _fake_install("Old", "0.6.0")
	_write(old.path_join(GameFolder.SAVE_FOLDER + SaveData.SAVE_FILE), "kept")
	_write(old.path_join(SaveData.SAVE_FILE), "loose")
	var folder := _base.path_join("New")
	assert_eq(GameFolder.begin_install(folder, old), "")
	assert_eq(FileAccess.get_file_as_string(folder.path_join(GameFolder.SAVE_FOLDER + SaveData.SAVE_FILE)), "kept",
			"the save folder's save before a loose one")


func test_updating_an_old_install_moves_its_saves_into_the_save_folder() -> void:
	var old := _fake_install("Old", "0.5.7")
	for file: String in [SaveData.SAVE_FILE, SaveData.SAVE_FILE + ".bak", "settings.json"]:
		_write(old.path_join(file), "old " + file)
	_touch(old.path_join(SaveData.OLD_SAVE_FILE))
	assert_eq(GameFolder.begin_install(old), "")
	for file: String in [SaveData.SAVE_FILE, SaveData.SAVE_FILE + ".bak", "settings.json"]:
		assert_eq(FileAccess.get_file_as_string(old.path_join(GameFolder.SAVE_FOLDER + file)), "old " + file)
		assert_false(FileAccess.file_exists(old.path_join(file)), "%s moved, not copied" % file)
	assert_true(FileAccess.file_exists(old.path_join(SaveData.OLD_SAVE_FILE)), "0.3's save is left alone")


func test_moving_saves_never_replaces_one_in_the_save_folder() -> void:
	var folder := _base.path_join("Both")
	_write(folder.path_join(SaveData.SAVE_FILE), "loose")
	_write(folder.path_join(SaveData.SAVE_FILE + ".bak"), "loose copy")
	_write(folder.path_join(GameFolder.SAVE_FOLDER + SaveData.SAVE_FILE), "new")
	GameFolder.move_saves(folder + "/")
	assert_eq(FileAccess.get_file_as_string(folder.path_join(GameFolder.SAVE_FOLDER + SaveData.SAVE_FILE)), "new")
	assert_false(FileAccess.file_exists(folder.path_join(GameFolder.SAVE_FOLDER + SaveData.SAVE_FILE + ".bak")),
			"a loose copy doesn't join a newer save")
	assert_eq(FileAccess.get_file_as_string(folder.path_join(SaveData.SAVE_FILE)), "loose", "left where it was")


func test_the_screen_offers_to_update_an_earlier_install() -> void:
	var old := _fake_install("Old", "0.4.0")
	var screen: Control = autofree(load(INSTALL_PLACE).new())
	screen.existing = old
	screen.can_install = true
	add_child(screen)
	assert_eq(screen.place, "installed", "the earlier install comes first")
	assert_eq(GameFolder.clean(screen.path_edit.text), old)
	assert_false(screen.path_edit.editable)
	assert_eq(screen.install_button.text, "Update")
	assert_string_contains(screen.status.text, "0.4.0")
	assert_string_contains(screen.status.text, "kept")
	assert_eq(screen.find_children("*", "HommWindow", true, false)[0].title, screen.UPDATE_TITLE)
	screen.choose("default")
	assert_true(screen.path_edit.editable)
	screen.choose("elsewhere")
	assert_eq(screen.install_button.text, "Install")
	screen._picked(old)
	assert_eq(GameFolder.clean(screen.path_edit.text), old, "Browse onto an install updates it")
	assert_eq(screen.install_button.text, "Update")


func test_no_installed_place_without_an_earlier_install() -> void:
	var screen: Control = autofree(load(INSTALL_PLACE).new())
	screen.look_for_install = false
	add_child(screen)
	assert_false(screen.place_buttons.has("installed"))
	assert_eq(screen.install_button.text, "Install")


func test_the_screen_says_whether_a_savegame_was_found_and_usable() -> void:
	var old := _fake_install("Old", "0.4.0")
	_touch(old.path_join(SaveData.OLD_SAVE_FILE))
	var screen: Control = autofree(load(INSTALL_PLACE).new())
	screen.existing = old
	add_child(screen)
	assert_true(screen.save_row.visible)
	_write_save(old, 13)
	screen.show_save()
	assert_true(screen.save_mark.good, "a 0.4 save is used")
	assert_string_contains(screen.save_row.tooltip_text, "Grail buildings crumble")
	_write_save(old, SaveData.VERSION)
	screen.show_save()
	assert_true(screen.save_mark.good)
	assert_false(screen.save_row.tooltip_text.contains("crumble"))
	var older := _fake_install("Older", "0.3.6")
	_touch(older.path_join(SaveData.OLD_SAVE_FILE))
	assert_eq(screen.save_version(older.path_join(SaveData.OLD_SAVE_FILE)), -1, "a 0.3 save gets the cross")
	screen.choose("elsewhere")
	screen.path_edit.text = _base.path_join("New")
	assert_eq(screen.save_for(screen.path_edit.text), old.path_join(SaveData.SAVE_FILE),
			"a new folder takes the earlier install's save")
	var newer := _fake_install("Newer", "0.5.4")
	_write_save(newer, SaveData.VERSION)
	assert_eq(screen.save_for(newer), newer.path_join(SaveData.SAVE_FILE), "an install keeps its own")
	_write(newer.path_join(GameFolder.SAVE_FOLDER + SaveData.SAVE_FILE), JSON.stringify({"version": SaveData.VERSION}))
	assert_eq(screen.save_for(newer), newer.path_join(GameFolder.SAVE_FOLDER + SaveData.SAVE_FILE),
			"its save folder's save first")


func test_versions_compare_by_number() -> void:
	assert_true(GameFolder.version_newer("0.5.10", "0.5.8"))
	assert_true(GameFolder.version_newer("0.6", "0.5.9"))
	assert_false(GameFolder.version_newer("0.5.8", "0.5.8"))
	assert_false(GameFolder.version_newer("", "0.5.8"))
	assert_true(GameFolder.version_newer("0.5.8", ""))


func test_an_older_version_never_goes_over_a_newer_install() -> void:
	var newer := _fake_install("Newer", "99.0.0")
	assert_string_contains(GameFolder.problem(newer), "99.0.0")
	assert_ne(GameFolder.begin_install(newer), "")
	assert_eq(GameFolder.problem(_fake_install("Older", "0.4.0")), "")


func test_a_new_install_can_keep_its_saves_outside() -> void:
	var old := _fake_install("Old", "0.5.8")
	_write(old.path_join(GameFolder.SAVE_FOLDER + SaveData.SAVE_FILE), "old save")
	var folder := _base.path_join("New")
	assert_eq(GameFolder.begin_install(folder, old, true), "")
	assert_true(GameFolder.keeps_saves_outside(folder))
	assert_eq(GameFolder.save_path("x.json"), GameFolder.outside + GameFolder.SAVE_FOLDER + "x.json")
	assert_eq(FileAccess.get_file_as_string(GameFolder.outside + GameFolder.SAVE_FOLDER + SaveData.SAVE_FILE),
			"old save", "carried into the user folder")
	assert_false(FileAccess.file_exists(folder.path_join(GameFolder.SAVE_FOLDER + SaveData.SAVE_FILE)))


func test_saves_already_outside_are_kept_by_a_new_install() -> void:
	var old := _fake_install("Old", "0.5.8")
	_write(old.path_join(GameFolder.SAVE_FOLDER + SaveData.SAVE_FILE), "old save")
	_write(GameFolder.outside + GameFolder.SAVE_FOLDER + SaveData.SAVE_FILE, "outside save")
	assert_eq(GameFolder.begin_install(_base.path_join("New"), old, true), "")
	assert_eq(FileAccess.get_file_as_string(GameFolder.outside + GameFolder.SAVE_FOLDER + SaveData.SAVE_FILE),
			"outside save", "a save there after a deleted install is the one used")


func test_an_update_keeps_its_saves_where_they_are() -> void:
	var inside := _fake_install("Inside", "0.5.8")
	assert_eq(GameFolder.begin_install(inside, "", true), "")
	assert_false(GameFolder.keeps_saves_outside(inside), "an install from before the choice keeps them inside")
	var folder := _base.path_join("Outside Install")
	assert_eq(GameFolder.begin_install(folder, "", true), "")
	assert_eq(GameFolder.begin_install(folder, "", false), "")
	assert_true(GameFolder.keeps_saves_outside(folder), "nor does an update bring them back in")


func test_the_screen_asks_where_a_new_installs_saves_go() -> void:
	var screen: Control = autofree(load(INSTALL_PLACE).new())
	screen.look_for_install = false
	add_child(screen)
	assert_false(screen.saves_button.button_pressed, "the user folder by default")
	assert_false(screen.saves_button.disabled)
	assert_string_contains(screen._note.text, "stay in")
	screen.saves_button.button_pressed = true
	assert_true(screen.saves_inside())
	assert_string_contains(screen._note.text, "deletes its saves too")
	var old := _fake_install("Old", "0.5.8")
	screen._picked(old)
	assert_true(screen.saves_button.disabled, "an update can't move them")
	assert_true(screen.saves_button.button_pressed, "an install from before the choice keeps them inside")
	screen.saves_button.set_pressed_no_signal(false)
	assert_true(screen.saves_inside(old))


func test_the_screen_refuses_a_newer_games_save() -> void:
	var old := _fake_install("Old", "0.5.8")
	_write_save(old, SaveData.VERSION + 1)
	var screen: Control = autofree(load(INSTALL_PLACE).new())
	screen.existing = old
	add_child(screen)
	assert_false(screen.save_mark.good)
	assert_string_contains(screen.save_row.tooltip_text, "newer version")
	screen.install()
	assert_string_contains(screen.status.text, "newer version")
	assert_false(screen._installed)


func test_the_screen_refuses_saves_a_running_copy_uses() -> void:
	var old := _fake_install("Old", "0.5.8")
	var helper := OS.create_process("ping", ["-n", "6", "127.0.0.1"] if OS.get_name() == "Windows" else ["-c", "6", "127.0.0.1"])
	_write(old.path_join(GameFolder.SAVE_FOLDER + SaveData.LOCK_FILE), "%d %d" % [helper, int(Time.get_unix_time_from_system())])
	var screen: Control = autofree(load(INSTALL_PLACE).new())
	screen.existing = old
	add_child(screen)
	screen.install()
	OS.kill(helper)
	assert_string_contains(screen.status.text, "running")


func test_an_install_cut_short_keeps_its_saves_choice() -> void:
	var folder := _base.path_join("Cut Short")
	assert_eq(GameFolder.begin_install(folder, "", true), "")
	var screen: Control = autofree(load(INSTALL_PLACE).new())
	screen.look_for_install = false
	add_child(screen)
	screen._picked(folder)
	assert_false(screen.is_update(), "no game was copied there")
	assert_true(screen.saves_button.disabled, "its MARKER already says where the saves go")
	assert_false(screen.saves_button.button_pressed)
	assert_string_contains(screen.saves_button.text, "Saves inside Game Folder: No")


# A save of that version, with nothing else in it.
func _write_save(folder: String, version: int) -> void:
	_write(folder.path_join(SaveData.SAVE_FILE), JSON.stringify({"version": version}))


# A folder that looks like an install of that version: its marker and exe.
func _fake_install(folder_name: String, version: String) -> String:
	var folder := _base.path_join(folder_name)
	DirAccess.make_dir_recursive_absolute(folder)
	var marker := FileAccess.open(folder.path_join(GameFolder.MARKER), FileAccess.WRITE)
	marker.store_string(JSON.stringify({"version": version, "installed": "2026-11-30T12:00:00"}))
	marker.close()
	_touch(folder.path_join(GameFolder.EXE_NAME))
	return folder


# A folder that looks like HoMM3: its exe and Data folder.
func _fake_homm() -> String:
	var homm := _base.path_join("HoMM3")
	_touch(homm.path_join(GameFolder.HOMM_EXE))
	_touch(homm.path_join(GameFolder.HOMM_DATA).path_join("data.bin"))
	return homm


func test_imported_art_is_copied_with_its_report_last() -> void:
	var from := _base.path_join("From")
	_touch(from.path_join(GameFolder.IMPORT_REPORT))
	_touch(from.path_join("creature/skeleton/sheet.png"))
	var to := _base.path_join("To")
	assert_true(GameFolder._copy_folder(from, to, GameFolder.IMPORT_REPORT))
	assert_true(FileAccess.file_exists(to.path_join("creature/skeleton/sheet.png")))
	assert_true(FileAccess.file_exists(to.path_join(GameFolder.IMPORT_REPORT)))


func test_a_copy_cut_short_leaves_the_report_out() -> void:
	var from := _base.path_join("From")
	_touch(from.path_join(GameFolder.IMPORT_REPORT))
	_touch(from.path_join("creature/skeleton/sheet.png"))
	var to := _base.path_join("To")
	# A file where a folder must go: that folder's copy fails.
	_touch(to.path_join("creature"))
	assert_false(GameFolder._copy_folder(from, to, GameFolder.IMPORT_REPORT))
	assert_false(FileAccess.file_exists(to.path_join(GameFolder.IMPORT_REPORT)), "imported again, not taken as whole")
	# The engine reports the failed copy twice.
	assert_engine_error("err != OK")
	assert_engine_error("Method/function failed")


func _write(file_path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(file_path.get_base_dir())
	var file := FileAccess.open(file_path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


# A small file at that path, folders and all.
func _touch(file_path: String) -> void:
	DirAccess.make_dir_recursive_absolute(file_path.get_base_dir())
	var file := FileAccess.open(file_path, FileAccess.WRITE)
	file.store_string("x")
	file.close()


# Deletes a folder and everything in it.
func _clear(folder: String) -> void:
	if not DirAccess.dir_exists_absolute(folder):
		return
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	for sub in DirAccess.get_directories_at(folder):
		_clear(folder.path_join(sub))
	DirAccess.remove_absolute(folder)


# The Desktop shortcut's icon: an .ico holding PNG pictures in every size, the
# 64-pixel import enlarged and made smaller.
func test_the_shortcut_icon_is_an_ico_of_pngs() -> void:
	var image := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.2, 0.3, 0.8))
	var bytes := GameFolder._ico_bytes(image)
	var sizes: Array[int] = GameFolder._SHORTCUT_ICON_SIZES
	assert_eq(bytes.decode_u16(2), 1, "an icon file")
	assert_eq(bytes.decode_u16(4), sizes.size(), "one picture per size")
	for i in sizes.size():
		var entry := 6 + i * 16
		assert_eq(bytes[entry], sizes[i] % 256, "the size, 256 written as 0")
		var picture := Image.new()
		var at := bytes.decode_u32(entry + 12)
		assert_eq(picture.load_png_from_buffer(bytes.slice(at, at + bytes.decode_u32(entry + 8))), OK, "a PNG")
		assert_eq(picture.get_width(), sizes[i])
	assert_eq(GameFolder._ico_bytes(image), bytes, "the same import gives the same file, so it isn't rewritten")
