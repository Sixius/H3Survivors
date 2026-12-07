extends GutTest
## AllyGrowth: how many creatures join each Week, by tier and building, written as fractions.


func test_amounts_are_written_as_fractions() -> void:
	assert_eq(AllyGrowth.text(3.0), "3")
	assert_eq(AllyGrowth.text(2.0 / 3.0), "2/3")
	assert_eq(AllyGrowth.text(4.0 / 3.0), "1 1/3")
	assert_eq(AllyGrowth.text(0.25), "1/4")
	assert_eq(AllyGrowth.text(1.0 / 12.0), "1/12")
	assert_eq(AllyGrowth.text(0.0), "0")


func test_balance_amounts_may_be_fractions() -> void:
	assert_almost_eq(AllyGrowth.amount_of("2/3"), 2.0 / 3.0, 0.00001)
	assert_eq(AllyGrowth.amount_of(1.0), 1.0)
	assert_eq(AllyGrowth.amount_of(2), 2.0)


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


func test_fraction_note_explains_the_first_part_of_a_creature() -> void:
	assert_eq(AllyGrowth.fraction_note([["Pikeman", "+1"], ["Archer", "+2/3"], ["Monk", "+1/4"], ["Angel", "+1/12"]]),
			"+1/4 means one more creature every 4 Weeks.")
	assert_eq(AllyGrowth.fraction_note([["Archer", "+2/3"]]), "+2/3 means 2 more creatures every 3 Weeks.")
	assert_eq(AllyGrowth.fraction_note([["Pikeman", "+1"]]), "")
