extends GutTest
## What Ultimate spells do over time in the world: waves over the ground, a ray
## sweeping a cone, flames flying off, a wall that throws back, stacks that
## strike faster and shoot through enemies.

const HERO := preload("res://scenes/hero.tscn")
const CREATURE := preload("res://scenes/creature.tscn")
const TOWNS: Array[String] = ["castle", "tower", "rampart", "necropolis"]
const FRAME := 0.05

var hero: Hero
var allies: AllyManager
var _elapsed := 0.0


func before_each() -> void:
	_elapsed = GameClock._elapsed
	GameClock._elapsed = 100.0
	Rng.seed_run(7)
	for town in TOWNS:
		SaveData.reset_town(town)
		SaveData.add_building(town, TownRules.GRAIL, {})
	hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("sandro"))
	hero.set_process(false)
	hero.spellbook.set_process(false)
	hero.position = Vector2(4000, 4000)
	allies = add_child_autofree(AllyManager.new())
	allies.setup(hero, add_child_autofree(Node2D.new()))
	allies.set_process(false)
	for ally in allies.all():
		allies.remove(ally.creature_id)
	hero.spellbook.allies = allies


func after_each() -> void:
	GameClock._elapsed = _elapsed
	for town in TOWNS:
		SaveData.reset_town(town)


# The Hero knows the spell at that level.
func _learn(id: String, level := 4) -> SpellBase:
	hero.spellbook.acquire(id)
	for i in level - 1:
		hero.spellbook.level_up(id)
	return hero.spellbook.get_spell(id)


func test_only_a_summoned_elemental_holds_back_another_kind() -> void:
	var spell := _learn("water_elemental", 1)
	var guest := allies.add_spell_guest(EnemyAbilities.raw_of("fire_elemental"), hero.position, 60.0, 1.0)
	assert_true(spell.has_target(), "one cloned or hypnotized doesn't count")
	guest.summoned = true
	assert_false(spell.has_target())


func test_the_elemental_spells_take_turns() -> void:
	var fire := _learn("fire_elemental", 1)
	var water := _learn("water_elemental", 1)
	fire.mana = fire.mana_cost()
	water.mana = water.mana_cost()
	assert_false(fire.yields() or water.yields(), "neither cast yet: the first ready goes")
	fire.last_cast = GameClock.now()
	assert_true(fire.yields(), "the other was cast longer ago")
	assert_false(water.yields())
	water.mana = 0.0
	assert_false(fire.yields(), "one that isn't ready keeps nobody waiting")


# A tough creature standing that far from the Hero.
func _enemy(away: Vector2, id := "pikeman") -> Creature:
	var enemy: Creature = add_child_autofree(CREATURE.instantiate())
	enemy.launch(EnemyFactory.create(EnemyAbilities.raw_of(id)), hero, null)
	enemy.set_process(false)
	enemy.speed = 0.0
	enemy.max_hp = 1e6
	enemy.hp = 1e6
	enemy.move_to(hero.position + away)
	return enemy


# Lets the spell work on for that long.
func _go_on(spell: SpellBase, seconds: float) -> void:
	for i in roundi(seconds / FRAME):
		GameClock._elapsed += FRAME
		spell.update(FRAME)


func _hurt(enemy: Creature) -> bool:
	return enemy.hp < enemy.max_hp


func test_ultimate_death_ripple_runs_out_and_strikes_each_enemy_once() -> void:
	var spell := _learn("death_ripple")
	var near := _enemy(Vector2(50, 0))
	var far := _enemy(Vector2(0, spell.stat("area") - 10.0))
	assert_true(spell.fire())
	_go_on(spell, 0.3)
	assert_true(_hurt(near))
	assert_false(_hurt(far), "the wave isn't there yet")
	var left := near.hp
	_go_on(spell, spell.stat("radiate"))
	assert_true(_hurt(far))
	assert_eq(near.hp, left, "struck once")
	assert_eq(spell._waves.size(), 0, "the wave is gone")


func test_ultimate_destroy_undead_is_a_constant_aura_for_the_undead_only() -> void:
	var spell := _learn("destroy_undead")
	var undead := _enemy(Vector2(60, 0), "zombie")
	var boss := _enemy(Vector2(-60, 0), "zombie")
	boss.is_boss = true
	var living := _enemy(Vector2(0, 60))
	assert_true(spell.fire())
	_go_on(spell, 1.5)
	assert_false(undead.is_alive(), "a plain undead is destroyed, whatever its Hit Points")
	var once := boss.hp
	assert_true(_hurt(boss) and boss.is_alive(), "a boss takes the damage")
	assert_true(spell.holds_back(), "one cast lasts")
	_go_on(spell, spell.stat("constant"))
	assert_lt(boss.hp, once, "struck again without another cast")
	assert_false(_hurt(living))
	# It follows the Hero.
	var other := _enemy(Vector2(900, 0), "zombie")
	hero.position += Vector2(860, 0)
	_go_on(spell, spell.stat("constant") + spell.stat("radiate"))
	assert_false(other.is_alive())
	spell.clear()
	assert_false(spell.holds_back())


