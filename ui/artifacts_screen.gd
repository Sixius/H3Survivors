extends Control
## A Town's artifact collection, kept between runs, and its presets. Opened from
## New Game, before a run, for the chosen Hero's Town: each Town keeps its own, and
## only its Heroes find and wear them. Each artifact found has one box on the left,
## with how many copies there are when more than one; the figure on the right
## shows what the chosen preset wears, and the run starts in it.
## An artifact in the collection is put on with a click, and a worn one taken off
## the same way. Copies are never worn together: one of each can be worn.
## Each copy goes in one preset only: one worn in another
## preset is locked here unless a spare copy is left.
## During a run (in_run, from the hero screen) it can only be looked at: what is
## worn and the presets change only before a run.

signal closed

const HERO_SCREEN := preload("res://ui/hero_screen.gd")
const SIZE := Vector2(760, 550)
## Its places are in data/window_layouts.json (WindowLayout), window "artifacts_screen".
const LAYOUT := "artifacts_screen"

static var TITLE: Rect2:
	get: return WindowLayout.rect(LAYOUT, "title")
## The figure and its boxes, cut from the hero screen's art without the Hero
## list beside it, and framed all round with the dialog windows' border.
const FIGURE_ART := "ui/hero_screen"
const FIGURE_INSIDE := Rect2i(309, 14, 287, 336)
const BORDER := 14
const EDGE_ART := "ui/window_edge"
const EDGE_MARGIN := 20
## Boxes on the art that nothing fills here (the war machines' and the Spell
## Book's), covered with the leather the art is painted from, grown by
## COVER_GROW for their bevel.
const UNUSED_BOXES: Array[Vector2i] = [Vector2i(499, 22), Vector2i(545, 22), Vector2i(545, 68),
		Vector2i(545, 114), Vector2i(545, 302)]
const LEATHER := "ui/leather"
## The leather's pixel in the art's top left corner.
const LEATHER_AT := Vector2i(96, 7)
const COVER_GROW := 2
## What the art's own corner ornament leaves within the figure's part.
const ORNAMENT_END := Rect2i(588, 14, 8, 8)
static var FIGURE_AT: Vector2:
	get: return WindowLayout.point(LAYOUT, "figure_at")
## An empty box of the hero screen's, drawn behind each one in the collection.
const BOX_REGION := Rect2(318, 135, 44, 44)
static var GRID_AT: Vector2:
	get: return WindowLayout.point(LAYOUT, "grid_at")
const GRID_COLUMNS := 7
const GRID_ROWS := 7
const GRID_STEP := 46.0
## The number of copies, in the box's lower right corner.
static var COUNT: Rect2:
	get: return WindowLayout.rect(LAYOUT, "count")
static var PAGE_BACK: Rect2:
	get: return WindowLayout.rect(LAYOUT, "page_back")
static var PAGE_LINE: Rect2:
	get: return WindowLayout.rect(LAYOUT, "page_line")
static var PAGE_ON: Rect2:
	get: return WindowLayout.rect(LAYOUT, "page_on")
static var TOTALS: Rect2:
	get: return WindowLayout.rect(LAYOUT, "totals")
## Combination artifacts that can be forged now, from one copy of each part.
static var FORGE_LINE: Rect2:
	get: return WindowLayout.rect(LAYOUT, "forge_line")
static var FORGE_AT: Vector2:
	get: return WindowLayout.point(LAYOUT, "forge_at")
const FORGE_SLOTS := 6
static var CLEAR: Rect2:
	get: return WindowLayout.rect(LAYOUT, "clear")
static var PRESET_AT: Vector2:
	get: return WindowLayout.point(LAYOUT, "preset_at")
static var PRESET_SIZE: Vector2:
	get: return WindowLayout.size(LAYOUT, "preset_size")
static var EXIT: Rect2:
	get: return WindowLayout.rect(LAYOUT, "exit")
static var STATUS: Rect2:
	get: return WindowLayout.rect(LAYOUT, "status")
## Whose collection this is, between Take All Off and OK.
static var TOWN_NOTE: Rect2:
	get: return WindowLayout.rect(LAYOUT, "town_note")
