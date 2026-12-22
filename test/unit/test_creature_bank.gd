extends GutTest
## Creature banks (the Griffin Conservatory): the guard is one large stack whose
## count drops as it loses creatures, leashed to the bank, and the bank can be
## taken only once the guard is beaten.

const HERO := preload("res://scenes/hero.tscn")
const CREATURE := preload("res://scenes/creature.tscn")
const BANK := preload("res://scripts/map_objects/behaviors/creature_bank.gd")

var hero: Hero
var allies: AllyManager
var manager: MapObjectManager
var announced: Array[String] = []


func before_each() -> void:
	Rng.seed_run(3)
	announced.clear()
	hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("sandro"))
	hero.set_process(false)
	hero.spellbook.set_process(false)
	var world: Node2D = add_child_autofree(Node2D.new())
	allies = add_child_autofree(AllyManager.new())
	allies.setup(hero, world)
	manager = add_child_autofree(MapObjectManager.new())
	manager.spawn = _spawn
	manager.announce = func(text: String) -> void: announced.append(text)
	manager.setup(hero, world, allies, null, null)
	manager.set_process(false)


func test_the_level_follows_homm3s_chances() -> void:
	var effect: Dictionary = MapObjectManager.find("griffin_conservatory")["effect"]
	assert_eq(BANK.level_for(effect, 0.0), 0)
	assert_eq(BANK.level_for(effect, 0.35), 1)
	assert_eq(BANK.level_for(effect, 0.65), 2)
	assert_eq(BANK.level_for(effect, 0.95), 3)


func test_guard_counts_are_homm3s_scaled_down() -> void:
	var bank_rules := {"guard_scale": 0.3}
	assert_eq(BANK.guard_count({"guards": 50}, bank_rules), 15)
	assert_eq(BANK.guard_count({"guards": 200}, bank_rules), 60)
	assert_eq(BANK.guard_count({"guards": 1}, {"guard_scale": 0.01}), 1, "never none")


func test_guards_grow_each_week() -> void:
	var bank_rules := {"guard_scale": 0.3, "guard_growth_per_week": 0.5}
	assert_eq(BANK.guard_count({"guards": 100}, bank_rules, 1), 30)
	assert_eq(BANK.guard_count({"guards": 100}, bank_rules, 3), 60)


func test_higher_difficulties_grow_faster_and_reach_further() -> void:
	var bank_rules := {"guard_scale": 0.3, "guard_growth_per_week": 0.5, "wake": 200.0, "leash": 500.0,
			"damage_per_guard": 0.1, "by_difficulty": {"hard": {"growth": 2.0, "reach": 1.5, "damage": 1.2}}}
	assert_eq(BANK.for_difficulty(bank_rules, "normal"), bank_rules, "not listed: unchanged")
	var hard: Dictionary = BANK.for_difficulty(bank_rules, "hard")
	assert_eq(BANK.guard_count({"guards": 100}, hard, 3), 90)
	assert_eq(float(hard["wake"]), 300.0)
	assert_eq(float(hard["leash"]), 750.0)
	assert_almost_eq(float(hard["damage_per_guard"]), 0.12, 0.0001)
	assert_eq(float(bank_rules["wake"]), 200.0, "the rules themselves untouched")
	var real: Dictionary = JsonFile.load_dict("res://data/map_objects.json")["rules"]["bank"]
	var weeks := ["easy", "normal", "hard", "expert", "impossible"].map(
			func(id: String) -> float: return float(BANK.for_difficulty(real, id)["guard_growth_per_week"]))
	for i in range(1, weeks.size()):
		assert_gt(weeks[i], weeks[i - 1], "growth rises with the difficulty")


func test_the_guard_is_one_large_stack_whose_count_drops_as_creatures_die() -> void:
	var site := _bank(0)
	var guard: Creature = manager.behavior_of(site).spawn_guard(site)
	assert_not_null(guard)
	assert_eq(guard.stack_size, 15)
	assert_eq(guard.stack_count(), 15)
	assert_eq(guard._count_box.count_text(), "15")
	var single := EnemyFactory.create(_raw("griffin"))
	assert_almost_eq(guard.max_hp, single["hit_points"] * 15, 0.01)
	var one: Creature = _spawn(single, Vector2.ZERO)
	var bank_scale := float(manager.rules()["bank"]["scale"])
	assert_almost_eq(guard.sprite.scale.x, one.sprite.scale.x * bank_scale, 0.001, "drawn larger than one creature")
	var each := guard.max_hp / 15
	guard.take_damage(each * 2.5)
	assert_eq(guard.stack_count(), 13, "two dead, the third hurt")
	assert_eq(guard._count_box.count_text(), "13")
	guard.heal_top()
	assert_eq(guard.stack_count(), 13, "the dead stay dead")
	assert_almost_eq(guard.hp, each * 13, 0.01, "the top creature heals")


