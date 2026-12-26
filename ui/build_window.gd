extends Control
## HoMM3's window about one building: its picture and description, whether it can
## be built and what it costs. Add it over a screen; it frees itself when
## answered and returns the focus. research() makes the same window for a Mage
## Guild research.

signal confirmed
signal cancelled

const PATH := "res://ui/build_window.gd"
const WINDOW := Vector2(395, 520)
## Its places are in data/window_layouts.json (WindowLayout), window "build".
const LAYOUT := "build"

static var TITLE: Rect2:
	get: return WindowLayout.rect(LAYOUT, "title")
static var PICTURE: Rect2:
	get: return WindowLayout.rect(LAYOUT, "picture")
## The text type whose font (HoMM3's small one) a description too long for its box is written in.
const SMALL_FONT_TYPE := &"HommCardName"
static var DESCRIPTION: Rect2:
	get: return WindowLayout.rect(LAYOUT, "description")
static var STATE: Rect2:
	get: return WindowLayout.rect(LAYOUT, "state")
## The height of the creature's line at the top of the state.
const JOINS_HEIGHT := 18.0
## A space no line breaks at.
static var HARD_SPACE := String.chr(0xA0)
static var COST: Rect2:
	get: return WindowLayout.rect(LAYOUT, "cost")
static var COST_STEP: Vector2:
	get: return WindowLayout.point(LAYOUT, "cost_step")
const COSTS_PER_ROW := 4
static var OK: Rect2:
	get: return WindowLayout.rect(LAYOUT, "ok")
static var CANCEL: Rect2:
	get: return WindowLayout.rect(LAYOUT, "cancel")
static var STATUS: Rect2:
	get: return WindowLayout.rect(LAYOUT, "status")
## A built Grail building's Ultimate Prestige button, where Buy would be.
static var PRESTIGE: Rect2:
	get: return WindowLayout.rect(LAYOUT, "prestige")

var ok_button: HommButton
var cancel_button: HommButton
## A built Grail building's Ultimate Prestige button (add_prestige); null otherwise.
var prestige_button: HommButton
## What the window says, for tests.
var state_text := ""
## What the description box says, with braces round the keywords that are
## written in gold: those of this game's own text, where it isn't HoMM3's.
var description_text := ""
## The line about the creature joining, its keywords in gold, over the state;
## null without one.
var joins_label: RichTextLabel

var _previous_focus: Control


## With no building_id the window is empty until research() fills it.
func _init(town_id := "", building_id := "") -> void:
	if building_id.is_empty():
		return
	var entry := TownRules.building(town_id, building_id)
	var status := TownRules.status(town_id, building_id)
	var built := status == "built"
	var window := _frame(entry["name"] if built else "Build %s" % entry["name"],
			AssetDB.get_texture("town/%s/icon/%s" % [town_id, building_id]), true)
	# A keep's or horde's own text names HoMM3's growth, not this game's.
	# How much each creature gains is on the building's card.
	var growth := AllyGrowth.building_rows(town_id, building_id)
	var description: String = AssetDB.get_texts("text/town/" + town_id).get(building_id, "")
	# Where this game does something else than HoMM3's text says, its own words
	# stand there instead, their keywords in gold so the difference is seen.
	var notes := InfoCards.building_notes(town_id, building_id)
	if not notes.is_empty():
		description = " ".join(notes)
	if not growth.is_empty():
		description = UIText.t(AllyGrowth.GROWTH_KEYWORDS)
	# A horde adds to one creature: which, and how many.
	if entry.has("horde") and growth.size() == 1:
		description = UIText.t("%s: %s {%s} each Week.") % [UIText.t(AllyGrowth.GROWTH_KEYWORDS), growth[0][0], growth[0][1]]
	# The Grail building's own text names HoMM3's income and its Town extra.
	if entry.has("growth_percent") and not growth.is_empty():
		# Kept to the box's three lines.
		description = UIText.t("%s: %s. {+%d Gold each Day} of a run. Its Heroes go on the {Artifact hunt}.") % [
				UIText.t(AllyGrowth.GROWTH_KEYWORDS), growth[0][1], int(entry.get("gold_per_day", 0))]
	# The building's own words in buildings.json win over all of these.
	description = entry.get("description", description)
	description_text = description
	if InfoCards.KEYWORD_OPEN in description:
		_keywords(window, DESCRIPTION, description, &"")
	else:
		_wrapped(window, DESCRIPTION, description, &"")
	state_text = _state_text(town_id, entry, status)
	# The buildings it waits for keep their names whole where the line breaks.
	var said := state_text
	for id: String in TownRules.missing_requirements(town_id, building_id):
		var name := TownRules.building_name(town_id, id)
		said = said.replace(name, name.replace(" ", HARD_SPACE))
	var joins := _joins_text(town_id, entry)
	if joins.is_empty():
		_wrapped(window, STATE, said, &"HommOutlinedLabel")
	else:
		# The first line of the state, apart so its keywords can be gold.
		joins_label = _keywords(window, Rect2(STATE.position, Vector2(STATE.size.x, JOINS_HEIGHT)), joins,
				&"HommOutlinedLabel")
		_wrapped(window, Rect2(STATE.position + Vector2(0, JOINS_HEIGHT), STATE.size - Vector2(0, JOINS_HEIGHT)),
				said.trim_prefix(InfoCards.plain(joins) + "\n"), &"HommOutlinedLabel")
	if not built:
		_show_cost(window, entry["cost"])
	_add_buttons(window, built, status == "available", "Build %s" % entry["name"])


