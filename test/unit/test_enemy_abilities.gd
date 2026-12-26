extends GutTest
## Enemy creatures' abilities (EnemyAbilities) and what they leave on the Hero
## (HeroEffects).

const HERO := preload("res://scenes/hero.tscn")
const CREATURE := preload("res://scenes/creature.tscn")
const ALLY := preload("res://scenes/ally.tscn")


## Stands in for the Hero's army, which hatred and jousting ask about.
class FakeArmy:
	extends AllyManager
	var held: Array = []
	## The stacks beside the Hero, for what lands on the Hero's creatures.
	var stacks: Array[Ally] = []

	func army_creatures() -> Array:
		return held.map(func(id: String) -> Dictionary: return {"id": id})

	func fighters() -> Array[Ally]:
		return stacks


var hero: Hero
var army: FakeArmy
var _enemy_morale := false
var _serial := 0


func before_each() -> void:
	_enemy_morale = Settings.enemy_morale_luck
	Rng.seed_run(7)
	GameClock.reset()
	EnemyAbilities.reset()
	hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("sandro"))
	hero.set_process(false)
	hero.spellbook.set_process(false)
	army = autofree(FakeArmy.new())
	hero.spellbook.allies = army
	_serial = 0


func after_each() -> void:
	Settings.enemy_morale_luck = _enemy_morale
	EnemyAbilities.spawn = Callable()
	EnemyAbilities.clear_overrides()


# One of the Hero's stacks, standing `off` from them.
func _stack(id: String, off := Vector2(30, 0)) -> Ally:
	var ally: Ally = add_child_autofree(ALLY.instantiate())
	ally.position = hero.position + off
	ally.setup(EnemyAbilities.raw_of(id), hero, army)
	ally.set_process(false)
	army.stacks.append(ally)
	return ally


func _enemy(id: String, at := Vector2(400, 0), stack := 0) -> Creature:
	var enemy: Creature = add_child_autofree(CREATURE.instantiate())
	_serial += 1
	enemy.serial = _serial
	enemy.position = at
	enemy.launch(EnemyFactory.create(EnemyAbilities.raw_of(id)), hero, null)
	enemy.set_process(false)
	if stack > 0:
		enemy.make_stack(stack)
	return enemy


func _at_the_hero(id: String) -> Creature:
	var edge := float(CreatureBehavior.rules()["hero_clearance"])
	var enemy := _enemy(id)
	enemy.move_to(hero.position + Vector2(edge + enemy.radius, 0))
	enemy.charged = 0.0
	return enemy


func _spell(id: String) -> Dictionary:
	return SpellData.find(id)


func test_every_enemy_ability_has_its_entry() -> void:
	var creatures: Dictionary = JsonFile.cached_field(EnemyAbilities.PATH, "enemy_creatures")
	assert_gt(creatures.size(), 60)
	for creature: String in creatures:
		assert_false(EnemyAbilities.raw_of(creature).is_empty(), creature)
		for ability: String in creatures[creature]:
			assert_true(EnemyAbilities.entry(ability).has("name"), "%s: %s" % [creature, ability])
	assert_eq(EnemyAbilities.names("crusader"), ["Strikes twice"])
	assert_eq(EnemyAbilities.of("pikeman"), [])


func test_a_crusader_strikes_twice_through_the_blows_safety() -> void:
	var crusader := _at_the_hero("crusader")
	var full := hero.hp
	crusader.behavior.update(crusader, 0.016)
	var once := full - hero.hp
	assert_gt(once, 0.0)
	GameClock._elapsed += float(EnemyAbilities.entry("double_strike")["gap"]) + 0.01
	crusader.behavior.update(crusader, 0.016)
	assert_almost_eq(full - hero.hp, once * 2.0, 0.001, "the second blow lands too")
	GameClock._elapsed += 0.1
	crusader.behavior.update(crusader, 0.016)
	assert_almost_eq(full - hero.hp, once * 2.0, 0.001, "and no third")


func test_a_swordsman_strikes_once() -> void:
	var swordsman := _at_the_hero("swordsman")
	var full := hero.hp
	swordsman.behavior.update(swordsman, 0.016)
	var once := full - hero.hp
	GameClock._elapsed += 0.5
	swordsman.behavior.update(swordsman, 0.016)
	assert_almost_eq(full - hero.hp, once, 0.001)


func test_death_blow_doubles_some_blows() -> void:
	var knight := _enemy("dread_knight")
	var seen := {}
	for i in 300:
		seen[snappedf(EnemyAbilities.blow_mult(knight, hero, true), 0.01)] = true
	assert_eq(seen.size(), 2)
	assert_true(seen.has(1.0) and seen.has(2.0))


