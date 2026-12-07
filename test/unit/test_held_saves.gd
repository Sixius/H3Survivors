extends GutTest
## SaveData.hold_saves: in a run, resources picked up are saved a little later,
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
