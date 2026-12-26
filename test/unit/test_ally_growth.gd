extends GutTest
## AllyGrowth: how many creatures join each Week, by tier and building, written as decimals.


func test_amounts_are_written_as_decimals() -> void:
	assert_eq(AllyGrowth.text(3.0), "3")
	assert_eq(AllyGrowth.text(10.0), "10")
	assert_eq(AllyGrowth.text(2.0 / 3.0), "0.67")
	assert_eq(AllyGrowth.text(4.0 / 3.0), "1.33")
	assert_eq(AllyGrowth.text(0.5), "0.5")
	assert_eq(AllyGrowth.text(0.25), "0.25")
	assert_eq(AllyGrowth.text(1.0 / 12.0), "0.08")
	assert_eq(AllyGrowth.text(0.0), "0")
	assert_eq(AllyGrowth.text(3 * 0.334), "1", "a full set of keep levels reads as a whole creature")


func test_a_rounded_part_never_comes_up_short() -> void:
	# 0.33 would take a fourth Week to make a whole creature.
	for pair: Array in [[2, 3.0], [4, 3.0], [6, 6.0], [7, 12.0]]:
		assert_true(AllyGrowth.per_keep_level(pair[0]) * float(pair[1]) >= 1.0, "tier %d" % pair[0])


func test_higher_tiers_grow_slower() -> void:
	for tier in range(1, 7):
		assert_gt(AllyGrowth.per_keep_level(tier), AllyGrowth.per_keep_level(tier + 1))


func test_a_stack_starts_with_one_weeks_growth_and_never_none() -> void:
	assert_eq(AllyGrowth.starting_stack(3.0), 3.0)
	assert_eq(AllyGrowth.starting_stack(1.0 / 12.0), float(AllyGrowth.rules()["start_min"]))


func test_building_rows_list_each_tier_a_building_adds_to() -> void:
	var keep := AllyGrowth.building_rows("castle", "fort")
	assert_eq(keep.size(), 7)
	assert_eq(keep[0], [AllyGrowth.creature_name("castle", 1), "+" + AllyGrowth.text(AllyGrowth.per_keep_level(1))])
	assert_eq(AllyGrowth.building_rows("castle", "griffin_bastion").size(), 1)
	assert_true(AllyGrowth.building_rows("castle", "dwelling_1").is_empty())


func test_part_note_explains_the_first_part_of_a_creature() -> void:
	assert_eq(AllyGrowth.part_note([["Pikeman", "+1"], ["Archer", "+0.67"], ["Griffin", "+0.33"], ["Angel", "+0.08"]]),
			"+0.33 means one more creature every 3 Weeks.")
	assert_eq(AllyGrowth.part_note([["Archer", "+0.67"]]), "Parts add up over the Weeks until they make a whole creature.")
	assert_eq(AllyGrowth.part_note([["Pikeman", "+1"]]), "")


func test_gremlins_grow_a_third_faster_wherever_growth_shows() -> void:
	var one := AllyGrowth.per_keep_level(1)
	assert_eq(AllyGrowth.creature_name("tower", 1), "Gremlin")
	assert_eq(AllyGrowth.text(AllyGrowth.keep_level_growth("tower", 1)), "1.33")
	assert_eq(AllyGrowth.text(3.0 * AllyGrowth.keep_level_growth("tower", 1)), "4", "Fort, Citadel and Castle")
	assert_true(3.0 * AllyGrowth.keep_level_growth("tower", 1) >= 4.0, "four whole ones a Week, never one short")
	assert_eq(AllyGrowth.building_rows("tower", "citadel")[0], ["Gremlin", "+1.33"])
	assert_eq(float(AllyGrowth.sources("tower", 1)[0]["amount"]), AllyGrowth.keep_level_growth("tower", 1))
	assert_eq(AllyGrowth.keep_level_growth("tower", 2), AllyGrowth.per_keep_level(2), "only the Gremlins")
	assert_eq(AllyGrowth.keep_level_growth("castle", 1), one, "only the Tower's")


func test_part_note_passes_over_more_than_one_creature() -> void:
	assert_eq(AllyGrowth.part_note([["Gremlin", "+1.33"], ["Iron Golem", "+0.5"]]), "+0.5 means one more creature every 2 Weeks.")
