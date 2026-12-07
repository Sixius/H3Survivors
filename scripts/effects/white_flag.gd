class_name WhiteFlag
extends Node2D
## A small white flag over a creature that has just changed sides (Diplomacy).
## It frees itself after its time.

var _until := 0.0
var _size := 0.0


func _init(height: float, size: float, seconds: float) -> void:
	position = Vector2(0.0, -height)
	_size = size
	_until = GameClock.now() + seconds
	z_index = 3


# Frees itself once its time is up.
func _process(_delta: float) -> void:
	if GameClock.now() >= _until:
		queue_free()


# A short brown pole with a white cloth.
func _draw() -> void:
	draw_line(Vector2(0.0, _size), Vector2(0.0, -_size), Color(0.35, 0.25, 0.15), 1.5)
	draw_rect(Rect2(0.5, -_size, _size, _size * 0.7), Color.WHITE)
