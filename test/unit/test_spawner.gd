extends GutTest
## Which creatures the Spawner may send, and how often.

var spawner: Spawner


## Sends to one spot, needing no screen or Hero.
class OffScreen extends Spawner:
	func edge_position() -> Vector2:
		return Vector2.ZERO


## As if single_limit enemies were out.
class Crowded extends OffScreen:
	func crowded() -> bool:
		return true


func before_each() -> void:
	spawner = autofree(Spawner.new())
	spawner.setup(null, func(_stats: Dictionary, _at: Vector2) -> void: pass)
	spawner._rules = {"week_share": 0.7}


func test_nothing_comes_before_the_week_has_a_creature() -> void:
	assert_eq(spawner.pick("grass"), {})


func test_most_are_the_weeks_creature() -> void:
	spawner.week_creature = _creature("swordsman")
	assert_almost_eq(_share_of("swordsman"), 0.7, 0.02)


func test_the_rest_are_at_home_on_the_terrain_and_are_worth_no_more() -> void:
	spawner.week_creature = _creature("swordsman")
	var others := spawner.locals("grass")
	assert_has(_ids(others), "pikeman")
	assert_has(_ids(others), "centaur")
	assert_does_not_have(_ids(others), "gremlin")
	assert_does_not_have(_ids(others), "angel")
	assert_does_not_have(_ids(others), "swordsman")
	assert_has(_ids(spawner.locals("snow")), "gremlin")


func test_creatures_of_no_town_come_on_the_terrain_named_for_them() -> void:
	spawner._rules["terrain_creatures"] = {"sand": ["nomad", "mummy"]}
	spawner.week_creature = _creature("swordsman")
	spawner.week_value = float(_creature("nomad")["ai_value"])
	assert_has(_ids(spawner.locals("sand")), "nomad")
	assert_has(_ids(spawner.locals("sand")), "mummy")
	assert_does_not_have(_ids(spawner.locals("grass")), "nomad")
	spawner.week_creature = _creature("pikeman")
	spawner.week_value = 0.0
	assert_does_not_have(_ids(spawner.locals("sand")), "nomad", "no more than the Week may draw")


func test_the_rest_may_be_worth_as_much_as_the_week_could_have_drawn() -> void:
	spawner.week_creature = _creature("pikeman")
	assert_does_not_have(_ids(spawner.locals("grass")), "swordsman")
	spawner.week_value = float(_creature("swordsman")["ai_value"])
	assert_has(_ids(spawner.locals("grass")), "swordsman")
	assert_does_not_have(_ids(spawner.locals("grass")), "angel")


func test_the_weakest_of_the_terrain_stay_away_once_dearer_ones_come() -> void:
	var ids := func() -> Array: return spawner.locals("grass").map(func(c: Dictionary) -> String: return c["id"])
	spawner._rules["terrain_least"] = 0.1
	spawner.week_creature = _creature("gnoll")
	spawner.week_value = 0.0
	assert_has(ids.call(), "pixie", "all of them early on")
	spawner.week_creature = _creature("behemoth")
	spawner.week_value = 8000.0
	var late: Array = ids.call()
	assert_does_not_have(late, "pikeman")
	assert_does_not_have(late, "pixie")
	assert_has(late, "cavalier")
	spawner._rules["terrain_least"] = 0.0
	assert_has(ids.call(), "pikeman", "any without the rule")


func test_creatures_of_no_town_have_no_terrain() -> void:
	spawner.week_creature = _creature("troll")
	assert_has(_ids(spawner.locals("rough")), "goblin")
	assert_does_not_have(_ids(spawner.locals("rough")), "peasant")


func test_upgraded_creatures_stay_out_of_the_waves() -> void:
	spawner.week_creature = _creature("swordsman")
	assert_does_not_have(_ids(spawner.locals("grass")), "halberdier")


func test_the_weeks_creature_comes_alone_when_the_terrain_has_no_other() -> void:
	spawner.week_creature = _creature("gremlin")
	assert_eq(spawner.pick("snow")["id"], "gremlin")


func test_the_same_seed_picks_the_same_creatures() -> void:
	spawner.week_creature = _creature("lich")
	var runs: Array = []
	for run in 2:
		Rng.seed_run(99)
		runs.append(range(50).map(func(_i: int) -> String: return spawner.pick("dirt")["id"]))
	assert_eq(runs[0], runs[1])


