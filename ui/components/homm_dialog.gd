class_name HommDialog
extends Control
## HoMM3's message box: a modal OK / Cancel dialog with the game's check and
## cross. Add it as the last child of a screen; it frees itself when answered
## and returns focus to where it was.

signal confirmed
signal cancelled

var ok_button := _answer_button("ui/ok", "OK")
var cancel_button := _answer_button("ui/cancel", "Cancel")
## Set before adding the dialog: it starts on Cancel, the answer suggested.
var start_on_cancel := false

var _previous_focus: Control
var _window: HommWindow
var _row := HBoxContainer.new()


# The window with its message and OK, and Cancel beside it unless there is nothing
# to turn down.
func _init(title_text := "", message := "", with_cancel := true) -> void:
	var center := UIKit.center_window(self)

	_window = HommWindow.new(title_text)
	var label := Label.new()
	label.text = UIKit.balanced(message, UIKit.size("dialog_width"))
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.custom_minimum_size.x = UIKit.size("dialog_width")
	_window.add_content(label)

	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	var buttons: Array[HommButton] = [ok_button]
	if with_cancel:
		buttons.append(cancel_button)
	_row.add_theme_constant_override("separation", UIKit.size("separation") * 6)
	for button in buttons:
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_row.add_child(button)
	_window.add_content(_row)
	center.add_child(_window)

	ok_button.pressed.connect(_answer.bind(confirmed))
	cancel_button.pressed.connect(_answer.bind(cancelled))


# The game's picture button, or a plain one without the art.
static func _answer_button(art: String, text: String) -> HommButton:
	if AssetDB.has_texture(art + "_normal"):
		return HommImageButton.new(art)
	var button := HommButton.new(text)
	button.custom_minimum_size.x /= 2.0
	return button


## Words on the two answers in place of the check and cross, for a choice
## between two named things ("Playtest save", "Stable save"). Before adding it.
func use_words(ok_text: String, cancel_text: String) -> void:
	for answer: Array in [[ok_button, ok_text, confirmed], [cancel_button, cancel_text, cancelled]]:
		var old: HommButton = answer[0]
		var button := HommButton.new(answer[1])
		# Both answers as tall as the taller one.
		button.size_flags_vertical = Control.SIZE_FILL
		button.pressed.connect(_answer.bind(answer[2]))
		if old.get_parent() == _row:
			_row.add_child(button)
			_row.move_child(button, old.get_index())
			_row.remove_child(old)
		old.free()
		if old == ok_button:
			ok_button = button
		else:
			cancel_button = button


## Extra content, such as pictures, between the message and the buttons.
func add_content(node: Control) -> void:
	_window.add_content(node)
	node.get_parent().move_child(node, _row.get_index())


# Notes what had the focus, keeps the focus on the dialog and starts on OK.
func _ready() -> void:
	_previous_focus = get_viewport().gui_get_focus_owner()
	_trap_focus()
	# A caller may have disabled OK before the dialog was shown.
	var on_cancel := ok_button.disabled or (start_on_cancel and cancel_button.is_inside_tree())
	(cancel_button if on_cancel else ok_button).grab_focus()


# Escape answers Cancel.
func _input(event: InputEvent) -> void:
	if event is not InputEventMouse and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_answer(cancelled)


# Keep keyboard and gamepad focus on the dialog's own buttons.
func _trap_focus() -> void:
	var other := cancel_button if cancel_button.is_inside_tree() else ok_button
	for pair: Array in [[ok_button, other], [other, ok_button]]:
		var button: Control = pair[0]
		var next: NodePath = button.get_path_to(pair[1])
		button.focus_neighbor_left = next
		button.focus_neighbor_right = next
		button.focus_neighbor_top = NodePath(".")
		button.focus_neighbor_bottom = NodePath(".")
		button.focus_next = next
		button.focus_previous = next


# Closes the dialog, gives the focus back and sends the answer.
func _answer(answer: Signal) -> void:
	if is_queued_for_deletion():
		return
	dismiss()
	answer.emit()


## Closes the dialog without an answer and gives the focus back.
func dismiss() -> void:
	queue_free()
	if is_instance_valid(_previous_focus) and _previous_focus.is_inside_tree():
		_previous_focus.grab_focus()


func _notification(what: int) -> void:
	# cancel_button is never parented in an OK-only dialog.
	if what == NOTIFICATION_PREDELETE and is_instance_valid(cancel_button) and cancel_button.get_parent() == null:
		cancel_button.free()
