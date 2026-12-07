class_name ChoiceIcon
extends HommButton
## A picture to pick, as in HoMM3: no button around it, a golden frame when it
## is the one chosen. Without a picture it is a place to pick on art drawn below.

var _frame := ReferenceRect.new()


func _init(picture: Texture2D, box: Vector2, hint_line := "") -> void:
	super("", hint_line)
	custom_minimum_size = box
	size = box
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	if picture != null:
		var icon := TextureRect.new()
		icon.texture = picture
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		# Never enlarged, so pixel art stays sharp.
		var fits := picture.get_width() <= box.x and picture.get_height() <= box.y
		icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED if fits else TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add_child(icon)
	_frame.editor_only = false
	_frame.border_width = 2.0
	_frame.border_color = theme.get_color("town_focus", "UIKit")
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frame.visible = false
	add_child(_frame)


## Shows or hides the golden frame.
func set_chosen(chosen: bool) -> void:
	_frame.visible = chosen


## Whether the golden frame shows.
func is_chosen() -> bool:
	return _frame.visible
