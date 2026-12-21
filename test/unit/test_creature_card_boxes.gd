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
