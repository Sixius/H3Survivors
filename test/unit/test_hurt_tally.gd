extends GutTest
## The end screen's Damage taken: what the Hero took by source, what Defense
## blocked and what never landed, the Hit Points healed, and its tab beside
## Damage dealt.

const HERO := preload("res://scenes/hero.tscn")
const CREATURE := preload("res://scenes/creature.tscn")
const VICTORY := preload("res://ui/victory_screen.tscn")

var hero: Hero
var _difficulty := ""
var _elapsed := 0.0


func before_each() -> void:
	_difficulty = Settings.difficulty
	_elapsed = GameClock._elapsed
	GameClock._elapsed = 100.0
	Settings.difficulty = "normal"
	Rng.seed_run(7)
	HurtTally.reset()
	HurtTally.enabled = true
	hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("sandro"))
	hero.set_process(false)
	hero.spellbook.set_process(false)
	hero.stats.set_primary_skills({"attack": 0, "defense": 10, "spell_power": 0, "knowledge": 0})
	hero.stats.add_modifier("test_no_resist", "resist_chance", "flat", -1.0)


func after_each() -> void:
	Settings.difficulty = _difficulty
	GameClock._elapsed = _elapsed
	HurtTally.reset()
	HurtTally.enabled = false


func test_a_creatures_hits_count_on_its_row_whatever_its_kind() -> void:
	assert_eq(HurtTally.row_of("contact/pikeman/boss"), "creature/pikeman")
	assert_eq(HurtTally.row_of("shot/archer"), "creature/archer")
	assert_eq(HurtTally.row_of("collision/imp/guard"), "creature/imp")
	assert_eq(HurtTally.row_of("moat"), "moat")
	assert_eq(HurtTally.row_of(""), "other")


func test_a_blow_counts_what_was_taken_and_what_defense_blocked() -> void:
	var taken := hero.take_damage(20.0, true, false, "contact/pikeman", null, false, 0.0)
	var row: Dictionary = HurtTally.taken["creature/pikeman"]
	assert_almost_eq(row["taken"], taken, 0.001)
	assert_almost_eq(row["blocked"], 20.0 - taken, 0.001, "Defense 10 against Attack 0 blocks some")
	assert_gt(row["blocked"], 0.0)
	assert_almost_eq(row["contact"], taken, 0.001)
	assert_almost_eq(row["blocked_by"]["defense"], 20.0 - taken, 0.001, "all of it by Defense")


func test_armorer_and_a_spell_share_what_they_cut() -> void:
	hero.stats.add_modifier("skill_armorer", "damage_reduction", "flat", 0.2)
	hero.stats.add_modifier("spell_shield", "damage_reduction", "flat", 0.1)
	hero.stats.add_modifier("spell_shield/blow", "contact_damage_reduction", "flat", 0.2)
	var taken := hero.take_damage(20.0, true, false, "contact/pikeman", null, false, 10.0)
	var by: Dictionary = HurtTally.taken["creature/pikeman"]["blocked_by"]
	assert_almost_eq(by["skill_armorer"] * 0.5, by["spell_shield"], 0.001, "Armorer's 20% twice the spell's 10%")
	assert_true(by.has("spell_shield/blow"))
	assert_false(by.has("defense"), "Defense even with the Attack stops nothing")
	var sum := 0.0
	for cause: String in by:
		sum += by[cause]
	assert_almost_eq(sum, 20.0 - taken, 0.001)


func test_the_short_safety_after_a_blow_is_not_prevented_but_the_sanctuary_is() -> void:
	hero.take_damage(20.0, true, false, "contact/pikeman", null, false, 0.0)
	hero.take_damage(20.0, true, false, "contact/pikeman", null, false, 0.0)
	assert_eq(HurtTally.taken["creature/pikeman"]["prevented"], 0.0, "a blow's grace")
	hero.shield_until(GameClock.now() + 5.0, "map_object/sanctuary")
	hero.take_damage(20.0, false, true, "shot/archer", null, false, 0.0)
	assert_eq(HurtTally.taken["creature/archer"]["prevented"], 20.0)
	assert_eq(HurtTally.taken["creature/archer"]["prevented_by"], {"map_object/sanctuary": 20.0})
	assert_eq(HurtTally.taken["creature/archer"]["taken"], 0.0)