func test_jousting_grows_with_the_charge_up_to_the_creatures_speed() -> void:
	var champion := _enemy("champion")
	var rules := EnemyAbilities.entry("jousting")
	champion.charged = float(rules["hex_pixels"]) * 4.0
	assert_almost_eq(EnemyAbilities.blow_mult(champion, hero, true), 1.0 + 4.0 * float(rules["per_hex"]), 0.001)
	assert_almost_eq(EnemyAbilities.blow_mult(champion, hero, true), 1.0, 0.001, "the charge is spent")
	champion.charged = 100000.0
	var speed := float(EnemyAbilities.raw_of("champion")["speed"])
	assert_almost_eq(EnemyAbilities.blow_mult(champion, hero, true), 1.0 + speed * float(rules["per_hex"]), 0.001)
	champion.charged = 100000.0
	army.held = ["pikeman"]
	assert_almost_eq(EnemyAbilities.blow_mult(champion, hero, true), 1.0, 0.001, "Pikemen in the army stop it")


func test_a_behemoth_sees_through_the_heros_defense() -> void:
	hero.stats.set_primary_skills({"attack": 0, "defense": 10, "spell_power": 0, "knowledge": 0})
	var left := float(EnemyAbilities.entry("greater_defense_reduction")["defense_left"])
	var behemoth := _enemy("ancient_behemoth")
	var mult := EnemyAbilities.blow_mult(behemoth, hero, true)
	assert_gt(mult, 1.0)
	assert_almost_eq(mult * hero.defense_mult(behemoth.attack), hero.defense_mult(behemoth.attack, left), 0.001,
			"the blow lands as if only part of the Defense were there")
	assert_almost_eq(EnemyAbilities.blow_mult(_enemy("pikeman"), hero, true), 1.0, 0.001)


func test_hatred_counts_while_the_army_holds_the_hated_and_is_tallied() -> void:
	var angel := _enemy("angel")
	assert_almost_eq(EnemyAbilities.blow_mult(angel, hero, true), 1.0, 0.001)
	army.held = ["devil"]
	var mult := float(EnemyAbilities.entry("hate_devils")["damage_mult"])
	assert_almost_eq(mult, 1.1, 0.001, "the owner's starting number")
	assert_almost_eq(EnemyAbilities.blow_mult(angel, hero, true), mult, 0.001)
	EnemyAbilities.on_hit(angel, hero, 11.0, true)
	var tally: Dictionary = EnemyAbilities.hatred["angel"]
	assert_eq(tally["blows"], 1)
	assert_almost_eq(float(tally["damage"]), 1.0, 0.001, "what hatred added to the blow")


func test_a_vampire_lord_drains_life_and_a_wight_regenerates() -> void:
	var vampire := _enemy("vampire_lord")
	vampire.hp = vampire.max_hp - 10.0
	EnemyAbilities.on_hit(vampire, hero, 4.0, true)
	assert_almost_eq(vampire.hp, vampire.max_hp - 6.0, 0.001)
	var wight := _enemy("wight")
	wight.hp = 1.0
	wight.ability_next = 0.0
	EnemyAbilities.update(wight)
	assert_eq(wight.hp, wight.max_hp)
	wight.hp = 1.0
	EnemyAbilities.update(wight)
	assert_eq(wight.hp, 1.0, "once a round")


# A wave's blue stack of that many, as the Spawner sends it.
func _wave_stack(id: String, count: int) -> Creature:
	var stack := _enemy(id)
	var raw := EnemyAbilities.raw_of(id)
	stack.launch(EnemyFactory.create_stack(raw, "blue", count, raw), hero, null)
	stack.set_process(false)
	return stack


func test_in_a_waves_stack_the_dead_stay_dead() -> void:
	var wights := _wave_stack("wight", 10)
	assert_eq(wights.stack_count(), 10)
	assert_null(wights._count_box, "only a bank's guard shows its count")
	var each := wights.max_hp / 10.0
	wights.hp = each * 4.5
	wights.ability_next = 0.0
	EnemyAbilities.update(wights)
	assert_almost_eq(wights.hp, each * 5.0, 0.01, "the fifth is whole again, no sixth rises")


func test_a_death_stare_kills_one_of_a_waves_stack() -> void:
	var pikemen := _wave_stack("pikeman", 20)
	assert_almost_eq(AllyAbilities.death_stare_damage("mighty_gorgon", pikemen, 10, 0.0), pikemen.max_hp / 20.0, 0.01)
	var lone := _enemy("pikeman")
	assert_almost_eq(AllyAbilities.death_stare_damage("mighty_gorgon", lone, 10, 0.0), lone.max_hp, 0.01)


func test_a_phoenix_may_rise_once() -> void:
	var phoenix := _enemy("phoenix")
	var risen := 0
	for i in 200:
		phoenix.serial = 1000 + i
		phoenix.ability_state.clear()
		phoenix.hp = 0.0
		if EnemyAbilities.reborn(phoenix):
			risen += 1
			assert_eq(phoenix.hp, phoenix.max_hp)
			phoenix.hp = 0.0
			assert_false(EnemyAbilities.reborn(phoenix), "only once")
	assert_between(risen, 15, 70, "about one in five")
	phoenix.hp = phoenix.max_hp


