extends GutTest
## What makes a save count as corrupt, field by field: a save of this version
## with one field broken at a time, read as the game reads it. A corrupt save is
## never read in part; a field left out is corrupt for the oldest fields and
## takes a new save's value for the rest. The fields come from what the game
## writes, so one added later has to be given its place here.

const PreRun := preload("res://test/support/pre_run.gd")

## Left out, these make the save corrupt; any other field takes a new save's value.
const REQUIRED: Array[String] = ["version", "high_scores", "resources", "towns", "towns_unlocked", "heroes_freed",
		"artifacts", "artifact_presets", "artifact_preset"]
## reset_progress leaves these as they were: the Blacksmith's tick boxes.
const KEPT_BY_RESET: Array[String] = ["war_machine_options"]
## The Ultimate Prestige keeps these too: a record, not an unlock, and its own count.
const KEPT_BY_PRESTIGE: Array[String] = ["high_scores", "recent_runs", "prestige"]

var _path := ""
var _folder := ProjectSettings.globalize_path("user://unit_test/%s/save_shape/" % \
		ProjectSettings.globalize_path("res://").md5_text().left(8))
var _save := _folder.path_join(SaveData.SAVE_FILE)
var _candidate := _folder.path_join("candidate.json")
## A new save's value of each field.
var _new_save := {}


func before_each() -> void:
	_path = SaveData.path
	_remove_folder()
	DirAccess.make_dir_recursive_absolute(_folder)
	# No file there: a new player.
	SaveData.path = _save
	SaveData.load_save()
	_new_save = SaveData._save_data().duplicate(true)


func after_each() -> void:
	SaveData.path = _path
	SaveData.load_save()
	_remove_folder()


# A save of this version with something in every field, as JSON reads it
# (every number a float).
func _good() -> Dictionary:
	return {
		"version": float(SaveData.VERSION),
		"high_scores": [{"hero": "adelaide", "days": 12.0, "creatures_defeated": 340.0, "seed": 7.0,
				"victory": false, "game_version": "0.6.0"}],
		"resources": {"gold": 1200.0, "wood": 15.0},
		"towns": {"castle": ["tavern", "town_hall"]},
		"towns_unlocked": ["castle", "tower"],
		"heroes_freed": ["adelaide", "orrin"],
		"grails": ["tower"],
		"artifacts": {"castle": {"centaurs_axe": 2.0}},
		"artifact_presets": {"castle": [["centaurs_axe"], [], []]},
		"artifact_preset": {"castle": 1.0},
		"war_machines": ["ballista"],
		"war_machine_options": {"ballista": {"autobuy": true, "in_new_run": false}},
		"tavern": {"offers": ["free_prison", "slayer"], "goal": "slayer", "mode": "instead", "months": 2.0},
		"difficulties_won": ["normal"],
		"difficulties_unlocked": ["hard"],
		"plus_won": {"adelaide": 1.0},
		"recent_runs": [{"hero": "adelaide", "days": 12.0, "victory": false}],
		"research": {"castle": ["full_start"]},
		"favored_skills": {"castle": "archery"},
		"last_siege_town": "tower",
		"notices_seen": ["impossible_plus"],
		"last_town": "castle",
		"grail_scroll_town": "castle",
		"grails_crumbled": true,
		"ultimate_upgrades": {"castle": {"attack": 2.0}},
		"hero_towns": {"orrin": "tower"},
		"prestige": 1.0,
		"artifacts_seen": {"castle": ["centaurs_axe"]},
		"ultimate_seen": {"spells": ["bless"], "skills": ["archery"]},
		"secondary_heroes": {"adelaide": "orrin"},
		"secondary_hero_joins": true,
	}


