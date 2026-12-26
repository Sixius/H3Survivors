extends Node
## Plays "sfx/<id>" and "music/<id>" from assets/imported/ (see AssetDB.imported_root()), then
## assets/audio/ (the project's own sound), then assets/placeholder/. An id under
## audio.mixes in balance.json is built from other sounds instead (AudioMix).
## An id with no file is silently ignored.
##
## Sound effects are voice limited, so that hundreds of creatures dying at once
## don't pile up into noise. The limits are in balance.json under "audio".

const EXTENSIONS: Array[String] = [".ogg", ".wav", ".mp3"]
const BALANCE_PATH := "res://data/balance.json"
const MUSIC_BUS := "Music"
const EFFECTS_BUS := "Effects"

var log_requests := false
## Whether the game's window is in the background (lost the focus).
var away := false

var _streams: Dictionary[String, AudioStream] = {}
var _sfx: Array[AudioStreamPlayer] = []
## Per voice: {id, started, ends}, in the seconds of _time.
var _playing: Array[Dictionary] = []
var _last_started: Dictionary[String, float] = {}
var _roots: Array[String] = [AssetDB.imported_root(), "res://assets/audio/", "res://assets/placeholder/"]
## Not GameClock: menu sounds must keep working while the game is paused.
var _time := 0.0
var _max_same := 1
var _min_gap := 0.0
var _repeat_quieter_db := 0.0
## Id prefix -> most voices all ids with that prefix may use together.
var _groups: Dictionary = {}
## Id -> recipe of a sound built from other sounds (AudioMix).
var _mixes: Dictionary = {}
## audio.busy in balance.json: kinds of sound that turn down when they come
## often, each its ids and/or an id prefix.
var _busy: Array = []
## Per entry of _busy, when its sounds last started, oldest first.
var _busy_starts: Array[Array] = []
## audio.rapid_fade in balance.json: battle sounds (spells, attacks, shots,
## hits) started in quick succession each play a little quieter, down to
## "lowest"; after a pause they come back up slowly to "start". Only while
## Settings.rapid_sounds_quieter is on; back at "start" each new run.
var _fade_rules: Dictionary = {}
## The fade's volume now, as a share of full (1 = unchanged).
var _fade_level := 1.0
## When a faded sound last started, in the seconds of _time; -INF before any.
var _fade_last := -INF
var _music := AudioStreamPlayer.new()
var _music_id := ""
## The track a playlist is fading out of, and how loud it was (0 to 1) when the
## crossfade began: less than 1 when it was itself still fading in.
var _music_out := AudioStreamPlayer.new()
var _out_level := 1.0
## Ids of a playlist, in this round's order; empty when single music plays.
var _playlist: Array[String] = []
var _playlist_tracks: Array[String] = []
var _playlist_index := -1
var _fade_seconds := 0.0
## Seconds left of the crossfade under way, 0 when none.
var _fade_left := 0.0
## Seconds the crossfade under way takes in all.
var _fade_total := 0.0
## How far the crossfade has come, 0 to 1; 1 when none is under way.
var _fade_t := 1.0
## The playlist's shuffles come from hashing these, not from Rng, so music,
## which follows real time, never shifts the run's dice.
var _shuffle_seed := 0
var _shuffle_round_count := 0
## A short piece played once over the music, which waits for it, or plays on
## quieter while it does (_duck).
var _jingle := AudioStreamPlayer.new()
## The music is paused for a jingle, until stop_jingle. Not asked of _jingle: it
## stops a moment before it says so, with the music still paused.
var _waiting := false
## It waits on after the jingle's end too, until stop_jingle (play_jingle's hold).
var _held := false
## How far the music is turned down now, 0 to 1 of _duck_db, and where it is going.
var _duck := 0.0
var _duck_target := 0.0
var _duck_db := 0.0
var _duck_seconds := 0.0
## A track played over the music, which goes on under it (the siege
## theme over the combat playlist), fading in and out on its own.
var _layer := AudioStreamPlayer.new()
var _layer_id := ""
## Its loudness, 0 to 1, where it is going, and the seconds a whole fade takes.
var _layer_level := 0.0
var _layer_target := 0.0
var _layer_seconds := 0.0
## Ambient loops now playing: sound id -> its player (set_ambient).
var _ambient: Dictionary[String, AudioStreamPlayer] = {}
## The Hero's hoofbeats: one loop at a time, swapped as the ground changes
## (set_ride). Its id, its share of full volume, how far it has faded in (0 to
## 1), whether it is wanted now, and the seconds a whole fade takes.
var _ride := AudioStreamPlayer.new()
var _ride_id := ""
var _ride_volume := 0.0
var _ride_level := 0.0
var _ride_wanted := false
var _ride_seconds := 0.0