func test_a_resisted_hit_is_prevented() -> void:
	hero.stats._limits = {}
	hero.stats.add_modifier("test_resist", "resist_chance", "flat", 2.0)
	hero.take_damage(15.0, false, true, "shot/archer", null, false, 0.0)
	assert_eq(HurtTally.taken["creature/archer"]["prevented_by"], {"skill_resistance": 15.0})


func test_pressing_is_shared_out_between_the_creatures() -> void:
	hero.take_collision(6.0, {"imp": 2.0, "imp/guard": 1.0, "gog": 3.0}, 10.0)
	var cut := hero.damage_cut(true, false)
	assert_almost_eq(HurtTally.taken["creature/imp"]["taken"], 3.0 * cut, 0.001, "both kinds of Imp on one row")
	assert_almost_eq(HurtTally.taken["creature/gog"]["collision"], 3.0 * cut, 0.001)
	assert_almost_eq(HurtTally.taken["creature/gog"]["blocked"], 0.5 * (10.0 - 6.0 * cut), 0.001)
	assert_almost_eq(HurtTally.taken["creature/gog"]["blocked_by"]["defense"], 0.5 * 4.0, 0.001)


func test_hits_that_took_hit_points_are_counted_but_pressing_is_not() -> void:
	hero.take_damage(20.0, true, false, "contact/pikeman", null, false, 0.0)
	hero.take_damage(20.0, true, false, "contact/pikeman", null, false, 0.0)
	hero.take_damage(20.0, false, true, "shot/pikeman", null, true, 0.0)
	hero.take_collision(6.0, {"pikeman": 1.0}, 10.0)
	assert_eq(HurtTally.taken["creature/pikeman"]["hits"], 2, "the second blow fell in the grace after the first; pressing is no hit")


func test_a_death_stare_counts_on_the_creature() -> void:
	var gorgon: Creature = add_child_autofree(CREATURE.instantiate())
	gorgon.launch(EnemyFactory.create(EnemyAbilities.raw_of("mighty_gorgon")), hero, null)
	gorgon.set_process(false)
	hero.lose(10.0, "ability/death_stare", gorgon)
	assert_eq(HurtTally.taken["creature/mighty_gorgon"]["ability"], 10.0)


func test_healing_and_regeneration_count_by_source() -> void:
	hero.hp = hero.max_hp() - 50.0
	hero.heal(10.0, "spell/cure")
	hero.stats.add_modifier("test_regen", "hp_regen", "flat", 4.0)
	hero.set_process(true)
	hero._process(0.5)
	hero.set_process(false)
	assert_eq(HurtTally.healed["spell/cure"], 10.0)
	assert_almost_eq(float(HurtTally.healed["regeneration"]), (hero.stats.get_stat("hp_regen")) * 0.5, 0.001)


func test_the_first_aid_tent_heals_under_its_own_name() -> void:
	WarMachines.equip(hero, ["first_aid_tent"])
	hero.skills.acquire("first_aid")
	hero.stats.add_modifier("artifacts", "hp_regen", "flat", 1.0)
	hero.hp = hero.max_hp() - 50.0
	var before := hero.hp
	hero.set_process(true)
	hero._process(0.5)
	hero.set_process(false)
	var tent: float = WarMachines.find("first_aid_tent")["effects"][0]["value"]
	assert_almost_eq(float(HurtTally.healed["first_aid_tent"]), tent * 0.5, 0.001)
	assert_almost_eq(float(HurtTally.healed["regeneration"]), 0.5, 0.001, "what artifacts heal")
	var sum := 0.0
	for source: String in HurtTally.healed:
		sum += float(HurtTally.healed[source])
	assert_almost_eq(sum, hero.hp - before, 0.001, "with the First Aid skill's, all of it")
	var end_screen: GDScript = load("res://ui/end_screen.gd")
	assert_eq(end_screen.source_name("first_aid_tent"), "First Aid Tent")
	assert_true(end_screen.source_card("first_aid_tent").is_valid(), "its card on a right-click")