## Ultimate's Artifact Forge, in the title's row, once the Town has one.
static var FORGE_BUTTON: Rect2:
	get: return WindowLayout.rect(LAYOUT, "forge_button")
## Over the collection, as in the Forge: shows one slot's artifacts at a time.
static var FILTER_BUTTON: Rect2:
	get: return WindowLayout.rect(LAYOUT, "filter_button")
const FILTER_ALL := ""

## For tests: the boxes now shown.
var collection_spots: Array[ChoiceIcon] = []
var worn_spots: Array[ChoiceIcon] = []
## The figure's boxes with nothing worn, by slot: a click shows that slot's artifacts.
var empty_spots: Dictionary[String, Array] = {}
var preset_buttons: Array[HommButton] = []
var forge_spots: Array[ChoiceIcon] = []
## The frames round the figure's boxes of the slot the filter shows.
var slot_marks: Array[ReferenceRect] = []
var exit_button: HommButton
## Opens the Artifact Forge; null when the Town has none yet, or during a run.
var forge_button: HommButton
## The Artifact Forge, while it is open.
var forge_window: ForgeWindow
## Steps through the slots: the collection shows only that slot's artifacts. A
## click on one of the figure's empty boxes shows that box's slot.
var filter_button: HommButton
## The slot shown, or FILTER_ALL for every artifact.
var slot_filter := FILTER_ALL
## The Town whose collection and presets are shown; set before it is added.
var town_id := ""
## Opened during a run: shown only, nothing put on, taken off, chosen or forged.
## Set before it is added.
var in_run := false

var _window: ArtWindow
## Redrawn whenever something changes.
var _dynamic: Control
var _page := 0


# Lays out the window: title, note, figure, presets, buttons and the parts that
# change (_refresh).
func _ready() -> void:
	var center := UIKit.center_window(self, false)
	_window = ArtWindow.new("", SIZE)
	center.add_child(_window)
	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel", theme.get_stylebox("panel", "HommPanel"))
	panel.size = SIZE
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_window.add_child(panel)
	var town := ArtifactManager.town_name(town_id)
	_window.label(TITLE, "%s Artifacts" % town, &"HommTitle")
	var note := UIText.t("Only %s Heroes find and wear these. Each Town keeps its own") % town
	if in_run:
		note = UIText.t("Artifacts and presets can be changed only before a run")
	_window.label(TOWN_NOTE, note, &"HommOutlinedLabel")
	_build_figure()
	for i in SaveData.ARTIFACT_PRESETS:
		var button := HommButton.new("Preset %d" % (i + 1),
				UIText.t("%s runs start wearing preset %d") % [town, i + 1])
		button.toggle_mode = true
		button.custom_minimum_size = PRESET_SIZE
		button.position = PRESET_AT + Vector2(i * preset_step(), 0)
		button.size = PRESET_SIZE
		button.pressed.connect(choose_preset.bind(i))
		button.set_enabled(not in_run)
		_window.add_child(button)
		preset_buttons.append(button)
	var clear := _text_button(UIText.t("Take All Off"), CLEAR, UIText.t("Empty this preset"))
	clear.pressed.connect(take_all_off)
	clear.set_enabled(not in_run)
	exit_button = _text_button("OK", EXIT, UIText.t("Return to the Hero screen") if in_run else UIText.t("Return to New Game"))
	exit_button.pressed.connect(func() -> void: closed.emit())
	if not in_run and ForgeWindow.available(town_id):
		forge_button = _text_button("Forge", FORGE_BUTTON, UIText.t("Open %s's Artifact Forge") % town)
		forge_button.pressed.connect(open_forge)
		ForgeWindow.mark_button(forge_button)
	filter_button = _text_button("", FILTER_BUTTON, UIText.t("Show the artifacts of one slot at a time"))
	filter_button.pressed.connect(next_filter)
	_dynamic = Control.new()
	_dynamic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_window.add_child(_dynamic)
	_window.status_bar(STATUS)
	_refresh()
	exit_button.grab_focus()