func test_a_harpy_flies_off_after_its_blow_and_comes_again() -> void:
	var harpy := _enemy("harpy")
	harpy.set_airborne(false)
	harpy.move_to(harpy.contact_spot(hero) + Vector2(harpy.behavior._reach(harpy), 0))
	var away := func() -> float: return harpy.position.distance_to(harpy.contact_spot(hero))
	var full := hero.hp
	harpy.behavior.update(harpy, 0.016)
	assert_lt(hero.hp, full, "it strikes")
	var struck: float = away.call()
	var seconds := float(EnemyAbilities.entry("strike_and_return")["seconds"])
	# The blow's animation holds it still while it plays.
	harpy.sprite.play("idle")
	GameClock._elapsed += seconds / 2.0
	harpy.behavior.update(harpy, 0.1)
	var off: float = away.call()
	assert_gt(off, struck + 1.0, "then it flies off")
	GameClock._elapsed += seconds / 2.0 + 0.01
	harpy.behavior.update(harpy, 0.1)
	assert_lt(away.call(), off, "and comes again")


func test_a_pegasus_makes_spells_dearer_while_it_lives() -> void:
	assert_eq(EnemyAbilities.mana_cost_added(), 0.0)
	var pegasus := _enemy("pegasus")
	assert_eq(EnemyAbilities.mana_cost_added(), float(EnemyAbilities.entry("magic_damper")["mana"]))
	pegasus.take_damage(pegasus.hp, true)
	assert_eq(EnemyAbilities.mana_cost_added(), 0.0)


func test_a_wraith_drains_mana_once_a_round() -> void:
	hero.spellbook.acquire("magic_arrow")
	hero.spellbook.fill_mana()
	var before := hero.spellbook.get_spell("magic_arrow").mana
	var first := _enemy("wraith")
	var second := _enemy("wraith")
	first.ability_next = 0.0
	second.ability_next = 0.0
	EnemyAbilities.update(first)
	EnemyAbilities.update(second)
	assert_almost_eq(hero.spellbook.get_spell("magic_arrow").mana, before - float(EnemyAbilities.entry("mana_drain")["mana"]), 0.001)


func test_spells_pass_by_those_immune_to_them() -> void:
	assert_true(EnemyAbilities.immune(_enemy("efreeti"), _spell("fireball")))
	assert_false(EnemyAbilities.immune(_enemy("efreeti"), _spell("lightning_bolt")))
	assert_true(EnemyAbilities.immune(_enemy("zombie"), _spell("blind")), "the undead have no mind")
	assert_false(EnemyAbilities.immune(_enemy("zombie"), _spell("slow")))
	assert_true(EnemyAbilities.immune(_enemy("stone_golem"), _spell("berserk")), "nor the non-living")
	assert_true(EnemyAbilities.immune(_enemy("giant"), _spell("berserk")))
	assert_true(EnemyAbilities.immune(_enemy("troglodyte"), _spell("blind")))
	assert_false(EnemyAbilities.immune(_enemy("pikeman"), _spell("blind")))
	assert_true(EnemyAbilities.immune(_enemy("water_elemental"), _spell("ice_bolt")))
	assert_eq(SpellBase.immune_up_to("magic_elemental"), 5)


func test_spell_damage_by_creature() -> void:
	assert_almost_eq(EnemyAbilities.spell_damage_mult(_enemy("iron_golem"), _spell("magic_arrow")), 0.25, 0.001)
	assert_almost_eq(EnemyAbilities.spell_damage_mult(_enemy("fire_elemental"), _spell("ice_bolt")), 2.0, 0.001)
	assert_almost_eq(EnemyAbilities.spell_damage_mult(_enemy("water_elemental"), _spell("land_mine")), 2.0, 0.001)
	assert_almost_eq(EnemyAbilities.spell_damage_mult(_enemy("pikeman"), _spell("ice_bolt")), 1.0, 0.001)
	# A caster's own entry is what it casts, not what protects it.
	assert_almost_eq(EnemyAbilities.spell_damage_mult(_enemy("storm_elemental"), _spell("magic_arrow")), 1.0, 0.001)


func test_magic_resistance_turns_some_spells_away() -> void:
	var dwarf := _enemy("battle_dwarf")
	var pikeman := _enemy("pikeman", Vector2(2000, 0))
	var turned := 0
	for i in 300:
		dwarf.serial = 2000 + i
		pikeman.serial = 5000 + i
		if EnemyAbilities.resists(dwarf, "magic_arrow"):
			turned += 1
		assert_false(EnemyAbilities.resists(pikeman, "magic_arrow"))
	assert_between(turned, 80, 160, "about 40%")
	assert_eq(EnemyAbilities.resists(dwarf, "slow"), EnemyAbilities.resists(dwarf, "slow"), "the same answer within a round")


func test_a_unicorns_aura_covers_those_beside_it() -> void:
	var unicorn := _enemy("unicorn", Vector2(3000, 0))
	var near := _enemy("pikeman", Vector2(3020, 0))
	var far := _enemy("pikeman", Vector2(3500, 0))
	var turned := 0
	for i in 300:
		near.serial = 7000 + i
		far.serial = 9000 + i
		if EnemyAbilities.resists(near, "magic_arrow"):
			turned += 1
		assert_false(EnemyAbilities.resists(far, "magic_arrow"))
	assert_between(turned, 30, 95, "about 20%")
	unicorn.take_damage(unicorn.hp, true)
	assert_false(EnemyAbilities.resists(near, "magic_arrow"))


