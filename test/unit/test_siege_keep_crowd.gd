extends GutTest
## A crowd of wave enemies in the courtyard with the Hero: they walk round the
## keep and wait their turn, and never climb it. Outside a wall they still climb.
## Needs the castle's art imported; without it these are pending.

const HERO := preload("res://scenes/hero.tscn")
const CREATURE := preload("res://scenes/creature.tscn")
const STEP := 1.0 / 30.0

var map: WorldMap
var ground: SiegeGround
var door: Vector2
var hero: Hero
var units: Node2D


func before_each() -> void:
	if not AssetDB.has_texture("ui/siege/castle/keep"):
		pending("needs the castle's art imported")
		return
	Rng.seed_run(7)
	map = WorldMap.new()
	map.generate(5, "dirt")
	units = add_child_autofree(Node2D.new())
	var castle: SiegeCastle = autofree(SiegeCastle.new())
	castle.setup(map, units)
	ground = map.siege_ground
	var at: Array = SiegeRules.read()["garrison"]["door"]
	door = map.siege_point(Vector2(at[0], at[1]))
	hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("sandro"))
	hero.set_process(false)
	hero.spellbook.set_process(false)
	hero.map = map


func _enemy(at: Vector2) -> Creature:
	var enemy: Creature = CREATURE.instantiate()
	units.add_child(enemy)
	enemy.launch(EnemyFactory.create(ContentFilter.creatures("castle")[0]), hero, null)
	enemy.set_process(false)
	enemy.move_to(at)
	return enemy


func test_a_crowd_inside_with_the_hero_never_climbs_the_keep() -> void:
	if ground == null:
		return
	hero.position = ground.nearest_open(door + Vector2(0, -130))
	var spots := ground.inside_points().filter(func(at: Vector2) -> bool:
		return at.distance_to(door + Vector2(0, 45)) < 90.0)
	var crowd: Array[Creature] = []
	for i in 30:
		crowd.append(_enemy(spots[i * spots.size() / 30]))
	var climbed := 0
	var reached := 0
	for frame in 300:
		GameClock._process(STEP)
		hero.hp = hero.max_hp()
		for enemy in crowd:
			enemy.tick(STEP)
			if enemy.behavior._climbing or enemy.behavior._hop_done >= 0.0:
				climbed += 1
	for enemy in crowd:
		if enemy.position.distance_to(hero.position) < 60.0:
			reached += 1
	assert_eq(climbed, 0, "nobody climbs or hops the keep")
	assert_gt(reached, 2, "the first of them come round to the Hero")


func test_one_shut_out_still_climbs_until_it_is_in() -> void:
	if ground == null:
		return
	hero.position = ground.nearest_open(door + Vector2(0, 45))
	var enemy := _enemy(ground.outside_point(door))
	assert_false(ground.both_inside(enemy.position, hero.position))
	enemy.behavior._climbing = true
	enemy.behavior._past_walls(enemy, enemy.position, STEP)
	assert_true(enemy.behavior._climbing, "a wall between them: it climbs on")
	enemy.move_to(ground.nearest_open(door + Vector2(0, -130)))
	enemy.behavior._past_walls(enemy, enemy.position, STEP)
	assert_false(enemy.behavior._climbing, "inside with the Hero: on foot again")


func test_a_push_ends_at_the_wall() -> void:
	if ground == null:
		return
	var outside := ground.outside_point(door)
	var pushed := ground.up_to_wall(outside, door)
	assert_false(ground.is_blocked(pushed), "in front of the wall, not in it")
	assert_false(ground.is_inside(pushed), "and not past it")
	assert_eq(ground.up_to_wall(outside, outside + Vector2(1, 0)), outside + Vector2(1, 0), "nothing in the way")


func test_one_held_on_its_way_round_is_not_jammed() -> void:
	if ground == null:
		return
	hero.position = ground.nearest_open(door + Vector2(0, 45))
	var enemy := _enemy(ground.outside_point(door))
	enemy.behavior._detour = true
	enemy.behavior._watch_jam(enemy, ground, STEP)
	assert_gt(enemy.behavior._steps_then, -1, "its pace is watched")
	# Held for five seconds: the clock runs on, its own steps don't.
	for frame in 150:
		GameClock._process(STEP)
	enemy.behavior._watch_jam(enemy, ground, STEP)
	assert_false(enemy.behavior._climbing, "held, not stuck")
	for frame in 90:
		enemy.behavior._watch_jam(enemy, ground, STEP)
	assert_true(enemy.behavior._climbing, "three seconds of walking and no nearer: stuck")


func test_a_shooter_held_by_the_keep_makes_its_post_where_it_is() -> void:
	if ground == null:
		return
	var garrison: SiegeGarrison = autofree(SiegeGarrison.new())
	garrison.rules = SiegeRules.read("castle")["garrison"]
	garrison.door = door
	hero.position = ground.outside_point(door)
	# Straight across the keep: from under it to its far side.
	var from := ground.nearest_open(door + Vector2(0, 45))
	var post := ground.nearest_open(door + Vector2(0, -130))
	var archer := _enemy(from)
	archer.behavior = GarrisonBehavior.new(garrison, ["ranged"], post)
	var behavior: GarrisonBehavior = archer.behavior
	for frame in 300:
		GameClock._process(STEP)
		archer.tick(STEP)
	assert_true(behavior.at_post(archer), "it stands at a post")
	assert_true(ground.is_inside(archer.position))
	assert_gt(archer.position.distance_to(post), 60.0, "one short of the keep, from which it shoots")
	# One with a clear way still goes all the way.
	var near := ground.nearest_open(from + Vector2(60, 20))
	var clear := _enemy(from)
	clear.behavior = GarrisonBehavior.new(garrison, ["ranged"], near)
	for frame in 300:
		GameClock._process(STEP)
		clear.tick(STEP)
	assert_eq(clear.behavior.post, near)
	assert_true(clear.behavior.at_post(clear))
