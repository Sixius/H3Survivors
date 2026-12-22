class_name TownPortalWindow
extends Control
## Ultimate Town Portal's choice (docs/ULTIMATE-PLAN.md), in HoMM3's own window
## for choosing a Town to travel to (the Castle Gate's list): every unlocked
## Town by name, one a row. A row is picked, then OK rides there: the run ends
## as a Tactical retreat and the Hero belongs to that Town from then on. Their
## own Town is a plain retreat. The window says nothing but its name and the
## Towns', with the spell's picture between. There is no way out but to ride, unless
## Settings.town_portal_cancel adds Cancel. Add it over the run; it frees itself
## when answered.

signal chosen(town_id: String)
signal cancelled

const ART := "ui/town_portal/bg"
const SELECTED_ART := "ui/town_portal/selected"
## The spell's own picture, in the room the art leaves over the list.
const PICTURE_ART := "spell/town_portal"
const SIZE := Vector2(306, 469)
## Its places are in data/window_layouts.json (WindowLayout), window "town_portal".
const LAYOUT := "town_portal"

static var TITLE: Rect2:
	get: return WindowLayout.rect(LAYOUT, "title")
static var PICTURE: Vector2:
	get: return WindowLayout.point(LAYOUT, "picture")
## The list's first row, and how far down the next is. The art has ROWS of them.
static var ROW: Rect2:
	get: return WindowLayout.rect(LAYOUT, "row")
const ROW_STEP := 25.0
const ROWS := 10
static var OK: Rect2:
	get: return WindowLayout.rect(LAYOUT, "ok")
static var CANCEL: Rect2:
	get: return WindowLayout.rect(LAYOUT, "cancel")
static var STATUS: Rect2:
	get: return WindowLayout.rect(LAYOUT, "status")
## Without Cancel, the art's black place for it (CANCEL and its border) is
## covered with the leather this far to its left.
const CANCEL_BORDER := 2.0
const COVER_FROM := 88.0
const TITLE_TEXT := "Town Portal"

## For tests: a row for each Town, by id.
var town_buttons: Dictionary[String, ChoiceIcon] = {}
var ok_button: HommButton
## Null unless Settings.town_portal_cancel allows backing out.
var cancel_button: HommButton
## The Town whose row is picked.
var selected := ""

var _window: ArtWindow
var _mark: TextureRect
var _names: Dictionary[String, Label] = {}


## town_ids: the Towns to offer, in order (the first ROWS of them). home_id: the
## Hero's own now, picked to begin with, so a slip of a key is a plain retreat
## ; the first Town when it isn't in the list.
func _init(town_ids: Array = [], home_id := "") -> void:
	var center := UIKit.center_window(self)
	_window = ArtWindow.new(ART, SIZE)
	center.add_child(_window)
	_window.label(TITLE, UIText.t(TITLE_TEXT), &"HommHeading")
	if AssetDB.has_texture(PICTURE_ART):
		_window.picture(PICTURE_ART, PICTURE)
	_mark = _window.picture(SELECTED_ART, ROW.position)
	if _mark != null:
		_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shown := town_ids.slice(0, ROWS)
	for i in shown.size():
		var town_id: String = shown[i]
		var town := ArtifactManager.town_name(town_id)
		var rect := Rect2(ROW.position + Vector2(0, i * ROW_STEP), ROW.size)
		var spot := _window.hotspot(rect, "", select.bind(town_id))
		spot.focus_entered.connect(select.bind(town_id))
		town_buttons[town_id] = spot
		_names[town_id] = _window.label(rect, town)
		_names[town_id].mouse_filter = Control.MOUSE_FILTER_IGNORE
	_window.status_bar(STATUS)
	ok_button = _window.image_button("ui/ok", "OK", OK, "")
	ok_button.pressed.connect(_answer.bind(true))
	if Settings.town_portal_cancel:
		cancel_button = _window.image_button("ui/cancel", "Cancel", CANCEL, "")
		cancel_button.pressed.connect(_answer.bind(false))
	elif AssetDB.has_texture(ART):
		var place := CANCEL.grow(CANCEL_BORDER)
		var leather := AtlasTexture.new()
		leather.atlas = AssetDB.get_texture(ART)
		leather.region = Rect2(place.position - Vector2(COVER_FROM, 0.0), place.size)
		var cover := TextureRect.new()
		cover.texture = leather
		cover.position = place.position
		cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_window.add_child(cover)
	if not shown.is_empty():
		select(home_id if home_id in shown else shown[0])


# Starts on the picked row.
func _ready() -> void:
	(town_buttons[selected] if town_buttons.has(selected) else ok_button).grab_focus()


# Escape backs out only when Cancel is there; Enter on a row rides at once.
func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		return
	if event.is_action_pressed("ui_cancel"):
		# Without Cancel there is no backing out: the key does nothing.
		get_viewport().set_input_as_handled()
		if cancel_button != null:
			_answer(false)
	elif event.is_action_pressed("ui_accept") and get_viewport().gui_get_focus_owner() in town_buttons.values():
		get_viewport().set_input_as_handled()
		_answer(true)


## Picks a Town's row; OK rides there.
func select(town_id: String) -> void:
	if not town_buttons.has(town_id):
		return
	selected = town_id
	if _mark != null:
		_mark.position = town_buttons[town_id].position
	for id: String in town_buttons:
		town_buttons[id].set_chosen(_mark == null and id == town_id)
	ok_button.set_enabled(true)


# Closes the window and rides to the picked Town, or backs out.
func _answer(ride: bool) -> void:
	if is_queued_for_deletion() or (ride and selected.is_empty()):
		return
	queue_free()
	if ride:
		chosen.emit(selected)
	else:
		cancelled.emit()