func test_morale_and_luck_from_creatures() -> void:
	Settings.enemy_morale_luck = true
	var pikeman := _enemy("pikeman")
	assert_eq(_enemy("minotaur").morale(), 1)
	assert_eq(_enemy("halfling").luck(), 1)
	assert_eq(pikeman.morale(), 0)
	var angel := _enemy("angel")
	assert_eq(pikeman.morale(), 1, "an Angel raises them all")
	angel.take_damage(angel.hp, true)
	assert_eq(pikeman.morale(), 0)
	Settings.enemy_morale_luck = false
	assert_eq(_enemy("minotaur").morale(), 0, "nothing above 0 without the option")
	# The Hero's side.
	assert_eq(MoraleLuck.luck_of(hero.stats), 0)
	var devil := _enemy("devil")
	assert_eq(MoraleLuck.luck_of(hero.stats), -1)
	devil.take_damage(devil.hp, true)
	assert_eq(MoraleLuck.luck_of(hero.stats), 0)
	assert_eq(MoraleLuck.army_morale(hero.stats, []), 0)
	_enemy("bone_dragon")
	_enemy("ghost_dragon")
	assert_eq(MoraleLuck.army_morale(hero.stats, []), -1, "-1 however many")


func test_disease_takes_attack_and_defense_for_a_while() -> void:
	hero.stats.set_primary_skills({"attack": 5, "defense": 5, "spell_power": 0, "knowledge": 0})
	var attack := hero.stats.get_stat("attack")
	var defense := hero.stats.get_stat("defense")
	watch_signals(hero.effects)
	EnemyAbilities.afflict(hero, "disease")
	assert_signal_emitted_with_parameters(hero.effects, "applied", ["disease", "Diseased"])
	assert_lt(hero.stats.get_stat("attack"), attack)
	assert_lt(hero.stats.get_stat("defense"), defense)
	assert_true(hero.effects.has("disease"))
	GameClock._elapsed += EnemyAbilities.seconds("disease") + 0.01
	hero.effects.update()
	assert_false(hero.effects.any())
	assert_eq(hero.stats.get_stat("attack"), attack)
	assert_eq(hero.stats.get_stat("defense"), defense)
	assert_eq(EnemyAbilities.landed["disease"], 1)


func test_aging_and_poison_cut_the_most_hit_points() -> void:
	var most := hero.max_hp()
	EnemyAbilities.afflict(hero, "aging")
	assert_almost_eq(hero.max_hp(), most * float(EnemyAbilities.entry("aging")["hit_points_mult"]), 0.01)
	assert_almost_eq(hero.hp, hero.max_hp(), 0.01)
	hero.effects.clear()
	assert_almost_eq(hero.max_hp(), most, 0.01)
	var poison := EnemyAbilities.entry("poison")
	for i in 8:
		EnemyAbilities.afflict(hero, "poison")
	assert_eq(hero.effects.times("poison"), int(poison["most"]))
	assert_almost_eq(hero.max_hp(), most * (1.0 - float(poison["fraction"]) * float(poison["most"])), 0.01)


func test_holding_effects_slow_and_never_add_up() -> void:
	var speed := hero.stats.get_stat("move_speed")
	EnemyAbilities.afflict(hero, "binding")
	assert_almost_eq(hero.effects.slow(), float(EnemyAbilities.entry("binding")["slow"]), 0.01)
	assert_eq(hero.stats.get_stat("move_speed"), speed, "the Hero's slow limit applies it, not the stats")
	EnemyAbilities.afflict(hero, "paralyze")
	EnemyAbilities.afflict(hero, "petrify")
	assert_almost_eq(hero.effects.slow(), float(EnemyAbilities.entry("petrify")["slow"]), 0.01)
	assert_lt(minf(hero.effects.slow(), hero.slow_limit()), 1.0, "not a full stop")


func test_a_blow_may_leave_its_effect() -> void:
	var zombie := _enemy("zombie")
	var landed := 0
	for i in 300:
		hero.effects.clear()
		EnemyAbilities.blow_mult(zombie, hero, true)
		EnemyAbilities.on_hit(zombie, hero, 1.0, true)
		if hero.effects.has("disease"):
			landed += 1
	assert_between(landed, 30, 95, "about one blow in five")
	hero.effects.clear()
	EnemyAbilities.on_hit(zombie, hero, 0.0, true)
	assert_false(hero.effects.any(), "a blow that took nothing leaves nothing")
	# A Dendroid binds with every blow; a Medusa's gaze is not in its shot.
	EnemyAbilities.on_hit(_enemy("dendroid_guard"), hero, 1.0, true)
	assert_true(hero.effects.has(EnemyAbilities.HOLD_EFFECT))
	hero.effects.clear()
	var medusa := _enemy("medusa")
	for i in 100:
		EnemyAbilities.blow_mult(medusa, hero, false)
		EnemyAbilities.on_hit(medusa, hero, 1.0, false)
	assert_false(hero.effects.any())


