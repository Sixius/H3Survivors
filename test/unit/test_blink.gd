extends GutTest
## Devils get about by vanishing and appearing further along (Blink).

var sprite: UnitSprite


func before_each() -> void:
	sprite = UnitSprite.new()
	add_child_autofree(sprite)
	sprite.setup("creature/devil")
	if not Blink.can(sprite):
		pending("needs the imported Devil art")


# Ends the animation on screen as if it had played through.
func _play_out() -> void:
	sprite._sprite.stop()
	sprite._on_animation_finished()


func test_only_art_with_a_vanish_and_an_appear_blinks() -> void:
	var walker := UnitSprite.new()
	add_child_autofree(walker)
	walker.setup("creature/pikeman")
	assert_false(Blink.can(walker))


func test_it_stands_while_fading_then_jumps_once() -> void:
	if not Blink.can(sprite):
		return
	var blink := Blink.new()
	var wanted := Vector2(100.0, 0.0)
	assert_eq(blink.velocity(sprite, wanted, 1000.0, 0.1), Vector2.ZERO)
	assert_eq(sprite.current_group(), "vanish")
	for i in 3:
		assert_eq(blink.velocity(sprite, wanted, 1000.0, 0.1), Vector2.ZERO)
	# Hurt while fading, it doesn't flinch back into view.
	sprite.play("hit")
	assert_eq(sprite.current_group(), "vanish")
	_play_out()
	assert_eq(sprite.current_group(), "vanish", "holds the faded frame")
	var jump := blink.velocity(sprite, wanted, 1000.0, 0.1)
	# The jump makes up for the wait after it too (balance.json blink.wait).
	var wait := float(JsonFile.load_field(Blink.BALANCE_PATH, "blink").get("wait", 0.0))
	var stretch := (sprite.group_seconds("vanish") + sprite.group_seconds("appear") + wait) \
			/ sprite.group_seconds("vanish")
	assert_almost_eq(jump.x * 0.1, 4 * 10.0 * stretch, 0.01)
	assert_eq(sprite.current_group(), "appear")
	assert_true(blink.busy())
	assert_eq(blink.velocity(sprite, wanted, 1000.0, 0.1), Vector2.ZERO)
	_play_out()
	blink.velocity(sprite, wanted, 1000.0, 0.1)
	assert_false(blink.busy())
	assert_eq(sprite.current_group(), "idle")


func test_the_jump_stops_short_of_the_target() -> void:
	if not Blink.can(sprite):
		return
	var blink := Blink.new()
	blink.velocity(sprite, Vector2(500.0, 0.0), 30.0, 0.1)
	for i in 5:
		blink.velocity(sprite, Vector2(500.0, 0.0), 30.0, 0.1)
	_play_out()
	assert_almost_eq(blink.velocity(sprite, Vector2(500.0, 0.0), 30.0, 0.1).length() * 0.1, 30.0, 0.01)
