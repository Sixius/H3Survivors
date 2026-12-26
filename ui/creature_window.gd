extends Control
## The creature card as a window with an OK button, opened from an army slot.
## Add it over a screen; it frees itself when closed and returns the focus.

signal closed

var card: CreatureCard
var ok_button: HommButton

var _previous_focus: Control


## stats, ally and growth as CreatureCard's.
func _init(town_id: String, creature_id: String, stats: StatBlock = null, ally: Ally = null, growth := -1.0) -> void:
	var center := UIKit.center_window(self)
	card = CreatureCard.new(town_id, creature_id, stats, ally, growth)
	center.add_child(card)
	ok_button = card.add_ok(UIText.t("Close this window"))
	ok_button.pressed.connect(close)


# Notes what had the focus, and keeps the focus on OK while the window is up.
func _ready() -> void:
	_previous_focus = get_viewport().gui_get_focus_owner()
	for side: String in ["left", "right", "top", "bottom"]:
		ok_button.set("focus_neighbor_" + side, NodePath("."))
	ok_button.focus_next = NodePath(".")
	ok_button.focus_previous = NodePath(".")
	ok_button.grab_focus()


# Escape (or the pause key) closes it, as OK does. The Hero screen's key does
# nothing: the screen under this window stays.
func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		close()
	elif event.is_action_pressed("hero_screen"):
		get_viewport().set_input_as_handled()


## Closes the window and gives the focus back.
func close() -> void:
	if is_queued_for_deletion():
		return
	queue_free()
	if is_instance_valid(_previous_focus) and _previous_focus.is_inside_tree():
		_previous_focus.grab_focus()
	closed.emit()
