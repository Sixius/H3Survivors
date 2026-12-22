extends GutTest
## The real data passes, and a broken copy of it says what is wrong where.

## Per folder, so parallel sessions in worktrees don't share it.
var _copy := "user://unit_test/%s/data" % ProjectSettings.globalize_path("res://").md5_text().left(8)


func before_each() -> void:
	DirAccess.make_dir_recursive_absolute(_copy)
	for file in DirAccess.get_files_at(DataValidator.DATA_DIR):
		if file.get_extension() == "json":
			DirAccess.copy_absolute(DataValidator.DATA_DIR.path_join(file), _copy.path_join(file))


func after_each() -> void:
	for file in DirAccess.get_files_at(_copy):
		DirAccess.remove_absolute(_copy.path_join(file))
	DirAccess.remove_absolute(_copy)


func test_the_real_data_passes() -> void:
	assert_eq(Array(_errors(DataValidator.DATA_DIR)), [])


func test_a_broken_reference_names_the_file_and_field() -> void:
	_break("heroes", func(data: Dictionary) -> void: data["heroes"][0]["starting_spell"] = "nonsense")
	_expect("heroes.json: heroes[0].starting_spell: no spell with id 'nonsense'")


func test_a_gold_number_must_be_a_listed_reward_or_not_one() -> void:
	_break("artifacts", func(data: Dictionary) -> void: data["artifacts"][0]["income_per_week"] = {"gold": 500})
	_expect("artifacts.json: artifacts.*.income_per_week.gold: a gold number not in balance.json gold_rewards")


func test_a_listed_gold_reward_must_exist() -> void:
	_break("balance", func(data: Dictionary) -> void:
		data["gold_rewards"]["fields"].append({"file": "tavern.json", "path": "nothing.gold"}))
	_expect("no gold number at nothing.gold in tavern.json")


func test_an_unused_hero_is_left_out_of_the_game() -> void:
	var ids := HeroData.all().map(func(hero: Dictionary) -> String: return hero["id"])
	assert_does_not_have(ids, "aeris")
	assert_eq(HeroData.find("aeris").get("status"), "unused", "still there to look up")


func test_a_hero_switched_on_needs_what_is_built() -> void:
	_break("heroes", func(data: Dictionary) -> void:
		for hero: Dictionary in data["heroes"]:
			if hero["id"] in ["sanya", "aeris"]:
				hero["status"] = "enabled")
	_expect("starting_spell: 'dispel' is not enabled")
	_expect("starting_spell: 'protection_from_air' is not enabled")


func test_a_hero_with_no_starting_spell_is_not_warned_about() -> void:
	var validator := DataValidator.new()
	validator.validate_all()
	assert_eq(Array(validator.warnings).filter(
			func(warning: String) -> bool: return "starting_spell" in warning), [])


func test_the_real_data_meta_has_only_the_known_keys() -> void:
	assert_eq(_meta_warnings(DataValidator.DATA_DIR), [])


func test_a_task_named_meta_key_is_warned_about() -> void:
	_break("balance", func(data: Dictionary) -> void: data["_meta"]["bugfix_9"] = "was 3")
	assert_eq(_meta_warnings(_copy).size(), 1)
	assert_string_contains(_meta_warnings(_copy)[0], "balance.json: _meta.bugfix_9")


func test_a_supplied_file_keeps_its_own_meta() -> void:
	_break("heroes", func(data: Dictionary) -> void: data["_meta"]["anything"] = "anything")
	assert_eq(_meta_warnings(_copy), [])


func test_an_id_used_twice_is_reported() -> void:
	_break("creatures_h3", func(data: Dictionary) -> void:
		data["creatures"].append(data["creatures"][0].duplicate()))
	_expect("is used twice")


func test_a_creature_must_match_its_towns_roster() -> void:
	_break("creatures_h3", func(data: Dictionary) -> void: data["creatures"][0]["level"] = 2.0)
	_expect("is not the base level 2 creature of castle")


func test_an_unregistered_spell_behavior_is_reported() -> void:
	_break("spells", func(data: Dictionary) -> void: data["spells"][0]["behavior"] = "nonsense")
	_expect("'nonsense' is not registered")


func test_an_enabled_spell_needs_what_its_behavior_reads() -> void:
	_break("spells", func(data: Dictionary) -> void:
		data["spells"][0]["base"].erase("speed")
		data["spells"][0].erase("description"))
	_expect("spells[0].base.speed: the 'projectile' behavior needs it")
	_expect("spells[0].description: an enabled spell needs it")


func test_a_misspelled_value_at_any_level_is_reported() -> void:
	_break("spells", func(data: Dictionary) -> void: data["spells"][0]["levels"]["expert"]["damge"] = 1.0)
	_expect("levels.expert.damge: unknown field")


