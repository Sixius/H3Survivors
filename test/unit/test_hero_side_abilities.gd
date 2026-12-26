extends GutTest
## The creature abilities the Hero's side has from the enemies' list: healing
## that goes to the Hero, raising that adds a creature, resistance to what enemy
## abilities land, the casters, and what a creature in the army takes from
## enemies.

const HERO := preload("res://scenes/hero.tscn")
const CREATURE := preload("res://scenes/creature.tscn")

var hero: Hero
var allies: AllyManager
var _elapsed := 0.0
var _day := 0


func before_each() -> void:
	_elapsed = GameClock._elapsed
	_day = Calendar.day
	GameClock._elapsed = 100.0
	Rng.seed_run(7)
	AllyAbilities.reset()
	hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("orrin"))
	hero.set_process(false)
	hero.spellbook.set_process(false)
	allies = add_child_autofree(AllyManager.new())
	allies.setup(hero, add_child_autofree(Node2D.new()))
	allies.set_process(false)
	hero.spellbook.allies = allies
	for ally in allies.all():
		allies.remove(ally.creature_id)


func after_each() -> void:
	GameClock._elapsed = _elapsed
	Calendar.day = _day
	AllyAbilities.reset()


func _raw(id: String) -> Dictionary:
	return EnemyAbilities.raw_of(id)


# A creature fighting beside the Hero as a guest, standing still.
func _guest(id: String) -> Ally:
	var ally := allies.add_guest(_raw(id), hero.position + Vector2(40, 0))
	ally.set_process(false)
	return ally


# An enemy after the Hero, too tough to fall, at a place measured from them.
func _enemy(id: String, at: Vector2) -> Creature:
	var enemy: Creature = add_child_autofree(CREATURE.instantiate())
	enemy.launch(EnemyFactory.create(_raw(id)), hero, null)
	enemy.set_process(false)
	enemy.max_hp = 1000000.0
	enemy.hp = enemy.max_hp
	enemy.move_to(hero.position + at)
	return enemy


# Lets a stack's abilities act for one round.
func _round(ally: Ally) -> void:
	ally.ability_next = 0.0
	AllyAbilities.update(ally, hero)


func test_every_listed_creature_and_ability_is_known() -> void:
	var creatures: Dictionary = JsonFile.cached_field(AllyAbilities.PATH, "creatures")
	for id: String in ["wight", "troll", "archangel", "pit_lord", "phoenix", "mage", "halfling", "mummy",
			"faerie_dragon", "enchanter", "rust_dragon", "azure_dragon", "harpy", "serpent_fly", "ogre_mage"]:
		assert_true(creatures.has(id), id)
		for ability: String in creatures[id]:
			assert_false(AllyAbilities.entry(ability).is_empty(), "%s: %s" % [id, ability])


func test_regeneration_heals_the_hero_each_round() -> void:
	var wight := _guest("wight")
	hero.hp = hero.max_hp() - 10.0
	_round(wight)
	assert_almost_eq(hero.hp, hero.max_hp() - 10.0 + float(AllyAbilities.entry("regeneration")["heal"]), 0.001)
	var before := hero.hp
	AllyAbilities.update(wight, hero)
	assert_eq(hero.hp, before, "nothing more before the next round")


