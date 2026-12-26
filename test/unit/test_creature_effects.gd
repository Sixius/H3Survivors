extends GutTest
## What spells and abilities leave on a Creature for a while: each effect's
## numbers while it lasts, its end, and a pooled creature starting clean.

const CREATURE := preload("res://scenes/creature.tscn")
const HERO := preload("res://scenes/hero.tscn")


var _elapsed := 0.0


func before_each() -> void:
	_elapsed = GameClock._elapsed


func after_each() -> void:
	GameClock._elapsed = _elapsed


# A still creature of Castle's with a damage range of 2 to 10 and 5 Defense.
func _enemy() -> Creature:
	var enemy: Creature = add_child_autofree(CREATURE.instantiate())
	enemy.launch(EnemyFactory.create(ContentFilter.creatures("castle")[0]), null, null)
	enemy.set_process(false)
	enemy.min_damage = 2.0
	enemy.damage = 10.0
	enemy.defense = 5.0
	return enemy


func test_nothing_is_on_a_new_creature() -> void:
	var enemy := _enemy()
	assert_eq(enemy.damage_dealt(), 10.0)
	assert_eq(enemy.defense_now(), 5.0)
	assert_eq(enemy.shot_mult(), 1.0)
	assert_eq(enemy.effect_left(Creature.SICK), 0.0)
	assert_false(enemy.is_blind() or enemy.is_stuck() or enemy.is_berserk() or enemy.is_boosted())


func test_each_effect_changes_its_numbers() -> void:
	var enemy := _enemy()
	enemy.sicken(0.5, 2.0, 10.0)
	assert_almost_eq(enemy.damage_dealt(), 5.0, 0.0001, "disease halves the blow")
	assert_almost_eq(enemy.defense_now(), 3.0, 0.0001, "and takes Defense")
	enemy.weaken(0.2, 10.0)
	assert_almost_eq(enemy.damage_dealt(), 4.0, 0.0001, "Weakness on top")
	enemy.boost(2.0, 4.0, 10.0)
	assert_almost_eq(enemy.damage_dealt(), 8.0, 0.0001, "a caster's spell on top")
	assert_almost_eq(enemy.defense_now(), 7.0, 0.0001)
	enemy.curse(10.0, 0.5)
	assert_almost_eq(enemy.damage_dealt(), 2.0 * 0.5 * 0.8 * 2.0 * 0.5, 0.0001, "cursed: from the bottom of the range")
	enemy.forget(0.25, 10.0)
	assert_almost_eq(enemy.shot_mult(), 0.75, 0.0001)
	enemy.forget(1.5, 10.0)
	assert_eq(enemy.shot_mult(), 0.0, "it forgets to shoot")
	enemy.guard("fire", 0.5, 10.0)
	assert_eq(enemy.spell_guard("fire"), 0.5)
	assert_eq(enemy.spell_guard("air"), 1.0, "only its own school")


func test_an_effect_ends_with_its_time() -> void:
	var enemy := _enemy()
	enemy.weaken(0.5, 4.0)
	enemy.blind(6.0)
	enemy.go_berserk(6.0, 120.0)
	assert_almost_eq(enemy.effect_left(Creature.WEAK), 4.0, 0.0001)
	assert_eq(enemy.berserk_seek(), 120.0)
	GameClock._elapsed += 5.0
	assert_eq(enemy.damage_dealt(), 10.0, "Weakness is over")
	assert_eq(enemy.effect_left(Creature.WEAK), 0.0)
	assert_true(enemy.is_blind() and enemy.is_berserk(), "the longer ones go on")
	assert_almost_eq(enemy.effect_left(Creature.BLIND), 1.0, 0.0001)
	GameClock._elapsed += 2.0
	assert_false(enemy.is_blind() or enemy.is_berserk())
	assert_eq(enemy.berserk_seek(), 0.0)


func test_the_stronger_weakness_and_curse_stay() -> void:
	var enemy := _enemy()
	enemy.weaken(0.5, 10.0)
	enemy.weaken(0.1, 20.0)
	assert_almost_eq(enemy.damage_dealt(), 5.0, 0.0001, "a weaker one changes nothing")
	assert_almost_eq(enemy.effect_left(Creature.WEAK), 10.0, 0.0001)
	enemy.weaken(0.5, 12.0)
	assert_almost_eq(enemy.effect_left(Creature.WEAK), 12.0, 0.0001, "one as strong starts it anew")
	enemy.weaken(0.6, 4.0)
	assert_almost_eq(enemy.damage_dealt(), 4.0, 0.0001, "a stronger one takes its place")
	GameClock._elapsed += 5.0
	enemy.weaken(0.1, 2.0)
	assert_almost_eq(enemy.damage_dealt(), 9.0, 0.0001, "once it is over any will do")
	enemy.curse(10.0, 0.25)
	enemy.curse(20.0)
	assert_almost_eq(enemy.effect_left(Creature.CURSED), 10.0, 0.0001, "the Hero's Curse stays")
	enemy.curse(20.0, 0.5)
	assert_almost_eq(enemy.effect_left(Creature.CURSED), 20.0, 0.0001)


