extends GutTest
## A save written as version 12 came from one of two kinds (the Mage Guilds'
## research, or the last siege's Town and the notices seen): carrying it over to
## version 13 adds what it lacks and keeps what it holds.


# A save of that version with more fields, as JSON reads it (numbers as floats).
func _save(version: int, more: Dictionary) -> Dictionary:
	var data := {"version": float(version), "difficulties_won": []}
	data.merge(more, true)
	return data


func test_a_version_11_save_gains_research_and_notices() -> void:
	var result: Dictionary = SaveData._migrate(_save(11, {"difficulties_won": ["impossible"]}))
	assert_eq(int(result["version"]), SaveData.VERSION)
	assert_eq(result["research"], {})
	assert_eq(result["favored_skills"], {})
	assert_eq(result["last_siege_town"], "")
	assert_eq(result["notices_seen"], ["impossible_plus"], "Impossible+ was unlocked already, so its notice counts as seen")


func test_a_version_12_save_with_research_keeps_it() -> void:
	var result: Dictionary = SaveData._migrate(_save(12, {
			"research": {"castle": ["full_start"]}, "favored_skills": {"castle": "archery"}}))
	assert_eq(int(result["version"]), SaveData.VERSION)
	assert_eq(result["research"], {"castle": ["full_start"]})
	assert_eq(result["favored_skills"], {"castle": "archery"})
	assert_eq(result["last_siege_town"], "")
	assert_eq(result["notices_seen"], [])


func test_a_version_12_save_with_notices_keeps_them() -> void:
	var result: Dictionary = SaveData._migrate(_save(12, {
			"last_siege_town": "tower", "notices_seen": ["impossible_plus"]}))
	assert_eq(int(result["version"]), SaveData.VERSION)
	assert_eq(result["last_siege_town"], "tower")
	assert_eq(result["notices_seen"], ["impossible_plus"])
	assert_eq(result["research"], {})
	assert_eq(result["favored_skills"], {})


# A save from before Ultimate (version 13) has every Grail building unbuilt, so
# its player goes through Ultimate's unlocks from the start, and is to be told.
func test_a_version_13_save_loses_its_grail_buildings() -> void:
	var result: Dictionary = SaveData._migrate(_save(13, {
			"towns": {"castle": ["tavern", "grail"], "tower": ["grail"], "rampart": ["tavern"]},
			"grails": ["rampart"]}))
	assert_eq(int(result["version"]), SaveData.VERSION)
	assert_eq(result["towns"], {"castle": ["tavern"], "tower": [], "rampart": ["tavern"]})
	assert_eq(result["grails"], ["rampart"], "a Grail held and not yet built stays")
	assert_true(result["grails_crumbled"])


func test_a_version_14_save_gains_the_last_town_and_the_scroll_town() -> void:
	var result: Dictionary = SaveData._migrate(_save(14, {"towns": {"castle": ["grail"]}}))
	assert_eq(int(result["version"]), SaveData.VERSION)
	assert_eq(result["last_town"], "")
	assert_eq(result["grail_scroll_town"], "")
	assert_eq(result["towns"], {"castle": ["grail"]}, "its Grail buildings stay")


func test_a_version_15_save_has_never_taken_the_ultimate_prestige() -> void:
	var result: Dictionary = SaveData._migrate(_save(15, {"towns": {"castle": ["grail"]}}))
	assert_eq(int(result["version"]), SaveData.VERSION)
	assert_eq(int(result["prestige"]), 0)
	assert_eq(result["towns"], {"castle": ["grail"]})


func test_a_version_16_save_has_seen_its_artifacts() -> void:
	var result: Dictionary = SaveData._migrate(_save(16, {"artifacts": {"castle": {"centaurs_axe": 2.0}}}))
	assert_eq(int(result["version"]), SaveData.VERSION)
	assert_eq(result["artifacts_seen"], {"castle": ["centaurs_axe"]})


func test_a_version_13_save_without_grail_buildings_has_nothing_to_tell() -> void:
	var result: Dictionary = SaveData._migrate(_save(13, {"towns": {"castle": ["tavern"]}}))
	assert_eq(int(result["version"]), SaveData.VERSION)
	assert_eq(result["towns"], {"castle": ["tavern"]})
	assert_false(result["grails_crumbled"])


