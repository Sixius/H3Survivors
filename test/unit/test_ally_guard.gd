extends GutTest
## Whom the Hero's creatures go for: a defender stands in the way of the enemy
## that would reach the Hero soonest, and attackers share an enemy that is at
## the Hero already.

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
	hero.setup(HeroData.find("sandro"))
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


# A stack of the Hero's Town, standing still until the test moves it.
func _ally(id: String, at: Vector2) -> Ally:
	assert_eq(allies.add(id), "", id + " joins")
	var ally := allies.army_ally(id)
	ally.set_process(false)
	ally.position = hero.position + at
	return ally


# A Pikeman after the Hero, at a place measured from them, walking at speed.
func _enemy(at: Vector2, speed := 100.0, elite := "") -> Creature:
	var enemy: Creature = add_child_autofree(CREATURE.instantiate())
	enemy.launch(EnemyFactory.create(ContentFilter.creatures("castle")[0], elite), hero, null)
	enemy.set_process(false)
	enemy.speed = speed
	enemy.move_to(hero.position + at)
	return enemy


func test_stacks_part_as_fast_at_any_frame_rate() -> void:
	var skeleton := _ally("skeleton", Vector2(500, 0))
	_ally("walking_dead", Vector2(505, 0))
	var ends: Array[float] = []
	for rate: int in [60, 240]:
		var at := skeleton.position
		for i in rate / 60:
			at = skeleton.movement._kept_apart(at, false, 1.0 / rate)
		ends.append(at.x)
	assert_lt(ends[0], skeleton.position.x, "pushed apart")
	assert_almost_eq(ends[1], ends[0], 0.01)


func test_a_defender_is_a_defender() -> void:
	assert_eq(_ally("walking_dead", Vector2(30, 0)).role, "defender")
	assert_eq(_ally("skeleton", Vector2(0, 30)).role, "attacker")


func test_a_defender_guards_against_the_enemy_that_arrives_first() -> void:
	var zombie := _ally("walking_dead", Vector2(30, 0))
	var far := _enemy(Vector2(150, 0))
	var near := _enemy(Vector2(-90, 0))
	zombie.movement.guard(0.016)
	assert_eq(zombie.target, near, "the nearer of two as fast")
	far.speed = 400.0
	near.speed = 40.0
	zombie.movement.guard(0.016)
	assert_eq(zombie.target, far, "a fast one further off arrives sooner")


func test_it_stands_in_the_enemys_way() -> void:
	var zombie := _ally("walking_dead", Vector2(30, 0))
	var enemy := _enemy(Vector2(0, 150))
	var spot := zombie.movement.guard_spot(enemy)
	assert_almost_eq(spot.x, hero.position.x, 0.01, "on the line from the Hero to the enemy")
	assert_almost_eq(spot.y - hero.position.y, float(rules["guard_distance"]), 0.01, "guard_distance out")
	enemy.move_to(hero.position + Vector2(0, 60))
	spot = zombie.movement.guard_spot(enemy)
	assert_almost_eq(spot.distance_to(enemy.position), zombie.radius + enemy.radius, 0.01,
			"touching one that has come nearer, from the Hero's side")
	assert_lt(spot.distance_to(hero.position), enemy.position.distance_to(hero.position))


func test_a_ground_defender_leaves_flyers_in_the_air_alone() -> void:
	var zombie := _ally("walking_dead", Vector2(30, 0))
	var flyer := _enemy(Vector2(-60, 0))
	flyer.flags.assign(["flying"])
	flyer.flies = true
	flyer.set_airborne(true)
	var walker := _enemy(Vector2(140, 0))
	zombie.movement.guard(0.016)
	assert_eq(zombie.target, walker, "it can't touch the one overhead")
	flyer.set_airborne(false)
	zombie.movement.guard(0.016)
	assert_eq(zombie.target, flyer, "landed, it is the nearer threat")


func test_it_keeps_its_enemy_unless_another_is_clearly_sooner() -> void:
	var zombie := _ally("walking_dead", Vector2(30, 0))
	var first := _enemy(Vector2(100, 0))
	var second := _enemy(Vector2(-110, 0))
	zombie.movement.guard(0.016)
	assert_eq(zombie.target, first)
	second.move_to(hero.position + Vector2(-95, 0))
	zombie.movement.guard(0.016)
	assert_eq(zombie.target, first, "a little sooner is not enough to turn round for")
	second.move_to(hero.position + Vector2(-40, 0))
	zombie.movement.guard(0.016)
	assert_eq(zombie.target, second, "much sooner is")


