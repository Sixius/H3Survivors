extends GutTest
## Updating an install keeps the save of the version it replaces; a copied game
## counts only when it matches; the downloaded game is offered for deleting only
## from Downloads. Everything happens in a test folder; no .exe is copied, and
## the real user folder is never written.

var _base := GameFolder.clean(ProjectSettings.globalize_path("user://unit_test/%s/game_updates/" % \
		ProjectSettings.globalize_path("res://").md5_text().left(8)))
var _install := _base.path_join("Install")


func before_each() -> void:
	_clear(_base)
	DirAccess.make_dir_recursive_absolute(_install)
	GameFolder.outside = _base.path_join("Outside") + "/"
	DirAccess.make_dir_recursive_absolute(GameFolder.outside)


func after_each() -> void:
	GameFolder._root = ""
	GameFolder.outside = "user://"


func after_all() -> void:
	_clear(_base)


func test_an_update_keeps_the_replaced_versions_save() -> void:
	var this := GameUpdates.this_version()
	_write(_install.path_join(GameFolder.MARKER), JSON.stringify({"version": "0.0.1", "installed": "then"}))
	_write(_install.path_join("save/save-0.4.json"), "old save")
	_write(_install.path_join("save/settings.json"), "old settings")
	assert_eq(GameFolder.begin_install(_install), "")
	var kept := _install.path_join("save/versions/0.0.1/")
	assert_eq(FileAccess.get_file_as_string(kept + "save-0.4.json"), "old save")
	assert_eq(FileAccess.get_file_as_string(kept + "settings.json"), "old settings")
	assert_eq(GameFolder.install_version(_install), this)
	# The same version copied again keeps no save of its own.
	assert_eq(GameFolder.begin_install(_install), "")
	assert_eq(GameFolder.version_saves(_install + "/save/"), ["0.0.1"] as Array[String])


func test_a_new_install_keeps_no_version_save() -> void:
	assert_eq(GameFolder.begin_install(_install), "")
	assert_false(DirAccess.dir_exists_absolute(_install.path_join("save/versions")))


func test_only_the_newest_version_saves_are_kept() -> void:
	var saves := _install + "/save/"
	_write(saves + "save-0.4.json", "save")
	for version: String in ["0.5.9", "0.5.10", "0.5.2", "0.5.11"]:
		assert_true(GameFolder.keep_version_save(saves, version))
	assert_eq(GameFolder.version_saves(saves), ["0.5.11", "0.5.10", "0.5.9"] as Array[String], "0.5.10 is newer than 0.5.9")
	assert_eq(FileAccess.get_file_as_string(saves + "versions/0.5.11/save-0.4.json"), "save")


func test_a_second_try_never_replaces_the_save_only_the_old_game_can_read() -> void:
	var marker := JSON.stringify({"version": "0.0.1", "installed": "then"})
	var old_save := JSON.stringify({"version": 22})
	_write(_install.path_join(GameFolder.MARKER), marker)
	_write(_install.path_join("save/save-0.4.json"), old_save)
	assert_eq(GameFolder.begin_install(_install), "")
	# The copy failed while this game went on: it wrote the save, and the marker was put back.
	_write(_install.path_join("save/save-0.4.json"), JSON.stringify({"version": 23}))
	_write(_install.path_join(GameFolder.MARKER), marker)
	assert_eq(GameFolder.begin_install(_install), "")
	assert_eq(FileAccess.get_file_as_string(_install.path_join("save/versions/0.0.1/save-0.4.json")), old_save)
	# A save the old game went on with is kept in its place, as before.
	var further := JSON.stringify({"version": 22, "resources": {}})
	_write(_install.path_join("save/save-0.4.json"), further)
	_write(_install.path_join(GameFolder.MARKER), marker)
	assert_eq(GameFolder.begin_install(_install), "")
	assert_eq(FileAccess.get_file_as_string(_install.path_join("save/versions/0.0.1/save-0.4.json")), further)