## The mouse wheel over the collection turns its pages.
func _input(event: InputEvent) -> void:
	var wheel := event as InputEventMouseButton
	if wheel == null or not wheel.pressed or not wheel.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		return
	var step := -1 if wheel.button_index == MOUSE_BUTTON_WHEEL_UP else 1
	var grid := Rect2(_window.global_position + GRID_AT, Vector2(GRID_COLUMNS, GRID_ROWS) * GRID_STEP)
	# Not under the question whether to forge.
	if forge_window == null and get_node_or_null("ask_forge") == null and grid.has_point(wheel.global_position):
		get_viewport().set_input_as_handled()
		turn_page(step)


## From one Preset button to the next: together they are as wide as the figure's
## frame over them.
static func preset_step() -> float:
	return (FIGURE_INSIDE.size.x + BORDER * 2.0 - PRESET_SIZE.x) / (SaveData.ARTIFACT_PRESETS - 1)


## To the next page of the collection (1) or the one before (-1), if there is one.
func turn_page(step: int) -> void:
	_page = maxi(_page + step, 0)
	_refresh()


## The page of the collection shown, from 0.
func page() -> int:
	return _page


# Escape closes it, unless the Forge is open over it.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and forge_window == null:
		get_viewport().set_input_as_handled()
		closed.emit()


## The Town's Artifact Forge, over this screen; what it forged or trashed shows
## here when it closes.
func open_forge() -> ForgeWindow:
	if in_run or forge_window != null:
		return forge_window
	forge_window = ForgeWindow.new()
	forge_window.town_id = town_id
	forge_window.closed.connect(close_forge)
	UIKit.open_over(self, forge_window)
	return forge_window


## Closes the Forge; the collection shows what it changed.
func close_forge() -> void:
	if forge_window == null:
		return
	forge_window.queue_free()
	forge_window = null
	_refresh()
	exit_button.grab_focus()


## The slots the filter steps through: every slot the collection has an artifact
## of, in artifacts.json's order, after FILTER_ALL.
func filters() -> Array[String]:
	var slot_order: Variant = JsonFile.cached_field(ArtifactManager.PATH, "slots")
	var result: Array[String] = [FILTER_ALL]
	var owned := SaveData.artifacts(town_id)
	for slot: String in slot_order.keys() if slot_order is Dictionary else []:
		if owned.keys().any(func(id: String) -> bool: return ArtifactManager.find(id).get("slot", "") == slot):
			result.append(slot)
	return result


## Shows the next slot's artifacts only; after the last, all again.
func next_filter() -> void:
	var all := filters()
	slot_filter = all[(all.find(slot_filter) + 1) % all.size()]
	_page = 0
	_refresh()


## Shows only a slot's artifacts, or all again when it was shown already: a click
## on one of the figure's empty boxes.
func toggle_filter(slot: String) -> void:
	slot_filter = FILTER_ALL if slot_filter == slot else slot
	_page = 0
	_refresh()


## What the chosen preset wears.
func worn() -> Array:
	return SaveData.artifact_preset(town_id, SaveData.chosen_artifact_preset(town_id))


## Makes that preset the one runs start wearing.
func choose_preset(index: int) -> void:
	if in_run:
		return
	SaveData.choose_artifact_preset(town_id, index)
	_refresh()


## Puts a collected artifact on in the chosen preset, unless every copy is worn
## in the other presets.
func put_on(artifact_id: String) -> void:
	if not artifact_id in worn() and locked_by(artifact_id).size() > 0:
		return
	_set_worn(ArtifactManager.put_on(worn(), artifact_id))


## The other presets (numbered from 1) wearing an artifact, when they wear every
## copy of it; empty while a copy is free for the chosen preset.
func locked_by(artifact_id: String) -> Array[int]:
	var chosen := SaveData.chosen_artifact_preset(town_id)
	var others: Array[int] = []
	for i in SaveData.ARTIFACT_PRESETS:
		if i != chosen and artifact_id in SaveData.artifact_preset(town_id, i):
			others.append(i + 1)
	if others.size() < int(SaveData.artifacts(town_id).get(artifact_id, 0)):
		others.clear()
	return others


## Takes an artifact off in the chosen preset.
func take_off(artifact_id: String) -> void:
	var ids := worn()
	ids.erase(artifact_id)
	_set_worn(ids)


## Empties the chosen preset.
func take_all_off() -> void:
	_set_worn([])


