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
	for town: String in TownRules.town_ids():
		SaveData.reset_town(town)


# A skill at that level; Ultimate opens the Grail buildings it needs.
func _give(skill: String, level: int) -> void:
	if level > Ultimate.BASE_LEVELS:
		for town: String in TownRules.town_ids():
			SaveData.add_building(town, TownRules.GRAIL, {})
	hero.skills.acquire(skill)
	while hero.skills.level(skill) < level and hero.skills.level_up(skill):
		pass
	assert_eq(hero.skills.level(skill), level, skill)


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


func test_ultimate_scholar_asks_which_spell_rises() -> void:
	_give("scholar", 3)
	hero.spellbook.acquire("fireball")
	assert_false(Scholar.asks(hero, 2), "below Ultimate chance decides")
	_give("scholar", 4)
	assert_false(Scholar.asks(hero, 1), "Week 1 is the run's start")
	assert_true(Scholar.asks(hero, 2))
	var cards: Array = Scholar.request(hero)["choices"]
	assert_eq(cards.map(func(c: Dictionary) -> String: return c["id"]), ["slow", "fireball"])
	assert_eq(cards[1]["detail"], "Advanced")
	assert_string_contains(Scholar.raise(hero, "fireball"), "Fireball rises to Advanced")
	assert_eq(hero.spellbook.get_spell("slow").level, 1)
	for id: String in hero.spellbook.ids():
		if id != "slow":
			hero.spellbook.remove(id)
	assert_false(Scholar.asks(hero, 2), "one spell needs no choice")


func test_ultimate_scholar_leaves_it_to_chance_once_ticked() -> void:
	_give("scholar", 4)
	hero.spellbook.acquire("fireball")
	hero.spellbook.acquire("haste")
	var before := _spell_levels()
	var window := MapObjectWindow.new()
	window.setup(Scholar.request(hero))
	add_child_autofree(window)
	assert_not_null(window.skip_button, "a box to tick")
	assert_eq(Scholar.request(hero)["skip_text"], "Choose randomly for me")
	window._armed = true
	window.skip_button.button_pressed = true
	window._confirm()
	assert_true(hero.study_by_chance)
	assert_string_contains(Scholar.answered(hero, "slow"), "Scholar: ")
	assert_eq(_spell_levels(), before + 1)
	assert_false(Scholar.asks(hero, 3), "it isn't asked again")
	assert_string_contains(Scholar.study(hero, 3), "Scholar: ")
	assert_eq(_spell_levels(), before + 2)
	hero.setup(HeroData.find("sandro"))
	assert_false(hero.study_by_chance, "a new run asks again")


# The Hero's spells' levels added up.
func _spell_levels() -> int:
	return hero.spellbook.ids().reduce(func(sum: int, id: String) -> int: return sum + hero.spellbook.get_spell(id).level, 0)


func test_ultimate_tactics_freezes_the_horde_for_all_of_monday() -> void:
	var tactics: Tactics = add_child_autofree(Tactics.new())
	tactics.setup(hero, self, 0.0)
	_give("tactics", 4)
	tactics.begin_week(2)
	assert_almost_eq(Tactics.frozen_until - GameClock.now(), Calendar.day_seconds(), 0.01)


func test_ultimate_diplomacy_wins_level_six_of_the_heros_town_only() -> void:
	_give("diplomacy", 4)
	var allies: AllyManager = add_child_autofree(AllyManager.new())
	allies.setup(hero, add_child_autofree(Node2D.new()))
	var diplomacy: Diplomacy = add_child_autofree(Diplomacy.new())
	diplomacy.setup(hero, allies)
	var limits := {}
	for id: String in [ContentFilter.creatures(hero.town)[0]["id"],
			ContentFilter.creatures("castle" if hero.town != "castle" else "rampart")[0]["id"]]:
		var creature: Creature = add_child_autofree(CREATURE.instantiate())
		creature.setup(id, 10.0, 10.0)
		creature.set_process(false)
		limits[id] = diplomacy.level_limit(creature)
	assert_eq(limits.values(), [6, 5])