func test_a_version_17_save_has_no_secondary_heroes() -> void:
	var result: Dictionary = SaveData._migrate(_save(17, {"artifacts_seen": {"castle": ["centaurs_axe"]}}))
	assert_eq(int(result["version"]), SaveData.VERSION)
	assert_eq(result["secondary_heroes"], {})
	assert_false(result["secondary_hero_joins"])
	assert_eq(result["artifacts_seen"], {"castle": ["centaurs_axe"]})


func test_a_version_18_save_keeps_every_difficulty_open() -> void:
	var result: Dictionary = SaveData._migrate(_save(18, {}))
	assert_eq(int(result["version"]), SaveData.VERSION)
	assert_eq(result["difficulties_unlocked"], Settings.difficulty_ids())


func test_a_version_21_save_has_won_on_no_impossible_plus_tier() -> void:
	var result: Dictionary = SaveData._migrate(_save(21, {"difficulties_won": ["impossible"]}))
	assert_eq(int(result["version"]), SaveData.VERSION)
	assert_eq(result["plus_won"], {})
	assert_eq(result["difficulties_won"], ["impossible"], "Impossible+ stays unlocked, from its first tiers")


# The steps below had no test by name before 2026-12-21. _migrate runs every
# later step too, so each test looks at what its own step is the last to touch.

# Each step's own fields, by the version it starts from (the list in
# save_data.gd's head, and the comments in save_migrations.gd).
const ADDED := {
	4: ["artifacts", "artifact_presets", "artifact_preset"],
	5: ["towns_unlocked"],
	6: ["war_machines", "tavern"],
	7: [],
	8: [],
	9: ["difficulties_won"],
	10: ["recent_runs"],
	11: ["research", "favored_skills"],
	12: ["last_siege_town", "notices_seen"],
	13: ["grails_crumbled"],
	14: ["last_town", "grail_scroll_town"],
	15: ["prestige"],
	16: ["artifacts_seen"],
	17: ["secondary_heroes", "secondary_hero_joins"],
	18: ["difficulties_unlocked"],
	19: ["war_machine_options"],
	20: ["ultimate_seen"],
	21: ["plus_won"],
	22: [],
	23: [],
}
# What a save that never played is given for each of those fields.
const EMPTY := {
	"artifacts": {}, "artifact_presets": {}, "artifact_preset": {}, "towns_unlocked": [],
	"war_machines": [], "tavern": {"offers": [], "goal": "", "mode": "instead", "months": 0},
	"difficulties_won": [], "recent_runs": [], "research": {}, "favored_skills": {},
	"last_siege_town": "", "notices_seen": [], "grails_crumbled": false, "last_town": "",
	"grail_scroll_town": "", "prestige": 0, "artifacts_seen": {}, "secondary_heroes": {},
	"secondary_hero_joins": false, "war_machine_options": {}, "ultimate_seen": {}, "plus_won": {},
}
const PreRun := preload("res://test/support/pre_run.gd")

var _folder := ProjectSettings.globalize_path(PreRun.folder + "save_migration/")


# A save of that version that never played, with every field the steps before
# it gave and nothing else.
func _bare(version: int) -> Dictionary:
	var data := {"version": float(version), "high_scores": [], "resources": {}, "towns": {}, "heroes_freed": []}
	for step: int in range(SaveData.MIGRATES_FROM, version):
		for field: String in ADDED[step]:
			data[field] = _as_json(Settings.difficulty_ids() if field == "difficulties_unlocked" else EMPTY[field])
	# Up to version 7 there was one collection for every Town.
	if version >= 5 and version <= 7:
		data["artifact_presets"] = [[], [], []]
		data["artifact_preset"] = 0.0
	return data


# As JSON gives it back: every number a float.
func _as_json(value: Variant) -> Variant:
	return JSON.parse_string(JSON.stringify([value]))[0]


# For comparing whatever the kind of number.
func _text(value: Variant) -> String:
	return JSON.stringify(_as_json(value))


# The fields a save of that version gains on its way to this one.
func _gained(version: int) -> Array:
	var before := _bare(version)
	var gained := SaveData._migrate(before).keys().filter(func(key: String) -> bool: return not before.has(key))
	gained.sort()
	return gained