func test_weeks_aim_at_a_rising_ai_value_without_repeating() -> void:
	var events := _events([50, 50, 300])
	assert_eq([1, 2, 3, 9].map(events.value_for), [50.0, 50.0, 300.0, 300.0])
	assert_eq(events.value_range(1), [0.0, 80.0], "the first Week has no lowest")
	assert_eq(events.value_range(2), [30.0, 80.0])
	var pool := events.candidates(2)
	assert_gt(pool.size(), 5)
	var seen: Dictionary = {}
	for i in pool.size():
		var creature := events._draw(2)
		assert_between(float(creature["ai_value"]), 30.0, 80.0)
		assert_false(creature["upgraded"])
		assert_false(seen.has(creature["id"]))
		seen[creature["id"]] = true
		events.choose(creature)


func test_a_creature_and_its_upgrade_share_one_week() -> void:
	var events := _events([50, 50, 300])
	assert_eq(events.plain_id(_creature("halberdier")), "pikeman")
	assert_eq(events.plain_id(_creature("pikeman")), "pikeman")
	assert_eq(events.plain_id(_creature("troll")), "troll", "of no Town")
	events._upgraded_from = 0.0
	var pool: Array = events.candidates(2)
	assert_true(pool.any(func(c: Dictionary) -> bool: return c["upgraded"]), "upgraded ones may come")
	var seen: Dictionary = {}
	var lines: Dictionary = {}
	for creature: Dictionary in pool:
		lines[events.plain_id(creature)] = true
	for i in lines.size():
		var creature := events._draw(2)
		assert_false(seen.has(events.plain_id(creature)), creature["id"])
		seen[events.plain_id(creature)] = true
		events.choose(creature)


func test_a_week_draws_creatures_of_any_level_near_its_aim() -> void:
	var events := _events([50, 350, 5000])
	var levels: Dictionary = {}
	for creature: Dictionary in events.candidates(2):
		levels[int(creature["level"])] = true
	assert_gt(levels.size(), 1, "an Air Elemental comes with the level 3s")
	assert_has(_ids(events.candidates(2)), "air_elemental")
	assert_has(_ids(events.candidates(2)), "hell_hound")


func test_past_the_lists_end_the_band_widens_and_has_no_top() -> void:
	var events := _events([50, 5000])
	events._rare = {}
	assert_eq(events.value_range(2), [3000.0, INF])
	assert_has(_ids(events.candidates(2)), "azure_dragon")
	assert_does_not_have(_ids(events.candidates(2)), "black_knight")
	assert_almost_eq(float(events.value_range(4)[0]), 750.0, 0.001, "half as low each Week past the end")
	assert_has(_ids(events.candidates(4)), "black_knight")


func test_upgraded_creatures_get_weeks_once_the_aim_is_high_enough() -> void:
	var events := _events([50, 5000, 7000])
	events._upgraded_from = 6000.0
	assert_does_not_have(_ids(events.candidates(2)), "archangel")
	assert_has(_ids(events.candidates(3)), "archangel")
	assert_has(_ids(events.candidates(3)), "angel")
	events._upgraded_from = 0.0
	assert_true(events.candidates(1).any(func(creature: Dictionary) -> bool: return creature["upgraded"]),
			"from the first Week")
	events._upgraded_from = -1.0
	assert_does_not_have(_ids(events.candidates(3)), "archangel", "never")


func test_a_week_with_no_creature_in_range_takes_the_nearest() -> void:
	var events := _events([50, 12000, 90000])
	events._band = [0.9, 1.1]
	assert_eq(events.candidates(2).size(), 1)
	assert_eq(int(events.candidates(2)[0]["level"]), 7)


func test_harder_difficulties_move_through_week_values_faster() -> void:
	var events := _events([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12])
	assert_eq([1, 5, 8, 12, 20].map(events.value_for), [1.0, 5.0, 8.0, 12.0, 12.0])
	events._pace = 1.6
	assert_eq([1, 2, 5, 8].map(events.value_for), [1.0, 2.0, 7.0, 12.0])