func test_a_creature_cant_be_played_without_its_stats() -> void:
	_break("creatures_h3", func(data: Dictionary) -> void: data["creatures"][0]["hp"] = null)
	_expect("creatures[0].hp: can't be played without it")


func test_scenery_that_comes_with_a_building_needs_that_building() -> void:
	_break("buildings", func(data: Dictionary) -> void: data["towns"][0]["decorations"][1]["with"] = "lighthouse")
	_expect("buildings.json: towns[0].decorations[1].with: no building with id 'lighthouse'")


func test_a_town_marked_unlockable_needs_a_hero() -> void:
	_break("town_unlocks", func(data: Dictionary) -> void:
		data["towns"]["conflux"] = {"unlockable": true, "siegable": false})
	_break("heroes", func(data: Dictionary) -> void:
		for hero: Dictionary in data["heroes"]:
			if hero["town"] == "conflux":
				hero["status"] = "unused")
	_expect("town_unlocks.json: towns.conflux.unlockable: no Hero of conflux has status enabled")


func test_a_town_marked_siegable_needs_a_castle_and_the_unlockable_mark() -> void:
	_break("siege", func(data: Dictionary) -> void: data["towns"].erase("necropolis"))
	_break("town_unlocks", func(data: Dictionary) -> void: data["towns"]["tower"]["unlockable"] = false)
	_expect("towns.necropolis.siegable: siege.json has no castle for necropolis")
	_expect("towns.tower.siegable: taking it would unlock a Town New Game doesn't offer")


func test_a_town_left_unmarked_is_fine_whatever_is_ready() -> void:
	_break("town_unlocks", func(data: Dictionary) -> void: data["towns"].erase("tower"))
	assert_eq(Array(_errors(_copy)), [])


func test_a_misspelled_key_in_a_towns_castle_is_reported() -> void:
	_break("siege", func(data: Dictionary) -> void:
		data["towns"]["tower"]["gate"] = [[1, 2]]
		data["towns"]["tower"]["mines"]["counts"] = 3
		data["towns"]["necropolis"]["ground"] = "grass")
	_expect("siege.json: towns.tower.gate: unknown field")
	_expect("siege.json: towns.tower.mines.counts: unknown field")
	_expect("siege.json: towns.necropolis.ground: must be")


func test_a_number_that_must_be_above_its_least_is_checked() -> void:
	_break("siege", func(data: Dictionary) -> void: data["towns"]["tower"]["mines"]["scale"] = 0)
	_expect("siege.json: towns.tower.mines.scale: must be above 0")


func test_a_wish_for_a_place_not_in_the_folder_is_reported() -> void:
	_break("map_objects", func(data: Dictionary) -> void:
		for place: Dictionary in data["objects"]:
			if place["id"] in ["university", "shrine_of_magic_gesture"]:
				place["id"] += "_gone")
	_expect("effect.wishes: no place with id 'university'")
	_expect("effect.wishes: no place with id 'shrine_of_magic_gesture'")


func test_a_town_whose_classes_are_not_known_passes() -> void:
	_break("towns", func(data: Dictionary) -> void: data["towns"][0]["hero_classes"] = null)
	var validator := DataValidator.new()
	validator.validate_all(_copy)
	assert_eq(Array(validator.errors).filter(func(error: String) -> bool: return "hero_classes" in error), [])


func test_ultimate_unlocks_are_unique_in_order_and_within_reach() -> void:
	_break("ultimate", func(data: Dictionary) -> void:
		data["unlocks"][1]["id"] = data["unlocks"][0]["id"]
		data["unlocks"][2]["grails"] = 1
		data["unlocks"][-1]["grails"] = 10)
	_expect("ultimate.json: unlocks[1].id: 'note' is used twice")
	_expect("ultimate.json: unlocks[2].grails: comes after an unlock that needs more")
	_expect("ultimate.json: unlocks[%d].grails: only 9 Towns have a Grail building"
			% ((JsonFile.load_field(Ultimate.PATH, "unlocks") as Array).size() - 1))


# Changes one data file of the copy (change gets its parsed JSON).
func _break(file: String, change: Callable) -> void:
	var path := _copy.path_join(file + ".json")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	change.call(data)
	var out := FileAccess.open(path, FileAccess.WRITE)
	out.store_string(JSON.stringify(data))
	out.close()


# The validator names that error for the copy.
func _expect(text: String) -> void:
	assert_string_contains("\n".join(_errors(_copy)), text)


# The validator's warnings about _meta blocks.
func _meta_warnings(data_dir: String) -> Array:
	var validator := DataValidator.new()
	validator.validate_all(data_dir)
	return Array(validator.warnings).filter(func(warning: String) -> bool: return "_meta." in warning)


# Everything the validator finds wrong in a data folder.
func _errors(data_dir: String) -> PackedStringArray:
	var validator := DataValidator.new()
	validator.validate_all(data_dir)
	return validator.errors