func test_ultimate_disrupting_ray_sweeps_its_cone_one_side_to_the_other() -> void:
	var spell := _learn("disrupting_ray")
	var middle := _enemy(Vector2(100, 0))
	middle.hp = 2e6
	middle.max_hp = 2e6
	var half := deg_to_rad(spell.stat("sweep")) / 2.0
	var first := _enemy(Vector2.from_angle(-half * 0.8) * 100.0)
	var last := _enemy(Vector2.from_angle(half * 0.8) * 100.0)
	var outside := _enemy(Vector2.from_angle(half + 0.6) * 100.0)
	var defense := middle.defense_now()
	assert_true(spell.fire())
	_go_on(spell, spell.stat("sweep_seconds") / 4.0)
	assert_lt(first.defense_now(), defense)
	assert_eq(last.defense_now(), defense, "not there yet")
	_go_on(spell, spell.stat("sweep_seconds"))
	for enemy: Creature in [first, middle, last]:
		assert_almost_eq(enemy.defense_now(), maxf(defense - spell.stat("effect"), 0.0), 0.001, "once each")
	assert_eq(outside.defense_now(), defense)
	assert_false(spell.is_busy())


func test_ultimate_inferno_blasts_the_same_spot_twice() -> void:
	var spell := _learn("inferno")
	var enemy := _enemy(Vector2(120, 0))
	assert_true(spell.fire())
	_go_on(spell, spell.stat("delay") + FRAME)
	var once := enemy.max_hp - enemy.hp
	assert_gt(once, 0.0)
	_go_on(spell, spell.stat("repeat_delay") + FRAME)
	assert_almost_eq(enemy.max_hp - enemy.hp, once * 2.0, 0.5)
	_go_on(spell, 3.0)
	assert_almost_eq(enemy.max_hp - enemy.hp, once * 2.0, 0.5, "and no more")


func test_fire_shields_flames_fly_on_when_it_is_cast_again_at_once() -> void:
	var spell := _learn("fire_shield")
	_enemy(Vector2(60, 0))
	assert_true(spell.fire())
	_go_on(spell, spell.stat("duration") + FRAME)
	assert_eq(spell._flying.size(), 5)
	assert_true(spell.fire())
	assert_eq(spell._flying.size(), 5, "a new cast leaves them flying")
	var far := _enemy((spell._flying[0]["direction"] as Vector2) * (spell.stat("area") + 100.0))
	_go_on(spell, 0.6)
	assert_true(_hurt(far), "through the enemies in their way")
	assert_eq(spell._flying.size(), 0)


func test_force_field_stands_on_both_sides_from_expert() -> void:
	var spell := _learn("force_field", 3)
	_enemy(Vector2(140, 0))
	assert_true(spell.fire())
	var spots: Array = spell._groups[0]["spots"]
	assert_eq(spots.size(), 6)
	assert_eq(spots.filter(func(spot: Vector2) -> bool: return spot.x > hero.position.x).size(), 3)
	assert_eq(spots.filter(func(spot: Vector2) -> bool: return spot.x < hero.position.x).size(), 3)


func test_a_force_field_and_quicksand_wait_for_enemies_on_foot() -> void:
	var enemy := _enemy(Vector2(140, 0))
	enemy.airborne = true
	assert_false(_learn("force_field", 1).has_target())
	assert_false(_learn("quicksand", 1).has_target())
	enemy.airborne = false
	assert_true(hero.spellbook.get_spell("force_field").has_target())
	assert_true(hero.spellbook.get_spell("quicksand").has_target())


func test_ice_bolt_and_fireball_aim_past_the_immune() -> void:
	var ice := _learn("ice_bolt", 1)
	var fire := _learn("fireball", 1)
	_enemy(Vector2(60, 0), "black_dragon")
	assert_false(ice.has_target())
	assert_false(fire.has_target())
	var pikeman := _enemy(Vector2(120, 0))
	assert_eq(ice._target(), pikeman)
	assert_true(fire.has_target())


func test_fire_shield_waits_for_an_enemy_it_can_hurt() -> void:
	var spell := _learn("fire_shield", 1)
	_enemy(Vector2(60, 0), "black_dragon")
	assert_false(spell.has_target())
	_enemy(Vector2(-60, 0))
	assert_true(spell.has_target())


func test_an_artifacts_spell_is_filled_with_the_rest() -> void:
	hero.artifacts.equip("titans_thunder")
	hero.spellbook.fill_mana()
	var bolt := hero.spellbook.get_spell("titans_lightning_bolt")
	assert_not_null(bolt, "there before the first frame")
	assert_almost_eq(bolt.mana, bolt.mana_cost(), 0.001)


func test_ultimate_haste_grows_with_its_specialist() -> void:
	hero.skills.set_specialty({"spell": "haste", "per_level": 0.03})
	hero.skills.set_hero_level(1)
	assert_eq(allies.add("skeleton"), "")
	var stack := allies.army_ally("skeleton")
	stack.set_process(false)
	var spell := _learn("haste")
	assert_true(spell.fire())
	var before := stack.buff("speed")
	hero.skills.set_hero_level(20)
	spell.update(FRAME)
	assert_gt(stack.buff("speed"), before)


