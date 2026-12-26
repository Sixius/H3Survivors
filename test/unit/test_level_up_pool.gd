extends GutTest
## What a level-up may offer. Sandro starts with Slow, Sorcery and Necromancy.

const HERO := preload("res://scenes/hero.tscn")

var hero: Hero
var rules: Dictionary


func before_each() -> void:
	Rng.seed_run(5)
	hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("sandro"))
	hero.set_process(false)
	hero.spellbook.set_process(false)
	rules = JsonFile.load_dict(LevelUpPool.PATH)
	rules["spell_cap"] = 20
	rules["skill_cap"] = 20
	Settings.level_up_spells = true


func after_each() -> void:
	Settings.level_up_spells = false
	Settings.town_spell_bans = true


func test_spells_above_the_wisdom_gate_are_not_offered() -> void:
	assert_does_not_have(_ids("spell"), "fireball")
	assert_does_not_have(_ids("spell"), "fire_shield")
	hero.skills.acquire("wisdom")
	assert_has(_ids("spell"), "fireball")
	assert_does_not_have(_ids("spell"), "fire_shield")
	hero.skills.level_up("wisdom")
	assert_has(_ids("spell"), "fire_shield")


func test_disabled_spells_and_unbuilt_skills_are_never_offered() -> void:
	var enabled := SpellData.all().filter(func(s: Dictionary) -> bool: return s["status"] == "enabled")
	var ids := enabled.map(func(s: Dictionary) -> String: return s["id"])
	for id: String in _ids("spell"):
		assert_has(ids, id)
	for id: String in _ids("skill"):
		assert_eq(SkillManager.find(id)["status"], "enabled", id)


func test_a_skill_the_class_never_gets_is_not_offered() -> void:
	# Necromancers have no weight for First Aid.
	assert_does_not_have(_ids("skill"), "first_aid")


func test_a_maxed_spell_or_skill_is_left_out() -> void:
	assert_has(_ids("spell"), "slow")
	assert_has(_ids("skill"), "sorcery")
	while hero.spellbook.level_up("slow"):
		pass
	while hero.skills.level_up("sorcery"):
		pass
	assert_does_not_have(_ids("spell"), "slow")
	assert_does_not_have(_ids("skill"), "sorcery")


func test_at_the_caps_only_owned_things_are_offered() -> void:
	rules["spell_cap"] = hero.spellbook.ids().size()
	rules["skill_cap"] = hero.skills.ids().size()
	assert_eq(_ids("spell"), ["slow"])
	assert_eq(_ids("skill"), ["sorcery", "necromancy"])


func test_spells_an_artifact_casts_take_no_room() -> void:
	hero.artifacts.setup(hero.stats)
	assert_true(hero.artifacts.equip("ironfist_of_the_ogre"))
	hero.spellbook._keep_artifact_spells()
	assert_eq(hero.spellbook.ids().size(), 5, "Slow and the Ironfist's four")
	assert_eq(hero.spellbook.learned_count(), 1)
	rules["spell_cap"] = 2
	assert_has(_ids("spell"), "magic_arrow", "room for one more")
	hero.spellbook.acquire("magic_arrow")
	assert_eq(_ids("spell").filter(func(id: String) -> bool: return not id in hero.spellbook.ids()), [], "full")
	hero.artifacts.take_off("ironfist_of_the_ogre")
	hero.spellbook._keep_artifact_spells()
	assert_eq(hero.spellbook.learned_count(), 2, "they leave with it")


func test_a_known_spell_an_artifact_casts_too_keeps_its_place() -> void:
	hero.spellbook.acquire("haste")
	hero.artifacts.setup(hero.stats)
	hero.artifacts.equip("ironfist_of_the_ogre")
	hero.spellbook._keep_artifact_spells()
	assert_eq(hero.spellbook.learned_count(), 2, "Slow and Haste")


func test_a_known_spell_is_at_the_artifacts_level_while_it_is_worn() -> void:
	hero.spellbook.acquire("haste")
	hero.spellbook.acquire("bloodlust")
	hero.spellbook.get_spell("bloodlust").level = 4
	hero.artifacts.setup(hero.stats)
	hero.artifacts.equip("ironfist_of_the_ogre")
	hero.spellbook._keep_artifact_spells()
	assert_eq(hero.spellbook.get_spell("haste").level, 3, "Expert, as the card says")
	assert_eq(hero.spellbook.get_spell("bloodlust").level, 4, "Ultimate stays Ultimate")
	hero.artifacts.take_off("ironfist_of_the_ogre")
	hero.spellbook._keep_artifact_spells()
	assert_eq(hero.spellbook.get_spell("haste").level, 1, "its own level again")
	assert_eq(hero.spellbook.get_spell("bloodlust").level, 4)
	assert_null(hero.spellbook.get_spell("counterstrike"), "those not known leave")
	assert_eq(hero.spellbook.learned_count(), 3)


func test_offers_are_never_repeated_within_a_level() -> void:
	var choices := LevelUpPool.choice_count()
	for level in range(2, 200):
		var offered := LevelUpPool.offers(hero, level).map(
				func(o: Dictionary) -> String: return "%s/%s" % [o["kind"], o["id"]])
		# Sandro's Slow can always rise here, so the spell card is always there.
		assert_eq(offered.size(), choices)
		var unique := {}
		for key: String in offered:
			unique[key] = true
		assert_eq(unique.size(), offered.size(), "level %d: %s" % [level, offered])


