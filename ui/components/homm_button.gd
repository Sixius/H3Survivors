class_name HommButton
extends Button
## Beveled button. `hint` appears in the StatusBar while hovered or focused;
## on a screen with no status bar it comes up as a hover box instead.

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


## After a change of `hint` on a button already pointed at or focused.
func refresh_hint() -> void:
	if has_focus() or is_hovered():
		_show_hint()


# ui_accept with quick_buy (Ctrl) held presses it too: the engine matches the
# modifiers as well, so Ctrl+Enter would do nothing.
func _gui_input(event: InputEvent) -> void:
	if not disabled and Input.is_action_pressed("quick_buy") \
			and event.is_action_pressed("ui_accept") and not event.is_action("ui_accept", true):
		accept_event()
		pressed.emit()


# Puts the button's hint on every status bar, or in the hover box when no bar shows.
func _show_hint() -> void:
	if is_inside_tree():
		var near := StatusBar.nearest(self)
		for bar: StatusBar in get_tree().get_nodes_in_group(StatusBar.GROUP):
			# A bar behind this button's window says nothing meanwhile.
			bar.show_hint(hint if bar in near else "", self)
		tooltip_text = "" if StatusBar.on_screen(get_tree()) else hint


# A long hover text is broken into even lines.
func _get_tooltip(_at: Vector2) -> String:
	return UIKit.balanced(tooltip_text, UIKit.size("hover_width"), &"TooltipLabel")


# Clears the hint from the status bars, if it is still this button's.
func _clear_hint() -> void:
	if is_inside_tree():
		get_tree().call_group(StatusBar.GROUP, "clear_hint", self)
