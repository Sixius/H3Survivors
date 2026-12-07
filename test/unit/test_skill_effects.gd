# gdlint: disable=max-public-methods
extends GutTest
## The secondary skills that act in a run: Resistance, Navigation, Scholar,
## Tactics, Eagle Eye, Artillery and Diplomacy. Sandro knows Slow (spell level 1).

const HERO := preload("res://scenes/hero.tscn")
const CREATURE := preload("res://scenes/creature.tscn")

var hero: Hero


func before_each() -> void:
	Rng.seed_run(7)
	hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("sandro"))
	hero.set_process(false)
	hero.spellbook.set_process(false)


func after_each() -> void:
	Tactics.frozen_until = 0.0


# A skill at that level.
func _give(skill: String, level: int) -> void:
	hero.skills.acquire(skill)
	while hero.skills.level(skill) < level:
		hero.skills.level_up(skill)


# How many of that many blows did nothing, as a share.
func _resisted_share(hits: int) -> float:
	var resisted := 0
	for i in hits:
		hero.hp = hero.max_hp()
		hero.take_damage(1.0)
		if is_equal_approx(hero.hp, hero.max_hp()):
			resisted += 1
	return float(resisted) / hits


func test_without_resistance_every_hit_lands() -> void:
	assert_eq(_resisted_share(500), 0.0)


func test_expert_resistance_turns_about_one_hit_in_five() -> void:
	_give("resistance", 3)
	var share := _resisted_share(4000)
	assert_between(share, 0.17, 0.23)


func test_a_resisted_hit_keeps_the_wind_and_a_landed_one_empties_it() -> void:
	_give("navigation", 3)
	_give("resistance", 3)
	var resisted_once := false
	var landed_once := false
	for i in 200:
		hero.wind = 1.0
		hero.hp = hero.max_hp()
		hero.take_damage(1.0)
		if is_equal_approx(hero.hp, hero.max_hp()):
			resisted_once = true
			assert_eq(hero.wind, 1.0)
		else:
			landed_once = true
			assert_eq(hero.wind, 0.0)
	assert_true(resisted_once and landed_once)


func test_navigation_builds_wind_riding_on_and_loses_it_turning_back() -> void:
	if SkillManager.find("navigation").get("status") != "enabled":
		hero.update_wind(Vector2.RIGHT, 1.0)
		_give("navigation", 1)
		hero.update_wind(Vector2.RIGHT, 1.0)
		assert_eq(hero.wind, 0.0, "unbuilt Navigation does nothing")
		pending("Navigation is unbuilt")
		return
	hero.update_wind(Vector2.RIGHT, 1.0)
	assert_eq(hero.wind, 0.0, "no wind without Navigation")
	_give("navigation", 1)
	for i in 10:
		hero.update_wind(Vector2.RIGHT, 0.1)
	assert_almost_eq(hero.wind, 0.5, 0.01, "half of the 2 seconds")
	for i in 30:
		hero.update_wind(Vector2.RIGHT, 0.1)
	assert_eq(hero.wind, 1.0)
	hero.update_wind(Vector2.ZERO, 0.1)
	assert_lt(hero.wind, 1.0, "standing still lets it out")
	hero.update_wind(Vector2.LEFT, 0.1)
	assert_eq(hero.wind, 0.0, "turning back empties it")


func test_scholar_raises_a_low_spell_each_week_but_not_in_week_one() -> void:
	_give("scholar", 1)
	assert_eq(Scholar.study(hero, 1), "")
	assert_eq(hero.spellbook.get_spell("slow").level, 1)
	assert_string_contains(Scholar.study(hero, 2), "Slow rises to Advanced")
	assert_eq(hero.spellbook.get_spell("slow").level, 2)


func test_scholar_never_passes_expert_or_its_spell_level() -> void:
	_give("scholar", 1)
	while hero.spellbook.level_up("slow"):
		pass
	assert_eq(Scholar.study(hero, 2), "", "Slow is at Expert")
	hero.spellbook.acquire("fireball")
	assert_eq(Scholar.study(hero, 3), "", "Fireball is above spell level 2")
	_give("scholar", 3)
	assert_string_contains(Scholar.study(hero, 4), "Fireball")


func test_tactics_freezes_the_horde_from_week_two() -> void:
	var tactics: Tactics = add_child_autofree(Tactics.new())
	tactics.setup(hero, self, 0.0)
	tactics.begin_week(2)
	assert_false(Tactics.frozen(), "no Tactics, no freeze")
	_give("tactics", 3)
	tactics.begin_week(1)
	assert_false(Tactics.frozen(), "Week 1 is the run's start")
	tactics.begin_week(2)
	assert_true(Tactics.frozen())
	assert_almost_eq(Tactics.frozen_until - GameClock.now(), 7.0, 0.01)


func test_a_frozen_creature_does_not_move() -> void:
	var creature: Creature = add_child_autofree(CREATURE.instantiate())
	creature.launch(EnemyFactory.create(ContentFilter.creatures("castle")[0]), hero, null)
	creature.position = hero.position + Vector2(200, 0)
	Tactics.frozen_until = GameClock.now() + 5.0
	var start := creature.position
	creature._process(0.5)
	assert_eq(creature.position, start)
	assert_ne(creature.sprite.modulate, Color.WHITE, "drawn tinted while frozen")
	Tactics.frozen_until = 0.0
	creature._process(0.5)
	assert_ne(creature.position, start)
	assert_eq(creature.sprite.modulate, Color.WHITE)


