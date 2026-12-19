class_name ResourceDateBar
extends Control
## HoMM3's strip along the foot of a screen: the resources owned, each in its
## box beside its icon, and the date in the box at the end. One bar for every
## screen that shows it. The boxes share whatever width the bar is given, so on a
## wide screen they spread across it; the date box keeps the game's size.
##  WIDE   - the adventure map's width (ARESBAR), also under the town screen and
##           the puzzle map;
##  NARROW - the shorter width (KRESBAR) under the Town Hall and the Fort.
## Each box is cut from the adventure map's bar: its left end with the icon
## painted there, unchanged, and the rest of the box stretched. The amounts
## follow what is owned by themselves. Right-click a resource for its card.
## Without the art, plain panels with the game's small resource icons.

enum Style { WIDE, NARROW }

const WIDTHS := {Style.WIDE: 794.0, Style.NARROW: 738.0}
const HEIGHT := 22.0
const ART := "ui/town/resource_bar"
## On ARESBAR: the date box with the gold line before it, kept as it is. Each
## resource's box is 84 wide there, the first at 0, in the bar's order; its left
## end, with the painted icon, is kept as it is, and the rest of the box comes
## from the date box's middle and right end, stretched.
const DATE_ART := Rect2(602, 0, 192, 22)
const CELL_STEP := 84.0
const ICON_END := 34.0
const BOX_REST_ART := Rect2(615, 0, 178, 22)
## The rest's border (left, top, right, bottom), which stays put while its
## middle stretches. It has no left edge: the icon's piece has it.
const BOX_MARGINS := [0, 4, 6, 4]
## Without the art: where the small icon sits in its box.
const ICON := Vector2(5, 1)
const ICON_SIZE := Vector2(20, 18)
const DATE_TEXT_LEFT := 6.0
## What a long amount may take of the gap after the icon, and of the box's end.
const ICON_GAP := 5.0
const END_GAP := 2.0
## Moves the text down from the middle of its line; at 0 the game's small font
## is centred on the box between its bevels, as the icons are.
const TEXT_DROP := 0.0

## The label of each resource's amount, by resource.
var amounts: Dictionary[String, Label] = {}
## In a run: returns what the run has gathered, {resource: amount}. Each box
## then shows that, with the Town purse (what is owned) after it in brackets,
## "120 (5120)", in thousands where the box is too narrow. Unset elsewhere: only what is owned.
var gathered: Callable
var date_label := Label.new()
## The places over each resource, in the bar's order: right-click shows its card.
## Picked with keyboard and gamepad too when the bar was made focusable.
var spots: Array[Control] = []

var _boxes: Array[Control] = []
## The icon of each box: its piece of the bar, or the small icon without the art.
var _icons: Array[Control] = []
var _date_box: Control
var _shown := ""
## Where each resource's amount is written.
var _rooms: Dictionary[String, Rect2] = {}
## Each resource's amounts, [in full, in thousands].
var _texts: Dictionary[String, Array] = {}


## focusable gives each resource a place that can be picked, for keyboard and
## gamepad; otherwise only the mouse reaches them. pause_game stops a run while a
## resource's card is up. Give the bar another size, or anchors, to spread it.
func _init(style := Style.WIDE, focusable := false, pause_game := false) -> void:
	theme = UIKit.theme()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in TownRules.RESOURCES.size():
		var resource := TownRules.RESOURCES[i]
		_boxes.append(_box(BOX_REST_ART, true))
		var icon := TextureRect.new()
		if AssetDB.has_texture(ART):
			icon.texture = _piece(Rect2(i * CELL_STEP, 0, ICON_END, HEIGHT))
		else:
			icon.texture = AssetDB.get_texture("ui/resource_small/" + resource)
			icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
			icon.size = ICON_SIZE
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(icon)
		_icons.append(icon)
		amounts[resource] = _label()
		spots.append(_spot(resource, focusable, pause_game))
	_date_box = _box(DATE_ART, false)
	add_child(date_label)
	_style_label(date_label)
	resized.connect(_lay_out)
	size = Vector2(WIDTHS[style], HEIGHT)
	custom_minimum_size.y = HEIGHT
	_lay_out()
	refresh()


# The amounts follow what is owned without anyone telling the bar.
func _process(_delta: float) -> void:
	refresh()


## Shows what is owned now; does nothing when that has not changed.
func refresh() -> void:
	var owned := SaveData.resources()
	var run: Dictionary = gathered.call() if gathered.is_valid() else {}
	var shown := str(owned) + str(run) + str(gathered.is_valid())
	if shown == _shown:
		return
	_shown = shown
	for resource: String in amounts:
		var purse := str(int(owned.get(resource, 0)))
		var whole := "%d (%s)" % [int(run.get(resource, 0)), purse] if gathered.is_valid() else purse
		_texts[resource] = [whole, "%s (%s)" % [short_amount(int(run.get(resource, 0))), short_amount(int(owned.get(resource, 0)))] \
				if gathered.is_valid() else short_amount(int(owned.get(resource, 0)))]
		_fit_text(resource)


