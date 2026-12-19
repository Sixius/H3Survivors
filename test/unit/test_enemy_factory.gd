extends GutTest
## EnemyFactory: an enemy's stats from its creature and the rules: stacks, bosses, difficulty and the level curve.

const RAW := {"id": "made_up", "level": 3, "hp": 20, "speed": 6, "dmg_min": 2, "dmg_max": 4, "def": 7,
		"ai_value": 400, "flags": ["flying"]}

var rules: Dictionary


func before_all() -> void:
	rules = JsonFile.load_field("res://data/balance.json", "enemies")


func after_each() -> void:
	Settings.difficulty = "normal"


func test_stats_follow_the_rules() -> void:
	var stats := EnemyFactory.create(RAW)
	assert_eq(stats["id"], "made_up")
	assert_almost_eq(stats["hit_points"], 20.0 * rules["hp_scale"], 0.001)
	assert_almost_eq(stats["damage"], 3.0 * rules["damage_scale"], 0.001)
	assert_eq(stats["defense"], 7)
	assert_eq(stats["xp"], maxi(roundi(400 * rules["xp_scale"] * EnemyFactory.xp_level_mult(rules, 3)), 1))
	assert_eq(stats["speed"], EnemyFactory.curve(rules["speed_curve"], 6))
	assert_eq(stats["radius"], rules["radius_base"] + rules["radius_per_level"] * 3)
	assert_eq(stats["flags"], ["flying"])
	assert_false(stats.has("elite"))


const WEEKS := {"id": "weeks", "level": 6, "hp": 100, "speed": 7, "dmg_min": 20, "dmg_max": 40, "def": 12,
		"ai_value": 2000, "flags": []}


func test_a_stack_has_the_hit_points_and_experience_of_all_its_creatures() -> void:
	var plain := EnemyFactory.create(RAW)
	var blue := EnemyFactory.create_stack(RAW, "blue", 5, WEEKS)
	assert_almost_eq(float(blue["hit_points"]), plain["hit_points"] * 5.0, 0.001)
	assert_eq(blue["xp"], plain["xp"] * 5)
	assert_eq(blue["stack"], 5)
	assert_eq(blue["elite"], "several")
	assert_false(blue.has("boss"), "a stack is no boss")
	assert_eq(EnemyFactory.stack_cost(RAW, 5), 2000.0)
	assert_eq(EnemyFactory.create_stack(RAW, "nonsense", 5, WEEKS), {})


func test_a_stack_hits_by_the_weeks_creature_not_its_own() -> void:
	var week_hit: float = EnemyFactory.create(WEEKS)["damage"]
	var stacks: Dictionary = rules["stacks"]
	var blue := EnemyFactory.create_stack(RAW, "blue", 5, WEEKS)
	assert_almost_eq(float(blue["damage"]), week_hit * stacks["blue"]["damage"][0], 0.001, "a little harder")
	var least: int = stacks["red"]["count"][0]
	var most: int = stacks["red"]["count"][1]
	var small := EnemyFactory.create_stack(RAW, "red", least, WEEKS)
	var large := EnemyFactory.create_stack(RAW, "red", most, WEEKS)
	assert_almost_eq(float(small["damage"]), week_hit * stacks["red"]["damage"][0], 0.001, "much harder")
	assert_almost_eq(float(large["damage"]), week_hit * stacks["red"]["damage"][1], 0.001, "more for a larger stack")
	assert_gt(float(large["scale"]), float(small["scale"]))
	assert_almost_eq(float(large["min_damage"]) / large["damage"], float(small["min_damage"]) / small["damage"], 0.001)
	# A stack of the strong in a Week of the weak keeps its own hit.
	var strong := EnemyFactory.create_stack(WEEKS, "blue", 5, RAW)
	assert_eq(strong["damage"], EnemyFactory.create(WEEKS)["damage"])


func test_stacks_are_named_by_size_as_in_homm3() -> void:
	assert_eq([1, 4, 5, 9, 10, 19, 20, 49, 50, 99, 100, 249, 250, 500, 1000].map(EnemyFactory.stack_size),
			["few", "few", "several", "several", "pack", "pack", "lots", "lots", "horde", "horde", "throng",
			"throng", "swarm", "zounds", "legion"])


