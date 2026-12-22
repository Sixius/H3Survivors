extends GutTest
## An earlier install's art for the update screen: found in its folder, and
## looked up after the player's import and before the placeholders.

const PreRun := preload("res://test/support/pre_run.gd")
const ID := "ui/test_stand_in_art_only"

var _folder := PreRun.folder + "stand_in_art/"
var _roots: Array[String] = []


func before_each() -> void:
	_roots = (AssetDB.get("_roots") as Array[String]).duplicate()
	var loose := ArtPack.loose_folder(_folder)
	DirAccess.make_dir_recursive_absolute(loose + "ui")
	var image := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	image.fill(Color.RED)
	image.save_png(loose + ID + ".png")
	var report := FileAccess.open(loose + GameFolder.IMPORT_REPORT, FileAccess.WRITE)
	report.store_string("{}")
	report.close()


func after_each() -> void:
	AssetDB.set("_roots", _roots)
	AssetDB.clear_cache()
	UIKit.reload()
	ArtPack.remove_folder(_folder)


func test_an_install_without_art_has_none_to_lend() -> void:
	assert_eq(ArtPack.art_of("user://test_stand_in_art_none/"), "")


func test_an_installs_loose_import_is_found() -> void:
	assert_eq(ArtPack.art_of(_folder), ArtPack.loose_folder(_folder))


func test_a_stand_in_folder_comes_before_the_placeholders() -> void:
	assert_false(AssetDB.has_texture(ID))
	AssetDB.add_stand_in_root(ArtPack.art_of(_folder))
	AssetDB.add_stand_in_root(ArtPack.art_of(_folder))
	var roots: Array[String] = AssetDB.get("_roots")
	assert_eq(roots.size(), _roots.size() + 1, "added once")
	assert_eq(roots[0], _roots[0], "the player's import is still looked at first")
	assert_eq(roots[-1], _roots[-1], "the placeholders last")
	assert_true(AssetDB.has_texture(ID))
	assert_eq(AssetDB.get_texture(ID).get_size(), Vector2(2, 2))