func test_a_difficultys_week_may_have_an_aim_of_its_own() -> void:
	var events := _events([50, 100, 5000])
	events._aims = {"2": 1000, "5": 2000}
	assert_eq([1, 2, 3, 5].map(events.value_for), [50.0, 1000.0, 5000.0, 2000.0])
	assert_eq(events.value_range(2), [600.0, 1600.0])
	assert_eq(events.value_range(5), [1200.0, 3200.0], "with a top past the list's end too")
	assert_eq(events.value_range(3), [3000.0, INF], "the other Weeks as before")


func test_an_upgraded_week_gives_the_plain_forms_experience() -> void:
	var events: WeekMonthEvents = autofree(WeekMonthEvents.new())
	var plain: Dictionary = _creature("skeleton")
	var upgraded := events.upgraded_week(plain)
	assert_true(upgraded["upgraded"])
	assert_eq(upgraded["ai_value"], plain["ai_value"])
	assert_eq(EnemyFactory.create(upgraded)["xp"], EnemyFactory.create(plain)["xp"])
	assert_ne(events.upgrade_of(plain)["ai_value"], plain["ai_value"])


func test_overtime_brings_more_and_more_after_its_month() -> void:
	spawner._rules = {"interval": 2.0, "max_alive": 300, "overtime": {"after_month": 4,
			"interval_mult_per_week": 0.5, "min_interval": 0.4, "count_per_week": 1.0,
			"max_alive_per_week": 50, "max_alive_cap": 400}}
	var week := Calendar.week
	Calendar.week = 16
	assert_eq([spawner.overtime_weeks(), spawner.interval(), spawner.max_alive()], [0, 2.0, 300],
			"nothing changes up to the end of Month 4")
	Calendar.week = 17
	assert_eq([spawner.overtime_weeks(), spawner.interval(), spawner.max_alive()], [1, 1.0, 350])
	Calendar.week = 20
	assert_eq([spawner.interval(), spawner.max_alive()], [0.4, 400], "down to the shortest gap, up to the cap")
	Calendar.week = week


func test_the_wave_budget_follows_the_weeks_and_the_difficultys_pace() -> void:
	spawner._rules = {"wave_budget": [30, 50, 150], "wave_budget_after": 0.1, "week_pace": {"hard": 2.0}}
	assert_eq([1, 2, 3].map(spawner.wave_budget), [30.0, 50.0, 150.0])
	assert_almost_eq(spawner.wave_budget(5), 180.0, 0.001, "two Weeks past the list")
	Settings.difficulty = "hard"
	assert_eq(spawner.wave_budget(2), 150.0)
	Settings.difficulty = "normal"


func test_a_wave_buys_creatures_by_ai_value() -> void:
	var sent: Array = []
	var waves: Spawner = autofree(OffScreen.new())
	waves.setup(null, func(stats: Dictionary, _at: Vector2) -> void: sent.append(stats["id"]))
	waves._rules = {"week_share": 1.0, "max_alive": 300}
	# 300 a wave: six Imps (50 each) every wave, a Behemoth (3162) every 11th.
	waves.week_creature = _creature("imp")
	waves._buy(300.0, "")
	assert_eq(sent, ["imp", "imp", "imp", "imp", "imp", "imp"])
	sent.clear()
	waves._owed = 0.0
	waves.week_creature = _creature("behemoth")
	for i in 22:
		waves._buy(300.0, "")
	assert_eq(sent.size(), 3, "one at once on credit, then one each 3162 of budget")


func test_stacks_only_come_above_normal_and_from_their_week() -> void:
	spawner._rules = {"stacks": {"from_week": {"red": 4}, "chance": {"hard": {"blue": 0.5, "red": 0.5}}}}
	spawner.week_creature = _creature("swordsman")
	var week := Calendar.week
	Calendar.week = 2
	assert_eq(_stack_tiers(), ["", ""], "none on Normal")
	Settings.difficulty = "hard"
	assert_eq(_stack_tiers(), ["", "blue"], "no red before its Week")
	Calendar.week = 4
	assert_eq(_stack_tiers(), ["red", "blue"])
	Settings.difficulty = "normal"
	Calendar.week = week


