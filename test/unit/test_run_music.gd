extends GutTest
## The run's music (RunMusic) ends with the run, and the next screen's plays on.


## main.gd without its start, which claims the save and opens the menu.
class QuietMain:
	extends "res://scripts/main.gd"

	func _ready() -> void:
		add_child(_importer)
		add_child(_installer)


## Falls silent as it leaves the tree, as Run does (Run._exit_tree).
class LeavingRun:
	extends Node

	func _exit_tree() -> void:
		var music := RunMusic.new(null)
		music.stop()
		music.free()


func after_each() -> void:
	SaveData.reset_towns_unlocked()
	SaveData.reset_heroes_freed()
	AudioDB.stop_jingle()
	AudioDB.stop_music_layer()
	AudioDB.play_music("")


func test_nothing_of_the_run_plays_on_after_it() -> void:
	var music: RunMusic = autofree(RunMusic.new(null))
	AudioDB.play_playlist(["music/grass"], 2.0, 1)
	if AudioDB._music.stream == null:
		pending("no terrain music in this project's art")
		return
	# Riding onto snow, by the castle, as a jingle plays.
	AudioDB.play_playlist(["music/snow"], 2.0, 1, 2.0)
	AudioDB.play_music_layer("music/boss", 0.8)
	AudioDB.play_jingle_over("music/victory", -12.0, 0.5)
	assert_true(AudioDB._music.playing and AudioDB._music_out.playing and AudioDB._layer.playing)
	music.stop()
	for player: AudioStreamPlayer in [AudioDB._music, AudioDB._music_out, AudioDB._layer, AudioDB._jingle]:
		assert_false(player.playing)
	assert_true(AudioDB._playlist.is_empty(), "and no next track")


func test_new_game_after_a_run_has_the_menus_music() -> void:
	SaveData.unlock_town("castle")
	SaveData.free_hero("adelaide")
	var main := QuietMain.new()
	add_child(main)
	for screen: Callable in [main._show_lobby, main._show_town_pick, main._show_hero_pick.bind("castle")]:
		main._show(LeavingRun.new())
		AudioDB.play_music("")
		screen.call()
		assert_eq(AudioDB._music_id, "music/main_menu", screen.get_method())
	main.queue_free()
	await wait_process_frames(1)
