extends Control
## One level-up, laid out as HoMM3's window: the Hero, the primary skill gained
## and the choices as pictures. Left and right move between them, and Space, Enter,
## E or F takes one; with the mouse, click one and then the check mark. A choice
## must be made, so it can't be cancelled. Set it up before adding it, with one
## offer at least: with none, the run shows no window.
##
## With research from the Hero's Town's Mage Guild it also has Reroll and Banish
## (their keys: level_up_reroll and level_up_banish), which ask the run for other
## skills in place of those shown; the run answers with show_offers().

signal chosen(offer: Dictionary)
## The selected card's index: the run draws all the skills again, or only that one.
signal reroll_requested(index: int)
signal banish_requested(index: int)

const PRIMARY_NAMES := {
	"attack": "Attack", "defense": "Defense", "spell_power": "Spell Power", "knowledge": "Knowledge",
}
const BACKGROUND := "ui/level_up_bg"
const WINDOW := Vector2(385, 470)
## Its places are in data/window_layouts.json (WindowLayout), window "level_up".
const LAYOUT := "level_up"

## Where things are on the window's art.
static var TITLE: Rect2:
	get: return WindowLayout.rect(LAYOUT, "title")
static var PORTRAIT: Rect2:
	get: return WindowLayout.rect(LAYOUT, "portrait")
static var LEVEL_LINE: Rect2:
	get: return WindowLayout.rect(LAYOUT, "level_line")
static var PRIMARY_ICON: Rect2:
	get: return WindowLayout.rect(LAYOUT, "primary_icon")
static var PRIMARY_LINE: Rect2:
	get: return WindowLayout.rect(LAYOUT, "primary_line")
static var PRIMARY_APART: float:
	get: return WindowLayout.point(LAYOUT, "primary_apart").x
## The frame painted round the primary skill's picture, and the leather the
## window is painted from with its pixel in the window's top left corner: with a
## skill lost too, the frame is covered and each of the two gets a copy of it.
const PRIMARY_FRAME := Rect2i(169, 186, 51, 51)
const LEATHER := "ui/leather"
const LEATHER_AT := Vector2i(206, 55)
static var PROMPT: Rect2:
	get: return WindowLayout.rect(LAYOUT, "prompt")
const CHOICES_TOP := 311.0
static var CHOICE_BOX: Vector2:
	get: return WindowLayout.size(LAYOUT, "choice_box")
const CHOICE_SPACING := 116.0
const CHOICE_NAME_HEIGHT := 34.0
const OR_WIDTH := 24.0
static var OK: Rect2:
	get: return WindowLayout.rect(LAYOUT, "ok")
static var REROLL_BUTTON: Rect2:
	get: return WindowLayout.rect(LAYOUT, "reroll_button")
static var BANISH_BUTTON: Rect2:
	get: return WindowLayout.rect(LAYOUT, "banish_button")
## Reroll's and Banish's art: the check mark button's without its check, and the
## edge kept as it is (its margin in tools/importer/asset_map.json).
const BLANK_ART := "ui/ok_blank_"
const BLANK_MARGIN := 4.0
## show_offers' effects, and what each sounds like.
const REROLL := "reroll"
const BANISH := "banish"
const EFFECT_SOUNDS := {REROLL: "sfx/scroll", BANISH: "sfx/magic_resist"}
## How far outside its picture the selected choice's frame stands, and an
## Ultimate choice's golden frame outside that.
const SELECT_MARGIN := 3.0
const ULTIMATE_FRAME := 3.0
## Between the window and a choice's card beside it, and the least kept free
## between a card and the view's edge (feel.json level_up.side_cards).
const SIDE_GAP := 8.0
const SIDE_MARGIN := 4.0
## How wide the text of a card beside the window is: narrower than a right-click
## card's (UIKit info_width), so a card fits between the window and the view's edge.
const SIDE_CARD_WIDTH := 280
## The tint of the card of the choice not selected.
const SIDE_UNSELECTED := Color(0.72, 0.72, 0.72)

var _hero: Hero
var _level := 1
var _primary := ""
var _lost := ""
var _offers: Array = []
var _armed := false
var _selected := 0
var _cards: Array[ChoiceIcon] = []
var _ok: HommButton
## Shown only with the research; greyed with none left or no skill selected.
var reroll_button: HommButton
var banish_button: HommButton
## From the run: {rerolls, banishes, can_reroll, can_banish, single}.
var _charges: Dictionary = {}
var _window_art: Control
## The pictures of cards rerolled or banished, while they are still going.
var leaving_cards: Array[TextureRect] = []
## The golden frames round the choices that reach Ultimate, by card index.
var ultimate_frames: Dictionary[int, ReferenceRect] = {}
## The cards and their words, rebuilt by show_offers().
var _choices: Control
## Each choice's card beside the window, by choice (side_cards); null entries
## for those not shown.
var side_cards: Array[Control] = []
var _side_holder: Control