func test_a_held_stack_heals_and_casts_only_once_it_is_free() -> void:
	var wight := _guest("wight")
	var mage := _guest("ogre_mage")
	var pikeman := _guest("pikeman")
	hero.hp = hero.max_hp() - 10.0
	var before := hero.hp
	mage.ability_round = int(AllyAbilities.entry("bloodlust")["every_rounds"]) - 1
	for ally: Ally in [wight, mage]:
		ally.ability_next = GameClock.now()
		ally.afflict("hold", {"held": 1.0}, 5.0, "Paralyzed")
	var rounds := mage.ability_round
	for i in 3:
		wight._process(0.01)
		mage._process(0.01)
		GameClock._elapsed += AllyAbilities.round_seconds()
	assert_eq(hero.hp, before, "no healing while held")
	assert_false(pikeman.has_buff(AllyAbilities.BLOODLUST) or mage.has_buff(AllyAbilities.BLOODLUST), "and no cast")
	assert_eq(mage.ability_round, rounds, "its rounds stand still")
	wight.cure()
	mage.cure()
	for i in 2:
		wight._process(0.01)
		mage._process(0.01)
	assert_almost_eq(hero.hp, before + float(AllyAbilities.entry("regeneration")["heal"]), 0.001,
			"free, it has the one round that came due")
	assert_true(pikeman.has_buff(AllyAbilities.BLOODLUST) or mage.has_buff(AllyAbilities.BLOODLUST))


func test_phoenix_raises_the_hero_once() -> void:
	_guest("phoenix")
	hero.lose(hero.max_hp() * 2.0, "test")
	assert_true(hero.is_alive(), "risen")
	assert_almost_eq(hero.hp, hero.max_hp() * float(AllyAbilities.entry("rebirth")["fraction"]), 0.001)
	GameClock._elapsed += 60.0
	watch_signals(hero)
	hero.lose(hero.max_hp() * 2.0, "test")
	assert_false(hero.is_alive(), "only once a run")
	assert_signal_emitted(hero, "defeated")


func test_no_rebirth_without_a_phoenix() -> void:
	watch_signals(hero)
	hero.lose(hero.max_hp() * 2.0, "test")
	assert_false(hero.is_alive())
	assert_signal_emitted(hero, "defeated")


func test_archangels_raise_one_creature_a_week() -> void:
	assert_eq(allies.add("archangel"), "")
	assert_eq(allies.add("champion"), "")
	allies.add_creatures(7, 1.0 - allies.stack(7) + 1.0)
	var before := allies.count(6)
	var raised := AllyAbilities.on_day(allies, hero, 10)
	assert_not_null(raised)
	assert_eq(raised.creature_id, "champion", "the strongest other stack")
	assert_eq(allies.count(6), before + 1)
	assert_null(AllyAbilities.on_day(allies, hero, 11), "not the next Day")
	assert_not_null(AllyAbilities.on_day(allies, hero, 10 + int(AllyAbilities.entry("resurrection")["every_days"])))


func test_archangels_raise_nothing_too_tough_for_them() -> void:
	assert_eq(allies.add("archangel"), "")
	assert_eq(allies.add("champion"), "")
	assert_eq(allies.add("pikeman"), "")
	# One Archangel raises 100 Hit Points: a Champion has that, so make them none.
	allies.add_creatures(7, -allies.stack(7))
	assert_null(AllyAbilities.on_day(allies, hero, 10), "no Archangel, nothing raised")


func test_pit_lord_raises_a_demon_from_its_kill() -> void:
	var pit_lord := _guest("pit_lord")
	var enemy := _enemy("pikeman", Vector2(60, 0))
	Calendar.day = 20
	enemy.hp = 1.0
	enemy.max_hp = 1.0
	var guests := allies.week_guests().size()
	pit_lord.strike(enemy, 1000.0)
	assert_eq(allies.week_guests().size(), guests + 1)
	assert_eq(allies.week_guests()[-1].creature_id, "demon")
	var other := _enemy("pikeman", Vector2(60, 0))
	other.hp = 1.0
	pit_lord.strike(other, 1000.0)
	assert_eq(allies.week_guests().size(), guests + 1, "one a Week")


func test_black_dragon_shrugs_off_a_curse_and_a_pikeman_does_not() -> void:
	var dragon := _guest("black_dragon")
	var pikeman := _guest("pikeman")
	assert_true(EnemyAbilities.afflict_creature(dragon, "curse"))
	assert_false(dragon.is_afflicted())
	assert_true(EnemyAbilities.afflict_creature(pikeman, "curse"))
	assert_true(pikeman.is_afflicted())


