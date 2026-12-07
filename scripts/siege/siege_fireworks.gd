extends Node2D
## A few small firework bursts over the keep when the castle is taken, drawn by this node above everything: `bursts` of them spread
## over `seconds`, each a ring of `sparks` streaks flying out to `radius`,
## sinking by `fall` and fading over `life` seconds, with a white flash at its
## start. Each bursts at its own spot within `spread` (either side, and above).
## Times are GameClock's, so it holds with the run; it frees itself when done.

## Above the castle's strips and the units, as the catapults' stones.
const AIR_Z := 60
## The share of a burst's life its white flash lasts, and the flash's size.
const FLASH := 0.15
const FLASH_RADIUS := 5.0

var _rules: Dictionary = {}
var _born := 0.0


## rules: siege.json keep.fireworks.
func setup(rules: Dictionary) -> void:
	_rules = rules
	_born = GameClock.now()
	z_as_relative = false
	z_index = AIR_Z


## Whether every burst has faded.
func is_done() -> bool:
	return GameClock.now() - _born > float(_rules["seconds"]) + float(_rules["life"])


# Redraws while the bursts play, then frees itself.
func _process(_delta: float) -> void:
	if is_done():
		queue_free()
	else:
		queue_redraw()


# Each burst in its turn: a ring of streaks flying out, sinking and fading,
# with a white flash at its start.
func _draw() -> void:
	var age := GameClock.now() - _born
	var bursts := int(_rules["bursts"])
	var sparks := int(_rules["sparks"])
	var life := maxf(float(_rules["life"]), 0.001)
	var colors: Array = _rules["colors"]
	var spread: Array = _rules["spread"]
	for burst in bursts:
		var share := (age - float(_rules["seconds"]) * burst / maxi(bursts, 1)) / life
		if share < 0.0 or share > 1.0 or colors.is_empty():
			continue
		var middle := Vector2((_hashed([burst, "x"]) - 0.5) * 2.0 * float(spread[0]), -_hashed([burst, "y"]) * float(spread[1]))
		var color := Color(String(colors[burst % colors.size()]))
		color.a = 1.0 - share * share
		# Fast out, then slowing.
		var reach := float(_rules["radius"]) * (1.0 - pow(1.0 - share, 3.0))
		var drop := Vector2(0.0, float(_rules["fall"]) * share * share)
		var turn := _hashed([burst, "turn"]) * TAU
		for spark in sparks:
			var way := Vector2.from_angle(turn + TAU * spark / sparks) * reach * (0.6 + 0.4 * _hashed([burst, spark]))
			draw_line(middle + way * 0.75 + drop * 0.75, middle + way + drop, color, 1.5)
		if share < FLASH:
			draw_circle(middle, FLASH_RADIUS * (1.0 - share / FLASH), Color(1.0, 1.0, 1.0, 0.9))


# From 0 up to 1, the same for the same key and place.
func _hashed(key: Array) -> float:
	return posmod(hash([key, position]), 1000000) / 1000000.0
