extends GutTest
## AudioDB's fade of battle sounds that come in quick succession (audio.rapid_fade).

const RULES := {"prefixes": ["sfx/spell/"], "ids": ["sfx/hero_hit"],
	"start": 0.8, "lowest": 0.6, "step": 0.05, "rapid_gap": 0.3, "rise_per_second": 0.1}

var _saved_rules: Dictionary
var _saved_level: float
var _saved_last: float


func before_each() -> void:
	_saved_rules = AudioDB._fade_rules
	_saved_level = AudioDB._fade_level
	_saved_last = AudioDB._fade_last
	AudioDB._fade_rules = RULES
	AudioDB.reset_rapid_fade()


func after_each() -> void:
	AudioDB._fade_rules = _saved_rules
	AudioDB._fade_level = _saved_level
	AudioDB._fade_last = _saved_last


# A sound started `gap` seconds after the last: how much it is faded.
func _start(id: String, gap: float) -> float:
	AudioDB._time += gap
	return AudioDB._rapid_fade_db(id)


func test_starts_at_the_start_level() -> void:
	assert_almost_eq(AudioDB._fade_level, 0.8, 0.0001)
	assert_almost_eq(_start("sfx/spell/magic_arrow", 5.0), linear_to_db(0.8 if Settings.rapid_sounds_quieter else 1.0), 0.01,
		"a lone sound plays at the start level")


func test_rapid_sounds_step_down_to_the_lowest() -> void:
	_start("sfx/spell/magic_arrow", 5.0)
	_start("sfx/hero_hit", 0.1)
	assert_almost_eq(AudioDB._fade_level, 0.75, 0.0001, "one soon after the last is a step quieter")
	for i in 20:
		_start("sfx/spell/magic_arrow", 0.1)
	assert_almost_eq(AudioDB._fade_level, 0.6, 0.0001, "never below the lowest")


func test_spaced_or_other_sounds_do_not_turn_it_down() -> void:
	_start("sfx/spell/magic_arrow", 5.0)
	_start("sfx/spell/magic_arrow", 0.5)
	assert_almost_eq(AudioDB._fade_level, 0.8, 0.0001, "a gap longer than rapid_gap is no step")
	assert_eq(_start("sfx/button", 0.1), 0.0, "sounds it doesn't cover are left alone")
	assert_almost_eq(AudioDB._fade_level, 0.8, 0.0001)


func test_rises_slowly_back_to_the_start_and_resets() -> void:
	AudioDB._fade_level = 0.6
	AudioDB._fade_last = AudioDB._time
	AudioDB._rise_rapid_fade(1.0)
	assert_almost_eq(AudioDB._fade_level, 0.6, 0.0001, "no rise while sounds still come")
	AudioDB._time += 1.0
	AudioDB._rise_rapid_fade(1.0)
	assert_almost_eq(AudioDB._fade_level, 0.7, 0.0001, "rises by rise_per_second")
	AudioDB._rise_rapid_fade(10.0)
	assert_almost_eq(AudioDB._fade_level, 0.8, 0.0001, "and stops at the start level")
	AudioDB._fade_level = 0.6
	Events.run_started.emit("test", "normal")
	assert_almost_eq(AudioDB._fade_level, 0.8, 0.0001, "a new run puts it back at the start")
