extends GutTest
## AssetDB's animation sheets: which groups a meta.json may bring, and which of
## them UnitSprite shows for a blow taken and a blow struck.

const FOLDER := "user://test_asset_sheet"


func before_each() -> void:
	DirAccess.make_dir_recursive_absolute(FOLDER)
	var image := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	image.save_png(FOLDER + "/sheet.png")


func after_each() -> void:
	for file: String in ["sheet.png", "meta.json"]:
		DirAccess.remove_absolute(FOLDER + "/" + file)
	DirAccess.remove_absolute(FOLDER)


# A sheet's meta.json with two tiny frames for each animation named.
func _write_meta(groups: Array[String]) -> void:
	var meta := {}
	for group in groups:
		meta[group] = {"fps": 10, "anchor": [1, 2], "size": [2, 2], "frames": [[0, 0, 2, 2, 0, 0], [0, 0, 1, 1, 0, 0]]}
	var file := FileAccess.open(FOLDER + "/meta.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(meta))
	file.close()


func test_a_creature_s_defending_and_blows_up_and_down_load_once_played() -> void:
	_write_meta(["idle", "attack", "defend", "attack_up", "attack_down"])
	var frames := AssetDB._load_sheet(FOLDER)
	for group in AssetDB.MELEE_GROUPS:
		assert_true(frames.has_animation(group), "%s is loaded" % group)
		assert_false(frames.get_animation_loop(group), "%s plays once" % group)
		assert_eq(frames.get_animation_speed(group), 10.0)


func test_art_without_them_has_none() -> void:
	_write_meta(["idle", "attack"])
	var frames := AssetDB._load_sheet(FOLDER)
	for group in AssetDB.MELEE_GROUPS:
		assert_false(frames.has_animation(group), "no %s borrowed from idle" % group)


# A sprite playing a sheet that has only those animations.
func _sprite_with(groups: Array[String]) -> UnitSprite:
	_write_meta(groups)
	var sprite := UnitSprite.new()
	add_child_autofree(sprite)
	sprite.setup("creature/zz_none")
	sprite._sprite.sprite_frames = AssetDB._load_sheet(FOLDER)
	sprite.play("idle")
	return sprite


func test_defending_plays_once_and_holds_against_hits() -> void:
	var sprite := _sprite_with(["idle", "hit", "defend"])
	sprite.play("hit")
	assert_eq(sprite.current_animation(), "hit", "a hit shows the hit")
	sprite.play("defend")
	assert_eq(sprite.current_animation(), "defend")
	sprite._sprite.frame = 1
	sprite.play("hit")
	sprite.play("defend")
	assert_eq(sprite.current_animation(), "defend", "not cut short")
	assert_eq(sprite._sprite.frame, 1, "nor started again")


func test_defending_on_art_without_it_shows_the_hit() -> void:
	var sprite := _sprite_with(["idle", "hit"])
	sprite.play("defend")
	assert_eq(sprite.current_animation(), "hit")


func test_a_blow_up_or_down_shows_the_attack_that_way() -> void:
	var sprite := _sprite_with(["idle", "attack", "attack_up", "attack_down"])
	sprite.attack_at(Vector2(10, -10))
	assert_eq(sprite.current_animation(), "attack_up")
	sprite.attack_at(Vector2(-10, 10))
	assert_eq(sprite.current_animation(), "attack_down", "facing left too")
	sprite.attack_at(Vector2(10, -4))
	assert_eq(sprite.current_animation(), "attack", "within 30 degrees of level is straight")
	assert_eq(sprite.current_group(), "attack")


func test_a_blow_up_without_the_art_shows_the_straight_attack() -> void:
	var sprite := _sprite_with(["idle", "attack"])
	sprite.attack_at(Vector2(0, -10))
	assert_eq(sprite.current_animation(), "attack")
