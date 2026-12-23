extends GutTest
## The Towns' special buildings (data/buildings.json, TownSpecials): held back
## from the game until TownRules.use_held_back, and what each gives a run.

const HERO := preload("res://scenes/hero.tscn")
## Every held-back building, by Town.
const HELD_BACK := {
	"castle": ["stables", "brotherhood_of_the_sword"],
	"rampart": ["treasury", "mystic_pond", "fountain_of_fortune"],
	"tower": ["wall_of_knowledge", "library"],
	"inferno": ["order_of_fire", "brimstone_stormclouds"],
	"necropolis": ["necromancy_amplifier"],
	"dungeon": ["mana_vortex", "battle_scholar_academy"],
	"stronghold": ["hall_of_valhalla"],
	"fortress": ["cage_of_warlords", "glyphs_of_fear", "blood_obelisk"],
}


func before_each() -> void:
	TownRules.use_held_back = true
	for town_id: String in HELD_BACK:
		SaveData.reset_town(town_id)


func after_each() -> void:
	TownRules.use_held_back = false
	for town_id: String in HELD_BACK:
		SaveData.reset_town(town_id)


func _hero(id: String) -> Hero:
	var hero: Hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find(id))
	hero.set_process(false)
	hero.spellbook.set_process(false)
	return hero


func _build(town_id: String, ids: Array) -> void:
	for id: String in ids:
		SaveData.add_building(town_id, id, {})


func test_new_game_shows_the_primary_skills_a_run_starts_with() -> void:
	SaveData.unlock_town("stronghold")
	var data := HeroData.find("crag_hack")
	_build("stronghold", ["hall_of_valhalla"])
	DebugConsole.execute("grail_buildings 9")
	SaveData.add_ultimate_upgrade("stronghold", "knowledge", {})
	SaveData.add_artifact("stronghold", "centaurs_axe")
	SaveData.set_artifact_preset("stronghold", SaveData.chosen_artifact_preset("stronghold"), ["centaurs_axe"])
	var hero := _hero("crag_hack")
	hero.artifacts.wear(SaveData.artifact_preset("stronghold", SaveData.chosen_artifact_preset("stronghold")))
	var shown := Hero.primary_at_start(data)
	assert_eq(shown, hero.stats.primary_skills(), "as the run's Hero has them")
	for skill: String in {"attack": 0, "knowledge": 0}:
		assert_gt(int(shown[skill]), int(data["primary_skills"][skill]), skill)
	SaveData.free_hero("crag_hack")
	var lobby: Control = add_child_autofree(load("res://ui/hero_select.tscn").instantiate())
	lobby.select("crag_hack")
	var line: Label = lobby.find_child("primary_skills", true, false)
	assert_string_contains(line.text, "Attack %d " % int(shown["attack"]))
	for part: String in ["Town upgrades: +1 Knowledge", "Town buildings: ", "Artifacts worn: +2 Attack"]:
		assert_string_contains(line.tooltip_text, part)
	DebugConsole.execute("grail_buildings 0")
	SaveData.reset_progress()


func test_the_held_back_buildings_are_these_and_each_gives_something() -> void:
	for town_id: String in TownRules.town_ids():
		var ids: Array = TownRules.held_back(town_id).map(func(entry: Dictionary) -> String: return entry["id"])
		ids.sort()
		var expected: Array = HELD_BACK.get(town_id, []).duplicate()
		expected.sort()
		assert_eq(ids, expected, town_id)
		for entry: Dictionary in TownRules.held_back(town_id):
			assert_true(TownRules.SPECIAL_GIVES.any(func(field: String) -> bool: return entry.has(field)),
					"%s gives something" % entry["id"])
			assert_true(entry.has("description") and entry.has("requires"), "%s has its card's words" % entry["id"])


func test_they_are_left_out_of_the_game_until_switched_on() -> void:
	TownRules.use_held_back = false
	_build("stronghold", ["hall_of_valhalla"])
	assert_true(TownRules.building("stronghold", "hall_of_valhalla").is_empty(), "not one of the Town's buildings")
	assert_eq(TownSpecials.primary("stronghold"), {}, "gives nothing, even if the save says built")
	var slots := TownRules.hall_slots("stronghold").filter(func(slot: Dictionary) -> bool:
		return slot["id"] == "hall_of_valhalla")
	assert_false(slots[0]["used"], "its Town Hall box stays unused")
	TownRules.use_held_back = true
	assert_eq(TownSpecials.primary("stronghold"), {"attack": 1})


func test_costs_and_requirements_are_homm3s() -> void:
	assert_eq(TownRules.building("rampart", "treasury")["cost"], {"wood": 5.0, "ore": 10.0, "gold": 5000.0})
	assert_eq(TownRules.building("rampart", "treasury")["requires"], ["miners_guild"])
	assert_eq(TownRules.building("castle", "stables")["requires"], ["dwelling_4"])
	assert_eq(TownRules.building("fortress", "blood_obelisk")["requires"], ["glyphs_of_fear"])
	assert_eq(TownRules.status("fortress", "blood_obelisk"), "locked", "the Glyphs of Fear come first")
	assert_eq(TownRules.building("castle", "brotherhood_of_the_sword")["upgrades"], "tavern")