func test_death_stare_takes_a_tenth_of_the_hit_points_left() -> void:
	var gorgons := _enemy("mighty_gorgon", Vector2(400, 0), 100)
	var before := hero.hp
	EnemyAbilities.blow_mult(gorgons, hero, true)
	EnemyAbilities.on_hit(gorgons, hero, 1.0, true)
	assert_almost_eq(hero.hp, before * (1.0 - float(EnemyAbilities.entry("death_stare")["fraction"])), 0.01,
			"a hundred Gorgons are all but sure to")


func test_fear_holds_and_curse_weakens_the_heros_creatures() -> void:
	EnemyAbilities.afflict(hero, "curse")
	EnemyAbilities.afflict(hero, "fear")
	assert_true(hero.effects.has("curse") and hero.effects.has("fear"))
	assert_eq(hero.effects.active().size(), 2)
	# Fear: the living don't strike while it lasts; the undead do.
	army._hero = hero
	var living := _stack("pikeman", Vector2(200, 0))
	var undead := _stack("skeleton", Vector2(-200, 0))
	for stack: Ally in [living, undead]:
		var foe := _enemy("ogre")
		foe.max_hp = 1000000.0
		foe.hp = foe.max_hp
		foe.move_to(stack.position + Vector2(stack.radius + foe.radius, 0))
		stack._next_attack = GameClock.now()
		stack._fight()
	assert_eq(living._attacks, 0, "a living stack holds back in fear")
	assert_eq(undead._attacks, 1, "the undead strike on")
	# Curse: every roll at the bottom of the damage range.
	var lowest := int(living.raw["dmg_min"])
	assert_lt(lowest, int(living.raw["dmg_max"]), "a range to roll in")
	for i in 20:
		assert_eq(living._roll(), lowest, "cursed")
	hero.effects.clear()
	living._attacks = 0
	living._fight()
	assert_eq(living._attacks, 1, "it strikes again once the fear is gone")
	assert_gt(range(20).map(func(_i: int) -> int: return living._roll()).max(), lowest, "and rolls higher uncursed")


func test_an_azure_dragons_rounds_frighten_the_army_for_a_while() -> void:
	army._hero = hero
	var dragon := _enemy("azure_dragon")
	var stack := _stack("pikeman", Vector2(200, 0))
	var foe := _enemy("ogre")
	foe.max_hp = 1000000.0
	foe.hp = foe.max_hp
	foe.move_to(stack.position + Vector2(stack.radius + foe.radius, 0))
	var rounds := 0
	while not hero.effects.has("fear") and rounds < 300:
		assert_eq(stack._attacks, rounds, "unafraid, it strikes each round")
		GameClock._elapsed = maxf(dragon.ability_next, stack._next_attack) + 0.01
		EnemyAbilities.update(dragon)
		if not hero.effects.has("fear"):
			stack._fight()
			rounds += 1
	assert_true(hero.effects.has("fear"), "one of its rounds frightens the army")
	GameClock._elapsed += EnemyAbilities.seconds("fear") - 0.05
	stack._fight()
	assert_eq(stack._attacks, rounds, "no strike until the fear has run out")
	GameClock._elapsed += 0.1
	stack._fight()
	assert_eq(stack._attacks, rounds + 1, "then it strikes again")


func test_an_ogre_mage_casts_bloodlust_on_a_friend() -> void:
	var mage := _enemy("ogre_mage", Vector2(5000, 0))
	var ogre := _enemy("ogre", Vector2(5030, 0))
	var rules := EnemyAbilities.entry("bloodlust")
	var blow := ogre.damage_dealt()
	mage.ability_next = 0.0
	mage.ability_round = int(rules["every_rounds"]) - 1
	EnemyAbilities.update(mage)
	assert_true(ogre.is_boosted())
	assert_almost_eq(ogre.damage_dealt(), blow * float(rules["damage_mult"]), 0.001)
	assert_eq(mage.ability_state["bloodlust"], int(rules["casts"]) - 1)
	GameClock._elapsed += EnemyAbilities.seconds("bloodlust") + 0.01
	assert_almost_eq(ogre.damage_dealt(), blow, 0.001, "it wears off")


func test_an_elemental_casts_its_protection() -> void:
	var storm := _enemy("storm_elemental", Vector2(6000, 0))
	var friend := _enemy("pikeman", Vector2(6030, 0))
	var rules := EnemyAbilities.entry("protection_from_air")
	storm.ability_next = 0.0
	storm.ability_round = int(rules["every_rounds"]) - 1
	EnemyAbilities.update(storm)
	assert_almost_eq(EnemyAbilities.spell_damage_mult(friend, _spell("lightning_bolt")), float(rules["spell_damage_mult"]), 0.001)
	assert_almost_eq(EnemyAbilities.spell_damage_mult(friend, _spell("fireball")), 1.0, 0.001, "its own school only")


