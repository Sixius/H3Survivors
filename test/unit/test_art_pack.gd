extends GutTest
## ArtPack: the player's import packed into one file, read back byte for byte,
## and the loose files, older packs and unpacked Python deleted afterwards.
## Works in a test folder standing in for GameFolder.

const PreRun := preload("res://test/support/pre_run.gd")

var _base := GameFolder.clean(ProjectSettings.globalize_path(PreRun.folder + "art_pack/"))


func before_each() -> void:
	ArtPack.remove_folder(_base)
	DirAccess.make_dir_recursive_absolute(_base)


func after_each() -> void:
	GameFolder._root = ""
	ArtPack._file = ""
	ArtPack._root = ""


func after_all() -> void:
	ArtPack.remove_folder(_base)


func test_sounds_are_told_from_art() -> void:
	assert_true(ArtPack.is_sound("sfx/hit.wav"))
	assert_true(ArtPack.is_sound("music/combat1.mp3"))
	assert_false(ArtPack.is_sound("creature/skeleton/sheet.png"))
	assert_false(ArtPack.is_sound("ui/sfx_button.png"))


func test_the_editor_reads_the_projects_art() -> void:
	assert_false(ArtPack.is_used())
	assert_eq(AssetDB.imported_root(), AssetDB.PROJECT_IMPORTED)


func test_a_whole_import_is_packed_byte_for_byte() -> void:
	var folder := _fake_game("Game", ["sfx/hit.wav", "hero/sheet.png"])
	var loose := ArtPack.loose_folder(folder)
	var picture := PackedByteArray([137, 80, 78, 71, 0, 255, 13, 10])
	var out := FileAccess.open(loose + "hero/sheet.png", FileAccess.WRITE)
	out.store_buffer(picture)
	out.close()
	_touch(loose + "not_listed.json")
	var file := ArtPack.pack(folder)
	assert_eq(file.get_file(), ArtPack.file_name(ArtPack.ART_KIND, 1))
	assert_eq(ArtPack.newest(folder), file)
	var root := ArtPack.mount_root(file)
	# The art pack alone holds the art and the report, not the sounds.
	assert_true(ProjectSettings.load_resource_pack(file, false))
	assert_true(FileAccess.file_exists(root + "hero/sheet.png"))
	assert_true(FileAccess.file_exists(root + GameFolder.IMPORT_REPORT))
	assert_false(FileAccess.file_exists(root + "sfx/hit.wav"), "sounds go into the sound pack")
	assert_true(ArtPack.matches_loose(file, folder), "mounts the sound pack too, at the same folder")
	assert_eq(FileAccess.get_file_as_bytes(root + "hero/sheet.png"), picture)
	assert_eq(FileAccess.get_file_as_string(root + "sfx/hit.wav"), "sfx/hit.wav")
	assert_false(FileAccess.file_exists(root + ".gdignore"), "only the report's files go in")
	assert_false(FileAccess.file_exists(root + "not_listed.json"), "only the report's files go in")
	for pack_file in ArtPack.set_files(file):
		assert_true(FileAccess.file_exists(pack_file))
		assert_false(FileAccess.file_exists(pack_file + ArtPack.PART_SUFFIX))


func test_each_pack_is_numbered_on_from_the_last() -> void:
	var folder := _fake_game("Game")
	_touch(folder.path_join(ArtPack.file_name(ArtPack.SOUND_KIND, 7) + ArtPack.PART_SUFFIX))
	var first := ArtPack.pack(folder)
	var second := ArtPack.pack(folder)
	assert_eq(first.get_file(), ArtPack.file_name(ArtPack.ART_KIND, 8), "past the cut-short one too")
	assert_eq(ArtPack.newest(folder), second)
	assert_ne(ArtPack.mount_root(first), ArtPack.mount_root(second), "each in its own res:// folder")


