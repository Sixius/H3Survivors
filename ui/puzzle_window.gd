class_name PuzzleWindow
extends Control
## HoMM3's puzzle map: the grey land around the buried Grail with an X on it,
## under the Hero's Town's 48 puzzle pieces. Each Obelisk visited uncovers its
## share of the pieces, in the game's own order; the pieces this visit uncovers
## fade away. Set it up before adding it. The game is paused while it is open.

signal closed

const ART := "ui/puzzle/"
const SIZE := Vector2(800, 600)
const PIECES := 48
## Its places are in data/window_layouts.json (WindowLayout), window "puzzle".
const LAYOUT := "puzzle"

## Where things are on the art, as the original lays them out.
static var MAP: Rect2:
	get: return WindowLayout.rect(LAYOUT, "map")
static var MAP_BORDER: Rect2:
	get: return WindowLayout.rect(LAYOUT, "map_border")
static var LOGO: Vector2:
	get: return WindowLayout.point(LAYOUT, "logo")
static var TITLE: Rect2:
	get: return WindowLayout.rect(LAYOUT, "title")
static var COUNT: Rect2:
	get: return WindowLayout.rect(LAYOUT, "count")
static var OK: Rect2:
	get: return WindowLayout.rect(LAYOUT, "ok")
static var RESOURCE_BAR: Vector2:
	get: return WindowLayout.point(LAYOUT, "resource_bar")
## How long the newly uncovered pieces take to fade.
const FADE_SECONDS := 2.0
const CROSS_SIZE := 10.0
const CROSS_WIDTH := 4.0
const CROSS_COLOR := Color(0.85, 0.08, 0.05)
const SHADER := preload("res://ui/puzzle_grey.gdshader")
## Without the pieces' table: a plain cover of 8 x 6 squares.
const COVER_GRID := Vector2i(8, 6)
const COVER_COLOR := Color(0.24, 0.17, 0.1)

## For tests: the pieces still covering the picture, and those fading.
var covering: Array[Control] = []
var fading: Array[Control] = []
var ok_button: HommButton

var _picture: Texture2D
var _town := ""
var _visited := 0
var _total := 0
var _fade_from := -1
## Where the X is drawn on the picture.
var cross_at := MAP.size / 2.0
var _window: ArtWindow


## picture: the land (PuzzlePicture's texture). visited of total Obelisks; the
## pieces uncovered since fade_from were visited fade away (-1: none fade).
## cross: where the Grail's tile is in the picture (PuzzlePicture.cross_at);
## the middle when left out.
func setup(picture: Texture2D, town: String, visited: int, total: int, fade_from := -1,
		cross := Vector2(296, 272)) -> void:
	_picture = picture
	_town = town
	_visited = visited
	_total = total
	_fade_from = fade_from
	cross_at = cross


## How many pieces are gone once visited of total Obelisks are: the original's
## rule, 48 x visited / total, rounded down.
static func uncovered(visited: int, total: int) -> int:
	return 0 if total <= 0 else clampi(PIECES * visited / total, 0, PIECES)


## The Town's pieces as [x, y, rank], piece k first, read from the game by the
## importer; [] without them.
static func pieces_of(town: String) -> Array:
	var path := AssetDB.imported_root() + ART + "pieces.json"
	if not FileAccess.file_exists(path):
		return []
	var pieces: Variant = JsonFile.load_dict(path).get("pieces", {}).get(town, [])
	return pieces if pieces is Array and pieces.size() == PIECES else []


# Lays out the grey land with its X, the pieces, the title, the count and OK.
func _ready() -> void:
	var center := UIKit.center_window(self)
	_window = ArtWindow.new(ART + "window", SIZE)
	center.add_child(_window)

	var border := ColorRect.new()
	border.color = Color.BLACK
	_place(border, MAP_BORDER)
	var land := TextureRect.new()
	land.texture = _picture
	land.material = ShaderMaterial.new()
	(land.material as ShaderMaterial).shader = SHADER
	_place(land, MAP)
	var cross := Control.new()
	cross.draw.connect(_draw_cross.bind(cross))
	_place(cross, MAP)
	_lay_pieces()

	var logo := TextureRect.new()
	logo.texture = AssetDB.get_texture(ART + "logo")
	logo.position = LOGO
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_window.add_child(logo)
	_window.label(TITLE, UIText.t("Puzzle Map"), &"HommTitle")
	_window.label(COUNT, UIText.t("%d of %d Obelisks") % [_visited, _total])
	var bar := ResourceDateBar.new()
	bar.position = RESOURCE_BAR
	bar.date_label.text = ResourceDateBar.run_date()
	_window.add_child(bar)
	ok_button = _window.image_button(ART + "ok", "OK", OK, UIText.t("Return to the game"))
	ok_button.pressed.connect(func() -> void: closed.emit())
	ok_button.grab_focus()
	AudioDB.play_sfx("sfx/obelisk")


# Escape, the pause key or the puzzle key closes it.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause") \
			or event.is_action_pressed("puzzle"):
		get_viewport().set_input_as_handled()
		closed.emit()


# Each piece covers the land, fades away (uncovered by this visit) or is gone.
func _lay_pieces() -> void:
	var gone := uncovered(_visited, _total)
	var fade_below := uncovered(_fade_from, _total) if _fade_from >= 0 else gone
	var pieces := pieces_of(_town)
	for k in PIECES:
		var piece: Control
		var rank := k
		if pieces.is_empty():
			# A plain square in a fixed jumbled order.
			var cell := Vector2(MAP.size) / Vector2(COVER_GRID)
			var square := ColorRect.new()
			square.color = COVER_COLOR.lightened(0.08 * (k % 3))
			_place(square, Rect2(MAP.position + Vector2(k % COVER_GRID.x, k / COVER_GRID.x) * cell, cell))
			piece = square
			rank = (k * 29) % PIECES
		else:
			var picture := TextureRect.new()
			picture.texture = AssetDB.get_texture("%s%s/%02d" % [ART, _town, k])
			picture.position = Vector2(pieces[k][0], pieces[k][1])
			picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_window.add_child(picture)
			piece = picture
			rank = int(pieces[k][2])
		if rank >= gone:
			covering.append(piece)
		elif rank >= fade_below:
			fading.append(piece)
			create_tween().tween_property(piece, "modulate:a", 0.0, FADE_SECONDS)
		else:
			piece.visible = false


# Puts a control in a box of the window, letting the mouse through.
func _place(control: Control, rect: Rect2) -> void:
	control.position = rect.position
	control.size = rect.size
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_window.add_child(control)


# The X on the Grail's tile, wherever the picture put it.
func _draw_cross(on: Control) -> void:
	for corner: Vector2 in [Vector2(1, 1), Vector2(1, -1)]:
		on.draw_line(cross_at - corner * CROSS_SIZE, cross_at + corner * CROSS_SIZE, CROSS_COLOR, CROSS_WIDTH)
