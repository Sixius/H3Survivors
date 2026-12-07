class_name HommButton
extends Button
## Beveled button. `hint` appears in the StatusBar while hovered or focused. The
## game has no mouse-over tooltips.

@export var hint := ""


func _init(label := "", hint_line := "") -> void:
	text = label
	hint = hint_line
	theme = UIKit.theme()
	theme_type_variation = &"HommButton"
	custom_minimum_size = Vector2(UIKit.size("button_min_width"), UIKit.size("button_height"))
	mouse_entered.connect(_show_hint)
	focus_entered.connect(_show_hint)
	mouse_exited.connect(_clear_hint)
	focus_exited.connect(_clear_hint)
	pressed.connect(func() -> void: AudioDB.play_sfx("sfx/button"))


## A disabled button is also skipped by keyboard and gamepad navigation.
func set_enabled(enabled: bool) -> void:
	disabled = not enabled
	focus_mode = Control.FOCUS_ALL if enabled else Control.FOCUS_NONE


# Puts the button's hint on every status bar.
func _show_hint() -> void:
	if is_inside_tree():
		get_tree().call_group(StatusBar.GROUP, "show_hint", hint, self)


# Clears the hint from the status bars, if it is still this button's.
func _clear_hint() -> void:
	if is_inside_tree():
		get_tree().call_group(StatusBar.GROUP, "clear_hint", self)
