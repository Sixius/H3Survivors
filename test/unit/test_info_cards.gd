extends GutTest
## What the right-click cards say: Attack's and Defense's totals, and what each
## skill does at a level.


# A Hero's stats with that Attack and Defense, and what artifacts add.
func _stats(attack: int, defense: int, worn: Dictionary = {}) -> StatBlock:
	var stats := StatBlock.new()
	stats.set_primary_skills({"attack": attack, "defense": defense, "spell_power": 1, "knowledge": 1})
	stats.set_primary_bonus(worn)
	return stats


# The value of a card's row, by its name.
func _row(rows: Array, what: String) -> String:
	for row: Array in rows:
		if row[0] == what:
			return row[1]
	return "(no row)"


func test_attack_lists_its_points_and_what_they_give() -> void:
	var rows := InfoCards.primary_totals("attack", _stats(4, 0, {"attack": 2}))
	assert_eq(_row(rows, "The Hero's own"), "4")
	assert_eq(_row(rows, "From artifacts"), "+2")
	assert_eq(_row(rows, "Your creatures' Attack"), "+6", "a point each")
	var bonus := roundi((AllyManager.damage_bonus(6.0) - 1.0) * 100.0)
	assert_gt(bonus, 0)
	assert_eq(_row(rows, "Your creatures' damage"), "up to +%d%%" % bonus)


func test_the_towns_upgrades_have_a_row_of_their_own() -> void:
	var rows := InfoCards.primary_totals("attack", _stats(4, 0), 3)
	assert_eq(_row(rows, "The Hero's own"), "1")
	assert_eq(_row(rows, "From Town upgrades"), "+3")
	assert_eq(_row(InfoCards.primary_totals("attack", _stats(4, 0)), "From Town upgrades"), "(no row)")


func test_no_artifact_row_without_artifacts() -> void:
	assert_eq(_row(InfoCards.primary_totals("attack", _stats(3, 0)), "From artifacts"), "(no row)")


func test_defense_lists_damage_taken_and_slowing() -> void:
	var stats := _stats(0, 5)
	var rows := InfoCards.primary_totals("defense", stats)
	var rule: Dictionary = JsonFile.load_field("res://data/balance.json", "hero_defense")
	assert_eq(_row(rows, "The Hero's own"), "5")
	assert_eq(_row(rows, "Each point over an enemy's Attack"), "-%s%% damage, to -%d%%"
			% [InfoCards.short_number(float(rule["above"]) * 100.0), roundi(float(rule["most_cut"]) * 100.0)])
	assert_eq(_row(rows, "Each point under it"), "+%s%% damage, to x%s"
			% [InfoCards.short_number(float(rule["below"]) * 100.0), InfoCards.short_number(Hero.for_difficulty(rule, "most_mult", 1.0))])
	assert_eq(_row(rows, "Armorer and the like"), "(no row)", "nothing else cuts damage here")
	assert_string_starts_with(_row(rows, "Crowds drag you"), "up to -", "the most it can be, for a crowd of little weight")
	assert_eq(_row(rows, "Your creatures' Defense"), "+5")
	assert_eq(_row(rows, "Their Hold"), "up to %+d%%" % roundi(5.0 * float(AllyManager.rules()["defend"]["per_defense"]) * 100.0))
	var slow := 5.0 * float(AllyManager.rules()["slow_per_defense"])
	assert_eq(_row(rows, "Enemies they touch: slower"), "%+d%%" % roundi(slow * 100.0))
	assert_eq(_row(rows, "Touching defenders: slower"),
			"%+d%%" % roundi(slow * float(AllyManager.rules()["defender_slow_bonus"]) * 100.0))


func test_defense_slows_no_more_than_the_most() -> void:
	var most := float(JsonFile.load_field("res://data/balance.json", "enemy_behavior")["max_slow"])
	var rows := InfoCards.primary_totals("defense", _stats(0, 90))
	assert_eq(_row(rows, "Enemies they touch: slower"), "%+d%%" % roundi(most * 100.0))
	assert_eq(_row(rows, "Touching defenders: slower"), "%+d%%" % roundi(most * 100.0))