func test_the_end_screen_has_a_tab_for_each_and_keeps_its_size() -> void:
	var screen: Control = VICTORY.instantiate()
	screen.stats = {"days": 3, "level": 5, "damage": {"spell/magic_arrow": 300.0},
			"damage_taken": {"creature/pikeman": {"taken": 40.0, "blocked": 12.0, "prevented": 5.0, "contact": 40.0, "hits": 7,
					"blocked_by": {"defense": 9.0, "skill_armorer": 3.0}, "prevented_by": {"skill_resistance": 5.0}},
					"moat": {"taken": 4.0, "blocked": 0.0, "prevented": 0.0}},
			"healed": {"spell/cure": 30.0, "regeneration": 8.0}}
	add_child_autofree(screen)
	await wait_process_frames(2)
	var first: HommButton = screen.find_child("Tab0", true, false)
	var second: HommButton = screen.find_child("Tab1", true, false)
	assert_not_null(second, "a Damage taken tab")
	var window: Control = screen.find_children("*", "HommWindow", true, false)[0]
	var size := window.size
	second.pressed.emit()
	await wait_process_frames(1)
	var texts := screen.find_children("*", "Label", true, false) \
			.filter(func(label: Label) -> bool: return label.is_visible_in_tree()).map(func(label: Label) -> String: return label.text)
	for text: String in ["Pikeman", "Moat", "Total", "44", "17", "Hits", "7",
			"Prevented by", "Defense", "9", "Resistance", "5", "Armorer", "3", "Healed", "Cure", "Regeneration"]:
		assert_has(texts, text)
	assert_does_not_have(texts, "Magic Arrow", "the dealt page hidden")
	assert_eq(window.size, size, "switching keeps the window's size")
	assert_true(first != null)


func test_the_last_hits_and_seconds_stand_above_the_whole_run() -> void:
	var hits := []
	for hit: Array in [[90.0, "contact/imp", 9.0], [94.9, "contact/imp", 8.0], [96.0, "shot/archer/blue", 7.0],
			[97.0, "collision", 2.0], [98.0, "contact/pikeman/red", 20.0], [99.0, "moat", 3.0], [100.0, "contact/pikeman/red", 30.0]]:
		hits.append({"seconds": hit[0], "source": hit[1], "damage": hit[2], "hit_points_left": 0.0 if hit[0] == 100.0 else 50.0})
	var log := {"seconds": 102.5, "last_hits": hits}
	var end_screen: GDScript = load("res://ui/end_screen.gd")
	assert_eq(end_screen.last_seconds(log), {"creature/archer": {"taken": 7.0, "hits": 1}, "collision": {"taken": 2.0, "hits": 0},
			"creature/pikeman": {"taken": 50.0, "hits": 2}, "moat": {"taken": 3.0, "hits": 1}}, "back from the blow that felled")
	hits.back()["hit_points_left"] = 5.0
	assert_eq(end_screen.last_seconds(log).keys(), ["creature/pikeman", "moat"], "back from the end of a run survived")
	assert_eq(end_screen.last_seconds({}), {})
	assert_eq(end_screen.hit_text("contact/pikeman/red"), "Warhost, blow")
	assert_eq(end_screen.hit_text("shot/archer"), "Shot")
	assert_eq(end_screen.hit_text("moat"), "")
	hits.back()["hit_points_left"] = 0.0
	var screen: Control = VICTORY.instantiate()
	screen.stats = {"days": 3, "level": 5, "log": log, "damage_taken": {
			"creature/pikeman": {"taken": 90.0, "blocked": 0.0, "prevented": 0.0, "hits": 9}}}
	add_child_autofree(screen)
	var table: Control = autofree(screen.taken_table())
	var texts := table.find_children("*", "Label", true, false).map(func(label: Label) -> String: return label.text) \
			.filter(func(text: String) -> bool: return not text.is_empty())
	var parts := [texts.find("Last 5 seconds"), texts.find("Last 5 hits"), texts.find("Whole run")]
	assert_true(0 < parts[0] and parts[0] < parts[1] and parts[1] < parts[2], "in that order: %s" % [parts])
	assert_eq(texts.slice(parts[0] + 1, parts[1]), ["Taken", "Hits", "Pikeman", "50", "81%", "2", "Archer", "7", "11%", "1",
			"Moat", "3", "5%", "1", "Pressing crowd", "2", "3%", "Total", "62", "4"], "most first")
	assert_eq(texts.slice(parts[1] + 1, parts[2]), ["Taken", "Pikeman", "Warhost, blow", "30", "Moat", "3", "Pikeman", "Warhost, blow",
			"20", "Archer", "Warband, shot", "7", "Imp", "Blow", "8"], "the latest first, without the pressing")