func test_ultimate_force_field_throws_back_in_a_slide() -> void:
	var spell := _learn("force_field")
	var enemy := _enemy(Vector2(140, 0))
	assert_true(spell.fire())
	enemy.move_to((spell._groups[0]["spots"] as Array)[1])
	var from := enemy.position
	enemy.behavior._start_hop(from, from + Vector2(50, 0), 1.0, 40.0)
	spell.update(FRAME)
	assert_false(enemy.is_thrown(), "not one in the air on a hop")
	enemy.behavior._hop_done = -1.0
	spell.update(FRAME)
	assert_true(enemy.is_thrown())
	assert_eq(enemy.position, from, "not set down there at once")
	enemy._slide(spell.stat("throw_seconds") / 2.0)
	var halfway := enemy.position.distance_to(from)
	assert_gt(halfway, 0.0)
	enemy._slide(spell.stat("throw_seconds"))
	assert_false(enemy.is_thrown())
	assert_gt(enemy.position.distance_to(from), halfway)
	assert_gte(enemy.position.distance_to(from), spell.stat("throw"))


func test_ultimate_forgetfulness_is_for_good_and_goes_on_to_others() -> void:
	var spell := _learn("forgetfulness")
	var archer := _enemy(Vector2(100, 0), "archer")
	assert_true(spell.fire())
	assert_eq(archer.shot_mult(), 0.0)
	GameClock._elapsed += 600.0
	assert_eq(archer.shot_mult(), 0.0)
	assert_false(spell.has_target(), "nobody left who can shoot")
	_enemy(Vector2(0, 100), "archer")
	assert_true(spell.has_target())


func test_ultimate_slayer_is_against_every_level_7_creature() -> void:
	assert_eq(allies.add("skeleton"), "")
	var stack := allies.army_ally("skeleton")
	stack.set_process(false)
	var spell := _learn("slayer")
	assert_true(spell.fire())
	var giant := _enemy(Vector2(90, 0), "ghost_dragon")
	var small := _enemy(Vector2(0, 90))
	for level_7: String in ["archangel", "bone_dragon"]:
		assert_almost_eq(stack.added_against(_enemy(Vector2(0, -90), level_7), "attack"), 12.0, 0.001, level_7)
	assert_almost_eq(stack.added_against(giant, "damage"), 8.0, 0.001)
	assert_eq(stack.added_against(small, "attack"), 0.0)
	assert_gt(stack.damage_against(0.0, 2, giant), stack.damage_against(0.0, 2, small) * 4.0)
	GameClock._elapsed += spell.stat("duration") + 0.1
	assert_eq(stack.added_against(giant, "damage"), 0.0)


func test_ultimate_bloodlust_and_frenzy_quicken_the_blows() -> void:
	assert_eq(allies.add("skeleton"), "")
	var stack := allies.army_ally("skeleton")
	stack.set_process(false)
	assert_eq(stack.attack_pace(), 1.0)
	for id: String in ["bloodlust", "frenzy"]:
		var spell := _learn(id)
		assert_true(spell.fire(), id)
		assert_almost_eq(stack.attack_pace(), 1.5, 0.001, id)
		hero.spellbook.remove(id)
		assert_eq(stack.attack_pace(), 1.0, id)


func test_ultimate_precisions_shots_fly_on_through_enemies() -> void:
	assert_eq(allies.add("lich"), "")
	var lich := allies.army_ally("lich")
	lich.set_process(false)
	lich.position = hero.position
	var target := _enemy(Vector2(100, 0))
	var behind := _enemy(Vector2(170, 0))
	var aside := _enemy(Vector2(170, 90))
	_learn("precision")
	for pierces: bool in [false, true]:
		if pierces:
			assert_true(hero.spellbook.get_spell("precision").fire())
		allies._shots.clear()
		target.hp = target.max_hp
		allies.shoot(lich.position, target, 10.0, lich, 10)
		for i in 60:
			allies._process(FRAME)
		assert_true(_hurt(target))
		assert_eq(_hurt(behind), pierces)
		assert_false(_hurt(aside))
		assert_eq(allies._shots.size(), 0, "the shot ends with its range")


func test_fire_wall_rises_burns_and_dies_down() -> void:
	if not AssetDB.has_texture("spell/fire_wall/rise"):
		pending("needs the spell's art imported")
		return
	var spell := _learn("fire_wall", 1)
	_enemy(Vector2(100, 0))
	assert_true(spell.fire())
	var looks: Array[String] = []
	while spell.is_busy():
		if looks.is_empty() or looks[-1] != spell._groups[0]["look"]:
			looks.append(spell._groups[0]["look"])
		_go_on(spell, FRAME)
	assert_eq(looks, ["rise", "effect", "end"] as Array[String])


