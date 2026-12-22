extends GutTest
## Who holds the enemy castle: the low levels' limit, the refresh when the Hero
## comes back in a later Week, Impossible's start, and the highest flyers waiting.

const HERO := preload("res://scenes/hero.tscn")
const CREATURE := preload("res://scenes/creature.tscn")

var garrison: SiegeGarrison
var _week := 1
var _difficulty := ""


func before_each() -> void:
	_week = Calendar.week
	_difficulty = Settings.difficulty
	Rng.seed_run(7)
	Calendar.week = 1
	garrison = autofree(SiegeGarrison.new())
	garrison.rules = SiegeRules.read("castle")["garrison"]
	garrison.towns_share = 0.0
	garrison._town = "castle"
	garrison._posts = [Vector2.ZERO]
	garrison.spawn = func(stats: Dictionary, at: Vector2) -> Creature:
		var creature: Creature = add_child_autofree(CREATURE.instantiate())
		creature.launch(stats, null, null)
		creature.set_process(false)
		creature.move_to(at)
		return creature


func after_each() -> void:
	Calendar.week = _week
	Settings.difficulty = _difficulty


func _roster(top: int) -> Array:
	return ContentFilter.creatures("castle").filter(func(creature: Dictionary) -> bool:
		return not creature["upgraded"] and int(creature["level"]) <= top)


func _low_share(top: int) -> float:
	var roster := _roster(top)
	var weights := garrison._weights(roster)
	var low := 0.0
	var all := 0.0
	for i in roster.size():
		all += weights[i]
		if int(roster[i]["level"]) <= int(garrison.rules["low_share"]["up_to_level"]):
			low += weights[i]
	return low / all


func test_low_levels_keep_to_their_share() -> void:
	var most: Dictionary = garrison.rules["low_share"]["by_difficulty"]
	Settings.difficulty = "easy"
	var free := _low_share(4)
	for id: String in most:
		Settings.difficulty = id
		assert_lte(_low_share(4), float(most[id]) + 0.0001, id)
		assert_lte(_low_share(4), free, id + ": never more than without a limit")
	Settings.difficulty = "hard"
	assert_almost_eq(_low_share(2), 1.0, 0.0001, "none higher yet: left as they are")


func test_impossible_starts_bigger_and_with_every_level() -> void:
	Settings.difficulty = "impossible"
	var size := garrison.full_size()
	assert_eq(garrison.top_level(), 7)
	garrison.wake()
	assert_eq(garrison.members().size(), size)
	for level in range(1, 8):
		assert_true(garrison.members().any(func(creature: Creature) -> bool: return creature.level == level),
				"level %d stands in the keep from the first Week" % level)
	garrison.rules = garrison.rules.duplicate(true)
	garrison.rules.erase("start_by_difficulty")
	assert_lt(garrison.full_size(), size)


func test_back_in_a_later_week_the_weakest_give_way_and_the_slain_stay_dead() -> void:
	Settings.difficulty = "hard"
	garrison.wake()
	var size := garrison.full_size()
	for i in 10:
		garrison.members()[0].vanish()
	var left := garrison.members().duplicate()
	garrison.refresh()
	assert_eq(garrison.members(), left as Array[Creature], "the same Week: nothing changes")
	Calendar.week = 5
	var grown := garrison.full_size() - size
	garrison.refresh()
	assert_eq(garrison.members().size(), left.size() + grown, "the Week's growth joins, the slain don't come back")
	assert_eq(garrison.members().filter(func(creature: Creature) -> bool: return creature in left).size(), 0)
	assert_true(garrison.members().any(func(creature: Creature) -> bool: return creature.level == garrison.top_level()))