func test_ultimate_first_aid_heals_a_fifth_of_a_blow_back() -> void:
	hero.set_process(false)
	_give("first_aid", 4)
	hero.stats.add_modifier("test", "hp_regen", "flat", -hero.stats.get_stat("hp_regen"))
	var taken := hero.take_damage(20.0)
	assert_gt(taken, 0.0)
	var low := hero.hp
	for i in 100:
		GameClock._elapsed += 0.05
		hero._process(0.05)
	assert_almost_eq(hero.hp - low, taken * 0.2, taken * 0.02)


func test_only_the_strongest_first_aid_healing_runs() -> void:
	hero.set_process(false)
	_give("first_aid", 4)
	hero.stats.add_modifier("test", "hp_regen", "flat", -hero.stats.get_stat("hp_regen"))
	hero.hp = hero.max_hp() * 0.1
	for amounts: Array in [[20.0, 8.0], [8.0, 20.0]]:
		for amount: float in amounts:
			hero._start_mend(amount)
		var low := hero.hp
		for i in 120:
			GameClock._elapsed += 0.05
			hero._process(0.05)
		assert_almost_eq(hero.hp - low, 20.0 * 0.2, 0.4, "the weaker blow's healing adds nothing")


func test_ultimate_armorer_doubles_the_moment_after_a_blow() -> void:
	var moment := float(JsonFile.feel("hero_hit")["invulnerable_seconds"])
	for level: int in [3, 4]:
		_give("armorer", level)
		hero.set("_safe_until", 0.0)
		assert_gt(hero.take_damage(5.0, true), 0.0)
		var start := GameClock.now()
		var safe := moment * (2.0 if level == 4 else 1.0)
		GameClock._elapsed = start + safe - 0.02
		assert_eq(hero.take_damage(5.0, true), 0.0, "still safe")
		GameClock._elapsed = start + safe + 0.02
		assert_gt(hero.take_damage(5.0, true), 0.0, "struck again")
	var said := SkillManager.level_text(SkillManager.find("armorer"), 4)
	assert_string_contains(said, "%s seconds instead of %s" % [moment * 2.0, moment])


func test_logistics_speeds_creatures_by_half_and_ultimate_mysticism_cuts_costs() -> void:
	_give("logistics", 4)
	assert_almost_eq(hero.stats.get_stat("ally_speed_mult"), 1.2, 0.001)
	var plain := hero.spellbook.get_spell("slow").mana_cost()
	_give("mysticism", 4)
	assert_almost_eq(hero.spellbook.get_spell("slow").mana_cost(), plain * 0.9, 0.001)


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


func test_the_ballista_rides_only_with_artillery() -> void:
	var ballista: Ballista = add_child_autofree(Ballista.new())
	ballista.setup(hero)
	assert_false(ballista.is_present())
	_give("artillery", 1)
	assert_true(ballista.is_present())
	var rules: Dictionary = JsonFile.load_field("res://data/balance.json", "skills")["ballista"]
	var attack := hero.stats.get_stat("attack")
	var expected := 2.0 * (attack + 1.0) * AllyManager.damage_bonus(float(rules["attack"]) + attack - 5.0)
	assert_almost_eq(ballista.damage_against(5.0, 2), expected, 0.001)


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


func test_a_piercing_bolt_strikes_all_it_passes_in_one_frame() -> void:
	var ballista: Ballista = add_child_autofree(Ballista.new())
	ballista.setup(hero)
	ballista.set_process(false)
	_give("artillery", 1)
	hero.stats.add_modifier("test", "bolt_pierce", "flat", 1.0)
	var row: Array[Creature] = []
	for i in 3:
		var enemy: Creature = add_child_autofree(CREATURE.instantiate())
		enemy.launch(EnemyFactory.create(ContentFilter.creatures("castle")[0], "boss"), hero, null)
		enemy.set_process(false)
		enemy.max_hp = 100000.0
		enemy.hp = 100000.0
		enemy.move_to(ballista.position + Vector2(120 + 40 * i, 0))
		row.append(enemy)
	assert_true(ballista.fire())
	GameClock._elapsed += 5.0
	ballista._process(0.0)
	ballista._fly(1.0)
	for enemy in row:
		assert_lt(enemy.hp, 100000.0)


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


