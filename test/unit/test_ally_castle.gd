extends GutTest
## The Hero's flyers and the enemy castle: they stay outside its walls until a
## catapult is set up, a wall is open or the Hero is inside, but not for a Hero
## who can never have a catapult. Needs the castle's art imported; without it
## these are pending.

const HERO := preload("res://scenes/hero.tscn")
const CREATURE := preload("res://scenes/creature.tscn")
const STEP := 1.0 / 30.0

var hero: Hero
var allies: AllyManager
var castle: SiegeCastle
var ground: SiegeGround
var griffin: Ally
var prey: Creature
var _week := 1
var _elapsed := 0.0


func before_each() -> void:
	ground = null
	if not AssetDB.has_texture("ui/siege/castle/keep"):
		pending("needs the castle's art imported")
		return
	_week = Calendar.week
	_elapsed = GameClock._elapsed
	GameClock._elapsed = 100.0
	Calendar.week = 2
	Rng.seed_run(7)
	SiegeRules.town_choice = "castle"
	var map := WorldMap.new()
	map.generate(5, "dirt")
	hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("orrin"))
	hero.set_process(false)
	hero.spellbook.set_process(false)
	hero.map = map
	castle = add_child_autofree(SiegeCastle.new())
	castle.setup(map, add_child_autofree(Node2D.new()), hero)
	for part: Node in [castle.catapults, castle.garrison, castle.keep, castle.mines]:
		part.set_process(false)
	ground = map.siege_ground
	allies = add_child_autofree(AllyManager.new())
	allies.setup(hero, add_child_autofree(Node2D.new()))
	allies.set_process(false)
	for ally in allies.all():
		allies.remove(ally.creature_id)
	allies.flyers_wait = castle.catapults.flyers_wait
	assert_eq(allies.add("griffin"), "", "the Griffin joins")
	griffin = allies.army_ally("griffin")
	griffin.set_process(false)
	griffin.role = "attacker"
	# Under the west wall, with an enemy just behind it.
	var inside := ground.inside_points(2)
	inside.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	prey = add_child_autofree(CREATURE.instantiate())
	prey.launch(EnemyFactory.create(ContentFilter.creatures("castle")[0]), hero, null)
	prey.set_process(false)
	prey.move_to(inside[0])
	hero.position = ground.outside_point(inside[0]) + Vector2(-60, 0)
	griffin.position = hero.position + Vector2(-40, 0)
	griffin.movement.set_airborne(true)


func after_each() -> void:
	SiegeRules.town_choice = ""
	if ground != null:
		Calendar.week = _week
		GameClock._elapsed = _elapsed


func test_flyers_leave_those_behind_the_walls_alone_until_a_catapult_stands() -> void:
	if ground == null:
		return
	assert_true(castle.catapults.flyers_wait(), "no catapult yet")
	assert_null(AllyTargeting.pick_prey(griffin, 1000.0))
	griffin.target = prey
	assert_false(AllyTargeting.worth_chasing(griffin, prey, 1000.0), "nor one it was after already")
	hero.skills.acquire("ballistics")
	assert_true(castle.catapults.flyers_wait(), "one to set up, but none set up")
	assert_true(castle.catapults.place(0))
	assert_false(castle.catapults.flyers_wait())
	assert_eq(AllyTargeting.pick_prey(griffin, 1000.0), prey)


func test_flyers_fight_those_who_come_out() -> void:
	if ground == null:
		return
	prey.move_to(hero.position + Vector2(-30, 0))
	assert_true(castle.catapults.flyers_wait())
	assert_eq(AllyTargeting.pick_prey(griffin, 1000.0), prey)


func test_a_flyer_kept_out_never_crosses_the_walls() -> void:
	if ground == null:
		return
	# Well inside, so its blow doesn't reach from this side of the wall.
	prey.move_to(prey.position + Vector2(120, 0))
	assert_true(ground.is_inside(prey.position))
	for kept: bool in [true, false]:
		if not kept:
			castle.set_state("gate_west", SiegeCastle.DESTROYED)
		griffin.position = hero.position + Vector2(-40, 0)
		griffin.movement.set_airborne(true)
		var crossed := false
		for frame in 90:
			GameClock._elapsed += STEP
			griffin.movement.walk(prey.position, STEP, prey)
			crossed = crossed or ground.is_inside(griffin.position)
		assert_eq(crossed, not kept, ("kept out" if kept else "a gate is open") + ": at %s, from %s to %s, airborne %s, waits %s" % [griffin.position, hero.position, prey.position, griffin.airborne, castle.catapults.flyers_wait()])


func test_a_hero_who_can_never_have_a_catapult_sends_them() -> void:
	if ground == null:
		return
	for skill: Dictionary in JsonFile.load_field("res://data/skills.json", "skills"):
		if hero.skills.ids().size() < LevelUpPool.skill_cap(hero) and skill["id"] != "ballistics":
			hero.skills.acquire(skill["id"])
	assert_eq(hero.skills.ids().size(), LevelUpPool.skill_cap(hero), "no slot left")
	assert_false(castle.catapults.flyers_wait())
	hero.war_machines.append("catapult")
	assert_true(castle.catapults.flyers_wait(), "the Blacksmith's Catapult is there to set up")
