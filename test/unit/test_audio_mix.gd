extends GutTest
## AudioMix: sounds layered by a recipe, as the Prison's jingle is made from the game's pieces.

const RATE := 44100


# A second of steady sound at one level, so where it lands in a mix can be read back.
func _tone(level: float) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(RATE * 2)
	for i in RATE:
		data.encode_s16(i * 2, int(level * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = data
	return wav


# How loud the mix is at a moment, 0 to 1, from its left channel.
func _level_at(wav: AudioStreamWAV, seconds: float) -> float:
	return absf(wav.data.decode_s16(int(seconds * wav.mix_rate) * 4) / 32767.0)


func test_layers_land_where_the_recipe_puts_them() -> void:
	var sources := {"a": _tone(0.5), "b": _tone(0.5)}
	var recipe := {"length": 3.0, "peak": 0.8, "layers": [
		{"id": "a", "at": 0.0, "until": 0.5},
		{"id": "b", "at": 2.0, "volume": 0.5}]}
	var wav := AudioMix.render(recipe, func(id: String) -> AudioStream: return sources.get(id))
	assert_almost_eq(wav.get_length(), 3.0, 0.01)
	assert_almost_eq(_level_at(wav, 0.25), 0.8, 0.02, "the loudest layer is scaled to the peak")
	assert_almost_eq(_level_at(wav, 1.0), 0.0, 0.01, "silence between the layers")
	assert_almost_eq(_level_at(wav, 2.5), 0.4, 0.02, "half as loud")


func test_a_missing_sound_is_left_out() -> void:
	var recipe := {"length": 1.0, "layers": [{"id": "gone"}]}
	assert_null(AudioMix.render(recipe, func(_id: String) -> AudioStream: return null))


func test_the_prison_jingle_is_mixed_from_the_game_pieces() -> void:
	var mixes: Dictionary = JsonFile.load_field("res://data/balance.json", "audio")["mixes"]
	var jingle: Dictionary = mixes["music/prison/jingle_a"]
	assert_eq(jingle["layers"].map(func(layer: Dictionary) -> String: return layer["id"]),
		["music/prison/leprechaun", "music/prison/win_battle", "sfx/prison/treasure"])
	for entry: Dictionary in MapObjectManager.find("prison")["effect"]["jingles"]:
		assert_true(mixes.has(entry["music"]), "%s is built from the pieces" % entry["music"])
