extends GutTest
## The creature card's five boxes: the stack's morale and luck in the first
## two, and what is on the stack in the other three.


func test_morale_and_luck_show_past_three() -> void:
	var card := CreatureCard.new("castle", "pikeman")
	add_child_autofree(card)
	card.show_morale_luck(Vector2i(5, -1))
	assert_eq(card.values["Morale"], "+5")
	assert_eq(card.values["Luck"], "-1")
	var numbers: Array = card.find_children("*", "Label", true, false).filter(
			func(label: Label) -> bool: return label.text == "+5")
	assert_eq(numbers.size(), 1, "the number is written past +3, where the picture has no more symbols")


func test_three_boxes_show_what_is_on_the_stack() -> void:
	var card := CreatureCard.new("castle", "pikeman")
	add_child_autofree(card)
	var on_it: Array[Dictionary] = []
	for name: String in ["Cursed", "Bless", "Haste", "Mirth", "Stone Skin"]:
		on_it.append({"name": name, "picture": "", "harmful": name == "Cursed", "left": 12.2})
	card.show_effects(on_it)
	assert_eq(card.effects, ["Cursed", "Bless", "Haste"] as Array[String])
	var texts: Array = card.find_children("*", "Label", true, false).map(func(label: Label) -> String: return label.text)
	assert_has(texts, "13", "the seconds left, rounded up")
	assert_has(texts, "+2", "the last box counts those that found no box")


func test_hold_names_the_levels_it_stops() -> void:
	var text := CreatureCard.hold_examples(23.0, 6)
	var lines := text.split("\n")
	assert_eq(lines[0], "Hold 23 stops about:")
	assert_eq(lines[1], "4 creatures of level 1", "level 1 creatures have 5 Hit Points in the middle")
	assert_eq(lines[2], "1 creature of level 2")
	assert_eq(lines[3], "Level 3 and up: only slowed", "too heavy from there")
	# A level 1 stack stops nothing more than allies.defend.levels_above past its own.
	var top := 1 + int(AllyManager.rules()["defend"]["levels_above"])
	assert_string_ends_with(CreatureCard.hold_examples(100000.0, 1), "Level %d and up: only slowed" % (top + 1))


func test_a_windows_ok_button_covers_no_box_and_no_text() -> void:
	var window: Control = load("res://ui/creature_window.gd").new("necropolis", "dread_knight")
	add_child_autofree(window)
	var button := Rect2(window.ok_button.position, window.ok_button.size)
	for box: Vector2 in CreatureCard.EFFECT_BOXES:
		assert_false(button.intersects(Rect2(box, CreatureCard.EFFECT_SIZE)), "the boxes stay free")
	var text: Control = window.card.find_children("*", "TermText", true, false)[0]
	assert_false(button.intersects(Rect2(text.position, text.size)), "the description ends before it")
	assert_lt(button.end.y, window.card.size.y - CreatureCard.SIZE.y + 277.0, "above the red frame, however tall")


func test_the_difficulty_cards_tell_only_what_changes() -> void:
	var select: Script = load("res://ui/hero_select.gd")
	for id: String in Settings.difficulty_ids():
		var card: Control = autofree(select.difficulty_card(id))
		var words: Array = card.find_children("*", "Label", true, false).map(func(label: Label) -> String: return label.text)
		assert_eq(" ".join(words).count("For a"), 0, id)


func test_a_fixed_damage_is_one_number() -> void:
	assert_eq(CreatureCard.damage_text(Vector2(50, 50)), "50")
	assert_eq(CreatureCard.damage_text(Vector2(2, 3)), "2 - 3")
	assert_eq(CreatureCard.damage_with_bonus(Vector2(50, 50), Vector2(75, 75)), "50 (75)")


func test_a_big_hold_has_its_thousands_apart() -> void:
	assert_string_starts_with(CreatureCard.hold_examples(84520.0, 7), "Hold 84,520 stops about:")


func test_every_creature_stands_on_the_stage() -> void:
	for creature: Dictionary in ContentFilter.all_creatures():
		var feet := CreatureCard.standing_at(creature["id"])
		assert_between(feet.y, CreatureCard.FEET.y, CreatureCard.STAGE.size.y, creature["id"])
	assert_eq(CreatureCard.standing_at("pikeman"), CreatureCard.FEET, "one that fits stands where HoMM3's do")


func test_in_a_run_growth_counts_the_heros_part_too() -> void:
	var town := AllyGrowth.weekly("castle", 1)
	var card: CreatureCard = autofree(CreatureCard.new("castle", "pikeman", null, null, town + 1.0))
	assert_eq(card.values["Growth"], "+" + AllyGrowth.text(town + 1.0))
	var plain: CreatureCard = autofree(CreatureCard.new("castle", "pikeman"))
	assert_eq(plain.values["Growth"], "+" + AllyGrowth.text(town))
