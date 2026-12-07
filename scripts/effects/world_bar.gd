class_name WorldBar
extends Node2D
## A small flat bar drawn in the world under or over something: a dark back
## with a border and a filled part from the left. The look comes from a block of
## feel.json world_bars (width, height, fill, back, border).

var fraction := 1.0:
	set(value):
		value = clampf(value, 0.0, 1.0)
		if not is_equal_approx(value, fraction):
			fraction = value
			queue_redraw()

var _width := 0.0
## The block's own width, the least widen_to() leaves it at.
var _base_width := 0.0
var _height := 0.0
var _fill := Color.WHITE
var _back := Color.BLACK
var _border := Color.BLACK


## kind: its block under feel.json world_bars.
func _init(kind: String) -> void:
	var rules: Dictionary = JsonFile.feel("world_bars").get(kind, {})
	_width = float(rules.get("width", 24.0))
	_base_width = _width
	_height = float(rules.get("height", 3.0))
	_fill = Color(rules.get("fill", "ffffff") as String)
	_back = Color(rules.get("back", "000000") as String)
	_border = Color(rules.get("border", "000000") as String)
	z_index = int(rules.get("z_index", 3))


## How far the middle of a frame's drawn part lies right of its anchor, in the
## frame's pixels (a sheet frame's empty margin left out), so a bar can sit under
## what is seen rather than under the feet. Mirrored pictures give the opposite.
static func picture_middle(frame: Texture2D, anchor: Vector2, mirrored: bool) -> float:
	if frame == null:
		return 0.0
	var left := 0.0
	var width := frame.get_size().x
	if frame is AtlasTexture:
		left = (frame as AtlasTexture).margin.position.x
		width = (frame as AtlasTexture).region.size.x
	var middle := left + width / 2.0 - anchor.x
	return -middle if mirrored else middle


## Draws it this wide, but never narrower than its block's width.
func widen_to(width: float) -> void:
	width = maxf(width, _base_width)
	if not is_equal_approx(width, _width):
		_width = width
		queue_redraw()


# The border, the dark back and the filled part from the left.
func _draw() -> void:
	var box := Rect2(-_width / 2.0, -_height / 2.0, _width, _height)
	draw_rect(box.grow(1.0), _border)
	draw_rect(box, _back)
	if fraction > 0.0:
		draw_rect(Rect2(box.position, Vector2(_width * fraction, _height)), _fill)
