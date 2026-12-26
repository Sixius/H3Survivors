extends GutTest
## A finished playtest hands over to the stable game (PlaytestHandover): when a
## playtest is over, the stable release it finds, the saves backed up, the
## playtest's save taken by the stable game. Only test folders are written; the
## real install records and shortcuts are never read or changed.

const PreRun := preload("res://test/support/pre_run.gd")
const MAIN_MENU := preload("res://ui/main_menu.tscn")
const MAIN_MENU_SCRIPT := preload("res://ui/main_menu.gd")
const OPTIONS := preload("res://ui/options.tscn")
const INSTALL_PLACE := preload("res://ui/install_place.gd")

var _base := GameFolder.clean(ProjectSettings.globalize_path(PreRun.folder + "playtest_handover/"))


func before_each() -> void:
	_clear(_base)
	DirAccess.make_dir_recursive_absolute(_base)
	GameFolder.outside = _base.path_join("Outside") + "/"
	DirAccess.make_dir_recursive_absolute(GameFolder.outside)


func after_each() -> void:
	GameFolder._root = ""
	GameFolder.outside = "user://"
	GameFolder.playtest = false
	PlaytestHandover.enabled = false
	MAIN_MENU_SCRIPT._playtest_over_told = false


func test_a_playtest_previews_the_stable_version_of_its_first_parts() -> void:
	assert_eq(PlaytestHandover.previews("0.6.0.19"), "0.6.0")
	assert_eq(PlaytestHandover.previews("0.7.0"), "0.7.0")
	assert_true(PlaytestHandover.ends("0.6.0", "0.6.0.19"), "its own stable version ends it")
	assert_true(PlaytestHandover.ends("0.6.2", "0.6.0.19"), "and any later one")
	assert_false(PlaytestHandover.ends("0.5.21", "0.6.0.19"), "a fix of the older stable game doesn't")
	assert_false(PlaytestHandover.ends("0.6.5", "0.7.0.1"), "a later playtest runs until its own stable version")
	assert_false(PlaytestHandover.ends("", "0.6.0.19"))
	assert_false(PlaytestHandover.ends("0.6.0", ""))


func test_the_playtest_finds_the_stable_release_that_ends_it() -> void:
	var releases := """[
		{"tag_name": "playtest-0.6.0.19", "html_url": "https://example.com/p19", "prerelease": true},
		{"tag_name": "beta-0.5.21", "html_url": "https://example.com/0.5.21", "prerelease": false},
		{"tag_name": "beta-0.6.0", "html_url": "https://example.com/0.6.0", "prerelease": false},
		{"tag_name": "beta-0.6.1", "html_url": "https://example.com/0.6.1", "draft": true},
		{"tag_name": "beta-0.6.2", "html_url": "https://example.com/0.6.2", "prerelease": true}, "junk"]"""
	assert_eq(UpdateCheck.stable_after(releases, "0.6.0.19")["tag_name"], "beta-0.6.0",
			"the newest stable release, no draft or pre-release")
	assert_eq(UpdateCheck.stable_after(releases, "0.7.0.1"), {}, "none ends a later playtest")
	assert_eq(UpdateCheck.stable_after('{"tag_name": "beta-0.6.0"}', "0.6.0.19"), {}, "only a list is read")
	assert_eq(UpdateCheck.stable_after("not json", "0.6.0.19"), {})


func test_the_playtest_downloads_the_stable_build_when_it_is_over() -> void:
	GameFolder.playtest = true
	var release := {"tag_name": "beta-0.6.0", "assets": [_asset("H3Survivors-playtest-0.6.0.exe"), _asset("H3Survivors-beta-0.6.0.exe")]}
	assert_eq(UpdateCheck.download_of(release, false)["name"], "H3Survivors-beta-0.6.0.exe")
	assert_eq(GameUpdates.build_name("0.6.0", false), "H3Survivors-beta-0.6.0.exe")
	assert_eq(GameUpdates.build_name("0.6.0.20"), "H3Survivors-playtest-0.6.0.20.exe", "its own kind unless told")


