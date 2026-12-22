extends GutTest
## Ultimate Prestige: giving up every unlock for a count the main menu shows.
## It is offered only with the 9th Grail building.


func before_each() -> void:
	SaveData.reset_progress()


func after_all() -> void:
	SaveData.reset_progress()


func test_it_is_hidden_until_the_ninth_grail_building() -> void:
	assert_false(Ultimate.is_unlocked("prestige"))
	DebugConsole.execute("unlock_all")
	assert_true(Ultimate.is_unlocked("prestige"))


func test_taking_it_resets_every_unlock_and_counts() -> void:
	DebugConsole.execute("unlock_all")
	SaveData.take_prestige()
	assert_eq(SaveData.prestige(), 1)
	assert_eq(Ultimate.grail_buildings(), 0)
	assert_false(Ultimate.is_unlocked("prestige"))
	for resource: String in TownRules.RESOURCES:
		assert_eq(int(SaveData.resources().get(resource, 0)), 0, resource)
	DebugConsole.execute("unlock_all")
	SaveData.take_prestige()
	assert_eq(SaveData.prestige(), 2, "each one counts")


func test_the_save_from_before_is_kept() -> void:
	DebugConsole.execute("unlock_all")
	var gold := int(SaveData.resources()["gold"])
	var copy := SaveData.prestige_backup(1)
	DirAccess.remove_absolute(copy)
	SaveData.take_prestige()
	assert_true(FileAccess.file_exists(copy))
	var kept: Variant = JSON.parse_string(FileAccess.get_file_as_string(copy))
	assert_eq(int(kept["resources"]["gold"]), gold, "the copy holds the unlocks given up")
	assert_eq(int(kept["prestige"]), 0)
	DirAccess.remove_absolute(copy)


func test_resources_stop_at_the_cap() -> void:
	SaveData.add_resource("gold", SaveData.resource_cap() - 10)
	SaveData.add_resource("gold", 500)
	assert_eq(int(SaveData.resources()["gold"]), SaveData.resource_cap())
	SaveData.add_resource("wood", 20)
	SaveData.exchange("wood", 10, "gold", 700)
	assert_eq(int(SaveData.resources()["gold"]), SaveData.resource_cap(), "a trade can't pass it either")


func test_a_copy_from_before_a_reset_is_never_replaced() -> void:
	for left in SaveData._prestige_backups():
		DirAccess.remove_absolute(left)
	var copy := SaveData.prestige_backup(1)
	SaveData.take_prestige()
	var first := FileAccess.get_file_as_string(copy)
	SaveData.reset_progress()
	SaveData.add_resource("gold", 4321)
	SaveData.take_prestige()
	SaveData.reset_progress()
	SaveData.take_prestige()
	var copies := SaveData._prestige_backups()
	assert_eq(copies.size(), 3, "each is kept, two within a second too")
	assert_eq(FileAccess.get_file_as_string(copy), first, "the first is unchanged")
	var texts := copies.map(func(file: String) -> String: return FileAccess.get_file_as_string(file))
	assert_true(texts.any(func(text: String) -> bool: return "4321" in text), "with the second's progress")
	SaveData.set_prestige(0)
	for file in copies:
		assert_string_contains(SaveData.files_text(), file.get_file())
		DirAccess.remove_absolute(file)


func test_a_trade_never_passes_the_cap() -> void:
	SaveData.add_resource("gold", -SaveData.resource_cap())
	SaveData.add_resource("wood", 50)
	var lot := MarketRules.offer("wood", "gold")
	assert_eq(MarketRules.max_lots("wood", "gold"), int(SaveData.resources()["wood"]) / lot.x, "all that is owned")
	SaveData.add_resource("gold", SaveData.resource_cap() - 2 * lot.y - 1)
	assert_eq(MarketRules.max_lots("wood", "gold"), 2, "whole lots only")
	assert_false(MarketRules.trade("wood", "gold", 3))
	assert_true(MarketRules.trade("wood", "gold", 2))
	assert_eq(int(SaveData.resources()["gold"]), SaveData.resource_cap() - 1, "nothing wasted")
	SaveData.add_resource("gold", 1)
	assert_eq(MarketRules.max_lots("wood", "gold"), 0, "at the cap")


func test_resetting_progress_forgets_it() -> void:
	SaveData.set_prestige(4)
	SaveData.reset_progress()
	assert_eq(SaveData.prestige(), 0)


func test_the_console_sets_the_count() -> void:
	DebugConsole.execute("prestige 3")
	assert_eq(SaveData.prestige(), 3)


# The count is optional: typed alone, the command only reports it.
func test_the_console_reports_the_count_without_a_number() -> void:
	SaveData.set_prestige(2)
	var answer: String = DebugConsole.execute("prestige")
	assert_string_contains(answer, "taken 2 time(s)")
	assert_eq(SaveData.prestige(), 2)
	assert_string_contains(DebugConsole.execute("prestige 1 2"), "takes 0 to 1 argument(s)")


func test_resetting_forgets_war_machines_bought_and_the_tavern_goal() -> void:
	SaveData.add_war_machine("ballista", {})
	SaveData.set_tavern_goal("slayer", "also")
	SaveData.set_tavern_months(4)
	SaveData.reset_progress()
	assert_eq(SaveData.war_machines(), [])
	assert_eq(SaveData.tavern_goal()["goal"], "")
	assert_eq(SaveData.tavern_months(), 0)


func test_escape_after_it_leaves_the_town_as_ok_does() -> void:
	DebugConsole.execute("unlock_all")
	var screen: Control = add_child_autofree(load("res://ui/towns.tscn").instantiate())
	watch_signals(screen)
	screen._prestige_step(2)
	screen.prestige_question.cancelled.emit()
	await wait_process_frames(2)
	assert_signal_emitted(screen, "closed")


func test_options_drop_the_prestige_button_and_the_ultimate_settings_afterwards() -> void:
	for ask: String in ["ask_prestige", "ask_reset"]:
		DebugConsole.execute("unlock_all")
		var options: Control = add_child_autofree(load("res://ui/options.tscn").instantiate())
		await wait_process_frames(2)
		var switches: int = options.switch_spots.size()
		assert_has(options.buttons, options.PRESTIGE)
		options.call(ask)
		for question in 2:
			options.dialog.confirmed.emit()
			await wait_process_frames(2)
		assert_false(Ultimate.is_unlocked("prestige"), ask)
		assert_does_not_have(options.buttons, options.PRESTIGE, ask)
		assert_lt(options.switch_spots.size(), switches, "%s: Ultimate's settings are gone" % ask)
