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


func test_past_its_levels_worth_the_castle_gives_a_share_of_its_experience() -> void:
	var cap: Dictionary = garrison.rules["xp_soft_cap"]
	var need := [1000.0]
	assert_eq(garrison.experience_left(700), 700, "all of it with no Hero to measure by")
	garrison.level_need = func() -> float: return need[0]
	var full := roundi(float(cap["levels"]) * 1000.0)
	assert_eq(garrison.experience_left(full - 100), full - 100, "in full up to the levels")
	assert_eq(garrison.experience_left(300), roundi(100 + 200 * float(cap["over"])), "over them only the share")
	var small := 0
	for i in 100:
		small += garrison.experience_left(3)
	assert_almost_eq(float(small), 300.0 * float(cap["over"]), 1.0, "parts of a point add up")
	# As much again at the share over, and then only the share of that share.
	garrison.experience_left(roundi(full / float(cap["over"])))
	var twice: float = garrison.experience_left(100000) / 100000.0
	assert_almost_eq(twice, pow(float(cap["over"]), 2.0), 0.0005)


func test_the_castles_experience_is_measured_by_the_heros_level() -> void:
	garrison.level_need = func() -> float: return 100.0
	garrison.experience_left(100)
	garrison.level_need = func() -> float: return 1000.0
	var left := float(garrison.rules["xp_soft_cap"]["levels"]) - 1.0
	assert_eq(garrison.experience_left(roundi(left * 1000.0)), roundi(left * 1000.0), "the rest of the levels at the new need")


func test_a_slain_defender_leaves_what_the_castle_still_gives() -> void:
	garrison.wake()
	var cap: Dictionary = garrison.rules["xp_soft_cap"]
	var worth := 0
	for creature in garrison.members():
		worth += creature.xp
	# Levels that take half of what they are worth.
	var need := worth / float(cap["levels"]) / 2.0
	garrison.level_need = func() -> float: return need
	var given := [0]
	var note := func(_id: String, _at: Vector2, xp: int) -> void: given[0] += xp
	Events.creature_died.connect(note)
	for creature in garrison.members().duplicate():
		creature.take_damage(creature.hp, true)
	Events.creature_died.disconnect(note)
	assert_gt(worth, 0)
	assert_almost_eq(float(given[0]), worth * (0.5 + 0.5 * float(cap["over"])), 1.5)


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


func test_infernos_hounds_stay_behind_the_walls_and_its_efreet_fly_over() -> void:
	var roles := {}
	for creature: Dictionary in JsonFile.load_dict("res://data/creatures_h3.json")["creatures"]:
		roles[creature["id"]] = GarrisonBehavior.role_for(creature["flags"])
	for id: String in ["hell_hound", "cerberus", "crystal_dragon"]:
		assert_eq(roles[id], GarrisonBehavior.WALKER, id)
	for id: String in ["efreeti", "efreet_sultan", "azure_dragon"]:
		assert_eq(roles[id], GarrisonBehavior.FLYER, id)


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


func test_a_place_pays_its_gold_once() -> void:
	Settings.difficulty = "hard"
	garrison.wake()
	var rule: Dictionary = garrison.rules["refresh"]["hard"]
	var size := garrison.members().size()
	# All of the first are slain, and those sent out meanwhile hold their places.
	for creature in garrison.members().duplicate():
		creature.vanish()
	var slain := garrison.guarded_value
	for i in size:
		garrison._send()
	Calendar.week = 5
	garrison.refresh()
	var paid := garrison.members().filter(func(creature: Creature) -> bool: return garrison.creature_value(creature) > 0.0)
	assert_eq(paid.size(), roundi((garrison.full_size() - size) * float(rule["grow"])), "only the Week's growth pays")
	assert_gt(garrison.guarded_value, slain)