# Reads the rules, then makes the buses and every player: the voices that play the
# effects, and those for music, jingles, a layer over the music and the hoofbeats.
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var rules: Variant = JsonFile.load_field(BALANCE_PATH, "audio")
	if not rules is Dictionary:
		rules = {}
	_max_same = int(rules.get("max_same_sound", _max_same))
	_min_gap = rules.get("min_gap", _min_gap)
	_repeat_quieter_db = rules.get("repeat_quieter_db", _repeat_quieter_db)
	_groups = rules.get("groups", {})
	_mixes = rules.get("mixes", {})
	_busy = rules.get("busy", [])
	for entry: Variant in _busy:
		_busy_starts.append([])
	_fade_rules = rules.get("rapid_fade", {})
	reset_rapid_fade()
	Events.run_started.connect(func(_hero_id: String, _difficulty: String) -> void: reset_rapid_fade())
	_add_bus(MUSIC_BUS)
	_add_bus(EFFECTS_BUS)
	for i in int(rules.get("voices", 12)):
		var player := AudioStreamPlayer.new()
		player.bus = EFFECTS_BUS
		add_child(player)
		_sfx.append(player)
		_playing.append({"id": "", "started": 0.0, "ends": 0.0})
	_music.bus = MUSIC_BUS
	add_child(_music)
	_music_out.bus = MUSIC_BUS
	add_child(_music_out)
	_jingle.bus = MUSIC_BUS
	add_child(_jingle)
	_layer.bus = MUSIC_BUS
	add_child(_layer)
	_ride.bus = EFFECTS_BUS
	add_child(_ride)
	_jingle.finished.connect(_on_jingle_finished)
	Settings.changed.connect(apply_volumes)
	apply_volumes()
	# Safety net: whatever still adds up is held below full scale instead of clipping.
	AudioServer.add_bus_effect(0, AudioEffectHardLimiter.new())


## Puts the volume settings on the buses. Silent while muted, or while the
## window is in the background with Settings.mute_on_focus_loss.
func apply_volumes() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(Settings.master_volume / 100.0))
	AudioServer.set_bus_mute(0, Settings.muted or (away and Settings.mute_on_focus_loss))
	for entry: Array in [[MUSIC_BUS, Settings.music_volume], [EFFECTS_BUS, Settings.effects_volume]]:
		var bus := AudioServer.get_bus_index(entry[0])
		AudioServer.set_bus_volume_db(bus, linear_to_db(entry[1] / 100.0))


# The window losing or getting back the focus mutes or unmutes the game.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		away = what == NOTIFICATION_APPLICATION_FOCUS_OUT
		apply_volumes()


# Makes an audio bus with that name, feeding the Master bus, unless one exists.
func _add_bus(bus_name: String) -> void:
	if AudioServer.get_bus_index(bus_name) < 0:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, bus_name)
		AudioServer.set_bus_send(AudioServer.bus_count - 1, &"Master")


