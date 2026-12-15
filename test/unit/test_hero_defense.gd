extends GutTest
## The Hero's Defense (0.6 rebalance step 3): HoMM3's rule against each
## creature's Attack, at least one damage a blow, Armorer last, siege towers past
## it, and molasses by the crowd's weight under one limit with enemy slowing.

const HERO := preload("res://scenes/hero.tscn")
const CREATURE := preload("res://scenes/creature.tscn")

var hero: Hero
var rule: Dictionary
var _difficulty := ""


func before_each() -> void:
	_difficulty = Settings.difficulty
	Settings.difficulty = "normal"
	Rng.seed_run(7)
	hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("sandro"))
	hero.set_process(false)
	hero.spellbook.set_process(false)
	hero.stats.set_primary_skills({"attack": 0, "defense": 10, "spell_power": 0, "knowledge": 0})
	hero.stats.add_modifier("test_no_resist", "resist_chance", "flat", -1.0)
	rule = JsonFile.load_field("res://data/balance.json", "hero_defense")


func after_each() -> void:
	Settings.difficulty = _difficulty


func _enemy(id: String, at: Vector2) -> Creature:
	var enemy: Creature = add_child_autofree(CREATURE.instantiate())
	enemy.launch(EnemyFactory.create(EnemyAbilities.raw_of(id)), hero, null)
	enemy.set_process(false)
	enemy.move_to(at)
	return enemy


# One blow, with the safety after the last one let go.
func _blow(amount: float, attack: float) -> float:
	hero._safe_until = 0.0
	return hero.take_damage(amount, true, false, "test", null, false, attack)


func test_defense_above_the_attack_cuts_and_below_it_raises() -> void:
	var above := float(rule["above"])
	var below := float(rule["below"])
	assert_almost_eq(hero.defense_mult(10.0), 1.0, 0.0001, "even: as dealt")
	assert_almost_eq(hero.defense_mult(6.0), 1.0 - 4.0 * above, 0.0001)
	assert_almost_eq(hero.defense_mult(14.0), 1.0 + 4.0 * below, 0.0001)
	assert_almost_eq(hero.defense_mult(-100.0), 1.0 - float(rule["most_cut"]), 0.0001, "no more than most_cut off")
	assert_almost_eq(hero.defense_mult(100.0), float(rule["most_mult"]["normal"]), 0.0001, "no more than Normal's most_mult")
	Settings.difficulty = "hard"
	assert_almost_eq(hero.defense_mult(100.0), float(rule["most_mult"]["hard"]), 0.0001)
	assert_lt(float(rule["most_mult"]["easy"]), float(rule["most_mult"]["hard"]), "easier tops lower")
	assert_almost_eq(hero.defense_mult(10.0, 0.5), 1.0 + 5.0 * below, 0.0001, "half the Defense seen through")


func test_a_shot_leaves_a_moment_in_which_no_other_shot_or_blow_lands() -> void:
	var moment := float(JsonFile.feel("hero_hit")["shot_invulnerable_seconds"])
	assert_gt(moment, 0.0)
	hero._safe_until = 0.0
	var start := GameClock.now()
	assert_gt(hero.take_damage(5.0, false, true), 0.0, "the first shot lands")
	assert_eq(hero.take_damage(5.0, false, true), 0.0, "a second at the same moment doesn't")
	assert_eq(hero.take_damage(5.0, true), 0.0, "nor a blow")
	GameClock._elapsed = start + moment + 0.02
	assert_gt(hero.take_damage(5.0, false, true), 0.0, "after it, shots land again")


func test_a_blow_takes_at_least_the_floor_and_armorer_comes_after() -> void:
	var least := float(rule["least_blow"])
	assert_almost_eq(_blow(0.2, 0.0), least, 0.0001, "a weak blow still takes the floor")
	hero.stats.add_modifier("skill_armorer", "damage_reduction", "flat", 0.15)
	assert_almost_eq(_blow(0.2, 0.0), least * 0.85, 0.0001, "Armorer cuts below the floor")
	assert_almost_eq(_blow(20.0, 10.0), 20.0 * 0.85, 0.0001)


func test_no_blow_takes_more_than_the_share_of_a_life() -> void:
	var most := float(rule["most_share"]["normal"]) * hero.max_hp()
	assert_lt(most, hero.max_hp())
	assert_almost_eq(_blow(500.0, 100.0), most, 0.0001, "a great blow stops at the share")
	assert_almost_eq(_blow(500.0, Hero.NO_ATTACK), most, 0.0001, "whatever dealt it")
	hero.stats.add_modifier("skill_armorer", "damage_reduction", "flat", 0.15)
	assert_almost_eq(_blow(500.0, 100.0), most * 0.85, 0.0001, "Armorer still cuts it")


func test_damage_defense_doesnt_answer_skips_the_rule() -> void:
	assert_almost_eq(_blow(10.0, Hero.NO_ATTACK), 10.0, 0.0001, "a siege tower's arrow: as dealt")
	assert_almost_eq(_blow(0.2, Hero.NO_ATTACK), 0.2, 0.0001, "and no floor")


func test_the_crowd_drags_by_weight_whichever_way_the_hero_rides() -> void:
	var edge := float(JsonFile.load_field("res://data/balance.json", "enemy_behavior")["hero_clearance"])
	assert_eq(hero.molasses(), 0.0)
	var behind := _enemy("pikeman", hero.position + Vector2(-edge, 0))
	var light := hero.molasses()
	assert_gt(light, 0.0, "one behind the Hero drags too")
	behind.move_to(Vector2(100000, 100000))
	_enemy("behemoth", hero.position + Vector2(edge, 0))
	var heavy := hero.molasses()
	assert_gt(heavy, light * 2.0, "a Behemoth drags like many Pikemen")
	assert_lte(heavy, hero.slow_limit())
	hero.stats.set_primary_skills({"attack": 0, "defense": 30, "spell_power": 0, "knowledge": 0})
	assert_lt(hero.molasses(), heavy, "Defense resists it")


func test_molasses_and_enemy_slowing_share_one_limit() -> void:
	var edge := float(JsonFile.load_field("res://data/balance.json", "enemy_behavior")["hero_clearance"])
	for i in 12:
		_enemy("behemoth", hero.position + Vector2.from_angle(i * 0.5) * edge)
	hero.effects.apply("bound", "Bound", 5.0, [["move_speed", "percent", -0.9]])
	var speed := hero.stats.get_stat("move_speed")
	assert_gt(speed, 0.0, "enemy slowing is kept off the Hero's stats")
	Input.action_press("move_right")
	hero._process(0.016)
	Input.action_release("move_right")
	assert_almost_eq(hero.slow_now, hero.slow_limit(), 0.0001)
	assert_lt(hero.slow_limit(), 1.0, "the Hero always moves")
	assert_almost_eq(hero.speed_now(), speed * (1.0 - hero.slow_limit()), 0.0001)