func test_defense_names_armorer_when_it_cuts_damage() -> void:
	var stats := _stats(0, 5)
	stats.add_modifier("skill_armorer", "damage_reduction", "flat", 0.1)
	var rows := InfoCards.primary_totals("defense", stats)
	assert_eq(_row(rows, "Armorer and the like"), "-10%")


func test_every_skill_level_says_what_it_does() -> void:
	for skill: Dictionary in SkillManager.all():
		for level in range(1, 4):
			assert_ne(SkillManager.level_text(skill, level), "", "%s level %d" % [skill["id"], level])
	assert_eq(SkillManager.level_text({}, 1), "", "a skill without level lines shows nothing")


func test_a_buildings_card_names_no_cost_requirements_or_built_state() -> void:
	for town: String in ["necropolis", "castle", "tower"]:
		for building: Dictionary in TownRules.buildings(town):
			var window: Control = autofree(InfoCards.building(town, building["id"]))
			for label: Label in window.find_children("*", "Label", true, false):
				assert_false(label.text.contains("Cost") or label.text.contains("Requires") or label.text.contains("Built."), "%s %s" % [town, building["id"]])


# Every label's text under a node, a line each.
func _texts(node: Node) -> String:
	var found := ""
	for label: Node in node.find_children("*", "Label", true, false):
		found += (label as Label).text + "\n"
	return found


func test_an_artifact_is_compared_with_the_one_worn_in_its_slot() -> void:
	var card := InfoCards.artifact_compared("necklace_of_dragonteeth",
			["celestial_necklace_of_bliss", "quiet_eye_of_the_dragon"])
	add_child_autofree(card)
	var text := _texts(card)
	assert_string_contains(text, "Celestial Necklace of Bliss")
	assert_string_contains(text, InfoCards.COMPARED)
	assert_eq(card.find_children("*", "HommWindow", true, false).size(), 2, "a window each")
	assert_false(text.contains("Quiet Eye of the Dragon"), "only what is worn in the same slot")
	var worn := InfoCards.artifact_compared("necklace_of_dragonteeth", ["necklace_of_dragonteeth"])
	add_child_autofree(worn)
	assert_false(_texts(worn).contains(InfoCards.COMPARED), "worn itself: its own card")
	var alone := InfoCards.artifact_compared("necklace_of_dragonteeth", [])
	add_child_autofree(alone)
	assert_false(_texts(alone).contains(InfoCards.COMPARED), "nothing worn there: its own card")
	# The worn cards are shared out into columns a moment later, while they still stand.
	await wait_process_frames(1)


func test_a_compared_card_may_go_before_its_columns_are_shared_out() -> void:
	var card := InfoCards.artifact_compared("necklace_of_dragonteeth", ["celestial_necklace_of_bliss"])
	add_child(card)
	card.free()
	await wait_process_frames(1)
	assert_false(is_instance_valid(card), "gone, with no error")


func test_a_buildings_own_description_stands_in_for_the_fixed_words() -> void:
	var entry := TownRules.building("castle", "marketplace")
	assert_true(InfoCards.building_notes("castle", "marketplace").has(MarketRules.DESCRIPTION))
	entry["description"] = "Trade {anything} here."
	var notes := InfoCards.building_notes("castle", "marketplace")
	var build: Control = autofree(preload("res://ui/build_window.gd").new("castle", "marketplace"))
	entry.erase("description")
	assert_eq(notes, ["Trade {anything} here."] as Array[String], "in place of the Marketplace's own sentence")
	assert_eq(build.description_text, "Trade {anything} here.")


func test_what_ultimate_adds_to_expert_is_marked_gold() -> void:
	var expert := "All your stacks: +4 Attack, +4 Defense and 40% faster for 10 seconds"
	var ultimate := "All your stacks: +4 Attack and your own Attack, +4 Defense and your own Defense, and 40% faster for 10 seconds"
	assert_eq(InfoCards.ultimate_marked(expert, ultimate),
			"All your stacks: +4 Attack {and your own Attack,} +4 Defense {and your own Defense,} and 40% faster for 10 seconds")
	assert_eq(InfoCards.ultimate_marked("Hits one", "Hits one, then pierces"), "Hits one, {then pierces}")
	assert_eq(InfoCards.ultimate_marked("Same words", "Same words"), "Same words", "nothing new: nothing gold")
	assert_eq(InfoCards.plain(InfoCards.ultimate_marked(expert, ultimate)), ultimate, "the words themselves unchanged")