# Every frame: eases the jingle dip, the layer and the rapid fade, and moves
# the playlist on (crossfading, or starting the next track near a track's end).
# While a jingle plays with the music paused, the music's fades wait for it.
func _process(delta: float) -> void:
	# Sound plays in real time, also while the game is slowed (the Hero's fall).
	delta /= maxf(Engine.time_scale, 0.01)
	_time += delta
	_follow_duck(delta)
	_follow_layer(delta)
	_follow_ride(delta)
	_hush_ambient(get_tree().paused)
	_rise_rapid_fade(delta)
	if _waiting:
		return
	if _fade_left > 0.0:
		_fade_left = maxf(_fade_left - delta, 0.0)
		_set_fade(1.0 - _fade_left / _fade_total)
	elif not _playlist.is_empty():
		_advance_playlist()


## Dropped silently when the same sound has only just started, or enough of it
## (or of its group) is already playing.
func play_sfx(id: String) -> void:
	var stream := _request(id)
	if stream != null:
		_start_voice(id, stream)


## The ambient loops to play, as {sound id: share of full volume}, on the
## effects bus: each id loops on its own player, made the first time it is
## asked for and stopped once it is left out. {} stops them all. Quiet while the
## game is paused.
func set_ambient(levels: Dictionary) -> void:
	for id: String in _ambient.keys():
		if not levels.has(id) or float(levels[id]) <= 0.0:
			_ambient[id].queue_free()
			_ambient.erase(id)
	for id: String in levels:
		var level := float(levels[id])
		if level <= 0.0:
			continue
		if not _ambient.has(id):
			var stream := _copy(_request(id), true)
			if stream == null:
				continue
			var player := AudioStreamPlayer.new()
			player.bus = EFFECTS_BUS
			player.stream = stream
			add_child(player)
			_ambient[id] = player
			player.volume_db = linear_to_db(level)
			player.play()
		_ambient[id].volume_db = linear_to_db(level)


# The ambient loops wait while the game is paused, and go on where they were.
func _hush_ambient(paused: bool) -> void:
	for player: AudioStreamPlayer in _ambient.values():
		player.stream_paused = paused


## The ambient loops playing, as {sound id: share of full volume}.
func ambient_levels() -> Dictionary:
	var levels := {}
	for id: String in _ambient:
		levels[id] = db_to_linear(_ambient[id].volume_db)
	return levels


## The loop of the Hero riding, at a share of full volume on the effects bus;
## "" for standing still. It fades in and out over fade_seconds, and another id
## takes over at the same point of its beat. Quiet while the game is paused.
func set_ride(id: String, volume := 0.0, fade_seconds := 0.0) -> void:
	_ride_seconds = fade_seconds
	_ride_wanted = id != ""
	if not _ride_wanted:
		return
	_ride_volume = volume
	if id == _ride_id:
		return
	var beat := 0.0
	if _ride.playing:
		beat = fmod(_ride.get_playback_position() / _ride.stream.get_length(), 1.0)
	_ride_id = id
	_ride.stream = _copy(_request(id), true)
	if _ride.stream != null and _ride_level > 0.0:
		_ride.play(beat * _ride.stream.get_length())


## The id of the hoofbeats heard now, "" for none.
func ride() -> String:
	return _ride_id if _ride.playing else ""


# Eases the hoofbeats in while the Hero rides and out once they stand or the
# game is paused, then stops them.
func _follow_ride(delta: float) -> void:
	var target := 1.0 if _ride_wanted and not get_tree().paused else 0.0
	if _ride_level == target:
		return
	_ride_level = move_toward(_ride_level, target, delta / _ride_seconds if _ride_seconds > 0.0 else 1.0)
	if _ride_level <= 0.0:
		_ride.stop()
		return
	_ride.volume_db = linear_to_db(maxf(_ride_level * _ride_volume, 0.0001))
	if not _ride.playing and _ride.stream != null:
		_ride.play()


# A copy of the sound that loops end to end or plays once, whatever kind of file
# it is, leaving the one kept in _streams alone. null for none.
static func _copy(stream: AudioStream, loops: bool) -> AudioStream:
	if stream == null:
		return null
	var copy: AudioStream = stream.duplicate()
	if copy is AudioStreamWAV:
		var wav := copy as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD if loops else AudioStreamWAV.LOOP_DISABLED
		wav.loop_begin = 0
		wav.loop_end = roundi(wav.get_length() * wav.mix_rate)
	elif copy is AudioStreamOggVorbis:
		(copy as AudioStreamOggVorbis).loop = loops
	elif copy is AudioStreamMP3:
		(copy as AudioStreamMP3).loop = loops
	return copy