## Combination artifacts whose every part is in the collection.
func forgeable() -> Array[String]:
	var owned := SaveData.artifacts(town_id)
	var result: Array[String] = []
	for artifact: Dictionary in ArtifactManager.all():
		if ArtifactManager.can_forge(artifact["id"], owned):
			result.append(artifact["id"])
	return result


## Asks, then forges it from its parts.
func ask_forge(artifact_id: String) -> HommDialog:
	var data := ArtifactManager.find(artifact_id)
	var parts: Array = data["parts"].map(func(part: String) -> String: return ArtifactManager.find(part)["name"])
	var dialog := HommDialog.new("", UIText.t("Forge the %s from the %s? One copy of each is destroyed.")
			% [data["name"], ", ".join(parts)])
	dialog.name = "ask_forge"
	dialog.confirmed.connect(forge.bind(artifact_id))
	add_child(dialog)
	return dialog


## Forges a combination artifact from one copy of each part.
func forge(artifact_id: String) -> void:
	if in_run:
		return
	if SaveData.forge_artifact(town_id, artifact_id):
		AudioDB.play_sfx("sfx/creature_bank")
	_refresh()


## Each artifact in the collection once, by slot, then dearest first.
func kinds() -> Array[String]:
	var owned := SaveData.artifacts(town_id)
	var slot_order: Variant = JsonFile.cached_field(ArtifactManager.PATH, "slots")
	var slots: Array = slot_order.keys() if slot_order is Dictionary else []
	var ids: Array = owned.keys().filter(func(id: String) -> bool:
		var data := ArtifactManager.find(id)
		return not data.is_empty() and (slot_filter == FILTER_ALL or data["slot"] == slot_filter))
	ids.sort_custom(func(a: String, b: String) -> bool:
		var data_a := ArtifactManager.find(a)
		var data_b := ArtifactManager.find(b)
		if data_a["slot"] != data_b["slot"]:
			return slots.find(data_a["slot"]) < slots.find(data_b["slot"])
		return _cost(data_a) > _cost(data_b))
	var result: Array[String] = []
	result.assign(ids)
	return result


# Saves what the chosen preset wears, unless during a run.
func _set_worn(ids: Array) -> void:
	if in_run:
		return
	SaveData.set_artifact_preset(town_id, SaveData.chosen_artifact_preset(town_id), ids)
	_refresh()


# Draws everything that changes afresh, keeping the keyboard on the same box.
func _refresh() -> void:
	var focused_index := -1
	var focused := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if focused is ChoiceIcon and focused in collection_spots:
		focused_index = collection_spots.find(focused)
	# The empty box pressed, as [slot, which of the slot's boxes].
	var focused_empty := []
	for slot: String in empty_spots:
		if focused != null and focused in empty_spots[slot]:
			focused_empty = [slot, empty_spots[slot].find(focused)]
	# Any other box or arrow drawn afresh, by where it stands.
	var focused_at := Vector2.INF
	if focused != null and focused.get_parent() == _dynamic:
		focused_at = focused.position
		focused.release_focus()
	for child in _dynamic.get_children():
		child.queue_free()
	collection_spots.clear()
	worn_spots.clear()
	empty_spots.clear()
	forge_spots.clear()
	slot_marks.clear()
	for i in preset_buttons.size():
		preset_buttons[i].set_pressed_no_signal(i == SaveData.chosen_artifact_preset(town_id))
	filter_button.text = "Filter: %s" % ("All" if slot_filter == FILTER_ALL else slot_filter.capitalize())
	_build_collection()
	_build_slot_marks()
	_build_worn()
	_build_empty()
	_build_totals()
	_build_forge()
	if focused_index >= 0 and not collection_spots.is_empty():
		collection_spots[mini(focused_index, collection_spots.size() - 1)].grab_focus()
	elif not focused_empty.is_empty() and focused_empty[1] < empty_spots.get(focused_empty[0], []).size():
		empty_spots[focused_empty[0]][focused_empty[1]].grab_focus()
	elif focused_at.is_finite():
		var there: Array = _dynamic.get_children().filter(func(child: Node) -> bool:
			return child is HommButton and not child.is_queued_for_deletion() and child.position == focused_at)
		UIKit.refocus(self, there + collection_spots + [exit_button])


