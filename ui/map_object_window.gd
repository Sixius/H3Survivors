class_name MapObjectWindow
extends Control
## What a place on the map says, in a HoMM3 message box: some text, maybe a
## picture with a caption, maybe cards to pick from, and OK and/or Decline.
## Set it up before adding it. Every kind of place uses this one window.
## Right-click a card for its name, detail and description.
##
## request: {title, text, icon (asset id or ""), caption, decline (button text,
## "" for none), choices: [{id, icon, name, detail, description}]}, and maybe
## rewards: [{icon, caption}], a row of what is given (a creature bank's
## resources), each picture with its amount under it, as in HoMM3, with
## rewards_per_row at most that many a row, shared out evenly; and maybe
## skip_setting: a switch of Settings that shows such windows. The window then
## has a "Don't show again" box, and closing it ticked turns that switch off;
## on_skip: a Callable called in that switch's place, for a box of other meaning;
## skip_text and skip_hint are other words for the box and its hint.
## cost_caption true: the caption is a cost, written in gold.
## A choice's mark (an asset id) is a small picture in its corner: the Hero's
## magic skill of a spell's school.
## A choice's price, when it has one, is written under its name but left out of
## its right-click card (costs stay out of those cards). per_row: at most that
## many cards a row, more rows below, shared out evenly.

## A choice's id, or "" for OK or Decline.
signal chosen(choice: String)

## Its places are in data/window_layouts.json (WindowLayout), window "map_place".
const LAYOUT := "map_place"

static var BOX: Vector2:
	get: return WindowLayout.size(LAYOUT, "box")
const SKIP_TEXT := "Don't show again"
const SKIP_HINT := "Such places then say what they give in a line. Options brings the windows back."
const SKIP_ART := ["ui/check_off", "ui/check_on"]

## For tests.
var cards: Dictionary[String, ChoiceIcon] = {}
var ok_button: HommButton
var decline_button: HommButton
## The "Don't show again" box, in a window with skip_setting or on_skip.
var skip_button: HommButton

var _request: Dictionary = {}
var _selected := ""
var _armed := false


## What the window shows (see the request above).
func setup(request: Dictionary) -> void:
	_request = request


# Lays out the box; the first card is picked, else OK or Decline has the keyboard.
func _ready() -> void:
	var center := UIKit.center_window(self)
	var window := HommWindow.new(_request.get("title", ""))
	center.add_child(window)
	_add_message(window)
	_add_rewards(window)
	_add_choices(window)
	_add_skip(window)
	_add_buttons(window)
	_link_focus()
	if not cards.is_empty():
		var first: String = cards.keys()[0]
		cards[first].grab_focus()
		_select(first)
	elif ok_button != null:
		ok_button.grab_focus()
	else:
		decline_button.grab_focus()
	# A key still held from play mustn't pick one.
	get_tree().create_timer(JsonFile.feel("level_up")["arm_seconds"], true).timeout.connect(
			func() -> void: _armed = true)


# The text, and under it the picture and its caption where the request has them.
func _add_message(window: HommWindow) -> void:
	var text := Label.new()
	text.text = _request.get("text", "")
	text.visible = not text.text.is_empty()
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.custom_minimum_size.x = UIKit.size("dialog_width")
	UIKit.keep_balanced(text)
	window.add_content(text)
	var icon: String = _request.get("icon", "")
	if not icon.is_empty():
		window.add_content(_picture(icon))
	if not _request.get("caption", "").is_empty():
		var caption := _centered_label(_request["caption"])
		# As wide as the text, which may be left out.
		caption.custom_minimum_size.x = UIKit.size("dialog_width")
		# A cost is written in the headings' gold.
		if _request.get("cost_caption", false):
			caption.add_theme_color_override("font_color", UIKit.theme().get_color("font_color", "HommHeading"))
		window.add_content(caption)


# A row of what is given, each picture with its amount under it.
func _add_rewards(window: HommWindow) -> void:
	var rewards: Array = _request.get("rewards", [])
	if rewards.is_empty():
		return
	var given: HBoxContainer
	var per_row := _per_row(rewards.size(), "rewards_per_row")
	# Every picture gets the same cell, so the amounts under them line up.
	var pictures: Array[TextureRect] = []
	var cell := Vector2.ZERO
	for reward: Dictionary in rewards:
		var picture := _picture(reward["icon"])
		pictures.append(picture)
		if picture.texture != null:
			cell = cell.max(picture.texture.get_size())
	var columns: Array[Control] = []
	for i in rewards.size():
		if i % per_row == 0:
			given = HBoxContainer.new()
			given.alignment = BoxContainer.ALIGNMENT_CENTER
			given.add_theme_constant_override("separation", UIKit.size("separation") * 4)
			window.add_content(given)
		pictures[i].custom_minimum_size = cell
		var column := VBoxContainer.new()
		columns.append(column)
		column.add_child(pictures[i])
		column.add_child(_centered_label(rewards[i]["caption"]))
		given.add_child(column)
	_even_columns(columns)


