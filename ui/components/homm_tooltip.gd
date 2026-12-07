class_name HommTooltip
extends PanelContainer
## Tooltip body. Return one from a control's _make_custom_tooltip().


func _init(text := "") -> void:
	theme = UIKit.theme()
	theme_type_variation = &"HommTooltip"
	var label := Label.new()
	label.text = text
	add_child(label)
