extends GutTest
## The Mage Guild's research (data/mage_guild.json) and what it changes in a
## level-up's offers. Sandro, of Necropolis, starts with Necromancy and Sorcery.

const HERO := preload("res://scenes/hero.tscn")
const TOWN := "necropolis"
## What a research may give.
const EFFECTS: Array[String] = ["rerolls", "banishes", "skill_slots", "full_start", "single_reroll",
		"mana_on_level_up", "favored_weight", "sure_upgrade", "day_one_scholar"]

## Their Grail buildings open Ultimate Skills, and with it Favored Skill.
const GRAIL_TOWNS: Array[String] = ["castle", "tower", "rampart"]

var hero: Hero


func before_each() -> void:
	Rng.seed_run(5)
	SaveData.reset_town(TOWN)
	hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("sandro"))
	hero.set_process(false)
	hero.spellbook.set_process(false)


func after_each() -> void:
	SaveData.reset_town(TOWN)
	for town: String in GRAIL_TOWNS:
		SaveData.reset_town(town)


func test_every_research_has_a_cost_an_effect_and_a_reachable_requirement() -> void:
	var ids: Array = MageGuild.all().map(func(entry: Dictionary) -> String: return entry["id"])
	for entry: Dictionary in MageGuild.all():
		var id: String = entry["id"]
		assert_eq(ids.count(id), 1, id + ": one of its id")
		assert_false(MageGuild.tier_cost(int(entry["tier"])).is_empty(), id + ": its tier has a cost")
		if not AssetDB.import_report().is_empty():  # the pictures come with the imported art
			assert_true(AssetDB.has_texture(entry["icon"]), id + ": its picture exists")
		assert_eq(EFFECTS.filter(func(field: String) -> bool: return entry.has(field)).size(), 1, id + ": one effect")
		if entry.has("requires"):
			var needed := MageGuild.find(entry["requires"])
			assert_false(needed.is_empty(), id + ": requires a research that exists")
			assert_true(int(needed.get("tier", 99)) <= int(entry["tier"]), id + ": requires nothing of a higher tier")


func test_every_research_has_a_scroll_on_the_guild_screen() -> void:
	var slots: Dictionary = load("res://ui/mage_guild_window.gd").SLOTS
	for tier: int in MageGuild.tiers():
		assert_true(MageGuild.of_tier(tier).size() <= slots.get(tier, []).size(),
				"tier %d has no more researches than the screen has places" % tier)


func test_every_town_can_research_everything() -> void:
	var highest: int = MageGuild.tiers().max()
	for town: Dictionary in ContentFilter.towns():
		if town.get("mage_guild_max_level") != null:
			assert_true(int(town["mage_guild_max_level"]) >= highest, "%s reaches tier %d" % [town["id"], highest])
	assert_eq(int(JsonFile.load_dict(LevelUpPool.PATH)["skill_cap"]) + _sum("skill_slots"), 8,
			"eight secondary skills with every slot researched")


func test_research_needs_the_guild_level_the_cost_and_what_it_requires() -> void:
	for resource: String in TownRules.RESOURCES:
		SaveData.add_resource(resource, -10000000)
	assert_eq(MageGuild.level(TOWN), 0)
	assert_eq(MageGuild.status(TOWN, "reroll_1"), "locked")
	SaveData.add_building(TOWN, "mage_guild", {})
	assert_eq(MageGuild.level(TOWN), 1)
	assert_eq(MageGuild.status(TOWN, "reroll_1"), "unaffordable")
	assert_false(MageGuild.research(TOWN, "reroll_1"))
	for resource: String in TownRules.RESOURCES:
		SaveData.add_resource(resource, 5000)
	assert_eq(MageGuild.status(TOWN, "reroll_1"), "available")
	assert_eq(MageGuild.locked_text(TOWN, "skill_slot_1"), "Needs Mage Guild Level 2")
	assert_true(MageGuild.research(TOWN, "reroll_1"))
	assert_eq(SaveData.resources()["gold"], 4000, "1000 Gold for a tier 1 research")
	assert_eq(SaveData.resources()["gems"], 4998)
	assert_eq(SaveData.resources()["wood"], 5000)
	assert_eq(MageGuild.status(TOWN, "reroll_1"), "researched")
	assert_false(MageGuild.research(TOWN, "reroll_1"), "bought once")
	SaveData.add_building(TOWN, "mage_guild_2", {})
	assert_eq(MageGuild.level(TOWN), 2)
	assert_eq(MageGuild.status(TOWN, "reroll_2"), "available")
	SaveData.add_building(TOWN, "mage_guild_3", {})
	assert_eq(MageGuild.locked_text(TOWN, "banish_2"), "Needs Banish first")
	assert_eq(MageGuild.total(TOWN, "rerolls"), 1.0)
	assert_eq(MageGuild.total("castle", "rerolls"), 0.0, "another Town has none of it")


