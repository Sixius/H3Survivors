class_name AudioMix
extends RefCounted
## Builds one sound from a recipe of other sounds laid over each other in time
## (balance.json audio.mixes). The Prison's jingle is made this way from the
## game's own music, so the importer only copies the pieces and nothing of the
## game's sound is committed.

const DEFAULT_PEAK := 0.95


## sources(id) gives the AudioStream for a layer's id, or null. Layers without a
## sound are left out; null when none has one.
static func render(recipe: Dictionary, sources: Callable) -> AudioStreamWAV:
	var rate := int(AudioServer.get_mix_rate())
	var out := PackedVector2Array()
	out.resize(int(recipe["length"] * rate))
	var any := false
	for layer: Dictionary in recipe["layers"]:
		var source: AudioStream = sources.call(layer["id"])
		if source != null:
			_add_layer(out, layer, source, rate)
			any = true
	if not any:
		return null
	return _to_wav(out, rate, recipe.get("peak", DEFAULT_PEAK))


# Mixes one layer into out: from its "at" second to its "until" (or the end),
# starting "from" seconds into its sound, shifted "pitch" semitones, at
# "volume", with smooth (cosine) fades in and out.
static func _add_layer(out: PackedVector2Array, layer: Dictionary, source: AudioStream, rate: int) -> void:
	var start := int(layer.get("at", 0.0) * rate)
	var end := out.size()
	if layer.has("until"):
		end = mini(end, int(layer["until"] * rate))
	if end <= start:
		return
	var stream: AudioStream = source.duplicate()
	if "loop" in stream:
		stream.set("loop", layer.get("loop", false))
	var playback: AudioStreamPlayback = stream.instantiate_playback()
	playback.start(layer.get("from", 0.0))
	# Read past the end of a sound that doesn't loop, the playback gives silence.
	var frames: PackedVector2Array = playback.mix_audio(pow(2.0, layer.get("pitch", 0.0) / 12.0), end - start)
	var volume: float = layer.get("volume", 1.0)
	var fade_in := int(layer.get("fade_in", 0.0) * rate)
	var fade_out := int(layer.get("fade_out", 0.0) * rate)
	var count := frames.size()
	for i in count:
		var gain := volume
		if i < fade_in:
			gain *= 0.5 - 0.5 * cos(PI * i / fade_in)
		var left := count - 1 - i
		if left < fade_out:
			gain *= 0.5 - 0.5 * cos(PI * left / fade_out)
		out[start + i] += frames[i] * gain


# Turns the mixed samples into a 16-bit stereo WAV, scaled so its loudest
# sample reaches peak (a share of full scale) and nothing clips.
static func _to_wav(samples: PackedVector2Array, rate: int, peak: float) -> AudioStreamWAV:
	var loudest := 0.0
	for frame in samples:
		loudest = maxf(loudest, maxf(absf(frame.x), absf(frame.y)))
	var scale := peak / loudest if loudest > 0.0 else 1.0
	var data := PackedByteArray()
	data.resize(samples.size() * 4)
	for i in samples.size():
		var frame := samples[i] * scale
		data.encode_s16(i * 4, int(clampf(frame.x, -1.0, 1.0) * 32767.0))
		data.encode_s16(i * 4 + 2, int(clampf(frame.y, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.stereo = true
	wav.mix_rate = rate
	wav.data = data
	return wav