## The window for a Mage Guild research, laid out as a building's: its picture
## (at its own size), what it does, whether it can be bought, and its cost in
## the resources' pictures; Buy and Cancel. status is MageGuild.status()'s.
## With no description (a rolled scroll) the box stays empty.
static func research(title: String, picture: Texture2D, description: String, state: String, cost: Dictionary,
		status: String) -> Control:
	var result: Control = load(PATH).new()
	var window: ArtWindow = result._frame(title, picture, false)
	result.description_text = description
	result._wrapped(window, DESCRIPTION, description, &"")
	result.state_text = state
	result._wrapped(window, STATE, state, &"HommOutlinedLabel")
	if status != "researched" and not cost.is_empty():
		result._show_cost(window, cost)
	result._add_buttons(window, status == "researched", status == "available", UIText.t("Research %s") % title)
	return result


# The window's frame, centred, with its title and picture. fill: the picture
# grows to the picture box, else it keeps its own size.
func _frame(title: String, picture: Texture2D, fill: bool) -> ArtWindow:
	var center := UIKit.center_window(self)
	var window := ArtWindow.new("ui/town/build_bg", WINDOW)
	center.add_child(window)
	window.label(TITLE, title, &"HommHeading")
	var icon := TextureRect.new()
	icon.texture = picture
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED if fill else TextureRect.STRETCH_KEEP_CENTERED
	icon.position = PICTURE.position
	icon.size = PICTURE.size
	window.add_child(icon)
	return window


# The status bar, Buy (hidden once done, greyed unless it can be bought) and Cancel.
func _add_buttons(window: ArtWindow, done: bool, can_buy: bool, buy_hint: String) -> void:
	window.status_bar(STATUS)
	ok_button = window.image_button("ui/buy", "Buy", OK, buy_hint)
	cancel_button = window.image_button("ui/cancel", "Cancel", CANCEL, UIText.t("Close this window"))
	if done:
		ok_button.hide()
	ok_button.set_enabled(can_buy)
	ok_button.pressed.connect(_answer.bind(confirmed))
	cancel_button.pressed.connect(_answer.bind(cancelled))


## Ultimate Prestige's button in Buy's place, once the building is built: it
## closes the window and runs action.
func add_prestige(action: Callable) -> HommButton:
	prestige_button = HommButton.new(UIText.t("Ultimate Prestige"),
			UIText.t("Give up every unlock for a badge on the main menu, and no other reward"))
	prestige_button.custom_minimum_size = PRESTIGE.size
	prestige_button.position = PRESTIGE.position
	prestige_button.size = PRESTIGE.size
	cancel_button.get_parent().add_child(prestige_button)
	prestige_button.pressed.connect(func() -> void:
		_answer(cancelled)
		action.call())
	UIKit.link_focus([prestige_button, cancel_button], true)
	# Tab goes between the two as well.
	for pair: Array in [[prestige_button, cancel_button], [cancel_button, prestige_button]]:
		var button: Control = pair[0]
		button.focus_next = button.get_path_to(pair[1])
		button.focus_previous = button.focus_next
	return prestige_button


# Remembers who had the keyboard, and keeps it on Buy and Cancel.
func _ready() -> void:
	_previous_focus = get_viewport().gui_get_focus_owner()
	# Keyboard and gamepad stay on the window's own two buttons.
	var other := cancel_button if ok_button.disabled else ok_button
	for pair: Array in [[ok_button, cancel_button], [cancel_button, other]]:
		var button: Control = pair[0]
		var next: NodePath = button.get_path_to(pair[1])
		button.focus_neighbor_left = next
		button.focus_neighbor_right = next
		button.focus_neighbor_top = NodePath(".")
		button.focus_neighbor_bottom = NodePath(".")
		button.focus_next = next
		button.focus_previous = next
	(cancel_button if ok_button.disabled else ok_button).grab_focus()


# Escape (not a mouse button) cancels.
func _input(event: InputEvent) -> void:
	if event is not InputEventMouse and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_answer(cancelled)