# How many of count stand in a row, with at most the request's field of them:
# shared out evenly, so no row has one alone under a full one.
func _per_row(count: int, field: String) -> int:
	var most := maxi(int(_request.get(field, count)), 1)
	return maxi(ceili(count / ceilf(count / float(most))), 1) if count > 0 else 1


# Makes the columns of a row (or of several) as wide as the widest, so they
# stand evenly apart and the middle one under the middle of the text.
static func _even_columns(columns: Array[Control]) -> void:
	var widest := 0.0
	for column in columns:
		widest = maxf(widest, column.get_combined_minimum_size().x)
	for column in columns:
		column.custom_minimum_size.x = widest


# The cards to pick from, each with its name and detail under it.
func _add_choices(window: HommWindow) -> void:
	var choices: Array = _request.get("choices", [])
	if choices.is_empty():
		return
	var per_row := _per_row(choices.size(), "per_row")
	# Several rows stand closer, or the window gets too wide.
	var gap := UIKit.size("separation") * (6 if per_row >= choices.size() else 3)
	var row: HBoxContainer
	var columns: Array[Control] = []
	for choice: Dictionary in choices:
		if row == null or row.get_child_count() >= per_row:
			row = HBoxContainer.new()
			row.alignment = BoxContainer.ALIGNMENT_CENTER
			row.add_theme_constant_override("separation", gap)
			window.add_content(row)
		var column := VBoxContainer.new()
		var card := ChoiceIcon.new(_trimmed(AssetDB.get_texture(choice["icon"])), BOX, choice.get("description", ""))
		card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		InfoCards.mark_corner(card, AssetDB.get_texture(choice["icon"]).get_size().min(BOX), choice.get("mark", ""))
		card.focus_entered.connect(_select.bind(choice["id"]))
		card.pressed.connect(_pick.bind(choice["id"]))
		var lines: Array = [choice.get("detail", ""), choice.get("description", "")].filter(
				func(line: String) -> bool: return not line.is_empty())
		InfoPopup.attach(card, InfoCards.card.bind(choice["name"], AssetDB.get_texture(choice["icon"]), lines,
				0, choice.get("mark", "")))
		column.add_child(card)
		column.add_child(_centered_label(choice["name"]))
		for line: String in [choice.get("detail", ""), choice.get("price", "")]:
			if not line.is_empty():
				var detail := _centered_label(line)
				detail.theme_type_variation = &"HommHeading"
				column.add_child(detail)
		row.add_child(column)
		columns.append(column)
		cards[choice["id"]] = card
	_even_columns(columns)


# The "Don't show again" box of a window that can be left out from now on.
func _add_skip(window: HommWindow) -> void:
	if not _request.has("skip_setting") and not _request.has("on_skip"):
		return
	skip_button = HommButton.new(_skip_text(), UIText.t(_request.get("skip_hint", SKIP_HINT)))
	skip_button.toggle_mode = true
	skip_button.flat = true
	skip_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	skip_button.toggled.connect(func(_on: bool) -> void: _show_skip())
	window.add_content(skip_button)
	_show_skip()


# The tick box's art (or brackets without it), ticked or not.
func _show_skip() -> void:
	var art: String = SKIP_ART[int(skip_button.button_pressed)]
	if AssetDB.has_texture(art):
		skip_button.icon = AssetDB.get_texture(art)
	else:
		skip_button.text = ("[X] " if skip_button.button_pressed else "[  ] ") + _skip_text()


# The words of the tick box.
func _skip_text() -> String:
	return UIText.t(_request.get("skip_text", SKIP_TEXT))


# OK and/or Decline. Call after _add_choices: the cards decide whether OK shows.
func _add_buttons(window: HommWindow) -> void:
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", UIKit.size("separation") * 4)
	window.add_content(buttons)
	var decline: String = _request.get("decline", "")
	# A box with only Leave needs no OK.
	var with_ok := not cards.is_empty() or decline.is_empty()
	# Next to OK, Decline is the small Cancel button, on the left; alone it
	# keeps its words.
	if not decline.is_empty():
		if with_ok and AssetDB.has_texture("ui/cancel_normal"):
			decline_button = HommImageButton.new("ui/cancel", decline)
		else:
			decline_button = HommButton.new(decline)
		decline_button.pressed.connect(_decline)
		buttons.add_child(decline_button)
	if with_ok:
		ok_button = HommImageButton.new("ui/ok") if AssetDB.has_texture("ui/ok_normal") else HommButton.new("OK")
		ok_button.pressed.connect(_confirm)
		buttons.add_child(ok_button)


