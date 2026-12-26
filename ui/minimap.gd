class_name Minimap
extends Control
## HoMM3's minimap: the whole map, shrunk into the frame's box. Land is black
## until the Hero has seen it; seen land shows its terrain's colour, darker
## where scenery covers it, water for lakes, and rivers in their kind's colour
## while Settings.rivers is on. The enemy castle shows in its
## owner's colour. Over that lie places (neutral grey, the Hero's red once
## flagged, darker once used), chests, the Hero, and a dashed box for what is on
## screen. Holding the left button shows that spot, pausing the game, with the
## shroud over land not seen yet; letting go goes back to the Hero. Settings.minimap_look and
## minimap_look_pauses switch the looking and the pause. Settings are in feel.json under
## "minimap"; the colours are HoMM3's (see its _meta).

const PEEK_SOURCE := "minimap"
const LAKE := "lake"

## Seconds of play between each look at what the Hero has seen, as real time,
## so it keeps up while the game is paused.
var refresh_seconds := 0.25

var _map: WorldMap
var _hero: Node2D
var _camera: Camera2D
## Gives the chests' positions, as PackedVector2Array.
var _chests: Callable
## Gives the places, as Array[MapSite].
var _sites: Callable
## The land the Seer's maps show, outlined: areas() -> Array of Rect2 in the
## world. Unset, none.
var areas: Callable
## Lies over unseen land on the map while looking around, set by the run; null for none.
var shroud: Shroud
## How much of the play area the HUD covers, right and bottom.
var _covered := Vector2.ZERO
var _rules: Dictionary = {}
var _image: Image
var _texture: ImageTexture
## 1 for each tile the Hero has seen.
var _explored := PackedByteArray()
var _since := 0.0
var _peeking := false
var _camera_home := Vector2.ZERO
## The spot looked at, in the world; INF before one is.
var _peek_spot := Vector2.INF


## Starts the minimap on a run's map. chests and sites are called on each
## refresh: chests() -> PackedVector2Array, sites() -> Array of MapSite.
func setup(map: WorldMap, hero: Node2D, camera: Camera2D, covered: Vector2,
		chests: Callable, sites: Callable) -> void:
	_map = map
	_hero = hero
	_camera = camera
	_covered = covered
	_chests = chests
	_sites = sites
	_rules = JsonFile.feel("minimap")
	refresh_seconds = float(_rules.get("refresh_seconds", refresh_seconds))
	_explored.resize(map.size * map.size)
	_explored.fill(0)
	_image = Image.create_empty(map.size, map.size, false, Image.FORMAT_RGBA8)
	_image.fill(_color("unexplored"))
	_texture = ImageTexture.create_from_image(_image)
	refresh()


# Runs while the game is paused, so looking around works then too.
func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS


# Follows the rivers setting.
func _ready() -> void:
	Settings.changed.connect(_recolor_rivers)


# Rivers switched: the seen river tiles take their new colour.
func _recolor_rivers() -> void:
	if _map == null or _image == null:
		return
	var changed := false
	for river: Dictionary in _map.rivers:
		for cell: Vector2i in river["cells"]:
			if is_explored(cell):
				_image.set_pixelv(cell, tile_color(cell))
				changed = true
	if changed:
		refresh_all()


# Keeps the look on its spot, and looks at what the Hero has seen now and then.
func _process(delta: float) -> void:
	# Looking without the pause, the Hero rides on: the view stays on the spot.
	if _peeking and _peek_spot != Vector2.INF and is_instance_valid(_camera) and is_instance_valid(_hero):
		_camera.position = _camera_home + _peek_spot - _hero.global_position
	_since += delta
	if _since >= refresh_seconds:
		_since = 0.0
		refresh()


# Never leaves the game paused or the view moved.
func _exit_tree() -> void:
	_end_peek()


## Marks what the Hero sees now and redraws.
func refresh() -> void:
	if _map == null or not is_instance_valid(_hero):
		return
	if explore(_view_cells(_hero.global_position)):
		_texture.update(_image)
		if _peeking and shroud != null:
			shroud.cover(_explored)
	queue_redraw()


## Redraws after explore() was called from outside.
func refresh_all() -> void:
	if _texture != null:
		_texture.update(_image)
	queue_redraw()


## Marks the tiles in cells as seen; true when any was new. refresh() or
## refresh_all() shows them.
func explore(cells: Rect2i) -> bool:
	var seen := cells.intersection(Rect2i(0, 0, _map.size, _map.size))
	var changed := false
	for y in range(seen.position.y, seen.end.y):
		for x in range(seen.position.x, seen.end.x):
			var at := y * _map.size + x
			if _explored[at] == 0:
				_explored[at] = 1
				_image.set_pixel(x, y, tile_color(Vector2i(x, y)))
				changed = true
	return changed


## Whether the Hero has seen the tile.
func is_explored(cell: Vector2i) -> bool:
	return _map != null and _map.has_cell(cell) and _explored[cell.y * _map.size + cell.x] == 1


## How many tiles have been seen.
func explored_count() -> int:
	return _explored.count(1)


## A seen tile's colour: the castle's owner, water, a river, or its terrain open or covered.
func tile_color(cell: Vector2i) -> Color:
	if _map.has_siege() and _map.siege.has_point(cell):
		return _color("castle")
	var cover := _map.cover_of(cell)
	if cover == LAKE:
		return _color("water")
	var river := _map.river_of(cell)
	if Settings.rivers and cover.is_empty() and not river.is_empty() and _rules.get("rivers", {}).has(river):
		return Color(_rules["rivers"][river] as String)
	var pair: Array = _rules["terrain"].get(_map.terrain_of(cell), _rules["terrain"][TerrainGround.GRASS])
	return Color(pair[0] if cover.is_empty() else pair[1] as String)


