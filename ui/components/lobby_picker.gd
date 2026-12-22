class_name LobbyPicker
extends Control
## HoMM3's pick window for New Game: the Towns beside the chosen Town's Heroes,
## each with a Random place on top. Add it over a screen; it frees itself when a
## Hero is picked, on Back or on a click outside, and returns the focus.
## Beside the Heroes stands the card of the one under the mouse or the focus
## (class, primary skills, specialty and what it does, spell and skills), as
## VCMI's Hero overview tells them, without a click. With
## none pointed at it is the chosen Hero's.

signal town_chosen(town_id: String)
signal hero_chosen(hero_id: String)
## The Heroes' Random place was picked (when offers_random).
signal random_chosen

const ICON := Vector2(48, 32)
const STEP := Vector2(53, 37)
const PAD := 18.0
const GAP := 6.0
const FRAME := "ui/lobby/pick_frame"
## The Town Hall's cross, on a Hero not in the game yet.
const CROSS_ART := "ui/town/mark_locked"
const TOWN_COLUMNS := 3
const HERO_COLUMNS := 4
## The Random row and four rows of Heroes.
const ROWS := 5
## Loaded when needed: it uses this script itself.
const HERO_PICK_PATH := "res://ui/hero_pick.gd"
## Room kept beside the Heroes for the card.
const CARD_WIDTH := 356.0

## For tests: what is picked from.
var town_spots: Dictionary[String, ChoiceIcon] = {}
var hero_spots: Dictionary[String, ChoiceIcon] = {}
## The Hero whose card stands beside the Heroes; "" with none.
var card_id := ""
## Whether the Heroes' Random place can be picked, and whether it is the choice now.
var offers_random := false
var random_on := false
## Whether the Heroes' row on top has a None place beside Random, picking no
## Hero (hero_chosen with ""): the Secondary Hero's. Chosen when the chosen Hero is "".
var offers_none := false

var _card: Control
var _card_at := Vector2.ZERO
var _towns: Array = []
var _roster: Callable
var _playable: Array = []
var _locked: Array = []
var _locked_towns: Array = []
var _new_towns: Array = []
var _town_panel: Panel
var _hero_panel: Panel
var _previous_focus: Control


## towns are the entries to show, roster gives a Town's [{id, name}],
## playable lists the ids of the Heroes that can be picked, and locked those
## still to be freed from a Prison, shown greyed with a lock. locked_towns are the
## ids of the Towns still to be unlocked, greyed with a lock too. new_towns are
## Towns unlocked whose first Hero is still to be picked: open, and choosing one
## sends town_chosen as for any other.
func _init(towns: Array, roster: Callable, playable: Array, locked: Array = [],
		locked_towns: Array = [], new_towns: Array = []) -> void:
	theme = UIKit.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_towns = towns
	_roster = roster
	_playable = playable
	_locked = locked
	_locked_towns = locked_towns
	_new_towns = new_towns

	var outside := Control.new()
	outside.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	outside.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			close())
	add_child(outside)