func test_difficulty_leaves_creature_stats_alone() -> void:
	var normal := EnemyFactory.create(RAW)
	Settings.difficulty = "impossible"
	assert_eq(EnemyFactory.create(RAW), normal)


func test_a_boss_is_tougher_larger_and_marked() -> void:
	var plain := EnemyFactory.create(RAW)
	var boss := EnemyFactory.create(RAW, "boss")
	var bonus: Dictionary = rules["boss"]
	assert_almost_eq(boss["hit_points"], plain["hit_points"] * bonus["hp"], 0.001)
	assert_almost_eq(boss["damage"], plain["damage"] * bonus["damage"], 0.001)
	assert_almost_eq(boss["radius"], plain["radius"] * bonus["scale"], 0.001)
	assert_eq(boss["xp"], plain["xp"] * int(bonus["xp"]))
	assert_eq(boss["elite"], "boss")


func test_the_curve_is_straight_between_points_and_flat_beyond() -> void:
	var points := [[2, 10], [4, 30]]
	assert_eq(EnemyFactory.curve(points, 0), 10.0)
	assert_eq(EnemyFactory.curve(points, 3), 20.0)
	assert_eq(EnemyFactory.curve(points, 9), 30.0)


func test_higher_levels_shoot_farther_and_faster_and_resist_slowing() -> void:
	for key: String in ["shoot_distance", "shot_speed", "slow_resist"]:
		for level in range(2, 8):
			assert_gt(CreatureBehavior.by_level(key, level), CreatureBehavior.by_level(key, level - 1), key)
	for key: String in ["shoot_range", "shot_speed"]:
		for level in range(2, 8):
			assert_gt(AllyManager.by_level(key, level), AllyManager.by_level(key, level - 1), key)
	var creature: Creature = autofree(Creature.new())
	creature.level = 1
	assert_almost_eq(creature.resisted(0.1), 0.1, 0.001)
	creature.level = 7
	assert_almost_eq(creature.resisted(0.1), 0.55, 0.001)
	assert_eq(creature.resisted(1.5), 1.5)


# A Town's level 7 creature by id.
func _level7(id: String) -> Dictionary:
	for creature: Dictionary in ContentFilter.all_creatures():
		if creature["id"] == id:
			return creature
	return {}


func test_month_bosses_are_scaled_by_ai_value_and_difficulty() -> void:
	var by: Dictionary = rules["boss"]["by_value"]
	Settings.difficulty = "normal"
	var dragon := _level7("green_dragon")
	var behemoth := _level7("behemoth")
	assert_lt(EnemyFactory.boss_ratio(dragon, 1, false), EnemyFactory.boss_ratio(behemoth, 1, false),
			"a dear, deadly boss comes weaker than a cheap one")
	var normal := EnemyFactory.boss_ratio(dragon, 1, false)
	Settings.difficulty = "impossible"
	assert_gt(EnemyFactory.boss_ratio(dragon, 1, false), normal, "harder difficulties bring stronger bosses")
	assert_gt(EnemyFactory.boss_ratio(dragon, 3, false), EnemyFactory.boss_ratio(dragon, 1, false), "and later Months")
	# Easy lists enemies.life for Month 1 only: later Months' Hit Points follow the ratio too.
	Settings.difficulty = "easy"
	var stats := EnemyFactory.create(dragon, "boss")
	var plain := stats.duplicate()
	EnemyFactory.scale_boss(stats, dragon, 2, false)
	var ratio := EnemyFactory.boss_ratio(dragon, 2, false)
	assert_almost_eq(stats["hit_points"], plain["hit_points"] * ratio * EnemyFactory.slow_life_mult(dragon), 0.01)
	assert_almost_eq(stats["damage"], plain["damage"] * pow(ratio, float(by["damage_power"])) * EnemyFactory.blows_mult(2), 0.01)
	var first := EnemyFactory.create(dragon, "boss")
	EnemyFactory.scale_boss(first, dragon, 1, false)
	assert_almost_eq(first["hit_points"], EnemyFactory.life_hit_points(dragon, "boss", 4) * EnemyFactory.slow_life_mult(dragon), 0.01, "Month 1 by its life")
	var crystal := _level7("crystal_dragon")
	assert_almost_eq(EnemyFactory.boss_ratio(crystal, 1, false), float(by["least"]), 0.0001,
			"a great neutral Dragon is cut no further than least")