# Spell Scrolls for the Hero, still.
func _scrolls() -> SpellScrolls:
	var experience: ExperienceManager = add_child_autofree(ExperienceManager.new())
	experience.setup(hero, self)
	var scrolls: SpellScrolls = add_child_autofree(SpellScrolls.new())
	scrolls.setup(hero, experience)
	scrolls.set_process(false)
	return scrolls


func test_a_scroll_casts_a_random_spell_within_its_level_and_raises_none() -> void:
	_give("eagle_eye", 1)
	var scrolls := _scrolls()
	var text := scrolls.read()
	assert_string_contains(text, "you cast")
	assert_eq(scrolls.read_count, 1)
	var name := text.trim_prefix("Spell Scroll: you cast ")
	var cast: Dictionary = {}
	for spell: Dictionary in SpellData.all():
		if spell["name"] == name:
			cast = spell
	assert_false(cast.is_empty(), "the spell named is a real one")
	assert_lte(int(cast.get("spell_level", 99)), 2, "within Basic Eagle Eye's spell level")
	assert_ne(cast.get("id"), "town_portal")
	assert_eq(hero.spellbook.get_spell("slow").level, 1, "no spell is raised")
	assert_eq(hero.spellbook.ids().size(), 1, "no spell is learned")
	hero.spellbook.clear()
	assert_eq(hero.spellbook.scroll_spells(), 0)


func test_a_scroll_with_nothing_to_cast_gives_experience() -> void:
	var scrolls := _scrolls()
	assert_string_contains(scrolls.read(), "Experience")


func test_the_ballista_rides_only_with_artillery_and_doubles_its_damage() -> void:
	var ballista: Ballista = add_child_autofree(Ballista.new())
	ballista.setup(hero)
	assert_false(ballista.is_present())
	_give("artillery", 1)
	assert_true(ballista.is_present())
	var rules: Dictionary = JsonFile.load_field("res://data/balance.json", "skills")["ballista"]
	var attack := hero.stats.get_stat("attack")
	var expected := 2.0 * (attack + 1.0) * AllyManager.damage_bonus(float(rules["attack"]) + attack - 5.0)
	assert_almost_eq(ballista.damage_against(5.0, 2), expected, 0.001)
	_give("artillery", 3)
	assert_eq(hero.stats.get_stat("double_damage_chance"), 1.0)


func test_the_ballista_fires_straight_waves_by_level() -> void:
	var ballista: Ballista = add_child_autofree(Ballista.new())
	ballista.setup(hero)
	ballista.set_process(false)
	var enemy: Creature = add_child_autofree(CREATURE.instantiate())
	enemy.launch(EnemyFactory.create(ContentFilter.creatures("castle")[0], "boss"), hero, null)
	enemy.set_process(false)
	enemy.move_to(ballista.position + Vector2(200, 0))
	var counts := []
	for level: int in [1, 2, 3]:
		_give("artillery", level)
		assert_true(ballista.fire(), "level %d" % level)
		var before := ballista.bolts_flying()
		GameClock._elapsed += 5.0
		ballista._process(0.0)
		counts.append(ballista.bolts_flying() - before)
	# Every wave has left after 5 seconds: Basic 2 x 1, Advanced 1 x 3, Expert 2 x 3.
	assert_eq(counts, [2, 3, 6])
	# The bolts keep their line: the target moving away doesn't bend them.
	var bolt: Dictionary = ballista._bolts[0]
	var drawn: AnimatedSprite2D = bolt["node"]
	assert_false(drawn.is_playing(), "a bolt doesn't spin through its frames")
	var way: Vector2 = bolt["way"]
	# Aimed at the body's middle, a little above where it leaves. Without the
	# imported art the stand-in bolt turns instead of picking a frame.
	if not AssetDB.import_report().is_empty():
		assert_eq([drawn.frame, drawn.rotation, drawn.flip_h],
				[ShotArt.aim_frame(way, drawn.sprite_frames.get_frame_count(&"idle")), 0.0, false],
				"flying right it shows the frame nearest its way")
	assert_lt(absf(way.angle()), 0.5, "nearly level")
	enemy.move_to(ballista.position + Vector2(0, 300))
	ballista._fly(0.01)
	assert_eq(bolt["way"], way)


func test_a_shooter_run_into_strikes_by_contact() -> void:
	var archer: Creature = add_child_autofree(CREATURE.instantiate())
	var raw: Dictionary = ContentFilter.creatures("castle").filter(
			func(c: Dictionary) -> bool: return c["id"] == "archer")[0]
	archer.launch(EnemyFactory.create(raw), hero, null)
	archer.set_process(false)
	archer.move_to(hero.position + Vector2(archer.radius, 0))
	var hp := hero.hp
	archer.behavior.update(archer, 0.016)
	assert_lt(hero.hp, hp, "touching the Hero, a shooter hurts them too")


