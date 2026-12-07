class_name HommBar
extends Control
## A framed bar that fills from the left, with a line of text over it. The frame
## and fill are AssetDB textures.

var _frame: StyleBoxTexture
var _fill: Texture2D
var _ratio := 0.0
var _label := Label.new()


func _init(fill_id: String) -> void:
	theme = UIKit.theme()
	_frame = StyleBoxTexture.new()
	_frame.texture = AssetDB.get_texture("ui/bar_frame")
	_frame.set_texture_margin_all(UIKit.size("bar_margin"))
	_fill = AssetDB.get_texture(fill_id)
	custom_minimum_size.y = UIKit.size("bar_height")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.theme_type_variation = &"HommOutlinedLabel"
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_label)


## Fills the bar to current out of maximum, with text over it.
func set_value(current: float, maximum: float, text: String) -> void:
	var ratio := clampf(current / maximum, 0.0, 1.0) if maximum > 0.0 else 0.0
	if ratio != _ratio:
		_ratio = ratio
		queue_redraw()
	_label.text = text


## How full the bar is, 0 to 1.
func get_ratio() -> float:
	return _ratio


## The text over the bar.
func get_text() -> String:
	return _label.text


# The frame, and the fill inside it as far as the ratio goes.
func _draw() -> void:
	draw_style_box(_frame, Rect2(Vector2.ZERO, size))
	var margin := UIKit.size("bar_margin")
	var inside := Rect2(Vector2.ONE * margin, size - Vector2.ONE * margin * 2.0)
	inside.size.x *= _ratio
	if inside.size.x > 0.0:
		draw_texture_rect(_fill, inside, false)