## The tiles of the play area around a point, as the Hero sees it.
func _view_cells(middle: Vector2) -> Rect2i:
	var seen := _play_size()
	var from := _map.cell_at(middle - seen / 2.0)
	var to := _map.cell_at(middle + seen / 2.0)
	return Rect2i(from, to - from + Vector2i.ONE)


# The world size of what the frame leaves of the screen.
func _play_size() -> Vector2:
	var zoom := _camera.zoom if is_instance_valid(_camera) else Vector2.ONE
	return (get_viewport_rect().size - _covered) / zoom


# The land, then the places, chests, Seer's areas, the Hero and the view box.
func _draw() -> void:
	if _map == null:
		return
	draw_texture_rect(_texture, Rect2(Vector2.ZERO, size), false)
	var sites: Array = _sites.call() if _sites.is_valid() else []
	for site: MapSite in sites:
		if is_explored(_map.cell_at(site.position)):
			var key := "flagged" if site.owned else "used" if site.used else "place"
			_mark(site.position, _color(key), float(_rules["place_size"]))
	var chests: PackedVector2Array = _chests.call() if _chests.is_valid() else PackedVector2Array()
	for at in chests:
		if is_explored(_map.cell_at(at)):
			_mark(at, _color("chest"), float(_rules["chest_size"]))
	var shown: Array = areas.call() if areas.is_valid() else []
	for area: Rect2 in shown:
		draw_rect(Rect2(to_minimap(area.position), area.size * _scale()).abs(), _color("seer_area"), false, 1.0)
	if is_instance_valid(_hero):
		_mark(_hero.global_position, _color("hero"), float(_rules["hero_size"]))
	_draw_view()


# A square mark at a world point, never smaller than a pixel.
func _mark(at: Vector2, color: Color, side: float) -> void:
	var middle := to_minimap(at)
	draw_rect(Rect2((middle - Vector2.ONE * side / 2.0).round(), Vector2.ONE * side), color)


# The dashed box around what is on screen.
func _draw_view() -> void:
	if not is_instance_valid(_camera):
		return
	var seen := _play_size()
	var top_left := _camera.get_screen_center_position() - get_viewport_rect().size / _camera.zoom / 2.0
	var box := Rect2(to_minimap(top_left), seen * _scale()).abs()
	var dash := float(_rules["view_dash"])
	var color := _color("view")
	var corners := [box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)]
	for i in 4:
		draw_dashed_line(corners[i], corners[(i + 1) % 4], color, 1.0, dash, false)


## A world point's place on the minimap.
func to_minimap(at: Vector2) -> Vector2:
	return (at - _map.bounds.position) * _scale()


## The world point under a point on the minimap.
func to_world(at: Vector2) -> Vector2:
	return _map.bounds.position + at / _scale()


# Minimap pixels per world unit.
func _scale() -> Vector2:
	return size / _map.bounds.size


# Holding the left button looks; letting go comes back; moving looks elsewhere.
func _gui_input(event: InputEvent) -> void:
	if _map == null:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and not Settings.minimap_look:
			return
		if event.pressed:
			_start_peek(event.position)
		else:
			_end_peek()
		accept_event()
	elif event is InputEventMouseMotion and _peeking:
		_peek_at(event.position)
		accept_event()


## Whether the player is looking around with the minimap.
func is_peeking() -> bool:
	return _peeking


## How far looking around has moved the camera off the Hero.
func look_offset() -> Vector2:
	return _camera.position - _camera_home if _peeking and is_instance_valid(_camera) else Vector2.ZERO


# Not while something else has paused the game: a window is up.
func _start_peek(at: Vector2) -> void:
	if _peeking or GameClock.is_paused() or not is_instance_valid(_camera):
		return
	_peeking = true
	_camera_home = _camera.position
	_peek_spot = Vector2.INF
	if shroud != null:
		shroud.cover(_explored)
	if Settings.minimap_look_pauses:
		GameClock.pause(PEEK_SOURCE)
	_peek_at(at)


# Looks at a spot of the map, seen or not: the shroud lies over unseen land.
func _peek_at(at: Vector2) -> void:
	if not is_instance_valid(_hero):
		return
	var spot := to_world(at.clamp(Vector2.ZERO, size))
	_peek_spot = spot
	_camera.position = _camera_home + spot - _hero.global_position
	_camera.reset_smoothing()
	_camera.force_update_scroll()
	queue_redraw()


## Puts the view back on the Hero at once, if the player is looking around.
func stop_looking() -> void:
	if _peeking:
		_end_peek()
		if is_instance_valid(_camera):
			_camera.reset_smoothing()


# The view back on the Hero, the game going again.
func _end_peek() -> void:
	if not _peeking:
		return
	_peeking = false
	if is_instance_valid(shroud):
		shroud.visible = false
	if is_instance_valid(_camera):
		_camera.position = _camera_home
		_camera.force_update_scroll()
	GameClock.resume(PEEK_SOURCE)
	queue_redraw()


# A colour from feel.json's minimap colours.
func _color(key: String) -> Color:
	return Color(_rules["colors"][key] as String)
