extends GutTest
## The Tavern's victory goals (TavernGoals, data/tavern.json) and following one
## through a run (VictoryGoal).

var _difficulty := ""


func before_each() -> void:
	_difficulty = Settings.difficulty


func after_each() -> void:
	Settings.difficulty = _difficulty


func _follow(goal: Dictionary, laid := 99) -> VictoryGoal:
	var followed := VictoryGoal.new()
	followed.setup(goal.merged({"mode": TavernGoals.ALSO}), laid)
	return followed


func test_a_goal_asks_for_what_the_difficulty_does() -> void:
	Settings.difficulty = "normal"
	var normal := TavernGoals.find("defeat_creatures")
	Settings.difficulty = "impossible"
	var impossible := TavernGoals.find("defeat_creatures")
	assert_eq(int(normal["count"]), int(normal["counts"]["normal"]))
	assert_eq(int(impossible["count"]), int(impossible["counts"]["impossible"]))
	assert_string_contains(TavernGoals.text(impossible), str(int(impossible["count"])))


func test_the_minutes_follow_the_days_length() -> void:
	var month: float = JsonFile.load_field("res://data/balance.json", "calendar")["month_seconds"]
	assert_eq(TavernGoals.minutes(3 * TavernGoals.days_per_month()), roundi(3.0 * month / 60.0))
	var usual := "About %d minutes" % TavernGoals.minutes(TavernGoals.victory_days())
	assert_eq(TavernGoals.length_text({}), usual)
	assert_eq(TavernGoals.length_text({"mode": TavernGoals.ALSO}), usual)
	assert_eq(TavernGoals.length_text({"mode": TavernGoals.INSTEAD}), "Up to a" + usual.substr(1), "it may be met sooner")


func test_no_difficulty_asks_for_less_than_an_easier_one() -> void:
	for goal: Dictionary in TavernGoals.all():
		var last := 0
		for id: String in Settings.difficulty_ids():
			var count := int(goal.get("counts", {}).get(id, goal["count"]))
			assert_gte(count, last, "%s on %s" % [goal["id"], id])
			last = count


func test_a_count_of_one_has_its_own_words() -> void:
	Settings.difficulty = "normal"
	assert_eq(TavernGoals.text(TavernGoals.find("clear_bank")), "Defeat a creature bank's guards")
	Settings.difficulty = "impossible"
	assert_eq(TavernGoals.text(TavernGoals.find("clear_bank")), "Defeat the guards of 3 creature banks")


func test_a_goal_is_offered_only_on_its_difficulties() -> void:
	var utopia := TavernGoals.find("clear_utopia")
	Settings.difficulty = "impossible"
	assert_true(TavernGoals.is_offered(utopia))
	Settings.difficulty = "normal"
	assert_false(TavernGoals.is_offered(utopia))
	for i in 30:
		assert_false("clear_utopia" in TavernGoals.draw([]), "never drawn on Normal")


func test_an_offer_the_difficulty_lacks_makes_way_for_another() -> void:
	var kept := SaveData.tavern_offers()
	Settings.difficulty = "normal"
	SaveData.set_tavern_offers(["clear_utopia", "hero_level", "find_grail"])
	var offers := TavernGoals.offers()
	assert_eq(offers.size(), 3)
	assert_eq(offers.slice(0, 2), ["hero_level", "find_grail"])
	assert_false("clear_utopia" in offers)
	SaveData.set_tavern_offers(kept)


func test_no_grail_goal_is_offered_with_the_hunt_off() -> void:
	var was := Settings.grail_hunt
	Settings.grail_hunt = false
	assert_false(TavernGoals.is_offered(TavernGoals.find("find_grail")))
	assert_false(TavernGoals.is_offered(TavernGoals.find("solve_puzzle")))
	assert_true(TavernGoals.is_offered(TavernGoals.find("hero_level")))
	Settings.grail_hunt = was


func test_high_scores_name_a_missed_goal_on_a_defeat_only() -> void:
	var scores := preload("res://ui/high_scores.gd")
	var entry := {"victory": true, "goal": "Slayer", "review": {"goal": {"met": false}}}
	assert_eq(scores._result(entry), "Victory")
	entry["review"]["goal"]["met"] = true
	assert_eq(scores._result(entry), "Victory: Slayer")
	assert_eq(scores._result({"victory": false, "goal": "Slayer", "review": {"goal": {"met": false}}}), "Defeat: Slayer")


