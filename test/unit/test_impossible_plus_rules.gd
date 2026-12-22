extends GutTest
## Impossible+'s rules by tier: creatures' Attack and Defense by level, the
## slowest creatures' Speed, more base Hit Points, Ultimate skill levels held
## back, and no safety after a hit.

const HERO := preload("res://scenes/hero.tscn")
const HERO_SELECT := preload("res://ui/hero_select.gd")

var _plus := 0
var _difficulty := ""
var _won := false
var _plus_won := {}


func before_each() -> void:
	_plus = Settings.impossible_plus
	_difficulty = Settings.difficulty
	_won = SaveData.won_on("impossible")
	_plus_won = SaveData._plus_won.duplicate()
	SaveData.add_difficulty_won("impossible")
	SaveData.add_plus_won("test_hero", 99)
	Settings.difficulty = "impossible"


func after_each() -> void:
	Settings.impossible_plus = _plus
	Settings.difficulty = _difficulty
	SaveData._plus_won = _plus_won
	if not _won:
		SaveData._difficulties_won.erase("impossible")


func test_attack_and_defense_go_in_turn_and_by_level() -> void:
	# [tier, level, attack, defense], as the author set them out.
	for row: Array in [[1, 1, 1, 0], [2, 1, 1, 1], [3, 2, 1, 0], [5, 1, 3, 2], [5, 2, 2, 1], [5, 3, 1, 0],
			[5, 4, 0, 0], [13, 7, 1, 0], [20, 1, 10, 10], [20, 7, 4, 4]]:
		Settings.impossible_plus = row[0]
		assert_eq(EnemyFactory.plus_points(true, row[1]), row[2], "Attack at +%d, level %d" % [row[0], row[1]])
		assert_eq(EnemyFactory.plus_points(false, row[1]), row[3], "Defense at +%d, level %d" % [row[0], row[1]])
	Settings.difficulty = "expert"
	assert_eq(EnemyFactory.plus_points(true, 1), 0, "nothing below Impossible")


func test_a_creature_gets_its_points_speed_and_hit_points() -> void:
	var pikeman := _raw("pikeman")
	Settings.impossible_plus = 0
	var plain := EnemyFactory.create(pikeman)
	Settings.impossible_plus = 20
	var harder := EnemyFactory.create(pikeman)
	assert_eq(harder["attack"], plain["attack"] + 10)
	assert_eq(harder["defense"], plain["defense"] + 10)
	assert_gt(harder["speed"], plain["speed"], "Pikemen (Speed 4) are among the slowest")
	var rules: Dictionary = JsonFile.load_dict("res://data/balance.json")["enemies"]
	assert_almost_eq(float(harder["hit_points"]), (float(pikeman["hp"]) + 5.0) * float(rules["hp_scale"]), 0.001)


func test_each_tier_brings_more_creatures() -> void:
	var plus: Dictionary = JsonFile.load_field("res://data/balance.json", "difficulties")["impossible"]["plus"]
	Settings.impossible_plus = 0
	var plain := [Settings.heads(5), Settings.heads(5, "normal"), Spawner.wave_worth(5), _wave_budget_spent()]
	Settings.impossible_plus = 3
	var more := pow(float(plus["heads_mult"]), 3)
	assert_gt(more, 1.0)
	assert_almost_eq(Settings.heads(5), plain[0] * more, 0.001, "compounding, a tier at a time")
	assert_almost_eq(Settings.heads(5, "normal"), plain[1], 0.001, "another difficulty's measure stays")
	assert_almost_eq(Spawner.wave_worth(5), plain[2] * more, 0.01, "a bank's guard is measured in as many")
	assert_almost_eq(_wave_budget_spent(), plain[3] * more, 0.01, "and a wave spends as much more")
	Settings.difficulty = "expert"
	var expert := Settings.heads(5)
	Settings.impossible_plus = 0
	assert_eq(Settings.heads(5), expert, "nothing extra on Expert")


# What one wave on Day 1 may spend, in AI value.
func _wave_budget_spent() -> float:
	var waves: BudgetSpy = autofree(BudgetSpy.new())
	waves.setup(null, func(_stats: Dictionary, _at: Vector2) -> void: pass)
	waves.week_creature = _raw("pikeman")
	waves.map = Grassland.new()
	waves._hero = autofree(HERO.instantiate())
	waves._wave()
	return waves.spent


## Grass everywhere, with no land to make.
class Grassland extends WorldMap:
	func terrain_of(_cell: Vector2i) -> String:
		return "grass"


