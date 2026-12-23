class_name MapSite
extends Node2D
## One place on the map: its picture, standing on its foot (position), and what
## has happened to it this run. MapObjectManager makes and runs these.

## The place's entry in map_objects.json.
var entry: Dictionary = {}
## Placed so far in this run before it, for rolls that differ per place.
var number := 0
## Used up: drawn darker, still moving, and not visited again unless refilled.
var used := false
## Times it has filled again since it was placed.
var refills := 0
## Waiting on its window.
var waiting := false
## Visited and left unused: the Hero must ride out of reach before it counts again.
var leave_first := false
## 0 to 1, for places that fill over time (a flag rising).
var progress := 0.0
## Flies the Hero's flag.
var owned := false
## Shows the capture ring as progress fills.
var flagged := false
## Anything a behavior keeps per place, such as the offers it showed.
var state: Dictionary = {}
## Pixels between its body and the Hero's at which the Hero visits.
var reach := 0.0

var _sprite := AnimatedSprite2D.new()
## Its art is the snowy look (an id ending in _snow), greyed with Settings.less_white_snow.
var _snowy := false
## The owner's flag over the picture (mines), white art tinted in the owner's
## colour: a neutral grey until the place is owned. Null for art without one.
var _flag_sprite: AnimatedSprite2D = null
var _flag: Dictionary = {}
var _tint := Color.WHITE
var _visited_tint := Color.WHITE
## The middle of the picture, from the foot: the capture ring is drawn round it.
var _middle := Vector2.ZERO
## Its ground in pixels, wide and high, above its foot (the entry's size).
var ground_size := Vector2(32.0, 32.0)
## The box round its picture's solid pixels, shadows left out, from the foot:
## where the Hero touches it. Its ground when the art can't be read.
var _body := Rect2()

## After a place's art id: its flag alone (AssetDB), in white.
const FLAG_SUFFIX := "_flag"


## art: the picture's asset id. flag: rules.flag in map_objects.json.
## tile: pixels along a map tile's side, for the depth of the place's ground.
func setup(data: Dictionary, art: String, rules: Dictionary, place_number: int, tile: float = 32.0) -> void:
	entry = data
	number = place_number
	_flag = rules["flag"]
	reach = data.get("reach", rules["reach"])
	var tint: Array = data.get("tint", [1.0, 1.0, 1.0])
	_tint = Color(tint[0], tint[1], tint[2])
	var dark: Array = rules["visited_tint"]
	_visited_tint = Color(dark[0], dark[1], dark[2])
	var frames := AssetDB.get_frames(art)
	_sprite.sprite_frames = frames
	_snowy = art.ends_with("_snow")
	_grey_snow()
	if _snowy and not Settings.changed.is_connected(_grey_snow):
		Settings.changed.connect(_grey_snow)
	_sprite.centered = false
	var first := frames.get_frame_texture("idle", 0)
	var size := first.get_size() if first != null else Vector2.ZERO
	var anchors: Dictionary = frames.get_meta("anchors", {})
	# Still art has no anchor: it stands on the middle of its bottom edge.
	var offset := -(anchors.get("idle", Vector2(size.x / 2.0, size.y)) as Vector2)
	# The box round the solid pixels: HoMM3 frames keep empty columns (the
	# terrain mines have a whole tile's width on the left) and shadows falling
	# to the left, so the frame itself is often off.
	var body := AssetDB.solid_rect(art, "idle", float(_flag.get("ring_trim", 0.0))) if first != null else Rect2()
	_middle = offset + body.get_center()
	# The picture sorts by the back edge of the ground it stands on, not by its
	# foot, so a unit anywhere on that ground is drawn over it and only one
	# behind it is hidden. The picture itself stays where it was.
	var size_tiles: Array = data.get("size", [1, 1])
	ground_size = Vector2(float(size_tiles[0]), float(size_tiles[1])) * tile
	var depth := ground_size.y
	var ground := Rect2(-ground_size.x / 2.0, -ground_size.y, ground_size.x, ground_size.y)
	_body = Rect2(offset + body.position, body.size) if body.has_area() else ground
	y_sort_enabled = true
	_sprite.position = Vector2(0.0, -depth).round()
	_sprite.offset = (offset + Vector2(0.0, depth)).round()
	_sprite.modulate = _tint
	# So the flag, drawn by this node, lies over the picture.
	_sprite.show_behind_parent = true
	if _sprite.get_parent() == null:
		add_child(_sprite)
	_sprite.play("idle")
	# Places of one kind don't move in step, as in HoMM3: each starts its loop
	# further along by its number.
	var count := frames.get_frame_count("idle")
	if count > 1:
		_sprite.frame = number % count
	_setup_flag(art)
	queue_redraw()