# The figure, framed, from the hero screen's art.
func _build_figure() -> void:
	if not AssetDB.has_texture(FIGURE_ART):
		return
	var figure := TextureRect.new()
	figure.texture = bare_figure()
	figure.position = FIGURE_AT
	figure.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_window.add_child(figure)
	if not AssetDB.has_texture(EDGE_ART):
		return
	var edge := NinePatchRect.new()
	edge.texture = AssetDB.get_texture(EDGE_ART)
	for side: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		edge.set_patch_margin(side, EDGE_MARGIN)
	edge.axis_stretch_horizontal = NinePatchRect.AXIS_STRETCH_MODE_TILE
	edge.axis_stretch_vertical = NinePatchRect.AXIS_STRETCH_MODE_TILE
	edge.draw_center = false
	edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	edge.position = FIGURE_AT
	edge.size = figure.texture.get_size()
	_window.add_child(edge)


# A page of the collection's boxes, the page line and its arrows.
func _build_collection() -> void:
	var all := kinds()
	var owned := SaveData.artifacts(town_id)
	var per_page := GRID_COLUMNS * GRID_ROWS
	var pages := maxi(ceili(all.size() / float(per_page)), 1)
	_page = clampi(_page, 0, pages - 1)
	var ids := worn()
	var found := 0
	for id: String in all:
		found += int(owned[id])
	for i in per_page:
		var at := GRID_AT + Vector2(i % GRID_COLUMNS, floorf(i / float(GRID_COLUMNS))) * GRID_STEP
		_box_back(at)
		var index := _page * per_page + i
		if index >= all.size():
			continue
		var id := all[index]
		var data := ArtifactManager.find(id)
		var number := int(owned[id])
		var is_worn: bool = id in ids
		var locked: Array[int] = []
		if not is_worn:
			locked = locked_by(id)
		var hint: String = data["name"]
		if number > 1:
			hint += " (%d copies)" % number
		var action := put_on.bind(id)
		if is_worn:
			hint += ": worn" if in_run else UIText.t(": worn; click to take off")
			action = take_off.bind(id)
		elif not ArtifactManager.is_working(id):
			hint += UIText.t(": not in the game yet")
			action = func() -> void: pass
		elif not locked.is_empty():
			hint += UIText.t(": worn in preset %s") % ", ".join(locked.map(func(n: int) -> String: return str(n)))
			action = func() -> void: pass
		if in_run:
			action = func() -> void: pass
		var spot := _spot(Rect2(at, HERO_SCREEN.SLOT), "artifact/" + id, hint, id, action, not is_worn)
		if is_worn or not locked.is_empty() or not ArtifactManager.is_working(id):
			spot.modulate.a = 0.4
		if number > 1:
			_label(Rect2(at + COUNT.position, COUNT.size), str(number), HORIZONTAL_ALIGNMENT_RIGHT)
		collection_spots.append(spot)
	if all.is_empty():
		_label(PAGE_LINE, UIText.t("Artifacts found in runs are kept here") if slot_filter == FILTER_ALL
				else UIText.t("None found for this slot yet"))
		return
	# With a slot shown, both counts are that slot's.
	var worn_shown: int = ids.size() if slot_filter == FILTER_ALL else ids.filter(func(id: String) -> bool:
		return ArtifactManager.find(id).get("slot", "") == slot_filter).size()
	_label(PAGE_LINE, UIText.t("Page %d of %d   %d found, %d worn") % [_page + 1, pages, found, worn_shown])
	var back := _text_button("<", PAGE_BACK, UIText.t("Previous page"), _dynamic)
	back.set_enabled(_page > 0)
	back.pressed.connect(turn_page.bind(-1))
	var on := _text_button(">", PAGE_ON, UIText.t("Next page"), _dynamic)
	on.set_enabled(_page < pages - 1)
	on.pressed.connect(turn_page.bind(1))


