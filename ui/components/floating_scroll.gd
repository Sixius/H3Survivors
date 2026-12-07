class_name FloatingScroll
extends ChoiceIcon
## A rolled scroll that floats over something and rises and falls a little, to
## catch the eye; picking it is up to the screen (pressed). Ultimate hangs one
## over a Grail building that has just unlocked something.

var _rest := Vector2.ZERO
var _height := 0.0
var _seconds := 1.0


## middle: where its middle rests, in the parent's coordinates.
func _init(middle: Vector2, hint_line := "") -> void:
	var texture := AssetDB.get_texture(UltimateScrolls.ROLLED_SCROLL)
	super(texture, Vector2(texture.get_size()), hint_line)
	var look := Ultimate.scroll_look()
	_height = float(look.get("bob_height", 0.0))
	_seconds = maxf(float(look.get("bob_seconds", 1.0)), 0.01)
	_rest = (middle - size / 2.0).round()
	position = _rest
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	process_mode = Node.PROCESS_MODE_ALWAYS


# Bobs up and down round its resting place, by the game clock.
func _process(_delta: float) -> void:
	position = _rest + Vector2(0.0, roundf(sin(GameClock.now() * TAU / _seconds) * _height))
