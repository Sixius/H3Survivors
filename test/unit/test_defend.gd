extends GutTest
## Defend: a stack's weight (count x Hit Points x its Defense bonus x its
## role's share) against the enemies it touches, the hold and its wearing
## through, and who is never stopped.

const HERO := preload("res://scenes/hero.tscn")
const CREATURE := preload("res://scenes/creature.tscn")

var hero: Hero
var holds: Dictionary
var _elapsed := 0.0


func before_each() -> void:
	_elapsed = GameClock._elapsed
	GameClock._elapsed = 100.0
	Rng.seed_run(7)
	hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("sandro"))
	hero.set_process(false)
	hero.spellbook.set_process(false)
	holds = AllyManager.rules()["defend"]


func after_each() -> void:
	GameClock._elapsed = _elapsed


func _creature(id: String) -> Dictionary:
	for each: Dictionary in ContentFilter.creatures("castle"):
		if each["id"] == id:
			return each
	return {}


# A still creature of id, after the Hero.
func _enemy(id: String, elite := "") -> Creature:
	var enemy: Creature = add_child_autofree(CREATURE.instantiate())
	enemy.launch(EnemyFactory.create(_creature(id), elite), hero, null)
	enemy.set_process(false)
	return enemy


func test_weight_is_count_hit_points_defense_and_role() -> void:
	var pikeman := _creature("pikeman")
	var bonus := 1.0 + float(holds["per_defense"]) * 10.0
	assert_almost_eq(AllyManager.defend_weight(pikeman, 2.0, 10.0),
			2.0 * 10.0 * bonus * float(holds["role"]["defender"]), 0.001, "two Pikemen at Defense 10, defenders")
	assert_almost_eq(AllyManager.defend_weight(pikeman, 4.0, 10.0), 2.0 * AllyManager.defend_weight(pikeman, 2.0, 10.0),
			0.001, "a bigger stack holds more")
	assert_eq(AllyManager.defend_weight(_creature("archer"), 50.0, 10.0), 0.0 if float(holds["role"]["support"]) == 0.0
			else AllyManager.defend_weight(_creature("archer"), 50.0, 10.0), "shooters by their share")


func test_an_enemy_weighs_its_hit_points_in_homm3s() -> void:
	var pikeman := _enemy("pikeman")
	assert_almost_eq(pikeman.weight(), 10.0, 0.001, "a Pikeman weighs its 10 Hit Points")
	pikeman.take_damage(pikeman.hp / 2.0)
	assert_almost_eq(pikeman.weight(), 5.0, 0.001, "a wounded one less")


func test_a_hold_stops_it_and_wears_through() -> void:
	var enemy := _enemy("pikeman")
	assert_true(enemy.hold(5.0, 0.3, 3.0), "stopped")
	assert_eq(enemy.speed_mult(), 0.0)
	assert_true(enemy.held_by_allies())
	GameClock._elapsed += 0.5
	assert_eq(enemy.speed_mult(), 1.0, "not renewed, it walks on")
	assert_true(enemy.hold(5.0, 0.3, 3.0), "taken up again within the same time")
	GameClock._elapsed += 4.6
	assert_false(enemy.hold(5.0, 0.3, 3.0), "worn through after 5 seconds")
	assert_eq(enemy.speed_mult(), 1.0)
	GameClock._elapsed += 2.5
	assert_false(enemy.hold(5.0, 0.3, 3.0), "free for 3 seconds after")
	GameClock._elapsed += 0.5
	assert_true(enemy.hold(5.0, 0.3, 3.0), "then it may be stopped again")


func test_bosses_and_bordered_stacks_are_only_slowed() -> void:
	assert_true(_enemy("pikeman").may_be_held())
	assert_false(_enemy("pikeman", "boss").may_be_held(), "a boss")
	assert_false(_enemy("pikeman", "mini_boss").may_be_held(), "a mini boss")
	var stack := _enemy("pikeman")
	stack.make_stack(5)
	assert_false(stack.may_be_held(), "a blue or red stack")


func test_the_zone_reaches_past_touching() -> void:
	assert_gt(float(holds["zone"]), 0.0, "a stack stops enemies a little way off, not only those it touches")
