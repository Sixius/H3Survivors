class_name Burst
extends Node2D
## Dots flying outward and fading: a creature's death, or Experience taken in.
## Drawn in code, so it needs no art. Pooled; FeelEffects advances and releases it.

var _color := Color.WHITE
var _count := 0
var _radius := 0.0
var _dot := 0.0
var _started := 0.0
var _seconds := 1.0
var _progress := 0.0


## rules is a block of feel.json: seconds, color, count, radius and dot.
func show_burst(at: Vector2, rules: Dictionary) -> void:
	position = at
	_color = Color(rules["color"] as String)
	_count = int(rules["count"])
	_radius = rules["radius"]
	_dot = rules["dot"]
	_seconds = rules["seconds"]
	_started = GameClock.now()
	_progress = 0.0
	queue_redraw()


## False once its time is up.
func advance() -> bool:
	_progress = (GameClock.now() - _started) / _seconds
	queue_redraw()
	return _progress < 1.0


# The dots in a ring, spreading out and fading as the burst goes on.
func _draw() -> void:
	var color := _color
	color.a *= clampf(1.0 - _progress, 0.0, 1.0)
	# Fast at first, slowing as it spreads.
	var reach := _radius * sqrt(clampf(_progress, 0.0, 1.0))
	var size := Vector2.ONE * _dot
	for i in _count:
		var at := Vector2.from_angle(TAU * i / _count) * reach
		draw_rect(Rect2((at - size / 2.0).round(), size), color)