func test_no_blow_or_moment_takes_a_guard_out_at_once() -> void:
	GameClock._elapsed = 100.0
	var site := _bank(0)
	var guard: Creature = manager.behavior_of(site).spawn_guard(site)
	var burst: Dictionary = manager.rules()["bank"]["burst_guard"]
	var share := BANK.burst_share(burst, guard.level, 0)
	assert_almost_eq(guard.burst_share, share, 0.0001)
	guard.take_damage(guard.max_hp * 10.0)
	assert_true(guard.is_alive(), "a blow ten times its Hit Points")
	assert_almost_eq(guard.hp, guard.max_hp * (1.0 - share), 0.01, "it lost its share")
	for i in 20:
		guard.take_damage(guard.max_hp)
	assert_almost_eq(guard.hp, guard.max_hp * (1.0 - share), 0.01, "more blows in the window land nothing")
	GameClock._elapsed += float(burst["window"])
	guard.take_damage(guard.max_hp * 0.01)
	assert_almost_eq(guard.hp, guard.max_hp * (0.99 - share), 0.01, "the next window lands again")
	guard.take_damage(guard.hp, true)
	assert_false(guard.is_alive(), "a whole blow (the console) still kills")
	var one: Creature = _spawn(EnemyFactory.create(_raw("griffin")), Vector2.ZERO)
	assert_eq(one.burst_share, 0.0, "creatures outside banks have no limit")
	GameClock.reset()


func test_higher_creatures_and_bank_levels_are_harder_to_burst() -> void:
	var burst: Dictionary = manager.rules()["bank"]["burst_guard"]
	assert_lt(BANK.burst_share(burst, 7, 0), BANK.burst_share(burst, 1, 0), "a higher creature")
	assert_lt(BANK.burst_share(burst, 3, 3), BANK.burst_share(burst, 3, 0), "a higher bank level")
	assert_eq(BANK.burst_share({"share": [0.2, 0.2, 0.2, 0.2, 0.2, 0.2, 0.2], "bank_level_cut": 0.5, "least": 0.1}, 7, 3),
			0.1, "never below least")


func test_a_pooled_creature_used_again_is_a_single_creature() -> void:
	var guard: Creature = add_child_autofree(CREATURE.instantiate())
	guard.launch(EnemyFactory.create(_raw("griffin")), hero, null)
	guard.make_stack(10)
	guard.launch(EnemyFactory.create(_raw("griffin")), hero, null)
	assert_eq(guard.stack_size, 0)
	assert_eq(guard.stack_count(), 1)
	assert_false(guard._count_box.visible)


func test_a_guard_out_fighting_grows_only_once_home() -> void:
	var week := Calendar.week
	var bank_rules: Dictionary = manager.rules()["bank"]
	var site := _bank(0)
	var bank: Variant = manager.behavior_of(site)
	var guard: Creature = bank.spawn_guard(site)
	var behavior := guard.behavior as BankGuardBehavior
	var count := guard.stack_count()
	var blow := guard.damage
	hero.position = site.position + Vector2(float(bank_rules["wake"]) - 20.0, 0.0)
	guard._process(0.1)
	assert_true(behavior.awake)
	Calendar.week = week + 2
	bank.update(site, false, 0.1)
	assert_eq(guard.stack_count(), count, "a new Week in the middle of the fight")
	assert_eq(guard.damage, blow)
	hero.position = site.position + Vector2(float(bank_rules["leash"]) + 2000.0, 0.0)
	for i in 100:
		guard._process(0.1)
	assert_true(behavior.at_post(guard))
	bank.update(site, false, 0.1)
	assert_gt(guard.stack_count(), count, "at its post again")
	assert_gt(guard.damage, blow, "its blow grows with it at once")
	Calendar.week = week