# Closes once, gives the keyboard back, then answers.
func _answer(answer: Signal) -> void:
	if is_queued_for_deletion():
		return
	queue_free()
	if is_instance_valid(_previous_focus) and _previous_focus.is_inside_tree():
		_previous_focus.grab_focus()
	answer.emit()


# "<Creature> joins you in every run." for a dwelling, "" otherwise.
func _joins_text(town_id: String, entry: Dictionary) -> String:
	if not entry.has("creature"):
		return ""
	var name := String(entry["creature"]).capitalize()
	for creature: Dictionary in ContentFilter.creatures(town_id):
		if creature["id"] == entry["creature"]:
			name = creature["name"]
	return UIText.t("%s {joins you in every run}.") % name


# Whether it can be built, and what it lacks; a dwelling's creature first.
func _state_text(town_id: String, entry: Dictionary, status: String) -> String:
	var lines: Array[String] = []
	if entry.has("creature"):
		lines.append(InfoCards.plain(_joins_text(town_id, entry)))
	match status:
		"built":
			lines.append(UIText.t("Already built."))
		"available":
			lines.append(UIText.t("All requirements are met."))
		"unaffordable":
			lines.append(UIText.t("Not enough resources."))
		"locked":
			var missing: Array = TownRules.missing_requirements(town_id, entry["id"]).map(
					func(id: String) -> String: return TownRules.building_name(town_id, id))
			if TownRules.needs_grail(town_id, entry["id"]):
				missing.append(UIText.t(TownRules.GRAIL_NEEDED))
			lines.append("Requires: " + ", ".join(missing))
	return "\n".join(lines)


# Each resource's picture over its amount, red where there isn't enough.
func _show_cost(window: ArtWindow, cost: Dictionary) -> void:
	var needed := TownRules.RESOURCES.filter(func(r: String) -> bool: return cost.has(r))
	var short := TownRules.missing_resources(cost)
	var owned := SaveData.resources()
	for i in needed.size():
		var resource: String = needed[i]
		var row := i / COSTS_PER_ROW
		var in_row := mini(needed.size() - row * COSTS_PER_ROW, COSTS_PER_ROW)
		var middle := COST.get_center().x + (i % COSTS_PER_ROW - (in_row - 1) / 2.0) * COST_STEP.x
		var top := COST.position.y + row * COST_STEP.y
		window.picture("ui/resource/" + resource, Vector2(roundf(middle - 16.0), top))
		var text := str(int(cost[resource]))
		if short.has(resource):
			text = "%d/%d" % [int(owned.get(resource, 0)), int(cost[resource])]
		var amount := window.label(Rect2(middle - COST_STEP.x / 2.0, top + 34.0, COST_STEP.x, 18.0), text)
		if short.has(resource):
			amount.add_theme_color_override("font_color", theme.get_color("town_unaffordable", "UIKit"))


# A text with gold {keywords}, in the middle of its box as a label is. Too
# long for the box, it is written in HoMM3's small font (SMALL_FONT_TYPE's).
func _keywords(window: ArtWindow, rect: Rect2, text: String, variation: StringName) -> RichTextLabel:
	var line := InfoCards.keyword_label(text, int(rect.size.x), variation)
	line.fit_content = false
	line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	window.add_child(line)
	line.position = rect.position
	line.size = rect.size
	var plain := UIText.t(text).replace(InfoCards.KEYWORD_OPEN, "").replace(InfoCards.KEYWORD_CLOSE, "")
	if _too_tall(plain, rect, line.get_theme_font("normal_font"), line.get_theme_font_size("normal_font_size")) \
			and UIKit.theme().has_font("font", SMALL_FONT_TYPE):
		line.add_theme_font_override("normal_font", UIKit.theme().get_font("font", SMALL_FONT_TYPE))
		line.add_theme_font_size_override("normal_font_size", UIKit.theme().get_font_size("font_size", SMALL_FONT_TYPE))
	return line


# Whether text, wrapped to the box's width in a font, is taller than the box.
static func _too_tall(text: String, rect: Rect2, font: Font, font_size: int) -> bool:
	if font == null:
		return false
	var drawn := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, font_size)
	return drawn.y > rect.size.y


# Wrapped in its box; too long for it, in HoMM3's small font.
func _wrapped(window: ArtWindow, rect: Rect2, text: String, variation: StringName) -> Label:
	var line := window.label(rect, UIKit.balanced(text, rect.size.x, variation), variation)
	line.clip_text = false
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if _too_tall(line.text, rect, line.get_theme_font("font"), line.get_theme_font_size("font_size")) \
			and UIKit.theme().has_font("font", SMALL_FONT_TYPE):
		line.add_theme_font_override("font", UIKit.theme().get_font("font", SMALL_FONT_TYPE))
		line.add_theme_font_size_override("font_size", UIKit.theme().get_font_size("font_size", SMALL_FONT_TYPE))
	return line