func test_the_first_boss_gives_less_of_a_great_worth() -> void:
	var cap: Dictionary = rules["boss"]["xp_soft_cap"][0]
	assert_eq(EnemyFactory.boss_experience(int(cap["from"]), 1), int(cap["from"]), "a small one gives all")
	assert_eq(EnemyFactory.boss_experience(int(cap["from"]) + 1000, 1), int(cap["from"]) + roundi(1000 * float(cap["over"])))
	assert_eq(EnemyFactory.boss_experience(5000, 2), 5000, "later Months give all")
	var devil := _level7("devil")
	var stats := EnemyFactory.create(devil, "boss")
	var worth := int(stats["xp"])
	EnemyFactory.scale_boss(stats, devil, 1, false)
	assert_eq(stats["xp"], EnemyFactory.boss_experience(worth, 1))


func test_bosses_and_mini_bosses_live_as_long_as_the_difficulty_says() -> void:
	var life: Dictionary = rules["life"]
	Settings.difficulty = "hard"
	var behemoth := _level7("behemoth")
	var dragon := _level7("green_dragon")
	var dps: Array = life["army_dps"]["hard"]
	assert_almost_eq(EnemyFactory.army_dps(4), float(dps[0]), 0.001, "Month 1's at its boss's Week")
	assert_almost_eq(EnemyFactory.army_dps(8), float(dps[1]), 0.001)
	assert_almost_eq(EnemyFactory.army_dps(1), float(dps[0]) * float(life["week_one"]), 0.001, "Week 1 at its share")
	assert_almost_eq(EnemyFactory.army_dps(40), float(dps[dps.size() - 1]), 0.001, "flat past the last")
	var stats := EnemyFactory.create(behemoth, "boss")
	var plain := stats.duplicate()
	EnemyFactory.scale_boss(stats, behemoth, 1, false, 4)
	assert_almost_eq(stats["hit_points"], float(dps[0]) * float(life["boss_seconds"]["hard"][0]) * EnemyFactory.slow_life_mult(behemoth), 0.01,
			"the army's damage a second times the seconds it should live, more for a slow one")
	var ratio := EnemyFactory.boss_ratio(behemoth, 1, false)
	assert_almost_eq(stats["damage"], plain["damage"] * pow(ratio, float(rules["boss"]["by_value"]["damage_power"])) * EnemyFactory.blows_mult(1), 0.01,
			"its blows still go by AI value, softened in Month 1")
	assert_lt(EnemyFactory.life_hit_points(dragon, "boss", 4), EnemyFactory.life_hit_points(behemoth, "boss", 4),
			"a deadly boss lives shorter")
	assert_gt(EnemyFactory.life_hit_points(behemoth, "boss", 8), EnemyFactory.life_hit_points(behemoth, "boss", 4),
			"later Months, longer lives")
	var mini := EnemyFactory.create(behemoth, "mini_boss")
	EnemyFactory.scale_mini_boss(mini, behemoth, 2)
	assert_almost_eq(mini["hit_points"], EnemyFactory.army_dps(2) * float(life["mini_boss_seconds"]["hard"]) * EnemyFactory.slow_life_mult(behemoth), 0.01)
	Settings.difficulty = "easy"
	assert_eq(EnemyFactory.life_hit_points(behemoth, "boss", 8), 0.0, "a Month given 0 seconds keeps the old rule")
	var easy := EnemyFactory.create(behemoth, "mini_boss")
	var before: float = easy["hit_points"]
	EnemyFactory.scale_mini_boss(easy, behemoth, 2)
	assert_almost_eq(easy["hit_points"], before * EnemyFactory.slow_life_mult(behemoth), 0.01)