func test_a_chosen_goal_waits_for_a_difficulty_that_has_it() -> void:
	var kept := SaveData.tavern_goal()
	Settings.difficulty = "impossible"
	SaveData.set_tavern_goal("clear_utopia", TavernGoals.INSTEAD)
	assert_eq(TavernGoals.chosen().get("id", ""), "clear_utopia")
	Settings.difficulty = "normal"
	assert_eq(TavernGoals.chosen(), {}, "no Dragon Utopia is laid on Normal")
	Settings.difficulty = "impossible"
	assert_eq(TavernGoals.chosen().get("id", ""), "clear_utopia", "still chosen")
	SaveData.set_tavern_goal(kept.get("goal", ""), kept.get("mode", TavernGoals.ALSO))


func test_the_prison_goal_needs_a_locked_hero_of_the_town() -> void:
	var prison := TavernGoals.find("free_prison")
	var kept := [SaveData.tavern_goal(), SaveData.tavern_offers(), SaveData._heroes_freed.duplicate()]
	assert_false(HeroData.locked_of_town("castle").is_empty(), "Castle has a Hero to free at first")
	assert_true(TavernGoals.is_offered(prison, "castle"))
	for hero: Dictionary in HeroData.locked_of_town("castle"):
		SaveData._heroes_freed.append(hero["id"])
	assert_true(HeroData.locked_of_town("castle").is_empty())
	assert_false(TavernGoals.is_offered(prison, "castle"), "no Prison is laid with all of them free")
	assert_true(TavernGoals.is_offered(prison), "nor ruled out for an unknown Town")
	for i in 30:
		assert_false("free_prison" in TavernGoals.draw([], "castle"), "never drawn for it")
	SaveData.set_tavern_offers(["free_prison", "hero_level", "defeat_creatures"])
	SaveData.set_tavern_goal("free_prison", TavernGoals.ALSO)
	assert_eq(TavernGoals.chosen("castle"), {}, "one chosen for another Town isn't played")
	TavernGoals.finish_run(true)
	assert_eq(TavernGoals.chosen().get("id", ""), "free_prison", "and dropped by a run, it stays chosen")
	var offers := TavernGoals.offers("castle")
	assert_eq(offers.size(), 3)
	assert_eq(offers.slice(0, 2), ["hero_level", "defeat_creatures"], "another takes its place")
	TavernGoals.finish_run()
	assert_eq(TavernGoals.chosen(), {}, "a goal played is used up")
	SaveData._heroes_freed = kept[2]
	SaveData.set_tavern_goal(kept[0].get("goal", ""), kept[0].get("mode", TavernGoals.ALSO))
	SaveData.set_tavern_offers(kept[1])


func test_the_utopias_difficulties_are_those_it_is_laid_on() -> void:
	for place: Dictionary in JsonFile.load_field("res://data/map_objects.json", "objects"):
		if place["id"] == "dragon_utopia":
			assert_eq(TavernGoals.find("clear_utopia")["difficulties"], place["difficulties"])


func test_places_meet_their_goals() -> void:
	for pair: Array in [["flag_mines", "mines"], ["solve_puzzle", "obelisks"], ["dig_treasures", "treasures"],
			["clear_bank", "banks"], ["clear_utopia", "banks"]]:
		var followed := _follow(TavernGoals.find(pair[0]))
		followed.check({pair[1]: followed.count() - 1})
		assert_false(followed.is_met, "%s one short" % pair[0])
		followed.check({pair[1]: followed.count()})
		assert_true(followed.is_met, "%s met" % pair[0])


func test_a_goal_is_dropped_when_the_map_holds_too_few() -> void:
	var mines := TavernGoals.find("flag_mines")
	assert_false(_follow(mines, int(mines["count"]) - 1).is_active())
	assert_true(_follow(mines, int(mines["count"])).is_active())


func test_goals_pay_from_1_05_to_1_2() -> void:
	for goal: Dictionary in TavernGoals.all():
		assert_between(float(goal["reward_mult"]), 1.05, 1.2, goal["id"])