## Asking for the track that is already playing leaves it running. With
## fade_seconds, it crossfades from whatever plays now, as a playlist does.
func play_music(id: String, fade_seconds := 0.0) -> void:
	var stream := _request(id)
	if id == _music_id and _music.playing and _playlist.is_empty():
		return
	var fading := fade_seconds > 0.0 and _music.playing and stream != null
	_stop_playlist(fading)
	_music_id = id
	if stream == null:
		_music.stop()
		return
	stream = _copy(stream, true)
	if fading:
		_swap_in(stream, fade_seconds)
	else:
		_music.stop()
		_music.stream = stream
		_music.play()


## Plays the ids one after another without end, each to its end, crossfading
## over fade_seconds into the next. The order is shuffled from seed, and again
## each round, never the same track twice in a row. Asking for the playlist that
## is already playing leaves it running. With fade_in, the first track
## crossfades from whatever plays now.
func play_playlist(ids: Array, fade_seconds: float, seed: int, fade_in := 0.0) -> void:
	var tracks: Array[String] = []
	tracks.assign(ids)
	if tracks.is_empty():
		play_music("")
		return
	if tracks == _playlist_tracks and _music.playing:
		return
	var fading := fade_in > 0.0 and _music.playing
	_stop_playlist(fading)
	if not fading:
		_music.stop()
	_playlist_tracks = tracks
	_fade_seconds = fade_seconds
	_shuffle_seed = seed
	_shuffle_round_count = 0
	_shuffle_round("")
	_next_track(fade_in if fading else 0.0)


## Plays a music id over the music, which plays on under it, fading in over
## fade_seconds: again and again, or with loops off once. Asking for the one
## already playing brings it back up.
func play_music_layer(id: String, fade_seconds := 0.0, loops := true) -> void:
	if id != _layer_id or not _layer.playing:
		var stream := _copy(_request(id), loops)
		if stream == null:
			stop_music_layer()
			return
		_layer_id = id
		_layer.stream = stream
		_layer_level = 0.0 if fade_seconds > 0.0 else 1.0
		_layer.play()
	_layer_target = 1.0
	_layer_seconds = fade_seconds
	_apply_layer_volume()


## Fades the track played over the music out over fade_seconds, then stops it.
func stop_music_layer(fade_seconds := 0.0) -> void:
	_layer_target = 0.0
	_layer_seconds = fade_seconds
	if fade_seconds <= 0.0:
		_layer_level = 0.0
		_layer.stop()
		_layer_id = ""


## Whether the track played over the music is still fading out.
func music_layer_fading() -> bool:
	return _layer.playing and _layer_target <= 0.0


## The id of the track played over the music, "" when none is.
func music_layer() -> String:
	return _layer_id if _layer.playing and _layer_target > 0.0 else ""


## Plays a music id once while the music waits, then the music goes on.
## Returns its length in seconds, or 0 when there is no such file. With
## on_effects it plays at the effects' volume, not the music's: the Prison's
## jingle, part of its show. With hold the music stays
## silent after the jingle too, until stop_jingle.
func play_jingle(id: String, on_effects := false, hold := false) -> float:
	var stream := _copy(_request(id), false)
	if stream == null:
		return 0.0
	_jingle.bus = EFFECTS_BUS if on_effects else MUSIC_BUS
	_waiting = true
	_held = hold
	_duck_target = 0.0
	_music.stream_paused = true
	_music_out.stream_paused = true
	_layer.stream_paused = true
	_jingle.stream = stream
	_jingle.play()
	return stream.get_length()


