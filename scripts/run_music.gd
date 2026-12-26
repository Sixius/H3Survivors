class_name RunMusic
extends Node
## The run's music: the combat playlist or the terrain's track, the castle's
## siege music and the boss tune over it, and the Victory tune. A child of the
## Run, which calls it each frame; it keeps no clock of its own.

var run: Run
## The castle's siege music plays (near the castle, until it is taken).
var _siege_music := false
## When the Hero last rode out of the castle's reach with the siege music on
## (it lingers; INF while not out), and when the combat music last came back
## (the siege music waits before it starts again; -INF for never).
var _siege_left_at := INF
var _siege_music_stopped_at := -INF
## Times the siege music has given way this run: each makes the wait before it
## may start again longer (music.again_growth).
var _siege_music_stops := 0
## A boss is on screen, or was lately (its tune has played), and when a boss
## was last seen on screen.
var _boss_music := false
var _boss_seen_at := -INF
var _boss_checked_at := -INF
## feel.json combat_music, read when the run's music starts; {} until then.
var _music_rules := {}
## What the run's music plays: "combat", a terrain id (Options' Run music on
## Terrain), or "" before it starts. The terrain the Hero is on that isn't
## yet the one playing, and since when.
var _run_music := ""
var _terrain_seen := ""
var _terrain_since := 0.0


## The run whose music this is.
func _init(for_run: Run) -> void:
	run = for_run


## Setting up the run takes a while with the loading screen's last frame still
## showing; the music waits for the run's first frame to be drawn.
func play_once_shown() -> void:
	await RenderingServer.frame_post_draw
	if run.is_inside_tree() and run.hero != null and run.hero.is_alive():
		var music: Variant = JsonFile.load_field("res://data/feel.json", "combat_music")
		_music_rules = music if music is Dictionary else {}
		follow_run_music(true)


## Options' Run music, followed each frame: the combat playlist, or the track of
## the terrain under the Hero (combat_music.terrain), which takes over once the
## Hero has been on the new terrain for terrain_linger seconds and crossfades
## over terrain_fade. A switch in Options mid-run crossfades at once. at_once:
## the run's first music, with no fade and no wait.
func follow_run_music(at_once := false) -> void:
	var hero := run.hero
	if _music_rules.is_empty() or run._winning or run._end_screen != null or hero == null or not hero.is_alive():
		return
	var fade := 0.0 if at_once else float(_music_rules.get("terrain_fade", 0.0))
	if Settings.run_music != "terrain":
		if _run_music != "combat":
			_run_music = "combat"
			_play_combat_music(fade)
		return
	var tracks: Dictionary = _music_rules.get("terrain", {})
	var terrain := run.map.terrain_of(run.map.cell_at(hero.position))
	if terrain == _run_music or not tracks.has(terrain):
		_terrain_seen = _run_music
		return
	if terrain != _terrain_seen:
		_terrain_seen = terrain
		_terrain_since = GameClock.now()
	# From the combat music (the run's start or Options) there is nothing to wait for.
	if not tracks.has(_run_music) or GameClock.now() - _terrain_since >= float(_music_rules.get("terrain_linger", 0.0)):
		_run_music = terrain
		# The track fades into itself at its end, the run's first one too.
		AudioDB.play_playlist([tracks[terrain]], float(_music_rules.get("terrain_fade", 0.0)),
				hash([Rng.current_seed, "music", terrain]), fade)


# The combat tracks in a shuffled order of the run's own, crossfading. fade_in:
# seconds to crossfade from what plays now. The order is the same each time it
# starts in a run; AudioDB shuffles it again each round.
func _play_combat_music(fade_in := 0.0) -> void:
	var music: Variant = JsonFile.load_field("res://data/feel.json", "combat_music")
	if music is Dictionary:
		var seed := hash([Rng.current_seed, "music"])
		AudioDB.play_playlist(music.get("tracks", []), music.get("fade_seconds", 0.0), seed, fade_in)


## The siege music while the garrison is near the Hero (until the castle is
## taken), fading in over the combat playlist, which plays on, and out again. Riding in and out
## quickly doesn't keep switching: the siege music lingers for music.linger
## seconds after the Hero leaves, and once the combat music is back the siege
## music waits music.again_after seconds before it starts again.
func follow_siege_music() -> void:
	var siege := run.siege_castle()
	var rules := siege.rules()
	if rules.is_empty() or run._end_screen != null:
		return
	var music: Dictionary = rules["music"]
	# By the walls, much nearer than where the garrison wakes.
	var near := siege.garrison.near(float(music.get("near", -1.0)))
	var now := GameClock.now()
	if near or not _siege_music:
		_siege_left_at = INF
	if near == _siege_music:
		return
	if near:
		# Each time it has played, it waits longer before it starts again.
		var wait := float(music["again_after"]) * pow(float(music.get("again_growth", 1.0)), maxi(_siege_music_stops - 1, 0))
		if now - _siege_music_stopped_at < wait:
			return
	elif not siege.garrison.has_fallen():
		if is_inf(_siege_left_at):
			_siege_left_at = now
		if now - _siege_left_at < float(music["linger"]):
			return
	_siege_music = near
	_siege_left_at = INF
	# Over the combat music, which plays on under it.
	if near:
		AudioDB.play_music_layer(music["siege"], float(music["fade"]))
	else:
		_siege_music_stopped_at = now
		_siege_music_stops += 1
		AudioDB.stop_music_layer(float(music["fade"]))


## The boss tune (a short HoMM3 battle jingle) over the combat music, once, when
## a boss (elite "boss": only the end of a Month's, spawner.bosses_by_week_of_month;
## not mini-bosses or bank guards) comes on screen; again only after no boss has been on screen for
## combat_music.boss_linger seconds. The siege music goes first: until it has
## faded out, the boss tune waits.
func follow_boss_music() -> void:
	var now := GameClock.now()
	if now - _boss_checked_at < Run.BOSS_CHECK_SECONDS or run._end_screen != null or run.hero == null:
		return
	_boss_checked_at = now
	# Looked at four times a second: the read is the kept one, not the file's.
	var music := JsonFile.feel("combat_music")
	if not music.has("boss"):
		return
	if _siege_music or AudioDB.music_layer_fading():
		_boss_music = false
		return
	if run._boss_on_screen():
		_boss_seen_at = now
	var wanted := now - _boss_seen_at < float(music.get("boss_linger", 0.0))
	if wanted == _boss_music:
		return
	_boss_music = wanted
	if wanted:
		AudioDB.play_music_layer(music["boss"], float(music.get("boss_fade", 0.0)), false)


## Everything of the run's falls silent, a jingle and a crossfade under way too:
## none of it goes on into the next screen, whose own music starts at once.
func stop() -> void:
	AudioDB.stop_jingle()
	AudioDB.stop_music_layer()
	AudioDB.play_music("")


## The battle music stops and HoMM3's Win Scenario plays once.
func play_victory() -> void:
	AudioDB.stop_jingle()
	AudioDB.play_music("")
	var music: Variant = JsonFile.load_field("res://data/feel.json", "combat_music")
	if music is Dictionary and music.has("victory"):
		AudioDB.play_jingle(music["victory"])