# While the filter shows one slot, the figure's boxes of that slot are framed.
func _build_slot_marks() -> void:
	if slot_filter == FILTER_ALL:
		return
	for place: Vector2 in HERO_SCREEN.WORN.get(slot_filter, []):
		var mark := ReferenceRect.new()
		mark.editor_only = false
		mark.border_width = 2.0
		mark.border_color = theme.get_color("font_color", "HommHeading")
		mark.position = place - _figure_origin() + FIGURE_AT - Vector2.ONE
		mark.size = HERO_SCREEN.SLOT + Vector2.ONE * 2.0
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_dynamic.add_child(mark)
		slot_marks.append(mark)


# What the chosen preset wears, on the figure's boxes.
func _build_worn() -> void:
	for box: Dictionary in ArtifactManager.layout(worn()):
		var id: String = box["id"]
		var data := ArtifactManager.find(id)
		var places: Array = HERO_SCREEN.WORN.get(box["slot"], [])
		if int(box["index"]) >= places.size():
			continue
		var at: Vector2 = places[box["index"]] - _figure_origin() + FIGURE_AT
		var hint: String = data["name"] if in_run else UIText.t("%s: click to take off") % data["name"]
		var art := "artifact/" + id
		if box["lock"]:
			# A slot a combination artifact locks, as in HoMM3.
			hint = UIText.t("Locked by the %s") % data["name"]
			art = HERO_SCREEN.LOCK_ART
		var action: Callable = (func() -> void: pass) if in_run else take_off.bind(id)
		worn_spots.append(_spot(Rect2(at, HERO_SCREEN.SLOT), art, hint, id, action))


# The figure's boxes with nothing worn: to press for that slot's artifacts.
func _build_empty() -> void:
	var taken := {}
	for box: Dictionary in ArtifactManager.layout(worn()):
		taken["%s/%d" % [box["slot"], int(box["index"])]] = true
	for slot: String in HERO_SCREEN.WORN:
		var places: Array = HERO_SCREEN.WORN[slot]
		var hint := UIText.t("Show every artifact again") if slot_filter == slot \
				else UIText.t("Show only %s artifacts") % slot.capitalize()
		for i in places.size():
			if taken.has("%s/%d" % [slot, i]):
				continue
			var spot := ChoiceIcon.new(null, HERO_SCREEN.SLOT, hint)
			spot.position = places[i] - _figure_origin() + FIGURE_AT
			spot.focus_entered.connect(spot.set_chosen.bind(true))
			spot.focus_exited.connect(spot.set_chosen.bind(false))
			spot.pressed.connect(toggle_filter.bind(slot))
			_dynamic.add_child(spot)
			if not empty_spots.has(slot):
				empty_spots[slot] = []
			empty_spots[slot].append(spot)


# What the preset adds to the primary skills.
func _build_totals() -> void:
	var total := {}
	for id: String in worn():
		# A combination artifact's or forged item's parts count too.
		for data in ArtifactManager.contents(id):
			var bonuses: Dictionary = data.get("bonuses", {})
			for skill: String in bonuses:
				total[skill] = int(total.get(skill, 0)) + int(bonuses[skill])
	_label(TOTALS, InfoCards.primary_points(total), HORIZONTAL_ALIGNMENT_LEFT)


# What can be forged now, each a box to press; or a line saying how.
func _build_forge() -> void:
	var ids := forgeable()
	if in_run:
		_label(Rect2(FORGE_LINE.position, Vector2(342, FORGE_LINE.size.y)),
				UIText.t("Combination artifacts are forged before a run"), HORIZONTAL_ALIGNMENT_LEFT)
		return
	if ids.is_empty():
		_label(Rect2(FORGE_LINE.position, Vector2(342, FORGE_LINE.size.y)),
				UIText.t("Collect every part of a combination artifact to forge it"), HORIZONTAL_ALIGNMENT_LEFT)
		return
	_label(FORGE_LINE, "Forge:", HORIZONTAL_ALIGNMENT_LEFT)
	for i in mini(ids.size(), FORGE_SLOTS):
		var at := FORGE_AT + Vector2(i * GRID_STEP, 0)
		_box_back(at)
		forge_spots.append(_spot(Rect2(at, HERO_SCREEN.SLOT), "artifact/" + ids[i],
				UIText.t("Forge the %s from its parts") % ArtifactManager.find(ids[i])["name"], ids[i],
				ask_forge.bind(ids[i])))