## Plays a music id once over the music, which plays on turned down by dip_db
## (eased over fade_seconds each way) and comes back up when it ends. Returns
## its length in seconds, or 0 when there is no such file.
func play_jingle_over(id: String, dip_db: float, fade_seconds: float) -> float:
	var stream := _copy(_request(id), false)
	if stream == null:
		return 0.0
	_music.stream_paused = false
	_music_out.stream_paused = false
	_layer.stream_paused = false
	_jingle.bus = MUSIC_BUS
	_waiting = false
	_held = false
	_duck_db = dip_db
	_duck_seconds = fade_seconds
	_duck_target = 1.0
	_jingle.stream = stream
	_jingle.play()
	return stream.get_length()


## Ends the jingle early, if one plays, and lets the music go on.
func stop_jingle() -> void:
	_jingle.stop()
	_music.stream_paused = false
	_music_out.stream_paused = false
	_layer.stream_paused = false
	_waiting = false
	_held = false
	_duck_target = 0.0


# A jingle has played to its end: the music goes on, unless it is held.
func _on_jingle_finished() -> void:
	if not _held:
		stop_jingle()


## How far the music is turned down now, in decibels (0 when it isn't).
func music_dip_db() -> float:
	return _duck * _duck_db


## True while a jingle plays.
func jingle_playing() -> bool:
	return _jingle.playing


## How many sound effect voices are busy with ids that start with prefix.
func voices_playing(prefix := "") -> int:
	var count := 0
	for voice in _playing:
		if voice["ends"] > _time and voice["id"].begins_with(prefix):
			count += 1
	return count


## The volume, as a share of full, that battle sounds play at now: 1 while
## Settings.rapid_sounds_quieter is off.
func rapid_fade_level() -> float:
	return _fade_level if Settings.rapid_sounds_quieter and not _fade_rules.is_empty() else 1.0


## Puts the fade back at its start, as at a new run.
func reset_rapid_fade() -> void:
	_fade_level = float(_fade_rules.get("start", 1.0))
	_fade_last = -INF


## Looks for the player's import where AssetDB.imported_root() now says, as
## after GameFolder.begin_install() has moved it into the new install. keep_loaded
## keeps what is loaded and playing, for the same sounds in another place (as once packed).
func refresh_roots(keep_loaded := false) -> void:
	if _roots[0] != AssetDB.imported_root():
		_roots[0] = AssetDB.imported_root()
		if not keep_loaded:
			clear_cache()


## Forgets the loaded files, so newly imported sounds are picked up, and stops the
## music and loops. keep_playing: what plays goes on (the music, its playlist, a
## jingle), as after an import; what plays next is read afresh.
func clear_cache(keep_playing := false) -> void:
	_streams.clear()
	_last_started.clear()
	if keep_playing:
		return
	_stop_playlist()
	_music.stop()
	_music_id = ""
	stop_music_layer()
	stop_jingle()
	set_ambient({})
	_ride.stop()
	_ride_id = ""
	_ride_level = 0.0


# Starts the next track once this one is within the crossfade time of its end,
# or has already stopped.
func _advance_playlist() -> void:
	if _music.stream == null:
		return
	var left := _music.stream.get_length() - _music.get_playback_position()
	if not _music.playing or left <= _fade_seconds:
		_next_track(_fade_seconds)


# Equal power, so the crossfade doesn't dip in loudness halfway.
func _set_fade(t: float) -> void:
	_fade_t = t
	if t >= 1.0:
		_music_out.stop()
	_apply_music_volume()


# Fades the layer track towards its target loudness, stopping it at silence.
func _follow_layer(delta: float) -> void:
	if not _layer.playing:
		return
	# Told to fade out before it was heard at all: it stops, not plays on unheard.
	var silent := _layer_level <= 0.0 and _layer_target <= 0.0
	if not silent and is_equal_approx(_layer_level, _layer_target):
		return
	var step := delta / _layer_seconds if _layer_seconds > 0.0 else 1.0
	_layer_level = move_toward(_layer_level, _layer_target, step)
	if _layer_level <= 0.0 and _layer_target <= 0.0:
		_layer.stop()
		_layer_id = ""
		return
	_apply_layer_volume()


