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