func test_a_level_up_offers_skills_then_a_rise_of_a_known_spell() -> void:
	var skills := int(JsonFile.load_dict(LevelUpPool.PATH)["skill_choices"])
	hero.skills.acquire("wisdom")
	for level in range(2, 40):
		var offers := LevelUpPool.offers(hero, level)
		for i in skills:
			assert_eq(offers[i]["kind"], "skill", "level %d" % level)
		for offer: Dictionary in offers.slice(skills):
			if offer["kind"] == "spell":
				assert_true(offer["id"] in hero.spellbook.ids() and int(offer["from"]) > 0,
						"level %d offers a new spell: %s" % [level, offer["id"]])


func test_the_same_seed_and_level_give_the_same_offers() -> void:
	var first := LevelUpPool.offers(hero, 4)
	Rng.randf()
	assert_eq(LevelUpPool.offers(hero, 4), first)


func test_nothing_is_offered_when_all_is_maxed() -> void:
	var experience: ExperienceManager = autofree(ExperienceManager.new())
	experience._rules = JsonFile.load_dict(LevelUpPool.PATH)
	# Take everything on offer.
	for i in 200:
		var pool := LevelUpPool.candidates(hero, JsonFile.load_dict(LevelUpPool.PATH))
		if pool.is_empty():
			break
		LevelUpPool.apply(pool[0], hero, experience)
	assert_eq(LevelUpPool.offers(hero, 50), [], "no Rest, Study or Meditate cards fill the gaps")


func test_no_spell_card_while_the_option_is_off() -> void:
	Settings.level_up_spells = false
	var skills := int(JsonFile.load_dict(LevelUpPool.PATH)["skill_choices"])
	assert_eq(LevelUpPool.choice_count(), skills)
	for level in range(2, 40):
		var offers := LevelUpPool.offers(hero, level)
		assert_eq(offers.size(), skills, "level %d" % level)
		assert_false(offers.any(func(o: Dictionary) -> bool: return o["kind"] == "spell"), "level %d" % level)


func test_no_third_card_when_no_known_spell_can_rise() -> void:
	while hero.spellbook.level_up("slow"):
		pass
	var skills := int(JsonFile.load_dict(LevelUpPool.PATH)["skill_choices"])
	for level in range(2, 40):
		assert_eq(LevelUpPool.offers(hero, level).size(), skills, "level %d" % level)


# The ids of the Hero's level-up candidates of one kind.
func _ids(kind: String) -> Array:
	return LevelUpPool.candidates(hero, rules).filter(
			func(o: Dictionary) -> bool: return o["kind"] == kind).map(
			func(o: Dictionary) -> String: return o["id"])


# Sandro is of Necropolis, whose Mage Guild never holds Bless (towns.json).
func test_town_spell_bans_keep_a_banned_spell_out_only_when_on() -> void:
	Settings.town_spell_bans = true
	assert_does_not_have(_ids("spell"), "bless", "Necropolis bans Bless")
	Settings.town_spell_bans = false
	assert_has(_ids("spell"), "bless", "with the bans off it can be offered")
	var bless: Array = LevelUpPool.candidates(hero, rules).filter(
			func(o: Dictionary) -> bool: return o["id"] == "bless")
	assert_eq(float(bless[0]["weight"]), float(rules["banned_spell_weight"]))


# Stronghold's Mage Guild stops at level 3, so every higher spell's chance is 0.
func test_spells_above_the_towns_guild_are_offered_with_the_bans_on_or_off() -> void:
	hero.town = "stronghold"
	hero.skills.acquire("wisdom")
	hero.skills.level_up("wisdom")
	var ids := func() -> Array:
		return LevelUpPool.spell_offers(hero, 4, 99, "test").map(func(o: Dictionary) -> String: return o["id"])
	for bans: bool in [true, false]:
		Settings.town_spell_bans = bans
		assert_has(ids.call(), "chain_lightning")
		assert_does_not_have(ids.call(), "armageddon", "held back from runs")


# Town Portal stands third at a shrine, under either of its names, in every Town.
func test_town_portal_is_always_the_third_spell_of_a_shrine() -> void:
	var difficulty := Settings.difficulty
	Settings.difficulty = "impossible"
	hero.skills.acquire("wisdom")
	hero.skills.level_up("wisdom")
	for town: String in ["necropolis", "stronghold"]:
		hero.town = town
		for number in 10:
			# Three choices, and four with the Library.
			for count: int in [3, 4]:
				var ids := LevelUpPool.spell_offers(hero, 4, count, "site%d" % number).map(
						func(o: Dictionary) -> String: return o["id"])
				assert_eq(ids.size(), count)
				assert_eq(ids.find("town_portal"), 2, "%s, shrine %d: %s" % [town, number, ids])
	assert_eq(LevelUpPool.spell_offers(hero, 4, 1, "test")[0]["id"], "town_portal", "the only choice of a single one")
	Settings.difficulty = difficulty