func test_titans_bolt_fades_out() -> void:
	if not AssetDB.has_texture("spell/titans_lightning_bolt/effect"):
		pending("needs the spell's art imported")
		return
	var bolt := hero.spellbook.impact("spell/titans_lightning_bolt/effect", hero.position, null, 0.6)
	GameClock._elapsed += 0.3
	hero.spellbook.update_effects()
	assert_almost_eq(bolt.modulate.a, 0.5, 0.01)
	var showing := hero.spellbook.effects_in_use()
	GameClock._elapsed += 0.4
	hero.spellbook.update_effects()
	assert_eq(hero.spellbook.effects_in_use(), showing - 1)


func test_ultimate_slow_also_slows_the_blows() -> void:
	var enemy := _enemy(Vector2(50, 0))
	var spell := _learn("slow", 3)
	assert_true(spell.fire())
	assert_eq(enemy.blow_gap_mult(), 1.0, "not at Expert")
	hero.spellbook.level_up("slow")
	assert_true(spell.fire())
	assert_eq(enemy.blow_gap_mult(), 2.0, "half as often")
	GameClock._elapsed += spell.stat("duration") + 0.1
	assert_eq(enemy.blow_gap_mult(), 1.0)


func test_ultimate_curse_jumps_from_the_fallen_to_the_nearest() -> void:
	var first := _enemy(Vector2(50, 0))
	var spell := _learn("curse")
	assert_true(spell.fire())
	assert_gt(first.effect_left(Creature.CURSED), 0.0)
	var near := [_enemy(Vector2(70, 0)), _enemy(Vector2(50, 30))]
	var further := _enemy(Vector2(50, 60))
	var far := _enemy(Vector2(50, 400))
	GameClock._elapsed += 3.0
	first.take_damage(first.hp, true)
	for enemy: Creature in near:
		assert_almost_eq(enemy.effect_left(Creature.CURSED), spell.stat("duration"), 0.01, "its time starts over")
	assert_eq(further.effect_left(Creature.CURSED), 0.0, "the 2 nearest only")
	assert_eq(far.effect_left(Creature.CURSED), 0.0)
	(near[0] as Creature).take_damage(1e7, true)
	assert_gt(further.effect_left(Creature.CURSED), 0.0, "and on from those")


func test_ultimate_weakness_misfortune_and_sorrow() -> void:
	var enemy := _enemy(Vector2(50, 0))
	assert_true(enemy.slows_hero())
	assert_true(_learn("weakness").fire())
	assert_false(enemy.slows_hero(), "a weakened enemy doesn't slow the Hero")
	assert_eq(enemy.luck_against(), 0)
	assert_true(_learn("misfortune").fire())
	assert_eq(enemy.luck_against(), 2)
	assert_true(_learn("sorrow").fire())
	assert_false(enemy.is_stunned())
	var let_go := false
	for i in 400:
		if enemy.morale_roll() < 0:
			let_go = true
			break
	assert_true(let_go, "low morale lets a blow go by sooner or later")
	assert_true(enemy.is_stunned(), "and then it stands frozen")
	GameClock._elapsed += 1.1
	assert_false(enemy.is_stunned(), "for a second")


func test_ultimate_misfortune_makes_the_heros_creatures_luckier_against_them() -> void:
	assert_eq(allies.add("skeleton"), "")
	var stack := allies.army_ally("skeleton")
	stack.set_process(false)
	var enemy := _enemy(Vector2(50, 0))
	var other := _enemy(Vector2(50, 500))
	assert_true(_learn("misfortune").fire())
	assert_eq(stack.luck_against(enemy), stack.luck() + 2)
	assert_eq(stack.luck_against(other), stack.luck())


func test_ultimate_fortune_splashes_a_lucky_blow() -> void:
	assert_eq(allies.add("skeleton"), "")
	var stack := allies.army_ally("skeleton")
	stack.set_process(false)
	var spell := _learn("fortune")
	assert_true(spell.fire())
	assert_eq(stack.buff("luck"), 2.0, "Expert's luck")
	assert_eq(stack.buff("luck_splash"), 18.0)
	var struck := _enemy(Vector2(100, 0))
	var beside := _enemy(Vector2(100, 0) + Vector2(struck.radius * 2.0 + 10.0, 0))
	var apart := _enemy(Vector2(100, 200))
	stack.splash(struck, 50.0, stack.buff("luck_splash"))
	assert_false(_hurt(struck), "the blow itself is its own")
	assert_true(_hurt(beside))
	assert_false(_hurt(apart))


func test_a_grand_elfs_second_arrow_has_the_same_luck_as_the_first() -> void:
	hero.town = "rampart"
	assert_eq(allies.add("grand_elf"), "")
	var elves := allies.army_ally("grand_elf")
	elves.set_process(false)
	var first := _enemy(Vector2(100, 0))
	var second := _enemy(Vector2(0, 100))
	elves.add_buff("test", {"luck_splash": 24.0}, 1000.0)
	# Only what Ultimate Misfortune put on them makes a shot at them lucky.
	for enemy: Creature in [first, second]:
		enemy.change_luck(-3, 1000.0, 3)
	assert_eq(elves.luck(), 0)
	var lucky := 0
	for i in 200:
		elves._pending_shots.clear()
		elves._roll()
		elves._add_arrows(first)
		assert_eq(elves._pending_shots[0]["enemy"], second)
		if float(elves._pending_shots[0]["splash"]) > 0.0:
			lucky += 1
	assert_between(lucky, 5, 60, "about one in eight at +3, each with Ultimate Fortune's splash")


