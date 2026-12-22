class_name Tactics
extends Node
## Tactics: each new Week opens with tactics_seconds (Ultimate: the whole Monday,
## tactics_day) in which the horde stands frozen. Enemies don't move, attack or shoot and their shots hang in the air,
## while the Hero and their creatures carry on. New waves wait while the Hero
## stands still; riding, they keep coming, frozen too. GameClock
## keeps running, or the Day would stop.

const END_SOUND := "sfx/tactics_end"

## When the freeze ends, on GameClock. Static so creatures and shots can ask
## without a reference to the run.
static var frozen_until := 0.0

var _hero: Hero
var _label := RunMessage.new()
## Whether a window holds the run now (set by the run): no countdown then.
var window_open: Callable = func() -> bool: return false


## Whether the horde stands frozen now.
static func frozen() -> bool:
	return GameClock.now() < frozen_until


## The countdown goes in ui, over the Week's message, which has a line or several.
func setup(hero: Hero, ui: Node, top: float) -> void:
	_hero = hero
	frozen_until = 0.0
	_label.wanted = func() -> bool: return frozen() and not window_open.call()
	_label.offset_top = top
	if _label.get_parent() == null:
		ui.add_child(_label)
	set_process(false)


## Centres the countdown on what the HUD leaves of the map.
func keep_clear(right: float) -> void:
	_label.keep_clear(right)


## The Week's call: freezes the horde for the Hero's Tactics. Week 1 is the
## run's start, with no horde yet. Returns no line; the countdown shows it.
func begin_week(week: int) -> String:
	var seconds := _hero.stats.get_stat("tactics_seconds")
	if _hero.stats.get_stat("tactics_day") > 0.0:
		seconds = maxf(seconds, Calendar.day_seconds())
	if week > 1 and seconds > 0.0:
		freeze(seconds)
	return ""


## A longer freeze already running is kept.
func freeze(seconds: float) -> void:
	frozen_until = maxf(frozen_until, GameClock.now() + seconds)
	set_process(true)


# Counts the freeze down on screen; when it ends, hides the count and plays the end sound.
func _process(_delta: float) -> void:
	var left := frozen_until - GameClock.now()
	if left > 0.0:
		_label.text = "Tactics: %d" % ceili(left)
		return
	set_process(false)
	AudioDB.play_sfx(END_SOUND)


# No freeze carries over to the next run; the countdown, which asks this node
# whether to show, goes with it.
func _exit_tree() -> void:
	frozen_until = 0.0
	if is_instance_valid(_label):
		_label.set_process(false)
		_label.queue_free()