func test_red_stacks_grow_with_the_weeks_and_the_difficulty() -> void:
	spawner._rules = {"stacks": {"from_week": {"red": 4},
			"red_count": {"start": {"hard": 10, "impossible": 20}, "per_week": 2.0, "per_plus": 0.5}}}
	var limits: Array = EnemyFactory.stack_rules()["red"]["count"]
	var week := Calendar.week
	Settings.difficulty = "hard"
	Calendar.week = 4
	assert_eq(spawner.stack_count("blue"), int(EnemyFactory.stack_rules()["blue"]["count"][0]))
	assert_eq(spawner.stack_count("red"), 10)
	Calendar.week = 6
	assert_eq(spawner.stack_count("red"), 40, "doubling each Week")
	Calendar.week = 20
	assert_eq(spawner.stack_count("red"), int(limits[1]), "up to the largest")
	Calendar.week = 4
	Settings.difficulty = "impossible"
	assert_eq(spawner.stack_count("red"), 20)
	Settings.difficulty = "normal"
	Calendar.week = week


func test_past_the_single_limit_every_buy_is_a_stack_where_the_week_allows() -> void:
	var crowd: Spawner = autofree(Crowded.new())
	crowd.setup(null, func(_stats: Dictionary, _at: Vector2) -> void: pass)
	crowd._rules = {"crowded_red": 0.5, "stacks": {"from_week": {"blue": 2, "red": 4}}}
	var week := Calendar.week
	var seen := {}
	Calendar.week = 1
	for i in 50:
		seen[crowd.stack_tier()] = true
	assert_eq(seen.keys(), [""], "none before stacks' Weeks, even on Normal")
	seen.clear()
	Calendar.week = 2
	for i in 50:
		seen[crowd.stack_tier()] = true
	assert_eq(seen.keys(), ["blue"], "on Normal too, blue before red's Week")
	seen.clear()
	Calendar.week = 4
	for i in 200:
		seen[crowd.stack_tier()] = true
	assert_true(seen.has("red") and seen.has("blue") and not seen.has(""), str(seen))
	Calendar.week = week


func test_only_the_waves_creatures_count_towards_the_single_limit() -> void:
	spawner._rules = {"single_limit": 3}
	var raw: Dictionary = _creature("skeleton")
	var others := SpatialGrid.count()
	for i in 5:
		_put_out(EnemyFactory.create(raw))
	assert_eq(SpatialGrid.count(), others + 5)
	assert_false(spawner.crowded(), "a castle's garrison is no crowd")
	for i in 3:
		assert_false(spawner.crowded(), "%d of the waves' creatures" % i)
		var stats := EnemyFactory.create(raw)
		EnemyFactory.join_crowd(stats)
		_put_out(stats)
	assert_true(spawner.crowded())


# A creature on the field, standing still, until the test ends.
func _put_out(stats: Dictionary) -> void:
	var enemy: Creature = add_child_autofree(preload("res://scenes/creature.tscn").instantiate())
	enemy.launch(stats, null, null)
	enemy.set_process(false)


func test_level_7_creatures_never_come_alone() -> void:
	var waves: Spawner = autofree(OffScreen.new())
	var levels: Array[int] = []
	waves.setup(null, func(stats: Dictionary, _at: Vector2) -> void: levels.append(int(stats["level"])))
	waves._rules["top_level_run"] = 3
	waves.week_creature = _creature("behemoth")
	waves.week_value = 8000.0
	var week := Calendar.week
	Calendar.week = 11
	for difficulty: String in ["normal", "impossible"]:
		Settings.difficulty = difficulty
		for terrain: String in ["grass", "sand", "lava"]:
			levels.clear()
			waves._buy(1000000.0, terrain)
			assert_gt(levels.size(), 20)
			assert_true(levels.has(7))
			var run := 0
			var longest := 0
			for level in levels:
				run = run + 1 if level >= 7 else 0
				longest = maxi(longest, run)
			assert_lte(longest, 3, "%s, %s" % [difficulty, terrain])
	Settings.difficulty = "normal"
	Calendar.week = week