# With compare, the right-click card sets it beside what is worn in its slot.
func _spot(rect: Rect2, art: String, hint: String, id: String, action: Callable, compare := false) -> ChoiceIcon:
	var picture: Texture2D = AssetDB.get_texture(art) if AssetDB.has_texture(art) else null
	var spot := ChoiceIcon.new(picture, rect.size, hint)
	spot.position = rect.position
	spot.focus_entered.connect(spot.set_chosen.bind(true))
	spot.focus_exited.connect(spot.set_chosen.bind(false))
	spot.pressed.connect(action)
	InfoPopup.attach(spot, InfoCards.artifact_compared.bind(id, worn()) if compare else InfoCards.artifact.bind(id))
	_dynamic.add_child(spot)
	return spot


# An empty box behind an artifact: the hero screen's, or a plain square.
func _box_back(at: Vector2) -> void:
	if AssetDB.has_texture(FIGURE_ART):
		var back := TextureRect.new()
		back.texture = _cut(BOX_REGION)
		back.position = at
		back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_dynamic.add_child(back)
		return
	var plain := ColorRect.new()
	plain.color = theme.get_color("dialog_dim", "UIKit")
	plain.position = at
	plain.size = HERO_SCREEN.SLOT
	plain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dynamic.add_child(plain)


## Where the framed figure's corner would be on the hero screen's art.
func _figure_origin() -> Vector2:
	return Vector2(FIGURE_INSIDE.position - Vector2i(BORDER, BORDER))


## The figure's part of the art, with room round it for the border.
func bare_figure() -> ImageTexture:
	var art := AssetDB.get_texture(FIGURE_ART).get_image()
	if art.is_compressed():
		art.decompress()
	art.convert(Image.FORMAT_RGBA8)
	_cover_unused_boxes(art)
	var extent := FIGURE_INSIDE.size + Vector2i(BORDER, BORDER) * 2
	var result := Image.create(extent.x, extent.y, false, Image.FORMAT_RGBA8)
	result.blit_rect(art, FIGURE_INSIDE, Vector2i(BORDER, BORDER))
	return ImageTexture.create_from_image(result)


# Lays bare leather over the boxes nothing fills on this screen.
static func _cover_unused_boxes(art: Image) -> void:
	if not AssetDB.has_texture(LEATHER):
		return
	var tile := AssetDB.get_texture(LEATHER).get_image()
	if tile.is_compressed():
		tile.decompress()
	tile.convert(Image.FORMAT_RGBA8)
	# Twice each way: a box may lie over the tile's edge.
	var extent := tile.get_size()
	var leather := Image.create(extent.x * 2, extent.y * 2, false, Image.FORMAT_RGBA8)
	for corner: Vector2i in [Vector2i.ZERO, Vector2i(extent.x, 0), Vector2i(0, extent.y), extent]:
		leather.blit_rect(tile, Rect2i(Vector2i.ZERO, extent), corner)
	var covers: Array[Rect2i] = [ORNAMENT_END]
	for at in UNUSED_BOXES:
		covers.append(Rect2i(at, Vector2i(44, 44)).grow(COVER_GROW))
	for cover in covers:
		art.blit_rect(leather, Rect2i(Vector2i(Vector2(cover.position + LEATHER_AT).posmodv(extent)), cover.size),
				cover.position)


# A part of the hero screen's art.
func _cut(region: Rect2) -> AtlasTexture:
	var cut := AtlasTexture.new()
	cut.atlas = AssetDB.get_texture(FIGURE_ART)
	cut.region = region
	return cut


# A label among the parts that change.
func _label(rect: Rect2, text: String, align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	var line := _window.label(rect, text, &"HommOutlinedLabel", align)
	line.reparent(_dynamic)


# A button with words in a rect, on the window or the given parent.
func _text_button(text: String, rect: Rect2, hint: String, parent: Control = null) -> HommButton:
	var button := HommButton.new(text, hint)
	# The smaller minimum first, or the size is held at the usual one.
	button.custom_minimum_size = rect.size
	button.position = rect.position
	button.size = rect.size
	(parent if parent != null else _window).add_child(button)
	return button


# An artifact's cost, 0 for none.
func _cost(data: Dictionary) -> int:
	return int(data["cost"]) if data.get("cost") != null else 0