func test_primary_points_are_the_heros_own_from_the_start() -> void:
	var before := int(_hero("crag_hack").stats.primary_skills()["attack"])
	_build("stronghold", ["hall_of_valhalla"])
	assert_eq(int(_hero("crag_hack").stats.primary_skills()["attack"]), before + 1, "the Hall of Valhalla")
	_build("tower", ["wall_of_knowledge"])
	_build("inferno", ["order_of_fire"])
	_build("fortress", ["cage_of_warlords"])
	assert_eq(TownSpecials.primary("tower"), {"knowledge": 1})
	assert_eq(TownSpecials.primary("inferno"), {"spell_power": 1})
	assert_eq(TownSpecials.primary("fortress"), {"defense": 1})
	assert_eq(TownSpecials.primary("castle"), {}, "another Town's buildings give nothing")


func test_the_necromancy_amplifier_adds_ten_percent_with_the_skill() -> void:
	var hero := _hero("sandro")
	var before := hero.stats.get_stat("raise_percent")
	_build("necropolis", ["necromancy_amplifier"])
	TownSpecials.apply_start(hero)
	assert_almost_eq(hero.stats.get_stat("raise_percent"), before + 0.1, 0.0001)
	TownSpecials.apply_start(hero)
	assert_almost_eq(hero.stats.get_stat("raise_percent"), before + 0.1, 0.0001, "never twice")


func test_siege_stats_go_on_and_come_off() -> void:
	var hero := _hero("bron")
	_build("fortress", ["glyphs_of_fear", "blood_obelisk"])
	var attack := hero.stats.get_stat("attack")
	var defense := hero.stats.get_stat("defense")
	assert_true(TownSpecials.set_besieging(hero, true, false))
	assert_eq(hero.stats.get_stat("attack"), attack + 2.0, "the Blood Obelisk")
	assert_eq(hero.stats.get_stat("defense"), defense + 2.0, "the Glyphs of Fear")
	assert_false(TownSpecials.set_besieging(hero, true, true), "nothing changes while it stays on")
	assert_eq(hero.stats.get_stat("attack"), attack + 2.0)
	TownSpecials.set_besieging(hero, false, true)
	assert_eq(hero.stats.get_stat("attack"), attack)
	assert_eq(hero.stats.get_stat("defense"), defense)
	for pair: Array in [["castle", "brotherhood_of_the_sword", "morale"], ["rampart", "fountain_of_fortune", "luck"],
			["inferno", "brimstone_stormclouds", "spell_power"]]:
		_build(pair[0], [pair[1]])
		assert_eq(TownSpecials.effects(pair[0], "siege_effects"), [{"stat": pair[2], "kind": "flat", "value": 2.0}], pair[1])


func test_a_building_built_over_still_gives_its_own() -> void:
	_build("rampart", ["mystic_pond", "fountain_of_fortune"])
	var income := TownSpecials.week_income("rampart", func(_key: String) -> float: return 0.0, 0)
	assert_eq(income, {"mercury": 1}, "the Mystic Pond under the Fountain of Fortune")
	assert_eq(TownSpecials.effects("rampart", "siege_effects").size(), 1)


func test_the_mystic_pond_gives_one_to_four_of_a_rare_resource() -> void:
	_build("rampart", ["mystic_pond"])
	assert_eq(TownSpecials.week_income("rampart", func(_key: String) -> float: return 0.999999, 0), {"gems": 4})
	assert_eq(TownSpecials.week_income("rampart", func(key: String) -> float:
		return 0.5 if key.ends_with("resource") else 0.3, 0), {"crystal": 2})
	assert_eq(TownSpecials.week_income("castle", func(_key: String) -> float: return 0.5, 1000), {}, "only Rampart's")


func test_the_treasury_pays_a_tenth_of_the_runs_gold() -> void:
	_build("rampart", ["treasury"])
	var roll := func(_key: String) -> float: return 0.0
	assert_eq(TownSpecials.week_income("rampart", roll, 257), {"gold": 25})
	assert_eq(TownSpecials.week_income("rampart", roll, 5), {}, "nothing from too little")


func test_the_mana_vortex_fills_mana_each_week() -> void:
	assert_false(TownSpecials.fills_mana("dungeon", 2), "not before it is built")
	_build("dungeon", ["mana_vortex"])
	assert_true(TownSpecials.fills_mana("dungeon", 2))
	assert_true(TownSpecials.fills_mana("dungeon", 3))
	assert_false(TownSpecials.fills_mana("tower", 2))


func test_the_library_and_the_academy_count() -> void:
	_build("tower", ["library"])
	_build("dungeon", ["battle_scholar_academy"])
	assert_eq(TownSpecials.total("tower", "spell_choices"), 1.0)
	assert_eq(TownSpecials.total("dungeon", "start_experience"), 1000.0)
	assert_eq(TownSpecials.total("castle", "spell_choices"), 0.0)


func test_the_stables_start_the_map_stables_boost_for_a_week() -> void:
	assert_eq(TownSpecials.start_boosts("castle"), [] as Array[Dictionary])
	_build("castle", ["stables"])
	var boosts := TownSpecials.start_boosts("castle")
	assert_eq(boosts.size(), 1)
	var place := MapObjectManager.find("stables")
	assert_eq(boosts[0]["source"], "map_object/stables", "the place's own boost: a visit starts it again")
	assert_eq(boosts[0]["stat"], "move_speed")
	assert_eq(boosts[0]["percent"], float(place["effect"]["percent"]))
	assert_almost_eq(float(boosts[0]["seconds"]), 7.0 * Calendar.day_seconds(), 0.001)
	assert_string_contains(boosts[0]["text"], "7 Days")


func test_their_cards_say_what_they_give() -> void:
	assert_string_contains(" ".join(InfoCards.building_notes("stronghold", "hall_of_valhalla")), "+1 Attack")
	assert_string_contains(" ".join(InfoCards.building_notes("fortress", "blood_obelisk")), "+2 Attack")