func test_the_new_game_takes_the_old_ones_place() -> void:
	var target := _install.path_join(GameFolder.EXE_NAME)
	var old := target + GameFolder.REPLACED_SUFFIX
	_write(target, "old game")
	_write(old, "older game")
	_write(target + ".part", "new game")
	assert_true(GameFolder.put_in_place(target + ".part", target))
	assert_eq(FileAccess.get_file_as_string(target), "new game")
	assert_eq(Array(DirAccess.get_files_at(_install)), [GameFolder.EXE_NAME], "nothing is left beside it")


func test_a_new_game_that_cannot_take_its_place_leaves_the_old_one() -> void:
	var target := _install.path_join(GameFolder.EXE_NAME)
	_write(target, "old game")
	# No .part to move stands in for one Windows doesn't let go.
	assert_false(GameFolder.put_in_place(target + ".part", target))
	assert_eq(FileAccess.get_file_as_string(target), "old game", "put back")
	assert_eq(Array(DirAccess.get_files_at(_install)), [GameFolder.EXE_NAME])


func test_the_only_game_left_is_never_deleted() -> void:
	# Closed between the two renames of an earlier update, then a folder in the way.
	var target := _install.path_join(GameFolder.EXE_NAME)
	var old := target + GameFolder.REPLACED_SUFFIX
	_write(old, "old game")
	_write(target + ".part", "new game")
	DirAccess.make_dir_recursive_absolute(target)
	assert_false(GameFolder.put_in_place(target + ".part", target))
	assert_eq(FileAccess.get_file_as_string(old), "old game")
	assert_false(FileAccess.file_exists(target + ".part"))
	DirAccess.remove_absolute(target)
	assert_false(GameFolder.put_in_place(target + ".part", target))
	assert_eq(FileAccess.get_file_as_string(target), "old game", "and comes back once its place is free")


func test_a_failed_install_puts_the_marker_back() -> void:
	var marker := JSON.stringify({"version": "0.0.1", "installed": "then"})
	_write(_install.path_join(GameFolder.MARKER), marker)
	var installer := BackgroundInstall.new()
	add_child_autofree(installer)
	installer.folder = _install
	installer._marker = marker
	_write(_install.path_join(GameFolder.MARKER), "the new version's")
	installer._thread = Thread.new()
	installer._thread.start(func() -> void: installer._result = "the disk is full")
	installer._process(0.0)
	assert_eq(FileAccess.get_file_as_string(_install.path_join(GameFolder.MARKER)), marker)


func test_a_copy_counts_only_when_its_size_and_end_match() -> void:
	var a := _base.path_join("a.bin")
	var b := _base.path_join("b.bin")
	var bytes := PackedByteArray()
	bytes.resize(GameFolder.COPY_CHECK_TAIL + 10)
	bytes.fill(7)
	_write_bytes(a, bytes)
	_write_bytes(b, bytes)
	assert_true(GameFolder.same_file_end(a, b))
	bytes[bytes.size() - 1] = 8
	_write_bytes(b, bytes)
	assert_false(GameFolder.same_file_end(a, b), "a different end")
	_write_bytes(b, bytes.slice(0, 100))
	assert_false(GameFolder.same_file_end(a, b), "cut short")
	assert_false(GameFolder.same_file_end(a, _base.path_join("none.bin")))


func test_an_installed_game_not_running_is_not_in_use() -> void:
	_write(_install.path_join(GameFolder.EXE_NAME), "game")
	assert_false(GameFolder.exe_in_use(_install))
	assert_false(GameFolder.exe_in_use(_base.path_join("Nowhere")))