func test_the_run_log_keeps_every_hit_of_the_last_seconds() -> void:
	var log: RunLog = autofree(RunLog.new())
	var run: Run = autofree(Run.new())
	run.hero = hero
	log._run = run
	var start := GameClock.now()
	for i in 40:
		log._last_hits.append({"seconds": start - 10.0 + i * 0.25, "source": "contact/imp", "damage": 1.0, "hit_points_left": 9.0})
	log._on_hero_hurt(1.0, "contact/imp")
	assert_eq(log._last_hits.size(), 21, "those of the last 5 seconds, and this one")
	log._last_hits = log._last_hits.slice(0, 1) as Array[Dictionary]
	for i in 15:
		log._last_hits.append({"seconds": start - 60.0 + i, "source": "contact/imp", "damage": 1.0, "hit_points_left": 9.0})
	log._last_hits.pop_front()
	log._on_hero_hurt(1.0, "contact/imp")
	assert_eq(log._last_hits.size(), RunLog.LAST_HITS, "else the last twelve")
	for i in 60:
		GameClock._elapsed += 0.5
		log._on_hero_hurt(1.0, "collision/imp")
	assert_eq(log._last_hits.filter(RunLog.is_listed).size(), RunLog.LAST_LISTED, "a pressing crowd doesn't push the last five hits out")
	assert_lt(log._last_hits.size(), 20, "nor fill the log")


func test_a_causes_card_names_each_cause_most_first() -> void:
	var card: HommWindow = autofree(load("res://ui/end_screen.gd").causes_card("Prevented: Pikeman",
			{"defense": 9.0, "skill_armorer": 3.0, "spell_shield": 6.0, "map_object/sanctuary": 2.0, "artifacts": 0.1}))
	var texts := card.find_children("*", "Label", true, false).map(func(label: Label) -> String: return label.text)
	var names := texts.filter(func(text: String) -> bool: return text in ["Defense", "Armorer", "Shield", "Sanctuary"])
	assert_eq(names, ["Defense", "Shield", "Armorer", "Sanctuary"])
	assert_has(texts, "9  (45%)")
	assert_does_not_have(texts, "Artifacts", "less than one left out")


func test_without_damage_taken_there_is_no_tab() -> void:
	var screen: Control = VICTORY.instantiate()
	screen.stats = {"days": 3, "level": 5, "damage": {"spell/magic_arrow": 300.0}}
	add_child_autofree(screen)
	await wait_process_frames(2)
	assert_null(screen.find_child("Tab1", true, false))