func test_those_its_defenders_raised_fall_with_the_castle() -> void:
	garrison.wake()
	var risen: Creature = garrison.spawn.call(EnemyFactory.create(EnemyAbilities.raw_of("pikeman")), Vector2.ZERO)
	garrison.add_raised(risen)
	assert_does_not_have(garrison.members(), risen)
	var other: Creature = garrison.spawn.call(EnemyFactory.create(EnemyAbilities.raw_of("pikeman")), Vector2.ZERO)
	garrison.add_raised(other)
	# Fallen meanwhile and back from the pool as another creature.
	other.serial += 1000
	garrison.fall()
	assert_false(risen.is_alive())
	assert_true(other.is_alive(), "one taken back for something else is left alone")
	var late: Creature = garrison.spawn.call(EnemyFactory.create(EnemyAbilities.raw_of("pikeman")), Vector2.ZERO)
	garrison.add_raised(late)
	assert_false(late.is_alive(), "one raised as it fell goes too")


func test_the_towers_reloads_wait_while_tactics_holds_them() -> void:
	garrison._towers = [{"next": 5.0}, {"next": 7.0}] as Array[Dictionary]
	garrison._hold_towers(2.0)
	assert_eq(garrison._towers.map(func(tower: Dictionary) -> float: return tower["next"]), [7.0, 9.0])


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


# A defender at its post beside a Hero who stands in its reach, its first shot due.
func _shooter(id: String, shots: EnemyShots, hero: Hero) -> Creature:
	var creature: Creature = add_child_autofree(CREATURE.instantiate())
	creature.launch(EnemyFactory.create(EnemyAbilities.raw_of(id)), hero, null)
	creature.set_process(false)
	creature.move_to(hero.position + Vector2(150, 0))
	creature.shots = shots
	creature.behavior = GarrisonBehavior.new(garrison, creature.flags, creature.position)
	creature.behavior._first_shot_set = true
	return creature


func _hero_and_shots() -> Array:
	var hero: Hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("sandro"))
	hero.set_process(false)
	hero.spellbook.set_process(false)
	var shots: EnemyShots = add_child_autofree(EnemyShots.new())
	shots.setup(self)
	shots.set_process(false)
	return [hero, shots]


# Lets it shoot for so long, its art always at the climax; gives how many shots it let go.
func _shots_in(creature: Creature, shots: EnemyShots, seconds: float) -> int:
	var before := shots.in_flight()
	for step in roundi(seconds / 0.05):
		GameClock._elapsed += 0.05
		creature.sprite.play("idle")
		creature.behavior.update(creature, 0.05)
	return shots.in_flight() - before


func test_the_castles_shooters_shoot_with_their_abilities() -> void:
	var made := _hero_and_shots()
	var hero: Hero = made[0]
	var shots: EnemyShots = made[1]
	for id: String in ["archer", "magog", "lich", "power_lich"]:
		var creature := _shooter(id, shots, hero)
		assert_eq(_shots_in(creature, shots, 0.1), 1, id)
		var shot: Dictionary = shots._shots[-1]
		assert_eq(shot["shooter"], creature, "its own, so its abilities land and Air Shield answers it")
		assert_eq(shot["source"], "shot/%s/garrison" % id)
		assert_eq(shot["attack"], creature.attack)
		if id == "archer":
			assert_eq(shot["burst"], 0.0, "an Archer's shot has no burst")
		else:
			assert_gt(shot["burst"], 0.0, id + "'s bursts")
			assert_lt(shot["burst_share"], 1.0)


func test_the_castles_marksman_shoots_twice() -> void:
	var made := _hero_and_shots()
	var hero: Hero = made[0]
	var shots: EnemyShots = made[1]
	var seconds := float(EnemyAbilities.entry("double_shot")["gap"]) + 0.15
	assert_lt(seconds, float(CreatureBehavior.rules()["shoot_interval"]) / 2.0)
	assert_eq(_shots_in(_shooter("archer", shots, hero), shots, seconds), 1)
	for id: String in ["marksman", "grand_elf"]:
		assert_eq(_shots_in(_shooter(id, shots, hero), shots, seconds), 2, id)
	var blinded := _shooter("marksman", shots, hero)
	blinded.behavior._second_at = GameClock.now()
	blinded.behavior._next_attack = INF
	blinded.forget(1.0, 100.0)
	assert_eq(_shots_in(blinded, shots, seconds), 0, "none once it has forgotten its shots")