func test_the_undead_cannot_be_blinded() -> void:
	var skeleton := _guest("skeleton")
	EnemyAbilities.afflict_creature(skeleton, "blinding")
	assert_false(skeleton.is_held())


func test_magic_resistance_keeps_off_its_share() -> void:
	var dwarf := _guest("battle_dwarf")
	var kept_off := 0
	for i in 400:
		GameClock._elapsed += AllyAbilities.round_seconds()
		dwarf.cure()
		EnemyAbilities.afflict_creature(dwarf, "curse")
		if not dwarf.is_afflicted():
			kept_off += 1
	assert_between(kept_off, 120, 200, "about 40% of 400")


func test_unicorn_aura_reaches_a_stack_near_it() -> void:
	var unicorn := _guest("unicorn")
	var pikeman := _guest("pikeman")
	pikeman.position = unicorn.position + Vector2(30, 0)
	var kept_off := 0
	for i in 400:
		GameClock._elapsed += AllyAbilities.round_seconds()
		pikeman.cure()
		EnemyAbilities.afflict_creature(pikeman, "curse")
		if not pikeman.is_afflicted():
			kept_off += 1
	assert_between(kept_off, 50, 115, "about 20% of 400")
	pikeman.position = unicorn.position + Vector2(1000, 0)
	pikeman.cure()
	kept_off = 0
	for i in 100:
		GameClock._elapsed += AllyAbilities.round_seconds()
		pikeman.cure()
		EnemyAbilities.afflict_creature(pikeman, "curse")
		if not pikeman.is_afflicted():
			kept_off += 1
	assert_eq(kept_off, 0, "out of the aura")


func test_mage_makes_spells_cheaper_and_only_while_there() -> void:
	assert_true(hero.spellbook.acquire("magic_arrow"))
	var spell := hero.spellbook.get_spell("magic_arrow")
	var before := spell.mana_cost()
	var mage := _guest("mage")
	assert_lt(spell.mana_cost(), before)
	assert_eq(AllyAbilities.mana_cost_cut(hero), float(AllyAbilities.entry("spell_cost")["mana"]))
	allies.dismiss_guests(0.1)
	assert_eq(spell.mana_cost(), before)
	assert_not_null(mage)


func test_devils_and_bone_dragons_lower_enemy_luck_and_morale() -> void:
	var enemy := _enemy("pikeman", Vector2(60, 0))
	assert_eq(enemy.luck(), 0)
	assert_eq(enemy.morale(), 0)
	_guest("devil")
	_guest("bone_dragon")
	assert_eq(enemy.luck(), -1)
	assert_eq(enemy.morale(), -1)


func test_halfling_luck_is_at_least_one() -> void:
	assert_gte(_guest("halfling").luck(), 1)
	assert_eq(_guest("pikeman").luck(), MoraleLuck.luck_of(hero.stats))


func test_pegasus_makes_enemy_casters_wait() -> void:
	assert_eq(AllyAbilities.caster_delay(hero), 0)
	_guest("pegasus")
	assert_eq(AllyAbilities.caster_delay(hero), int(AllyAbilities.entry("magic_damper")["rounds"]))


func test_serpent_fly_ends_an_enemys_boost() -> void:
	var fly := _guest("serpent_fly")
	var enemy := _enemy("pikeman", Vector2(60, 0))
	enemy.boost(1.5, 0.0, 30.0)
	assert_true(enemy.is_boosted())
	fly.strike(enemy, 1.0)
	assert_false(enemy.is_boosted())


func test_rust_dragon_acid_eats_defense_up_to_its_most() -> void:
	var dragon := _guest("rust_dragon")
	var enemy := _enemy("champion", Vector2(60, 0))
	var before := enemy.defense_now()
	var data := AllyAbilities.entry("acid_breath")
	for i in int(data["most"]) + 3:
		dragon.strike(enemy, 1.0)
	assert_almost_eq(enemy.defense_now(), maxf(before - float(data["defense"]) * int(data["most"]), 0.0), 0.001)


