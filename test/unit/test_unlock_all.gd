extends GutTest
## The debug command unlock_all: every Town unlocked, built, researched and
## holding every working artifact, with plenty of each resource.


func before_each() -> void:
	SaveData.reset_progress()


func after_all() -> void:
	SaveData.reset_progress()


func test_unlock_all_opens_everything() -> void:
	var text := DebugConsole.execute("unlock_all")
	assert_string_contains(text, "every Town unlocked")
	for town_id: String in TownRules.town_ids():
		assert_has(SaveData.towns_unlocked(), town_id)
		for building: Dictionary in TownRules.buildings(town_id):
			assert_true(TownRules.is_built(town_id, building["id"]), "%s %s" % [town_id, building["id"]])
	assert_eq(Ultimate.grail_buildings(), TownRules.town_ids().size())
	for resource: String in TownRules.RESOURCES:
		assert_gte(int(SaveData.resources()[resource]), GameCommands.UNLOCK_ALL_AMOUNT, resource)


func test_unlock_all_leaves_everything_saved() -> void:
	DebugConsole.execute("unlock_all")
	var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(SaveData.path))
	assert_true(saved is Dictionary, "the save reads as JSON")
	if not saved is Dictionary:
		return
	for id: String in Settings.difficulty_ids():
		assert_has(saved["difficulties_unlocked"], id)
	for town_id: String in TownRules.town_ids():
		assert_has(saved["towns_unlocked"], town_id)
	for resource: String in TownRules.RESOURCES:
		assert_gte(int(saved["resources"][resource]), GameCommands.UNLOCK_ALL_AMOUNT, resource)


func test_unlock_all_saves_during_held_saves_too() -> void:
	SaveData.hold_saves(true)
	DebugConsole.execute("unlock_all")
	assert_false(SaveData.has_unsaved(), "nothing waits to be saved")
	var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(SaveData.path))
	SaveData.hold_saves(false)
	assert_true(saved is Dictionary, "the save reads as JSON")
	if saved is Dictionary:
		for resource: String in TownRules.RESOURCES:
			assert_gte(int(saved["resources"][resource]), GameCommands.UNLOCK_ALL_AMOUNT, resource)
