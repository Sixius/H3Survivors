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