func test_a_castle_shot_keeps_to_the_heros_limits() -> void:
	var made := _hero_and_shots()
	var hero: Hero = made[0]
	var shots: EnemyShots = made[1]
	var lich := _shooter("lich", shots, hero)
	lich.damage = 100000.0
	lich.min_damage = 100000.0
	for i in 2:
		GameClock._elapsed += 5.0
		hero.hp = hero.max_hp()
		# Two at once: the second meets the safety the first one gave.
		for shot in 2:
			lich.behavior._shoot(lich)
			lich.sprite.play("idle")
			if not lich.behavior._pending.is_empty():
				lich.behavior._release(lich)
		while shots.in_flight() > 0:
			shots._process(0.02)
		assert_lt(hero.hp, hero.max_hp())
		assert_gte(hero.hp, hero.max_hp() - hero.most_blow() - 0.001, "no more than one shot may take")


func test_a_devil_sent_home_jumps_to_its_post_and_not_past_it() -> void:
	var hero: Hero = _hero_and_shots()[0]
	# The Hero far off, then right beside it.
	for to_hero: Vector2 in [Vector2(-3000, 0), Vector2(-30, 0)]:
		var devil: Creature = add_child_autofree(CREATURE.instantiate())
		devil.launch(EnemyFactory.create(EnemyAbilities.raw_of("devil")), hero, null)
		devil.set_process(false)
		if not Blink.can(devil.sprite):
			pending("needs the imported Devil art")
			return
		var from := hero.position - to_hero
		var post := from + Vector2(300, 0)
		devil.move_to(from)
		devil.speed = 1000.0
		devil.behavior = GarrisonBehavior.new(garrison, devil.flags, post)
		var furthest := from.x
		for step in 200:
			GameClock._elapsed += 0.05
			devil.behavior.update(devil, 0.05)
			if devil.sprite.current_group() in ["vanish", "appear"] and step % 5 == 4:
				devil.sprite._sprite.stop()
				devil.sprite._on_animation_finished()
			furthest = maxf(furthest, devil.position.x)
		assert_true(devil.behavior.at_post(devil), "home, with the Hero %s away" % to_hero)
		assert_lte(furthest, post.x + 1.0, "and never past it")


func test_a_devil_in_fear_beside_the_hero_jumps_away() -> void:
	var hero: Hero = _hero_and_shots()[0]
	var devil: Creature = add_child_autofree(CREATURE.instantiate())
	devil.launch(EnemyFactory.create(EnemyAbilities.raw_of("devil")), hero, null)
	devil.set_process(false)
	if not Blink.can(devil.sprite):
		pending("needs the imported Devil art")
		return
	devil.move_to(hero.position + Vector2(30, 0))
	# The first step only shoves it out of the Hero's space.
	devil.behavior.flee(devil, 0.05)
	var was := devil.position.distance_to(hero.position)
	for step in 40:
		GameClock._elapsed += 0.05
		devil.behavior.flee(devil, 0.05)
		if devil.sprite.current_group() in ["vanish", "appear"] and step % 5 == 4:
			devil.sprite._sprite.stop()
			devil.sprite._on_animation_finished()
	assert_gt(devil.position.distance_to(hero.position), was + 20.0)


func test_a_garrison_shooter_never_fires_farther_than_its_shot_flies() -> void:
	var garrison: SiegeGarrison = autofree(SiegeGarrison.new())
	garrison.rules = SiegeRules.read("castle")["garrison"].duplicate()
	var behavior := GarrisonBehavior.new(garrison, ["ranged"], Vector2.ZERO)
	for level in range(1, 8):
		var flight := CreatureBehavior.by_level("shot_speed", level) * float(CreatureBehavior.rules()["shot_lifetime"])
		assert_lte(behavior.shot_reach(level), flight, "level %d" % level)
	garrison.rules["shooter_reach"] = 0.0
	assert_almost_eq(behavior.shot_reach(1), CreatureBehavior.by_level("shoot_distance", 1), 0.001, "a short reach stays")
