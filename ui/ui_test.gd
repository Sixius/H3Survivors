extends Control
## Debug scene for Task 1b: every UIKit component, with buttons held in each state.


func _ready() -> void:
	theme = UIKit.theme()
	UIKit.apply_cursor()
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var window := HommWindow.new("UIKit Test")
	center.add_child(window)

	window.add_content(HommButton.new("Normal", "A normal button"))
	window.add_content(_held("Hover", "hover"))
	window.add_content(_held("Pressed", "pressed"))
	var disabled := HommButton.new("Disabled", "This button is disabled")
	disabled.set_enabled(false)
	window.add_content(disabled)

	var dialog_button := HommButton.new("Open dialog", "Opens a HommDialog")
	dialog_button.pressed.connect(func() -> void:
		add_child(HommDialog.new("Dialog", "Press OK or Cancel.")))
	window.add_content(dialog_button)
	add_child(StatusBar.new())
	dialog_button.grab_focus()


# Looks permanently like the given state.
func _held(label: String, state: String) -> HommButton:
	var button := HommButton.new(label, "Held in the %s state" % state)
	button.add_theme_stylebox_override("normal", UIKit.theme().get_stylebox(state, "HommButton"))
	return button