func test_ultimate_offense_strikes_back_at_a_blow_that_lands() -> void:
	var offense: Dictionary = SkillManager.find("offense")
	assert_true(offense["levels"][3].any(func(e: Dictionary) -> bool: return e["stat"] == "contact_counter"),
			"Ultimate Offense's own stat")
	var pikeman: Creature = add_child_autofree(CREATURE.instantiate())
	var raw: Dictionary = ContentFilter.creatures("castle").filter(
			func(c: Dictionary) -> bool: return c["id"] == "pikeman")[0]
	pikeman.launch(EnemyFactory.create(raw), hero, null)
	pikeman.set_process(false)
	var full := pikeman.hp
	hero.take_damage(1.0, true, false, "", pikeman)
	assert_eq(pikeman.hp, full, "without the stat nothing strikes back")
	hero.stats.add_modifier("test", "contact_counter", "flat", 2.0)
	hero.set("_safe_until", 0.0)
	var attack := hero.stats.get_stat("attack")
	var expected := maxf(2.0 * (attack + 1.0) * AllyManager.damage_bonus(attack - pikeman.defense_now()), 1.0)
	hero.take_damage(1.0, true, false, "", pikeman)
	assert_lt(pikeman.hp, full, "a blow that lands is struck back")
	assert_gte(pikeman.hp, full - expected - 0.001, "at most 2 x (Attack + 1), by Attack against Defense")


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
	assert_almost_eq(diplomacy.chance_for(own), 0.2, 0.0001)
	assert_almost_eq(diplomacy.chance_for(other), 0.1, 0.0001)
	assert_true(diplomacy.may_join(other, 2))
	other.level = 3
	assert_false(diplomacy.may_join(other, 2))