## Who levelled, to which level, the primary skill gained ("" for none), the
## choices and the primary skill lost (Impossible+; "" for none).
func setup(hero: Hero, level: int, primary: String, offers: Array, lost := "") -> void:
	_hero = hero
	_level = level
	_primary = primary
	_lost = lost
	_offers = offers


## The choice now selected.
func selected() -> Dictionary:
	return _offers[_selected]


## How many rerolls and banishes are left, and whether the Town has them at all
## (Run._level_charges()).
func set_charges(charges: Dictionary) -> void:
	_charges = charges
	if is_node_ready():
		_show_charges()


## Other choices in place of those shown, after a reroll or banish. effect
## (REROLL or BANISH) shows the cards at the indexes in which going: a
## rerolled one turns over into the new one, a banished one burns away.
func show_offers(offers: Array, effect := "", which: Array = []) -> void:
	var leaving: Array = []
	for i: int in which:
		if i >= 0 and i < _cards.size() and i < _offers.size():
			leaving.append([i, AssetDB.get_texture(_offers[i]["icon"]), _cards[i].position])
	_offers = offers
	_build_choices()
	if effect.is_empty() or leaving.is_empty():
		return
	AudioDB.play_sfx(EFFECT_SOUNDS.get(effect, "sfx/button"))
	for entry: Array in leaving:
		_play_leaving(effect, entry[0], entry[1], entry[2])


# The old card's picture goes its way over the new card, which comes in after.
func _play_leaving(effect: String, index: int, picture: Texture2D, at: Vector2) -> void:
	var feel: Dictionary = JsonFile.feel("level_up")
	var ghost := TextureRect.new()
	ghost.texture = picture
	ghost.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	ghost.position = at
	ghost.size = CHOICE_BOX
	ghost.pivot_offset = CHOICE_BOX / 2.0
	ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_window_art.add_child(ghost)
	leaving_cards.append(ghost)
	var card: ChoiceIcon = _cards[index] if index < _cards.size() else null
	if card != null:
		card.pivot_offset = CHOICE_BOX / 2.0
	var out := ghost.create_tween().set_parallel()
	var seconds: float
	if effect == BANISH:
		seconds = float(feel["banish_seconds"])
		var burnt: Color = theme.get_color("town_unaffordable", "UIKit")
		burnt.a = 0.0
		out.tween_property(ghost, "modulate", burnt, seconds).set_ease(Tween.EASE_IN)
		out.tween_property(ghost, "scale", Vector2.ONE * float(feel["banish_scale"]), seconds).set_ease(Tween.EASE_IN)
		out.tween_property(ghost, "rotation", float(feel["banish_turn"]), seconds).set_ease(Tween.EASE_IN)
		out.tween_property(ghost, "position:y", at.y - float(feel["banish_rise"]), seconds)
		if card != null:
			card.modulate.a = 0.0
			card.create_tween().tween_property(card, "modulate:a", 1.0, seconds / 2.0).set_delay(seconds / 2.0)
	else:
		seconds = float(feel["reroll_seconds"])
		out.tween_property(ghost, "scale:x", 0.0, seconds / 2.0).set_ease(Tween.EASE_IN)
		if card != null:
			card.scale.x = 0.0
			card.create_tween().tween_property(card, "scale:x", 1.0, seconds / 2.0).set_delay(seconds / 2.0) \
					.set_ease(Tween.EASE_OUT)
	out.chain().tween_callback(func() -> void:
		leaving_cards.erase(ghost)
		ghost.queue_free())