## Show the chosen Town and Hero; call it again when they change.
func show_choice(town_id: String, hero_id: String) -> void:
	for panel: Panel in [_town_panel, _hero_panel]:
		if panel != null:
			remove_child(panel)
			panel.queue_free()
	town_spots = {}
	hero_spots = {}
	var towns_size := _panel_size(TOWN_COLUMNS)
	# A Town holds 16 Heroes, which fill the window. One more (a Hero who rode in
	# by Town Portal) adds a row, and only then.
	var heroes: Array = _roster.call(town_id)
	var hero_rows := maxi(ROWS, 1 + ceili(heroes.size() / float(HERO_COLUMNS)))
	var heroes_size := _panel_size(HERO_COLUMNS, hero_rows)
	var screen := get_viewport_rect().size
	var corner := ((screen - Vector2(towns_size.x + GAP + heroes_size.x + GAP + CARD_WIDTH, towns_size.y)) / 2.0).floor()
	_card_at = corner + Vector2(towns_size.x + GAP + heroes_size.x + GAP, 0)
	_town_panel = _panel(corner, towns_size, TOWN_COLUMNS)
	_hero_panel = _panel(corner + Vector2(towns_size.x + GAP, 0), heroes_size, HERO_COLUMNS)
	if offers_none:
		var none := _spot(_hero_panel, Vector2(PAD + STEP.x, PAD), "", UIText.t("None"), true)
		none.hint = UIText.t("None: no Secondary Hero")
		none.set_chosen(hero_id.is_empty())
		none.pressed.connect(func() -> void:
			hero_chosen.emit("")
			close())
		hero_spots[""] = none

	for i in _towns.size():
		var id: String = _towns[i]["id"]
		var title: String = _towns[i]["name"]
		var open := id in _new_towns \
				or _roster.call(id).any(func(hero: Dictionary) -> bool: return hero["id"] in _playable) as bool
		var spot := _spot(_town_panel, _cell(i, TOWN_COLUMNS), "ui/lobby/town/" + id, title, open)
		if id in _new_towns:
			spot.hint = UIText.t("%s: pick its first Hero") % title
		elif id in _locked_towns:
			# How to open it; a Town no run lays siege to has no way yet.
			spot.hint = (UIText.t("%s: locked. Take its castle in a run") if id in TownUnlocks.siegable()
					else UIText.t("%s: unlocked later")) % title
			_add_lock(spot)
		spot.set_chosen(id == town_id)
		if open:
			spot.pressed.connect(func() -> void: town_chosen.emit(id))
		town_spots[id] = spot

	for i in heroes.size():
		var id: String = heroes[i]["id"]
		var open := id in _playable
		var spot := _spot(_hero_panel, _cell(i, HERO_COLUMNS), "hero/%s/portrait_small" % id,
				heroes[i]["name"], open)
		if id in _locked:
			spot.hint = UIText.t("%s: locked. Free Heroes from Prisons in a run") % heroes[i]["name"]
			_add_lock(spot)
		elif not open:
			# Not in the game yet: a small x, so it isn't taken for one to free.
			spot.hint = UIText.t("%s: not in the game yet") % heroes[i]["name"]
			_add_cross(spot)
		spot.set_chosen(id == hero_id)
		if HeroData.all().any(func(hero: Dictionary) -> bool: return hero["id"] == id):
			InfoPopup.attach(spot, func() -> Control: return load(HERO_PICK_PATH).hero_card(id))
			spot.mouse_entered.connect(show_card.bind(id))
			spot.focus_entered.connect(show_card.bind(id))
			spot.mouse_exited.connect(func() -> void: show_card(hero_id))
		if open:
			spot.pressed.connect(func() -> void:
				hero_chosen.emit(id)
				close())
		hero_spots[id] = spot

	# The card of before goes, also when nobody is chosen (Random).
	if is_instance_valid(_card):
		remove_child(_card)
		_card.queue_free()
	_card = null
	card_id = ""
	show_card(hero_id)
	_link_focus()
	var focus: ChoiceIcon = hero_spots.get(hero_id, town_spots.get(town_id))
	if focus != null:
		focus.grab_focus()


## The card of this Hero beside the Heroes; none for one not in the game.
func show_card(hero_id: String) -> void:
	if hero_id == card_id and is_instance_valid(_card):
		return
	if is_instance_valid(_card):
		remove_child(_card)
		_card.queue_free()
	_card = null
	card_id = ""
	if not HeroData.all().any(func(hero: Dictionary) -> bool: return hero["id"] == hero_id):
		return
	card_id = hero_id
	_card = load(HERO_PICK_PATH).hero_card(hero_id)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_card)
	# Taller than the pick windows: level with their middle, and kept on screen.
	var screen := get_viewport_rect().size
	var extent := _card.get_combined_minimum_size()
	var middle := _hero_panel.position.y + _hero_panel.size.y / 2.0
	_card.position = Vector2(_card_at.x, floorf(clampf(middle - extent.y / 2.0, 0.0, maxf(screen.y - extent.y, 0.0))))


## Closes, once, giving the keyboard back.
func close() -> void:
	if is_queued_for_deletion():
		return
	queue_free()
	if is_instance_valid(_previous_focus) and _previous_focus.is_inside_tree():
		_previous_focus.grab_focus()


# Remembers who had the keyboard.
func _enter_tree() -> void:
	_previous_focus = get_viewport().gui_get_focus_owner()


# Escape (not a mouse button) closes.
func _input(event: InputEvent) -> void:
	if event is not InputEventMouse and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


# A pick window's size for that many columns and rows.
func _panel_size(columns: int, rows := ROWS) -> Vector2:
	return Vector2(columns, rows) * STEP - (STEP - ICON) + Vector2(PAD, PAD) * 2.0


# Below the Random row.
func _cell(index: int, columns: int) -> Vector2:
	@warning_ignore("integer_division")
	return Vector2(index % columns, index / columns + 1) * STEP + Vector2(PAD, PAD)


# A framed window with the Random place and the empty places beside it.
func _panel(at: Vector2, extent: Vector2, columns: int) -> Panel:
	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel", _frame())
	panel.position = at
	panel.size = extent
	add_child(panel)
	var random := "ui/lobby/random_town" if columns == TOWN_COLUMNS else "ui/lobby/random_hero"
	var open := columns == HERO_COLUMNS and offers_random
	var spot := _spot(panel, Vector2(PAD, PAD), random, "Random", open)
	if open:
		spot.hint = UIText.t("Random: a Hero of this Town drawn when the run begins")
		spot.set_chosen(random_on)
		spot.pressed.connect(func() -> void:
			random_chosen.emit()
			close())
	for column in range(1, columns):
		var empty := ColorRect.new()
		empty.color = theme.get_color("lobby_slot", "UIKit")
		empty.position = Vector2(PAD + column * STEP.x, PAD)
		empty.size = ICON
		empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(empty)
	return panel


