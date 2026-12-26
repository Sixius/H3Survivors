extends GutTest
## Ultimate Heroes: from the 6th Grail building, a Secondary Hero of the other
## kind from the same Town brings their primary skills, starting skills, spells
## and specialty into the run.

const HERO := preload("res://scenes/hero.tscn")


func before_each() -> void:
	SaveData.reset_progress()
	SaveData.unlock_town("castle")
	for id: String in ["orrin", "rion", "lord_haart", "cuthbert", "christian", "valeska"]:
		SaveData.free_hero(id)


func after_all() -> void:
	SaveData.reset_progress()


func test_it_is_hidden_until_the_sixth_grail_building() -> void:
	DebugConsole.execute("grail_buildings 5")
	assert_false(SecondaryHero.is_open())
	SaveData.set_secondary_hero("orrin", "rion")
	assert_eq(SecondaryHero.chosen("orrin"), {}, "no Secondary Hero joins while it is locked")
	DebugConsole.execute("grail_buildings 6")
	assert_true(SecondaryHero.is_open())
	assert_eq(SecondaryHero.chosen("orrin").get("id"), "rion")


func test_only_unlocked_heroes_of_the_other_kind_from_the_same_town_may_join() -> void:
	assert_eq(SecondaryHero.kind_of(HeroData.find("orrin")), "might")
	assert_eq(SecondaryHero.kind_of(HeroData.find("rion")), "magic")
	var ids: Array = SecondaryHero.choices(HeroData.find("orrin")).map(func(hero: Dictionary) -> String: return hero["id"])
	assert_true("rion" in ids)
	assert_true("cuthbert" in ids)
	assert_false("valeska" in ids, "never the same class")
	assert_false("adela" in ids, "still in a Prison")
	assert_false("orrin" in ids)
	var back: Array = SecondaryHero.choices(HeroData.find("rion")).map(func(hero: Dictionary) -> String: return hero["id"])
	assert_true("orrin" in back and not "cuthbert" in back)


func test_a_secondary_hero_who_may_not_join_is_not_chosen() -> void:
	DebugConsole.execute("grail_buildings 6")
	SaveData.set_secondary_hero("orrin", "valeska")
	assert_eq(SecondaryHero.chosen("orrin"), {})


func test_both_heroes_add_up_and_a_shared_skill_rises() -> void:
	var both := SecondaryHero.combined(HeroData.find("lord_haart"), HeroData.find("cuthbert"))
	assert_eq(both["primary_skills"], {"attack": 3, "defense": 2, "spell_power": 3, "knowledge": 3})
	var levels := {}
	for entry: Dictionary in both["starting_skills"]:
		levels[entry["id"]] = entry["level"]
	assert_eq(levels, {"leadership": 1, "estates": 2, "wisdom": 1}, "Estates from both: Advanced")
	assert_eq(both["spells"], ["weakness"])
	assert_eq(both["specialties"].size(), 2)


func test_a_shared_skill_at_expert_rises_only_with_ultimate_skills() -> void:
	var expert := {"primary_skills": {}, "starting_skills": [{"id": "estates", "level": 3}]}
	var basic := {"primary_skills": {}, "starting_skills": [{"id": "estates", "level": 1}]}
	DebugConsole.execute("grail_buildings 2")
	assert_eq(SecondaryHero.combined(expert, basic)["starting_skills"], [{"id": "estates", "level": 3}])
	DebugConsole.execute("grail_buildings 6")
	assert_eq(SecondaryHero.combined(expert, basic)["starting_skills"], [{"id": "estates", "level": 4}],
			"Ultimate once Ultimate Skills is unlocked")


func test_a_war_machine_specialty_brings_its_skill() -> void:
	var skills: Array = SecondaryHero.combined(HeroData.find("torosar"), {})["starting_skills"]
	assert_true(skills.has({"id": "artillery", "level": 1}), "New Game names it too")
	skills = SecondaryHero.combined(HeroData.find("christian"), {})["starting_skills"]
	assert_eq(skills.filter(func(entry: Dictionary) -> bool: return entry["id"] == "artillery").size(), 1)


