class_name HommWindow
extends PanelContainer
## Framed window with an optional title bar. Add widgets with add_content().

@export var title := "":
	set(value):
		title = value
		_title_label.text = value
		_title_bar.visible = not value.is_empty()

var _title_bar := PanelContainer.new()
var _title_label := Label.new()
var _content := VBoxContainer.new()


func _init(title_text := "") -> void:
	theme = UIKit.theme()
	theme_type_variation = &"HommWindow"
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", UIKit.size("separation"))
	_title_bar.theme_type_variation = &"HommTitleBar"
	_title_label.theme_type_variation = &"HommTitle"
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_bar.add_child(_title_label)
	_content.add_theme_constant_override("separation", UIKit.size("separation"))
	column.add_child(_title_bar)
	column.add_child(_content)
	add_child(column)
	title = title_text


## Lets a title longer than width wrap onto more lines, so it never makes the
## window wider than width.
func wrap_title(width: float) -> void:
	_title_label.text = UIKit.balanced(_title_label.text, width, &"HommTitle")
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_label.custom_minimum_size.x = width


## Adds a widget under the title, below those added before.
func add_content(node: Control) -> void:
	_content.add_child(node)