func test_only_a_stable_install_that_ends_the_playtest_counts() -> void:
	var this := GameUpdates.this_version()
	assert_eq(PlaytestHandover.stable_install_after(_fake_install("Old", "0.5.20")), "",
			"an older stable game doesn't end it")
	var stable := _fake_install("Stable", PlaytestHandover.previews(this))
	assert_eq(PlaytestHandover.stable_install_after(stable), stable)
	assert_eq(PlaytestHandover.stable_install_after(""), "")


func test_both_saves_are_backed_up_before_the_hand_over() -> void:
	var playtest_saves := _base.path_join("Playtest/save/")
	var stable_saves := _base.path_join("Stable/save/")
	_write(playtest_saves + SaveData.SAVE_FILE, "playtest progress")
	_write(playtest_saves + SaveData.SAVE_FILE + SaveData.BACKUP, "playtest before")
	_write(playtest_saves + "settings.json", "playtest settings")
	_write(stable_saves + SaveData.SAVE_FILE, "stable progress")
	var folder := PlaytestHandover.back_up(playtest_saves, "0.6.0.19", stable_saves, "0.5.20", stable_saves)
	assert_eq(folder, stable_saves + GameFolder.HANDOVER_FOLDER)
	var kept := Array(DirAccess.get_directories_at(folder))
	kept.sort()
	assert_eq(kept.size(), 2, "one folder for each save")
	assert_true(kept[0].ends_with(" playtest 0.6.0.19"), kept[0])
	assert_true(kept[1].ends_with(" stable 0.5.20"), kept[1])
	assert_eq(_read(folder + kept[0] + "/" + SaveData.SAVE_FILE), "playtest progress")
	assert_eq(_read(folder + kept[0] + "/" + SaveData.SAVE_FILE + SaveData.BACKUP), "playtest before", "with its copies")
	assert_eq(_read(folder + kept[0] + "/settings.json"), "playtest settings", "and settings")
	assert_eq(_read(folder + kept[1] + "/" + SaveData.SAVE_FILE), "stable progress")
	assert_eq(_read(stable_saves + SaveData.SAVE_FILE), "stable progress", "the saves themselves stay as they were")


func test_a_game_without_a_save_is_passed_over_in_the_backup() -> void:
	var playtest_saves := _base.path_join("Playtest/save/")
	_write(playtest_saves + SaveData.SAVE_FILE, "playtest progress")
	var into := _base.path_join("Nowhere/save/")
	var folder := PlaytestHandover.back_up(playtest_saves, "0.6.0.19", into, "", into)
	assert_eq(DirAccess.get_directories_at(folder).size(), 1, "only the playtest's")


func test_the_stable_game_finds_only_a_playtest_it_ends() -> void:
	var this := GameUpdates.this_version()
	var playtest := _fake_install("Playtest", this, true)
	assert_eq(PlaytestHandover.finished_playtest([playtest]), playtest)
	var later := _fake_install("Later", "99.0.0.1", true)
	assert_eq(PlaytestHandover.finished_playtest([later]), "", "a playtest of a later version runs on")
	var stable := _fake_install("Stable", this)
	assert_eq(PlaytestHandover.finished_playtest([stable]), "", "a stable install is no playtest")
	GameFolder.playtest = true
	assert_eq(PlaytestHandover.finished_playtest([playtest]), "", "the playtest never offers itself")


func test_the_playtest_save_is_offered_only_when_this_game_can_read_it() -> void:
	var playtest := _fake_install("Playtest", GameUpdates.this_version(), true)
	var file := PlaytestHandover.save_of(playtest)
	assert_eq(file, playtest.path_join(GameFolder.SAVE_FOLDER + SaveData.SAVE_FILE))
	assert_false(PlaytestHandover.can_take(file), "no save")
	_write(file, JSON.stringify({"version": SaveData.VERSION + 1}))
	assert_false(PlaytestHandover.can_take(file), "a newer game's save")
	_write(file, "not json")
	assert_false(PlaytestHandover.can_take(file))
	_write(file, JSON.stringify({"version": SaveData.VERSION}))
	assert_true(PlaytestHandover.can_take(file))
	assert_true(PlaytestHandover.asked_value(file).begins_with(file + "|"))
	PlaytestHandover.enabled = true
	assert_eq(PlaytestHandover.should_offer_save(""), false)
	assert_eq(PlaytestHandover.progress_to_take([playtest]), playtest, "Options may take it after all")
	_write(file, JSON.stringify({"version": SaveData.VERSION + 1}))
	assert_eq(PlaytestHandover.progress_to_take([playtest]), "", "not a save this game can't read")
	PlaytestHandover.enabled = false
	assert_false(PlaytestHandover.should_offer_save(playtest), "never in the editor or tests unless turned on")
	_write(file, JSON.stringify({"version": SaveData.VERSION}))
	assert_eq(PlaytestHandover.progress_to_take([playtest]), "")


