extends GutTest
## Finds on the map: art with several frames shimmers, other art lies still.

const ART := "ui/zz_pile"

var pile: PileSprite


func before_each() -> void:
	pile = add_child_autofree(preload("res://scenes/resource_pile.tscn").instantiate())


func after_each() -> void:
	AssetDB._frames.erase(ART)


# Art of this many frames, 10 a second, under ART.
func _make_art(count: int) -> SpriteFrames:
	var frames := SpriteFrames.new()
	frames.add_animation("idle")
	frames.set_animation_speed("idle", 10.0)
	for i in count:
		frames.add_frame("idle", PlaceholderTexture2D.new())
	AssetDB._frames[ART] = frames
	return frames


func test_art_with_frames_goes_through_them_all_in_a_loop() -> void:
	var frames := _make_art(4)
	pile.show_art(ART)
	assert_true(pile.is_processing())
	var seen := {}
	for i in 4:
		pile._phase = i / 4.0
		pile._shimmer()
		seen[pile.texture] = true
	assert_eq(seen.size(), frames.get_frame_count("idle"), "every frame has its turn")


func test_two_piles_do_not_start_in_step() -> void:
	_make_art(4)
	pile.show_art(ART)
	var first := pile._phase
	pile.show_art(ART)
	assert_ne(pile._phase, first)


func test_a_pooled_pile_given_still_art_stops_shimmering() -> void:
	_make_art(4)
	pile.show_art(ART)
	pile.show_art("ui/zz_no_such_art")
	assert_false(pile.is_processing())
	assert_not_null(pile.texture)