func test_ogre_mage_gives_bloodlust_to_the_strongest_melee_stack() -> void:
	var mage := _guest("ogre_mage")
	var archer := _guest("archer")
	var behemoth := _guest("behemoth")
	mage.ability_round = int(AllyAbilities.entry("bloodlust")["every_rounds"]) - 1
	var before := behemoth.attack_now()
	_round(mage)
	assert_almost_eq(behemoth.attack_now(), before + float(AllyAbilities.entry("bloodlust")["attack"]), 0.001)
	assert_false(archer.has_buff(AllyAbilities.BLOODLUST), "not on a shooter")


func test_master_genie_gives_one_stack_a_benefit() -> void:
	var genie := _guest("master_genie")
	genie.ability_round = int(AllyAbilities.entry("random_benefit")["every_rounds"]) - 1
	_round(genie)
	assert_true(genie.has_buff(AllyAbilities.BENEFIT), "the only stack there")


func test_enchanter_casts_on_every_stack_or_on_the_enemies_near() -> void:
	var enchanter := _guest("enchanter")
	var pikeman := _guest("pikeman")
	var enemy := _enemy("pikeman", Vector2(60, 0))
	var every := int(AllyAbilities.entry("group_spells")["every_rounds"])
	var on_stacks := 0
	var on_enemies := 0
	for i in 40:
		pikeman.remove_buff(AllyAbilities.BENEFIT)
		enchanter.ability_round = every * (i + 1) - 1
		var speed := enemy.speed_mult()
		var blow := enemy.damage_dealt()
		_round(enchanter)
		if pikeman.has_buff(AllyAbilities.BENEFIT):
			on_stacks += 1
		elif enemy.speed_mult() < speed or enemy.damage_dealt() < blow:
			on_enemies += 1
		GameClock._elapsed += 60.0
		enemy._speed_effects.clear()
	assert_gt(on_stacks, 0)
	assert_gt(on_enemies, 0)
	assert_eq(on_stacks + on_enemies, 40, "every cast does one or the other")


func test_enchanter_spells_come_by_their_odds() -> void:
	var odds := {"bless": 2, "stone_skin": 1, "weakness": 1}
	assert_eq(AllyAbilities.group_spell(odds, 0.0), 0)
	assert_eq(AllyAbilities.group_spell(odds, 0.49), 0)
	assert_eq(AllyAbilities.group_spell(odds, 0.51), 2, "Haste, left out, is passed over")
	assert_eq(AllyAbilities.group_spell(odds, 0.76), 4)
	assert_eq(AllyAbilities.group_spell(odds, 0.999999), 4)


func test_both_enchanters_know_the_odds_of_all_their_spells() -> void:
	for entry: Dictionary in [AllyAbilities.entry("group_spells"), EnemyAbilities.entry("group_spells")]:
		assert_eq((entry["odds"] as Dictionary).keys(), Array(AllyAbilities.GROUP_SPELLS))


func test_faerie_dragon_knows_the_odds_of_all_its_spells() -> void:
	var entry := AllyAbilities.entry("offensive_spells")
	assert_eq((entry["odds"] as Dictionary).keys(), entry["spells"])


func test_a_free_spell_is_drawn_by_its_odds() -> void:
	_enemy("pikeman", Vector2(80, 0))
	var cast := {"Magic Arrow": 0, "Ice Bolt": 0}
	for i in 400:
		cast[hero.spellbook.cast_free(["magic_arrow", "ice_bolt", "fireball"], 0.0,
				{"magic_arrow": 1, "ice_bolt": 3, "fireball": 0})] += 1
	assert_eq(cast["Magic Arrow"] + cast["Ice Bolt"], 400, "never one with no weight")
	assert_between(cast["Magic Arrow"], 65, 135, "a quarter of them")