# HoMM3's blue pick window, or the usual window without the art.
func _frame() -> StyleBox:
	var usual := theme.get_stylebox("panel", "HommWindow")
	if not AssetDB.has_texture(FRAME) or not usual is StyleBoxTexture:
		return usual
	var box: StyleBoxTexture = usual.duplicate()
	box.texture = AssetDB.get_texture(FRAME)
	return box


# open: it can be picked. Otherwise it is greyed.
func _spot(panel: Panel, at: Vector2, art_id: String, title: String, open: bool) -> ChoiceIcon:
	var art: Texture2D = AssetDB.get_texture(art_id) if AssetDB.has_texture(art_id) else null
	var spot := ChoiceIcon.new(art, ICON, title if open else UIText.t("%s: not in the game yet") % title)
	if art == null:
		spot.text = title
		spot.clip_text = true
	spot.position = at
	if not open:
		spot.set_enabled(false)
		spot.modulate = theme.get_color("lobby_unused", "UIKit")
	panel.add_child(spot)
	return spot


# A small x in the corner of a Hero who is not in the game yet: the Town Hall's cross at its own size, so it stays sharp; drawn lines only
# before the art is imported. Over the greying, as the padlock is.
func _add_cross(spot: ChoiceIcon) -> void:
	var cross := Control.new()
	cross.name = "cross"
	var side := float(UIKit.size("lobby_lock_size"))
	cross.size = AssetDB.get_texture(CROSS_ART).get_size() if AssetDB.has_texture(CROSS_ART) else Vector2(side, side)
	cross.position = ICON - cross.size
	cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var grey: Color = theme.get_color("lobby_unused", "UIKit")
	cross.modulate = Color(1.0 / grey.r, 1.0 / grey.g, 1.0 / grey.b)
	cross.draw.connect(func() -> void:
		if AssetDB.has_texture(CROSS_ART):
			cross.draw_texture(AssetDB.get_texture(CROSS_ART), Vector2.ZERO)
			return
		var shade: Color = theme.get_color("lobby_lock_shade", "UIKit")
		var red: Color = theme.get_color("town_unaffordable", "UIKit")
		var inside := Rect2(Vector2.ZERO, cross.size).grow(-side * 0.2)
		for line: Array in [[shade, side * 0.3], [red, side * 0.15]]:
			cross.draw_line(inside.position, inside.end, line[0], line[1])
			cross.draw_line(Vector2(inside.end.x, inside.position.y), Vector2(inside.position.x, inside.end.y),
					line[0], line[1]))
	spot.add_child(cross)


# A padlock in the corner of a Town or Hero still locked. Drawn over the greying,
# so it stays bright.
func _add_lock(spot: ChoiceIcon) -> void:
	var lock := Control.new()
	lock.name = "lock"
	var side := float(UIKit.size("lobby_lock_size"))
	lock.size = Vector2(side, side)
	lock.position = ICON - lock.size
	lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Undo the spot's grey for the lock alone.
	var grey: Color = theme.get_color("lobby_unused", "UIKit")
	lock.modulate = Color(1.0 / grey.r, 1.0 / grey.g, 1.0 / grey.b)
	lock.draw.connect(func() -> void:
		var shade: Color = theme.get_color("lobby_lock_shade", "UIKit")
		var gold: Color = theme.get_color("lobby_lock", "UIKit")
		var body := Rect2(0.0, side * 0.45, side, side * 0.55)
		lock.draw_arc(Vector2(side / 2.0, side * 0.45), side * 0.3, PI, TAU, 12, shade, side * 0.25)
		lock.draw_arc(Vector2(side / 2.0, side * 0.45), side * 0.3, PI, TAU, 12, gold, side * 0.12)
		lock.draw_rect(body, shade)
		lock.draw_rect(body.grow(-1.0), gold)
		lock.draw_circle(body.get_center(), side * 0.1, shade))
	spot.add_child(lock)


# Keyboard and gamepad stay on what can be picked here: each direction goes to
# the nearest such place that way, or nowhere.
func _link_focus() -> void:
	var open: Array = (town_spots.values() + hero_spots.values()).filter(
			func(spot: ChoiceIcon) -> bool: return not spot.disabled)
	for spot: ChoiceIcon in open:
		for side: Array in [["left", Vector2.LEFT], ["right", Vector2.RIGHT], ["top", Vector2.UP],
				["bottom", Vector2.DOWN]]:
			var direction: Vector2 = side[1]
			var best: ChoiceIcon = spot
			var best_distance := INF
			for other: ChoiceIcon in open:
				var offset := other.global_position - spot.global_position
				var ahead := offset.dot(direction)
				if ahead <= 0.0:
					continue
				var distance := ahead + absf(offset.cross(direction)) * 2.0
				if distance < best_distance:
					best = other
					best_distance = distance
			spot.set("focus_neighbor_" + side[0], spot.get_path_to(best))
		var at := open.find(spot)
		spot.focus_next = spot.get_path_to(open[(at + 1) % open.size()])
		spot.focus_previous = spot.get_path_to(open[at - 1])