func test_an_import_on_top_of_the_pack_takes_the_rest_from_it() -> void:
	var folder := _fake_game("Game", ["sfx/hit.wav", "sfx/miss.wav"])
	GameFolder._root = folder + "/"
	var old := ArtPack.pack(folder)
	ArtPack.tidy(folder, true)
	assert_eq(ArtPack.write_previous(), folder + "/" + ArtPack.PREVIOUS_REPORT, "the pack's report, for --previous")
	assert_true(FileAccess.file_exists(folder + "/" + ArtPack.PREVIOUS_REPORT))
	# The importer redid only hit.wav; its report lists both.
	var loose := ArtPack.loose_folder(folder)
	_write(loose + "sfx/hit.wav", "new hit")
	_write(loose + GameFolder.IMPORT_REPORT, JSON.stringify({"files": ["sfx/hit.wav", "sfx/miss.wav"]}))
	assert_true(ArtPack.needs_packing(folder))
	assert_false(ArtPack.has_whole_import(folder), "the changes alone aren't whole")
	assert_eq(ArtPack.write_previous(), folder + "/" + ArtPack.PREVIOUS_REPORT, "imported again after a failed packing")
	assert_false(ArtPack.has_whole_import(folder), "still only the changes")
	var file := ArtPack.pack(folder, ArtPack.root())
	assert_ne(file, "")
	assert_true(ArtPack.matches_loose(file, folder))
	var root := ArtPack.mount_root(file)
	assert_eq(FileAccess.get_file_as_string(root + "sfx/hit.wav"), "new hit")
	assert_eq(FileAccess.get_file_as_string(root + "sfx/miss.wav"), "sfx/miss.wav", "kept from the old pack")
	assert_ne(ArtPack.mount_root(old), root)
	ArtPack.tidy(folder, true)
	assert_false(FileAccess.file_exists(folder + "/" + ArtPack.PREVIOUS_REPORT))
	assert_eq(ArtPack.newest(folder), file)


func test_no_previous_report_without_a_pack() -> void:
	var folder := _base.path_join("Empty")
	DirAccess.make_dir_recursive_absolute(folder)
	GameFolder._root = folder + "/"
	assert_eq(ArtPack.write_previous(), "")


func test_an_import_cut_short_is_not_packed() -> void:
	var folder := _fake_game("Game")
	DirAccess.remove_absolute(ArtPack.loose_folder(folder) + GameFolder.IMPORT_REPORT)
	assert_eq(ArtPack.pack(folder), "")
	assert_eq(ArtPack.newest(folder), "")


func test_tidying_keeps_only_the_newest_set() -> void:
	var folder := _fake_game("Game")
	var dir := folder + "/"
	for kind: String in [ArtPack.ART_KIND, ArtPack.SOUND_KIND]:
		_touch(dir + ArtPack.file_name(kind, 100))
		_touch(dir + ArtPack.file_name(kind, 900))
	_touch(dir + ArtPack.file_name(ArtPack.SOUND_KIND, 950) + ArtPack.PART_SUFFIX)
	_touch(dir + ArtPack.file_name(ArtPack.ART_KIND, 990))
	assert_eq(ArtPack.newest(folder), dir + ArtPack.file_name(ArtPack.ART_KIND, 900),
			"newest whole set, by its number: 990 has no sound pack")
	_touch(dir + ImporterRunner.USER_PYTHON + "python.exe")
	_touch(dir + ImporterRunner.USER_PYTHON + ImporterRunner.BUNDLE_MARKER)
	_touch(dir + ImporterRunner.USER_IMPORTER + "tools/importer/import_assets.py")
	ArtPack.tidy(folder, true)
	assert_true(FileAccess.file_exists(dir + ArtPack.file_name(ArtPack.ART_KIND, 900)))
	assert_true(FileAccess.file_exists(dir + ArtPack.file_name(ArtPack.SOUND_KIND, 900)))
	assert_eq(DirAccess.get_files_at(dir).size(), 2, "older, cut-short and half sets gone")
	assert_false(DirAccess.dir_exists_absolute(ArtPack.loose_folder(folder)))
	assert_false(DirAccess.dir_exists_absolute(dir + ImporterRunner.USER_PYTHON))
	assert_false(DirAccess.dir_exists_absolute(dir + ImporterRunner.USER_IMPORTER))


func test_a_set_in_the_user_folder_is_named_as_it_was_found() -> void:
	for folder: String in ["user://", "user://sub/", "C:/", "C:/Games/H3 Survivors/"]:
		var art := folder + ArtPack.file_name(ArtPack.ART_KIND, 1)
		assert_eq(ArtPack.set_files(art), [art, folder + ArtPack.file_name(ArtPack.SOUND_KIND, 1)] as Array[String],
				"else tidying deletes the set in use")