func test_quicksand_keeps_the_longer() -> void:
	var enemy := _enemy()
	enemy.stick(8.0)
	enemy.stick(3.0)
	assert_almost_eq(enemy.effect_left(Creature.STUCK), 8.0, 0.0001, "a shorter one doesn't cut it short")
	enemy.stick(12.0)
	assert_almost_eq(enemy.effect_left(Creature.STUCK), 12.0, 0.0001)
	assert_eq(enemy.speed_mult(), 0.0)


func test_a_blow_wakes_the_blind_and_dispel_ends_casters_spells() -> void:
	var enemy := _enemy()
	enemy.blind(10.0)
	enemy.take_damage(1.0)
	assert_false(enemy.is_blind())
	assert_false(enemy.dispel(), "nothing of a caster's on it")
	enemy.boost(2.0, 0.0, 10.0)
	enemy.guard("fire", 0.5, 10.0)
	enemy.weaken(0.5, 10.0)
	assert_true(enemy.dispel())
	assert_false(enemy.is_boosted())
	assert_eq(enemy.spell_guard("fire"), 1.0)
	assert_almost_eq(enemy.damage_dealt(), 5.0, 0.0001, "the Hero's Weakness stays")


func test_luck_and_morale_last_their_time() -> void:
	var enemy := _enemy()
	enemy.change_luck(-2, 5.0)
	enemy.change_morale(-1, 5.0)
	assert_eq(enemy.luck(), -2)
	assert_eq(enemy.morale(), -1)
	GameClock._elapsed += 6.0
	assert_eq(enemy.luck(), 0)
	assert_eq(enemy.morale(), 0)


func test_berserk_spreads_for_the_time_left() -> void:
	var enemy := _enemy()
	var victim := _enemy()
	enemy.go_berserk(10.0, 90.0, false)
	enemy.spread_berserk(victim)
	assert_false(victim.is_berserk(), "plain Berserk doesn't spread")
	enemy.go_berserk(10.0, 90.0, true)
	GameClock._elapsed += 4.0
	enemy.spread_berserk(victim)
	assert_almost_eq(victim.effect_left(Creature.BERSERK), 6.0, 0.0001)
	assert_eq(victim.berserk_seek(), 90.0)


func test_one_made_berserk_mid_hop_comes_down_first() -> void:
	var hero: Hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("sandro"))
	hero.set_process(false)
	hero.position = Vector2(3000, 0)
	for ambush: bool in [false, true]:
		var enemy := _enemy()
		enemy.target = hero
		enemy.behavior._start_hop(enemy.position, Vector2(100, 0), 1.0, 40.0)
		if ambush:
			enemy.behavior = AmbushHopBehavior.new(enemy, Vector2(100, 0), 40.0, 1.0)
		enemy.tick(0.5)
		assert_lt(enemy.sprite.position.y, 0.0, "in the air")
		enemy.go_berserk(100.0, 100.0)
		assert_true(enemy.behavior.is_hopping())
		enemy.tick(0.25)
		enemy.tick(0.3)
		assert_eq(enemy.sprite.position.y, 0.0)
		assert_eq(enemy.z_index, 0)
		assert_eq(enemy.position, Vector2(100, 0), "where it was to land")
		assert_false(enemy.behavior.is_hopping())


func test_a_shot_begun_is_lost_to_berserk_and_flight() -> void:
	var hero: Hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("sandro"))
	hero.set_process(false)
	var garrison: SiegeGarrison = autofree(SiegeGarrison.new())
	var enemy := _enemy()
	enemy.target = hero
	for behavior: CreatureBehavior in [CreatureBehavior.for_flags(["ranged"]),
			GarrisonBehavior.new(garrison, [], Vector2.ZERO)]:
		var shooting: CreatureBehavior = behavior._out if behavior is GarrisonBehavior else behavior
		shooting._pending = {"target": hero, "damage": 5.0}
		shooting._second_at = GameClock.now() + 1.0
		behavior.rampage(enemy, 0.01)
		assert_true(shooting._pending.is_empty() and shooting._second_at < 0.0)
	var fleeing := CreatureBehavior.for_flags(["ranged"])
	fleeing._pending = {"target": hero, "damage": 5.0}
	fleeing._second_at = GameClock.now() + 1.0
	fleeing.flee(enemy, 0.01)
	assert_true(fleeing._pending.is_empty() and fleeing._second_at < 0.0)


func test_a_devil_gone_berserk_while_vanishing_comes_back() -> void:
	var hero: Hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("sandro"))
	hero.set_process(false)
	hero.position = Vector2(3000, 0)
	var devil: Creature = add_child_autofree(CREATURE.instantiate())
	devil.launch(EnemyFactory.create(EnemyAbilities.raw_of("devil")), hero, null)
	devil.set_process(false)
	if not Blink.can(devil.sprite):
		pending("needs the imported Devil art")
		return
	for i in 500:
		GameClock._elapsed += 0.02
		devil.tick(0.02)
		if devil.sprite.current_group() == "vanish":
			break
	assert_eq(devil.sprite.current_group(), "vanish")
	devil.go_berserk(10.0, 100.0)
	devil.tick(0.02)
	assert_eq(devil.sprite.current_group(), "appear")