func test_there_is_a_step_from_every_version_carried_over() -> void:
	assert_eq(ADDED.keys(), range(SaveData.MIGRATES_FROM, SaveData.VERSION),
			"ADDED names what the step from each version adds: add the new step")
	for version: int in range(SaveData.MIGRATES_FROM, SaveData.VERSION):
		assert_eq(int(SaveData._migrate(_bare(version))["version"]), SaveData.VERSION, "from version %d" % version)


func test_each_step_adds_its_own_fields_and_no_others() -> void:
	for version: int in range(SaveData.MIGRATES_FROM, SaveData.VERSION):
		var later := _gained(version + 1) if version + 1 < SaveData.VERSION else []
		var own := _gained(version).filter(func(key: String) -> bool: return not key in later)
		var expected: Array = ADDED[version].duplicate()
		expected.sort()
		assert_eq(own, expected, "the step from version %d" % version)


func test_a_save_that_never_played_gains_each_field_empty() -> void:
	for version: int in range(SaveData.MIGRATES_FROM, SaveData.VERSION):
		var before := _bare(version)
		var result: Dictionary = SaveData._migrate(before)
		for field: String in result:
			if before.has(field) and not field in ["version", "artifact_presets", "artifact_preset"]:
				assert_eq(_text(result[field]), _text(before[field]), "%s of a version %d save is kept" % [field, version])
			elif field == "difficulties_unlocked":
				assert_eq(result[field], Settings.difficulty_ids(), "from version %d" % version)
			elif field != "version":
				assert_eq(_text(result[field]), _text(EMPTY[field]), "%s from version %d" % [field, version])


func test_carrying_over_leaves_the_save_it_was_given_as_it_was() -> void:
	var given := _save(13, {"towns": {"castle": ["tavern", "grail"]}, "tavern": {"offers": ["slayer"]}})
	var before := _text(given)
	SaveData._migrate(given)
	assert_eq(_text(given), before)


func test_a_save_of_this_version_is_returned_as_it_is() -> void:
	var given := _save(SaveData.VERSION, {"towns": {"castle": ["grail"]}, "plus_won": {"adelaide": 2.0}})
	assert_eq(_text(SaveData._migrate(given)), _text(given))


# Version 5 added the artifact collection; version 8 gave each Town its own,
# so the empty presets end with the save's starting Town.
func test_a_version_4_save_starts_with_no_artifacts_and_empty_presets() -> void:
	var result: Dictionary = SaveData._migrate({"version": 4.0, "high_scores": [], "resources": {"gold": 50.0},
			"towns": {"castle": ["tavern"]}, "heroes_freed": ["adelaide"]})
	assert_eq(int(result["version"]), SaveData.VERSION)
	assert_eq(result["artifacts"], {})
	assert_eq(_text(result["artifact_presets"]), _text({"castle": [[], [], []]}),
			"%d empty presets, in the first Hero's Town" % SaveData.ARTIFACT_PRESETS)
	assert_eq(_text(result["artifact_preset"]), _text({"castle": 0}), "its runs start in the first preset")
	assert_eq(result["resources"], {"gold": 50.0})
	assert_eq(result["towns"], {"castle": ["tavern"]})


func test_a_version_5_save_that_has_played_keeps_the_towns_and_heroes_it_could_start_with() -> void:
	var score := {"hero": "adelaide", "days": 9.0, "creatures_defeated": 120.0, "seed": 3.0}
	var result: Dictionary = SaveData._migrate({"version": 5.0, "high_scores": [score], "resources": {},
			"towns": {}, "heroes_freed": ["a_hero_freed"], "artifacts": {}, "artifact_presets": [[], [], []],
			"artifact_preset": 0.0})
	assert_eq(int(result["version"]), SaveData.VERSION)
	var unlocked: Array = result["towns_unlocked"]
	assert_gt(unlocked.size(), 0)
	var free_towns: Array = HeroData.first_free().map(func(id: String) -> String: return HeroData.find(id)["town"])
	for town: String in unlocked:
		assert_true(town in HeroData.starting_towns(), "%s is a Town a first game can start in" % town)
		assert_true(town in free_towns, "%s has a Hero that was free to pick" % town)
	for town: String in HeroData.starting_towns():
		if town in free_towns:
			assert_true(town in unlocked, "%s stays open" % town)
	var freed: Array = result["heroes_freed"]
	assert_eq(freed[0], "a_hero_freed", "the Heroes it freed come first, as before")
	for id: String in HeroData.first_free():
		assert_eq(freed.count(id), 1, "%s stays free, once" % id)
	assert_eq(result["high_scores"], [score])