func test_the_run_gets_both_specialties_spells_and_skills() -> void:
	var hero: Hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("christian"), HeroData.find("cuthbert"))
	hero.set_process(false)
	hero.spellbook.set_process(false)
	assert_eq(hero.secondary_id, "cuthbert")
	assert_eq(int(hero.stats.primary_skills()["spell_power"]), 3)
	assert_true(hero.spellbook.ids().has("weakness"))
	assert_eq(hero.skills.level("estates"), 1)
	assert_eq(hero.skills.level("artillery"), 1)
	assert_true("ballista" in hero.skills.specialty_war_machines())
	assert_gt(hero.skills.spell_mult("weakness", 1), 1.0, "Cuthbert's Weakness counts")
	assert_eq(hero.skills.specialty_war_machine(), "ballista", "the Hero's own specialty stays theirs")


func test_new_game_shows_both_heroes_together() -> void:
	DebugConsole.execute("grail_buildings 6")
	var lobby: Control = add_child_autofree(load("res://ui/hero_select.tscn").instantiate())
	lobby.select("orrin")
	var alone: int = lobby.start_spots.size()
	lobby.choose_secondary("rion")
	var both := SecondaryHero.combined(HeroData.find("orrin"), HeroData.find("rion"))
	assert_eq(lobby.start_spots.size(), both["spells"].size() + both["starting_skills"].size(),
			"Starts with lists both Heroes' spells and skills")
	assert_gt(lobby.start_spots.size(), alone)
	assert_string_contains(lobby.specialty_spot.hint, "First Aid", "both specialties are named")
	var line := "Attack %d" % int(both["primary_skills"]["attack"])
	assert_true(lobby.find_children("*", "Label", true, false).any(func(label: Label) -> bool:
		return label.text.begins_with(line)), "the primary skills are added up")
	lobby.choose_secondary("")
	assert_eq(lobby.start_spots.size(), alone, "with none, the Hero's own again")


func test_two_specialties_in_the_same_skill_add_up() -> void:
	var hero: Hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("lord_haart"))
	hero.set_process(false)
	hero.spellbook.set_process(false)
	var alone := hero.skills._skill_mult("estates")
	hero.skills.set_secondary_specialty({"skill": "estates", "per_level": 0.05})
	assert_almost_eq(hero.skills._skill_mult("estates") - 1.0, (alone - 1.0) * 2.0, 0.0001)


func test_the_choice_is_kept_for_each_hero() -> void:
	SaveData.set_secondary_hero("orrin", "rion")
	SaveData.set_secondary_hero("lord_haart", "cuthbert")
	SaveData.set_secondary_hero_joins(true)
	SaveData.load_save()
	assert_eq(SaveData.secondary_hero("orrin"), "rion")
	assert_eq(SaveData.secondary_hero("lord_haart"), "cuthbert")
	assert_true(SaveData.secondary_hero_joins())
	SaveData.set_secondary_hero("orrin", "")
	assert_eq(SaveData.secondary_hero("orrin"), "")


func test_a_restart_or_random_hero_gives_the_next_run_its_secondary_hero() -> void:
	DebugConsole.execute("grail_buildings 6")
	SaveData.set_secondary_hero("orrin", "rion")
	SecondaryHero.next_run = "cuthbert"
	assert_eq(SecondaryHero.for_run("orrin").get("id"), "cuthbert")
	assert_eq(SecondaryHero.for_run("orrin").get("id"), "rion", "taken once, then the chosen one again")
	SecondaryHero.next_run = ""
	assert_eq(SecondaryHero.for_run("orrin"), {}, "none")
	SecondaryHero.next_run = "valeska"
	assert_eq(SecondaryHero.for_run("orrin"), {}, "never one who may not join")
	assert_true(SecondaryHero.draw("orrin") in ["rion", "cuthbert"])


func test_random_follows_whether_the_last_run_had_a_secondary_hero() -> void:
	assert_false(SecondaryHero.last_run_had_one())
	SaveData.add_recent_run({"hero": "orrin", "secondary_hero": "rion"})
	assert_true(SecondaryHero.last_run_had_one())
	SaveData.add_recent_run({"hero": "orrin", "secondary_hero": ""})
	assert_false(SecondaryHero.last_run_had_one())