func test_ultimate_mirth_lasts_longer_with_each_enemy_defeated() -> void:
	assert_eq(allies.add("skeleton"), "")
	var stack := allies.army_ally("skeleton")
	stack.set_process(false)
	var spell := _learn("mirth")
	assert_true(spell.fire())
	assert_eq(stack.buff("morale"), 2.0, "Expert's morale")
	var enemy := _enemy(Vector2(50, 0))
	var until: float = spell._lasts_until
	allies.felled.emit(stack, enemy)
	assert_almost_eq(spell._lasts_until, until + 1.0, 0.001)
	GameClock._elapsed += spell.stat("duration") + 0.5
	assert_eq(stack.buff("morale"), 2.0, "the stack keeps it that second longer")
	for i in 100:
		allies.felled.emit(stack, enemy)
	assert_almost_eq(spell._lasts_until, GameClock.now() + 3.0 * Calendar.day_seconds(), 0.001, "never more than 3 Days left")
	GameClock._elapsed += 3.0 * Calendar.day_seconds() + 1.0
	allies.felled.emit(stack, enemy)
	assert_eq(stack.buff("morale"), 0.0, "once over, a defeat brings nothing back")


func test_ultimate_mirth_counts_every_way_a_stack_fells() -> void:
	assert_eq(allies.add("lich"), "")
	var lich := allies.army_ally("lich")
	lich.set_process(false)
	var spell := _learn("mirth")
	assert_true(spell.fire())
	var enemies: Array[Creature] = []
	for i in 4:
		var enemy := _enemy(Vector2(300 * i, 200))
		enemy.hp = 1.0 if i > 0 else enemy.max_hp
		enemies.append(enemy)
	var until: float = spell._lasts_until
	# A Lich's cloud, landing round the one it struck.
	enemies[1].move_to(enemies[0].position + Vector2(5, 0))
	allies._cloud(lich, enemies[0], enemies[0].position, 1000)
	assert_false(enemies[1].is_alive())
	assert_almost_eq(spell._lasts_until, until + 1.0, 0.001, "its cloud")
	# Ultimate Archery's shot flying on.
	allies.shoot(enemies[2].position, enemies[2], 1000.0, lich, 1)
	allies._shots[-1]["chained"] = true
	allies._process(0.01)
	assert_false(enemies[2].is_alive())
	assert_almost_eq(spell._lasts_until, until + 2.0, 0.001, "a shot that flew on")
	# A blow all round or a breath: lands on those beside the one struck too.
	lich.creature_id = "hydra"
	lich.position = enemies[0].position + Vector2(10, 0)
	enemies[3].move_to(lich.position + Vector2(10, 0))
	lich._pending_blow = {"enemy": enemies[0], "serial": enemies[0].serial, "damage": 1.0, "roll": 1000, "hexes": 0.0,
			"lucky": 1.0}
	lich._land_blow()
	assert_true(enemies[0].is_alive())
	assert_false(enemies[3].is_alive())
	assert_almost_eq(spell._lasts_until, until + 3.0, 0.001, "a blow all round")


func test_ultimate_stone_skin_shrugs_off_small_blows() -> void:
	var was: bool = Settings.protection_on_creatures
	Settings.protection_on_creatures = false
	hero.take_damage(2.0)
	assert_lt(hero.hp, hero.max_hp(), "a small blow hurts without it")
	hero.hp = hero.max_hp()
	GameClock._elapsed += 2.0
	var spell := _learn("stone_skin")
	assert_true(spell.fire())
	assert_almost_eq(hero.stats.get_stat("damage_reduction"), 0.18, 0.0001, "Expert's share")
	assert_eq(hero.take_damage(1.0), 0.0)
	assert_eq(hero.hp, hero.max_hp())
	GameClock._elapsed += 2.0
	assert_gt(hero.take_damage(3.0), 0.0, "a blow of 3 lands")
	hero.spellbook.remove("stone_skin")
	assert_eq(hero.stats.get_stat("blow_floor"), 0.0, "gone with the spell")
	Settings.protection_on_creatures = was


func test_ultimate_shield_stops_three_blows_a_cast() -> void:
	var was: bool = Settings.protection_on_creatures
	Settings.protection_on_creatures = false
	var enemy := _enemy(Vector2(20, 0))
	var spell := _learn("shield")
	assert_true(spell.fire())
	for i in 3:
		GameClock._elapsed += 1.0
		assert_eq(hero.take_damage(10.0, true, false, "test", enemy), 0.0, "blow %d" % (i + 1))
	assert_eq(hero.hp, hero.max_hp())
	GameClock._elapsed += 1.0
	assert_gt(hero.take_damage(10.0, true, false, "test", enemy), 0.0, "the fourth lands")
	Settings.protection_on_creatures = was