func test_skill_slots_raise_the_cap() -> void:
	var cap := LevelUpPool.skill_cap(hero)
	SaveData.add_research(TOWN, "skill_slot_1", {})
	SaveData.add_research(TOWN, "skill_slot_2", {})
	assert_eq(LevelUpPool.skill_cap(hero), cap + 2)
	var rules := JsonFile.load_dict(LevelUpPool.PATH)
	rules["skill_cap"] = hero.skills.ids().size() - 1
	var new_ones := LevelUpPool.candidates(hero, rules).filter(func(offer: Dictionary) -> bool:
		return offer["kind"] == "skill" and int(offer["from"]) == 0)
	assert_false(new_ones.is_empty(), "room for one more than the cap alone gives")


func test_a_banished_skill_is_never_offered() -> void:
	var gone: String = LevelUpPool.offers(hero, 2)[0]["id"]
	for level in range(2, 80):
		for offer: Dictionary in LevelUpPool.offers(hero, level, [gone]):
			assert_ne(offer["id"], gone, "level %d" % level)


func test_a_redraw_changes_only_the_cards_asked_for() -> void:
	for level in range(2, 40):
		var shown := LevelUpPool.offers(hero, level)
		var rejected: Array = [shown[1]["id"]]
		var again := LevelUpPool.redraw(hero, level, shown, [1], 1, [], rejected)
		assert_eq(again.size(), shown.size(), "level %d" % level)
		assert_eq(again[0], shown[0], "the other card stays")
		assert_ne(again[1]["id"], shown[1]["id"], "the card is another")
		assert_ne(again[1]["id"], shown[0]["id"], "and not the one beside it")
		assert_eq(LevelUpPool.redraw(hero, level, shown, [1], 1, [], rejected), again, "the same for the same redraw")
		var both := LevelUpPool.redraw(hero, level, shown, [0, 1], 2, [], [shown[0]["id"], shown[1]["id"]])
		for offer: Dictionary in both:
			assert_false(offer["id"] in [shown[0]["id"], shown[1]["id"]], "a reroll of all brings none of them back")


func test_a_rejected_card_returns_only_when_nothing_else_is_left() -> void:
	var rules := JsonFile.load_dict(LevelUpPool.PATH)
	var everything: Array = LevelUpPool.candidates(hero, rules).filter(func(offer: Dictionary) -> bool:
		return offer["kind"] == "skill").map(func(offer: Dictionary) -> String: return offer["id"])
	var shown := LevelUpPool.offers(hero, 2)
	var again := LevelUpPool.redraw(hero, 2, shown, [1], 1, [], everything)
	assert_eq(again.size(), shown.size(), "a card comes back in its place")
	var banished: Array = everything.filter(func(id: String) -> bool: return id != shown[0]["id"])
	assert_eq(LevelUpPool.redraw(hero, 2, shown, [1], 1, banished, []), [shown[0]],
			"with every other skill banished the card is left out")