func test_a_version_5_save_that_never_played_chooses_its_town_on_new_game() -> void:
	var result: Dictionary = SaveData._migrate({"version": 5.0, "high_scores": [], "resources": {}, "towns": {},
			"heroes_freed": [], "artifacts": {}, "artifact_presets": [[], [], []], "artifact_preset": 0.0})
	assert_eq(int(result["version"]), SaveData.VERSION)
	assert_eq(result["towns_unlocked"], [])
	assert_eq(result["heroes_freed"], [])


func test_a_version_6_save_has_no_war_machines_and_an_empty_tavern() -> void:
	var result: Dictionary = SaveData._migrate(_save(6, {"towns_unlocked": ["rampart"]}))
	assert_eq(int(result["version"]), SaveData.VERSION)
	assert_eq(result["war_machines"], [])
	assert_eq(_text(result["tavern"]), _text({"offers": [], "goal": "", "mode": "instead", "months": 0}),
			"nothing offered or chosen, the usual game length")
	assert_eq(result["towns_unlocked"], ["rampart"])


func test_a_version_7_saves_one_collection_goes_to_its_first_town() -> void:
	var result: Dictionary = SaveData._migrate(_save(7, {"towns_unlocked": ["rampart", "castle"],
			"heroes_freed": ["adelaide"], "artifacts": {"centaurs_axe": 2.0, "cards_of_prophecy": 1.0},
			"artifact_presets": [["centaurs_axe"], [], ["cards_of_prophecy"]], "artifact_preset": 2.0}))
	assert_eq(int(result["version"]), SaveData.VERSION)
	assert_eq(result["artifacts"], {"rampart": {"centaurs_axe": 2.0, "cards_of_prophecy": 1.0}})
	assert_eq(result["artifact_presets"], {"rampart": [["centaurs_axe"], [], ["cards_of_prophecy"]]})
	assert_eq(result["artifact_preset"], {"rampart": 2.0})
	assert_eq(result["towns_unlocked"], ["rampart", "castle"])


func test_a_version_7_save_with_no_town_unlocked_gives_it_to_its_first_heros_town() -> void:
	var result: Dictionary = SaveData._migrate(_save(7, {"towns_unlocked": [], "heroes_freed": ["adelaide", "gem"],
			"artifacts": {"centaurs_axe": 1.0}, "artifact_presets": [[], ["centaurs_axe"], []], "artifact_preset": 1.0}))
	assert_eq(result["artifacts"], {"castle": {"centaurs_axe": 1.0}})
	assert_eq(result["artifact_presets"], {"castle": [[], ["centaurs_axe"], []]})
	assert_eq(result["artifact_preset"], {"castle": 1.0})


func test_a_version_7_save_with_an_empty_collection_keeps_no_town_for_it() -> void:
	var result: Dictionary = SaveData._migrate(_save(7, {"towns_unlocked": ["tower"], "heroes_freed": [],
			"artifacts": {}, "artifact_presets": [[], [], []], "artifact_preset": 0.0}))
	assert_eq(result["artifacts"], {})
	assert_eq(result["artifact_presets"], {"tower": [[], [], []]})
	assert_eq(result["artifact_preset"], {"tower": 0.0})


func test_a_version_7_save_with_no_town_and_no_hero_ends_with_no_collection() -> void:
	# Looks wrong: with no Town and no Hero to tell the starting Town by, the
	# artifacts found are dropped. Such a save has not played, so it should hold
	# none; pinned as the code does it.
	var result: Dictionary = SaveData._migrate(_save(7, {"towns_unlocked": [], "heroes_freed": [],
			"artifacts": {"centaurs_axe": 1.0}, "artifact_presets": [["centaurs_axe"], [], []], "artifact_preset": 0.0}))
	assert_eq(int(result["version"]), SaveData.VERSION)
	assert_eq(result["artifacts"], {})
	assert_eq(result["artifact_presets"], {})
	assert_eq(result["artifact_preset"], {})


