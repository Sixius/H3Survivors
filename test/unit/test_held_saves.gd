extends GutTest
## SaveData.hold_saves: in a run, resources and artifacts picked up are saved a little later,
## not each time; anything else saves them at once.


func after_each() -> void:
	SaveData.hold_saves(false)


func _gold_on_disk() -> int:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SaveData.path))
	return int(data["resources"].get("gold", 0))


func test_held_pickups_wait_until_let_go() -> void:
	SaveData.add_resource("gold", 0)
	var before := _gold_on_disk()
	SaveData.hold_saves(true)
	SaveData.add_resource("gold", 5)
	assert_true(SaveData.has_unsaved())
	assert_eq(_gold_on_disk(), before, "not written yet")
	SaveData.hold_saves(false)
	assert_false(SaveData.has_unsaved())
	assert_eq(_gold_on_disk(), before + 5)


func test_artifacts_wait_too() -> void:
	SaveData.hold_saves(true)
	SaveData.add_artifact("castle", "centaurs_axe")
	SaveData.set_artifact_preset("castle", 0, ["centaurs_axe"])
	assert_true(SaveData.has_unsaved(), "picked up in a run, they wait")
	SaveData.hold_saves(false)
	assert_false(SaveData.has_unsaved())
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SaveData.path))
	assert_has(data["artifacts"]["castle"], "centaurs_axe")
	assert_eq(data["artifact_presets"]["castle"][0], ["centaurs_axe"])
	SaveData.reset_artifacts()


func test_a_day_saves_what_waits() -> void:
	SaveData.hold_saves(true)
	SaveData.add_resource("gold", 3)
	Events.day_started.emit(2)
	assert_false(SaveData.has_unsaved())


func test_another_change_saves_it_with_it() -> void:
	SaveData.hold_saves(true)
	SaveData.add_resource("gold", 3)
	SaveData.set_last_town("")
	SaveData.set_last_town("castle")
	assert_false(SaveData.has_unsaved())


func test_without_holding_each_pickup_saves() -> void:
	var before := _gold_on_disk()
	SaveData.add_resource("gold", 2)
	assert_false(SaveData.has_unsaved())
	assert_eq(_gold_on_disk(), before + 2)


func test_a_save_in_the_background_holds_the_moment_it_began() -> void:
	SaveData.add_artifact("castle", "centaurs_axe")
	SaveData.hold_saves(true)
	SaveData.add_resource("gold", 4)
	var gold := int(SaveData.resources()["gold"])
	SaveData._save_in_background()
	# Changed while it may still be written, deep inside too.
	SaveData._resources["gold"] = gold + 1000
	SaveData._artifacts["castle"]["centaurs_axe"] = 99
	SaveData._recent_runs.push_front({"late": true})
	SaveData._finish_writing()
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SaveData.path))
	SaveData._recent_runs.pop_front()
	SaveData.reset_artifacts()
	assert_true(data is Dictionary, "whole")
	assert_eq(int(data["resources"]["gold"]), gold)
	assert_ne(int(data["artifacts"]["castle"]["centaurs_axe"]), 99)
	assert_false(data["recent_runs"].any(func(run: Dictionary) -> bool: return run.has("late")))


func test_the_background_copy_shares_nothing_that_changes() -> void:
	SaveData.add_artifact("castle", "centaurs_axe")
	var data: Dictionary = SaveData._held_data()
	assert_eq(data, SaveData._save_data(), "the same save")
	data["artifacts"]["castle"]["centaurs_axe"] = 99
	data["recent_runs"].append({})
	data["high_scores"].append({})
	assert_ne(int(SaveData.artifacts("castle")["centaurs_axe"]), 99)
	assert_ne(SaveData._recent_runs.size(), data["recent_runs"].size())
	assert_ne(SaveData._high_scores.size(), data["high_scores"].size())
	SaveData.reset_artifacts()