func test_a_guard_home_for_a_moment_in_a_fight_does_not_grow() -> void:
	var week := Calendar.week
	var show := float(manager.rules()["bank"]["show"])
	var site := _bank(0, "dragon_utopia")
	var bank: Variant = manager.behavior_of(site)
	var guard: Creature = bank.spawn_guard(site)
	var behavior := guard.behavior as BankGuardBehavior
	var count := guard.stack_count()
	hero.position = site.position + Vector2(100.0, 0.0)
	guard._process(0.1)
	bank.update(site, false, 0.1)
	hero.position = site.position + Vector2(show - 50.0, 0.0)
	for i in 100:
		guard._process(0.1)
	assert_true(behavior.at_post(guard) and not behavior.awake, "a lull: asleep at its post")
	Calendar.week = week + 1
	bank.update(site, false, 0.1)
	assert_eq(guard.stack_count(), count, "the Hero still in sight")
	hero.position = site.position + Vector2(show + 50.0, 0.0)
	bank.update(site, false, 0.1)
	assert_gt(guard.stack_count(), count, "once the Hero is gone")
	Calendar.week = week


func test_small_banks_start_higher_on_expert_and_impossible() -> void:
	var cache: Dictionary = MapObjectManager.find("imp_cache")["effect"]
	var worth := {}
	for difficulty: String in ["hard", "expert", "impossible"]:
		var bank_rules: Dictionary = BANK.for_difficulty(manager.rules()["bank"], difficulty)
		worth[difficulty] = BANK.guard_stacks(cache, cache["levels"][0], false, bank_rules)[0][1] \
				* EnemyFactory.stack_cost(_raw(cache["guard"]), 1)
		if difficulty != "hard":
			assert_gte(worth[difficulty], BANK.least_start(0, bank_rules, 1), difficulty)
			assert_gt(BANK.least_start(3, bank_rules, 1), BANK.least_start(0, bank_rules, 1), "more at higher bank levels")
	assert_gt(worth["expert"], worth["hard"])
	assert_gt(worth["impossible"], worth["expert"])


func test_the_guard_wakes_near_the_bank_and_goes_home_to_heal_past_the_leash() -> void:
	var bank_rules: Dictionary = manager.rules()["bank"]
	var site := _bank(0)
	hero.position = site.position + Vector2(float(bank_rules["wake"]) + 200.0, 0.0)
	var guard: Creature = manager.behavior_of(site).spawn_guard(site)
	var behavior := guard.behavior as BankGuardBehavior
	var post := guard.position
	guard._process(0.1)
	assert_false(behavior.awake, "asleep while the Hero is beyond wake")
	assert_eq(guard.position, post)
	assert_false(guard in SpatialGrid.all(), "out of reach of spells and allies while asleep")
	hero.position = site.position + Vector2(float(bank_rules["wake"]) - 20.0, 0.0)
	guard._process(0.1)
	assert_true(behavior.awake)
	assert_true(guard in SpatialGrid.all(), "in reach once awake")
	for i in 30:
		guard._process(0.1)
	assert_ne(guard.position, post, "out after the Hero")
	guard.take_damage(guard.max_hp / 15 * 3.5)
	# No frames pass here, so the blow it was striking (which the hit no longer
	# cuts short) is played out by hand, or it would stand mid-blow for good.
	guard.sprite._sprite.stop()
	guard.sprite._on_animation_finished()
	hero.position = site.position + Vector2(float(bank_rules["leash"]) + 50.0, 0.0)
	for i in 300:
		guard._process(0.1)
	assert_false(behavior.awake)
	assert_true(behavior.at_post(guard), "back at its post")
	assert_eq(guard.stack_count(), 12)
	assert_almost_eq(guard.hp, guard.max_hp / 15 * 12, 0.01, "its top creature healed")


