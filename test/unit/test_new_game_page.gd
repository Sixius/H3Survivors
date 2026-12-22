extends GutTest
## New Game's pages in the states a late save has: Random chosen, and a long
## Impossible+ text beside the war machines' row.


func before_each() -> void:
	SaveData.reset_progress()
	SaveData.unlock_town("castle")
	for id: String in ["orrin", "rion"]:
		SaveData.free_hero(id)


func after_all() -> void:
	SaveData.reset_progress()
	Settings.impossible_plus = 0
	Settings.difficulty = "normal"


func test_random_names_no_hero_until_the_arrows_pick_one() -> void:
	var lobby := _lobby()
	lobby.select("orrin")
	lobby.random_hero = true
	lobby.select("orrin")
	assert_eq(_label(lobby, "hero_name"), "Random")
	assert_null(lobby.specialty_spot, "nor a specialty")
	assert_eq(lobby.start_spots.size(), 0, "nor what one starts with")
	lobby._step("hero", 1)
	assert_false(lobby.random_hero, "an arrow leaves Random")
	assert_eq(_label(lobby, "hero_name"), String(HeroData.find(lobby.selected_id)["name"]))


func test_a_long_impossible_plus_text_stays_under_the_war_machines() -> void:
	DebugConsole.execute("impossible_plus 20")
	var lobby := _lobby()
	var details: Label = lobby.find_child("difficulty_details", true, false)
	assert_string_contains(details.text, "\n\n", "with the room to itself, an empty line under the name")
	SaveData.set_war_machine_option("ballista", "in_new_run", true)
	SaveData.add_war_machine("ballista", {})
	lobby.select("orrin")
	var row: Control = lobby.machine_spots["ballista"]
	assert_true(row.visible)
	assert_gte(details.position.y, row.position.y + row.size.y, "it starts under the row")
	assert_lte(details.position.y + details.get_minimum_size().y, lobby.DIFFICULTY_BOTTOM + 1.0, "and ends in its box")
	for line: String in lobby.difficulty_lines("impossible"):
		assert_string_contains(details.text, line, "no line is left out")


func _lobby() -> Control:
	return add_child_autofree(load("res://ui/hero_select.tscn").instantiate())


func _label(lobby: Control, id: String) -> String:
	return (lobby.find_child(id, true, false) as Label).text