func test_tidying_without_a_pack_deletes_nothing() -> void:
	var folder := _fake_game("Game")
	ArtPack.tidy(folder, true)
	assert_true(ArtPack.has_whole_import(folder))


func test_deleting_a_folder_never_follows_a_link() -> void:
	if OS.get_name() != "Windows":
		pass_test("junctions are Windows'")
		return
	var outside := _base.path_join("Outside")
	_touch(outside.path_join("keep.png"))
	var folder := _base.path_join("Folder")
	DirAccess.make_dir_recursive_absolute(folder)
	OS.execute("cmd", ["/c", "mklink", "/J", folder.path_join("link").replace("/", "\\"), outside.replace("/", "\\")])
	assert_true(FileAccess.file_exists(folder.path_join("link/keep.png")), "the junction was made")
	ArtPack.remove_folder(folder)
	assert_false(DirAccess.dir_exists_absolute(folder))
	assert_true(FileAccess.file_exists(outside.path_join("keep.png")), "what the link points to stays")


func test_an_install_carries_the_packs_over() -> void:
	var old := _fake_install("Old")
	_touch(old.path_join(ArtPack.file_name(ArtPack.ART_KIND, 123)))
	_touch(old.path_join(ArtPack.file_name(ArtPack.SOUND_KIND, 123)))
	var folder := _base.path_join("New")
	assert_eq(GameFolder.begin_install(folder, old), "")
	assert_eq(ArtPack.newest(folder), folder.path_join(ArtPack.file_name(ArtPack.ART_KIND, 123)))
	assert_false(ArtPack.has_whole_import(folder), "the pack alone, not loose files too")


func test_a_finished_playtests_newer_set_is_copied_under_its_number() -> void:
	var stable := _fake_install("Stable")
	var playtest := stable.path_join("Playtest")
	for kind: String in [ArtPack.ART_KIND, ArtPack.SOUND_KIND]:
		_touch(stable.path_join(ArtPack.file_name(kind, 3)))
		_write(playtest.path_join(ArtPack.file_name(kind, 7)), kind + " 7")
	var taken := ArtPack.take_set(playtest, stable)
	assert_eq(taken, stable.path_join(ArtPack.file_name(ArtPack.ART_KIND, 7)))
	assert_eq(ArtPack.newest(stable), taken, "it is the set in use from now on")
	assert_eq(FileAccess.get_file_as_string(ArtPack.set_files(taken)[1]), "sound 7", "with its sounds")
	assert_false(FileAccess.file_exists(taken + ArtPack.PART_SUFFIX))
	assert_eq(ArtPack.take_set(playtest, stable), "", "only once: it is no longer past this folder's")
	assert_eq(ArtPack.take_set(stable, playtest), "", "nor an older set")
	assert_eq(ArtPack.take_set(_base.path_join("None"), stable), "", "nor from a folder without one")
	var loose := _fake_game("Loose")
	assert_eq(ArtPack.take_set(playtest, loose), "", "a whole loose import is newer than any set")


# A folder holding a whole import: its files (each holding its own name), the
# report listing them, and .gdignore.
func _fake_game(folder_name: String, files: Array = ["sfx/hit.wav"]) -> String:
	var folder := _base.path_join(folder_name)
	var loose := ArtPack.loose_folder(folder)
	for file: String in files + [".gdignore"]:
		_write(loose + file, file)
	_write(loose + GameFolder.IMPORT_REPORT, JSON.stringify({"files": files}))
	return folder


func _write(file_path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(file_path.get_base_dir())
	var out := FileAccess.open(file_path, FileAccess.WRITE)
	out.store_string(text)
	out.close()


# A folder that looks like an install: its marker and the game's exe.
func _fake_install(folder_name: String) -> String:
	var folder := _base.path_join(folder_name)
	DirAccess.make_dir_recursive_absolute(folder)
	var marker := FileAccess.open(folder.path_join(GameFolder.MARKER), FileAccess.WRITE)
	marker.store_string("{}")
	marker.close()
	_touch(folder.path_join(GameFolder.EXE_NAME))
	return folder


# A small file at that path, folders and all.
func _touch(file_path: String) -> void:
	DirAccess.make_dir_recursive_absolute(file_path.get_base_dir())
	var file := FileAccess.open(file_path, FileAccess.WRITE)
	file.store_string("x")
	file.close()