func test_the_guards_blows_grow_with_the_creatures_left_by_less_and_less() -> void:
	assert_eq(BankGuardBehavior.damage_mult(1, 0.1, 3.0), 1.0)
	assert_almost_eq(BankGuardBehavior.damage_mult(2, 0.1, 3.0), 1.0 + 2.0 * (1.0 - exp(-0.05)), 0.0001)
	var mults: Array[float] = []
	for count: int in [1, 15, 30, 60, 200]:
		mults.append(BankGuardBehavior.damage_mult(count, 0.1, 3.0))
	for i in range(1, mults.size()):
		assert_gt(mults[i], mults[i - 1], "more creatures, harder blows")
		assert_lt(mults[i], 3.0, "never past the most")
	assert_lt(mults[3] - mults[2], mults[2] - mults[1], "each more adds less")
	assert_eq(BankGuardBehavior.damage_mult(60, 0.1, 1.0), 1.0, "a most of 1 never grows")
	var bank_rules: Dictionary = manager.rules()["bank"]
	var mult := func(count: int) -> float:
		return BankGuardBehavior.damage_mult(count, bank_rules["damage_per_guard"], bank_rules["damage_max_mult"])
	var site := _bank(0)
	var guard: Creature = manager.behavior_of(site).spawn_guard(site)
	var one := float(EnemyFactory.create(_raw("griffin"))["damage"])
	assert_almost_eq(guard.damage, one * mult.call(15), 0.001)
	guard.take_damage(guard.max_hp / 15 * 10, true)
	guard._process(0.01)
	assert_almost_eq(guard.damage, one * mult.call(5), 0.001, "five left")


func test_the_guard_is_kept_out_of_diplomacy_like_a_boss() -> void:
	var site := _bank(0)
	var guard: Creature = manager.behavior_of(site).spawn_guard(site)
	assert_true(guard.is_boss)
	assert_false((autofree(Diplomacy.new()) as Diplomacy).may_join(guard, 7))


func test_the_guard_is_worth_one_creatures_experience() -> void:
	var site := _bank(3)
	var guard: Creature = manager.behavior_of(site).spawn_guard(site)
	assert_gt(guard.stack_size, 1)
	assert_eq(guard.xp, int(EnemyFactory.create(_raw("griffin"))["xp"]))


func test_the_bank_is_taken_only_once_its_guard_is_beaten() -> void:
	var site := _bank(1)
	var behavior := manager.behavior_of(site)
	var guard: Creature = behavior.spawn_guard(site)
	behavior.update(site, true, 0.1)
	assert_false(site.used)
	assert_eq(announced.size(), 1, "it says it is guarded")
	assert_eq(behavior.visit(site), {}, "no window while the guard stands")
	guard.take_damage(guard.hp, true)
	assert_true(site.state["beaten"])
	var request := behavior.visit(site)
	assert_true(site.used)
	assert_eq(request["caption"], "2 Angels")
	assert_eq(allies.week_guests().size(), 2)
	assert_eq(allies.week_guests()[0].creature_id, "angel")


func test_angels_stay_past_dawn_and_leave_a_week_later() -> void:
	var raw := _raw("angel")
	allies.add_week_guest(raw, Vector2.ZERO, 1.0)
	var army := allies.all().size()
	assert_eq(allies.week_guests().size(), 1)
	assert_eq(allies.guests().size(), 0, "not one of Diplomacy's")
	assert_eq(allies.all().size(), army, "no army slot taken")
	allies.dismiss_guests(0.5)
	assert_eq(allies.week_guests().size(), 1, "Diplomacy's dawn leaves them")
	Events.week_started.emit(Calendar.week + 1)
	assert_eq(allies.week_guests().size(), 1, "a new Week doesn't send them off")
	Events.day_started.emit(Calendar.day + Calendar.DAYS_PER_WEEK - 1)
	assert_eq(allies.week_guests().size(), 1, "still there on the sixth Day after")
	Events.day_started.emit(Calendar.day + Calendar.DAYS_PER_WEEK)
	assert_eq(allies.week_guests().size(), 0)


func test_every_bank_has_its_guards_and_its_reward() -> void:
	var banks := MapObjectManager.entries().filter(func(entry: Dictionary) -> bool:
		return entry["effect"]["type"] == "creature_bank")
	assert_eq(banks.map(func(entry: Dictionary) -> String: return entry["id"]),
			["griffin_conservatory", "cyclops_stockpile", "dwarven_treasury", "dragon_fly_hive", "imp_cache",
			"medusa_stores", "naga_bank", "crypt", "shipwreck", "derelict_ship", "dragon_utopia"])
	var bank_rules: Dictionary = manager.rules()["bank"]
	for entry: Dictionary in banks:
		var effect: Dictionary = entry["effect"]
		assert_eq(BANK.problems(effect), PackedStringArray(), entry["id"])
		for level: Dictionary in effect["levels"]:
			for upgraded: bool in [false, effect.has("upgraded_guard")]:
				for stack: Array in BANK.guard_stacks(effect, level, upgraded, bank_rules):
					assert_false(_raw(stack[0]).is_empty(), "%s's guard %s" % [entry["id"], stack[0]])
					assert_gt(stack[1], 0)