func test_red_stacks_pass_a_throng_only_on_impossible_plus() -> void:
	spawner._rules = {"stacks": {"from_week": {"red": 1},
			"red_count": {"start": {"impossible": 5000}, "most_by_plus": [[0, 100], [4, 250], [12, 1000]]}}}
	var week := Calendar.week
	var plus := Settings.impossible_plus
	var won := SaveData.won_on("impossible")
	var was_plus: Dictionary = SaveData._plus_won.duplicate()
	SaveData._plus_won = {}
	SaveData.add_difficulty_won("impossible")
	Settings.difficulty = "impossible"
	Calendar.week = 1
	Settings.impossible_plus = 0
	assert_eq(spawner.stack_count("red"), 100, "a Throng at most on Impossible")
	Settings.impossible_plus = 4
	assert_eq(spawner.stack_count("red"), 250, "a Swarm on Impossible+4")
	SaveData.add_plus_won("test_hero", 20)
	Settings.impossible_plus = 12
	assert_eq(spawner.stack_count("red"), 1000, "a Legion further up")
	Settings.impossible_plus = plus
	Settings.difficulty = "normal"
	SaveData._plus_won = was_plus
	if not won:
		SaveData._difficulties_won.erase("impossible")
	Calendar.week = week


func test_experience_falls_as_heads_rise_above_normals() -> void:
	spawner._rules = {"xp_heads_power": 1.0, "pandora": {"per_wave": 40}}
	var week := Calendar.week
	Calendar.week = 1
	assert_eq(spawner.xp_factor(), 1.0, "Normal")
	assert_eq(spawner.horde_size(), 40, "Pandora's horde as written on Normal")
	Settings.difficulty = "easy"
	assert_eq(spawner.xp_factor(), 1.0, "Easy keeps its own")
	Settings.difficulty = "impossible"
	var heads := Settings.heads(1)
	assert_almost_eq(spawner.xp_factor(), Settings.heads(1, "normal") / heads, 0.0001)
	assert_gt(spawner.horde_size(), 40, "the horde scales with the difficulty's heads")
	Calendar.week = 9
	assert_gt(Settings.heads(9), heads, "more heads each Week above Normal")
	assert_eq(Settings.heads(9, "normal"), Settings.heads(1, "normal"), "Normal's stay flat")
	Settings.difficulty = "normal"
	Calendar.week = week


func test_a_stack_is_made_of_far_weaker_creatures_and_costs_them_all() -> void:
	var sent: Array = []
	var waves: Spawner = autofree(OffScreen.new())
	waves.setup(null, func(stats: Dictionary, _at: Vector2) -> void: sent.append(stats))
	waves._rules = {"week_share": 1.0, "max_alive": 300,
			"stacks": {"max_worth": {"blue": 2.5, "red": 8}, "chance": {"hard": {"blue": 1.0}}}}
	waves.week_creature = _creature("swordsman")
	# Five of them may be worth 2.5 Swordsmen (445 each): 222 apiece at most.
	var weaker := _ids(waves.stack_creatures("blue", 5))
	assert_has(weaker, "pikeman")
	assert_has(weaker, "halberdier", "upgraded ones too")
	assert_has(weaker, "gremlin", "of any Town")
	assert_does_not_have(weaker, "griffin", "five Griffins are worth more")
	Settings.difficulty = "hard"
	waves._buy(1.0, "")
	Settings.difficulty = "normal"
	assert_eq(sent.size(), 1)
	assert_eq(sent[0]["elite"], "several")
	assert_has(weaker, sent[0]["id"])
	assert_almost_eq(waves._owed, 1.0 - EnemyFactory.stack_cost(_creature(sent[0]["id"]), 5), 0.001)


func test_a_red_stack_too_dear_for_the_week_comes_smaller() -> void:
	var sent: Array = []
	var waves: Spawner = autofree(OffScreen.new())
	waves.setup(null, func(stats: Dictionary, _at: Vector2) -> void: sent.append(stats))
	# 100 of anything is worth more than 8 Pikemen (640); 42 Peasants (15 each) are not.
	waves._rules = {"week_share": 1.0, "max_alive": 300, "stacks": {"max_worth": {"red": 8},
			"red_count": {"start": {"hard": 100}}, "chance": {"hard": {"red": 1.0}}}}
	waves.week_creature = _creature("pikeman")
	Settings.difficulty = "hard"
	waves._buy(1.0, "")
	Settings.difficulty = "normal"
	assert_eq(sent.size(), 1)
	assert_eq(sent[0]["id"], "peasant")
	assert_eq(sent[0]["stack"], 42)
	assert_eq(sent[0]["elite"], "lots")


