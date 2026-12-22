extends GutTest
## What the creature abilities do, in words (AbilityText, abilities.json
## "text"), and the tooltips of their names on the creature card (TermText).

const PATH := "res://data/abilities.json"


func test_fill_puts_the_entrys_numbers_in() -> void:
	var data := {"chance": 0.2, "damage_mult": 1.5, "defense_left": 0.6, "attack": 2, "rounds": 3,
			"every_rounds": 5, "ram": {"share": 0.75}, "lands_on": "both"}
	assert_eq(AbilityText.fill("{chance%} for {damage_mult+%} more", data, 2.0), "20% for 50% more")
	assert_eq(AbilityText.fill("ignores {defense_left-%}, -{attack} Attack", data, 2.0), "ignores 40%, -2 Attack")
	assert_eq(AbilityText.fill("for {seconds}, every {every}, each {round}", data, 2.0),
			"for 6 seconds, every 10 seconds, each 2 seconds")
	assert_eq(AbilityText.fill("{ram.share%} on {target}", data, 2.0), "75% on you and your creatures nearby")
	assert_eq(AbilityText.fill("{seconds}", {"rounds": 1}, 1.0), "1 second")
	assert_eq(AbilityText.fill("{target}", {}, 2.0), "you", "the Hero when the entry names no one")


func test_fill_leaves_what_it_cannot_fill() -> void:
	assert_eq(AbilityText.fill("{nothing%} and {name}", {"name": "Curse"}, 2.0), "{nothing%} and {name}")
	assert_eq(AbilityText.fill("no marks", {}, 2.0), "no marks")
	assert_eq(AbilityText.fill("open {chance", {"chance": 0.2}, 2.0), "open {chance")


func test_every_ability_says_what_it_does() -> void:
	for side: Array in [["abilities", AllyAbilities.text], ["enemy_abilities", EnemyAbilities.text]]:
		var entries: Dictionary = JsonFile.cached_field(PATH, side[0])
		for id: String in entries:
			var text: String = (side[1] as Callable).call(id)
			assert_false(text.is_empty(), "%s.%s has a text" % [side[0], id])
			assert_false("{" in text or "}" in text, "%s.%s: every placeholder filled: %s" % [side[0], id, text])
			assert_true(text.ends_with("."), "%s.%s ends as a sentence" % [side[0], id])


func test_the_words_follow_the_numbers() -> void:
	assert_eq(AllyAbilities.text("death_blow"), "20% chance for a hit to deal 2 times its damage.")
	assert_eq(AllyAbilities.terms("dread_knight"), [["Curse", AllyAbilities.text("curse")],
			["Death blow", AllyAbilities.text("death_blow")]])
	EnemyAbilities.override("curse", "chance", 0.5)
	assert_string_starts_with(EnemyAbilities.text("curse"), "50% chance on a hit")
	EnemyAbilities.clear_overrides()
	assert_string_ends_with(EnemyAbilities.text("curse"), "Lands on your creatures nearby.")


func test_terms_are_underlined_where_they_stand() -> void:
	var text := TermText.new()
	text.size = Vector2(254, 42)
	text.add("Flies. ")
	text.add_term("Curse", "What Curse does.")
	text.add(", ")
	text.add_term("Death blow", "What Death blow does.")
	text.add(".\nNo term on this line.")
	text.add_term("Plain", "")
	add_child_autofree(text)
	assert_eq(text.text, "Flies. Curse, Death blow.\nNo term on this line.Plain")
	assert_eq(text.term_count(), 2, "words without a tip are plain")
	assert_eq(text.get_line_count(), 2)
	var rects := text.term_rects()
	assert_eq(rects.size(), 2)
	assert_gt(rects[0].size.x, 0.0)
	assert_lt(rects[0].end.x, rects[1].position.x, "Curse lies left of Death blow")
	assert_eq(rects[0].position.y, rects[1].position.y, "on one line")
	assert_eq(text.tip_at(rects[0].get_center()), "What Curse does.")
	assert_eq(text.tip_at(rects[1].get_center()), "What Death blow does.")
	assert_eq(text.tip_at((rects[0].end + Vector2(rects[1].position.x, rects[0].end.y)) / 2.0), "", "the comma between")
	assert_eq(text.tip_at(Vector2(127, rects[0].end.y + 8.0)), "", "the line below")


func test_a_term_broken_over_two_lines_has_both_parts() -> void:
	var text := TermText.new()
	text.size = Vector2(60, 60)
	text.add_term("Summons a Demon from a fallen enemy", "Tip.")
	add_child_autofree(text)
	assert_gt(text.get_line_count(), 1)
	assert_eq(text.term_rects().size(), text.get_line_count(), "a part on every line")
	for rect in text.term_rects():
		assert_gt(rect.size.x, 0.0)
		assert_eq(text.tip_at(rect.get_center()), "Tip.")


func test_the_tooltip_comes_up_at_the_term_and_goes() -> void:
	var text := TermText.new()
	text.size = Vector2(254, 42)
	text.position = Vector2(100, 100)
	text.add_term("Curse", "What Curse does.")
	add_child_autofree(text)
	text.set_process(false)
	var rect := text.term_rects()[0]
	text.point_at(rect.get_center())
	var tip := text.shown_tip()
	assert_not_null(tip)
	assert_eq((tip.get_child(0) as Label).text, "What Curse does.")
	text.point_at(rect.get_center())
	assert_same(text.shown_tip(), tip, "kept while the pointer stays")
	text.point_at(Vector2(-50, -50))
	assert_null(text.shown_tip())


func test_the_creature_card_explains_its_abilities() -> void:
	var card := CreatureCard.new("necropolis", "dread_knight")
	add_child_autofree(card)
	assert_string_contains(card.description, "Curse, Death blow.")
	var text: TermText = card.find_children("*", "TermText", true, false)[0]
	var tips: Array = text.term_rects().map(func(rect: Rect2) -> String: return text.tip_at(rect.get_center()))
	assert_has(tips, AllyAbilities.text("curse"))
	assert_has(tips, AllyAbilities.text("death_blow"))
	assert_has(tips, EnemyAbilities.text("curse"), "what it does as an enemy too")
	card.add_note("A note.")
	assert_string_ends_with(card.description, "\nA note.")
	assert_gt(text.term_rects().size(), 0, "the terms stay after a note")


func test_a_cost_is_told_as_the_spells_show_theirs() -> void:
	assert_eq(AbilityText.fill("{cost}", {"mana": 2.0}, 1.0), AbilityText._number(2.0 * SpellManager.cost_mult()))
	assert_eq(AbilityText.fill("{cost}", {}, 1.0), "{cost}", "no mana to tell of")
	var cost := AbilityText._number(2.0 * SpellManager.cost_mult())
	assert_eq(AllyAbilities.text("spell_cost"), "Your spells cost %s Spell Points less while it fights beside you." % cost)
	assert_string_contains(EnemyAbilities.text("magic_damper"), "cost %s Spell Points more" % cost)