func test_a_version_8_saves_tavern_gains_the_usual_game_length() -> void:
	var result: Dictionary = SaveData._migrate(_save(8, {
			"tavern": {"offers": ["slayer", "free_prison"], "goal": "slayer", "mode": "also"},
			"artifacts": {"castle": {"centaurs_axe": 1.0}}}))
	assert_eq(int(result["version"]), SaveData.VERSION)
	assert_eq(_text(result["tavern"]), _text({"offers": ["slayer", "free_prison"], "goal": "slayer", "mode": "also",
			"months": 0}), "what was offered and chosen stays; 0 Months is the usual length")
	assert_eq(result["artifacts"], {"castle": {"centaurs_axe": 1.0}}, "a collection that has its Town is left alone")


func test_a_version_9_save_has_won_on_no_difficulty() -> void:
	var result: Dictionary = SaveData._migrate({"version": 9.0, "high_scores": [], "war_machines": ["ballista"]})
	assert_eq(int(result["version"]), SaveData.VERSION)
	assert_eq(result["difficulties_won"], [])
	assert_eq(result["notices_seen"], [], "so Impossible+ is locked and its notice still to come")
	assert_eq(result["war_machines"], ["ballista"])


func test_a_version_10_save_has_no_recent_runs() -> void:
	var score := {"hero": "adelaide", "days": 9.0, "creatures_defeated": 120.0, "seed": 3.0, "victory": true}
	var result: Dictionary = SaveData._migrate(_save(10, {"high_scores": [score], "difficulties_won": ["hard"]}))
	assert_eq(int(result["version"]), SaveData.VERSION)
	assert_eq(result["recent_runs"], [])
	assert_eq(result["high_scores"], [score], "the high scores are not turned into runs")
	assert_eq(result["difficulties_won"], ["hard"])


func test_a_version_20_save_has_seen_nothing_at_its_ultimate_level() -> void:
	var result: Dictionary = SaveData._migrate(_save(20, {"war_machine_options": {"ballista": {"autobuy": true}},
			"ultimate_upgrades": {"castle": {"attack": 2.0}}}))
	assert_eq(int(result["version"]), SaveData.VERSION)
	assert_eq(result["ultimate_seen"], {})
	assert_eq(result["war_machine_options"], {"ballista": {"autobuy": true}})
	assert_eq(result["ultimate_upgrades"], {"castle": {"attack": 2.0}})


func test_a_version_22_saves_high_scores_stay_without_a_review() -> void:
	var score := {"hero": "adelaide", "days": 9.0, "creatures_defeated": 120.0, "seed": 3.0, "victory": true,
			"difficulty": "Impossible+3"}
	var given := _save(22, {"high_scores": [score], "plus_won": {"adelaide": 3.0}, "resources": {"gold": 7.0}})
	var result: Dictionary = SaveData._migrate(given)
	assert_eq(int(result["version"]), SaveData.VERSION)
	assert_false(result["high_scores"][0].has("review"), "their rows open nothing")
	given["version"] = result["version"]
	assert_eq(_text(result), _text(given), "nothing but the version changes")


func test_a_version_23_saves_goal_wins_on_impossible_count() -> void:
	var given := _save(23, {"difficulties_won": ["hard"], "plus_won": {"galthran": 10.0}, "prestige": 0.0,
			"high_scores": [_won("galthran", "Impossible+13"), _won("isra", "Impossible"), _won("sandro", "Hard"),
					_won("vokial", "Impossible+15").merged({"victory": false}, true),
					_won("xsi", "Impossible+20").merged({"game_version": "0.5.9"}, true)],
			"recent_runs": [_won("galthran", "Impossible+14"), _won("galthran", "Impossible+2")]})
	var result: Dictionary = SaveData._migrate(given)
	assert_eq(int(result["version"]), SaveData.VERSION)
	assert_eq(_text(result["plus_won"]), _text({"galthran": 14, "isra": 0}),
			"each Hero's highest; no Defeat, lower difficulty or run from before 0.6")
	assert_eq(result["difficulties_won"], ["hard", "impossible"])


