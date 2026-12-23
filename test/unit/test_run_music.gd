extends GutTest
## The run's music (RunMusic) ends with the run.


func after_each() -> void:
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