func test_a_pit_lord_raises_a_demon_from_a_dead_friend_once() -> void:
	var raised: Array = []
	EnemyAbilities.spawn = func(stats: Dictionary, at: Vector2) -> Creature:
		raised.append(stats)
		var risen := _enemy(stats["id"], at)
		return risen
	var lord := _enemy("pit_lord", Vector2(7000, 0))
	var first := _enemy("imp", Vector2(7030, 0))
	var second := _enemy("imp", Vector2(7040, 0))
	first.take_damage(first.hp, true)
	await wait_process_frames(2)
	assert_eq(raised.size(), 1)
	assert_eq(raised[0]["id"], "demon")
	assert_eq(raised[0]["xp"], 0, "what rises gives no Experience")
	assert_eq(lord.ability_state["summon_demons"], 0)
	second.take_damage(second.hp, true)
	await wait_process_frames(2)
	assert_eq(raised.size(), 1, "once each")


func test_what_is_raised_from_a_waves_dead_hits_as_the_wave_does() -> void:
	var was: String = Settings.difficulty
	var raised: Array = []
	EnemyAbilities.spawn = func(stats: Dictionary, at: Vector2) -> Creature:
		raised.append(stats)
		return _enemy(stats["id"], at)
	# Raiser, the one that falls, what rises, the difficulty.
	for row: Array in [["pit_lord", "imp", "demon", "hard"], ["archangel", "archer", "archer", "expert"]]:
		Settings.difficulty = row[3]
		var plain := EnemyFactory.create(EnemyAbilities.raw_of(row[2]))
		for wave: bool in [true, false]:
			raised.clear()
			var raiser := _enemy(row[0], Vector2(7000, 0))
			var stats := EnemyFactory.create(EnemyAbilities.raw_of(row[1]))
			if wave:
				EnemyFactory.join_crowd(stats)
			var dead := _enemy(row[1], Vector2(7030, 0))
			dead.launch(stats, hero, null)
			dead.set_process(false)
			assert_eq(dead.crowd, wave)
			dead.take_damage(dead.hp, true)
			await wait_process_frames(2)
			assert_eq(raised.size(), 1, row[0])
			var blows := Settings.crowd_blows() if wave else 1.0
			assert_almost_eq(float(raised[0]["damage"]), float(plain["damage"]) * blows, 0.001, row[0])
			assert_almost_eq(float(raised[0]["min_damage"]), float(plain["min_damage"]) * blows, 0.001, row[0])
			assert_almost_eq(float(raised[0].get("crowd_shots", 1.0)), Settings.crowd_shots() if wave else 1.0, 0.001, row[0])
			raiser.take_damage(raiser.hp, true)
			await wait_process_frames(2)
	assert_ne(Settings.crowd_shots(), 1.0, "Expert has its own")
	Settings.difficulty = was


func test_cure_and_a_new_run_take_everything_off() -> void:
	EnemyAbilities.afflict(hero, "weakness")
	assert_true(hero.effects.any())
	hero.effects.clear()
	assert_false(hero.effects.any())
	EnemyAbilities.afflict(hero, "acid_breath")
	hero.setup(HeroData.find("sandro"))
	assert_false(hero.effects.any())
	hero.spellbook.allies = army


func test_an_ability_can_be_switched_off_and_its_numbers_changed() -> void:
	assert_eq(EnemyAbilities.of("dread_knight"), ["curse", "death_blow"])
	EnemyAbilities.override("curse", "off", true)
	assert_false(EnemyAbilities.is_on("curse"))
	assert_eq(EnemyAbilities.of("dread_knight"), ["death_blow"], "no creature has one that is off")
	assert_eq(_enemy("black_knight").abilities, [])
	EnemyAbilities.override("death_blow", "chance", 1.0)
	assert_eq(float(EnemyAbilities.entry("death_blow")["chance"]), 1.0)
	assert_almost_eq(EnemyAbilities.blow_mult(_enemy("dread_knight"), hero, true),
			float(EnemyAbilities.entry("death_blow")["damage_mult"]), 0.001, "every blow now")
	EnemyAbilities.reset()
	assert_false(EnemyAbilities.is_on("curse"), "a new run keeps the session's changes")
	EnemyAbilities.switch_all(false)
	assert_eq(EnemyAbilities.of("zombie"), [])
	EnemyAbilities.clear_overrides()
	assert_eq(EnemyAbilities.of("dread_knight"), ["curse", "death_blow"])
	assert_lt(float(EnemyAbilities.entry("death_blow")["chance"]), 1.0)


