class_name UltimateScrolls
extends Control
## Ultimate's scrolls (docs/ULTIMATE-PLAN.md): one for each unlock, the Mage
## Guild's open scroll enlarged a little with the unlock's words on it. Two ways
## to show them, both over a screen of HoMM3's size:
## - to read (reading true): the given scrolls in a row over a dark sheet; a click
##   or OK or Cancel closes it, and `closed` is emitted;
## - as the log (reading false): strewn at data/ultimate.json's spots around a
##   Grail building's window. The pointer passes through them.

signal closed

const OPEN_SCROLL := "ui/mage_guild/scroll"
const ROLLED_SCROLL := "ui/mage_guild/scroll_rolled"
## Where the words go on the open scroll, before it is enlarged.
const WORDS := Rect2(12, 9, 59, 43)
## The game's fonts the words are written in: large to read, smaller in the log.
const READ_FONT := "ui/font/big"
const LOG_FONT := "ui/font/medium"
const GAP := 16.0
const GLOW := preload("res://ui/scroll_glow.gdshader")
## Darker than HommBookInk: the fonts carry a black shadow, which would show as
## specks round brown letters.
const INK := Color(0.19, 0.085, 0.018)

## The scrolls shown, in order, for tests.
var scrolls: Array[Control] = []

## The scroll that burns (burn_replaced), until the new one has its place.
var burning: Control

var _reading := false
var _previous_focus: Control


func _init(entries: Array[Dictionary] = [], reading := false) -> void:
	_reading = reading
	theme = UIKit.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP if reading else Control.MOUSE_FILTER_IGNORE
	if reading:
		focus_mode = Control.FOCUS_ALL
		UIKit.add_dim(self).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for entry in entries:
		var sheet := scroll(entry, reading)
		scrolls.append(sheet)
		add_child(sheet)


# Lays the scrolls out, and to read takes the focus.
func _ready() -> void:
	_lay_out()
	resized.connect(_lay_out)
	if _reading:
		_previous_focus = get_viewport().gui_get_focus_owner()
		grab_focus()


# To read: a click, OK or Cancel closes it.
func _gui_input(event: InputEvent) -> void:
	if not _reading:
		return
	var clicked: bool = event is InputEventMouseButton and event.pressed
	if clicked or event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_cancel"):
		accept_event()
		close()


## Closes the reading view and gives the focus back.
func close() -> void:
	if is_queued_for_deletion():
		return
	queue_free()
	if is_instance_valid(_previous_focus) and _previous_focus.is_inside_tree():
		_previous_focus.grab_focus()
	closed.emit()


## Burns the scroll that one of those shown replaces: the old one lies in its
## place for a moment, then a Fireball blasts it and the new one is there. In the
## tree, as the log only.
func burn_replaced() -> void:
	var shown := Ultimate.scrolls()
	var at := shown.find_custom(func(entry: Dictionary) -> bool: return entry.has("replaces"))
	if _reading or at < 0 or at >= scrolls.size():
		return
	var old := Ultimate.unlocks().filter(func(entry: Dictionary) -> bool: return entry["id"] == shown[at]["replaces"])
	if old.is_empty():
		return
	var look: Dictionary = Ultimate.scroll_look()["burn"]
	var fresh := scrolls[at]
	fresh.visible = false
	burning = scroll(old[0])
	burning.position = fresh.position
	burning.rotation = fresh.rotation
	add_child(burning)
	var tween := create_tween()
	tween.tween_interval(float(look["wait_seconds"]))
	tween.tween_callback(func() -> void:
		AudioDB.play_sfx(look["sound"])
		ForgeAnimation.blast(self, fresh.position + fresh.size / 2.0, look))
	tween.tween_interval(float(look["swap_seconds"]))
	tween.tween_callback(func() -> void:
		burning.queue_free()
		burning = null
		fresh.visible = true)


## One open scroll with an unlock's words, enlarged by scroll_look's scale, or
## to read by its read_scale and in the larger font.
static func scroll(entry: Dictionary, to_read := false) -> Control:
	var look := Ultimate.scroll_look()
	var scale_by := float(look.get("read_scale" if to_read else "scale", 1.0))
	var texture := AssetDB.get_texture(OPEN_SCROLL)
	var sheet := Control.new()
	sheet.size = Vector2(texture.get_size()) * scale_by
	sheet.pivot_offset = sheet.size / 2.0
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var paper := TextureRect.new()
	paper.texture = texture
	paper.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	paper.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var glow := ShaderMaterial.new()
	glow.shader = GLOW
	glow.set_shader_parameter("strength", float(look.get("glow", 0.0)))
	paper.material = glow
	sheet.add_child(paper)
	var words := Label.new()
	words.theme_type_variation = &"HommBookInk"
	words.add_theme_color_override("font_color", INK)
	var font := AssetDB.get_font(READ_FONT if to_read else LOG_FONT)
	if font != null:
		words.add_theme_font_override("font", font)
		words.add_theme_font_size_override("font_size", (font as FontFile).fixed_size)
	words.text = String(entry.get("scroll", ""))
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.position = WORDS.position * scale_by
	words.size = WORDS.size * scale_by
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet.add_child(words)
	return sheet


# To read: a row in the middle. As the log: each at its spot, a little turned;
# more scrolls than spots start over at the first.
func _lay_out() -> void:
	if scrolls.is_empty():
		return
	if _reading:
		var width := scrolls[0].size.x
		var left := (size.x - width * scrolls.size() - GAP * (scrolls.size() - 1)) / 2.0
		for i in scrolls.size():
			scrolls[i].position = Vector2(left + i * (width + GAP), (size.y - scrolls[i].size.y) / 2.0).round()
		return
	var spots: Array = Ultimate.scroll_look().get("spots", [])
	for i in scrolls.size():
		if spots.is_empty():
			break
		var spot: Dictionary = spots[i % spots.size()]
		scrolls[i].position = Vector2(spot["x"], spot["y"])
		scrolls[i].rotation = deg_to_rad(float(spot["turn"]))