# Art with a flag has <art>_flag beside it (the importer's flag_mask).
func _setup_flag(art: String) -> void:
	var id := art + FLAG_SUFFIX
	if not AssetDB.has_texture(id) or not _flag.has("neutral_color"):
		return
	if _flag_sprite == null:
		_flag_sprite = AnimatedSprite2D.new()
		_flag_sprite.centered = false
		_flag_sprite.show_behind_parent = true
		add_child(_flag_sprite)
		_sprite.frame_changed.connect(func() -> void: _flag_sprite.frame = _sprite.frame)
	_flag_sprite.sprite_frames = AssetDB.get_frames(id)
	_flag_sprite.position = _sprite.position
	_flag_sprite.offset = _sprite.offset
	_flag_sprite.animation = "idle"
	_flag_sprite.frame = _sprite.frame
	_paint_flag()


# Colours the flag: the player's colour once owned, else the neutral grey.
func _paint_flag() -> void:
	if _flag_sprite == null:
		return
	if owned:
		var colors: Array = _flag["player_colors"]
		var parts: Array = colors[clampi(Settings.player_color, 0, colors.size() - 1)]
		_flag_sprite.modulate = Color(parts[0], parts[1], parts[2])
	else:
		_flag_sprite.modulate = _color("neutral_color")


## Whether the place flies a flag (mines): grey, then the owner's colour.
func has_flag() -> bool:
	return _flag_sprite != null


## The colour its flag flies, for tests.
func flag_color() -> Color:
	return _flag_sprite.modulate if _flag_sprite != null else Color.TRANSPARENT


## Marks the place used: drawn darker and not visited again unless refilled.
func use_up() -> void:
	used = true
	_sprite.modulate = _tint * _visited_tint
	queue_redraw()


## Ready to visit again (the Windmill each Week). refills counts these, for rolls.
func refill() -> void:
	used = false
	refills += 1
	_sprite.modulate = _tint
	queue_redraw()


## How far a place that fills over time has come, 0 to 1 (the capture ring).
func set_progress(value: float) -> void:
	value = clampf(value, 0.0, 1.0)
	if value != progress:
		progress = value
		queue_redraw()


## The Hero has taken the place: it flies their flag.
func set_owned() -> void:
	owned = true
	progress = 1.0
	_paint_flag()
	queue_redraw()


## Whether its picture plays (for tests).
func is_animating() -> bool:
	return _sprite.is_playing()


## Whether a box (the Hero's body, Hero.body_box) touches it: overlaps its body
## grown by reach.
func touches(box: Rect2) -> bool:
	# touch_area() written out: every place asks each frame.
	return Rect2(position + _body.position, _body.size).grow(reach).intersects(box, true)


## Where on the map a box must reach to touch it: its body grown by reach.
func touch_area() -> Rect2:
	return body_area().grow(reach)


## Its body, where it stands on the map.
func body_area() -> Rect2:
	return Rect2(position + _body.position, _body.size)


## Its body, from its foot.
func body() -> Rect2:
	return _body


# A ring round the middle of the picture that fills as progress does, while it
# is being captured, about as wide as the body the Hero must stay by.
func _draw() -> void:
	if not flagged:
		return
	if not owned and progress > 0.0:
		draw_arc(_middle, maxf(_body.size.x, _body.size.y) / 2.0 + reach, -PI / 2.0, -PI / 2.0 + TAU * progress, 48,
				_color("ring_color"), 2.0)


# A colour from rules.flag, given as [r, g, b].
func _color(key: String) -> Color:
	var parts: Array = _flag[key]
	return Color(parts[0], parts[1], parts[2])



# The snowy look greyed, or not, as Settings.less_white_snow says.
func _grey_snow() -> void:
	_sprite.material = TerrainGround.snow_material(JsonFile.cached_field(TerrainGround.FEEL_PATH, "ground"), true) \
			if _snowy and Settings.less_white_snow else null
