extends Node
## Enlarges the finished picture to the window in the way Settings.scaling asks.
##
## The game draws at the base size (1280x720, wider for a wider window), and Godot
## would stretch that to the window with no smoothing, so at 1.5x some pixels come
## out one screen pixel wide and others two. Here the stretch is taken over: the
## game's picture is no longer sent to the window itself; a viewport of the window's
## size draws it there through res://ui/screen_scale.gdshader, or for "xbr"
## res://ui/screen_xbr.gdshader. Input is untouched,
## since Godot works out mouse positions without the rendering.

const SHADER := preload("res://ui/screen_scale.gdshader")
const XBR_SHADER := preload("res://ui/screen_xbr.gdshader")

## Off in a headless run and in the editor's embedded game window.
var active := false

var _screen: RID
var _canvas: RID
var _item: RID
var _material: ShaderMaterial
var _drawn_size := Vector2i.ZERO
var _drawn_source := Vector2i.ZERO
var _drawn_scaling := ""


# Makes the viewport that draws the game's picture on the window, and takes the
# picture off the window itself. Does nothing where it stays off (active).
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Last, so the picture it draws is the one the frame ended with.
	process_priority = 1000
	if DisplayServer.get_name() == "headless" or Engine.is_embedded_in_editor():
		return
	active = true
	var root := get_tree().root.get_viewport_rid()
	_screen = RenderingServer.viewport_create()
	RenderingServer.viewport_set_active(_screen, true)
	RenderingServer.viewport_set_clear_mode(_screen, RenderingServer.VIEWPORT_CLEAR_ALWAYS)
	_canvas = RenderingServer.canvas_create()
	RenderingServer.viewport_attach_canvas(_screen, _canvas)
	_item = RenderingServer.canvas_item_create()
	RenderingServer.canvas_item_set_parent(_item, _canvas)
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	RenderingServer.canvas_item_set_material(_item, _material.get_rid())
	# The game's picture is drawn first, and drawn even though it is not on screen.
	RenderingServer.viewport_set_parent_viewport(root, _screen)
	RenderingServer.viewport_set_update_mode(root, RenderingServer.VIEWPORT_UPDATE_ALWAYS)
	_update()


# Every frame, after everything else has drawn (see process_priority).
func _process(_delta: float) -> void:
	if active:
		_update()


# Frees what was made through the RenderingServer, which Godot doesn't free itself.
func _exit_tree() -> void:
	if not active:
		return
	for rid: RID in [_item, _canvas, _screen]:
		RenderingServer.free_rid(rid)


## How many times the art is enlarged with no smoothing before being smoothed down
## to the window: the next whole number up, so each art pixel keeps a hard middle.
## 1 means plain smoothing.
static func prescale(window: Vector2i, source: Vector2i, scaling: String) -> Vector2:
	if scaling != "sharp" or source.x <= 0 or source.y <= 0:
		return Vector2.ONE
	var ratio := Vector2(window) / Vector2(source)
	return Vector2(maxf(ceilf(ratio.x - 0.001), 1.0), maxf(ceilf(ratio.y - 0.001), 1.0))


# Draws the game's picture onto the window-sized viewport, and when the window,
# the picture or the scaling setting changed, sets up the shader for it again.
func _update() -> void:
	var root := get_tree().root
	# Godot sends the game's picture to the window again whenever the window
	# changes, so it is taken off every frame.
	RenderingServer.viewport_attach_to_screen(root.get_viewport_rid(), Rect2(), DisplayServer.INVALID_WINDOW_ID)
	var size := DisplayServer.window_get_size()
	var source := Vector2i(root.get_visible_rect().size)
	if size == _drawn_size and source == _drawn_source and Settings.scaling == _drawn_scaling:
		return
	_drawn_size = size
	_drawn_source = source
	_drawn_scaling = Settings.scaling
	RenderingServer.viewport_set_size(_screen, maxi(size.x, 1), maxi(size.y, 1))
	RenderingServer.viewport_attach_to_screen(_screen, Rect2(Vector2.ZERO, size), DisplayServer.MAIN_WINDOW_ID)
	var xbr := Settings.scaling == "xbr"
	_material.shader = XBR_SHADER if xbr else SHADER
	# xBR reads the art's own pixels.
	RenderingServer.canvas_item_set_default_texture_filter(_item,
			RenderingServer.CANVAS_ITEM_TEXTURE_FILTER_NEAREST if Settings.scaling in ["nearest", "xbr"]
			else RenderingServer.CANVAS_ITEM_TEXTURE_FILTER_LINEAR)
	if xbr:
		var ratio := Vector2(size) / Vector2(maxi(source.x, 1), maxi(source.y, 1))
		_material.set_shader_parameter("xbr_scale", maxf((ratio.x + ratio.y) / 2.0, 1.0))
	else:
		_material.set_shader_parameter("prescale", prescale(size, source, Settings.scaling))
	RenderingServer.canvas_item_clear(_item)
	RenderingServer.canvas_item_add_texture_rect(_item, Rect2(Vector2.ZERO, size), root.get_texture().get_rid())