func test_a_level_needs_a_reward_and_reward_creatures_need_a_creature() -> void:
	var effect := {"levels": [{"chance": 1.0, "guards": 10}], "guard": "dwarf", "text": "", "guarded_text": ""}
	assert_true("levels: each needs 'reward', 'resources' or 'artifacts'" in BANK.problems(effect))
	effect["levels"] = [{"chance": 1.0, "guards": 10, "reward": 2}]
	assert_true("levels: 'reward' needs 'reward_creature'" in BANK.problems(effect))
	effect["levels"] = [{"chance": 1.0, "guards": 10, "resources": {"gold": 100}}]
	assert_eq(BANK.problems(effect), PackedStringArray(), "resources alone are a reward")
	effect["levels"] = [{"chance": 1.0, "guards": 10, "artifacts": {"relic": 1}}]
	assert_eq(BANK.problems(effect), PackedStringArray(), "and so are artifacts")
	effect["levels"] = [{"chance": 1.0, "guards": 10, "stacks": {"dwarf": 2}, "resources": {"gold": 100}}]
	assert_true("levels: each needs 'guards' or 'stacks', not both" in BANK.problems(effect))
	effect["levels"] = [{"chance": 1.0, "resources": {"gold": 100}}]
	assert_true("levels: each needs 'guards' or 'stacks', not both" in BANK.problems(effect))
	effect.erase("guard")
	effect["levels"] = [{"chance": 1.0, "stacks": {"dwarf": 2}, "resources": {"gold": 100}}]
	assert_eq(BANK.problems(effect), PackedStringArray(), "a mixed guard needs no 'guard'")
	effect["levels"] = [{"chance": 1.0, "guards": 10, "resources": {"gold": 100}}]
	assert_true("levels: 'guards' needs 'guard'" in BANK.problems(effect))


func test_a_crypts_mixed_guard_stands_around_it_and_all_must_be_beaten() -> void:
	var kept := KeptResources.new()
	kept.set_process(false)
	manager.resources = add_child_autofree(kept)
	var given: Array[String] = []
	manager.give_artifact = func(artifact_class: String, _at: Vector2, _place: String) -> bool:
		given.append(artifact_class)
		return true
	var site := _bank(2, "crypt")
	var behavior := manager.behavior_of(site)
	var first: Creature = behavior.spawn_guard(site)
	var guards: Array = site.state["guards"].duplicate()
	assert_eq(guards.map(func(guard: Creature) -> String: return guard.creature_id),
			["skeleton", "walking_dead", "wight", "vampire"])
	assert_eq(guards.map(func(guard: Creature) -> int: return guard.stack_count()), [6, 6, 3, 2],
			"HoMM3's 20, 20, 10 and 5, scaled down")
	assert_eq(first, guards[0])
	var middle := site.position - Vector2(0.0, float(site.entry["size"][1]) * 32.0 / 2.0)
	# Four stacks stand at the four corners: front left, back left, back right, front right.
	var sides := [Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1)]
	for i in guards.size():
		var guard: Creature = guards[i]
		assert_eq((guard.position - middle).sign(), sides[i], "around the bank, one at each corner")
		assert_true(MapObjectManager.tiles_off(site, guard.position, 32.0) > 0, "off the bank's ground")
	for i in 3:
		guards[i].take_damage(guards[i].hp, true)
		assert_false(site.state.get("beaten", false), "guarded while a stack stands")
		assert_eq(site.state["guard"], guards[i + 1], "the next one standing")
	assert_eq(behavior.visit(site), {})
	guards[3].take_damage(guards[3].hp, true)
	assert_true(site.state["beaten"])
	var request := behavior.visit(site)
	assert_true(site.used)
	assert_eq(kept.gained, {"gold": 250}, "HoMM3's 2500, a tenth")
	assert_eq(request["rewards"], [{"icon": "ui/resource/gold", "caption": "250"}])
	assert_eq(given, ["treasure"] as Array[String])


