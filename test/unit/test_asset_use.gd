extends GutTest
## The record of loaded files the asset browser reads: added to across
## sessions, and nothing counted without a window.

const PreRun := preload("res://test/support/pre_run.gd")
const ROOT := "res://assets/imported/"

var _test_path := PreRun.folder + "asset_use.json"


func before_each() -> void:
	AssetUse.path = _test_path
	if FileAccess.file_exists(_test_path):
		DirAccess.remove_absolute(_test_path)


func after_each() -> void:
	if FileAccess.file_exists(_test_path):
		DirAccess.remove_absolute(_test_path)
	AssetUse.path = AssetUse.PATH
	AssetUse.start(AssetDB.imported_root())


func test_files_are_kept_below_the_imported_folder_and_added_to() -> void:
	AssetUse.start(ROOT, true)
	AssetUse.seen(ROOT + "ui/a.png")
	AssetUse.seen(ROOT + "ui/a.png")
	AssetUse.seen("res://assets/placeholder/b.png")
	assert_eq(AssetUse.count(), 1, "once each, and only imported files")
	AssetUse.save()
	AssetUse.start(ROOT, true)
	AssetUse.seen(ROOT + "sfx/c.wav")
	AssetUse.save()
	var files: Dictionary = JsonFile.load_dict(_test_path)["files"]
	assert_eq(files.keys().size(), 2)
	assert_true(files.has("ui/a.png") and files.has("sfx/c.wav"))


func test_nothing_is_counted_without_a_window() -> void:
	AssetUse.start(ROOT, false)
	AssetUse.seen(ROOT + "ui/a.png")
	AssetUse.save()
	assert_eq(AssetUse.count(), 0)
	assert_false(FileAccess.file_exists(_test_path))


func test_files_from_a_new_art_pack_count_under_the_same_names() -> void:
	AssetUse.start("res://imported_pack_1/", true)
	AssetUse.seen("res://imported_pack_1/ui/a.png")
	AssetUse.follow("res://imported_pack_2/")
	AssetUse.seen("res://imported_pack_2/sfx/c.wav")
	AssetUse.seen("res://imported_pack_2/ui/a.png")
	assert_eq(AssetUse.count(), 2, "what was seen stays, under the same name")
	AssetUse.save()
	var files: Dictionary = JsonFile.load_dict(_test_path)["files"]
	assert_true(files.has("ui/a.png") and files.has("sfx/c.wav"))


func test_a_tool_run_counts_into_its_own_file_without_a_window() -> void:
	OS.set_environment(AssetUse.ENV, _test_path)
	AssetUse.path = AssetUse.PATH
	AssetUse.start(ROOT, false)
	OS.unset_environment(AssetUse.ENV)
	AssetUse.seen(ROOT + "ui/a.png")
	AssetUse.save()
	assert_eq(AssetUse.path, _test_path, "the file named by H3_ASSET_USE")
	assert_true(JsonFile.load_dict(_test_path)["files"].has("ui/a.png"))
