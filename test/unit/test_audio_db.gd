extends GutTest
## AudioDB's music: what a jingle, a crossfade and a slowed game do to it. The
## tracks are silent ones of the test's own, so no imported music is needed.

const SECONDS := 20.0
const IDS: Array[String] = ["music/test_a", "music/test_b", "music/test_c"]


func before_each() -> void:
	for id in IDS:
		AudioDB._streams[id] = _silence()


func after_each() -> void:
	Engine.time_scale = 1.0
	AudioDB.stop_jingle()
	AudioDB.stop_music_layer()
	AudioDB.play_music("")
	for id in IDS:
		AudioDB._streams.erase(id)


# A silent track, longer than any fade here.
func _silence() -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(int(SECONDS) * 8000 * 2)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 8000
	wav.data = data
	return wav


func test_the_same_track_goes_on_after_a_jingle() -> void:
	AudioDB.play_playlist(["music/test_a", "music/test_b"], 1.0, 1)
	var id := AudioDB._music_id
	AudioDB.play_jingle("music/test_c")
	assert_true(AudioDB._music.stream_paused, "the music waits")
	# It ends by itself: it no longer plays, a moment before it says so.
	AudioDB._jingle.stop()
	AudioDB._process(0.01)
	assert_eq(AudioDB._music_id, id, "no next track meanwhile")
	AudioDB._jingle.finished.emit()
	AudioDB._process(0.01)
	assert_true(AudioDB._music.playing, "the music goes on")
	assert_eq(AudioDB._music_id, id)


func test_the_music_stays_silent_after_a_jingle_that_holds_it() -> void:
	AudioDB.play_playlist(["music/test_a", "music/test_b"], 1.0, 1)
	var id := AudioDB._music_id
	AudioDB.play_jingle("music/test_c", true, true)
	AudioDB._jingle.stop()
	AudioDB._jingle.finished.emit()
	AudioDB._process(0.01)
	assert_true(AudioDB._music.stream_paused, "silent until stop_jingle")
	assert_eq(AudioDB._music_id, id, "no next track meanwhile")
	AudioDB.stop_jingle()
	assert_false(AudioDB._music.stream_paused, "then the music goes on")
	assert_eq(AudioDB._music_id, id)
	AudioDB.play_jingle("music/test_c")
	AudioDB._jingle.finished.emit()
	assert_false(AudioDB._music.stream_paused, "the next jingle holds nothing")


func test_a_jingle_over_the_music_leaves_it_playing() -> void:
	AudioDB.play_playlist(["music/test_a"], 1.0, 1)
	AudioDB.play_jingle_over("music/test_c", -12.0, 0.5)
	assert_true(AudioDB._music.playing and AudioDB._jingle.playing)
	AudioDB._process(0.5)
	assert_almost_eq(AudioDB.music_dip_db(), -12.0, 0.01)


func test_sound_keeps_real_time_while_the_game_is_slowed() -> void:
	Engine.time_scale = 0.2
	var before := AudioDB._time
	# A frame of 0.1 s is told as 0.02 s.
	AudioDB._process(0.02)
	assert_almost_eq(AudioDB._time - before, 0.1, 0.0001)


func test_a_layer_loops_or_plays_once_as_asked() -> void:
	AudioDB.play_music_layer("music/test_a")
	var looped := AudioDB._layer.stream as AudioStreamWAV
	assert_eq(looped.loop_mode, AudioStreamWAV.LOOP_FORWARD)
	assert_eq(looped.loop_end, int(SECONDS) * 8000, "from end to end")
	AudioDB.play_music_layer("music/test_b", 0.0, false)
	assert_eq((AudioDB._layer.stream as AudioStreamWAV).loop_mode, AudioStreamWAV.LOOP_DISABLED, "the boss tune")
	assert_eq((AudioDB._streams["music/test_a"] as AudioStreamWAV).loop_mode, AudioStreamWAV.LOOP_DISABLED,
			"the kept sound is left alone")


func test_a_crossfade_cut_short_goes_on_from_its_loudness() -> void:
	AudioDB.play_playlist(["music/test_a"], 2.0, 1)
	AudioDB.play_playlist(["music/test_b"], 2.0, 1, 2.0)
	AudioDB._process(1.0)
	var halfway := AudioDB._music.volume_db
	assert_lt(halfway, -1.0, "still fading in")
	AudioDB.play_playlist(["music/test_c"], 2.0, 1, 2.0)
	assert_almost_eq(AudioDB._music_out.volume_db, halfway, 0.01, "no jump up as it starts to fade out")


func test_a_layer_says_while_it_fades_out() -> void:
	AudioDB.play_music_layer("music/test_a")
	assert_false(AudioDB.music_layer_fading())
	AudioDB.stop_music_layer(1.0)
	assert_true(AudioDB.music_layer_fading())
	AudioDB._process(1.1)
	assert_false(AudioDB.music_layer_fading(), "silent now")


func test_the_places_loops_wait_while_the_game_is_paused() -> void:
	AudioDB.set_ambient({"music/test_a": 0.5})
	var player := AudioDB._ambient["music/test_a"]
	assert_true(player.playing)
	get_tree().paused = true
	AudioDB._process(0.01)
	assert_true(player.stream_paused, "quiet while paused")
	get_tree().paused = false
	AudioDB._process(0.01)
	assert_true(player.playing, "and on again")
	AudioDB.set_ambient({})


func test_each_ending_has_its_music_and_a_retreat_none() -> void:
	var music: RunMusic = autofree(RunMusic.new(null))
	for result: String in ["victory", "defeat", "retreat"]:
		AudioDB._streams["music/" + result] = _silence()
		AudioDB.play_music("music/test_a")
		music.play_ending(result)
		var ends := result != "retreat"
		assert_eq(AudioDB.jingle_playing(), ends, result)
		assert_eq(AudioDB._music.playing, not ends, "%s: the battle music" % result)
		AudioDB.stop_jingle()
		AudioDB._streams.erase("music/" + result)
