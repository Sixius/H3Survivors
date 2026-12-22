extends Control
## A treasure chest, as in HoMM3: keep the Gold or share it out for Experience.
## One must be picked, so it can't be cancelled. Set it up before adding it.

signal chosen(kind: String)

const BOX := Vector2(74, 62)

## For tests.
var cards: Dictionary[String, ChoiceIcon] = {}
var ok_button: HommButton

var _gold := 0
var _experience := 0
var _selected := "gold"
var _armed := false


## What the chest offers: its Gold, or that much Experience.
func setup(gold: int, experience: int) -> void:
	_gold = gold
	_experience = experience


# Lays out the two choices and OK; a key held from play can't pick at once.
func _ready() -> void:
	var center := UIKit.center_window(self)
	var window := HommWindow.new(UIText.t("Treasure Chest"))
	center.add_child(window)

	var text := Label.new()
	text.text = UIKit.balanced(UIText.t("Keep the gold, or give it to the peasants for Experience."), UIKit.size("dialog_width"))
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.custom_minimum_size.x = UIKit.size("dialog_width")
	window.add_content(text)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", UIKit.size("separation") * 5)
	window.add_content(row)
	var columns: Array[Control] = []
	for entry: Array in [["gold", "ui/resource/gold", "%d Gold" % _gold],
			["experience", "ui/primary/experience", "%d Experience" % _experience]]:
		var column := VBoxContainer.new()
		var card := ChoiceIcon.new(AssetDB.get_texture(entry[1]), BOX)
		card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		card.focus_entered.connect(_select.bind(entry[0]))
		card.pressed.connect(_pick.bind(entry[0]))
		column.add_child(card)
		var amount := Label.new()
		amount.text = entry[2]
		amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(amount)
		row.add_child(column)
		columns.append(column)
		cards[entry[0]] = card

	# Both as wide as the wider, so they stand evenly either side of the check mark.
	var widest := 0.0
	for column in columns:
		widest = maxf(widest, column.get_combined_minimum_size().x)
	for column in columns:
		column.custom_minimum_size.x = widest

	ok_button = HommImageButton.new("ui/ok") if AssetDB.has_texture("ui/ok_normal") else HommButton.new("OK")
	ok_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ok_button.pressed.connect(_confirm)
	window.add_content(ok_button)
	_link_focus()
	cards["gold"].grab_focus()
	_select("gold")
	# A key still held from play mustn't pick one.
	get_tree().create_timer(JsonFile.feel("level_up")["arm_seconds"], true).timeout.connect(
			func() -> void: _armed = true)


# Swallowed so System Options don't open over the choice.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()


# Marks a choice as the one OK takes.
func _select(kind: String) -> void:
	_selected = kind
	for id: String in cards:
		cards[id].set_chosen(id == kind)
	ok_button.focus_neighbor_top = ok_button.get_path_to(cards[kind])


# Picking moves on to the check mark, so confirming takes one more press.
func _pick(kind: String) -> void:
	_select(kind)
	ok_button.grab_focus()


# OK: sends the choice, once, after the short wait.
func _confirm() -> void:
	if _armed:
		_armed = false
		chosen.emit(_selected)


# Links the cards and OK for keys and gamepads.
func _link_focus() -> void:
	for kind: String in cards:
		var card := cards[kind]
		card.focus_neighbor_left = card.get_path_to(cards["gold"])
		card.focus_neighbor_right = card.get_path_to(cards["experience"])
		card.focus_neighbor_top = NodePath(".")
		card.focus_neighbor_bottom = card.get_path_to(ok_button)
	ok_button.focus_neighbor_left = NodePath(".")
	ok_button.focus_neighbor_right = NodePath(".")
	ok_button.focus_neighbor_bottom = NodePath(".")