func test_a_hovering_flyer_is_in_diplomacys_reach_from_further_off() -> void:
	var diplomacy: Diplomacy = add_child_autofree(Diplomacy.new())
	diplomacy.setup(hero, add_child_autofree(AllyManager.new()))
	var griffin: Creature = add_child_autofree(CREATURE.instantiate())
	griffin.launch(EnemyFactory.create(ContentFilter.creatures("castle").filter(
			func(raw: Dictionary) -> bool: return raw["id"] == "griffin")[0]), hero, null)
	var rules := CreatureBehavior.rules()
	# Where one without room to land waits (Flyer).
	var waits := griffin.radius + float(rules["hero_clearance"]) + float(rules["fly_height"]) + float(rules["landing_distance"])
	for side: Vector2 in [Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		griffin.position = griffin.contact_spot(hero) + side * waits
		griffin.set_airborne(true)
		assert_true(diplomacy.in_reach(griffin, 36.0), "in the air, %s" % side)
		griffin.set_airborne(false)
		assert_false(diplomacy.in_reach(griffin, 36.0), "on the ground it must come nearer, %s" % side)


func test_resistance_past_thirty_percent_counts_less_and_never_reaches_half() -> void:
	hero.stats.add_modifier("a", "resist_chance", "flat", 0.3 - hero.stats.get_stat("resist_chance"))
	assert_almost_eq(hero.stats.get_stat("resist_chance"), 0.3, 0.0001, "in full up to there")
	var last := 0.3
	var gain := 1.0
	for i in 4:
		hero.stats.add_modifier("b%d" % i, "resist_chance", "flat", 0.15)
		var now := hero.stats.get_stat("resist_chance")
		assert_between(now - last, 0.0001, gain - 0.0001, "each more gives less")
		gain = now - last
		last = now
	assert_lt(last, 0.5)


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
	assert_string_contains(text, "per 1,200 Hit Points")
	assert_string_contains(text, "37% there")


func test_expert_necromancy_raises_three_times_basic() -> void:
	var necromancy := _necromancy()
	var basic := necromancy.owed_for("angel", [])
	_give("necromancy", 3)
	assert_almost_eq(necromancy.owed_for("angel", []), basic * 3.0, 0.0001)


func test_necromancy_heals_from_the_living_only() -> void:
	var necromancy := _necromancy()
	var heal_scale: float = JsonFile.load_field("res://data/balance.json", "skills")["necromancy"]["heal_scale"]
	assert_gt(heal_scale, 0.0)
	# A Pikeman has 10 Hit Points; Sandro starts at Basic, 10%.
	assert_almost_eq(necromancy.heal_for("pikeman", []), 10.0 * 0.1 * heal_scale, 0.0001)
	assert_eq(necromancy.heal_for("zombie", ["undead"]), 0.0, "undead")
	assert_eq(necromancy.heal_for("iron_golem", ["non_living"]), 0.0, "non-living")
	assert_almost_eq(necromancy.heal_for("pikeman", []) * necromancy.hp_per_healed() / 10.0, 1.0, 0.0001)
	assert_string_contains(necromancy.tally_text(), "Heals you 1 Hit Point per")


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
	# One bolt against Basic Artillery's two.
	assert_eq(ballista.bolts_flying(), 1)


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


func test_the_tally_counts_what_lands_of_a_great_blow() -> void:
	DamageTally.reset()
	DamageTally.enabled = true
	var dragon: Creature = add_child_autofree(CREATURE.instantiate())
	dragon.launch(EnemyFactory.create(_raw("black_dragon")), hero, null)
	var before := dragon.hp
	DamageTally.add("ballista", dragon, before)
	dragon.take_damage(before)
	assert_true(dragon.is_alive())
	assert_almost_eq(DamageTally.totals["ballista"], before - dragon.hp, 0.01)
	# A bank's guard takes no more than its share within the window.
	dragon.burst_share = 0.2
	dragon.burst_window = 1.0
	for i in 2:
		before = dragon.hp
		DamageTally.reset()
		DamageTally.add("ballista", dragon, dragon.max_hp * 0.15)
		dragon.take_damage(dragon.max_hp * 0.15)
		assert_almost_eq(DamageTally.totals["ballista"], before - dragon.hp, 0.01)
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


func test_the_spells_on_a_stack_last_through_an_upgrade_and_back() -> void:
	hero.town = "inferno"
	var allies: AllyManager = add_child_autofree(AllyManager.new())
	allies.setup(hero, add_child_autofree(Node2D.new()))
	assert_eq(allies.add("gog"), "")
	var stack := allies.in_tier(2)
	stack.position = Vector2(70, 40)
	stack.add_buff("spell_bless", {"max_damage": 1.0}, 1000.0)
	assert_has(allies.upgrade_until_week(), "magog")
	stack = allies.in_tier(2)
	assert_eq(stack.creature_id, "magog")
	assert_eq(stack.buff("max_damage"), 1.0, "Bless lasts on")
	assert_eq(stack.position, Vector2(70, 40), "where it stood")
	allies.end_week_upgrades()
	stack = allies.in_tier(2)
	assert_eq(stack.creature_id, "gog")
	assert_eq(stack.raw["id"], "gog")
	assert_eq(stack.buff("max_damage"), 1.0, "and through the way back")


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



func test_ultimate_intelligence_captures_at_once() -> void:
	var ultimate: Array = SkillManager.find("intelligence")["levels"][3]
	assert_gte(1.0 + float(ultimate[0]["value"]), 100.0, "a flag rises at a hundred times its speed or more")


func test_diplomacy_wins_twice_as_many_creatures() -> void:
	_give("diplomacy", 1)
	assert_almost_eq(hero.stats.get_stat("join_chance"), 0.1, 0.0001, "Basic: 10%")
	_give("diplomacy", 3)
	assert_almost_eq(hero.stats.get_stat("join_chance"), 0.3, 0.0001, "Expert: 30%")


func test_from_four_morale_and_luck_some_wins_count_double_or_triple() -> void:
	var rules := MoraleLuck.rules()
	assert_eq(MoraleLuck.share("double_share", 3) + MoraleLuck.share("triple_share", 3), 0.0, "never below multi_from")
	assert_eq(MoraleLuck.share("triple_share", 4), float(rules["triple_share"][0]))
	assert_eq(MoraleLuck.share("triple_share", 50), float(rules["triple_share"][-1]), "the last holds")
	for points: int in [3, 4, 7, 50]:
		var won := [0, 0, 0, 0]
		var rolls := 24000
		for i in rolls:
			won[MoraleLuck.wins("good_luck", points, float(i) / rolls)] += 1
		var chance := minf(points, 24) / 24.0
		assert_almost_eq(1.0 - float(won[0]) / rolls, chance, 0.001, "the chance to win is the same as ever")
		assert_almost_eq(float(won[2]) / rolls, chance * MoraleLuck.share("double_share", points), 0.001)
		assert_almost_eq(float(won[3]) / rolls, chance * MoraleLuck.share("triple_share", points), 0.001)
	assert_eq(MoraleLuck.morale_roll(4, 0.0), 3, "three strikes more")
	assert_eq(MoraleLuck.morale_roll(3, 0.0), 1)
	assert_eq(MoraleLuck.luck_mult(4, 0.0), float(rules["triple_luck_mult"]))
	assert_eq(MoraleLuck.luck_mult(4, 1.0 / 24.0), float(rules["double_luck_mult"]))
	assert_eq(MoraleLuck.luck_mult(4, 3.9 / 24.0), float(rules["lucky_mult"]))


func test_the_luck_and_leadership_texts_give_the_real_chances() -> void:
	for skill: Array in [["luck", "luck"], ["leadership", "morale"]]:
		for level in range(1, 5):
			var text := SkillManager.level_text(SkillManager.find(skill[0]), level)
			for line: String in InfoCards._win_lines(skill[1], MoraleLuck.chance(skill[1], level), level):
				assert_string_contains(text, line)


func test_more_morale_or_luck_is_always_worth_more() -> void:
	var before := 0.0
	for points in range(1, 25):
		var won := 0.0
		for i in 2400:
			won += MoraleLuck.luck_mult(points, i / 2400.0) - 1.0
		assert_gt(won, before, "+%d" % points)
		before = won


func test_an_extra_strike_goes_to_another_enemy_once_its_own_fell() -> void:
	var allies: AllyManager = add_child_autofree(AllyManager.new())
	allies.setup(hero, add_child_autofree(Node2D.new()))
	allies.add("skeleton")
	var ally := allies.in_tier(1)
	ally.set_process(false)
	var enemies: Array[Creature] = []
	for i in 2:
		var enemy: Creature = add_child_autofree(CREATURE.instantiate())
		enemy.launch(EnemyFactory.create(ContentFilter.creatures("castle")[6], "boss"), hero, null)
		enemy.set_process(false)
		enemy.move_to(ally.position + Vector2(4.0 * i, 0.0))
		enemies.append(enemy)
	for i in 2:
		ally._follow_ups.append({"at": 0.0 if i == 0 else INF, "enemy": enemies[0], "serial": enemies[0].serial,
				"double": false, "gap": 0.0, "or_another": true})
	enemies[0].hp = 0.0
	enemies[0].take_damage(1.0)
	assert_false(AllyTargeting.alive(enemies[0]))
	var hp := enemies[1].hp
	ally._strike_follow_ups()
	assert_eq(ally._follow_ups[0]["enemy"], enemies[1], "the strike after it stays on the new one")
	ally._land_blow()
	assert_lt(enemies[1].hp, hp, "the extra strike landed on the other")


func test_a_blow_tells_how_much_the_armour_blocked() -> void:
	watch_signals(hero)
	hero.take_damage(10.0, true, false, "", null, false, hero.stats.get_stat("defense") + 1.0)
	assert_signal_not_emitted(hero, "blocked", "an attacker above the Hero's Defense isn't blocked")
	hero._safe_until = 0.0
	hero.hp = hero.max_hp()
	hero.stats.add_modifier("test", "defense", "flat", 40.0)
	var taken := hero.take_damage(10.0, true, false, "", null, false, 0.0)
	assert_signal_emitted(hero, "blocked")
	var sent: Array = get_signal_parameters(hero, "blocked")
	assert_almost_eq(float(sent[0]) + taken, 10.0, 0.001, "blocked and taken make the whole blow")
	assert_eq(sent[1], 10.0)


func test_only_a_well_blocked_blow_is_shown_and_the_option_hides_it() -> void:
	var feel: FeelEffects = add_child_autofree(FeelEffects.new())
	feel.setup(hero)
	feel.set_process(false)
	var rules: Dictionary = feel._rules["hero_block"]
	var most := 100.0 * float(rules["share"])
	feel._on_hero_blocked(most - 1.0, 100.0)
	assert_eq(feel._shown_numbers.size(), 0, "too small a part of it")
	feel._on_hero_blocked(float(rules["least"]) - 0.5, float(rules["least"]))
	assert_eq(feel._shown_numbers.size(), 0, "too few Hit Points")
	Settings.blocked_hits_shown = false
	feel._on_hero_blocked(most + 1.0, 100.0)
	assert_eq(feel._shown_numbers.size(), 0, "switched off")
	Settings.blocked_hits_shown = true
	feel._on_hero_blocked(most + 1.0, 100.0)
	feel._on_hero_blocked(most + 1.0, 100.0)
	assert_eq(feel._shown_numbers.size(), 1, "one at a time")


func test_meteor_shower_leans_to_the_thickest_crowd() -> void:
	hero.spellbook.acquire("meteor_shower")
	var meteor := hero.spellbook.get_spell("meteor_shower")
	for at: Vector2 in [Vector2(200, 0), Vector2(205, 5), Vector2(195, 5), Vector2(200, 10),
			Vector2(-200, 0), Vector2(0, 220), Vector2(0, -220), Vector2(-150, 150)]:
		var creature: Creature = add_child_autofree(CREATURE.instantiate())
		creature.launch(EnemyFactory.create(_raw("pikeman")), hero, null)
		creature.set_process(false)
		creature.position = hero.position + at
	for creature in SpatialGrid.all():
		SpatialGrid.update(creature)
	var targets := SpatialGrid.in_radius(hero.position, 270.0)
	assert_eq(targets.size(), 8)
	var crowd := 0
	for i in 1000:
		if meteor._aim(targets).position.x > hero.position.x + 100.0:
			crowd += 1
	# Half the creatures stand in the crowd: a random pick lands there half the time.
	assert_between(crowd, 820, 930, "1 - 0.5^3 of the time with three picks")


func test_frost_ring_lands_on_its_creature_standing_or_walking() -> void:
	hero.spellbook.acquire("frost_ring")
	var ring := hero.spellbook.get_spell("frost_ring")
	var creature: Creature = add_child_autofree(CREATURE.instantiate())
	creature.launch(EnemyFactory.create(_raw("pikeman")), hero, null)
	creature.set_process(false)
	creature.position = hero.position + Vector2(150, 0)
	creature.speed = 140.0
	var walked := creature.position + creature.position.direction_to(hero.position) * creature.speed * ring.stat("delay")
	for i in 200:
		var spot: Vector2 = ring._ring_spot(creature)
		for at: Vector2 in [creature.position, walked]:
			assert_between(at.distance_to(spot), ring.stat("hole"), ring.stat("area"), "in the ring")


func test_archery_does_not_help_war_machines() -> void:
	var plain := WarMachines.shot_damage(hero, 10.0, 5.0, 3)
	_give("archery", 3)
	assert_eq(WarMachines.shot_damage(hero, 10.0, 5.0, 3), plain, "a Ballista gains nothing")
	assert_gt(WarMachines.shot_damage(hero, 10.0, 5.0, 3, true), plain, "archers on a tower do")
	hero.stats.add_modifier("test_bow", "ranged_damage_mult", "percent", 0.15)
	assert_almost_eq(WarMachines.shot_damage(hero, 10.0, 5.0, 3), plain * 1.15, 0.01, "a worn bow still helps a war machine")


func test_ultimate_archery_chains_a_shot_once_without_its_cloud() -> void:
	var archery: Dictionary = SkillManager.find("archery")
	assert_true(archery["levels"][3].any(func(e: Dictionary) -> bool: return e["stat"] == "shot_chain"))
	var manager: AllyManager = add_child_autofree(AllyManager.new())
	manager.setup(hero, add_child_autofree(Node2D.new()))
	manager.set_process(false)
	manager.add("lich")
	var lich := manager.army_ally("lich")
	lich.set_process(false)
	var enemies: Array[Creature] = []
	# The second stands outside the cloud, the third near the second.
	for x: float in [100.0, 220.0, 250.0]:
		var enemy: Creature = add_child_autofree(CREATURE.instantiate())
		enemy.setup("pikeman", 100000.0, 10.0)
		enemy.set_process(false)
		enemy.move_to(hero.position + Vector2(x, 0.0))
		enemies.append(enemy)
	hero.stats.add_modifier("test", "shot_chain", "flat", 10.0)
	hero.stats.add_modifier("test", "attack", "flat", 1.0)
	manager.shoot(hero.position, enemies[0], 50.0, lich, 11)
	for i in 400:
		manager._process(1.0 / 60.0)
	assert_lt(enemies[0].hp, 100000.0, "the shot hits")
	assert_lt(enemies[1].hp, 100000.0, "and flies on to the nearest other enemy")
	assert_eq(enemies[2].hp, 100000.0, "once only, and the second hit has no cloud")


func test_ultimate_sorcery_doubles_a_spells_hit_by_spell_power() -> void:
	hero.spellbook.acquire("magic_arrow")
	var spell := hero.spellbook.get_spell("magic_arrow")
	var enemy: Creature = add_child_autofree(CREATURE.instantiate())
	enemy.setup("pikeman", 1000000.0, 10.0)
	enemy.set_process(false)
	spell.hit(enemy, 1.0, 0.0)
	assert_almost_eq(1000000.0 - enemy.hp, spell.stat("damage"), 0.01, "no chance without the skill")
	_give("sorcery", 4)
	assert_gt(hero.stats.get_stat("spell_crit_per_power"), 0.0)
	# Spell Power enough for a sure thing.
	hero.stats.add_modifier("test", "spell_power", "flat", 200.0)
	enemy.hp = enemy.max_hp
	spell.hit(enemy, 1.0, 0.0)
	assert_almost_eq(1000000.0 - enemy.hp, spell.stat("damage") * 2.0, 0.01)


func test_ultimate_resistance_keeps_enemy_effects_off_at_experts_chance() -> void:
	EnemyAbilities.afflict(hero, "weakness")
	assert_true(hero.effects.has("weakness"), "it lands without the skill")
	hero.effects.clear()
	_give("resistance", 4)
	assert_almost_eq(hero.stats.get_stat("resist_chance"), 0.2, 0.0001)
	for ability: String in ["weakness", "disease", "poison"]:
		EnemyAbilities.afflict(hero, ability)
		assert_false(hero.effects.has(ability), ability)
	EnemyAbilities.afflict(hero, "fear")
	assert_true(hero.effects.has("fear"), "Fear is the army's")


func test_ultimate_pathfinding_doubles_the_roads_bonus() -> void:
	var map := WorldMap.new()
	map.generate(3, "dirt")
	var road := Vector2.INF
	var kind := ""
	for y in map.size:
		for x in map.size:
			if road == Vector2.INF and not map.road_of(Vector2i(x, y)).is_empty():
				kind = map.road_of(Vector2i(x, y))
				road = map.middle_of(Vector2i(x, y))
	assert_ne(road, Vector2.INF, "seed 3 has a road")
	var bonus := float(JsonFile.load_field("res://data/balance.json", "map")["roads"]["speed"][kind]) - 1.0
	assert_almost_eq(map.speed_factor(road, 0.0, hero.stats.get_stat("road_bonus_mult")), 1.0 + bonus, 0.001)
	assert_eq(map.road_factor(_cell_with(map, ""), 2.0), 1.0, "nothing off the road")
	_give("pathfinding", 4)
	assert_almost_eq(hero.stats.get_stat("scenery_cut"), 0.75, 0.0001, "Expert's share")
	assert_almost_eq(map.speed_factor(road, 0.0, hero.stats.get_stat("road_bonus_mult")), 1.0 + bonus * 2.0, 0.001)
	assert_almost_eq(map.road_factor(road, hero.stats.get_stat("road_bonus_mult")), 1.0 + bonus * 2.0, 0.001)


func test_ultimate_diplomacy_wins_them_upgraded_and_frightens_the_rest() -> void:
	var allies: AllyManager = add_child_autofree(AllyManager.new())
	allies.setup(hero, add_child_autofree(Node2D.new()))
	var diplomacy: Diplomacy = add_child_autofree(Diplomacy.new())
	diplomacy.setup(hero, allies)
	diplomacy.set_process(false)
	assert_eq(diplomacy.joins_as("pikeman")["id"], "pikeman")
	var pikeman: Creature = add_child_autofree(CREATURE.instantiate())
	pikeman.launch(EnemyFactory.create(_castle(1)), hero, null)
	pikeman.set_process(false)
	pikeman.move_to(hero.position + Vector2(60, 0))
	diplomacy._may_flee(pikeman)
	assert_false(pikeman.is_fleeing(), "not without the skill")
	_give("diplomacy", 4)
	assert_eq(diplomacy.joins_as("pikeman")["id"], "halberdier")
	assert_eq(diplomacy.joins_as("halberdier")["id"], "halberdier", "one already upgraded joins as it is")
	hero.stats.add_modifier("test", "refuse_flee_chance", "flat", 1.0)
	diplomacy._may_flee(pikeman)
	assert_true(pikeman.is_fleeing())
	var from := pikeman.position.distance_to(hero.position)
	for i in 10:
		pikeman.tick(0.05)
	assert_gt(pikeman.position.distance_to(hero.position), from, "it runs from the Hero")
	GameClock._elapsed += 6.0
	assert_false(pikeman.is_fleeing(), "for 5 seconds")
	GameClock._elapsed -= 6.0


func test_scholar_passes_by_spells_whose_levels_are_not_the_heros_to_raise() -> void:
	_give("scholar", 4)
	for id: String in hero.spellbook.ids():
		hero.spellbook.remove(id)
	for id: String in ["town_portal", "titans_lightning_bolt"]:
		assert_true(hero.spellbook.acquire(id), id)
	assert_eq(Scholar.candidates(hero), [] as Array[String])


func test_a_scroll_says_the_experience_it_gave() -> void:
	hero.stats.add_modifier("test", "xp_mult", "percent", 1.0)
	var scrolls := _scrolls()
	var amount := float(scrolls._rules["experience"]) * hero.stats.get_stat("xp_mult")
	assert_string_contains(scrolls.read(), "+%d Experience" % roundi(amount))


func test_a_places_morale_is_named_as_the_place() -> void:
	hero.stats.add_modifier("map_object/rally_flag/1", "morale", "flat", 1.0)
	assert_eq(MoraleLuck.stat_parts(hero.stats, "morale"), [[MapObjectManager.find("rally_flag")["name"], 1]])


func test_a_necropolis_hero_raises_skeletons_in_another_town_too() -> void:
	hero.town = "castle"
	var necromancy := _necromancy()
	var allies: AllyManager = necromancy._allies
	var pikemen := allies.count(1)
	assert_eq(necromancy.raised_creature().get("id"), "skeleton")
	necromancy.add_owed(2.5)
	assert_eq(necromancy.raise(), 2)
	assert_eq(allies.count(1), pikemen, "none among the Town's own")
	assert_eq(allies.hired().size(), 1)
	assert_eq(allies.hired()[0].creature_id, "skeleton")
	assert_eq(allies.hired()[0].count(), 2)
	necromancy.add_owed(1.0)
	necromancy.raise()
	assert_eq(allies.hired()[0].count(), 3, "more join the same stack")
