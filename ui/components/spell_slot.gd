class_name SpellSlot
extends Control
## A framed box for a spell or secondary skill, with its level in the corner.
## With a charge below 1 the picture is dim and fills with light from the bottom,
## so a spell shows how near its next cast is.

## The level's letter in the corner: Basic, Advanced, Expert, Ultimate (in gold).
const LEVEL_LETTERS: Array[String] = ["B", "A", "E", "U"]
## A box that can't be used yet (the HUD's unresearched skill boxes).
const DIMMED := Color(0.35, 0.35, 0.4)
## The part of a spell's picture not yet charged.
const UNCHARGED := Color(0.5, 0.5, 0.55)
## What the frame takes of the box's width and of its height, both sides together.
const FRAME := 4.0

var _frame: StyleBox
var _picture: Texture2D
var _charge := 1.0
var _number := Label.new()
## Debugging: how far the next cast is, from 0 to 100. Only for spells.
var _percent := Label.new()


func _init(box: Vector2) -> void:
	theme = UIKit.theme()
	_frame = theme.get_stylebox("panel", "HommPanel")
	custom_minimum_size = box
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_number.theme_type_variation = &"HommOutlinedLabel"
	_number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_number.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_number.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Clear of the picture, in the box's corner.
	_number.offset_right = -1.0
	add_child(_number)
	_percent.theme_type_variation = &"HommOutlinedLabel"
	_percent.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_percent.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_percent)


## null empties the box.
func show_picture(picture: Texture2D, level := 0) -> void:
	_picture = picture
	_number.text = LEVEL_LETTERS[mini(level, LEVEL_LETTERS.size()) - 1] if level > 0 else ""
	if level >= LEVEL_LETTERS.size():
		_number.add_theme_color_override("font_color", theme.get_color("font_color", "HommHeading"))
	else:
		_number.remove_theme_color_override("font_color")
	_charge = 1.0
	_percent.text = ""
	queue_redraw()


## How near the next cast is, 0 to 1 (1 draws the picture plain).
func set_charge(charge: float) -> void:
	charge = clampf(charge, 0.0, 1.0)
	# Rounded down, so 100 means full; only with the option on.
	_percent.text = str(floori(charge * 100.0 + 0.001)) if Settings.spell_charge_percent else ""
	if not is_equal_approx(charge, _charge):
		_charge = charge
		queue_redraw()


## The charge shown, 0 to 1.
func charge() -> float:
	return _charge


## The letter shown for the level, for tests.
func level_letter() -> String:
	return _number.text


## Whether the box holds a picture.
func is_filled() -> bool:
	return _picture != null


# The frame and the picture: dim, lit from the bottom as far as the charge.
func _draw() -> void:
	draw_style_box(_frame, Rect2(Vector2.ZERO, size))
	if _picture == null:
		return
	# Never enlarged. A picture no larger than the box is drawn pixel for pixel,
	# its edge under the frame cut off (a secondary skill's 44 in a box 44 high),
	# so its pixels stay sharp; a larger one is shrunk to fit.
	var whole := _picture.get_size()
	var room := size - Vector2.ONE * FRAME
	var fit := 1.0
	if whole.x > size.x or whole.y > size.y:
		fit = minf(room.x / whole.x, room.y / whole.y)
	var shown := Vector2(minf(whole.x, room.x / fit), minf(whole.y, room.y / fit)).floor()
	var source := Rect2(((whole - shown) / 2.0).floor(), shown)
	var drawn := Rect2(((size - shown * fit) / 2.0).floor(), shown * fit)
	if _charge >= 1.0:
		draw_texture_rect_region(_picture, drawn, source)
		return
	draw_texture_rect_region(_picture, drawn, source, UNCHARGED)
	var lit := roundf(source.size.y * _charge)
	if lit > 0.0:
		draw_texture_rect_region(_picture,
				Rect2(drawn.position.x, drawn.end.y - lit * fit, drawn.size.x, lit * fit),
				Rect2(source.position.x, source.end.y - lit, source.size.x, lit))