func test_late_bosses_come_upgraded() -> void:
	var events: WeekMonthEvents = autofree(WeekMonthEvents.new())
	var sent: Array = []
	var off_screen: Spawner = autofree(OffScreen.new())
	var escorts: Array = []
	events.setup(off_screen, func(stats: Dictionary, _at: Vector2) -> void:
		if stats.get("elite", "") == "boss":
			sent.append(stats["id"])
		elif stats.get("stack_tier", "") == "red":
			escorts.append(stats["id"]))
	off_screen.week_creature = _creature("pikeman")
	events._upgraded_bosses_from = 3
	var month := Calendar.month
	Calendar.month = 2
	events._send_boss()
	Calendar.month = 3
	events._send_boss()
	Calendar.month = month
	assert_eq(sent.size(), 2)
	assert_false(_creature(sent[0])["upgraded"], "Month 2's boss is the plain one")
	assert_true(_creature(sent[1])["upgraded"], "Month 3's boss is upgraded")
	assert_eq(escorts.size(), WeekMonthEvents.escort_count(2) + WeekMonthEvents.escort_count(3),
			"from Month 2 each comes with its escort of red stacks")


func test_the_weeks_mini_boss_is_its_upgrade() -> void:
	var events: WeekMonthEvents = autofree(WeekMonthEvents.new())
	assert_eq(events.upgrade_of(_creature("pikeman"))["id"], "halberdier")
	assert_eq(events.upgrade_of(_creature("troll"))["id"], "troll")


func test_creatures_stand_on_their_towns_terrain() -> void:
	assert_eq(ContentFilter.native_terrain(_creature("pikeman")), "grass")
	assert_eq(ContentFilter.native_terrain(_creature("imp")), "lava")
	assert_eq(ContentFilter.native_terrain(_creature("peasant")), "")


# Week rules with a band of 0.6 to 1.6 that halves its low end past the list.
func _events(values: Array) -> WeekMonthEvents:
	var events: WeekMonthEvents = autofree(WeekMonthEvents.new())
	events._spawner = spawner
	events._values = values
	events._band = [0.6, 1.6]
	events._band_widen = 0.5
	return events


# The tiers of stack that came in 200 rolls: ["red" or "", "blue" or ""].
func _stack_tiers() -> Array:
	var seen: Dictionary = {}
	for i in 200:
		seen[spawner.stack_tier()] = true
	return ["red" if seen.has("red") else "", "blue" if seen.has("blue") else ""]


# A creature's entry, {} for none.
func _creature(id: String) -> Dictionary:
	for creature: Dictionary in ContentFilter.all_creatures():
		if creature["id"] == id:
			return creature
	return {}


# How often the spawner picks that creature on grass, over 5000 picks.
func _share_of(id: String) -> float:
	Rng.seed_run(7)
	var hits := 0
	for i in 5000:
		if spawner.pick("grass")["id"] == id:
			hits += 1
	return hits / 5000.0


# The creatures' ids.
func _ids(creatures: Array) -> Array:
	return creatures.map(func(c: Dictionary) -> String: return c["id"])


func test_the_rare_dragons_never_come_in_the_first_month_and_seldom_after() -> void:
	var events: WeekMonthEvents = autofree(WeekMonthEvents.new())
	events._spawner = spawner
	events._rare = {"ids": ["faerie_dragon", "rust_dragon", "azure_dragon"], "weight": 0.25, "from_month": 2}
	var month := Calendar.month
	var level_7: Array = ContentFilter.all_creatures().filter(func(creature: Dictionary) -> bool:
		return int(creature["level"]) == 7 and not creature["upgraded"])
	Calendar.month = 1
	for creature: Dictionary in events.allowed(level_7):
		assert_false(creature["id"] in events._rare["ids"], creature["id"])
	Calendar.month = 2
	var allowed := events.allowed(level_7)
	assert_eq(allowed.size(), level_7.size())
	Rng.seed_run(3)
	var rare := 0
	for i in 4000:
		if events.draw_from(allowed)["id"] in events._rare["ids"]:
			rare += 1
	var rare_count := level_7.filter(func(creature: Dictionary) -> bool:
		return creature["id"] in events._rare["ids"]).size()
	var expected := 4000.0 * rare_count * 0.25 / (level_7.size() - rare_count + rare_count * 0.25)
	assert_almost_eq(float(rare), expected, expected * 0.25)
	Calendar.month = month


