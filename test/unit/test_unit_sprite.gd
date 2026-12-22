extends GutTest
## UnitSprite's groups: what may cut what short.

var sprite: UnitSprite


func before_each() -> void:
	sprite = UnitSprite.new()
	add_child_autofree(sprite)
	sprite.setup("creature/zz_none")


func test_a_hit_does_not_cut_a_shot_or_a_blow_short() -> void:
	for group: String in ["shoot", "attack"]:
		sprite.play(group)
		sprite.play("hit")
		assert_eq(sprite.current_group(), group, "a hit leaves %s playing" % group)
		assert_true(sprite.holds_still(), "and it still stands still")
		sprite._sprite.stop()
		sprite._on_animation_finished()


func test_a_hit_plays_otherwise() -> void:
	sprite.play("move")
	sprite.play("hit")
	assert_eq(sprite.current_group(), "hit")


func test_a_spell_effect_on_a_flyer_sits_on_its_body_up_in_the_air() -> void:
	var creature: Creature = add_child_autofree(preload("res://scenes/creature.tscn").instantiate())
	creature.position = Vector2(100, 200)
	creature.sprite.position.y = -40.0
	assert_eq(SpellManager._on_unit(creature), Vector2(100, 160))
	creature.sprite.position.y = 0.0
	assert_eq(SpellManager._on_unit(creature), Vector2(100, 200), "on the ground, at its foot")


func test_gains_sit_side_by_side_in_one_row() -> void:
	var number := DamageNumber.new()
	add_child_autofree(number)
	var icon := AssetDB.get_texture("ui/resource_small/gold")
	var gains: Array[Dictionary] = [{"amount": 250, "icon": icon}, {"amount": 5, "icon": icon}]
	number.show_gains(gains, Vector2.ZERO, Color.WHITE, 10.0, 1.0)
	var labels := number.find_children("*", "Label", false, false)
	var shown := labels.filter(func(label: Label) -> bool: return label.visible)
	assert_eq(shown.size(), 2)
	assert_eq((shown[0] as Label).text, "+250")
	assert_eq((shown[1] as Label).text, "+5")
	assert_gt((shown[1] as Label).position.x, (shown[0] as Label).position.x + (shown[0] as Label).size.x,
			"the second sits after the first and its icon")
	number.show_number(3, Vector2.ZERO, Color.WHITE, 10.0, 1.0)
	shown = labels.filter(func(label: Label) -> bool: return label.visible)
	assert_eq(shown.size(), 1, "shown again for one thing, the row's others are hidden")


func test_a_shot_meets_a_flyer_at_the_middle_of_its_body() -> void:
	var creature: Creature = add_child_autofree(preload("res://scenes/creature.tscn").instantiate())
	creature.creature_id = "griffin"
	var standing := ShotArt.middle_height(creature, 18.0)
	creature.sprite.position.y = -40.0
	assert_almost_eq(ShotArt.middle_height(creature, 18.0), standing + 40.0, 0.01, "as high as it flies")
	assert_eq(ShotArt.middle_height(null, 18.0), 18.0)


func test_a_body_is_measured_from_its_feet_to_its_top_not_the_frame_s_cut() -> void:
	if not AssetDB.has_texture("creature/air_elemental"):
		pending("needs the imported Air Elemental art")
		return
	# Its first idle frame: feet at 127 in a 135 tall frame, drawn from 29 down.
	assert_eq(AssetDB.body_height("creature/air_elemental"), 98.0)


# Gives the sprite turning art of two frames beside its stand-in groups.
func _give_turning() -> void:
	var frames := sprite._sprite.sprite_frames.duplicate() as SpriteFrames
	frames.add_animation("turn")
	frames.set_animation_loop("turn", false)
	for i in 2:
		frames.add_frame("turn", PlaceholderTexture2D.new())
	sprite._sprite.sprite_frames = frames
	sprite._turn_seconds = 1.0


# Sets how far through its turning the sprite is, from 0 to 1, and draws that.
func _turn_to(share: float) -> void:
	sprite._turning_from = GameClock.now() - share
	sprite._turn_round()


func test_a_turning_creature_flips_half_way_on_the_same_picture() -> void:
	_give_turning()
	assert_true(sprite._start_turning())
	sprite._left = true
	var shown: Array = []
	for share: float in [0.0, 0.3, 0.6, 0.8]:
		_turn_to(share)
		shown.append([sprite._sprite.frame, sprite._sprite.scale.x])
	assert_eq(shown, [[0, 1.0], [1, 1.0], [1, -1.0], [0, -1.0]])
	_turn_to(1.0)
	assert_eq(sprite.current_animation(), "idle")
	assert_eq(sprite._sprite.scale.x, -1.0)


func test_walking_on_does_not_cut_a_turning_short_but_a_blow_does() -> void:
	_give_turning()
	sprite._settle = 0.0
	sprite.update_motion(Vector2(-50, 0))
	assert_true(sprite.is_facing_left(), "it counts as facing the new way at once")
	assert_eq(sprite.current_animation(), "turn")
	sprite.update_motion(Vector2(-50, 0))
	assert_eq(sprite.current_animation(), "turn")
	assert_eq(sprite.current_group(), "move")
	sprite.play("attack")
	assert_eq(sprite.current_animation(), "attack")
	assert_eq(sprite._sprite.scale.x, -1.0, "struck facing the new way")


func test_turning_for_a_blow_flips_at_once() -> void:
	_give_turning()
	sprite.face(-50.0, true)
	assert_eq(sprite.current_animation(), "idle")
	assert_eq(sprite._sprite.scale.x, -1.0)


func test_a_creature_that_turns_landed_flips_in_flight() -> void:
	_give_turning()
	sprite._turns_landed = true
	sprite._settle = 0.0
	sprite.update_motion(Vector2(50, 0))
	sprite.update_motion(Vector2(-50, 0))
	assert_eq(sprite.current_animation(), "move", "no landed turning in the air")
	assert_eq(sprite._sprite.scale.x, -1.0)


func test_a_creature_that_turns_landed_still_turns_when_standing() -> void:
	_give_turning()
	sprite._turns_landed = true
	sprite._settle = 0.0
	sprite._dead_zone = 0.0
	sprite.face(-50.0)
	assert_eq(sprite.current_animation(), "turn")