func test_a_horde_names_its_creature_and_amount_in_the_build_window() -> void:
	var build: Control = autofree(preload("res://ui/build_window.gd").new("castle", "griffin_bastion"))
	var row: Array = AllyGrowth.building_rows("castle", "griffin_bastion")[0]
	assert_true(build.description_text.contains(row[0]) and build.description_text.contains("{%s}" % row[1]),
			"the Griffins and how many: %s" % build.description_text)


func test_line_breaks_in_a_spells_words_are_kept_and_never_gold() -> void:
	var marked := InfoCards.ultimate_marked("All your stacks:\n+3 Attack\nfor 6 seconds",
			"All your stacks:\n+3 Attack and your own Attack\nfor 6 seconds")
	assert_eq(marked, "All your stacks:\n+3 Attack {and your own Attack}\nfor 6 seconds")
	var over := InfoCards.ultimate_marked("One bolt:\n5 damage", "Two bolts\nfrom the sky:\n5 damage")
	assert_false("{\n" in over or "\n}" in over, over)
	assert_eq(InfoCards.ultimate_marked("One bolt\n\nIt burns", "One bolt\n\nIt burns\n\nTwice as long"),
			"One bolt\n\nIt burns\n\n{Twice as long}", "an empty line leaves no space before the next words")


func test_a_word_between_two_new_ones_is_gold_too() -> void:
	assert_eq(InfoCards.ultimate_marked("Healing: 1 Hit Point / second", "Healing: 1.25 Hit Points / second"),
			"Healing: {1.25 Hit Points} / second")
	assert_eq(InfoCards.ultimate_marked("Their Defense to that Attack", "Your Defense to your Attack"),
			"{Your} Defense to {your} Attack", "two old words between stay white")


func test_a_one_line_status_bar_joins_the_lines() -> void:
	var bar: StatusBar = add_child_autofree(StatusBar.new())
	bar.show_hint("One stack:\n+3 Attack,\nfor 6 seconds\nand more")
	assert_eq(bar.get_hint(), "One stack: +3 Attack, for 6 seconds; and more")


func test_a_spell_of_a_school_the_hero_knows_is_marked() -> void:
	var hero: Hero = add_child_autofree(preload("res://scenes/hero.tscn").instantiate())
	hero.setup(HeroData.find("orrin"))
	hero.set_process(false)
	assert_eq(LevelUpPool.school_mark("slow", hero), "", "no Earth Magic yet")
	hero.skills.acquire("earth_magic")
	assert_eq(LevelUpPool.school_mark("slow", hero), "skill/earth_magic")
	hero.skills.level_up("earth_magic")
	assert_eq(LevelUpPool.school_mark("slow", hero), "skill/earth_magic_advanced", "at the Hero's level of it")
	assert_eq(LevelUpPool.school_mark("cure", hero), "", "Water, which the Hero lacks")
	assert_eq(LevelUpPool.school_mark("slow", null), "")


func test_the_luck_card_names_what_enemies_take() -> void:
	var hero: Hero = add_child_autofree(preload("res://scenes/hero.tscn").instantiate())
	hero.setup(HeroData.find("orrin"))
	hero.set_process(false)
	EnemyAbilities.reset()
	assert_eq(EnemyAbilities.hero_luck_parts(), [])
	EnemyAbilities._living["lowers_luck"] = 1
	assert_eq(EnemyAbilities.hero_luck_parts(), [["Enemy Devils", EnemyAbilities.hero_luck()]])
	var card: HommWindow = autofree(InfoCards.morale_luck("luck", hero, null))
	var words: Array = card.find_children("*", "Label", true, false).map(func(label: Label) -> String: return label.text)
	EnemyAbilities.reset()
	assert_has(words, "Enemy Devils")
