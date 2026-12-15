class_name StatusBar
extends PanelContainer
## Bottom hint line. HommButtons find it through GROUP.

const GROUP := &"homm_status_bar"

var _label := Label.new()
var _source: Object


func _init() -> void:
	theme = UIKit.theme()
	theme_type_variation = &"HommStatusBar"
	custom_minimum_size.y = UIKit.size("status_height")
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.clip_text = true
	add_child(_label)
	add_to_group(GROUP)


## Sits on a strip of a window's art, with small text and nothing behind it.
func place(rect: Rect2) -> void:
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	grow_vertical = Control.GROW_DIRECTION_END
	custom_minimum_size = Vector2.ZERO
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_label.theme_type_variation = &"HommOutlinedLabel"
	position = rect.position
	size = rect.size
	# Outside the tree the old minimum height still holds the bar open.
	if not is_inside_tree():
		ready.connect(set_size.bind(rect.size), CONNECT_ONE_SHOT)


## Long hints wrap onto more lines instead of being cut, centred in the bar.
func wrap_lines() -> void:
	_label.clip_text = false
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.size_flags_vertical = Control.SIZE_FILL


## Shows a hint; source is what showed it, so only that can clear it.
func show_hint(text: String, source: Object = null) -> void:
	# One line only, unless it wraps: a text's line breaks become pauses.
	_label.text = text.replace(":\n", ": ").replace(",\n", ", ").replace(".\n", ". ").replace("\n", "; ") \
			if _label.clip_text else text
	_source = source
	GoldWords.check(_label)


## Only the source that set the current hint can clear it.
func clear_hint(source: Object = null) -> void:
	if source == _source:
		_label.text = ""
		_source = null


## The hint shown now.
func get_hint() -> String:
	return _label.text
