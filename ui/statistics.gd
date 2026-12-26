extends Control
## How a run went, Day by Day, as graphs. Add it over a screen; it frees itself
## when closed and returns the focus.

signal closed

## Sample key -> what the button says.
const MEASURES := {
	"creatures": "Defeated", "level": "Level", "hit_points": "Hit Points %", "gold": "Gold gathered",
}

## Holds the window: its offsets keep the window clear of what is beside it.
var center: CenterContainer
var graph := LineGraph.new()
var measure_buttons: Dictionary[String, HommButton] = {}
var back_button := HommButton.new("Back")

## Of {day, creatures, level, hit_points, gold}, oldest first.
var _samples: Array = []
var _previous_focus: Control


# A button for each measure over the graph of the run's samples.
func _init(samples: Array) -> void:
	_samples = samples
	center = UIKit.center_window(self)
	var window := HommWindow.new("Statistics")
	center.add_child(window)

	var row := HBoxContainer.new()
	var group := ButtonGroup.new()
	for measure: String in MEASURES:
		var button := HommButton.new(MEASURES[measure])
		button.custom_minimum_size.x = UIKit.size("graph_width") / float(MEASURES.size())
		button.toggle_mode = true
		button.button_group = group
		button.focus_entered.connect(show_measure.bind(measure))
		button.pressed.connect(show_measure.bind(measure))
		row.add_child(button)
		measure_buttons[measure] = button
	window.add_content(row)

	var panel := PanelContainer.new()
	panel.theme_type_variation = &"HommPanel"
	panel.add_child(graph)
	window.add_content(panel)
	back_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back_button.pressed.connect(close)
	window.add_content(back_button)


# Links the buttons for keys and gamepads, and starts on the first measure.
func _ready() -> void:
	_previous_focus = get_viewport().gui_get_focus_owner()
	var buttons: Array = measure_buttons.values()
	for i in buttons.size():
		var button: HommButton = buttons[i]
		button.focus_neighbor_left = button.get_path_to(buttons[maxi(i - 1, 0)])
		button.focus_neighbor_right = button.get_path_to(buttons[mini(i + 1, buttons.size() - 1)])
		button.focus_neighbor_top = NodePath(".")
		button.focus_neighbor_bottom = button.get_path_to(back_button)
	back_button.focus_neighbor_top = back_button.get_path_to(buttons[0])
	for side: String in ["left", "right", "bottom"]:
		back_button.set("focus_neighbor_" + side, NodePath("."))
	(buttons[0] as HommButton).grab_focus()


## Draws one measure's graph and marks its button.
func show_measure(measure: String) -> void:
	# Also lets go of the one before, which the keys and gamepads never press.
	measure_buttons[measure].button_pressed = true
	graph.show_series(_samples.map(func(s: Dictionary) -> int: return s["day"]),
			_samples.map(func(s: Dictionary) -> float: return s[measure]))


# Escape (or the pause key) closes it.
func _input(event: InputEvent) -> void:
	if event is not InputEventMouse and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")):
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