func test_faerie_dragon_casts_a_spell_for_no_mana() -> void:
	var dragon := _guest("faerie_dragon")
	_enemy("pikeman", Vector2(80, 0))
	dragon.ability_round = int(AllyAbilities.entry("offensive_spells")["every_rounds"]) - 1
	var mana := hero.spellbook.shared_mana
	_round(dragon)
	assert_eq(hero.spellbook.scroll_spells(), 1, "one spell cast as a scroll's")
	assert_eq(hero.spellbook.shared_mana, mana)


func test_azure_dragon_fear_stops_enemies_near_it() -> void:
	var dragon := _guest("azure_dragon")
	var enemy := _enemy("pikeman", Vector2(60, 0))
	var stopped := 0
	for i in 300:
		dragon.ability_round = i
		GameClock._elapsed += 60.0
		enemy._speed_effects.clear()
		_round(dragon)
		if enemy.speed_mult() < 1.0:
			stopped += 1
	assert_between(stopped, 10, 60, "about 10% of 300")


func test_harpies_fight_as_attackers() -> void:
	for id: String in ["harpy", "harpy_hag"]:
		assert_eq(AllyManager.role_for(_raw(id)), "attacker", "%s strikes and returns" % id)


func test_harpy_flies_back_after_its_blow() -> void:
	var harpy := _guest("harpy")
	var enemy := _enemy("pikeman", Vector2(60, 0))
	harpy.strike(enemy, 1.0)
	assert_gt(harpy.movement.return_until, GameClock.now())
	harpy.target = enemy
	harpy.movement.hunt(0.016)
	assert_null(harpy.target, "it lets its enemy go while it flies back")


func test_tome_is_worn_and_says_what_it_casts() -> void:
	assert_true(ArtifactManager.is_working("tome_of_fire_magic"))
	assert_true(hero.artifacts.equip("tome_of_fire_magic"))
	var casts := hero.artifacts.casts()
	assert_eq(casts.size(), 1)
	assert_eq(casts[0]["school"], "fire")
	assert_false(ArtifactManager.is_working("spellbinders_hat"), "waits for the level 5 spells")


func test_tome_casts_a_spell_of_its_school_the_hero_does_not_know() -> void:
	_enemy("pikeman", Vector2(80, 0))
	var known := hero.spellbook.ids().size()
	var schools := {}
	for data: Dictionary in SpellData.all():
		schools[data["name"]] = data["school"]
	for i in 20:
		var cast := hero.spellbook.cast_school("air", 2, 0.0)
		assert_ne(cast, "", "something of Air Magic has a target")
		assert_eq(schools.get(cast, ""), "air")
	assert_eq(hero.spellbook.ids().size(), known, "nothing is learned")


func test_tome_casts_at_the_level_given_and_never_past_expert() -> void:
	_enemy("pikeman", Vector2(80, 0))
	hero.spellbook.cast_school("air", 9, 0.0)
	var cast: SpellBase = hero.spellbook._scroll_spells[-1]["spell"]
	assert_eq(cast.level, Ultimate.BASE_LEVELS)


func test_phoenix_raises_a_hero_crushed_by_a_crowd() -> void:
	_guest("phoenix")
	watch_signals(hero)
	hero.take_collision(hero.max_hp() * 100.0)
	assert_true(hero.is_alive(), "risen")
	assert_signal_not_emitted(hero, "defeated")
	GameClock._elapsed += 60.0
	hero.take_collision(hero.max_hp() * 100.0)
	assert_false(hero.is_alive(), "only once a run")
	assert_signal_emitted(hero, "defeated")


func test_the_heros_curse_spares_the_immune() -> void:
	assert_true(AllyAbilities.is_immune(_guest("black_dragon"), "curse"))
	assert_false(AllyAbilities.is_immune(_guest("pikeman"), "curse"))
