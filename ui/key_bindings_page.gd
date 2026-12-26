extends Control
## The Options window's Keys tab: each action with its key and its gamepad
## button (InputBindings). Press a box, then the new key or button; Escape or B
## leaves it as it was.

const ROW := 24.0
const HEAD := 22.0
const TITLE_WIDTH := 178.0
const BOX := Vector2(86, 22)
## Where each kind's boxes stand, from the left.
const COLUMNS := {InputBindings.KEYS: 180.0, InputBindings.PAD: 269.0}
const RESET := Vector2(130, 28)

## Action -> its box, by kind; for tests too.
var spots: Dictionary[String, Dictionary] = {InputBindings.KEYS: {}, InputBindings.PAD: {}}
var reset_button: HommButton
## The box asking for a key, while it is up.
var dialog: HommDialog

var _action := ""
var _kind := ""


# A row for each action, and the way back to the game's own keys under them.
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var locked := OptionsData.locked(InputBindings.SETTING)
	_label(Rect2(COLUMNS[InputBindings.KEYS], 0, BOX.x, HEAD), UIText.t("Key"), &"HommHeading", true)
	_label(Rect2(COLUMNS[InputBindings.PAD], 0, BOX.x, HEAD), UIText.t("Gamepad"), &"HommHeading", true)
	var y := HEAD
	for entry: Dictionary in InputBindings.actions():
		if not InputBindings.is_shown(entry):
			continue
		_label(Rect2(0, y, TITLE_WIDTH, ROW), String(entry["title"]))
		for kind: String in COLUMNS:
			var button := HommButton.new()
			button.custom_minimum_size = BOX
			button.position = Vector2(COLUMNS[kind], y + 1)
			button.clip_text = true
			_flatten(button)
			button.set_enabled(not locked and not (kind == InputBindings.PAD and entry.has("pad_fixed")))
			button.pressed.connect(ask.bind(String(entry["action"]), kind))
			add_child(button)
			button.size = BOX
			spots[kind][entry["action"]] = button
		y += ROW
	reset_button = HommButton.new(UIText.t("Default Keys"))
	reset_button.custom_minimum_size = RESET
	reset_button.position = Vector2(0, y + 2)
	reset_button.size = RESET
	reset_button.set_enabled(not locked)
	reset_button.pressed.connect(func() -> void: Settings.key_bindings = {})
	add_child(reset_button)
	size = Vector2(COLUMNS[InputBindings.PAD] + BOX.x, y + 2 + RESET.y)
	Settings.changed.connect(refresh)
	refresh()


## Shows every key and button as it is now.
func refresh() -> void:
	for kind: String in spots:
		for action: String in spots[kind]:
			(spots[kind][action] as HommButton).text = InputBindings.label(action, kind)


## Asks for an action's new key or button; before, a line on why the last one won't do.
func ask(action: String, kind: String, before := "") -> void:
	var title := String(InputBindings.entry(action).get("title", action))
	var text := UIText.t("Press a key for %s.") if kind == InputBindings.KEYS else UIText.t("Press a gamepad button for %s.")
	dialog = HommDialog.new("", (before + "\n\n" if not before.is_empty() else "") + text % title, false)
	dialog.use_words(UIText.t("Cancel"), "")
	dialog.top_level = true
	for answer: Signal in [dialog.confirmed, dialog.cancelled]:
		answer.connect(func() -> void: _action = "")
	add_child(dialog)
	dialog.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_action = action
	_kind = kind


# While the box asks, takes the key or button pressed. The box, in front, has
# Escape and B first.
func _input(event: InputEvent) -> void:
	if _action.is_empty() or event.is_echo() or not event.is_pressed():
		return
	if InputBindings.kind_of(event) != _kind:
		# The other device's System Options button would close the window behind the box.
		if event.is_action_pressed("pause") and not event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
		return
	get_viewport().set_input_as_handled()
	var name := InputBindings.name_of(event)
	if name.is_empty():
		return
	var action := _action
	var why := InputBindings.refusal(action, _kind, name)
	# Answers the box, which gives the focus back.
	dialog.ok_button.pressed.emit()
	if why.is_empty():
		InputBindings.bind(action, _kind, name)
	else:
		ask(action, _kind, why)


# No room over and under the word, or a box is higher than its row.
func _flatten(button: HommButton) -> void:
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var box := UIKit.theme().get_stylebox(state, "HommButton").duplicate() as StyleBox
		box.content_margin_top = 0.0
		box.content_margin_bottom = 0.0
		button.add_theme_stylebox_override(state, box)


# A line of words at its place on the page.
func _label(rect: Rect2, text: String, variation := &"", centered := false) -> void:
	var line := Label.new()
	line.text = text
	line.theme_type_variation = variation
	line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if centered:
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.clip_text = true
	line.position = rect.position
	line.size = rect.size
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(line)