func test_taking_the_playtest_save_backs_up_both_and_replaces_this_one() -> void:
	var playtest := _fake_install("Playtest", "0.6.0.19", true)
	var playtest_saves := playtest.path_join(GameFolder.SAVE_FOLDER)
	_write(playtest_saves.path_join(SaveData.SAVE_FILE), "playtest progress")
	var saves := _base.path_join("Stable/save/")
	_write(saves + SaveData.SAVE_FILE, "stable progress")
	_write(saves + SaveData.SAVE_FILE + SaveData.BACKUP, "stable before")
	_write(saves + "settings.json", "stable settings")
	var backups := PlaytestHandover.take_save(playtest, saves)
	assert_eq(backups, saves + GameFolder.HANDOVER_FOLDER)
	assert_eq(_read(saves + SaveData.SAVE_FILE), "playtest progress", "the playtest's progress goes on here")
	assert_false(FileAccess.file_exists(saves + SaveData.SAVE_FILE + SaveData.BACKUP),
			"no copy of the old save is left to stand in for it")
	assert_eq(_read(saves + "settings.json"), "stable settings", "settings the playtest never wrote stay this game's")
	assert_eq(_read(playtest_saves.path_join(SaveData.SAVE_FILE)), "playtest progress", "the playtest's stays in its folder")
	var kept := Array(DirAccess.get_directories_at(backups))
	kept.sort()
	assert_eq(kept.size(), 2)
	assert_eq(_read(backups + kept[1] + "/" + SaveData.SAVE_FILE), "stable progress", "this game's save was kept first")
	assert_eq(_read(backups + kept[1] + "/" + SaveData.SAVE_FILE + SaveData.BACKUP), "stable before")
	_write(playtest_saves.path_join("settings.json"), "playtest settings")
	PlaytestHandover.take_save(playtest, saves)
	assert_eq(_read(saves + "settings.json"), "playtest settings", "the playtest's settings come with its save")
	assert_eq(DirAccess.get_directories_at(backups).size(), 4, "a second hand-over keeps copies of its own")
	for folder in kept:
		assert_true(FileAccess.file_exists(backups + folder + "/" + SaveData.SAVE_FILE), "and leaves the first's")
	assert_eq(_read(backups + kept[1] + "/" + SaveData.SAVE_FILE), "stable progress")


func test_only_a_finished_playtests_own_folder_may_be_removed() -> void:
	var playtest := _fake_install("Playtest", "0.6.0.19", true)
	assert_true(PlaytestHandover.can_remove(playtest))
	assert_false(PlaytestHandover.can_remove(_fake_install("Stable", "0.6.0")), "never a stable install")
	assert_false(PlaytestHandover.can_remove(_base.path_join("None")))
	GameFolder._root = playtest
	assert_false(PlaytestHandover.can_remove(playtest), "never this game's own folder")
	GameFolder._root = playtest.path_join("Inside")
	assert_false(PlaytestHandover.can_remove(playtest), "nor one that holds it")


func test_the_removal_question_names_what_isnt_the_games() -> void:
	var playtest := _fake_install("Playtest", "0.6.0.19", true)
	var menu: Control = MAIN_MENU.instantiate()
	menu.needs_import = false
	add_child_autofree(menu)
	assert_true(menu._offer_playtest_removal(playtest))
	var question := menu.get_node("playtest_removal") as HommDialog
	assert_false(_says(question, "aren't the game's"), "nothing foreign, nothing said")
	question.free()
	_write(playtest.path_join("My notes.txt"), "x")
	assert_true(menu._offer_playtest_removal(playtest))
	question = menu.get_node("playtest_removal") as HommDialog
	assert_true(_says(question, "aren't the game's, but go too: My notes.txt"))
	question.free()


