extends GutTest
## Windows and cards keep within their place: right-click cards within the
## screen, the Blacksmith's words within their box, the Victory screen's damage
## table within its rows, and the HUD's small boxes past what the icons show.

const BLACKSMITH := preload("res://ui/blacksmith_window.gd")
const VICTORY := preload("res://ui/victory_screen.tscn")
const HUD := preload("res://ui/hud.gd")
## The biggest set of misc artifacts that can be worn at once.
const MISC := ["statue_of_legion", "cornucopia", "wizards_well", "bow_of_the_sharpshooter", "elixir_of_life"]
## Tall misc cards: a Quarterfact of the four Orbs beside another Quarterfact and
## more, which once crashed the game in a window (the worn cards' layout).
const ORBS := "quarter:orb_of_driving_rain+orb_of_silt+orb_of_tempestuous_fire+orb_of_the_firmament"
const TALL_MISC := ["head_of_legion", "mystic_orb_of_mana", "elixir_of_life",
		"quarter:tome_of_air_magic+tome_of_earth_magic+tome_of_fire_magic+tome_of_water_magic"]


func test_compared_artifacts_never_leave_the_screen() -> void:
	for case: Array in [["badge_of_courage", MISC], ["power_of_the_dragon_father", ["armor_of_the_damned"]],
			[ORBS, TALL_MISC]]:
		var holder: Control = add_child_autofree(Control.new())
		var content := InfoCards.artifact_compared(case[0], case[1])
		var popup := InfoPopup.open(holder, content)
		await wait_process_frames(4)
		var screen := content.get_viewport_rect()
		for window: Control in content.find_children("*", "HommWindow", true, false):
			assert_true(screen.encloses(window.get_global_rect()),
					"%s's card at %s within %s" % [window.title, window.get_global_rect(), screen])
		var center: Control = popup.get_child(0)
		assert_eq(center.scale, Vector2.ONE, "%s: drawn at full size, worn ones left out instead" % case[0])
		popup.close()


func test_every_war_machines_words_fit_the_blacksmiths_box() -> void:
	var window: Control = add_child_autofree(BLACKSMITH.new())
	await wait_process_frames(2)
	for id: String in window.slots:
		window.pick(id)
		await wait_process_frames(1)
		var words: Label = window._description
		assert_lte(words.get_line_count() * words.get_line_height(), int(BLACKSMITH.DESCRIPTION.size.y), id)


func test_the_damage_table_shows_whole_rows_and_leaves_a_margin() -> void:
	var damage := {}
	for i in 20:
		damage["creature/made_up_%d" % i] = 100.0 + i
	var screen: Control = VICTORY.instantiate()
	screen.stats = {"damage": damage, "days": 3, "level": 5}
	add_child_autofree(screen)
	await wait_process_frames(2)
	var scroll: ScrollContainer = screen.find_child("Scroll", true, false)
	var gap := UIKit.size("separation")
	assert_eq(fmod(scroll.custom_minimum_size.y + gap, gap * 4.0), 0.0, "no row cut through")
	assert_lte(scroll.custom_minimum_size.y, float(screen.DAMAGE_ROWS * gap * 4))


func test_morale_past_three_shows_one_symbol_and_the_number() -> void:
	var hud: Control = autofree(HUD.new())
	hud._show_morale_luck(hud._morale_icon, hud._morale_more, "morale_small", 3)
	assert_false(hud._morale_more.visible, "three symbols say +3")
	hud._show_morale_luck(hud._morale_icon, hud._morale_more, "morale_small", 5)
	assert_true(hud._morale_more.visible)
	assert_eq(hud._morale_more.text, "+5")
	assert_true(hud._morale_icon.texture is AtlasTexture, "one symbol cut from the +1 icon")
	hud._show_morale_luck(hud._morale_icon, hud._morale_more, "morale_small", -2)
	assert_false(hud._morale_more.visible)


func test_whole_numbers_read_back_from_a_file_show_without_decimals() -> void:
	var screen: Control = VICTORY.instantiate()
	screen.stats = {"days": 60.0, "creatures_defeated": 2473.0, "level": 31.0, "mines_captured": 2.0}
	add_child_autofree(screen)
	await wait_process_frames(2)
	for label: Label in screen.find_children("*", "Label", true, false):
		assert_false(label.text.ends_with(".0"), label.text)