func test_ultimate_air_shield_slows_the_flyers_near_the_hero() -> void:
	var was: bool = Settings.protection_on_creatures
	Settings.protection_on_creatures = false
	var griffin := _enemy(Vector2(100, 0), "griffin")
	var walker := _enemy(Vector2(0, 100))
	var far := _enemy(Vector2(900, 0), "griffin")
	var spell := _learn("air_shield")
	assert_true(spell.fire())
	spell.update(FRAME)
	assert_lt(griffin.speed_mult(), 1.0)
	assert_eq(walker.speed_mult(), 1.0, "those on foot are left alone")
	assert_eq(far.speed_mult(), 1.0)
	hero.spellbook.remove("air_shield")
	GameClock._elapsed += 1.0
	griffin.tick(FRAME)
	assert_eq(griffin.speed_mult(), 1.0, "it ends with the spell")
	Settings.protection_on_creatures = was


func test_counterstrike_s_stacks_grow_with_its_level_and_ultimate_has_no_limit() -> void:
	hero.town = "castle"
	for id: String in ["pikeman", "archer", "griffin", "swordsman", "monk"]:
		assert_eq(allies.add(id), "")
		allies.army_ally(id).set_process(false)
	var attacker := _enemy(Vector2.ZERO)
	var touching := _enemy(Vector2.ZERO)
	for enemy: Creature in [attacker, touching]:
		enemy.move_to(enemy.contact_spot(hero) + Vector2(1.0 if enemy == attacker else -1.0, 0.0) * enemy.radius)
	var spell := _learn("counterstrike", 1)
	for stacks: int in [1, 3, 5, 5]:
		assert_true(spell.fire())
		for hit in 4:
			hero.struck.emit(attacker)
		var strikes := 0
		for ally in allies.all():
			strikes += ally._answers.size()
		assert_eq(strikes, stacks * (4 if spell.level == 4 else 1), "level %d, four hits in a second" % spell.level)
		GameClock._elapsed += spell.stat("duration") + 1.0
		for ally in allies.all():
			ally._answers.clear()
			ally.remove_buff("spell_counterstrike")
		if spell.level < 4:
			hero.spellbook.level_up("counterstrike")
	assert_true(_hurt(attacker))
	assert_false(_hurt(touching), "only whoever hit the Hero")


func test_a_dragon_immune_to_its_level_is_not_resurrected() -> void:
	hero.stats.add_modifier("test", "spell_power", "flat", 100.0)
	var spell := _learn("resurrection")
	for row: Array in [["rampart", "green_dragon", true], ["rampart", "gold_dragon", false],
			["dungeon", "red_dragon", true], ["dungeon", "black_dragon", false]]:
		hero.town = row[0]
		assert_eq(allies.add(row[1]), "")
		var stack := allies.army_ally(row[1])
		stack.set_process(false)
		assert_eq(stack in spell._eligible(), row[2], row[1])
		assert_true(allies.remove(row[1]))


func test_ultimate_frost_ring_spreads_out_from_the_hero() -> void:
	var spell := _learn("frost_ring")
	var reach: float = spell.spread_reach()
	assert_almost_eq(reach, spell.stat("area") * 1.5, 0.001, "half as large again")
	hero.stats.add_modifier("test_size", "area_mult", "percent", 0.2, {"school": "water"})
	assert_almost_eq(spell.spread_reach(), reach * 1.1, 0.001, "what makes spells larger counts half")
	hero.stats.remove_modifiers("test_size")
	var near := _enemy(Vector2(reach * 0.2, 0))
	var far := _enemy(Vector2(0, reach * 0.85))
	var beyond := _enemy(Vector2(reach + 60.0, 0))
	assert_true(spell.fire())
	_go_on(spell, spell.stat("ring_spread_seconds") * 0.5)
	assert_true(_hurt(near), "the ring starts at the Hero")
	assert_false(_hurt(far), "and has not come that far yet")
	_go_on(spell, spell.stat("ring_spread_seconds"))
	assert_true(_hurt(far))
	assert_false(_hurt(beyond))
	assert_almost_eq(near.max_hp - near.hp, far.max_hp - far.hp, 0.01, "each enemy once")
	assert_true(spell._spreading.is_empty())


func test_ultimate_resurrection_leaves_one_creature_once_a_week() -> void:
	hero.town = "castle"
	assert_eq(allies.add("pikeman"), "")
	var stack := allies.army_ally("pikeman")
	stack.set_process(false)
	hero.stats.add_modifier("test", "spell_power", "flat", 5.0)
	var spell := _learn("resurrection")
	var had := allies.stack(1)
	assert_true(spell.fire())
	assert_eq(allies.stack(1), had, "not while it lasts")
	_go_on(spell, spell.stat("duration") + 0.2)
	assert_almost_eq(allies.stack(1), had + 1.0, 0.0001)
	assert_true(spell.fire())
	_go_on(spell, spell.stat("duration") + 0.2)
	assert_almost_eq(allies.stack(1), had + 1.0, 0.0001, "once a Week")