func test_a_playtest_installed_again_takes_up_the_kept_save() -> void:
	var stable := _fake_install("Stable", "0.5.20")
	_write(PlaytestHandover.save_of(stable), _save_with(["castle"]))
	var playtest := _fake_install("Playtest", "0.6.0.19", true)
	_write(PlaytestHandover.save_of(playtest), _save_with(["castle", "rampart"]))
	_write(PlaytestHandover.save_of(playtest).get_base_dir() + "/settings.json", "playtest settings")
	GameFolder.playtest = true
	assert_true(Uninstall.keep_saves(playtest))
	_clear(playtest)
	var screen: Control = autofree(INSTALL_PLACE.new())
	screen.look_for_install = false
	screen.stable = stable
	add_child(screen)
	assert_eq(screen.save_for(playtest), Uninstall.kept_saves(true) + SaveData.SAVE_FILE, "the screen looks at the same save")
	assert_eq(GameFolder.begin_install(playtest, stable), "")
	assert_eq(_read(PlaytestHandover.save_of(playtest)), _save_with(["castle", "rampart"]), "more progress than the stable save")
	assert_eq(_read(PlaytestHandover.save_of(playtest).get_base_dir() + "/settings.json"), "playtest settings")
	assert_eq(_read(PlaytestHandover.save_of(stable)), _save_with(["castle"]), "the stable save stays as it was")
	assert_eq(screen.save_for(playtest), PlaytestHandover.save_of(playtest), "from then on its own")


func test_a_kept_save_with_less_progress_is_backed_up() -> void:
	var stable := _fake_install("Stable", "0.5.20")
	_write(PlaytestHandover.save_of(stable), _save_with(["castle", "rampart"]))
	GameFolder.playtest = true
	var kept := Uninstall.kept_saves(true)
	_write(kept + SaveData.SAVE_FILE, _save_with(["castle"]))
	var playtest := _base.path_join("Playtest")
	assert_eq(GameFolder.begin_install(playtest, stable), "")
	assert_eq(_read(PlaytestHandover.save_of(playtest)), _save_with(["castle", "rampart"]), "the stable save has more")
	assert_eq(_read(kept + SaveData.SAVE_FILE), _save_with(["castle"]), "the kept one stays")
	# Two uninstalls would push it out of its place, then out of BEFORE_FOLDER.
	assert_true(Uninstall.keep_saves(playtest) and Uninstall.keep_saves(playtest))
	var backups := DirAccess.get_directories_at(kept + GameFolder.HANDOVER_FOLDER)
	assert_eq(backups.size(), 1)
	assert_eq(_read(kept + GameFolder.HANDOVER_FOLDER + backups[0] + "/" + SaveData.SAVE_FILE), _save_with(["castle"]),
			"and its copy outlasts later uninstalls")


func test_a_kept_save_of_a_newer_game_is_left_alone() -> void:
	GameFolder.playtest = true
	_write(Uninstall.kept_saves(true) + SaveData.SAVE_FILE, JSON.stringify({"version": SaveData.VERSION + 1, "towns_unlocked": ["castle"]}))
	assert_eq(PlaytestHandover.kept_save_over(""), "")
	_write(Uninstall.kept_saves(true) + SaveData.SAVE_FILE, _save_with([]))
	assert_ne(PlaytestHandover.kept_save_over(""), "", "one it can read is taken when there is no other")
	GameFolder.playtest = false
	assert_eq(PlaytestHandover.kept_save_over(""), "", "never by the stable game")


func test_a_later_playtest_in_the_same_folder_is_asked_again() -> void:
	var playtest := _fake_install("Playtest", "0.6.0.19", true)
	var first := PlaytestHandover.asked_playtest(playtest)
	assert_eq(first, GameFolder.clean(playtest) + "|0.6.0.19")
	_fake_install("Playtest", "0.7.0.1", true)
	assert_ne(PlaytestHandover.asked_playtest(playtest), first, "the shortcut and removal offers come again")