func test_what_abilities_do_is_tallied() -> void:
	var knight := _enemy("dread_knight")
	assert_eq(EnemyAbilities.tally["death_blow"], {"creatures": 1, "times": 0, "amount": 0.0})
	EnemyAbilities.override("death_blow", "chance", 1.0)
	EnemyAbilities.on_hit(knight, hero, 30.0 * EnemyAbilities.blow_mult(knight, hero, true), true)
	assert_eq(EnemyAbilities.tally["death_blow"]["times"], 1)
	assert_almost_eq(float(EnemyAbilities.tally["death_blow"]["amount"]), 30.0, 0.01, "what it added to the blow")
	var lord := _enemy("vampire_lord")
	lord.hp = 1.0
	EnemyAbilities.on_hit(lord, hero, 5.0, true)
	assert_almost_eq(float(EnemyAbilities.tally["life_drain"]["amount"]), 5.0, 0.01)
	var golem := _enemy("stone_golem")
	EnemyAbilities.count_spell_damage(golem, {"id": "magic_arrow", "school": "air"}, 40.0)
	assert_almost_eq(float(EnemyAbilities.tally["spell_damage_50"]["amount"]), 20.0, 0.01, "kept off")
	var zombie := _enemy("zombie")
	for i in 5:
		EnemyAbilities.immune(zombie, {"id": "blind", "school": "fire"})
	assert_eq(EnemyAbilities.tally["mind_immunity"]["times"], 1, "once for a creature and a spell")
	EnemyAbilities.reset()
	assert_true(EnemyAbilities.tally.is_empty(), "a new run starts over")


func test_curse_lands_on_the_heros_creatures_near_them() -> void:
	EnemyAbilities.override("curse", "chance", 1.0)
	var knight := _enemy("black_knight")
	EnemyAbilities.on_hit(knight, hero, 1.0, true)
	assert_true(hero.effects.has("curse"), "on the Hero when no creature is near")
	hero.effects.clear()
	var near := _stack("skeleton")
	var far := _stack("zombie", Vector2(2000, 0))
	EnemyAbilities.on_hit(knight, hero, 1.0, true)
	assert_false(hero.effects.has("curse"))
	assert_eq(near.afflictions().map(func(effect: Dictionary) -> String: return effect["name"]), ["Cursed"])
	assert_false(far.is_afflicted(), "not one out of reach")
	assert_eq(near._roll(), int(near.raw["dmg_min"]))
	assert_eq(near._roll(), int(near.raw["dmg_min"]), "cursed, it deals its least")
	assert_eq(EnemyAbilities.landed_creatures["curse"], 1)
	assert_true(EnemyAbilities.afflicted(hero))
	EnemyAbilities.cure(hero)
	assert_false(near.is_afflicted(), "Cure takes it off")
	assert_false(EnemyAbilities.afflicted(hero))


func test_disease_weakens_the_stack_and_a_hold_stops_it() -> void:
	var stack := _stack("skeleton")
	var enemy := _enemy("peasant")
	var healthy := stack.damage_against(0.0, 2, enemy)
	assert_true(EnemyAbilities.afflict_creature(stack, "disease"))
	assert_lt(stack.damage_against(0.0, 2, enemy), healthy, "less Attack")
	assert_false(EnemyAbilities.afflict_creature(stack, "poison"), "nothing to poison: it can't be hurt")
	assert_false(stack.is_held())
	# A Dendroid's binding lands on both.
	EnemyAbilities.on_hit(_enemy("dendroid_guard"), hero, 1.0, true)
	assert_true(hero.effects.has(EnemyAbilities.HOLD_EFFECT))
	assert_true(stack.is_held())
	GameClock._elapsed += EnemyAbilities.seconds("binding") + 0.1
	assert_false(stack.is_held(), "for its round")


func test_a_stack_held_while_it_teleports_stands_still_only_after() -> void:
	var devils := _stack("devil")
	if devils.movement.blink == null:
		pending("needs the imported Devil art")
		return
	devils.movement.blink._first_set = true
	devils.movement.blink.velocity(devils.sprite, Vector2(100, 0), 1000.0, 0.01)
	assert_eq(devils.sprite.current_group(), "vanish")
	assert_true(EnemyAbilities.afflict_creature(devils, "paralyze"))
	assert_true(devils.is_held())
	devils._process(0.01)
	assert_eq(devils.sprite.current_group(), "vanish", "it goes on through its flames")
	devils.sprite._sprite.stop()
	devils.sprite._on_animation_finished()
	devils._process(0.01)
	assert_eq(devils.sprite.current_group(), "appear")
	devils.sprite._on_animation_finished()
	devils._process(0.01)
	assert_false(devils.movement.blink.busy())
	var stood := devils.position
	for i in 200:
		devils._process(0.02)
	assert_eq(devils.position, stood, "then it is held")
	assert_ne(devils.sprite.current_group(), "vanish")


