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
	assert_string_contains(text, "1: +10/+10")
	assert_string_contains(text, "7: +4/+4")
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
