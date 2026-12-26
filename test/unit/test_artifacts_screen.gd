extends GutTest
## The Artifacts screen: its Preset buttons as wide as the figure's frame, and
## the figure's empty boxes, which set the collection's filter.

const TOWN := "castle"


func before_each() -> void:
	SaveData.reset_progress()
	SaveData.unlock_town(TOWN)
	for id: String in ["centaurs_axe", "blackshard_of_the_dead_knight", "helm_of_the_alabaster_unicorn"]:
		SaveData.add_artifact(TOWN, id)


func after_all() -> void:
	SaveData.reset_progress()


func _screen() -> Control:
	var screen: Control = load("res://ui/artifacts_screen.gd").new()
	screen.town_id = TOWN
	return add_child_autofree(screen)


func test_the_preset_buttons_are_as_wide_as_the_figure_over_them() -> void:
	var screen := _screen()
	var last: Control = screen.preset_buttons[-1]
	assert_eq(screen.preset_buttons[0].position.x, screen.FIGURE_AT.x)
	assert_eq(last.position.x + last.size.x, screen.FIGURE_AT.x + screen.FIGURE_INSIDE.size.x + screen.BORDER * 2.0)
	assert_lt(screen.preset_buttons[0].size.x, screen.preset_step(), "with a gap between")


func test_an_empty_box_shows_its_slots_artifacts_and_all_again() -> void:
	var screen := _screen()
	assert_eq(screen.kinds().size(), 3)
	screen.empty_spots["right_hand"][0].pressed.emit()
	assert_eq(screen.slot_filter, "right_hand")
	assert_eq(screen.kinds().size(), 2)
	assert_eq(screen.empty_spots["ring"].size(), 2, "every empty box can be pressed")
	screen.empty_spots["right_hand"][0].pressed.emit()
	assert_eq(screen.slot_filter, screen.FILTER_ALL, "pressed again, all show")
	screen.empty_spots["feet"][0].pressed.emit()
	assert_eq(screen.slot_filter, "feet", "a slot with nothing found")
	assert_eq(screen.kinds().size(), 0)
	screen.next_filter()
	assert_eq(screen.slot_filter, screen.FILTER_ALL, "the filter's button goes on from there")


func test_a_worn_box_still_takes_off() -> void:
	var screen := _screen()
	screen.put_on("centaurs_axe")
	assert_false(screen.empty_spots.has("right_hand"), "it isn't empty")
	assert_eq(screen.worn_spots.size(), 1)
	screen.worn_spots[0].pressed.emit()
	assert_true(screen.empty_spots.has("right_hand"))


func test_the_keyboard_stays_on_the_figure_as_an_artifact_comes_off() -> void:
	var screen := _screen()
	screen.put_on("centaurs_axe")
	screen.worn_spots[0].grab_focus()
	screen.worn_spots[0].pressed.emit()
	var focused := get_viewport().gui_get_focus_owner()
	assert_not_null(focused)
	assert_true(screen.is_ancestor_of(focused) and not focused.is_queued_for_deletion())


func test_the_forge_over_it_is_out_of_the_arrows_reach() -> void:
	var screen := _screen()
	assert_true(screen.open_forge().top_level, "so the arrows and Tab stay in it")
