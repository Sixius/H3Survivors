extends GutTest
## When a background import finishes: the music goes on and the main menu stays
## up, with New Game on again (main.gd's _on_import_finished).

const MAIN_MENU := preload("res://ui/main_menu.tscn")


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