func test_the_ballistas_bar_fills_until_the_next_volley() -> void:
	var ballista: Ballista = add_child_autofree(Ballista.new())
	ballista.setup(hero)
	var interval := float(JsonFile.load_field("res://data/balance.json", "skills")["ballista"]["interval"])
	assert_not_null(ballista.cooldown_bar)
	assert_almost_eq(ballista.reload_fraction(), 0.0, 0.01, "empty just after setting up")
	GameClock._elapsed += interval / 2.0
	assert_almost_eq(ballista.reload_fraction(), 0.5, 0.01)
	assert_gt(ballista.cooldown_bar.position.y, 0.0, "under the Ballista")


func test_good_morale_strikes_the_same_enemy_again_at_once() -> void:
	_give("leadership", 3)
	var allies: AllyManager = add_child_autofree(AllyManager.new())
	allies.setup(hero, add_child_autofree(Node2D.new()))
	allies.add("skeleton")
	var ally := allies.in_tier(1)
	ally.set_process(false)
	var enemy: Creature = add_child_autofree(CREATURE.instantiate())
	enemy.launch(EnemyFactory.create(ContentFilter.creatures("castle")[6], "boss"), hero, null)
	enemy.set_process(false)
	enemy.move_to(ally.position)
	var tries := 0
	while ally.follow_ups_waiting() == 0 and tries < 400:
		ally._next_attack = 0.0
		ally._fight()
		tries += 1
	assert_eq(ally.follow_ups_waiting(), 1, "+3 morale won an extra strike in %d strikes" % tries)
	if ally.follow_ups_waiting() == 0:
		return
	assert_eq(ally._follow_ups[0]["enemy"], enemy, "at the same enemy")
	# The first blow lands at its animation's middle frame; the extra one follows it.
	ally._land_blow()
	var hp := enemy.hp
	GameClock._elapsed += 1.0
	ally._strike_follow_ups()
	assert_eq(ally.follow_ups_waiting(), 0)
	ally._land_blow()
	assert_lt(enemy.hp, hp, "the extra strike landed")


func test_the_marksman_shoots_twice() -> void:
	assert_gt(AllyAbilities.second_attack_gap("marksman"), 0.0)
	assert_lt(AllyAbilities.second_attack_gap("archer"), 0.0)


func test_diplomacy_doubles_the_chance_for_the_heros_town_and_spares_strong_ones() -> void:
	_give("diplomacy", 1)
	var allies: AllyManager = add_child_autofree(AllyManager.new())
	allies.setup(hero, add_child_autofree(Node2D.new()))
	var diplomacy: Diplomacy = add_child_autofree(Diplomacy.new())
	diplomacy.setup(hero, allies)
	var own: Creature = add_child_autofree(CREATURE.instantiate())
	own.launch(EnemyFactory.create(ContentFilter.creatures("necropolis")[0]), hero, null)
	var other: Creature = add_child_autofree(CREATURE.instantiate())
	other.launch(EnemyFactory.create(ContentFilter.creatures("castle")[0]), hero, null)
	assert_almost_eq(diplomacy.chance_for(own), 0.1, 0.0001)
	assert_almost_eq(diplomacy.chance_for(other), 0.05, 0.0001)
	assert_true(diplomacy.may_join(other, 2))
	other.level = 3
	assert_false(diplomacy.may_join(other, 2))


# Necromancy for the Hero, with an army.
func _necromancy() -> Necromancy:
	var allies: AllyManager = add_child_autofree(AllyManager.new())
	allies.setup(hero, add_child_autofree(Node2D.new()))
	var necromancy: Necromancy = add_child_autofree(Necromancy.new())
	necromancy.setup(hero, allies)
	return necromancy


func test_necromancy_raises_from_the_living_only() -> void:
	var necromancy := _necromancy()
	var scale: float = JsonFile.load_field("res://data/balance.json", "skills")["necromancy"]["scale"]
	# A Pikeman has 10 Hit Points, a Skeleton 6; Sandro starts at Basic, 10%.
	assert_almost_eq(necromancy.owed_for("pikeman", []), 10.0 * 0.1 * scale / 6.0, 0.0001)
	assert_eq(necromancy.owed_for("zombie", ["undead"]), 0.0, "undead")
	assert_eq(necromancy.owed_for("iron_golem", ["non_living"]), 0.0, "non-living")
	var golem: Dictionary = ContentFilter.all_creatures().filter(
			func(c: Dictionary) -> bool: return c["id"] == "iron_golem")[0]
	assert_has(golem["flags"], "non_living", "flagged in creatures_h3.json")


func test_necromancy_card_says_the_hit_points_per_skeleton() -> void:
	var necromancy := _necromancy()
	var scale: float = JsonFile.load_field("res://data/balance.json", "skills")["necromancy"]["scale"]
	assert_almost_eq(necromancy.hp_per_raised(), 6.0 / (0.1 * scale), 0.01)
	# Defeating that many Hit Points owes exactly one.
	assert_almost_eq(necromancy.owed_for("pikeman", []) * necromancy.hp_per_raised() / 10.0, 1.0, 0.0001)
	necromancy.add_owed(0.37)
	var text := necromancy.tally_text()
	assert_string_contains(text, "for every 1,200 Hit Points")
	assert_string_contains(text, "37% there")