## A Spawner that only notes what a wave may spend.
class BudgetSpy extends Spawner:
	var spent := 0.0

	func _buy(budget: float, _terrain: String) -> void:
		spent += budget


func test_each_tier_gives_bosses_and_stacks_more_hit_points() -> void:
	var plus: Dictionary = JsonFile.load_field("res://data/balance.json", "difficulties")["impossible"]["plus"]
	var ogre := _raw("ogre")
	var made := func() -> Dictionary: return {
			"a Month's boss": EnemyFactory.create_boss(ogre, 1, false, 4),
			"a mini boss": EnemyFactory.create_mini_boss(ogre, 2),
			"a blue stack": EnemyFactory.create_stack(ogre, "blue", 5, ogre),
			"a red stack": EnemyFactory.create_stack(ogre, "red", 20, ogre),
			"a plain creature": EnemyFactory.create(ogre)}
	Settings.impossible_plus = 0
	var plain: Dictionary = made.call()
	Settings.impossible_plus = 3
	var harder: Dictionary = made.call()
	var more := pow(float(plus["bordered_hp_mult"]), 3)
	assert_gt(more, 1.0)
	for kind: String in plain:
		var expected: float = plain[kind]["hit_points"] * (1.0 if kind == "a plain creature" else more)
		assert_almost_eq(float(harder[kind]["hit_points"]), expected, expected * 0.0001, kind)


func test_only_the_slowest_third_is_faster() -> void:
	Settings.impossible_plus = 5
	var top := EnemyFactory.slow_speed_top()
	var rows: Array = JsonFile.load_dict("res://data/creatures_h3.json")["creatures"]
	var slow := rows.filter(func(row: Dictionary) -> bool: return float(row["speed"]) <= top).size()
	assert_between(slow, 1, int(rows.size() * 0.33), "at most a third")
	assert_eq(EnemyFactory.plus_speed({"speed": top + 1.0}), 0.0)
	assert_eq(EnemyFactory.plus_speed({"speed": top}), 1.0)
	Settings.impossible_plus = 4
	assert_eq(EnemyFactory.plus_speed({"speed": top}), 0.0, "not before tier 5")


func test_ultimate_skill_levels_wait_for_hero_level_15_from_tier_10() -> void:
	var hero: Hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("sandro"))
	hero.set_process(false)
	hero.skills.set_hero_level(14)
	Settings.impossible_plus = 9
	assert_false(LevelUpPool.ultimate_held_back(hero, Ultimate.BASE_LEVELS))
	Settings.impossible_plus = 10
	assert_true(LevelUpPool.ultimate_held_back(hero, Ultimate.BASE_LEVELS))
	assert_false(LevelUpPool.ultimate_held_back(hero, Ultimate.BASE_LEVELS - 1), "Expert still offered")
	hero.skills.set_hero_level(15)
	assert_false(LevelUpPool.ultimate_held_back(hero, Ultimate.BASE_LEVELS))


func test_no_safety_after_a_hit_from_tier_15() -> void:
	Settings.impossible_plus = 14
	var hero: Hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("sandro"))
	assert_gt(hero._grace, 0.0)
	Settings.impossible_plus = 15
	hero.setup(HeroData.find("sandro"))
	assert_eq(hero._grace, 0.0)
	assert_eq(hero._shot_grace, 0.0)


func test_the_difficulty_text_lists_the_rules() -> void:
	Settings.impossible_plus = 20
	var text := "\n".join(HERO_SELECT.plus_lines())
	assert_string_contains(text, "lv.1: +10/+10")
	assert_string_contains(text, "lv.7: +4/+4")
	assert_string_contains(text, "+1 Speed")
	assert_string_contains(text, "+5 base Hit Points")
	assert_string_contains(text, "no Hit Points or Spell Points")


func _raw(id: String) -> Dictionary:
	for row: Dictionary in JsonFile.load_dict("res://data/creatures_h3.json")["creatures"]:
		if row["id"] == id:
			return row
	return {}


func test_the_card_of_impossible_is_the_same_whatever_is_chosen() -> void:
	Settings.impossible_plus = 20
	var chosen := HERO_SELECT.difficulty_lines("impossible")
	Settings.difficulty = "expert"
	assert_eq(HERO_SELECT.difficulty_lines("impossible"), chosen)
	assert_eq(HERO_SELECT.plus_lines(), [] as Array[String], "nothing extra counts on Expert")