func test_two_defenders_guard_two_sides() -> void:
	var zombie := _ally("walking_dead", Vector2(30, 0))
	var wight := _ally("wight", Vector2(-30, 0))
	assert_eq(wight.role, "defender")
	var right := _enemy(Vector2(100, 0))
	var also_right := _enemy(Vector2(105, 12))
	var left := _enemy(Vector2(-140, 0))
	zombie.movement.guard(0.016)
	wight.movement.guard(0.016)
	zombie.movement.guard(0.016)
	assert_ne(zombie.target, wight.target, "not the same enemy")
	assert_true(left in [zombie.target, wight.target], "one takes the other side, though it is further off")
	assert_true(right in [zombie.target, wight.target] or also_right in [zombie.target, wight.target])


func test_a_slow_defender_keeps_up_with_the_hero() -> void:
	# To the side, so its way to its guard doesn't cross the Hero's own space.
	var zombie := _ally("walking_dead", Vector2(0, 70))
	var hurry := hero.stats.get_stat("move_speed") * float(rules["hurry"])
	assert_lt(zombie.speed, hurry, "Walking Dead are slower than a hurry")
	_enemy(Vector2(-160, 0))
	var was := zombie.position
	zombie.movement.guard(0.1)
	assert_almost_eq(was.distance_to(zombie.position), hurry * 0.1, 1.0, "it goes to its guard at a hurry")


func test_attackers_share_an_enemy_at_the_hero() -> void:
	var skeleton := _ally("skeleton", Vector2(0, 40))
	var knight := _ally("black_knight", Vector2(0, -40))
	var threat: Dictionary = rules["hero_threat"]
	var at_hero := _enemy(Vector2(float(threat["all_within"]) - 20.0, 0))
	var other := _enemy(Vector2(0, -150))
	at_hero.hp = 100000.0
	skeleton.target = at_hero
	var reach := float(rules["hunt_radius"])
	assert_eq(AllyTargeting.pick(knight, [at_hero, other], knight.position, reach), at_hero,
			"one at the Hero is everyone's, though another stack is on it")
	at_hero.move_to(hero.position + Vector2(float(threat["within"]) + 40.0, 0))
	other.move_to(hero.position + Vector2(-(float(threat["within"]) + 40.0), 0))
	assert_eq(AllyTargeting.pick(knight, [at_hero, other], knight.position, reach), other,
			"further out they spread over the enemies as before")


func test_a_boss_at_the_hero_does_not_draw_them_all() -> void:
	var skeleton := _ally("skeleton", Vector2(0, 40))
	var knight := _ally("black_knight", Vector2(0, -40))
	var boss := _enemy(Vector2(30, 0), 100.0, "boss")
	var other := _enemy(Vector2(0, -150))
	skeleton.target = boss
	assert_eq(AllyTargeting.pick(knight, [boss, other], knight.position, float(rules["hunt_radius"])), other)


func test_an_enemy_a_defender_guards_against_is_not_taken() -> void:
	var zombie := _ally("walking_dead", Vector2(30, 0))
	var knight := _ally("black_knight", Vector2(0, -40))
	var guarded := _enemy(Vector2(130, 0))
	guarded.hp = 100000.0
	zombie.target = guarded
	assert_false(guarded in AllyTargeting.taken(knight), "defenders hold, attackers slay: it is theirs to strike")


func test_an_attacker_goes_for_the_stronger_enemy_first() -> void:
	var knight := _ally("black_knight", Vector2(0, -40))
	var weak := _enemy(Vector2(100, -40))
	var strong := _enemy(Vector2(-160, -40))
	strong.max_hp = weak.max_hp * 5.0
	strong.hp = strong.max_hp
	var reach := float(rules["hunt_radius"])
	assert_eq(AllyTargeting.pick(knight, [weak, strong], knight.position, reach), strong, "though the weak one is nearer")
	var zombie := _ally("walking_dead", Vector2(0, -40))
	assert_eq(AllyTargeting.pick(zombie, [weak, strong], zombie.position, reach), weak, "a defender takes the nearer")
	weak.move_to(hero.position + Vector2(30, 0))
	assert_eq(AllyTargeting.pick(knight, [weak, strong], knight.position, reach), weak, "one at the Hero comes before a strong one far off")