# Equal-power curve as for the crossfade; never quite silent, as -inf dB would
# be. The jingle's dip turns the layer down along with the music.
func _apply_layer_volume() -> void:
	_layer.volume_db = linear_to_db(maxf(sin(_layer_level * PI / 2.0), 0.0001)) + music_dip_db()


# The incoming track rises on a sine curve while the outgoing one falls on a
# cosine, so together they stay equally loud through the crossfade.
func _apply_music_volume() -> void:
	var dip := music_dip_db()
	_music.volume_db = linear_to_db(_music_level()) + dip
	_music_out.volume_db = linear_to_db(cos(_fade_t * PI / 2.0) * _out_level) + dip


# How loud the music is through the crossfade, 0 to 1, the dip aside.
func _music_level() -> float:
	return 1.0 if _fade_t >= 1.0 else sin(_fade_t * PI / 2.0)


# Eases the dip under a jingle towards where it is going.
func _follow_duck(delta: float) -> void:
	if _duck == _duck_target:
		return
	var step := delta / _duck_seconds if _duck_seconds > 0.0 else 1.0
	_duck = move_toward(_duck, _duck_target, step)
	_apply_music_volume()
	_apply_layer_volume()


# The players swap, so the old track fades out on its own player while stream
# comes in over fade_seconds (at once with 0 or nothing playing).
func _swap_in(stream: AudioStream, fade_seconds: float) -> void:
	_out_level = _music_level()
	var old := _music
	_music = _music_out
	_music_out = old
	_music.stream = stream
	_music.play()
	if fade_seconds > 0.0 and _music_out.playing:
		_fade_total = fade_seconds
		_fade_left = fade_seconds
		_set_fade(0.0)
	else:
		_fade_left = 0.0
		_set_fade(1.0)


# Moves to the next track of the playlist, reshuffling at the end of a round.
func _next_track(fade_seconds: float) -> void:
	# Tracks with no file are skipped; with none at all there is silence.
	for _attempt in _playlist.size():
		_playlist_index += 1
		if _playlist_index >= _playlist.size():
			_shuffle_round(_playlist.back())
			_playlist_index = 0
		var id := _playlist[_playlist_index]
		var stream := _copy(_request(id), false)
		if stream == null:
			continue
		_music_id = id
		_swap_in(stream, fade_seconds)
		return
	_stop_playlist()
	_music.stop()


# A fresh order for the playlist (a Fisher-Yates shuffle driven by hashes, so
# the same seed gives the same order). If the new round would start with the
# track that just ended, that track goes to the end instead.
func _shuffle_round(last: String) -> void:
	var order: Array[String] = _playlist_tracks.duplicate()
	for i in range(order.size() - 1, 0, -1):
		var j := posmod(hash([_shuffle_seed, _shuffle_round_count, i]), i + 1)
		var swap: String = order[i]
		order[i] = order[j]
		order[j] = swap
	if order.size() > 1 and order[0] == last:
		var swap: String = order[0]
		order[0] = order[order.size() - 1]
		order[order.size() - 1] = swap
	_shuffle_round_count += 1
	_playlist = order
	_playlist_index = -1


# keep_sound: what plays now goes on, to be crossfaded out.
func _stop_playlist(keep_sound := false) -> void:
	_playlist.clear()
	_playlist_tracks.clear()
	_playlist_index = -1
	if keep_sound:
		return
	_fade_left = 0.0
	_set_fade(1.0)