func test_a_saves_summary_counts_its_progress() -> void:
	var file := _base.path_join("save.json")
	assert_eq(PlaytestHandover.summary(file), UIText.t("No progress yet"))
	assert_eq(PlaytestHandover.progress(file), 0)
	_write(file, JSON.stringify({"version": SaveData.VERSION, "heroes_freed": ["a", "b"], "towns_unlocked": ["castle"],
			"difficulties_won": [], "high_scores": [{}, {}, {}]}))
	assert_true(PlaytestHandover.summary(file).begins_with("2 Heroes, 1 Town, 0 difficulties won\nLast played "),
			PlaytestHandover.summary(file))
	assert_eq(PlaytestHandover.progress(file), 6, "Heroes, Towns, wins and high scores")


func test_the_save_with_more_progress_is_suggested_else_the_newer() -> void:
	var playtest := _base.path_join("playtest.json")
	var stable := _base.path_join("stable.json")
	_write(stable, JSON.stringify({"towns_unlocked": ["castle"]}))
	_write(playtest, JSON.stringify({"towns_unlocked": ["castle", "rampart"]}))
	assert_true(PlaytestHandover.suggests_playtest(playtest, stable), "more progress")
	assert_false(PlaytestHandover.suggests_playtest(stable, playtest))
	_write(playtest, JSON.stringify({"towns_unlocked": ["rampart"]}))
	assert_true(PlaytestHandover.suggests_playtest(playtest, stable), "as much: the one played last (or as late)")
	assert_true(PlaytestHandover.suggests_playtest(playtest, _base.path_join("none.json")), "over no save at all")
	assert_false(PlaytestHandover.suggests_playtest(_base.path_join("none.json"), stable))


func test_the_save_not_suggested_is_asked_about_twice() -> void:
	var playtest := _fake_install("Playtest", "0.6.0.19", true)
	_write(PlaytestHandover.save_of(playtest), JSON.stringify({"version": SaveData.VERSION, "towns_unlocked": ["castle", "rampart"]}))
	var menu: Control = MAIN_MENU.instantiate()
	menu.needs_import = false
	add_child_autofree(menu)
	menu._choose_playtest_save(playtest, false, true)
	var warning := menu.get_node_or_null("playtest_save_warning") as HommDialog
	assert_not_null(warning, "keeping the stable save over the suggested playtest one warns first")
	assert_eq(warning.get_viewport().gui_get_focus_owner(), warning.cancel_button, "Go back has the focus")
	warning.ok_button.pressed.emit()
	await wait_process_frames(1)
	var sure := menu.get_node_or_null("playtest_save_sure") as HommDialog
	assert_not_null(sure, "then asks once more")
	sure.free()


func test_options_offers_the_playtest_progress_with_or_without_the_prestige() -> void:
	var stable := _fake_install("H3 Survivors", "0.6.0")
	var playtest := _fake_install("H3 Survivors/" + GameFolder.PLAYTEST_FOLDER, "0.6.0.19", true)
	_write(PlaytestHandover.save_of(playtest), JSON.stringify({"version": SaveData.VERSION}))
	GameFolder._root = stable + "/"
	PlaytestHandover.enabled = true
	var options: Control = OPTIONS.instantiate()
	add_child_autofree(options)
	assert_true(options.buttons.has(options.PLAYTEST_PROGRESS), "Playtest Progress while the playtest's save can be taken")
	assert_true(options.buttons.has("credits"), "  beside Credits while the Prestige is locked")
	options.free()
	var towns := TownRules.town_ids()
	for town_id in towns:
		SaveData.add_building(town_id, TownRules.GRAIL, {})
	options = OPTIONS.instantiate()
	add_child_autofree(options)
	var prestige_open := Ultimate.is_unlocked(options.PRESTIGE)
	for town_id in towns:
		SaveData.reset_town(town_id)
	PlaytestHandover.enabled = false
	assert_true(prestige_open, "every Grail building opens the Prestige")
	assert_true(options.buttons.has(options.PRESTIGE) and options.buttons.has(options.PLAYTEST_PROGRESS), "both buttons with the Prestige open")
	assert_false(options.buttons.has("credits"), "  Credits gives its place")
	assert_ne(options.buttons[options.PRESTIGE].position, options.buttons[options.PLAYTEST_PROGRESS].position, "  no two on one spot")