# Lays out the window: the Hero, the level and primary skill, OK, Reroll and
# Banish, and the choices; a key held from play can't pick at once.
func _ready() -> void:
	var center := UIKit.center_window(self)
	var window := _window()
	center.add_child(window)
	if _has_side_cards():
		# Over the map, so the cards beside it stay clear of the panel.
		center.offset_right = -UIKit.size("hud_panel_width")
		_side_holder = Control.new()
		_side_holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_side_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_side_holder)
		window.item_rect_changed.connect(_place_side_cards)

	var data := HeroData.find(_hero.hero_id)
	var hero_name: String = data.get("name", _hero.hero_id.capitalize())
	var class_title: String = LevelUpPool.class_of(_hero).get("name", "")
	_label(window, TITLE, GameText.line(GameText.GENERAL, "level_up_title", "%s rises a level.") % hero_name)
	_picture(window, PORTRAIT, "hero/%s/portrait" % _hero.hero_id)
	_label(window, LEVEL_LINE, GameText.line(GameText.GENERAL, "level_up_line", "%s: level %d %s.") % [hero_name, _level, class_title])
	# Alone in the middle, or the one gained and the one lost evenly on its two sides.
	var aside := 0.0 if _primary.is_empty() or _lost.is_empty() else roundf(PRIMARY_APART / 2.0)
	if aside > 0.0:
		_part_frames(window, aside)
	if not _primary.is_empty():
		_show_primary(window, _primary, "+1", -aside)
	if not _lost.is_empty():
		_show_primary(window, _lost, "-1", aside) \
				.add_theme_color_override("font_color", theme.get_color("town_unaffordable", "UIKit"))

	_label(window, PROMPT, UIText.t("Your hero may learn the following:"), &"HommOutlinedLabel", true)
	_window_art = window

	_ok = _ok_button()
	# For the mouse only: keys take a choice from its picture.
	_ok.focus_mode = Control.FOCUS_NONE
	_ok.position = OK.position
	_ok.size = OK.size
	_ok.pressed.connect(func() -> void: _choose(_offers[_selected]))
	window.add_child(_ok)
	reroll_button = _charge_button(REROLL_BUTTON)
	reroll_button.pressed.connect(func() -> void: reroll_requested.emit(_selected))
	banish_button = _charge_button(BANISH_BUTTON)
	banish_button.pressed.connect(func() -> void: banish_requested.emit(_selected))

	_build_choices()
	# A key still held from play mustn't pick one.
	get_tree().create_timer(JsonFile.feel("level_up")["arm_seconds"], true).timeout.connect(func() -> void: _armed = true)


# The cards, their names and the "or" between them, for the offers as they are now.
func _build_choices() -> void:
	if _choices != null:
		_window_art.remove_child(_choices)
		_choices.queue_free()
	_choices = Control.new()
	_choices.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_choices.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_window_art.add_child(_choices)
	_cards.clear()
	ultimate_frames.clear()
	for i in _offers.size():
		var offer: Dictionary = _offers[i]
		var middle := WINDOW.x / 2.0 + (i - (_offers.size() - 1) / 2.0) * CHOICE_SPACING
		var picture: Texture2D = AssetDB.get_texture(offer["icon"])
		var card := ChoiceIcon.new(picture, CHOICE_BOX)
		# The frame of the one selected hugs the picture, as in HoMM3.
		var shown := picture.get_size().min(CHOICE_BOX)
		card.frame_picture(shown, SELECT_MARGIN)
		card.position = Vector2(roundf(middle - CHOICE_BOX.x / 2.0), CHOICES_TOP)
		card.focus_entered.connect(_select.bind(i))
		card.pressed.connect(_select.bind(i))
		card.gui_input.connect(_on_card_input.bind(card, i))
		InfoPopup.attach(card, InfoCards.offer.bind(offer, _hero))
		_choices.add_child(card)
		_cards.append(card)
		var level_name := _level_name(offer)
		var name_line: String = offer["name"] if level_name.is_empty() else "%s\n%s" % [level_name, offer["name"]]
		var name_top := CHOICES_TOP + CHOICE_BOX.y + 2.0
		var words := _label(_choices, Rect2(middle - CHOICE_SPACING / 2.0, name_top, CHOICE_SPACING, CHOICE_NAME_HEIGHT),
				name_line, &"HommOutlinedLabel")
		if int(offer.get("to", 0)) > Ultimate.BASE_LEVELS:
			words.add_theme_color_override("font_color", theme.get_color("font_color", "HommHeading"))
			ultimate_frames[i] = _ultimate_frame(card, shown)
		if i > 0:
			_label(_choices, Rect2(middle - CHOICE_SPACING / 2.0 - OR_WIDTH / 2.0, CHOICES_TOP, OR_WIDTH,
					CHOICE_BOX.y), "or")
	_link_focus()
	_selected = clampi(_selected, 0, _cards.size() - 1)
	_cards[_selected].grab_focus()
	_select(_selected)