func test_build_versions_come_from_file_names() -> void:
	assert_eq(GameUpdates.build_version("H3Survivors-beta-0.5.15.exe"), "0.5.15")
	assert_eq(GameUpdates.build_version("C:/Downloads/H3Survivors-beta-0.5.15 (1).exe"), "0.5.15")
	assert_eq(GameUpdates.build_version("H3Survivors-beta-0.5.15(1).exe"), "0.5.15")
	assert_eq(GameUpdates.build_version("H3Survivors-beta-0.5.15.zip"), "")
	assert_eq(GameUpdates.build_version("H3Survivors-beta-new.exe"), "")
	assert_eq(GameUpdates.build_version("Heroes3.exe"), "")


func test_the_downloaded_game_is_offered_for_deleting_once_installed() -> void:
	var downloads := _base.path_join("Downloads")
	var file := downloads.path_join("H3Survivors-beta-0.5.15.exe")
	_write(file, "x")
	assert_eq(GameUpdates.leftover_download(file, downloads, "0.5.15"), file)
	assert_eq(GameUpdates.leftover_download(file, downloads, "0.5.14"), "", "a newer game than this one is kept")
	assert_eq(GameUpdates.leftover_download(file, _base.path_join("Elsewhere"), "0.5.15"), "", "only in Downloads")
	assert_eq(GameUpdates.leftover_download("", downloads, "0.5.15"), "")


func _write(file_path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(file_path.get_base_dir())
	var file := FileAccess.open(file_path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _write_bytes(file_path: String, bytes: PackedByteArray) -> void:
	var file := FileAccess.open(file_path, FileAccess.WRITE)
	file.store_buffer(bytes)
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


func test_a_builds_name_is_its_kind_and_version() -> void:
	assert_eq(GameUpdates.build_name("0.6.1"), "H3Survivors-beta-0.6.1.exe")
	GameFolder.playtest = true
	assert_eq(GameUpdates.build_name("0.6.0.17"), "H3Survivors-playtest-0.6.0.17.exe")
	GameFolder.playtest = false


func test_the_finishing_arguments_are_read() -> void:
	var args := PackedStringArray([GameUpdates.FINISH_ARG, "C:\\Games\\H3 Survivors", GameUpdates.WAIT_ARG, "4242"])
	assert_eq(GameUpdates.finish_args(args), {"folder": "C:/Games/H3 Survivors", "wait_for": 4242, "return_to": ""})
	assert_eq(GameUpdates.finish_args(PackedStringArray([GameUpdates.FINISH_ARG, "C:/Games/H3"])),
			{"folder": "C:/Games/H3", "wait_for": 0, "return_to": ""}, "no process to wait for")
	args.append_array([GameUpdates.RETURN_ARG, "C:\\Games\\H3 Survivors\\Playtest\\H3 Survivors Playtest.exe"])
	assert_eq(GameUpdates.finish_args(args)["return_to"], "C:/Games/H3 Survivors/Playtest/H3 Survivors Playtest.exe",
			"the playtest to start again when the stable install fails")
	assert_eq(GameUpdates.finish_args(PackedStringArray([GameUpdates.FINISH_ARG])), {}, "no folder: no update")
	assert_eq(GameUpdates.finish_args(PackedStringArray(["--as=0.5.19"])), {})
	assert_eq(GameUpdates.finish_args(PackedStringArray()), {})


func test_a_files_sha256_is_read() -> void:
	var file := _base.path_join("hashed.bin")
	_write(file, "abc")
	assert_eq(GameUpdates.file_sha256(file), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
	assert_eq(GameUpdates.file_sha256(_base.path_join("missing.bin")), "")


func test_a_finished_updates_download_is_removed() -> void:
	var update := _install.path_join(GameUpdates.UPDATE_FOLDER)
	_write(update.path_join("H3Survivors-beta-9.9.9.exe"), "build")
	_write(update.path_join("H3Survivors-beta-9.9.9.exe.part"), "half")
	GameUpdates.remove_download(_install)
	assert_false(DirAccess.dir_exists_absolute(update))
	GameUpdates.remove_download(_install)
	assert_true(DirAccess.dir_exists_absolute(_install), "nothing else goes")
