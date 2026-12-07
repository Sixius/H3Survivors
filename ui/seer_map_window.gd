class_name SeerMapWindow
extends Control
## The Seer's map, in HoMM3's spell book: the land round
## the dig spot lies across both open pages, with the game's red cross on the
## spot. All the words are written on the pages themselves, white with a black
## edge as the title is gold with one, since the book's dark ink was hard to
## read on the pages: the Hut's name and the Seer's
## words at the top of the left page, the treasure at the top of the right
## one, neither across the dark fold between them. The book's last ribbon, OK or
## Escape closes it; the ribbon has a yellow line round its own shape. Set it up
## before adding it; the game is paused while it is open.
##
## request: as MapObjectWindow takes it (title, text, rewards: [{icon,
## caption}]), with picture (a Texture2D) and cross (the spot on it).

## Always "": the window only says something. Named as MapObjectWindow's, so
## the run answers both alike.
signal chosen(choice: String)

const ART := "ui/spell_book"
const SIZE := Vector2(620, 595)
## Where things go on the open book (WindowLayout, window "seer_map"): the land
## across both pages, the Hut's name and the Seer's words at the top of the left
## page, the treasure at the top of the right one, the close ribbon and the
## yellow line round its own shape.
const LAYOUT := "seer_map"
## Fades the land into the pages and folds it at the spine.
const SHADER := preload("res://ui/seer_map.gdshader")
## The game's red cross (the Town Hall's mark for what can't be built).
const CROSS := "ui/town/mark_locked"

## For tests.
var close_button: ChoiceIcon
var map_picture: TextureRect
## The yellow line round the close ribbon, shown while it has the focus.
var close_outline: Control
## The treasure's amounts, in order.
var reward_labels: Array[Label] = []

var _request: Dictionary = {}
var _armed := false
var _map := Rect2()
var _title := Rect2()
var _text := Rect2()
var _rewards := Rect2()
var _close_box := Rect2()
var _ribbon := PackedVector2Array()
var _ribbon_line := 0.0


## What the window shows (see the request above).
func setup(request: Dictionary) -> void:
	_request = request


# Lays out the book: the land, the words, the treasure and the close ribbon;
# a key held from play can't close it at once.
func _ready() -> void:
	_read_layout()
	var center := UIKit.center_window(self)
	var window := ArtWindow.new(ART, SIZE)
	center.add_child(window)
	_add_map(window)
	_outline(window.label(_title, _request.get("title", ""), &"HommTitle"))
	var text := window.label(_text, _request.get("text", ""))
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	text.clip_text = false
	_add_rewards(window)
	_add_close(window)
	close_button.grab_focus()
	# A key still held from play mustn't close it.
	get_tree().create_timer(JsonFile.feel("level_up")["arm_seconds"], true).timeout.connect(
			func() -> void: _armed = true)


# The treasure's pictures in a row, each amount under it.
func _add_rewards(window: ArtWindow) -> void:
	var rewards: Array = _request.get("rewards", [])
	if rewards.is_empty():
		return
	var step := _rewards.size.x / rewards.size()
	for i in rewards.size():
		var reward: Dictionary = rewards[i]
		var middle := _rewards.position.x + step * (i + 0.5)
		var art := window.picture(reward["icon"], Vector2(middle - 16.0, _rewards.position.y))
		var below: float = _rewards.position.y + (art.texture.get_height() if art != null else 32.0)
		reward_labels.append(window.label(Rect2(middle - step / 2.0, below, step, _rewards.end.y - below),
				reward["caption"]))


# The close ribbon: a place to pick on the art, with a yellow line round the
# ribbon's own shape in place of ChoiceIcon's square frame.
func _add_close(window: ArtWindow) -> void:
	close_button = ChoiceIcon.new(null, _close_box.size, UIText.t("Close the book"))
	close_button.position = _close_box.position
	close_button.pressed.connect(_close)
	window.add_child(close_button)
	close_outline = Control.new()
	close_outline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	close_outline.visible = false
	var yellow: Color = theme.get_color("town_focus", "UIKit")
	close_outline.draw.connect(func() -> void:
		close_outline.draw_polyline(_ribbon, yellow, _ribbon_line))
	window.add_child(close_outline)
	close_button.focus_entered.connect(close_outline.show)
	close_button.focus_exited.connect(close_outline.hide)


# The places, with the ribbon's line closed back to its first corner.
func _read_layout() -> void:
	_map = WindowLayout.rect(LAYOUT, "map")
	_title = WindowLayout.rect(LAYOUT, "title")
	_text = WindowLayout.rect(LAYOUT, "text")
	_rewards = WindowLayout.rect(LAYOUT, "rewards")
	_close_box = WindowLayout.rect(LAYOUT, "close")
	_ribbon = WindowLayout.points(LAYOUT, "ribbon")
	if not _ribbon.is_empty():
		_ribbon.append(_ribbon[0])
	_ribbon_line = WindowLayout.number(LAYOUT, "ribbon_line")


# The outlined label's black edge on a label of another kind.
func _outline(line: Label) -> void:
	line.add_theme_color_override("font_outline_color", theme_color_of(line, "font_outline_color"))
	line.add_theme_constant_override("outline_size", line.get_theme_constant("outline_size", &"HommOutlinedLabel"))


## A colour of the outlined label's look, for a label of another kind.
func theme_color_of(line: Label, color: String) -> Color:
	return line.get_theme_color(color, &"HommOutlinedLabel")


# The land round the spot, shrunk to the page if it is larger, and the cross.
func _add_map(window: ArtWindow) -> void:
	var land: Variant = _request.get("picture")
	if not land is Texture2D:
		return
	var texture: Texture2D = land
	var scale := minf(minf(_map.size.x / texture.get_width(), _map.size.y / texture.get_height()), 1.0)
	map_picture = TextureRect.new()
	map_picture.texture = texture
	map_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	map_picture.size = texture.get_size() * scale
	map_picture.position = (_map.position + (_map.size - map_picture.size) / 2.0).round()
	map_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var look := ShaderMaterial.new()
	look.shader = SHADER
	look.set_shader_parameter("size", map_picture.size)
	map_picture.material = look
	window.add_child(map_picture)
	var cross := TextureRect.new()
	cross.texture = AssetDB.get_texture(CROSS)
	var at: Vector2 = _request.get("cross", texture.get_size() / 2.0)
	if cross.texture != null:
		cross.position = (at * scale - cross.texture.get_size() / 2.0).round()
	cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_picture.add_child(cross)


# Escape, the pause key or Enter closes the book.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause") \
			or event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		_close()


# Answers the run (once the short wait is over), which closes the window.
func _close() -> void:
	if _armed:
		_armed = false
		chosen.emit("")