# False if the limits say no.
func _start_voice(id: String, stream: AudioStream) -> bool:
	if _last_started.has(id) and _time - _last_started[id] < _min_gap:
		return false
	var same := 0
	for voice in _playing:
		if voice["ends"] > _time and voice["id"] == id:
			same += 1
	if same >= _max_same:
		return false
	var group := _group_of(id)
	if not group.is_empty() and voices_playing(group) >= int(_groups[group]):
		return false

	# A free voice, or else the one that has played longest. Grouped sounds are
	# the plentiful ones, so they never cut another sound off.
	var chosen := -1
	for i in _playing.size():
		if _playing[i]["ends"] <= _time:
			chosen = i
			break
	if chosen < 0:
		if not group.is_empty():
			return false
		chosen = 0
		for i in _playing.size():
			if _playing[i]["started"] < _playing[chosen]["started"]:
				chosen = i

	_playing[chosen] = {"id": id, "started": _time, "ends": _time + stream.get_length()}
	_last_started[id] = _time
	var player := _sfx[chosen]
	player.stream = stream
	# Each further copy of a sound is quieter than the one before.
	player.volume_db = -_repeat_quieter_db * same - _busy_db(id) + _rapid_fade_db(id)
	player.play()
	return true


# How much quieter a busy sound (morale, luck, spells cast in quick succession)
# plays for coming often, and counts this start.
func _busy_db(id: String) -> float:
	var quieter := 0.0
	for index in _busy.size():
		var entry: Dictionary = _busy[index]
		var prefix: String = entry.get("prefix", "")
		if not (id in (entry.get("ids", []) as Array) or (not prefix.is_empty() and id.begins_with(prefix))):
			continue
		var since := _time - float(entry["window"])
		var starts: Array = _busy_starts[index].filter(func(at: float) -> bool: return at > since)
		quieter += minf(starts.size() * float(entry["quieter_db"]), float(entry["most_db"]))
		starts.append(_time)
		_busy_starts[index] = starts
	return quieter


# The fade's change in volume for id (0 for a sound it doesn't cover), and
# counts this start: one coming soon after the last turns the fade down a step.
func _rapid_fade_db(id: String) -> float:
	if _fade_rules.is_empty() or not _fades(id):
		return 0.0
	if _time - _fade_last < float(_fade_rules["rapid_gap"]):
		_fade_level = maxf(_fade_level - float(_fade_rules["step"]), float(_fade_rules["lowest"]))
	_fade_last = _time
	return linear_to_db(rapid_fade_level())


# Whether the fade in a crowd covers the sound: listed by id, or by how its id begins.
func _fades(id: String) -> bool:
	if id in (_fade_rules.get("ids", []) as Array):
		return true
	for prefix: String in _fade_rules.get("prefixes", []):
		if id.begins_with(prefix):
			return true
	return false


# With no battle sound for rapid_gap seconds, the fade comes back up towards its start.
func _rise_rapid_fade(delta: float) -> void:
	if _fade_rules.is_empty() or _time - _fade_last < float(_fade_rules["rapid_gap"]):
		return
	_fade_level = move_toward(_fade_level, float(_fade_rules["start"]), float(_fade_rules["rise_per_second"]) * delta)


# The voice group (an id prefix from audio.groups) the id falls under, or "".
func _group_of(id: String) -> String:
	for prefix: String in _groups:
		if id.begins_with(prefix):
			return prefix
	return ""


# The stream for an id, loaded once and kept; null when there is no file.
func _request(id: String) -> AudioStream:
	if not _streams.has(id):
		_streams[id] = _load_stream(id)
	if log_requests:
		print("AudioDB: %s%s" % [id, "" if _streams[id] != null else " (no file)"])
	return _streams[id]


# A mixed sound is built from its parts; otherwise the first file found, root
# by root and extension by extension. Loose files are read directly so that
# newly imported sound is heard without a reimport.
func _load_stream(id: String) -> AudioStream:
	if _mixes.has(id):
		return AudioMix.render(_mixes[id], _request)
	for root in _roots:
		for extension in EXTENSIONS:
			var path := root + id + extension
			if FileAccess.file_exists(path):
				AssetUse.seen(path)
				return _read_file(path, extension)
			if ResourceLoader.exists(path):
				return load(path) as AudioStream
	return null


# Reads a loose sound file by its kind.
func _read_file(path: String, extension: String) -> AudioStream:
	match extension:
		".ogg":
			return AudioStreamOggVorbis.load_from_file(path)
		".wav":
			return AudioStreamWAV.load_from_file(path)
		_:
			return AudioStreamMP3.load_from_file(path)
