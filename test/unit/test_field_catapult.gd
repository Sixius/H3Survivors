extends GutTest
## Expert Ballistics' catapult beside the Hero, and the hop a war machine makes
## as it shoots.

const HERO := preload("res://scenes/hero.tscn")
const CREATURE := preload("res://scenes/creature.tscn")

var hero: Hero
var catapult: FieldCatapult
var rules: Dictionary


func before_each() -> void:
	Rng.seed_run(7)
	hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("sandro"))
	hero.set_process(false)
	hero.spellbook.set_process(false)
	catapult = add_child_autofree(FieldCatapult.new())
	catapult.setup(hero)
	catapult.set_process(false)
	rules = JsonFile.load_field("res://data/balance.json", "skills")["field_catapult"]


# Ballistics at that level.
func _give(level: int) -> void:
	hero.skills.acquire("ballistics")
	while hero.skills.level("ballistics") < level:
		hero.skills.level_up("ballistics")


# A still Castle creature at a point, elite if named.
func _enemy(at: Vector2, elite := "") -> Creature:
	var enemy: Creature = add_child_autofree(CREATURE.instantiate())
	enemy.launch(EnemyFactory.create(ContentFilter.creatures("castle")[0], elite), hero, null)
	enemy.set_process(false)
	enemy.move_to(at)
	return enemy


func test_it_rides_only_with_expert_ballistics() -> void:
	assert_false(catapult.is_present())
	_give(2)
	assert_false(catapult.is_present(), "Advanced is not enough")
	_give(3)
	assert_true(catapult.is_present())


func test_it_picks_the_strongest_and_a_boss_only_when_alone() -> void:
	_give(3)
	assert_null(catapult.strongest(), "nothing in range")
	assert_false(catapult.fire())
	var boss := _enemy(catapult.position + Vector2(60, 0), "boss")
	assert_eq(catapult.strongest(), boss, "a boss alone is thrown at")
	var weak := _enemy(catapult.position + Vector2(80, 0))
	var strong := _enemy(catapult.position + Vector2(100, 0))
	strong.hp = weak.hp + 50.0
	assert_true(boss.hp > strong.hp, "the boss has the most Hit Points")
	assert_eq(catapult.strongest(), strong, "the strongest that is no boss")
	_enemy(catapult.position + Vector2(float(rules["range"]) + 200.0, 0)).hp = 100000.0
	assert_eq(catapult.strongest(), strong, "one out of range is left alone")


func test_a_boss_takes_only_a_share_of_the_stone() -> void:
	_give(3)
	var boss := _enemy(catapult.position + Vector2(60, 0), "boss")
	var plain := _enemy(catapult.position + Vector2(80, 0))
	var attack := hero.stats.get_stat("attack")
	var expected := 14.0 * (attack + 1.0) * AllyManager.damage_bonus(float(rules["attack"]) + attack - plain.defense_now())
	assert_almost_eq(catapult.damage_to(plain, 14), expected, 0.001)
	assert_almost_eq(catapult.damage_to(boss, 14),
			catapult.damage_against(boss.defense_now(), 14) * float(rules["boss_mult"]), 0.001)
	assert_lt(float(rules["boss_mult"]), 1.0)


func test_its_stone_flies_and_hurts_where_it_lands() -> void:
	_give(3)
	var enemy := _enemy(catapult.position + Vector2(120, 0))
	enemy.hp = 100000.0
	assert_true(catapult.fire())
	assert_false(catapult.fire(), "one throw at a time")
	assert_true(catapult.holds_still(), "it stands still to throw")
	GameClock._elapsed += float(rules["release"]) + 0.01
	catapult._process(0.0)
	assert_eq(catapult.stones_flying(), 1)
	assert_eq(enemy.hp, 100000.0, "nothing is hurt before it lands")
	catapult._fly(float(rules["stone_seconds"]) + 0.01)
	assert_eq(catapult.stones_flying(), 0)
	assert_between(100000.0 - enemy.hp, catapult.damage_to(enemy, int(rules["damage_min"])) - 0.01,
			catapult.damage_to(enemy, int(rules["damage_max"])) + 0.01)


func test_its_stone_does_not_follow_a_body_the_pool_gave_to_another() -> void:
	_give(3)
	var enemy := _enemy(catapult.position + Vector2(120, 0))
	enemy.hp = 100000.0
	assert_true(catapult.fire())
	GameClock._elapsed += float(rules["release"]) + 0.01
	catapult._process(0.0)
	enemy.serial += 1
	enemy.move_to(catapult.position + Vector2(120, float(rules["splash_radius"]) + 500.0))
	catapult._fly(float(rules["stone_seconds"]) + 0.01)
	assert_eq(catapult.stones_flying(), 0, "it landed where its enemy was last seen")
	assert_eq(enemy.hp, 100000.0)


func test_a_war_machine_hops_back_as_it_shoots_and_settles() -> void:
	var hop := {"seconds": 0.4, "back": 8.0, "height": 5.0, "tilt_degrees": 10.0}
	assert_eq(Ballista.hop_pose(hop, -0.1, false), [Vector2.ZERO, 0.0], "not before the shot")
	assert_eq(Ballista.hop_pose(hop, 0.4, false), [Vector2.ZERO, 0.0], "settled when it is over")
	assert_eq(Ballista.hop_pose({}, 0.1, false), [Vector2.ZERO, 0.0], "none without settings")
	var right: Array = Ballista.hop_pose(hop, 0.1, false)
	var left: Array = Ballista.hop_pose(hop, 0.1, true)
	assert_lt((right[0] as Vector2).x, 0.0, "shooting right it is kicked to the left")
	assert_gt((left[0] as Vector2).x, 0.0, "and the other way shooting left")
	assert_lt((right[0] as Vector2).y, 0.0, "it lifts off the ground")
	assert_almost_eq(float(left[1]), -float(right[1]), 0.0001, "the tilt mirrors")
	for age: float in [0.05, 0.1, 0.2, 0.3, 0.39]:
		var pose: Array = Ballista.hop_pose(hop, age, false)
		assert_between((pose[0] as Vector2).x, -8.0, 0.0, "never further back than back")
		assert_between((pose[0] as Vector2).y, -5.0, 0.0, "never higher than height")
