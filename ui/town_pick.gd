extends Control
## The first New Game's choice of starting Town, before the Hero is picked: every
## Town's icon, those without a Hero to start with greyed. Only the chosen Town
## is unlocked; the screen says that the others come later.

signal closed
signal town_chosen(town_id: String)

const HERO_SELECT := preload("res://ui/hero_select.gd")
const ICON := Vector2(48, 32)

var chosen_id := ""
## For tests: every Town's icon; those that can't be chosen are disabled.
var town_spots: Dictionary[String, ChoiceIcon] = {}
var choose_button: HommButton
var back_button: HommButton

var _towns: Array = []
## Ids of the Towns that can be chosen.
var _open: Array = []


# Lays out the Towns and starts on the first that can be chosen.
func _ready() -> void:
	theme = UIKit.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_towns = ContentFilter.towns()
	_open = HeroData.starting_towns()
	_build()
	if _open.is_empty():
		choose_button.set_enabled(false)
		back_button.grab_focus()
	else:
		choose(_open[0])
		town_spots[chosen_id].grab_focus()


## Marks a Town as the one Choose takes.
func choose(town_id: String) -> void:
	chosen_id = town_id
	for id: String in town_spots:
		town_spots[id].set_chosen(id == town_id)
	choose_button.hint = UIText.t("Start with %s; the other Towns are unlocked later") % _name(town_id)


# Escape goes back.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()


# The window: what the choice means, the Towns' icons, a warning, the buttons.
func _build() -> void:
	HERO_SELECT.add_backdrop(self)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var window := HommWindow.new(UIText.t("Choose Your Starting Town"))
	center.add_child(window)

	window.add_content(_text(UIText.t("Your first game: pick the Town you start with. ")
			+ UIText.t("Its creatures are yours from the first Day, and next you pick one of its Heroes.")))
	var icons := HBoxContainer.new()
	icons.alignment = BoxContainer.ALIGNMENT_CENTER
	icons.add_theme_constant_override("separation", UIKit.size("separation"))
	for town: Dictionary in _towns:
		icons.add_child(_icon(town))
	window.add_content(icons)
	var warning := _text(UIText.t("Only the Town you choose is unlocked now. ")
			+ UIText.t("The other Towns are unlocked later, by taking their castles in a run."))
	warning.add_theme_color_override("font_color", theme.get_color("font_color", "HommHeading"))
	window.add_content(warning)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	choose_button = HommButton.new("Choose", "")
	choose_button.pressed.connect(func() -> void:
		if not chosen_id.is_empty():
			town_chosen.emit(chosen_id))
	back_button = HommButton.new("Back", UIText.t("Return to the main menu"))
	back_button.pressed.connect(func() -> void: closed.emit())
	buttons.add_child(choose_button)
	buttons.add_child(back_button)
	window.add_content(buttons)
	add_child(StatusBar.new())


# The Town's icon from the New Game screen; greyed when it has no Hero to start with.
func _icon(town: Dictionary) -> ChoiceIcon:
	var id: String = town["id"]
	var art_id := "ui/lobby/town/" + id
	var art: Texture2D = AssetDB.get_texture(art_id) if AssetDB.has_texture(art_id) else null
	var open := id in _open
	var spot := ChoiceIcon.new(art, ICON, _name(id) if open else UIText.t("%s: not in the game yet") % _name(id))
	if art == null:
		spot.text = _name(id).left(3)
	if open:
		spot.pressed.connect(choose.bind(id))
	else:
		spot.set_enabled(false)
		spot.modulate = theme.get_color("lobby_unused", "UIKit")
	town_spots[id] = spot
	return spot


# A centred, wrapped line of the window.
func _text(line: String) -> Label:
	var label := Label.new()
	label.text = line
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = UIKit.size("dialog_width")
	return label


# A Town's name, or its id written out.
func _name(town_id: String) -> String:
	for town: Dictionary in _towns:
		if town["id"] == town_id and town["name"] != null:
			return town["name"]
	return town_id.capitalize()