func test_a_difficulty_may_have_its_own_worth_for_blue_stacks() -> void:
	var creature := spawner.week_creature
	spawner.week_creature = {"id": "any", "ai_value": 100}
	spawner._rules = {"stacks": {"max_worth": {"blue": 2.5, "red": 8}, "blue_growth": {"impossible": {"max_worth": 5}}}}
	Settings.difficulty = "impossible"
	assert_eq(spawner._stack_worth("blue"), 500.0)
	assert_eq(spawner._stack_worth("red"), 800.0)
	Settings.difficulty = "hard"
	assert_eq(spawner._stack_worth("blue"), 250.0, "the common one where none is named")
	Settings.difficulty = "normal"
	spawner.week_creature = creature


func test_blue_stacks_come_more_often_as_the_weeks_go_by() -> void:
	spawner._rules = {"stacks": {"from_week": {"blue": 2}, "chance": {"hard": {"blue": 0.1}, "impossible": {"blue": 0.1}},
			"blue_growth": {"impossible": {"per_week": 0.1, "most": 0.35}}}}
	var week := Calendar.week
	Settings.difficulty = "impossible"
	for pair: Array in [[2, 0.1], [3, 0.2], [4, 0.3], [9, 0.35]]:
		Calendar.week = pair[0]
		assert_almost_eq(spawner.blue_chance(), float(pair[1]), 0.0001, "Week %d" % pair[0])
	Settings.difficulty = "hard"
	assert_almost_eq(spawner.blue_chance(), 0.1, 0.0001, "the same every Week where none grows")
	Settings.difficulty = "normal"
	assert_eq(spawner.blue_chance(), 0.0)
	Calendar.week = week


func test_red_stacks_may_grow_with_the_weeks_too() -> void:
	spawner._rules = {"stacks": {"from_week": {"red": 4}, "chance": {"impossible": {"red": 0.04}, "hard": {"red": 0.02}},
			"red_growth": {"impossible": {"per_week": 0.01, "most": 0.06}}}}
	var week := Calendar.week
	Settings.difficulty = "impossible"
	for pair: Array in [[4, 0.04], [5, 0.05], [6, 0.06], [12, 0.06]]:
		Calendar.week = pair[0]
		assert_almost_eq(spawner.red_chance(), float(pair[1]), 0.0001, "Week %d" % pair[0])
	Settings.difficulty = "hard"
	assert_almost_eq(spawner.red_chance(), 0.02, 0.0001, "the same every Week where none grows")
	Settings.difficulty = "normal"
	Calendar.week = week


func test_a_difficulty_may_crowd_sooner_with_more_red() -> void:
	spawner._rules = {"single_limit": 350, "crowded_red": 0.35, "crowded": {"impossible": {"single_limit": 200, "red": 0.55}}}
	Settings.difficulty = "impossible"
	assert_eq(int(spawner._crowded_rule("single_limit", "single_limit")), 200)
	assert_almost_eq(float(spawner._crowded_rule("red", "crowded_red")), 0.55, 0.0001)
	Settings.difficulty = "hard"
	assert_eq(int(spawner._crowded_rule("single_limit", "single_limit")), 350, "the common one where none is named")
	assert_almost_eq(float(spawner._crowded_rule("red", "crowded_red")), 0.35, 0.0001)
	Settings.difficulty = "normal"


func test_blue_stacks_may_take_only_dear_enough_creatures() -> void:
	var creature := spawner.week_creature
	spawner.week_creature = {"id": "any", "ai_value": 100}
	spawner._rules = {"stacks": {"max_worth": {"blue": 6}, "blue_growth": {"impossible": {"max_worth": 6, "least_worth": 0.6}}}}
	var cheap := {"id": "cheap", "ai_value": 20}
	var dear := {"id": "dear", "ai_value": 100}
	Settings.difficulty = "impossible"
	assert_eq(spawner._dear_enough([cheap, dear], "blue", 5), [dear], "5 x 100 = 500 is at least 0.6 of 600")
	assert_eq(spawner._dear_enough([cheap], "blue", 5), [cheap], "all where none is dear enough")
	assert_eq(spawner._dear_enough([cheap, dear], "red", 5), [cheap, dear], "red stacks pick as before")
	Settings.difficulty = "hard"
	assert_eq(spawner._dear_enough([cheap, dear], "blue", 5), [cheap, dear], "any where none is named")
	Settings.difficulty = "normal"
	spawner.week_creature = creature