func test_expert_necromancy_raises_three_times_basic() -> void:
	var necromancy := _necromancy()
	var basic := necromancy.owed_for("angel", [])
	_give("necromancy", 3)
	assert_almost_eq(necromancy.owed_for("angel", []), basic * 3.0, 0.0001)


func test_raised_skeletons_join_at_dawn_and_the_rest_waits() -> void:
	var necromancy := _necromancy()
	var allies: AllyManager = necromancy._allies
	var before := allies.count(1)
	necromancy.add_owed(2.5)
	Events.day_started.emit(2)
	assert_eq(allies.count(1), before + 2)
	assert_almost_eq(necromancy.owed(), 0.5, 0.0001)
	assert_eq(necromancy.raised_total, 2)


# The middle of the first cell off roads with this scenery ("" for none), and
# of the terrain if one is given.
func _cell_with(map: WorldMap, cover: String, terrain := "") -> Vector2:
	for y in map.size:
		for x in map.size:
			var cell := Vector2i(x, y)
			if map.cover_of(cell) == cover and map.road_of(cell).is_empty() \
					and (terrain.is_empty() or map.terrain_of(cell) == terrain):
				return map.middle_of(cell)
	return Vector2.INF


func test_every_terrain_rides_alike() -> void:
	var map := WorldMap.new()
	map.generate(3, "dirt")
	for terrain: String in ["grass", "dirt", "swamp", "snow", "rough"]:
		var at := _cell_with(map, "", terrain)
		if at != Vector2.INF:
			assert_eq(map.speed_factor(at), 1.0, terrain)


func test_pathfinding_cuts_scenerys_slowing_but_never_all_of_it() -> void:
	var map := WorldMap.new()
	map.generate(3, "dirt")
	var forest := _cell_with(map, "forest")
	assert_ne(forest, Vector2.INF, "seed 3 has forest")
	var speeds: Dictionary = JsonFile.load_field("res://data/balance.json", "map")["scenery"]["speed"]
	var slow := 1.0 - float(speeds["forest"])
	assert_almost_eq(map.speed_factor(forest), 1.0 - slow, 0.001)
	hero.map = map
	hero.position = forest
	_give("pathfinding", 1)
	assert_almost_eq(map.speed_factor(forest, hero.stats.get_stat("scenery_cut")), 1.0 - slow * 0.75, 0.001)
	_give("pathfinding", 3)
	var expert := map.speed_factor(forest, hero.stats.get_stat("scenery_cut"))
	assert_almost_eq(expert, 1.0 - slow * 0.25, 0.001)
	assert_lt(expert, 1.0, "Expert still feels the forest")


# Castle's plain creature of a level.
func _castle(level: int) -> Dictionary:
	return ContentFilter.creatures("castle").filter(func(c: Dictionary) -> bool:
		return int(c["level"]) == level and not c["upgraded"])[0]


func test_only_leadership_gives_morale_and_the_undead_take_it_too() -> void:
	var pikeman := _castle(1)
	var skeleton: Dictionary = ContentFilter.creatures("necropolis")[0]
	assert_eq(MoraleLuck.army_morale(hero.stats, [pikeman]), 0, "no army bonus")
	_give("leadership", 2)
	assert_eq(MoraleLuck.morale_of(pikeman, hero.stats, [pikeman, skeleton]), 2)
	assert_eq(MoraleLuck.morale_of(skeleton, hero.stats, [pikeman, skeleton]), 2, "the undead too")


func test_homm3s_army_morale_is_kept_for_later() -> void:
	var saved := MoraleLuck.rules().duplicate()
	MoraleLuck._rules["army_morale"] = true
	MoraleLuck._rules["undead_ignore_morale"] = true
	var pikeman := _castle(1)
	var archer := _castle(2)
	var skeleton: Dictionary = ContentFilter.creatures("necropolis")[0]
	var rampart: Dictionary = ContentFilter.creatures("rampart")[0]
	var tower: Dictionary = ContentFilter.creatures("tower")[0]
	assert_eq(MoraleLuck.army_morale(hero.stats, [pikeman, archer]), 1, "one Town")
	assert_eq(MoraleLuck.army_morale(hero.stats, [pikeman, rampart]), 0, "two Towns")
	assert_eq(MoraleLuck.army_morale(hero.stats, [pikeman, rampart, tower]), -1, "three Towns")
	assert_eq(MoraleLuck.army_morale(hero.stats, [skeleton]), 0, "one Town, but undead")
	assert_eq(MoraleLuck.morale_of(skeleton, hero.stats, [skeleton, pikeman]), 0, "the undead ignore morale")
	MoraleLuck._rules = saved


func test_leadership_adds_morale_up_to_three() -> void:
	var pikeman := _castle(1)
	_give("leadership", 3)
	assert_eq(MoraleLuck.army_morale(hero.stats, [pikeman]), 3)
	var parts := MoraleLuck.stat_parts(hero.stats, "morale")
	assert_eq(parts, [["Leadership", 3]])