func test_ultimate_resurrection_s_creature_stays_through_an_upgrade() -> void:
	hero.town = "castle"
	assert_eq(allies.add("pikeman"), "")
	allies.army_ally("pikeman").set_process(false)
	hero.stats.add_modifier("test", "spell_power", "flat", 5.0)
	var spell := _learn("resurrection")
	var had := allies.stack(1)
	assert_true(spell.fire())
	# A Hill Fort while the spell is on.
	assert_has(allies.upgrade_until_week(), "halberdier")
	allies.army_ally("halberdier").set_process(false)
	await wait_physics_frames(2)
	_go_on(spell, spell.stat("duration") + 0.2)
	assert_almost_eq(allies.stack(1), had + 1.0, 0.0001)


func test_basic_bless_passes_by_a_stack_whose_damage_is_always_the_same() -> void:
	hero.town = "castle"
	assert_eq(allies.add("angel"), "")
	var spell := _learn("bless", 1)
	assert_false(spell.has_target(), "nobody it would help: not cast")
	assert_eq(allies.add("pikeman"), "")
	assert_true(spell.fire())
	assert_eq(allies.army_ally("pikeman").buff("max_damage"), 1.0)
	assert_eq(allies.army_ally("angel").buff("max_damage"), 0.0)
	_learn("bless", 3)
	assert_true(spell.fire())
	assert_gt(allies.army_ally("angel").buff("damage_bonus"), 0.0, "Expert's 10% more helps it too")


func test_destroy_undead_below_ultimate_only_hurts() -> void:
	var spell := _learn("destroy_undead", 3)
	var undead := _enemy(Vector2(60, 0), "zombie")
	assert_true(spell.fire())
	assert_true(_hurt(undead) and undead.is_alive())


func test_cure_takes_enemy_abilities_off_only_at_ultimate() -> void:
	var spell := _learn("cure", 3)
	hero.hp = hero.max_hp()
	EnemyAbilities.afflict(hero, "disease")
	assert_true(EnemyAbilities.afflicted(hero))
	assert_false(spell.has_target(), "below Ultimate it is only for wounds")
	hero.hp = hero.max_hp() - 1.0
	assert_true(spell.fire())
	assert_true(EnemyAbilities.afflicted(hero), "the disease stays")
	hero.hp = hero.max_hp()
	hero.spellbook.level_up("cure")
	assert_true(spell.has_target(), "cast for the disease alone")
	assert_true(spell.fire())
	assert_false(EnemyAbilities.afflicted(hero))


func test_ultimate_animate_dead_raises_more_for_the_newly_dead() -> void:
	assert_eq(allies.add("skeleton"), "")
	var spell := _learn("animate_dead")
	var plain: float = spell._raise_points()
	assert_eq(spell.deaths_near(), 0)
	for away: Vector2 in [Vector2(60, 0), Vector2(0, 80), Vector2(2000, 0)]:
		var enemy := _enemy(away)
		enemy.take_damage(enemy.hp, true)
	assert_eq(spell.deaths_near(), 2, "those that died near the Hero")
	assert_almost_eq(spell._raise_points(), plain + 2.0 * spell.stat("death_raise"), 0.01)
	GameClock._elapsed += Calendar.day_seconds() + 0.1
	assert_eq(spell.deaths_near(), 0, "for 1 Day")


func test_an_enemy_stuck_in_quicksand_stands_in_its_defend_pose() -> void:
	var enemy := _enemy(Vector2(200, 0))
	enemy.tick(FRAME)
	assert_ne(enemy.sprite.current_group(), "defend")
	enemy.stick(2.0)
	enemy.tick(FRAME)
	assert_eq(enemy.sprite.current_group(), "defend")
	GameClock._elapsed += 2.1
	enemy.tick(FRAME)
	assert_false(enemy.is_stuck())


func test_an_animation_done_on_the_hero_is_let_go() -> void:
	var was: bool = Settings.protection_on_creatures
	Settings.protection_on_creatures = false
	var spell := _learn("shield", 3)
	if not AssetDB.has_texture(spell.art("effect")):
		pending("needs the spell's art imported")
		Settings.protection_on_creatures = was
		return
	assert_true(spell.fire())
	var shown: SpellEffect = hero.spellbook._flashes[-1]["node"]
	GameClock._elapsed = float(hero.spellbook._flashes[-1]["until"]) + 0.01
	hero.spellbook.update_effects()
	var elsewhere := hero.position + Vector2(300, 0)
	var other := hero.spellbook.take_effect(spell.art("effect"), elsewhere, Vector2.ZERO)
	assert_same(other, shown, "the pool hands the same node out")
	spell.update(FRAME)
	assert_eq(other.position, elsewhere, "another's now: it stays where it is")
	hero.spellbook.release_effect(other)
	Settings.protection_on_creatures = was


