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
		assert_gte(int(SaveData.resources()[resource]), DebugConsole.UNLOCK_ALL_AMOUNT, resource)