func test_morale_and_luck_rolls_follow_the_dice() -> void:
	assert_eq(MoraleLuck.morale_roll(1, 0.5 / 24.0), 1, "1 in 24 at +1")
	assert_eq(MoraleLuck.morale_roll(1, 1.5 / 24.0), 0)
	assert_eq(MoraleLuck.morale_roll(3, 2.5 / 24.0), 1, "3 in 24 at +3")
	assert_eq(MoraleLuck.morale_roll(-1, 1.5 / 24.0), -1, "2 in 24 at -1")
	assert_eq(MoraleLuck.morale_roll(0, 0.0), 0)
	assert_eq(MoraleLuck.luck_mult(2, 1.5 / 24.0), 2.0, "2 in 24 at +2")
	assert_eq(MoraleLuck.luck_mult(2, 2.5 / 24.0), 1.0)
	assert_eq(MoraleLuck.luck_mult(-3, 0.0), 1.0, "bad luck does nothing in SoD")


func test_a_castle_army_with_high_morale_strikes_more_often() -> void:
	var allies: AllyManager = add_child_autofree(AllyManager.new())
	allies.setup(hero, add_child_autofree(Node2D.new()))
	var pikeman := _castle(1)
	var extra := 0
	var rolls := 2400
	_give("leadership", 3)
	for i in rolls:
		if MoraleLuck.morale_roll(MoraleLuck.army_morale(hero.stats, [pikeman]), float(i) / rolls) == 1:
			extra += 1
	assert_eq(extra, rolls * 3 / 24, "an eighth of the strikes at +3")
	var skeleton: Dictionary = ContentFilter.creatures("necropolis")[0]
	assert_eq(allies.morale_of(skeleton), 3, "Skeletons too")


func test_a_creature_won_over_fights_as_a_guest_and_leaves_at_dawn() -> void:
	var allies: AllyManager = add_child_autofree(AllyManager.new())
	allies.setup(hero, add_child_autofree(Node2D.new()))
	var army := allies.all().size()
	var diplomacy: Diplomacy = add_child_autofree(Diplomacy.new())
	diplomacy.setup(hero, allies)
	var creature: Creature = add_child_autofree(CREATURE.instantiate())
	creature.launch(EnemyFactory.create(ContentFilter.creatures("castle")[0]), hero, null)
	diplomacy.dismiss = func(c: Creature) -> void: c.vanish()
	assert_true(diplomacy.join(creature))
	assert_false(creature.is_alive())
	assert_eq(allies.guests().size(), 1)
	assert_eq(allies.guests()[0].count(), 1)
	assert_eq(allies.all().size(), army, "no army slot taken")
	assert_eq(diplomacy.won_over, 1)
	var days := int(JsonFile.load_field("res://data/balance.json", "skills")["diplomacy"]["days"])
	Events.day_started.emit(Calendar.day + days - 1)
	assert_eq(allies.guests().size(), 1, "it stays its Days")
	Events.day_started.emit(Calendar.day + days)
	assert_eq(allies.guests().size(), 0)


func test_morale_and_luck_effects_ride_on_the_creature_and_go_after_one_play() -> void:
	var allies: AllyManager = add_child_autofree(AllyManager.new())
	allies.setup(hero, add_child_autofree(Node2D.new()))
	for kind: String in ["good_morale", "bad_morale", "good_luck"]:
		var creature: Node2D = add_child_autofree(Node2D.new())
		allies.show_effect(kind, creature)
		assert_eq(creature.get_child_count(), 1, kind + " is on the creature")
		var effect: AnimatedSprite2D = creature.get_child(0)
		creature.position += Vector2(300.0, 0.0)
		assert_almost_eq(effect.global_position.x, creature.global_position.x, 0.01,
			kind + " follows the creature")
		var frames := effect.sprite_frames
		var length := frames.get_frame_count("idle") / frames.get_animation_speed("idle")
		var waited := 0.0
		while is_instance_valid(effect) and waited < length + 1.0:
			await get_tree().process_frame
			waited += get_process_delta_time()
		assert_false(is_instance_valid(effect), kind + " is gone after one play")


func test_the_blacksmiths_ballista_rides_without_artillery_but_fires_less() -> void:
	var ballista: Ballista = add_child_autofree(Ballista.new())
	ballista.setup(hero)
	ballista.set_process(false)
	WarMachines.equip(hero, ["ballista"])
	assert_true(ballista.is_present())
	var enemy: Creature = add_child_autofree(CREATURE.instantiate())
	enemy.launch(EnemyFactory.create(ContentFilter.creatures("castle")[0], "boss"), hero, null)
	enemy.set_process(false)
	enemy.move_to(ballista.position + Vector2(200, 0))
	assert_true(ballista.fire())
	GameClock._elapsed += 5.0
	ballista._process(0.0)
	# One bolt against Basic Artillery's two, and never double damage.
	assert_eq(ballista.bolts_flying(), 1)
	assert_eq(hero.stats.get_stat("double_damage_chance"), 0.0)


func test_the_first_aid_tent_and_ammo_cart_add_their_stats_for_the_run() -> void:
	var regen := hero.stats.get_stat("hp_regen")
	var reach := hero.stats.get_stat("ally_range_mult")
	WarMachines.equip(hero, ["first_aid_tent", "ammo_cart"])
	assert_almost_eq(hero.stats.get_stat("hp_regen"), regen + 0.5, 0.001)
	assert_almost_eq(hero.stats.get_stat("ally_range_mult"), reach * 1.1, 0.001)
	# With First Aid the two add up.
	_give("first_aid", 1)
	assert_almost_eq(hero.stats.get_stat("hp_regen"), regen + 1.0, 0.001)
	WarMachines.equip(hero, [])
	assert_almost_eq(hero.stats.get_stat("ally_range_mult"), reach, 0.001)