# A picture cut to its painted part and centred on its solid pixels, so one
# with empty space round it (a map place's, standing off-centre in its frame)
# sits in the middle of its card. Shadows are half see-through and don't count
# for the middle: the cut reaches as far on each side of the
# solid part's middle, with see-through space where the shadow falls only to
# one side.
static func _trimmed(texture: Texture2D) -> Texture2D:
	if texture == null:
		return null
	var image := texture.get_image()
	if image == null:
		return texture
	if image.is_compressed():
		image.decompress()
	var used := image.get_used_rect()
	if used.size == Vector2i.ZERO:
		return texture
	var solid := _solid_rect(image, used)
	var middle := Vector2(solid.position) + Vector2(solid.size) / 2.0
	var half := Vector2(maxf(middle.x - used.position.x, used.end.x - middle.x),
			maxf(middle.y - used.position.y, used.end.y - middle.y)).ceil()
	var region := Rect2i(Vector2i((middle - half).floor()), Vector2i(half * 2.0))
	var cut := Image.create_empty(region.size.x, region.size.y, false, Image.FORMAT_RGBA8)
	var source := image if image.get_format() == Image.FORMAT_RGBA8 else image.duplicate()
	if source != image:
		source.convert(Image.FORMAT_RGBA8)
	cut.blit_rect(source, used, used.position - region.position)
	return ImageTexture.create_from_image(cut)


# The box round the fully solid pixels within used; used when there are none.
static func _solid_rect(image: Image, used: Rect2i) -> Rect2i:
	var low := used.end
	var high := used.position - Vector2i.ONE
	for y in range(used.position.y, used.end.y):
		for x in range(used.position.x, used.end.x):
			if image.get_pixel(x, y).a > 0.99:
				low = Vector2i(mini(low.x, x), mini(low.y, y))
				high = Vector2i(maxi(high.x, x), maxi(high.y, y))
	return used if high.x < low.x else Rect2i(low, high - low + Vector2i.ONE)


# A centred picture, cut to its painted part.
func _picture(icon: String) -> TextureRect:
	var picture := TextureRect.new()
	picture.texture = _trimmed(AssetDB.get_texture(icon))
	picture.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	picture.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return picture


# Escape declines where that is offered and closes a plain message; it never
# opens System Options over the box.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		if decline_button != null:
			_decline()
		elif cards.is_empty():
			_confirm()


# A centred label.
func _centered_label(line: String) -> Label:
	var label := Label.new()
	label.text = line
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


# Frames that card.
func _select(id: String) -> void:
	_selected = id
	for key: String in cards:
		cards[key].set_chosen(key == id)


# Picking moves on to OK, so confirming takes one more press.
func _pick(id: String) -> void:
	_select(id)
	ok_button.grab_focus()


# OK: answers with the card picked; a ticked box turns such windows off, or calls on_skip.
func _confirm() -> void:
	if _armed:
		_armed = false
		if skip_button != null and skip_button.button_pressed:
			if _request.has("on_skip"):
				_request["on_skip"].call()
			else:
				Settings.set(_request["skip_setting"], false)
		chosen.emit(_selected)


# Decline: answers with no choice.
func _decline() -> void:
	if _armed:
		_armed = false
		chosen.emit("")


# Keyboard and gamepad: across and down the rows of cards, then the buttons.
func _link_focus() -> void:
	var row: Array = cards.values()
	var below: Control = skip_button if skip_button != null else (ok_button if ok_button != null else decline_button)
	var per_row := _per_row(row.size(), "per_row")
	for i in row.size():
		var card: ChoiceIcon = row[i]
		card.focus_neighbor_left = card.get_path_to(row[maxi(i - 1, 0)])
		card.focus_neighbor_right = card.get_path_to(row[mini(i + 1, row.size() - 1)])
		card.focus_neighbor_top = card.get_path_to(row[i - per_row]) if i >= per_row else NodePath(".")
		card.focus_neighbor_bottom = card.get_path_to(row[mini(i + per_row, row.size() - 1)]) \
				if i + per_row - i % per_row < row.size() else card.get_path_to(below)
	for button: HommButton in [ok_button, decline_button]:
		if button == null:
			continue
		if skip_button != null:
			button.focus_neighbor_top = button.get_path_to(skip_button)
			skip_button.focus_neighbor_bottom = skip_button.get_path_to(button)
			if not row.is_empty():
				skip_button.focus_neighbor_top = skip_button.get_path_to(row[0])
		elif not row.is_empty():
			button.focus_neighbor_top = button.get_path_to(row[0])
		button.focus_neighbor_bottom = NodePath(".")