func test_a_devil_is_frozen_only_once_its_teleport_is_over() -> void:
	var hero: Hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("sandro"))
	hero.set_process(false)
	hero.position = Vector2(3000, 0)
	for how: String in ["blind", "tactics"]:
		var devil: Creature = add_child_autofree(CREATURE.instantiate())
		devil.launch(EnemyFactory.create(EnemyAbilities.raw_of("devil")), hero, null)
		devil.set_process(false)
		if not Blink.can(devil.sprite):
			pending("needs the imported Devil art")
			return
		devil.sprite.set_outline(Color.RED, 1.0)
		assert_eq(devil.sprite._outline.get_shader_parameter("outline_width"), 1.0)
		for i in 500:
			GameClock._elapsed += 0.02
			devil.tick(0.02)
			if devil.sprite.current_group() == "vanish":
				break
		assert_eq(devil.sprite.current_group(), "vanish")
		assert_eq(devil.sprite._outline.get_shader_parameter("outline_width"), 0.0, "no line round loose flames")
		if how == "blind":
			devil.blind(1000.0)
		else:
			Tactics.frozen_until = GameClock.now() + 1000.0
		var from := devil.position
		devil.tick(0.02)
		assert_eq(devil.sprite._sprite.speed_scale, 1.0, "%s: its flames play on" % how)
		for group: String in ["vanish", "appear"]:
			assert_eq(devil.sprite.current_group(), group)
			devil.sprite._sprite.stop()
			devil.sprite._on_animation_finished()
			devil.tick(0.02)
		assert_gt(devil.position.x, from.x, "%s: the jump is made" % how)
		var landed := devil.position
		for i in 100:
			GameClock._elapsed += 0.02
			devil.tick(0.02)
		assert_eq(devil.position, landed, "%s: then it stands frozen" % how)
		assert_eq(devil.sprite._sprite.speed_scale, 0.0)
		assert_eq(devil.sprite._outline.get_shader_parameter("outline_width"), 1.0, "its line is back")
		Tactics.frozen_until = 0.0


func test_a_pooled_creature_starts_clean() -> void:
	var enemy := _enemy()
	for effect: Callable in [enemy.sicken.bind(0.5, 2.0, 99.0), enemy.curse.bind(99.0), enemy.weaken.bind(0.5, 99.0),
			enemy.blind.bind(99.0), enemy.forget.bind(1.0, 99.0), enemy.stick.bind(99.0),
			enemy.change_luck.bind(-3, 99.0), enemy.change_morale.bind(-3, 99.0),
			enemy.go_berserk.bind(99.0, 50.0, true), enemy.boost.bind(3.0, 9.0, 99.0),
			enemy.guard.bind("fire", 0.1, 99.0)]:
		effect.call()
	# As the pool hands it out again.
	enemy.launch(EnemyFactory.create(ContentFilter.creatures("castle")[0]), null, null)
	enemy.set_process(false)
	enemy.damage = 10.0
	enemy.defense = 5.0
	for id: StringName in [Creature.SICK, Creature.CURSED, Creature.WEAK, Creature.BLIND, Creature.FORGETFUL,
			Creature.STUCK, Creature.LUCK, Creature.MORALE, Creature.BERSERK, Creature.BOOSTED, Creature.GUARDED]:
		assert_eq(enemy.effect_left(id), 0.0, str(id))
	assert_eq(enemy.damage_dealt(), 10.0)
	assert_eq(enemy.defense_now(), 5.0)
	assert_eq(enemy.shot_mult(), 1.0)
	assert_eq(enemy.speed_mult(), 1.0)
	assert_eq(enemy.spell_guard("fire"), 1.0)


func test_every_tier_of_stack_has_an_outline() -> void:
	var lines: Dictionary = JsonFile.feel("outlines")["elites"]
	for tier: String in ["blue", "red"]:
		assert_true(lines.has(tier), tier)


func test_dispel_ends_a_casters_haste() -> void:
	var enemy := _enemy()
	enemy.apply_speed_effect(Creature.HASTED, 0.3, 6.0)
	assert_true(enemy.dispel())
	assert_false(enemy.dispel(), "nothing left on it")


func test_berserk_spreads_only_to_those_it_can_touch() -> void:
	var enemy := _enemy()
	var immune := _enemy()
	var other := _enemy()
	enemy.go_berserk(10.0, 90.0, true, 0.0, func(creature: Creature) -> bool: return creature != immune)
	enemy.spread_berserk(immune)
	enemy.spread_berserk(other)
	assert_false(immune.is_berserk())
	assert_true(other.is_berserk())
	other.spread_berserk(immune)
	assert_false(immune.is_berserk(), "nor from one that caught it")