# Each field that holds a list or a table, with ways to break what is in it.
func _broken_inside() -> Dictionary:
	var score: Dictionary = _good()["high_scores"][0]
	var tavern: Dictionary = _good()["tavern"]
	return {
		"high_scores": [["adelaide"], [5.0], [_without(score, "hero")], [_without(score, "days")],
				[_without(score, "creatures_defeated")], [_without(score, "seed")], [_with(score, "hero", 5.0)],
				[_with(score, "days", "12")], [_with(score, "creatures_defeated", "340")], [_with(score, "seed", "7")],
				[score, {}]],
		"resources": [{"gold": "many"}, {"gold": true}, {"gold": null}, {"gold": 5.0, "wood": [1.0]}],
		"towns": [{"castle": "tavern"}, {"castle": {}}, {"castle": ["tavern"], "tower": 5.0}],
		"towns_unlocked": [[5.0], [["castle"]], ["castle", null]],
		"heroes_freed": [[5.0], ["adelaide", {}]],
		"grails": [[5.0], ["tower", true]],
		"artifacts": [{"castle": 2.0}, {"castle": ["centaurs_axe"]}, {"castle": {"centaurs_axe": "two"}},
				{"castle": {"centaurs_axe": true}}],
		"artifact_presets": [{"castle": "first"}, {"castle": [["centaurs_axe"], []]}, {"castle": [[], [], [], []]},
				{"castle": [["centaurs_axe"], [], "none"]}, {"castle": [[5.0], [], []]}],
		"artifact_preset": [{"castle": "first"}, {"castle": float(SaveData.ARTIFACT_PRESETS)}, {"castle": -1.0},
				{"castle": true}],
		"war_machines": [[5.0], ["ballista", []]],
		"war_machine_options": [{"ballista": true}, {"ballista": ["autobuy"]}, {"ballista": {"autobuy": 1.0}},
				{"ballista": {"autobuy": "yes"}}],
		"tavern": [_without(tavern, "offers"), _without(tavern, "goal"), _without(tavern, "mode"),
				_without(tavern, "months"), _with(tavern, "offers", "slayer"), _with(tavern, "offers", [5.0]),
				_with(tavern, "goal", 5.0), _with(tavern, "mode", true), _with(tavern, "months", "2"),
				_with(tavern, "months", -1.0)],
		"difficulties_won": [[5.0], ["normal", null]],
		"difficulties_unlocked": [[5.0], ["hard", {}]],
		"plus_won": [{"adelaide": "1"}, {"adelaide": true}, {"adelaide": [1.0]}],
		"recent_runs": [["a run"], [5.0], [{"days": 12.0}, []]],
		"research": [{"castle": "full_start"}, {"castle": [5.0]}, {"castle": {}}],
		"favored_skills": [{"castle": 5.0}, {"castle": ["archery"]}],
		"notices_seen": [[5.0], ["impossible_plus", false]],
		"ultimate_upgrades": [{"castle": 2.0}, {"castle": ["attack"]}, {"castle": {"attack": "2"}}],
		"hero_towns": [{"orrin": 5.0}, {"orrin": ["tower"]}],
		"artifacts_seen": [{"castle": "centaurs_axe"}, {"castle": [5.0]}, {"castle": {}}],
		"ultimate_seen": [{"spells": "bless"}, {"spells": [5.0]}, {"skills": {}}],
		"secondary_heroes": [{"adelaide": 5.0}, {"adelaide": ["orrin"]}],
	}


func _without(data: Dictionary, key: String) -> Dictionary:
	var result := data.duplicate(true)
	result.erase(key)
	return result


func _with(data: Dictionary, key: String, value: Variant) -> Dictionary:
	var result := data.duplicate(true)
	result[key] = value
	return result


# Every number a float and every key in order, whatever the kind it had.
func _text(value: Variant) -> String:
	return JSON.stringify(JSON.parse_string(JSON.stringify([value])))


func _write(file_path: String, text: String) -> void:
	var file := FileAccess.open(file_path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


# Why the game can't use the save ("" when it can), read as _read_save does it.
func _why(data: Dictionary) -> String:
	_write(_candidate, JSON.stringify(data))
	return SaveData._read_save(_candidate)


# Asserts that the save counts as corrupt and that nothing of it was read.
func _assert_corrupt(data: Dictionary, what: String) -> void:
	var before := _text(SaveData._save_data())
	assert_eq(_why(data), UIText.t("it is corrupt"), what)
	assert_eq(_text(SaveData._save_data()), before, "%s: nothing of it is read" % what)


# SaveData as a new player has it, for the next read.
func _start_afresh() -> void:
	SaveData.load_save()


# The save's file put in place and read as at the game's start.
func _load(text: String) -> void:
	_write(_save, text)
	SaveData.load_save()


func test_the_save_tried_here_holds_every_field_the_game_writes() -> void:
	var fields := _good().keys()
	fields.sort()
	var written := SaveData._save_data().keys()
	written.sort()
	assert_eq(fields, written, "a field added to the save needs its place in _good() and, if it holds more, _broken_inside()")
	for field: String in REQUIRED + KEPT_BY_RESET + KEPT_BY_PRESTIGE:
		assert_true(field in written, "%s is a field of the save" % field)


func test_a_whole_save_is_read_and_written_again_field_by_field() -> void:
	var good := _good()
	_load(JSON.stringify(good))
	assert_false(FileAccess.file_exists(_save + SaveData.RESET_BACKUP), "it is not reset")
	var read := SaveData._save_data()
	for field: String in good:
		assert_eq(_text(read[field]), _text(good[field]), "%s as read" % field)
		if field != "version":
			assert_ne(_text(read[field]), _text(_new_save[field]), "%s: _good() holds more than a new save" % field)
	SaveData.save()
	var written: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_save))
	assert_eq(_text(written), _text(good), "and as written again")