# A choice that reaches Ultimate stands out: a golden frame round its picture
# that glows and dims, and its words in gold.
func _ultimate_frame(card: ChoiceIcon, shown: Vector2) -> ReferenceRect:
	var frame := ReferenceRect.new()
	frame.editor_only = false
	frame.border_width = 2.0
	frame.border_color = theme.get_color("font_color", "HommHeading")
	var out := SELECT_MARGIN + ULTIMATE_FRAME
	frame.position = card.position + ((CHOICE_BOX - shown) / 2.0).floor() - Vector2.ONE * out
	frame.size = shown + Vector2.ONE * out * 2.0
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_choices.add_child(frame)
	var feel: Dictionary = JsonFile.feel("level_up")
	var glow := frame.create_tween().set_loops()
	glow.tween_property(frame, "modulate:a", float(feel["ultimate_dim"]), float(feel["ultimate_pulse_seconds"]) / 2.0)
	glow.tween_property(frame, "modulate:a", 1.0, float(feel["ultimate_pulse_seconds"]) / 2.0)
	return frame


# For the mouse only, like OK: keys reroll and banish from a card.
func _charge_button(rect: Rect2) -> HommButton:
	var button := HommButton.new()
	button.focus_mode = Control.FOCUS_NONE
	var normal := _leather("normal")
	if normal != null:
		var pressed_box := _leather("pressed")
		button.add_theme_stylebox_override("normal", normal)
		button.add_theme_stylebox_override("disabled", normal)
		button.add_theme_stylebox_override("hover", _leather("hover"))
		button.add_theme_stylebox_override("pressed", pressed_box)
		button.add_theme_stylebox_override("hover_pressed", pressed_box)
		button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		for color: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			button.add_theme_color_override(color, theme.get_color("font_color", "HommHeading"))
	button.custom_minimum_size = rect.size
	button.position = rect.position
	button.size = rect.size
	_window_art.add_child(button)
	return button


# The check mark button's picture for a state, without its check; null without the art.
func _leather(state: String) -> StyleBoxTexture:
	if not AssetDB.has_texture(BLANK_ART + state):
		return null
	var box := StyleBoxTexture.new()
	box.texture = AssetDB.get_texture(BLANK_ART + state)
	box.set_texture_margin_all(BLANK_MARGIN)
	box.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	box.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	return box


# Reroll and Banish: shown with the research, with what is left, greyed when
# they can't be used on the card selected.
func _show_charges() -> void:
	var skill: bool = _selected < _offers.size() and _offers[_selected]["kind"] == "skill"
	var any_skill := _offers.any(func(offer: Dictionary) -> bool: return offer["kind"] == "skill")
	var rerolls := int(_charges.get("rerolls", 0))
	var banishes := int(_charges.get("banishes", 0))
	reroll_button.visible = _charges.get("can_reroll", false)
	reroll_button.text = "Reroll (%d)" % rerolls
	var single: bool = _charges.get("single", false) and not LevelUpPool.all_basic(_offers)
	reroll_button.disabled = rerolls <= 0 or not (skill if single else any_skill) or not _charges.get("others", true)
	banish_button.visible = _charges.get("can_banish", false)
	banish_button.text = "Banish (%d)" % banishes
	banish_button.disabled = banishes <= 0 or not skill


# The level an offer would reach, or "" for one without levels.
func _level_name(offer: Dictionary) -> String:
	var to := int(offer.get("to", 0))
	return LevelUpPool.LEVEL_NAMES[to - 1] if to > 0 and not offer.get("name_only", false) else ""


# Swallowed so the run's leave prompt doesn't open over the choice.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()


# Frames that card; Reroll and Banish follow it.
func _select(index: int) -> void:
	_selected = index
	for i in _cards.size():
		_cards[i].set_chosen(i == index)
	_show_charges()
	if _has_side_cards():
		_build_side_cards()


# Whether the choices' cards show beside the window (feel.json level_up.side_cards).
func _has_side_cards() -> bool:
	return bool(JsonFile.feel("level_up").get("side_cards", false))