func test_a_bursting_shot_deals_its_whole_damage_only_on_a_direct_hit() -> void:
	var share := float(EnemyAbilities.entry("death_cloud")["burst_share"])
	var lich := _enemy("lich", Vector2(200, 0))
	assert_eq(lich.ability_burst_share, share)
	assert_eq(_enemy("gog").ability_burst_share, 1.0)
	var shots: EnemyShots = add_child_autofree(EnemyShots.new())
	shots.setup(self)
	shots.set_process(false)
	var start := hero.position
	var full := hero.hp
	shots.fire(lich.position, hero, 10.0, "lich", 5, null, 0.0, 0.0, -1.0, lich)
	while shots.in_flight() > 0:
		shots._process(0.02)
	var direct := full - hero.hp
	assert_gt(direct, 0.0, "a shot that reaches the Hero")
	GameClock._elapsed += 5.0
	hero.hp = full
	shots.fire(lich.position, hero, 10.0, "lich", 5, null, 0.0, 0.0, -1.0, lich)
	# The Hero steps out of the shot's way, but not out of its cloud.
	hero.position = start + Vector2(0, float(EnemyAbilities.entry("death_cloud")["burst"]) - 8.0)
	while shots.in_flight() > 0:
		shots._process(0.02)
	assert_almost_eq(full - hero.hp, direct * share, 0.001, "the cloud alone")
	hero.position = start


func test_a_shot_whose_shooter_became_another_creature_is_nobodys() -> void:
	var lich := _enemy("lich", Vector2(200, 0))
	var shots: EnemyShots = add_child_autofree(EnemyShots.new())
	shots.setup(self)
	shots.set_process(false)
	watch_signals(hero)
	for again: bool in [false, true]:
		GameClock._elapsed += 5.0
		hero.hp = hero.max_hp()
		shots.fire(lich.position, hero, 10.0, "lich", 5, null, 0.0, 0.0, -1.0, lich)
		if again:
			# It fell, and a spawn took its node while the shot flew.
			lich.serial += 1
		while shots.in_flight() > 0:
			shots._process(0.02)
		assert_lt(hero.hp, hero.max_hp(), "the shot lands either way")
		assert_signal_emit_count(hero, "struck", 1, "the newcomer struck nobody" if again else "by the shooter")


func test_ultimate_slow_also_slows_the_castles_shooters() -> void:
	var garrison: SiegeGarrison = autofree(SiegeGarrison.new())
	garrison.rules = SiegeRules.read("castle")["garrison"]
	var shots: EnemyShots = add_child_autofree(EnemyShots.new())
	shots.setup(self)
	shots.set_process(false)
	var waits: Array[float] = []
	for slowed: bool in [false, true]:
		var archer := _enemy("archer", hero.position + Vector2(100, 0))
		archer.serial = 1
		archer.shots = shots
		var behavior := GarrisonBehavior.new(garrison, archer.flags, archer.position)
		behavior._first_shot_set = true
		archer.behavior = behavior
		if slowed:
			archer.slow_blows(2.0, 100.0)
		behavior.update(archer, 0.01)
		assert_eq(archer.sprite.current_group(), "shoot")
		waits.append(behavior._next_attack - GameClock.now())
	assert_almost_eq(waits[1], waits[0] * 2.0, 0.001, "half as often")


func test_area_attacks_take_in_the_heros_creatures() -> void:
	var dragon := _enemy("red_dragon")
	assert_eq(dragon.ability_reach, float(EnemyAbilities.entry("breath")["reach"]), "breath reaches further")
	var magog := _enemy("magog")
	assert_eq(magog.ability_burst, float(EnemyAbilities.entry("fireball")["burst"]))
	assert_eq(_enemy("gog").ability_burst, 0.0)
	_stack("skeleton")
	_stack("zombie", Vector2(0, 40))
	_stack("wight", Vector2(3000, 0))
	EnemyAbilities.on_hit(dragon, hero, 1.0, true)
	assert_eq(EnemyAbilities.tally["breath"]["times"], 1)
	assert_eq(float(EnemyAbilities.tally["breath"]["amount"]), 2.0, "both stacks in its area")
	# A Fireball takes in those near where it burst, and only by its shot.
	EnemyAbilities.on_hit(magog, hero, 1.0, false, hero.position + Vector2(3000, 0))
	assert_eq(float(EnemyAbilities.tally["fireball"]["amount"]), 1.0)
	EnemyAbilities.on_hit(magog, hero, 1.0, true)
	assert_eq(EnemyAbilities.tally["fireball"]["times"], 1)


func test_an_abilitys_family_comes_from_its_entry() -> void:
	assert_eq(EnemyAbilities.kind("disease"), EnemyAbilities.AFFLICTION)
	assert_eq(EnemyAbilities.kind("paralyze"), EnemyAbilities.HOLD)
	assert_eq(EnemyAbilities.kind("bloodlust"), EnemyAbilities.CASTER)
	assert_eq(EnemyAbilities.kind("resistance_aura"), EnemyAbilities.RESISTANCE)
	assert_eq(EnemyAbilities.kind("life_drain"), "", "one with rules of its own")
	assert_true(EnemyAbilities.holds("binding"))
	assert_false(EnemyAbilities.holds("curse"))
	assert_eq(EnemyAbilities.creature_values("paralyze"), {"held": 1.0})
	# The data decides, not a list in the script.
	EnemyAbilities.override("paralyze", "kind", EnemyAbilities.AFFLICTION)
	assert_false(EnemyAbilities.holds("paralyze"))
	assert_eq(EnemyAbilities.creature_values("paralyze"), {})
	EnemyAbilities.clear_overrides()
	assert_true(EnemyAbilities.holds("paralyze"))