func test_a_field_of_another_kind_makes_the_save_corrupt() -> void:
	var good := _good()
	var kinds := {"a number": 5.0, "a text": "text", "a yes or no": true, "a list": [], "a table": {}, "nothing": null}
	for field: String in good:
		for kind: String in kinds:
			if typeof(kinds[kind]) != typeof(good[field]):
				_assert_corrupt(_with(good, field, kinds[kind]), "%s as %s" % [field, kind])


func test_a_wrong_kind_inside_a_field_makes_the_save_corrupt() -> void:
	var good := _good()
	var broken := _broken_inside()
	var holding := good.keys().filter(func(field: String) -> bool: return good[field] is Array or good[field] is Dictionary)
	holding.sort()
	var covered := broken.keys()
	covered.sort()
	assert_eq(covered, holding, "every field that holds a list or a table is broken from inside too")
	for field: String in broken:
		for value: Variant in broken[field]:
			_assert_corrupt(_with(good, field, value), "%s as %s" % [field, JSON.stringify(value)])


func test_a_field_left_out_is_corrupt_or_takes_a_new_saves_value() -> void:
	var good := _good()
	for field: String in good:
		_start_afresh()
		if field in REQUIRED:
			_assert_corrupt(_without(good, field), "without %s" % field)
			continue
		assert_eq(_why(_without(good, field)), "", "without %s it is still read" % field)
		var read := SaveData._save_data()
		assert_eq(_text(read[field]), _text(_new_save[field]), "%s left out is a new save's" % field)
		for other: String in good:
			if other != field:
				assert_eq(_text(read[other]), _text(good[other]), "without %s, %s is read as it is" % [field, other])


func test_a_file_that_is_no_save_at_all_is_corrupt() -> void:
	for text: String in ["", "{half a sa", "[]", "5", "\"save\"", "null", "{}"]:
		_write(_candidate, text)
		assert_eq(SaveData._read_save(_candidate), UIText.t("it is corrupt"), text)
	assert_eq(SaveData._read_save(_folder.path_join("no_such_file.json")), UIText.t("it is corrupt"), "no file")
	assert_eq(_text(SaveData._save_data()), _text(_new_save), "nothing is read")


func test_a_save_from_before_the_oldest_carried_over_cannot_be_used() -> void:
	var old := SaveData.MIGRATES_FROM - 1
	var why := _why(_with(_good(), "version", float(old)))
	assert_eq(why, UIText.t("it has version %s, expected %d") % [float(old), SaveData.VERSION])
	assert_eq(_text(SaveData._save_data()), _text(_new_save), "nothing is read")
	assert_eq(SaveData.newer_save_version(), 0)


func test_what_the_check_lets_through_today() -> void:
	var good := _good()
	# A field the game doesn't know is passed over, and gone with the next write.
	assert_eq(_why(_with(good, "a_field_of_a_mod", {"x": 1.0})), "")
	assert_false(SaveData._save_data().has("a_field_of_a_mod"))
	# A high score needs only its Hero, Days, creatures defeated and seed.
	_start_afresh()
	var bare_score := {"hero": "adelaide", "days": 3.0, "creatures_defeated": 40.0, "seed": 1.0}
	assert_eq(_why(_with(good, "high_scores", [bare_score])), "")
	assert_eq(_text(SaveData.high_scores()), _text([bare_score]))
	# Resources: whole numbers, never over the cap.
	_start_afresh()
	var cap := SaveData.resource_cap()
	assert_gt(cap, 0)
	assert_eq(_why(_with(good, "resources", {"gold": cap + 500.0, "wood": 7.9})), "")
	assert_eq(SaveData.resources(), {"gold": cap, "wood": 7})
	# Looks wrong: a resource below 0 is read as it is, though no change to the
	# save ever leaves one there (add_resource stops at 0). Pinned as it is.
	_start_afresh()
	assert_eq(_why(_with(good, "resources", {"gold": -40.0})), "")
	assert_eq(SaveData.resources(), {"gold": -40})
	# Looks wrong: the buildings of a Town are not checked to be ids, as the
	# researches of a Town are. Pinned as it is.
	_start_afresh()
	assert_eq(_why(_with(good, "towns", {"castle": [5.0, {}]})), "")
	assert_eq(_text(SaveData.built("castle")), _text([5.0, {}]))
	# Looks wrong: a count of Ultimate Prestiges below 0 is read as it is
	# (set_prestige stops at 0). Pinned as it is.
	_start_afresh()
	assert_eq(_why(_with(good, "prestige", -2.0)), "")
	assert_eq(SaveData.prestige(), -2)
	# The Tavern's way to win is any text, and its Months any number from 0.
	_start_afresh()
	assert_eq(_why(_with(good, "tavern", {"offers": [], "goal": "", "mode": "some other way", "months": 2.5})), "")
	assert_eq(SaveData.tavern_goal(), {"goal": "", "mode": "some other way"})
	assert_eq(SaveData.tavern_months(), 2)
	# A recent run is any table; a preset's number is cut to a whole one.
	_start_afresh()
	assert_eq(_why(_with(_with(good, "recent_runs", [{}]), "artifact_preset", {"castle": 1.9})), "")
	assert_eq(SaveData.recent_runs(), [{}])
	assert_eq(SaveData.chosen_artifact_preset("castle"), 1)
	# A version between two whole ones counts as the one below.
	_start_afresh()
	assert_eq(_why(_with(good, "version", SaveData.VERSION + 0.5)), "")


