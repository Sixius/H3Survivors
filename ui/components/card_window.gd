class_name CardWindow
extends Control
## An information card (InfoCards.card and the like) as a window that stays up:
## over the dark sheet, in the middle, until a click or a key closes it. For
## what a left click brings up where a right click shows the same card only
## while it is held. Add it over a screen; it frees itself and returns the focus.

signal closed

var card: Control

var _previous_focus: Control


func _init(content: Control) -> void:
	var center := UIKit.center_window(self)
	card = content
	center.add_child(card)
	focus_mode = Control.FOCUS_ALL


# Notes what had the focus, and takes it.
func _ready() -> void:
	_previous_focus = get_viewport().gui_get_focus_owner()
	grab_focus()


# Any click or the accept, cancel or pause key closes it.
func _input(event: InputEvent) -> void:
	var click: bool = event is InputEventMouseButton and event.pressed and event.button_index in [
			MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]
	var key: bool = event is not InputEventMouse and (event.is_action_pressed("ui_cancel")
			or event.is_action_pressed("ui_accept") or event.is_action_pressed("pause"))
	if click or key:
		get_viewport().set_input_as_handled()
		close()


## Closes the window and gives the focus back.
func close() -> void:
	if is_queued_for_deletion():
		return
	queue_free()
	if is_instance_valid(_previous_focus) and _previous_focus.is_inside_tree():
		_previous_focus.grab_focus()
	closed.emit()