func test_a_utopia_has_five_times_homm3s_dragons_and_gives_its_artifacts() -> void:
	var given: Array[String] = []
	var places: Array = []
	manager.give_artifact = func(artifact_class: String, _at: Vector2, place: String) -> bool:
		given.append(artifact_class)
		if not place in places:
			places.append(place)
		return true
	var site := _bank(1, "dragon_utopia")
	manager.behavior_of(site).spawn_guard(site)
	var guards: Array = site.state["guards"].duplicate()
	assert_eq(guards.map(func(guard: Creature) -> String: return guard.creature_id),
			["green_dragon", "red_dragon", "gold_dragon", "black_dragon"])
	assert_eq(guards.map(func(guard: Creature) -> int: return guard.stack_count()), [40, 30, 15, 10])
	for guard: Creature in guards:
		guard.take_damage(guard.hp, true)
	manager.behavior_of(site).visit(site)
	assert_eq(given, ["minor", "major", "relic", "relic"] as Array[String])
	assert_eq(places, ["dragon_utopia"], "it says where they come from, for those found only there")


func test_a_utopias_dragons_turn_home_sooner_unless_they_keep_being_hurt() -> void:
	var bank_rules: Dictionary = manager.rules()["bank"]
	var tight := float(MapObjectManager.find("dragon_utopia")["effect"]["tight_leash"])
	assert_lt(tight, float(bank_rules["leash"]))
	var site := _bank(0, "dragon_utopia")
	hero.position = site.position + Vector2(float(bank_rules["wake"]) - 20.0, 0.0)
	var guard: Creature = manager.behavior_of(site).spawn_guard(site)
	var behavior := guard.behavior as BankGuardBehavior
	guard._process(0.1)
	assert_true(behavior.awake)
	assert_eq(behavior.leash(), tight, "unhurt: the tight leash")
	guard.take_damage(1.0)
	hero.position = site.position + Vector2(tight + 40.0, 0.0)
	guard._process(0.1)
	var effect: Dictionary = MapObjectManager.find("dragon_utopia")["effect"]
	assert_eq(behavior.leash(), float(effect["hurt_leash"]), "just hurt: the loose leash")
	assert_gt(float(effect["hurt_leash"]), float(bank_rules["leash"]))
	assert_true(behavior.awake, "still after the Hero past the tight leash")
	hero.position = site.position + Vector2(float(bank_rules["leash"]) + 40.0, 0.0)
	guard._process(0.1)
	assert_true(behavior.awake, "and past the usual leash while it is being hurt")
	behavior._hurt_at -= float(effect["tight_leash_hold"]) + 0.1
	guard._process(0.1)
	assert_false(behavior.awake, "left alone, it turns home")
	var griffin := _bank(0)
	var other: Creature = manager.behavior_of(griffin).spawn_guard(griffin)
	assert_eq((other.behavior as BankGuardBehavior).leash(), float(bank_rules["leash"]), "other banks keep the full leash")


func test_a_utopias_dragons_shrug_off_most_slowing_and_more_on_impossible_plus() -> void:
	var effect: Dictionary = MapObjectManager.find("dragon_utopia")["effect"]
	var plain := float(BANK.slow_resist(effect, 0))
	assert_gt(plain, CreatureBehavior.by_level("slow_resist", 7), "more than a level 7 creature's own")
	assert_gt(BANK.slow_resist(effect, 11), plain, "more on Impossible+")
	assert_almost_eq(float(BANK.slow_resist(effect, 100)), float(effect["slow_resist_max"]), 0.0001, "never past the most")
	assert_eq(BANK.slow_resist({}, 5), 0.0, "other banks' guards resist by level alone")
	var site := _bank(0, "dragon_utopia")
	var guard: Creature = manager.behavior_of(site).spawn_guard(site)
	assert_almost_eq(guard.slow_resist_floor, plain, 0.0001)
	guard.apply_speed_effect("test", -0.5, 5.0)
	assert_almost_eq(guard.speed_mult(), 1.0 - 0.5 * (1.0 - plain), 0.0001, "half as slow is slowed far less")
	var griffin := _bank(0)
	var other: Creature = manager.behavior_of(griffin).spawn_guard(griffin)
	assert_eq(other.slow_resist_floor, 0.0)


func test_a_utopia_is_laid_only_on_impossible() -> void:
	assert_eq(MapObjectManager.find("dragon_utopia")["difficulties"], ["impossible"])
	var before := Settings.difficulty
	var laid := {}
	for difficulty: String in ["normal", "impossible"]:
		Settings.difficulty = difficulty
		var other: MapObjectManager = add_child_autofree(MapObjectManager.new())
		other.setup(hero, add_child_autofree(Node2D.new()), allies, null, null)
		other.set_process(false)
		laid[difficulty] = other._entries.any(func(entry: Dictionary) -> bool: return entry["id"] == "dragon_utopia")
	Settings.difficulty = before
	assert_eq(laid, {"normal": false, "impossible": true})