func test_the_blacksmiths_catapult_gives_one_without_ballistics() -> void:
	var catapults: SiegeCatapults = autofree(SiegeCatapults.new())
	# Its air layer joins it only in setup.
	autofree(catapults._air)
	catapults._hero = hero
	catapults._rules = JsonFile.load_field("res://data/siege.json", "catapult")
	assert_eq(catapults.allowed(), 0)
	WarMachines.equip(hero, ["catapult"])
	assert_eq(catapults.allowed(), 1)
	_give("ballistics", 3)
	assert_eq(catapults.allowed(), 3, "Ballistics gives more; the Catapult adds none")


func test_dragons_are_immune_to_spells_of_their_levels() -> void:
	hero.spellbook.acquire("fireball")
	hero.spellbook.acquire("fire_shield")
	var fireball := hero.spellbook.get_spell("fireball")
	var fire_shield := hero.spellbook.get_spell("fire_shield")
	# [creature, ignored by the third level fireball, by the fourth level shield]
	for row: Array in [["green_dragon", true, false], ["red_dragon", true, false], ["azure_dragon", true, false],
			["gold_dragon", true, true], ["black_dragon", true, true], ["crystal_dragon", false, false],
			["pikeman", false, false]]:
		var creature: Creature = add_child_autofree(CREATURE.instantiate())
		creature.launch(EnemyFactory.create(_raw(row[0])), hero, null)
		assert_eq(fireball.ignores(creature), row[1], "%s and Fireball" % row[0])
		assert_eq(fire_shield.ignores(creature), row[2], "%s and Fire Shield" % row[0])
	var black: Creature = add_child_autofree(CREATURE.instantiate())
	black.launch(EnemyFactory.create(_raw("black_dragon")), hero, null)
	var hp := black.hp
	fireball.hit(black)
	assert_eq(black.hp, hp, "a spell passes an immune creature by")


func test_damage_is_tallied_by_creature_and_by_spell() -> void:
	DamageTally.reset()
	DamageTally.enabled = true
	var enemy: Creature = add_child_autofree(CREATURE.instantiate())
	enemy.launch(EnemyFactory.create(_raw("pikeman")), hero, null)
	enemy.hp = 100.0
	DamageTally.add("creature/griffin", enemy, 30.0)
	DamageTally.add("creature/griffin", enemy, 10.0)
	DamageTally.add("spell/magic_arrow", enemy, 500.0)
	assert_eq(DamageTally.totals["creature/griffin"], 40.0)
	assert_eq(DamageTally.totals["spell/magic_arrow"], 100.0, "no overkill")
	assert_eq(DamageTally.by_week[Calendar.week]["creatures"], 40.0)
	assert_eq(DamageTally.by_week[Calendar.week]["spells"], 100.0)
	DamageTally.reset()


# A creature's entry from creatures_h3.json, {} for none.
func _raw(id: String) -> Dictionary:
	for creature: Dictionary in JsonFile.cached_field("res://data/creatures_h3.json", "creatures"):
		if creature["id"] == id:
			return creature
	return {}


func test_shots_show_the_frame_drawn_nearest_their_angle() -> void:
	# HoMM3 draws them at 90, 72, 45, 27, 0, -27, -45, -72 and -90 degrees.
	assert_eq(ShotArt.aim_frame(Vector2.RIGHT, ShotArt.AIMS), 4, "level")
	assert_eq(ShotArt.aim_frame(Vector2.UP, ShotArt.AIMS), 0, "straight up")
	assert_eq(ShotArt.aim_frame(Vector2(-1.0, 0.0).rotated(deg_to_rad(35.0)), ShotArt.AIMS), 3,
			"35 degrees down to the left: the 27 degree frame, not the 45")
	assert_eq(ShotArt.aim_frame(Vector2.DOWN, 3), 2, "only the frames the art has")
	assert_eq(UnitSprite.aim_of(Vector2(1.0, -1.0)), "up")
	assert_eq(UnitSprite.aim_of(Vector2(-1.0, 0.1)), "middle")
	assert_eq(UnitSprite.aim_of(Vector2(-1.0, 1.0)), "down")


func test_an_allied_shot_leaves_at_the_climax_frame() -> void:
	var allies: AllyManager = add_child_autofree(AllyManager.new())
	allies.setup(hero, add_child_autofree(Node2D.new()))
	allies.add("lich")
	var ally := allies.in_tier(5)
	ally.set_process(false)
	var enemy: Creature = add_child_autofree(CREATURE.instantiate())
	enemy.launch(EnemyFactory.create(ContentFilter.creatures("castle")[6], "boss"), hero, null)
	enemy.set_process(false)
	enemy.move_to(ally.position + Vector2(80, -60))
	ally._next_attack = 0.0
	ally._fight()
	var frames: SpriteFrames = AssetDB.get_frames("creature/lich")
	var climax := int(frames.get_meta("climax", 1))
	if frames.has_animation("shoot_up"):
		assert_eq(ally.sprite.current_animation(), "shoot_up", "HoMM3's shooting up")
	if climax > 1:
		assert_eq(allies._shots.size(), 0, "not before the climax frame")
		assert_eq(ally._pending_shots.size(), 1)
		ally.sprite._sprite.frame = climax - 1
		ally._fight()
	assert_eq(ally._pending_shots.size(), 0)
	assert_eq(allies._shots.size(), 1, "the shot left")


