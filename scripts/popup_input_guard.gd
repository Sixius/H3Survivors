class_name PopupInputGuard
extends Node
## Keeps a window that pops up by itself in a run (a level-up, a chest, a place
## on the map, the end screen) from taking a key meant for riding: for
## popup_input_guard.seconds in feel.json after arm(), Enter, the arrows, WASD
## and the level-up's pick keys do nothing. A key already held when the window
## came up doesn't repeat into it either, until it is pressed again. Escape and
## every other action pass.

## Actions held back while the guard is up.
const GUARDED: Array[StringName] = [&"ui_accept", &"confirm", &"ui_select", &"ui_up", &"ui_down",
		&"ui_left", &"ui_right", &"move_up", &"move_down", &"move_left", &"move_right", &"level_up_pick"]

var _left := 0.0
## Guarded actions pressed afresh since arm(); only their repeats pass.
var _fresh: Dictionary[StringName, bool] = {}


func _ready() -> void:
	# Windows pause the game; the guard still counts down.
	process_mode = Node.PROCESS_MODE_ALWAYS


## Starts holding keys back, as a window pops up.
func arm() -> void:
	_left = float(JsonFile.feel("popup_input_guard")["seconds"])
	_fresh.clear()


## Whether keys are held back now.
func is_up() -> bool:
	return _left > 0.0


# Counts the guard down, in real time (the game is paused under the window).
func _process(delta: float) -> void:
	_left = maxf(_left - delta, 0.0)


# Swallows a held-back key before the window under the guard sees it.
func _input(event: InputEvent) -> void:
	if blocks(event):
		get_viewport().set_input_as_handled()


## Whether the event is held back; a fresh press after the guard is down is let
## through and noted, so its repeats pass too.
func blocks(event: InputEvent) -> bool:
	if not event.is_pressed():
		return false
	for action in GUARDED:
		if not InputMap.has_action(action) or not event.is_action_pressed(action, true):
			continue
		if is_up():
			return true
		if not event.is_echo():
			_fresh[action] = true
			return false
		return not _fresh.has(action)
	return false
