extends GutTest
## A flying ally beside its enemy: it comes down, and slides after a slow enemy
## or to one close by without its flying frames.

const HERO := preload("res://scenes/hero.tscn")
const CREATURE := preload("res://scenes/creature.tscn")

var hero: Hero
var allies: AllyManager
var rules: Dictionary
var _elapsed := 0.0


func before_each() -> void:
	_elapsed = GameClock._elapsed
	GameClock._elapsed = 100.0
	Rng.seed_run(7)
	hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("orrin"))
	hero.set_process(false)
	hero.spellbook.set_process(false)
	allies = add_child_autofree(AllyManager.new())
	allies.setup(hero, add_child_autofree(Node2D.new()))
	allies.set_process(false)
	for ally in allies.all():
		allies.remove(ally.creature_id)
	rules = AllyManager.rules()


func after_each() -> void:
	GameClock._elapsed = _elapsed


# A Griffin that hunts, this far (body to body) from a Pikeman that stands still.
func _griffin_and_prey(gap: float) -> Array:
	assert_eq(allies.add("griffin"), "", "the Griffin joins")
	var griffin := allies.army_ally("griffin")
	griffin.set_process(false)
	griffin.role = "attacker"
	griffin.position = hero.position + Vector2(60, 0)
	var prey: Creature = add_child_autofree(CREATURE.instantiate())
	prey.launch(EnemyFactory.create(ContentFilter.creatures("castle")[0]), hero, null)
	prey.set_process(false)
	prey.move_to(griffin.position + Vector2(griffin.radius + prey.radius + gap, 0))
	griffin.target = prey
	griffin.sprite.play("idle")
	return [griffin, prey]


func _step(griffin: Ally, seconds := 1.0 / 60.0) -> void:
	GameClock._elapsed += seconds
	griffin.movement.move(seconds)


func test_it_slides_to_an_enemy_close_by() -> void:
	var pair := _griffin_and_prey(float(rules["slide_distance"]) - 5.0)
	var griffin: Ally = pair[0]
	var from := griffin.position
	_step(griffin)
	assert_gt(griffin.position.x, from.x, "it goes there")
	assert_eq(griffin.sprite.current_group(), "idle", "without its flying frames")


func test_it_flies_to_one_further_off() -> void:
	var griffin: Ally = _griffin_and_prey(float(rules["slide_distance"]) + 40.0)[0]
	_step(griffin)
	_step(griffin)
	assert_true(griffin.sprite.current_group() in ["move", "move_start"], griffin.sprite.current_group())


func test_it_comes_down_beside_its_enemy_and_stays_down_while_the_hero_rides() -> void:
	var griffin: Ally = _griffin_and_prey(0.0)[0]
	hero._moving_since = GameClock.now() - 50.0
	hero._moved_at = GameClock.now()
	griffin.movement.set_airborne(true)
	_step(griffin)
	assert_true(griffin.airborne, "not before its least time up")
	hero._moved_at = GameClock.now() + 100.0
	_step(griffin, float(rules["min_air_seconds"]))
	assert_false(griffin.airborne, "down beside its enemy")
	_step(griffin, float(rules["min_ground_seconds"]))
	assert_false(griffin.airborne, "and it stays down")
