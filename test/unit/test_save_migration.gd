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