func test_an_allied_blow_lands_at_the_middle_frame() -> void:
	var allies: AllyManager = add_child_autofree(AllyManager.new())
	allies.setup(hero, add_child_autofree(Node2D.new()))
	allies.add("pikeman")
	var ally := allies.in_tier(1)
	ally.set_process(false)
	var enemy: Creature = add_child_autofree(CREATURE.instantiate())
	enemy.launch(EnemyFactory.create(ContentFilter.creatures("castle")[6], "boss"), hero, null)
	enemy.set_process(false)
	enemy.move_to(ally.position + Vector2(4, 0))
	var full := enemy.hp
	ally._next_attack = 0.0
	ally._fight()
	assert_eq(ally.sprite.current_group(), "attack")
	var count := AssetDB.get_frames("creature/pikeman").get_frame_count("attack")
	if count > 1:
		assert_eq(enemy.hp, full, "not before the middle frame")
		assert_false(ally._pending_blow.is_empty())
		ally.sprite._sprite.frame = ceili(count / 2.0)
		ally._fight()
	assert_true(ally._pending_blow.is_empty())
	assert_lt(enemy.hp, full, "the blow landed")


func test_a_long_attack_plays_faster_to_end_in_time() -> void:
	var sprite: UnitSprite = add_child_autofree(UnitSprite.new())
	sprite.setup("creature/pikeman")
	var seconds := sprite.group_seconds("attack")
	sprite.play("attack", seconds / 2.0)
	assert_almost_eq(sprite._sprite.speed_scale, 2.0, 0.001, "twice as fast")
	sprite.play("attack", seconds * 2.0)
	assert_almost_eq(sprite._sprite.speed_scale, 1.0, 0.001, "never slower than its art")
	sprite.play("attack", seconds / 2.0)
	sprite.play("idle")
	assert_almost_eq(sprite._sprite.speed_scale, 1.0, 0.001, "other groups at their own pace")


func test_the_ballista_lets_its_bolts_go_at_the_climax_frame() -> void:
	var ballista: Ballista = add_child_autofree(Ballista.new())
	ballista.setup(hero)
	ballista.set_process(false)
	WarMachines.equip(hero, ["ballista"])
	var enemy: Creature = add_child_autofree(CREATURE.instantiate())
	enemy.launch(EnemyFactory.create(ContentFilter.creatures("castle")[0], "boss"), hero, null)
	enemy.set_process(false)
	enemy.move_to(ballista.position + Vector2(200, 0))
	assert_true(ballista.fire())
	ballista._process(0.0)
	var wait := ballista._release_at - GameClock.now()
	assert_eq(ballista.bolts_flying(), 0 if wait > 0.0 else 1)
	GameClock._elapsed += maxf(wait, 0.0) + 0.001
	ballista._process(0.0)
	assert_eq(ballista.bolts_flying(), 1)


func test_a_ballista_got_during_the_run_comes_in_at_the_hero() -> void:
	var ballista: Ballista = add_child_autofree(Ballista.new())
	ballista.setup(hero)
	ballista.set_process(false)
	hero.position = Vector2(500, 200)
	ballista._process(0.0)
	assert_false(ballista.visible, "none without Artillery or the Blacksmith's")
	WarMachines.equip(hero, ["ballista"])
	ballista._process(0.0)
	assert_true(ballista.visible)
	assert_eq(ballista.position, hero.position, "it comes in at the Hero")
	ballista._process(0.1)
	assert_ne(ballista.position, hero.position, "and rolls out to its place")


func test_the_ballista_aims_at_the_thickest_crowd() -> void:
	WarMachines.equip(hero, ["ballista"])
	var ballista: Ballista = add_child_autofree(Ballista.new())
	ballista.setup(hero)
	ballista.set_process(false)
	var spots: Array[Vector2] = [Vector2(-200, 0), Vector2(200, 0), Vector2(210, 10), Vector2(190, -10)]
	var enemies: Array[Creature] = []
	for i in spots.size():
		var enemy: Creature = add_child_autofree(CREATURE.instantiate())
		# The one alone is the strongest by far.
		enemy.launch(EnemyFactory.create(ContentFilter.creatures("castle")[0], "boss" if i == 0 else ""), hero, null)
		enemy.set_process(false)
		enemy.move_to(ballista.position + spots[i])
		enemies.append(enemy)
	assert_true(ballista.fire())
	assert_ne(ballista._target, enemies[0], "not the strong one standing alone")
	assert_has(enemies.slice(1), ballista._target, "one of the three together")