func test_a_dialog_can_name_its_answers_and_start_on_cancel() -> void:
	var dialog := HommDialog.new("", "Which?")
	dialog.use_words("Playtest save", "Stable save")
	dialog.start_on_cancel = true
	var answers := []
	dialog.cancelled.connect(func() -> void: answers.append("cancel"))
	add_child_autofree(dialog)
	assert_eq(dialog.ok_button.text, "Playtest save")
	assert_eq(dialog.cancel_button.text, "Stable save")
	assert_eq(dialog.get_viewport().gui_get_focus_owner(), dialog.cancel_button, "the suggested answer has the focus")
	dialog.cancel_button.pressed.emit()
	assert_eq(answers, ["cancel"])


func test_the_playtest_says_there_is_none_and_offers_the_stable_release() -> void:
	var menu: Control = MAIN_MENU.instantiate()
	menu.needs_import = false
	add_child_autofree(menu)
	GameFolder.playtest = true
	menu._tell_playtest_over("0.6.0", "https://example.com/0.6.0")
	var dialog := menu.get_node_or_null("playtest_over") as HommDialog
	assert_not_null(dialog, "the note comes up")
	assert_true(dialog.cancel_button.is_inside_tree(), "and offers the release page, or to play on")
	dialog.free()
	menu._tell_playtest_over("0.6.0", "https://example.com/0.6.0")
	assert_null(menu.get_node_or_null("playtest_over"), "once a session")


func test_the_stable_game_never_says_the_playtest_is_over() -> void:
	var menu: Control = MAIN_MENU.instantiate()
	menu.needs_import = false
	add_child_autofree(menu)
	menu._tell_playtest_over("0.6.0", "https://example.com/0.6.0")
	assert_null(menu.get_node_or_null("playtest_over"))


func _asset(name: String) -> Dictionary:
	return {"name": name, "size": 100, "digest": "sha256:" + "a".repeat(64),
			"browser_download_url": "https://github.com/Sixius/H3Survivors/releases/download/x/" + name}


# A save this game can read, with those Towns unlocked.
func _save_with(towns: Array) -> String:
	return JSON.stringify({"version": SaveData.VERSION, "towns_unlocked": towns})


# Whether any label in the dialog holds the words, wherever its lines break.
func _says(dialog: HommDialog, words: String) -> bool:
	return dialog.find_children("*", "Label", true, false).any(func(label: Label) -> bool: return words in label.text.replace("\n", " "))


# A folder that looks like an install of that version: its marker (a
# playtest's when asked) and exe.
func _fake_install(folder_name: String, version: String, playtest := false) -> String:
	var folder := _base.path_join(folder_name)
	var marker := {"version": version, "installed": "2026-12-14T12:00:00"}
	if playtest:
		marker[GameFolder.PLAYTEST_KEY] = true
	_write(folder.path_join(GameFolder.MARKER), JSON.stringify(marker))
	_write(folder.path_join(GameFolder.EXE_NAME), "x")
	return folder


func _write(file_path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(file_path.get_base_dir())
	var file := FileAccess.open(file_path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _read(file_path: String) -> String:
	return FileAccess.get_file_as_string(file_path)


func _clear(folder: String) -> void:
	if not DirAccess.dir_exists_absolute(folder):
		return
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	for sub in DirAccess.get_directories_at(folder):
		_clear(folder.path_join(sub))
	DirAccess.remove_absolute(folder)


func test_towns_opens_with_the_save_taken_over() -> void:
	SaveData.reset_progress()
	var menu: Control = MAIN_MENU.instantiate()
	menu.needs_import = false
	add_child_autofree(menu)
	var towns: HommButton = menu._buttons["towns"]
	assert_true(towns.disabled, "no Town yet")
	SaveData.unlock_town("castle")
	menu._check_towns()
	assert_false(towns.disabled)
	assert_eq(towns.hint, "")
	assert_eq(towns.get_node(towns.focus_neighbor_top), menu._buttons["new_game"], "and the keyboard reaches it")
	SaveData.reset_progress()


func test_the_stable_game_goes_over_the_playtest_it_ends() -> void:
	var this: String = ProjectSettings.get_setting("application/config/version")
	assert_eq(GameFolder.problem(_fake_install("Ended", this + ".5", true)), "")
	assert_ne(GameFolder.problem(_fake_install("Newer", this + ".5")), "", "not over a newer stable game")