func test_a_pooled_creature_back_as_another_is_caught_by_the_same_quicksand() -> void:
	var spell := _learn("quicksand", 1)
	assert_true(spell.fire())
	var enemy := _enemy(Vector2.ZERO)
	enemy.serial = 1
	enemy.move_to(spell._groups[0]["spots"][0])
	spell._catch(spell._groups[0])
	assert_true(enemy.is_stuck())
	enemy._effects.clear()
	spell._catch(spell._groups[0])
	assert_false(enemy.is_stuck(), "once a patch")
	enemy.serial = 2
	spell._catch(spell._groups[0])
	assert_true(enemy.is_stuck(), "a new life, caught anew")


func test_ultimate_fireball_burns_three_times_at_any_frame_rate() -> void:
	var spell := _learn("fireball")
	for step: float in [0.05, 0.3, 0.7]:
		var enemy := _enemy(Vector2(100, 0))
		spell._start_burning(enemy.position)
		var hits := 0
		for i in ceili(4.0 / step):
			var before := enemy.hp
			GameClock._elapsed += step
			spell._burn()
			hits += 1 if enemy.hp < before else 0
		assert_eq(hits, 3, "in steps of %s s" % step)
		enemy.move_to(hero.position + Vector2(5000, 0))


func test_sacrifice_gives_up_no_stack_for_nothing() -> void:
	hero.town = "castle"
	assert_eq(allies.add("pikeman"), "")
	assert_eq(allies.add("angel"), "")
	var spell := _learn("sacrifice", 1)
	var low := allies.army_ally("pikeman")
	var worth: float = (spell.stat("per_power") * hero.stats.get_stat("spell_power", spell.filter())
			+ float(low.raw["hp"]) + spell.stat("sacrifice")) * low.own_count() * hero.skills.spell_mult("sacrifice", 1)
	assert_lt(worth, float(allies.army_ally("angel").raw["hp"]), "less than one Angel")
	assert_false(spell.has_target(), "so it isn't cast")
	assert_false(spell.fire())
	assert_eq(low.count(), low.own_count(), "and the Pikemen stay")
	hero.stats.add_modifier("test", "spell_power", "flat", 500.0)
	assert_true(spell.has_target())
	assert_true(spell.fire())
	assert_eq(low.count(), 0)


func test_a_spell_on_one_stack_passes_by_one_given_up_whole() -> void:
	hero.town = "castle"
	assert_eq(allies.add("pikeman"), "")
	var stack := allies.army_ally("pikeman")
	var spell := _learn("counterstrike", 1)
	assert_true(spell.has_target())
	stack.add_buff("spell_sacrifice", {"raised": -float(stack.own_count())}, 10.0)
	assert_eq(stack.count(), 0)
	assert_false(spell.has_target(), "nobody is left to strike back")
	assert_false(spell.fire(), "so no mana goes on it")


func test_an_upgraded_stacks_count_stands_under_its_new_ring() -> void:
	hero.town = "castle"
	assert_eq(allies.add("griffin"), "")
	var stack := allies.army_ally("griffin")
	stack._count_box.place(500.0)
	assert_has(allies.upgrade_until_week(), "royal_griffin")
	stack = allies.army_ally("royal_griffin")
	var fresh := StackCountBox.new(stack.radius * float(JsonFile.feel("ally_marker")["height"]) / 2.0)
	assert_eq(stack._count_box.position, fresh.position)
	fresh.free()


func test_ultimate_teleport_costs_the_authors_72() -> void:
	assert_almost_eq(SpellBase.cost_at(SpellData.find("teleport"), 4), 72.0, 0.001)


func test_ultimate_clones_stay_longer_with_a_longer_spell_duration() -> void:
	hero.town = "castle"
	assert_eq(allies.add("pikeman"), "")
	var spell := _learn("clone")
	hero.stats.add_modifier("test", "spell_duration_mult", "percent", 0.5)
	assert_true(spell.fire())
	var copy: Ally = allies.spell_guests().front()
	assert_almost_eq(float(allies._spell_guests[copy][0]) - GameClock.now(),
			spell.stat("days") * Calendar.day_seconds() * 1.5, 0.01, "3 Days and half as long again")


func test_a_bless_specialty_adds_damage_from_basic_on() -> void:
	hero.town = "castle"
	assert_eq(allies.add("pikeman"), "")
	var spell := _learn("bless", 1)
	assert_true(spell.fire())
	assert_eq(allies.army_ally("pikeman").buff("damage_bonus"), 0.0, "none without the specialty")
	hero.skills.set_specialty({"spell": "bless", "per_level": 0.1})
	var bonus: float = spell.stat("specialty_bonus")
	assert_gt(bonus, 0.0)
	assert_true(spell.fire())
	assert_almost_eq(allies.army_ally("pikeman").buff("damage_bonus"),
			bonus * (hero.skills.spell_mult("bless", 1) - 1.0), 0.0001)
	assert_eq(allies.add("angel"), "")
	assert_true(spell.fire())
	assert_eq(allies.army_ally("angel").buff("damage_bonus"), 0.0, "on one stack, not the Angels: their damage is always the same")
	assert_true(hero.spellbook.level_up("bless"))
	assert_true(spell.fire())
	assert_gt(allies.army_ally("angel").buff("damage_bonus"), 0.0, "on all, the Angels too")