func test_the_ballista_stands_still_round_its_shots() -> void:
	WarMachines.equip(hero, ["ballista"])
	var ballista: Ballista = add_child_autofree(Ballista.new())
	ballista.setup(hero)
	ballista.set_process(false)
	var still := float(JsonFile.load_field("res://data/balance.json", "skills")["ballista"]["still_seconds"])
	var enemy: Creature = add_child_autofree(CREATURE.instantiate())
	enemy.launch(EnemyFactory.create(ContentFilter.creatures("castle")[0], "boss"), hero, null)
	enemy.set_process(false)
	enemy.move_to(ballista.position + Vector2(200, 0))
	ballista._next_volley = GameClock.now() + still + 0.1
	assert_false(ballista.holds_still(), "free to roll until shortly before")
	GameClock._elapsed += 0.2
	assert_true(ballista.holds_still(), "still before its shot")
	var at := ballista.position
	hero.position += Vector2(300, 0)
	ballista._process(0.1)
	assert_eq(ballista.position, at, "it didn't roll after the Hero")
	GameClock._elapsed += 5.0
	ballista._process(0.0)
	GameClock._elapsed += maxf(ballista._release_at - GameClock.now(), 0.0) + 0.001
	ballista._process(0.0)
	assert_eq(ballista.bolts_flying(), 1, "the bolt left")
	assert_true(ballista.holds_still(), "still after its shot")
	GameClock._elapsed += still + 0.01
	assert_false(ballista.holds_still())
	ballista._process(0.1)
	assert_ne(ballista.position, at, "rolling after the Hero again")


func test_a_shot_at_an_enemy_slain_before_it_leaves_flies_on_past_it() -> void:
	var allies: AllyManager = add_child_autofree(AllyManager.new())
	allies.setup(hero, add_child_autofree(Node2D.new()))
	allies.add("lich")
	var ally := allies.in_tier(5)
	ally.set_process(false)
	var enemy: Creature = add_child_autofree(CREATURE.instantiate())
	enemy.launch(EnemyFactory.create(ContentFilter.creatures("castle")[6], "boss"), hero, null)
	enemy.set_process(false)
	var spot := ally.position + Vector2(80, -60)
	enemy.move_to(spot)
	ally._next_attack = 0.0
	ally._fight()
	if ally._pending_shots.is_empty():
		pending("this art lets its shot go at once")
		return
	enemy.take_damage(enemy.hp * 10.0, true)
	assert_false(enemy.is_alive())
	ally.sprite._sprite.frame = ally.sprite._sprite.sprite_frames.get_frame_count(
			ally.sprite.current_animation()) - 1
	ally._next_attack = INF
	ally._fight()
	assert_eq(allies._shots.size(), 1, "the shot left all the same")
	var shot: Dictionary = allies._shots[0]
	assert_true(shot["lost"])
	var from: Vector2 = shot["from"]
	var aim: Vector2 = shot["aim"]
	assert_almost_eq(from.direction_to(aim).angle_to(from.direction_to(spot)), 0.0, 0.001,
			"toward where the enemy was last seen")
	assert_almost_eq(from.distance_to(aim), maxf(ally.shoot_range(), from.distance_to(spot)), 0.5,
			"and on, as far as the shooter shoots")


func test_the_hill_fort_makes_gogs_magogs_for_the_week() -> void:
	hero.town = "inferno"
	var allies: AllyManager = add_child_autofree(AllyManager.new())
	allies.setup(hero, add_child_autofree(Node2D.new()))
	assert_eq(allies.add("gog"), "")
	assert_has(allies.upgrade_until_week(), "magog")
	assert_eq(allies.in_tier(2).creature_id, "magog")
	allies._on_day_started(Calendar.day + Calendar.DAYS_PER_WEEK - 1)
	assert_eq(allies.in_tier(2).creature_id, "magog", "still Magogs on the 7th Day")
	allies._on_day_started(Calendar.day + Calendar.DAYS_PER_WEEK)
	assert_eq(allies.in_tier(2).creature_id, "gog", "back to Gogs a Week after the visit")


func test_gogs_and_magogs_lob_level_shots_in_a_small_arc() -> void:
	assert_gt(ShotArt.arc("magog", 0.5, Vector2.RIGHT), 0.0, "highest in the middle")
	assert_almost_eq(ShotArt.arc("magog", 0.0, Vector2.LEFT), 0.0, 0.001, "from the launch point")
	assert_almost_eq(ShotArt.arc("gog", 1.0, Vector2.LEFT), 0.0, 0.001, "down to where it lands")
	assert_eq(ShotArt.arc("magog", 0.5, Vector2.UP), 0.0, "a steep shot flies straight")
	assert_eq(ShotArt.arc("archer", 0.5, Vector2.RIGHT), 0.0, "arrows fly straight")
	assert_lt(ShotArt.arc_heading("magog", 0.0, Vector2.RIGHT, 100.0).y, 0.0, "it points up as it rises")
	assert_gt(ShotArt.arc_heading("magog", 1.0, Vector2.RIGHT, 100.0).y, 0.0, "and down as it sinks")
	assert_true((JsonFile.feel("shots")["impacts"] as Dictionary).has("magog"), "the Magog's fireball bursts where it lands")


func test_intelligence_raises_the_capture_rate() -> void:
	assert_almost_eq(hero.stats.get_stat("interact_speed"), 1.0, 0.0001)
	_give("intelligence", 1)
	assert_almost_eq(hero.stats.get_stat("interact_speed"), 1.25, 0.0001)
	_give("intelligence", 3)
	assert_almost_eq(hero.stats.get_stat("interact_speed"), 1.75, 0.0001, "Expert: +75%")