func test_a_card_turned_down_before_comes_ahead_of_the_one_turned_down_now() -> void:
	var skills: Array = LevelUpPool.candidates(hero, JsonFile.load_dict(LevelUpPool.PATH)).filter(
			func(offer: Dictionary) -> bool: return offer["kind"] == "skill")
	var ids: Array = skills.map(func(offer: Dictionary) -> String: return offer["id"])
	# Three skills left: one kept, one turned down before, one now.
	for attempt in range(1, 9):
		var again := LevelUpPool.redraw(hero, 2, [skills[0], skills[1]], [1], attempt, ids.slice(3), [ids[2], ids[1]])
		assert_eq(again[1]["id"], ids[2], "attempt %d" % attempt)


func test_no_reroll_when_only_the_same_cards_are_left() -> void:
	var skills: Array = LevelUpPool.candidates(hero, JsonFile.load_dict(LevelUpPool.PATH)).filter(
			func(offer: Dictionary) -> bool: return offer["kind"] == "skill")
	var others: Array = skills.slice(2).map(func(offer: Dictionary) -> String: return offer["id"])
	var shown := skills.slice(0, 2)
	assert_true(LevelUpPool.has_others(hero, shown), "others could come")
	assert_false(LevelUpPool.has_others(hero, shown, others), "only the two shown are left")


func test_sure_upgrade_always_offers_a_rise() -> void:
	SaveData.add_research(TOWN, "sure_upgrade", {})
	for level in range(2, 60):
		var offers := LevelUpPool.offers(hero, level)
		assert_gt(int(offers[0]["from"]), 0, "level %d: the first card is a rise" % level)
		var again := LevelUpPool.redraw(hero, level, offers, [0], 1, [], [offers[0]["id"]])
		assert_true(again.any(func(offer: Dictionary) -> bool: return int(offer["from"]) > 0),
				"level %d: still one after a reroll" % level)


func test_the_favored_skill_weighs_more() -> void:
	var rules := JsonFile.load_dict(LevelUpPool.PATH)
	var weight := func() -> float:
		for offer: Dictionary in LevelUpPool.candidates(hero, rules):
			if offer["kind"] == "skill" and offer["id"] == "wisdom":
				return offer["weight"]
		return 0.0
	var usual: float = weight.call()
	assert_gt(usual, 0.0, "a Necromancer can be offered Wisdom")
	assert_true(MageGuild.find("favored_skill").is_empty(), "no Favored Skill before Ultimate Skills")
	SaveData.add_research(TOWN, "favored_skill", {})
	assert_true(MageGuild.set_favored(TOWN, "wisdom"))
	assert_eq(MageGuild.favored(TOWN), "", "bought before then, it does nothing")
	SaveData.reset_town(TOWN)
	for town: String in GRAIL_TOWNS:
		SaveData.add_building(town, TownRules.GRAIL, {})
	assert_true(MageGuild.set_favored(TOWN, "wisdom"))
	assert_eq(MageGuild.favored(TOWN), "", "nothing is favored before the research")
	assert_eq(weight.call(), usual)
	SaveData.add_research(TOWN, "favored_skill", {})
	assert_eq(MageGuild.favored(TOWN), "wisdom")
	assert_almost_eq(weight.call(), usual * MageGuild.total(TOWN, "favored_weight"), 0.001)
	assert_false(MageGuild.set_favored(TOWN, "no_such_skill"))
	assert_true(MageGuild.class_skills("necromancer").any(func(skill: Dictionary) -> bool: return skill["id"] == "wisdom"))
	assert_false(MageGuild.class_skills("necromancer").any(func(skill: Dictionary) -> bool:
		return skill["id"] == "first_aid"), "only the class's own skills can be favored")


# A field added up over every research.
func _sum(field: String) -> int:
	var total := 0
	for entry: Dictionary in MageGuild.all():
		total += int(entry.get(field, 0))
	return total


func test_no_place_draws_a_banished_skill() -> void:
	var gone: String = LevelUpPool.skill_offers(hero, 1, "site1")[0]["id"]
	var ids := LevelUpPool.skill_offers(hero, -1, "site1", [gone]).map(
			func(offer: Dictionary) -> String: return offer["id"])
	assert_gt(ids.size(), 0)
	assert_does_not_have(ids, gone)