func test_normal_swaps_half_and_easy_none() -> void:
	Settings.difficulty = "normal"
	garrison.wake()
	var first := garrison.members().duplicate()
	Calendar.week = 5
	garrison.refresh()
	assert_eq(garrison.members().size(), first.size(), "no growth on Normal")
	assert_eq(garrison.members().filter(func(creature: Creature) -> bool: return creature in first).size(),
			first.size() - roundi(first.size() * 0.5))
	Settings.difficulty = "easy"
	first = garrison.members().duplicate()
	Calendar.week = 6
	garrison.refresh()
	assert_eq(garrison.members(), first as Array[Creature])


func test_the_highest_flyers_wait_for_a_breach() -> void:
	if not AssetDB.has_texture("ui/siege/castle/keep"):
		pending("needs the castle's art imported")
		return
	SiegeRules.town_choice = "castle"
	var map := WorldMap.new()
	map.generate(5, "dirt")
	var castle: SiegeCastle = autofree(SiegeCastle.new())
	castle.setup(map, autofree(Node2D.new()))
	SiegeRules.town_choice = ""
	var hero: Hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("sandro"))
	hero.set_process(false)
	garrison._map = map
	garrison._hero = hero
	garrison._box = Rect2(map.siege_point(Vector2(399, 24)), Vector2(802, 570))
	hero.position = garrison._box.position + Vector2(-60, 285)
	var angel: Creature = add_child_autofree(CREATURE.instantiate())
	angel.set_process(false)
	angel.level = 7
	assert_false(garrison.engaged(angel, GarrisonBehavior.FLYER), "sealed: it waits")
	angel.level = 3
	assert_true(garrison.engaged(angel, GarrisonBehavior.FLYER), "a Griffin comes out")
	angel.level = 7
	map.siege_ground.set_open("gate_west", true)
	assert_true(garrison.engaged(angel, GarrisonBehavior.FLYER), "breached: it comes")
	map.siege_ground.set_open("gate_west", false)
	hero.position = map.siege_ground.inside_points()[0]
	assert_true(garrison.engaged(angel, GarrisonBehavior.FLYER), "the Hero inside: it fights")


func test_the_gold_goes_by_the_garrison_between_its_least_and_most() -> void:
	var rules := SiegeRules.read("castle")
	var most_at := float(rules["reward"]["full_gold_at"])
	assert_eq(SiegeRules.gold_for(rules, 0.0), 500, "the least, scaled to the game's Gold")
	assert_eq(SiegeRules.gold_for(rules, most_at * 2.0 / 3.0), 1000)
	assert_eq(SiegeRules.gold_for(rules, most_at), 1500, "the most on Normal")
	assert_eq(SiegeRules.gold_for(rules, most_at * 9.0), 1500, "never more")
	rules["reward"].erase("gold")
	assert_eq(SiegeRules.gold_for(rules, most_at), 0)


func test_the_slain_count_for_the_gold_and_reinforcements_do_not() -> void:
	Settings.difficulty = "hard"
	garrison.wake()
	var first := garrison.guarded_value
	assert_gt(first, 0.0)
	for i in 5:
		garrison.members()[0].vanish()
	assert_eq(garrison.guarded_value, first, "slain or not")
	garrison._send()
	assert_eq(garrison.guarded_value, first, "one sent out during the siege adds nothing")
	Calendar.week = 5
	garrison.refresh()
	assert_gt(garrison.guarded_value, first, "the later Week's defenders do")


func test_nobody_rises_when_the_castle_falls() -> void:
	garrison._town = "conflux"
	for i in 20:
		var phoenix: Creature = garrison.spawn.call(EnemyFactory.create(EnemyAbilities.raw_of("phoenix")), Vector2(i * 10, 0))
		assert_has(phoenix.abilities, "rebirth")
		phoenix.serial = i + 1
		phoenix.behavior = GarrisonBehavior.new(garrison, phoenix.flags, phoenix.position)
		garrison._members.append(phoenix)
	var standing := garrison.members().duplicate()
	assert_eq(standing.size(), 20)
	garrison.fall()
	assert_eq(standing.filter(func(creature: Creature) -> bool: return creature.is_alive()).size(), 0)