func test_a_corrupt_save_with_no_copy_is_set_aside_and_a_new_save_starts() -> void:
	var text := JSON.stringify(_with(_good(), "resources", ["gold"]))
	_load(text)
	assert_eq(FileAccess.get_file_as_string(_save + SaveData.RESET_BACKUP), text, "kept whole beside where it was")
	assert_false(FileAccess.file_exists(_save), "no new save is written until something changes")
	assert_eq(_text(SaveData._save_data()), _text(_new_save), "nothing of it is read")
	assert_eq(SaveData.backups(), [] as Array[String], "and it is not kept as a good copy")


func test_a_corrupt_save_is_set_aside_and_read_from_the_copy_one_write_back() -> void:
	var good := _good()
	var text := JSON.stringify(_with(good, "tavern", {"offers": []}))
	_write(_save + SaveData.BACKUP, JSON.stringify(good))
	_load(text)
	assert_eq(FileAccess.get_file_as_string(_save + SaveData.RESET_BACKUP), text)
	assert_eq(_text(SaveData._save_data()), _text(good), "the copy is read whole")
	assert_eq(_text(JSON.parse_string(FileAccess.get_file_as_string(_save))), _text(good), "and written as the save")


func test_a_corrupt_copy_is_passed_over_for_an_older_good_one() -> void:
	var good := _good()
	var older := _with(good, "resources", {"gold": 3.0})
	var backups := _folder.path_join(SaveData.BACKUP_FOLDER)
	DirAccess.make_dir_recursive_absolute(backups)
	var prefix := SaveData.SAVE_FILE.get_basename()
	_write(backups.path_join(prefix + "-2026-01-02_10-00-00-000.json"), JSON.stringify(_with(good, "prestige", "once")))
	_write(backups.path_join(prefix + "-2026-01-01_10-00-00-000.json"), JSON.stringify(older))
	_write(_save + SaveData.BACKUP, JSON.stringify(_without(good, "towns")))
	_load("{half a sa")
	assert_eq(FileAccess.get_file_as_string(_save + SaveData.RESET_BACKUP), "{half a sa")
	assert_eq(_text(SaveData._save_data()), _text(older), "the newest copy that is whole is read, and nothing of the others")


func test_an_older_save_with_a_broken_field_is_corrupt_after_it_is_carried_over() -> void:
	var old := {"version": float(SaveData.MIGRATES_FROM), "high_scores": [], "resources": {"gold": "many"}, "towns": {},
			"heroes_freed": []}
	assert_eq(_why(old), UIText.t("it is corrupt"))
	old["resources"] = {"gold": 12.0}
	assert_eq(_why(old), "", "and read once the field is whole")
	assert_eq(SaveData.resources(), {"gold": 12})


func test_resetting_progress_gives_every_field_a_new_saves_value_but_the_tick_boxes() -> void:
	var good := _good()
	_load(JSON.stringify(good))
	SaveData.reset_progress()
	var reset := SaveData._save_data()
	for field: String in good:
		var expected: Variant = good[field] if field in KEPT_BY_RESET else _new_save[field]
		assert_eq(_text(reset[field]), _text(expected), field)
	assert_eq(_text(JSON.parse_string(FileAccess.get_file_as_string(_save))), _text(reset), "saved at once")


func test_the_ultimate_prestige_s_reset_also_keeps_the_scores_the_runs_and_its_count() -> void:
	var good := _good()
	_load(JSON.stringify(good))
	SaveData.reset_progress(true)
	var reset := SaveData._save_data()
	for field: String in good:
		var expected: Variant = good[field] if field in KEPT_BY_RESET + KEPT_BY_PRESTIGE else _new_save[field]
		assert_eq(_text(reset[field]), _text(expected), field)


# The test's own folder goes, with everything in it.
func _remove_folder() -> void:
	if DirAccess.dir_exists_absolute(_folder):
		PreRun.remove_folder(_folder)