# A recent run keeps its game version in its log. A Prestige gave its wins up.
func test_goal_wins_from_before_a_prestige_stay_given_up() -> void:
	var runs := []
	for row: Array in [["isra", "Impossible+9", 0.0], ["galthran", "Impossible+4", 1.0]]:
		var run := _won(row[0], row[1])
		run.erase("game_version")
		run["log"] = {"game_version": "0.6.7", "ultimate": {"prestige": row[2]}}
		runs.append(run)
	var result: Dictionary = SaveData._migrate(_save(23, {"difficulties_won": [], "plus_won": {}, "prestige": 1.0,
			"high_scores": [_won("sandro", "Impossible+12")], "recent_runs": runs}))
	assert_eq(_text(result["plus_won"]), _text({"galthran": 4}))
	assert_eq(result["difficulties_won"], ["impossible"])


# A Victory as the high scores keep it.
func _won(hero_id: String, difficulty: String) -> Dictionary:
	return {"hero": hero_id, "difficulty": difficulty, "victory": true, "game_version": "0.6.7"}


# Through the real path, from the oldest version carried over: read, written
# again, and the file compared field by field.
func test_a_version_4_save_that_has_played_is_carried_all_the_way_and_written() -> void:
	var score := {"hero": "adelaide", "days": 9.0, "creatures_defeated": 120.0, "seed": 3.0, "victory": false}
	var written := _carried_over({"version": 4.0, "high_scores": [score], "resources": {"gold": 250.0, "wood": 4.0},
			"towns": {"castle": ["tavern", "grail"]}, "heroes_freed": ["a_hero_freed"], "grails": ["tower"]})
	if written.is_empty():
		return
	var home: String = written["towns_unlocked"][0]
	var expected := {
		"version": SaveData.VERSION, "high_scores": [score], "resources": {"gold": 250, "wood": 4},
		"towns": {"castle": ["tavern"]}, "grails": ["tower"], "grails_crumbled": true,
		"heroes_freed": ["a_hero_freed"] + HeroData.first_free(),
		"towns_unlocked": written["towns_unlocked"],
		"artifacts": {}, "artifact_presets": {home: [[], [], []]}, "artifact_preset": {home: 0},
		"artifacts_seen": {}, "difficulties_unlocked": Settings.difficulty_ids(), "ultimate_upgrades": {}, "hero_towns": {},
	}
	for field: String in EMPTY:
		if not expected.has(field):
			expected[field] = EMPTY[field]
	assert_eq(home, HeroData.starting_towns()[0])
	var fields := written.keys()
	fields.sort()
	var expected_fields := expected.keys()
	expected_fields.sort()
	assert_eq(fields, expected_fields)
	for field: String in expected:
		assert_eq(_text(written.get(field)), _text(expected[field]), field)


func test_a_bare_save_of_every_version_is_read_and_not_reset() -> void:
	for version: int in range(SaveData.MIGRATES_FROM, SaveData.VERSION + 1):
		var written := _carried_over(_bare(version))
		assert_eq(int(written.get("version", 0)), SaveData.VERSION, "from version %d" % version)


# Reads the save through SaveData.load_save from a folder of its own, writes it
# again and gives what the file then holds; {} if it was reset.
func _carried_over(data: Dictionary) -> Dictionary:
	var path := SaveData.path
	_remove_folder()
	DirAccess.make_dir_recursive_absolute(_folder)
	var copy := _folder.path_join(SaveData.SAVE_FILE)
	var file := FileAccess.open(copy, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	SaveData.path = copy
	SaveData.load_save()
	var reset := FileAccess.file_exists(copy + SaveData.RESET_BACKUP)
	assert_false(reset, "a version %d save is not reset" % int(data["version"]))
	var written := {}
	if not reset:
		SaveData.save()
		written = JSON.parse_string(FileAccess.get_file_as_string(copy))
	SaveData.path = path
	SaveData.load_save()
	_remove_folder()
	return written


# The test's own folder goes, with everything in it.
func _remove_folder() -> void:
	if DirAccess.dir_exists_absolute(_folder):
		PreRun.remove_folder(_folder)