func test_the_ships_have_one_kind_of_guard_never_upgraded_and_are_not_laid() -> void:
	var bank_rules: Dictionary = manager.rules()["bank"]
	var expected := {"shipwreck": ["wight", 3], "derelict_ship": ["water_elemental", 6]}
	for id: String in expected:
		var effect: Dictionary = MapObjectManager.find(id)["effect"]
		assert_eq(BANK.guard_stacks(effect, effect["levels"][0], false, bank_rules), [expected[id]], id)
		var site := manager.place(MapObjectManager.find(id), Vector2(600, 0))
		manager.behavior_of(site).state_defaults(site)
		assert_false(site.state["upgraded"], id)
		assert_eq(int(MapObjectManager.find(id)["count"]), 0, id + " is switched off")


func test_a_treasury_gives_its_levels_resources_and_shows_them_in_a_row() -> void:
	var kept := KeptResources.new()
	kept.set_process(false)
	manager.resources = add_child_autofree(kept)
	var site := _bank(0, "dwarven_treasury")
	var behavior := manager.behavior_of(site)
	var guard: Creature = behavior.spawn_guard(site)
	assert_eq(guard.creature_id, "dwarf")
	assert_eq(guard.stack_count(), 15, "HoMM3's 50 Dwarves, scaled down")
	guard.take_damage(guard.hp, true)
	var request := behavior.visit(site)
	assert_true(site.used)
	assert_eq(kept.gained, {"crystal": 2, "gold": 250}, "HoMM3's level 1 Treasury, its gold a tenth")
	assert_eq(request["rewards"], [{"icon": "ui/resource/crystal", "caption": "2"}, {"icon": "ui/resource/gold", "caption": "250"}])
	assert_eq(request["icon"], "", "no creatures")
	assert_eq(allies.week_guests().size(), 0)


func test_a_stockpile_gives_six_resources() -> void:
	var kept := KeptResources.new()
	kept.set_process(false)
	manager.resources = add_child_autofree(kept)
	var site := _bank(3, "cyclops_stockpile")
	var guard: Creature = manager.behavior_of(site).spawn_guard(site)
	assert_true("ranged" in guard.flags, "Cyclopes throw rocks")
	guard.take_damage(guard.hp, true)
	manager.behavior_of(site).visit(site)
	assert_eq(kept.gained, {"wood": 10, "mercury": 10, "ore": 10, "sulfur": 10, "crystal": 10, "gems": 10})


func test_imps_medusae_and_nagas_guard_their_banks_for_resources_and_a_tenth_of_the_gold() -> void:
	var kept := KeptResources.new()
	kept.set_process(false)
	manager.resources = add_child_autofree(kept)
	var expected := {"imp_cache": ["imp", 30, {"mercury": 2, "gold": 100}],
			"medusa_stores": ["medusa", 6, {"sulfur": 5, "gold": 200}],
			"naga_bank": ["naga", 3, {"gems": 8, "gold": 400}]}
	for id: String in expected:
		kept.gained.clear()
		var site := _bank(0, id)
		var guard: Creature = manager.behavior_of(site).spawn_guard(site)
		assert_eq(guard.creature_id, expected[id][0], id)
		assert_eq(guard.stack_count(), expected[id][1], id + ": HoMM3's level 1 guards, scaled down")
		guard.take_damage(guard.hp, true)
		manager.behavior_of(site).visit(site)
		assert_eq(kept.gained, expected[id][2], id)


func test_a_hive_gives_wyverns_until_the_week_ends() -> void:
	var site := _bank(1, "dragon_fly_hive")
	var guard: Creature = manager.behavior_of(site).spawn_guard(site)
	assert_eq(guard.creature_id, "serpent_fly")
	assert_eq(guard.stack_count(), 14, "HoMM3's 45, scaled down")
	guard.take_damage(guard.hp, true)
	var request := manager.behavior_of(site).visit(site)
	assert_eq(request["caption"], "1 Wyvern")
	assert_false(request.has("rewards"))
	assert_eq(allies.week_guests().size(), 1)
	assert_eq(allies.week_guests()[0].creature_id, "wyvern")