# With two choices, each one's card on its side of the window, the one not
# selected dimmed; with another number, only the selected one's, at the left.
func _build_side_cards() -> void:
	for child in _side_holder.get_children():
		_side_holder.remove_child(child)
		child.queue_free()
	side_cards.clear()
	for i in _offers.size():
		var card: Control = InfoCards.offer(_offers[i], _hero, SIDE_CARD_WIDTH) \
				if _offers.size() == 2 or i == _selected else null
		side_cards.append(card)
		if card == null:
			continue
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for part in card.find_children("*", "Control", true, false):
			(part as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.modulate = Color.WHITE if i == _selected else SIDE_UNSELECTED
		_side_holder.add_child(card)
		card.resized.connect(_place_side_cards)
	_place_side_cards()


# Each card against its side of the window, level with its middle, on the screen.
func _place_side_cards() -> void:
	if _window_art == null or _side_holder == null:
		return
	var window := _window_art.get_global_rect()
	var view := get_viewport_rect().size
	for i in side_cards.size():
		var card := side_cards[i]
		if card == null:
			continue
		var right := side_cards.size() == 2 and i == 1
		var at := Vector2(window.end.x + SIDE_GAP if right else window.position.x - SIDE_GAP - card.size.x,
				window.get_center().y - card.size.y / 2.0)
		at.x = clampf(at.x, SIDE_MARGIN, maxf(view.x - card.size.x - SIDE_MARGIN, SIDE_MARGIN))
		at.y = clampf(at.y, SIDE_MARGIN, maxf(view.y - card.size.y - SIDE_MARGIN, SIDE_MARGIN))
		card.global_position = at.floor()


# Handled here, before the button would take Space or Enter as a click.
func _on_card_input(event: InputEvent, card: ChoiceIcon, index: int) -> void:
	if event.is_action_pressed("ui_accept") or event.is_action_pressed("level_up_pick"):
		card.accept_event()
		_select(index)
		if _armed:
			AudioDB.play_sfx("sfx/button")
		_choose(_offers[index])
	elif event.is_action_pressed("level_up_reroll") or event.is_action_pressed("level_up_banish"):
		card.accept_event()
		_select(index)
		var button := reroll_button if event.is_action_pressed("level_up_reroll") else banish_button
		if _armed and button.visible and not button.disabled:
			button.pressed.emit()


# Answers once, after the short wait.
func _choose(offer: Dictionary) -> void:
	if _armed:
		_armed = false
		chosen.emit(offer)


# The window's art, or a plain panel without it.
func _window() -> Control:
	var window: Control
	if AssetDB.has_texture(BACKGROUND):
		var art := TextureRect.new()
		art.texture = AssetDB.get_texture(BACKGROUND)
		window = art
	else:
		window = Panel.new()
		window.theme_type_variation = &"HommWindow"
		window.add_theme_stylebox_override("panel", theme.get_stylebox("panel", "HommWindow"))
	window.custom_minimum_size = WINDOW
	return window


# A centred label in a rect.
func _label(parent: Control, rect: Rect2, text: String, variation := &"", wrap := false) -> Label:
	var label := Label.new()
	# Before the size, or a long line widens the label.
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.text = text
	label.theme_type_variation = variation
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.position = rect.position
	label.size = rect.size
	parent.add_child(label)
	return label


# Covers the painted frame with the window's leather and paints it again that
# far to its left and to its right.
func _part_frames(window: Control, aside: float) -> void:
	if not AssetDB.has_texture(BACKGROUND) or not AssetDB.has_texture(LEATHER):
		return
	window.add_child(UIKit.tiled(LEATHER, PRIMARY_FRAME, PRIMARY_FRAME.position + LEATHER_AT))
	for shift: float in [-aside, aside]:
		window.add_child(UIKit.cut_from(BACKGROUND, PRIMARY_FRAME, Vector2(PRIMARY_FRAME.position) + Vector2(shift, 0.0)))


# A primary skill's picture, shift pixels right of the middle, with its name and
# change under it. Returns those words.
func _show_primary(window: Control, skill: String, change: String, shift: float) -> Label:
	var aside := Vector2(shift, 0.0)
	_picture(window, Rect2(PRIMARY_ICON.position + aside, PRIMARY_ICON.size), "ui/primary/" + skill)
	return _label(window, Rect2(PRIMARY_LINE.position + aside, PRIMARY_LINE.size),
			"%s %s" % [PRIMARY_NAMES.get(skill, skill), change])


# A picture fitted into a rect.
func _picture(parent: Control, rect: Rect2, id: String) -> void:
	var picture := TextureRect.new()
	picture.texture = AssetDB.get_texture(id)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.position = rect.position
	picture.size = rect.size
	parent.add_child(picture)


# The check mark button, or OK without its art.
func _ok_button() -> HommButton:
	if AssetDB.has_texture("ui/ok_normal"):
		return HommImageButton.new("ui/ok")
	var button := HommButton.new("OK")
	button.custom_minimum_size = OK.size
	return button


# Left and right step along the cards; up and down stay put.
func _link_focus() -> void:
	for i in _cards.size():
		var card := _cards[i]
		card.focus_neighbor_left = card.get_path_to(_cards[maxi(i - 1, 0)])
		card.focus_neighbor_right = card.get_path_to(_cards[mini(i + 1, _cards.size() - 1)])
		card.focus_neighbor_top = NodePath(".")
		card.focus_neighbor_bottom = NodePath(".")