func test_slow_bosses_get_more_hit_points() -> void:
	var slow: Dictionary = rules["slow_life"]
	Settings.difficulty = "impossible"
	var points: Array = rules["speed_curve"]
	var hero := float(JsonFile.load_field("res://data/balance.json", "stats")["base"]["move_speed"])
	var fastest := float(points[points.size() - 1][1])
	assert_almost_eq(EnemyFactory.slow_life_mult(_of_speed(21)), 1.0, 0.0001, "nothing for the fastest")
	assert_almost_eq(EnemyFactory.slow_life_mult(_of_speed(19)), 1.0 + (fastest - 130.0) / 10.0 * float(slow["above_hero"]), 0.0001,
			"a little for one that still outruns the Hero")
	assert_almost_eq(EnemyFactory.slow_life_mult(_of_speed(5)),
			1.0 + (fastest - hero) / 10.0 * float(slow["above_hero"]) + (hero - 47.0) / 10.0 * float(slow["below_hero"]), 0.0001,
			"and more for each step below the Hero's base speed")
	assert_gt(float(slow["below_hero"]), float(slow["above_hero"]))
	for speed in range(4, 22):
		assert_gt(EnemyFactory.slow_life_mult(_of_speed(speed - 1)), EnemyFactory.slow_life_mult(_of_speed(speed)), "slower, more")
	var dragon := _level7("green_dragon")
	var harmless := dragon.duplicate()
	harmless["id"] = "made_up"
	assert_almost_eq(EnemyFactory.slow_life_mult(dragon) - 1.0,
			(EnemyFactory.slow_life_mult(harmless) - 1.0) / EnemyFactory.danger(dragon), 0.0001, "a deadly one gets less")
	var behemoth := _level7("behemoth")
	var full := EnemyFactory.slow_life_mult(behemoth)
	var mini := EnemyFactory.create(behemoth, "mini_boss")
	EnemyFactory.scale_mini_boss(mini, behemoth, 2)
	assert_almost_eq(mini["hit_points"], EnemyFactory.life_hit_points(behemoth, "mini_boss", 2) * full, 0.01, "mini bosses too")
	var boss := EnemyFactory.create(behemoth, "boss")
	EnemyFactory.scale_boss(boss, behemoth, 2, false)
	assert_almost_eq(boss["hit_points"], EnemyFactory.life_hit_points(behemoth, "boss", 8) * full, 0.01)
	Settings.difficulty = "expert"
	assert_between(EnemyFactory.slow_life_mult(behemoth), 1.01, full - 0.01, "a smaller bonus on Expert")
	for id: String in ["easy", "normal", "hard"]:
		Settings.difficulty = id
		assert_eq(EnemyFactory.slow_life_mult(behemoth), 1.0, "none on " + id)


func _of_speed(speed: int) -> Dictionary:
	var raw := RAW.duplicate()
	raw["speed"] = speed
	return raw


func test_month_one_boss_blows_are_softer() -> void:
	var months: Dictionary = rules["boss"]["by_value"]["blows_by_month"]
	Settings.difficulty = "impossible"
	assert_almost_eq(EnemyFactory.blows_mult(1), float(months["impossible"][0]), 0.001)
	assert_lt(EnemyFactory.blows_mult(1), 1.0, "Month 1 softer")
	var last: Array = months["impossible"]
	assert_almost_eq(EnemyFactory.blows_mult(9), float(last[last.size() - 1]), 0.001, "the last stands for later Months")
	for id: String in ["easy", "normal", "hard", "expert"]:
		Settings.difficulty = id
		var own: Array = months.get(id, [])
		assert_almost_eq(EnemyFactory.blows_mult(1), float(own[0]) if not own.is_empty() else 1.0, 0.001,
				id + ": its own, a difficulty not listed unchanged")


func test_harder_difficulties_send_more_mini_bosses_and_a_larger_escort() -> void:
	var count: Dictionary = rules["mini_boss"]["count"]
	var escort: Dictionary = rules["boss"]["escort"]
	Settings.difficulty = "normal"
	assert_eq(WeekMonthEvents.mini_boss_count(), int(count["by_difficulty"].get("normal", 1)))
	assert_eq(WeekMonthEvents.escort_count(int(escort["from_month"]) - 1), 0, "no escort before from_month")
	Settings.difficulty = "impossible"
	assert_eq(WeekMonthEvents.mini_boss_count(), int(count["by_difficulty"]["impossible"]))
	assert_gt(WeekMonthEvents.mini_boss_count(), 1, "several at once")
	assert_eq(WeekMonthEvents.escort_count(int(escort["from_month"])), int(escort["by_difficulty"]["impossible"]))
	var kin := WeekMonthEvents.escort_creatures(_level7("behemoth"))
	assert_false(kin.is_empty())
	assert_true(kin.all(func(creature: Dictionary) -> bool:
		var low := int(creature["level"]) <= int(escort["top_level"])
		return creature["town"] == "stronghold" and not creature["upgraded"] and low), "its own Town's low plain creatures")