func test_the_window_shows_a_row_of_rewards_with_their_amounts() -> void:
	var window := MapObjectWindow.new()
	window.setup({"title": "Dwarven Treasury", "text": "", "rewards": [{"icon": "ui/resource/crystal", "caption": "2"},
			{"icon": "ui/resource/gold", "caption": "250"}]})
	add_child_autofree(window)
	var texts := window.find_children("*", "Label", true, false).map(func(label: Label) -> String: return label.text)
	assert_true("2" in texts and "250" in texts)


func test_a_full_army_of_rewards_stands_in_two_even_rows() -> void:
	var window := MapObjectWindow.new()
	var names: Array = ["Skeleton Warrior", "Zombie", "Wraith", "Vampire Lord", "Power Lich", "Dread Knight", "Ghost Dragon"]
	window.setup({"title": "Hill Fort", "text": "", "rewards_per_row": 4, "rewards": names.map(
			func(name: String) -> Dictionary: return {"icon": "ui/resource/gold", "caption": name})})
	add_child_autofree(window)
	await wait_process_frames(2)
	var labels: Array = window.find_children("*", "Label", true, false).filter(func(label: Label) -> bool: return label.text in names)
	var columns: Array = labels.map(func(label: Label) -> Control: return label.get_parent())
	assert_eq(columns.map(func(column: Control) -> int: return column.get_parent().get_child_count()), [4, 4, 4, 4, 3, 3, 3])
	for column: Control in columns:
		assert_eq(column.size.x, columns[0].size.x, "each as wide as the widest")


# A bank of a level (0 to 3), its guard not upgraded.
func _bank(level: int, id := "griffin_conservatory") -> MapSite:
	var site := manager.place(MapObjectManager.find(id), Vector2(600, 0))
	site.state["level"] = level
	site.state["upgraded"] = false
	return site


# A creature with those stats at a point, after the Hero.
func _spawn(stats: Dictionary, at: Vector2) -> Creature:
	var creature: Creature = add_child_autofree(CREATURE.instantiate())
	creature.position = at
	creature.launch(stats, hero, null)
	return creature


# A creature's entry from the game's list, {} for none.
func _raw(id: String) -> Dictionary:
	for raw: Dictionary in ContentFilter.all_creatures():
		if raw["id"] == id:
			return raw
	return {}


# What a bank gives, kept here and not in the save.
class KeptResources extends ResourceManager:
	var gained: Dictionary = {}

	func worth(_resource: String, amount: int) -> int:
		return amount

	func gain(resource: String, amount: int) -> void:
		gained[resource] = int(gained.get(resource, 0)) + amount


func test_a_guard_is_worth_at_least_its_waves_homm3s_make_up_kept() -> void:
	var before := Settings.difficulty
	Settings.difficulty = "impossible"
	var bank_rules: Dictionary = BANK.for_difficulty(manager.rules()["bank"], "impossible")
	var crypt: Dictionary = {}
	for entry: Dictionary in JsonFile.load_field("res://data/map_objects.json", "objects"):
		if entry["id"] == "crypt":
			crypt = entry["effect"]
	var level: Dictionary = crypt["levels"][0]
	var homm3: Array = BANK.guard_stacks(crypt.merged({"least_waves": 0}, true), level, false, bank_rules, 9)
	var late: Array = BANK.guard_stacks(crypt, level, false, bank_rules, 9)
	var worth := 0.0
	for pair: Array in late:
		worth += EnemyFactory.stack_cost(BANK._creature(pair[0]), int(pair[1]))
	assert_gte(worth, BANK.least_worth(crypt, 0, bank_rules, 9) - 1.0, "worth its least_waves of Week 9's waves")
	assert_eq(late.map(func(pair: Array) -> String: return pair[0]), homm3.map(func(pair: Array) -> String: return pair[0]),
			"the same make-up")
	var first: float = float(late[0][1]) / float(late[1][1])
	var homm3_share := float(level["stacks"][late[0][0]]) / float(level["stacks"][late[1][0]])
	assert_almost_eq(first, homm3_share, 0.1, "raised alike")
	assert_gt(BANK.least_worth(crypt, 3, bank_rules, 9), BANK.least_worth(crypt, 0, bank_rules, 9), "higher bank levels ask more")
	Settings.difficulty = before
