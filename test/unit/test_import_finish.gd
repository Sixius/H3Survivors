extends GutTest
## When a background import finishes: the music goes on and the main menu stays
## up, with New Game on again (main.gd's _on_import_finished).

const MAIN_MENU := preload("res://ui/main_menu.tscn")


## Any screen but the main menu, with a signal the run and the menu share.
class OtherScreen extends Node:
	signal new_game_requested


func after_each() -> void:
	AudioDB.clear_cache()


func test_the_music_goes_on_when_sounds_are_read_afresh() -> void:
	AudioDB.play_music("music/main_menu")
	if AudioDB._music.stream == null:
		pass_test("no main menu music in this project's art")
		return
	assert_true(AudioDB._music.playing)
	AudioDB.clear_cache(true)
	assert_true(AudioDB._music.playing, "kept playing")
	assert_eq(AudioDB._music_id, "music/main_menu")
	assert_true(AudioDB._streams.is_empty(), "what plays next is read afresh")
	AudioDB.clear_cache()
	assert_false(AudioDB._music.playing, "a plain clear still stops it")


func test_the_menu_turns_new_game_on_without_being_built_again() -> void:
	var menu: Control = autofree(MAIN_MENU.instantiate())
	menu.needs_import = false
	menu.importing = true
	add_child(menu)
	assert_true(menu._buttons["new_game"].disabled, "off while importing")
	menu.import_finished()
	assert_false(menu._buttons["new_game"].disabled)
	assert_false(menu.importing)


func test_an_import_that_ends_leaves_a_run_alone() -> void:
	var main: Node = autofree(load("res://scripts/main.gd").new())
	var screen := OtherScreen.new()
	main._screen = screen
	main.add_child(screen)
	main._on_import_finished()
	assert_eq(main._screen, screen, "finished")
	main._on_import_failed("no space")
	assert_eq(main._screen, screen, "failed")
	assert_string_contains(main._import_error, "no space")
	main._show_main_menu()
	assert_true(main._screen is Control and main._screen.message.contains("no space"), "told where the menu would come up")
	assert_eq(main._import_error, "", "once")


func test_the_keyboard_reaches_new_game_again() -> void:
	SaveData.unlock_town("castle")
	var menu: Control = autofree(MAIN_MENU.instantiate())
	menu.needs_import = false
	menu.importing = true
	add_child(menu)
	menu.import_finished()
	var towns: Control = menu._buttons["towns"]
	assert_eq(towns.get_node(towns.focus_neighbor_top), menu._buttons["new_game"])
	SaveData.reset_progress()