# Writes a resource's amounts in full, moving into the gap after the icon if
# they need it, or in thousands where its box is still too narrow.
func _fit_text(resource: String) -> void:
	if not _texts.has(resource) or not _rooms.has(resource):
		return
	var label := amounts[resource]
	var room := _rooms[resource]
	# The theme's own: a label outside the tree doesn't know its font yet.
	var width := theme.get_font("font", label.theme_type_variation).get_string_size(_texts[resource][0],
			HORIZONTAL_ALIGNMENT_LEFT, -1, theme.get_font_size("font_size", label.theme_type_variation)).x
	if width > room.size.x:
		room = room.grow_individual(ICON_GAP, 0, END_GAP, 0)
	label.text = _texts[resource][0] if width <= room.size.x else _texts[resource][1]
	_place(label, room)


## An amount in thousands from 10,000 up, rounded down: "999K". Smaller ones in full.
static func short_amount(amount: int) -> String:
	return "%dK" % (amount / 1000) if amount >= 10000 else str(amount)


## The date in a run, as the bar writes it.
static func run_date() -> String:
	return UIText.t("Month %d, Week %d, Day %d") % [Calendar.month, Calendar.week_of_month(), Calendar.day_of_week()]


# The resources share what the date box leaves, whole pixels each, the first
# boxes taking a pixel more when it does not divide evenly.
func _lay_out() -> void:
	var date_width := DATE_ART.size.x
	var room := maxf(size.x - date_width, 0.0)
	var count := _boxes.size()
	var left := 0.0
	for i in count:
		var width := floorf(room / count) + (1.0 if i < int(room) % count else 0.0)
		var rect := Rect2(left, 0, width, HEIGHT)
		_place(spots[i], rect)
		var text_left := ICON.x + ICON_SIZE.x
		if _boxes[i] is NinePatchRect:
			_icons[i].position = rect.position
			text_left = ICON_END
			_place(_boxes[i], Rect2(left + ICON_END, 0, width - ICON_END, HEIGHT))
		else:
			_icons[i].position = rect.position + ICON
			_place(_boxes[i], rect)
		_rooms[TownRules.RESOURCES[i]] = Rect2(left + text_left, TEXT_DROP, width - text_left - BOX_MARGINS[2], HEIGHT)
		_place(amounts[TownRules.RESOURCES[i]], _rooms[TownRules.RESOURCES[i]])
		_fit_text(TownRules.RESOURCES[i])
		left += width
	_place(_date_box, Rect2(left, 0, date_width, HEIGHT))
	_place(date_label, Rect2(left + DATE_TEXT_LEFT, TEXT_DROP, date_width - 2.0 * DATE_TEXT_LEFT, HEIGHT))


# A box from the bar's art: stretched, or kept as it is; a plain panel without
# the art.
func _box(region: Rect2, stretches: bool) -> Control:
	var box: Control
	if not AssetDB.has_texture(ART):
		box = Panel.new()
		box.add_theme_stylebox_override("panel", theme.get_stylebox("panel", "HommPanel"))
	elif stretches:
		var patch := NinePatchRect.new()
		patch.texture = AssetDB.get_texture(ART)
		patch.region_rect = region
		for side in 4:
			patch.set_patch_margin(side, BOX_MARGINS[side])
		patch.axis_stretch_horizontal = NinePatchRect.AXIS_STRETCH_MODE_TILE_FIT
		box = patch
	else:
		var art := TextureRect.new()
		art.texture = _piece(region)
		box = art
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	return box


# A part of the bar's picture, as it is.
func _piece(region: Rect2) -> AtlasTexture:
	var piece := AtlasTexture.new()
	piece.atlas = AssetDB.get_texture(ART)
	piece.region = region
	return piece


# An amount's label, styled as the bar writes.
func _label() -> Label:
	var label := Label.new()
	add_child(label)
	_style_label(label)
	return label


# In the game's small font, as HoMM3 writes the bar, centred in its space.
func _style_label(label: Label) -> void:
	label.theme_type_variation = &"HommOutlinedLabel"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.clip_text = true
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE


# Puts a control in a rect of the bar.
func _place(control: Control, rect: Rect2) -> void:
	control.position = rect.position
	control.size = rect.size


# The place over a resource whose right-click shows its card; one that can be
# picked with keyboard and gamepad when focusable.
func _spot(resource: String, focusable: bool, pause_game: bool) -> Control:
	var spot: Control
	if focusable:
		var icon := ChoiceIcon.new(null, Vector2.ZERO, resource.capitalize())
		icon.custom_minimum_size = Vector2.ZERO
		icon.focus_entered.connect(icon.set_chosen.bind(true))
		icon.focus_exited.connect(icon.set_chosen.bind(false))
		spot = icon
	else:
		spot = Control.new()
	spot.name = resource
	add_child(spot)
	InfoPopup.attach(spot, InfoCards.resource.bind(resource), pause_game)
	return spot
