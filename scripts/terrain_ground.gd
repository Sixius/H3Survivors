class_name TerrainGround
extends Node2D
## Draws a WorldMap: its terrain, meeting the next through HoMM3's edge tiles
## (TerrainEdges; a soft fade where a terrain's edge art is missing), its
## roads, its scenery lying flat so it never hides a unit, and the mountains
## around it, far enough out that nothing past them is ever seen. It is drawn
## once, in square chunks, so only what is on screen costs anything. Lava (and
## water) glows as in HoMM3, through steps of its art (ui/ground/<terrain>_<n>)
## swapped in place; animated scenery such as lava pools plays as sprites. Each
## tile shows a frame of its own, now and then a decorated one, as in HoMM3.
## Rivers lie between the ground and the roads, rippling through the steps of
## their art (ui/river/<kind>_<frame>), unless Settings.rivers is off. With
## Settings.less_white_snow, snow, its edge tiles and the scenery standing on
## it are drawn greyer.

const FEEL_PATH := "res://data/feel.json"
const GRASS := "grass"
const SNOW := "snow"
## How the pictures of snow's own river begin (ui/river/icy_<frame>).
const ICY_RIVER := "icy_"
## Each of these fades over those before it.
const OVERLAP: Array[String] = ["sand", "dirt", "lava", "subterranean", "rough", "grass", "swamp", "snow"]
## Tiles along a chunk's side.
const CHUNK := 16
## HoMM3's road pieces by what they join (north 1, east 2, south 4, west 8), as
## [frame, mirrored left to right, mirrored top to bottom].
const ROAD_PIECES: Array = [
	[16, false, false], [14, false, true], [15, false, false], [0, false, true],
	[14, false, false], [10, false, false], [0, false, false], [6, false, false],
	[15, true, false], [0, true, true], [12, false, false], [8, false, true],
	[0, true, false], [6, true, false], [8, false, false], [16, false, false],
]

## HoMM3's river pieces by what they join (north 1, east 2, south 4, west 8), as
## [first frame, how many look alike from there, mirrored left to right,
## mirrored top to bottom]. A river's end is a straight piece cut off at the
## tile's side, hidden under scenery.
const RIVER_PIECES: Array = [
	[9, 1, false, false], [9, 2, false, true], [11, 2, false, false], [0, 4, false, true],
	[9, 2, false, false], [9, 2, false, false], [0, 4, false, false], [7, 2, false, false],
	[11, 2, true, false], [0, 4, true, true], [11, 2, false, false], [5, 2, false, true],
	[0, 4, true, false], [7, 2, true, false], [5, 2, false, false], [4, 1, false, false],
]

var _map: WorldMap
var _rules: Dictionary = {}
var _seed := 0
var _roads := true
## Terrain -> its art; an AnimatedTexture where the art has steps.
var _ground_art: Dictionary[String, Texture2D] = {}
var _cycling: Array[AnimatedTexture] = []
## Terrain -> whether it has edge tiles.
var _edged: Dictionary[String, bool] = {}
## Terrain -> whether its tiles pick frames of their own (_varies).
var _varied: Dictionary[String, bool] = {}
## Scenery id -> its frames when it has more than one, else null.
var _animated: Dictionary[String, SpriteFrames] = {}
## River art id -> its picture, an AnimatedTexture where it ripples; null
## where there is no art.
var _river_art: Dictionary[String, Texture2D] = {}
## Rippling river art -> its steps a second.
var _rippling: Dictionary[AnimatedTexture, float] = {}
## The ground's chunks, redrawn when rivers are switched.
var _chunks: Array[Node2D] = []
## Settings.rivers as last drawn.
var _rivers_shown := true
## The cells last drawn.
var _drawn := Rect2i()
## Settings.less_white_snow as last drawn.
var _snow_greyed := false
## The scenery ids drawn for snow alone (the catalog's "snow" list).
var _snow_scenery: Dictionary[String, bool] = {}
## The materials for snowy art, each made once: scenery's (false), places' (true).
static var _snow_materials: Dictionary[bool, ShaderMaterial] = {}


func _init() -> void:
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED


func _ready() -> void:
	Settings.changed.connect(_on_settings_changed)


# Rivers switched on or off in Options: the chunks are drawn again. Less white
# snow switched: everything is laid again, its scenery too.
func _on_settings_changed() -> void:
	if _map == null:
		return
	if Settings.less_white_snow != _snow_greyed:
		_rivers_shown = Settings.rivers
		_show(_map, _seed, _drawn, _roads)
		return
	if Settings.rivers == _rivers_shown:
		return
	_rivers_shown = Settings.rivers
	for chunk in _chunks:
		chunk.queue_redraw()
	set_process(not _cycling.is_empty() or _rivers_shown and not _rippling.is_empty())


## Replaces whatever was drawn before.
func show_map(map: WorldMap, run_seed: int) -> void:
	var rules: Variant = JsonFile.load_field(FEEL_PATH, "ground")
	if not rules is Dictionary:
		return
	var reach := int(rules["outside_tiles"])
	map.lay_edge(reach)
	_show(map, run_seed, Rect2i(Vector2i.ZERO, Vector2i.ONE * map.size).grow(reach), true)


## Draws only the tiles in cells (they may reach past the map's edge), and the
## scenery touching them, roads or not. Replaces whatever was drawn before. For
## the puzzle picture, which hides roads.
func show_area(map: WorldMap, run_seed: int, cells: Rect2i, roads: bool) -> void:
	var rules: Variant = JsonFile.load_field(FEEL_PATH, "ground")
	if not rules is Dictionary:
		return
	if map.edge_scenery.is_empty():
		map.lay_edge(int(rules["outside_tiles"]))
	_show(map, run_seed, cells, roads)


# Lays the ground in chunks over the drawn cells, then the scenery in chunks
# by the tile of each piece's bottom right corner, and gets every river
# picture ready.
func _show(map: WorldMap, run_seed: int, drawn: Rect2i, roads: bool) -> void:
	_drawn = drawn
	_map = map
	_seed = run_seed
	_roads = roads
	_snow_greyed = Settings.less_white_snow
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_rules = JsonFile.load_field(FEEL_PATH, "ground")
	_ground_art.clear()
	_cycling.clear()
	_edged.clear()
	_varied.clear()
	_animated.clear()
	_river_art.clear()
	_rippling.clear()
	_chunks.clear()
	_rivers_shown = Settings.rivers
	_read_snow_scenery()
	for terrain in OVERLAP:
		_art(terrain)
	for x in range(drawn.position.x, drawn.end.x, CHUNK):
		for y in range(drawn.position.y, drawn.end.y, CHUNK):
			_chunks.append(_add_layer(_draw_chunk.bind(Rect2i(x, y, CHUNK, CHUNK).intersection(drawn))))
	# Scenery in chunks too, by the tile of each piece's bottom right corner, row
	# by row from the top so nearer pieces cover farther ones.
	var by_chunk: Dictionary = {}
	for piece: Dictionary in map.scenery + map.edge_scenery:
		var rect: Rect2i = piece["rect"]
		if not rect.intersects(drawn):
			continue
		by_chunk.get_or_add(Vector2i((Vector2(rect.end - Vector2i.ONE) / CHUNK).floor()), []).append(piece)
	var keys := by_chunk.keys()
	keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or a.y == b.y and a.x < b.x)
	for key: Vector2i in keys:
		_add_scenery(by_chunk[key])
	# The art of every river on the map, drawn or not, so switching rivers on
	# later finds it ready.
	for river: Dictionary in map.rivers:
		for cell: Vector2i in river["cells"]:
			var piece: Array = RIVER_PIECES[map.river_joins(cell)]
			for n in int(piece[1]):
				_river_texture("%s_%d" % [river["kind"], int(piece[0]) + n])
	set_process(not _cycling.is_empty() or _rivers_shown and not _rippling.is_empty())


## For the debug console: the map's rivers and whether they are drawn.
func rivers_text() -> String:
	if _map == null:
		return "no map"
	var kinds: PackedStringArray = []
	var tiles := 0
	for river: Dictionary in _map.rivers:
		kinds.append("%s %d" % [river["kind"], (river["cells"] as Array).size()])
		tiles += (river["cells"] as Array).size()
	return "rivers %s: %d (%s), %d tiles; %d rippling pictures" % ["shown" if _rivers_shown else "hidden",
			_map.rivers.size(), ", ".join(kinds) if kinds else "none", tiles, _rippling.size()]


## How many river tiles the chunks draw now: none while Settings.rivers is off.
func drawn_river_tiles() -> int:
	if _map == null or not _rivers_shown:
		return 0
	var tiles := 0
	for river: Dictionary in _map.rivers:
		tiles += (river["cells"] as Array).size()
	return tiles


## For the debug console: which terrains glow, and how many scenery pieces play.
func animation_text() -> String:
	var glowing: PackedStringArray = []
	for terrain: String in _ground_art:
		if _ground_art[terrain] is AnimatedTexture:
			glowing.append("%s (%d steps)" % [terrain, (_ground_art[terrain] as AnimatedTexture).frames])
	var playing := get_children().filter(func(child: Node) -> bool: return child is AnimatedSprite2D).size()
	return "glowing ground: %s; animated scenery: %d" % [", ".join(glowing) if glowing else "none", playing]


## For the debug console: which terrains pick a frame per tile, which repeat
## their art (not listed, or art imported before the frames were laid), and
## which draw HoMM3's edge tiles rather than fades.
func frames_text() -> String:
	var varied: PackedStringArray = []
	var repeated: PackedStringArray = []
	for terrain in OVERLAP:
		if _map and _varies(terrain):
			varied.append(terrain)
		else:
			repeated.append(terrain)
	var edged := OVERLAP.filter(func(terrain: String) -> bool: return _map != null and _has_edges(terrain))
	return "frame per tile (%d%% roll decorated): %s; repeating: %s; HoMM3 edges: %s" % [
			roundi(float(_rules.get("decorated_chance", 0.0)) * 100.0), ", ".join(varied) if varied else "none",
			", ".join(repeated) if repeated else "none", ", ".join(edged) if edged else "none (fades)"]


# Steps the glowing ground and the rippling rivers by the game clock.
func _process(_delta: float) -> void:
	var step := int(GameClock.now() / float(_rules["cycle_seconds"]))
	for art in _cycling:
		art.current_frame = step % art.frames
	if not _rivers_shown:
		return
	for art: AnimatedTexture in _rippling:
		art.current_frame = int(GameClock.now() * _rippling[art]) % art.frames


# A node that paints itself with the given call, given the node.
func _add_layer(paint: Callable) -> Node2D:
	var layer := Node2D.new()
	# The node is passed ahead of anything already bound.
	layer.draw.connect(paint.bind(layer))
	add_child(layer)
	return layer


# Paints one chunk: each tile (an edge tile, or its art with fades from its
# neighbours), then the rivers over the ground, then the roads over both.
func _draw_chunk(on: CanvasItem, cells: Rect2i) -> void:
	for x in range(cells.position.x, cells.end.x):
		for y in range(cells.position.y, cells.end.y):
			var cell := Vector2i(x, y)
			var terrain := _map.terrain_of(cell)
			var area := _area(cell)
			var shape: Array = TerrainEdges.shape(_map.foreign_around(cell))
			if shape[0] != TerrainEdges.PLAIN and shape[0] != TerrainEdges.INVALID and _has_edges(terrain):
				_draw_edge_tile(on, cell, terrain, shape, area)
				continue
			on.draw_texture_rect_region(_art(terrain), area, _frame(cell, terrain, area))
			# A tile HoMM3 has no edge for (rare after WorldMap's smoothing) takes
			# fades from every neighbour; otherwise only from those without edges.
			# A plain tile has no other terrain round it, except dirt and sand,
			# which count none or only sand.
			if shape[0] != TerrainEdges.PLAIN or terrain in [TerrainEdges.DIRT, TerrainEdges.SAND] \
					or not _has_edges(terrain):
				_draw_edges(on, cell, terrain, shape[0] == TerrainEdges.INVALID)
	if _rivers_shown:
		for x in range(cells.position.x, cells.end.x):
			for y in range(cells.position.y, cells.end.y):
				_draw_river(on, Vector2i(x, y))
	if not _roads:
		return
	for x in range(cells.position.x, cells.end.x):
		for y in range(cells.position.y, cells.end.y):
			_draw_road(on, Vector2i(x, y))


# The part of the terrain's art this tile shows. Where the art holds plain then
# decorated frames (tile_frames), the tile picks one by the seed, now and then
# a decorated one, as VCMI lays HoMM3's ground; otherwise the part of the
# repeating art under the tile.
func _frame(cell: Vector2i, terrain: String, area: Rect2) -> Rect2:
	if not _varies(terrain):
		return area
	var counts: Array = _rules["tile_frames"][terrain]
	var columns := floori(_art(terrain).get_size().x / _map.tile)
	var roll := _roll(cell, terrain)
	var frame := (roll >> 10) % int(counts[0])
	if int(counts[1]) > 0 and _decorated(cell, terrain):
		frame = int(counts[0]) + (roll >> 10) % int(counts[1])
	return Rect2(Vector2(frame % columns, floori(float(frame) / columns)) * _map.tile, Vector2.ONE * _map.tile)


# A number fixed by the run's seed, the tile and the terrain.
func _roll(cell: Vector2i, terrain: String) -> int:
	return hash([_seed, cell, terrain])


# A tile rolls to be decorated at decorated_chance, but of two such tiles side
# by side (not corner to corner) only the lower roll keeps it, so decorations
# never touch along a side. Each tile decides alone, the same from any side.
func _decorated(cell: Vector2i, terrain: String) -> bool:
	var limit := int(float(_rules["decorated_chance"]) * 1024.0)
	var roll := _roll(cell, terrain)
	if (roll & 1023) >= limit:
		return false
	for side: Vector2i in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
		var other := _roll(cell + side, terrain)
		if (other & 1023) < limit and ((other & 1023) < (roll & 1023) or (other & 1023) == (roll & 1023) and other < roll):
			return false
	return true


# Whether the terrain's art holds the frames tile_frames counts; art from before
# the importer laid them that way (or a stand-in) repeats as it did.
func _varies(terrain: String) -> bool:
	if not _varied.has(terrain):
		var counts: Array = _rules.get("tile_frames", {}).get(terrain, [])
		var cells := (_art(terrain).get_size() / _map.tile).floor()
		_varied[terrain] = counts.size() >= 2 and int(counts[0]) >= 1 \
				and cells.x * cells.y >= int(counts[0]) + int(counts[1])
	return _varied[terrain]


# The tile's square in world pixels.
func _area(cell: Vector2i) -> Rect2:
	return Rect2(_map.middle_of(cell) - Vector2.ONE * _map.tile / 2.0, Vector2.ONE * _map.tile)


# HoMM3's edge tile for the shape, a variant picked by the seed, mirrored as
# the shape says: dirt's own (dirt_edge_frames), a terrain's fraying into sand
# (sand_edge_frames), into dirt (edge_frames), or into both where it meets both
# (mixed_edge_frames, by their own names). A layout without a tile there takes
# the one fraying into dirt, with the one into sand laid over it where the
# border is sand.
func _draw_edge_tile(on: CanvasItem, cell: Vector2i, terrain: String, shape: Array, area: Rect2) -> void:
	var points := _map.border_points(cell)
	if terrain == TerrainEdges.DIRT:
		_draw_edge_frame(on, cell, terrain, "dirt_edge_frames", shape, area)
	elif points.y == 0:
		_draw_edge_frame(on, cell, terrain, "edge_frames", shape, area)
	elif points.x == 0:
		_draw_edge_frame(on, cell, terrain, "sand_edge_frames", shape, area)
	else:
		var mixed := TerrainEdges.mixed(points.x, points.y)
		if _rules.get("mixed_edge_frames", {}).has(mixed[0]):
			_draw_edge_frame(on, cell, terrain, "mixed_edge_frames", mixed, area)
			return
		_draw_edge_frame(on, cell, terrain, "edge_frames", shape, area)
		_draw_edge_frame(on, cell, terrain, "sand_edge_frames", shape, area,
				TerrainEdges.sand_shares(points.x, points.y))


# One edge tile from a table in feel.json: piece is [its name there, mirrored
# left to right, mirrored top to bottom]. With shares, it is only as opaque at
# each point of TerrainEdges.AROUND as they say.
func _draw_edge_frame(on: CanvasItem, cell: Vector2i, terrain: String, table: String, piece: Array,
		area: Rect2, shares := PackedFloat32Array()) -> void:
	var listed: Array = _rules.get(table, _rules["edge_frames"])[piece[0]]
	var frame := int(listed[0]) + (hash([_seed, cell, terrain, piece[0]]) >> 4) % maxi(int(listed[1]), 1)
	var art := _art("edges/" + terrain)
	var columns := floori(art.get_size().x / _map.tile)
	var size := Vector2.ONE * _map.tile
	var from := Rect2(Vector2(frame % columns, floori(float(frame) / columns)) * _map.tile, size)
	var flip := Vector2(-1.0 if piece[1] else 1.0, -1.0 if piece[2] else 1.0)
	if shares.is_empty():
		on.draw_set_transform(area.get_center(), 0.0, flip)
		on.draw_texture_rect_region(art, Rect2(-size / 2.0, size), from)
		on.draw_set_transform(Vector2.ZERO)
		return
	var middle := 0.0
	for share in shares:
		middle += share / shares.size()
	# Eight triangles round the middle, over AROUND's points clockwise from the top.
	var ring: Array[int] = [0, 5, 1, 6, 2, 7, 3, 4]
	for i in ring.size():
		var corners := PackedVector2Array()
		var uvs := PackedVector2Array()
		var colors := PackedColorArray()
		for point: int in [-1, ring[i], ring[(i + 1) % ring.size()]]:
			var out := Vector2.ZERO if point < 0 else Vector2(TerrainEdges.AROUND[point]) * size / 2.0
			corners.append(area.get_center() + out)
			uvs.append((from.get_center() + out * flip) / art.get_size())
			colors.append(Color(1, 1, 1, middle if point < 0 else shares[point]))
		on.draw_polygon(corners, colors, uvs, art)


# Whether the terrain has HoMM3's edge tiles imported (ui/ground/edges/<terrain>).
func _has_edges(terrain: String) -> bool:
	if not _edged.has(terrain):
		var id := "ui/ground/edges/" + terrain
		_edged[terrain] = _rules.has("edge_frames") and AssetDB.has_texture(id) \
				and AssetDB.get_texture(id).get_size().x >= _map.tile * 2
	return _edged[terrain]


# What the neighbors that overlap this tile's terrain reach into it; with
# every_side false, only those without edge tiles of their own.
func _draw_edges(on: CanvasItem, cell: Vector2i, terrain: String, every_side: bool) -> void:
	var rank := OVERLAP.find(terrain)
	var middle := _map.middle_of(cell)
	var half := _map.tile / 2.0
	for side: Vector2i in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
		var other := _map.terrain_of(cell + side)
		if OVERLAP.find(other) <= rank or not every_side and _has_edges(other):
			continue
		var out := Vector2(side) * half
		var along := Vector2(-side.y, side.x) * half
		var a := middle + out - along
		var b := middle + out + along
		var inward := -Vector2(side)
		_fade(on, cell, other, [a, b, b + inward * _depth(b), a + inward * _depth(a)], [1.0, 1.0, 0.0, 0.0])
	# A terrain that only touches at a corner.
	for corner: Vector2i in [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1)]:
		var other := _map.terrain_of(cell + corner)
		if OVERLAP.find(other) <= rank or not every_side and _has_edges(other) \
				or other == _map.terrain_of(cell + Vector2i(corner.x, 0)) \
				or other == _map.terrain_of(cell + Vector2i(0, corner.y)):
			continue
		var at := middle + Vector2(corner) * half
		var depth := _depth(at)
		_fade(on, cell, other, [at, at - Vector2(corner.x * depth, 0), at - Vector2(0, corner.y * depth)],
				[1.0, 0.0, 0.0])


# A piece of a terrain over the cell, as see-through at each point as alphas
# says, cut from the frame the cell would show in that terrain.
func _fade(on: CanvasItem, cell: Vector2i, terrain: String, points: Array, alphas: Array) -> void:
	var art := _art(terrain)
	var area := _area(cell)
	var shift := _frame(cell, terrain, area).position - area.position
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	for i in points.size():
		colors.append(Color(1, 1, 1, alphas[i]))
		uvs.append((points[i] + shift) / art.get_size())
	on.draw_polygon(PackedVector2Array(points), colors, uvs, art)


# How far an edge reaches at a point; the same from both tiles that share it.
func _depth(at: Vector2) -> float:
	return _rules["fringe"] * (0.35 + 0.65 * (hash([_seed, Vector2i(at.round())]) % 1000) / 1000.0)


# HoMM3's road piece for what the road joins on this tile, mirrored as the
# piece says; a plain strip without the art.
func _draw_road(on: CanvasItem, cell: Vector2i) -> void:
	var road := _map.road_of(cell)
	if road.is_empty():
		return
	var joins := 0
	var sides: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
	for i in sides.size():
		if not _map.road_of(cell + sides[i]).is_empty():
			joins |= 1 << i
	var piece: Array = ROAD_PIECES[joins]
	var id := "ui/road/%s_%d" % [road, piece[0]]
	var middle := _map.middle_of(cell)
	if not AssetDB.has_texture(id):
		_draw_plain_road(on, middle, sides, joins)
		return
	var art := AssetDB.get_texture(id)
	on.draw_set_transform(middle, 0.0, Vector2(-1.0 if piece[1] else 1.0, -1.0 if piece[2] else 1.0))
	on.draw_texture(art, -art.get_size() / 2.0)
	on.draw_set_transform(Vector2.ZERO)


# HoMM3's piece for what the river joins, one of those alike picked by the
# seed, mirrored as the piece says. A road crossing is drawn over it later.
func _draw_river(on: CanvasItem, cell: Vector2i) -> void:
	var kind := _map.river_of(cell)
	if kind.is_empty():
		return
	var joins := _map.river_joins(cell)
	var piece: Array = RIVER_PIECES[joins]
	var frame := int(piece[0]) + (hash([_seed, cell, "river"]) >> 4) % int(piece[1])
	var art := _river_texture("%s_%d" % [kind, frame])
	var middle := _map.middle_of(cell)
	if art == null:
		_draw_plain_road(on, middle, [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT], joins,
				Color(_rules["river_color"] as String))
		return
	on.draw_set_transform(middle, 0.0, Vector2(-1.0 if piece[2] else 1.0, -1.0 if piece[3] else 1.0))
	on.draw_texture(art, -art.get_size() / 2.0)
	on.draw_set_transform(Vector2.ZERO)


# The river piece's picture, null without art. Its steps are cut from the
# sheet into pictures of their own, as an AnimatedTexture can't step through
# parts of one picture.
func _river_texture(name: String) -> Texture2D:
	if _river_art.has(name):
		return _river_art[name]
	var id := "ui/river/" + name
	var art: Texture2D = null
	if AssetDB.has_texture(id):
		var frames := AssetDB.get_frames(id)
		var steps := mini(frames.get_frame_count("idle"), AnimatedTexture.MAX_FRAMES)
		if steps <= 1:
			art = AssetDB.get_texture(id)
		else:
			var ripple := AnimatedTexture.new()
			ripple.frames = steps
			# Stepped by _process from the GameClock, not by itself.
			ripple.pause = true
			# The steps share one sheet, read back once.
			var first := frames.get_frame_texture("idle", 0) as AtlasTexture
			var sheet := first.atlas.get_image() if first != null else null
			for n in steps:
				var step := frames.get_frame_texture("idle", n)
				var shared := step is AtlasTexture and first != null and (step as AtlasTexture).atlas == first.atlas
				ripple.set_frame_texture(n, _whole(step, sheet if shared else null))
			_rippling[ripple] = frames.get_animation_speed("idle")
			art = ripple
	# Snow's river lies in the snow, so it greys as the ground does.
	if _snow_greyed and name.begins_with(ICY_RIVER) and art != null:
		if art is AnimatedTexture:
			for n in (art as AnimatedTexture).frames:
				(art as AnimatedTexture).set_frame_texture(n, _greyed((art as AnimatedTexture).get_frame_texture(n)))
		else:
			art = _greyed(art)
	_river_art[name] = art
	return art


# A frame cut from a sheet, as a picture of its own with its empty margin.
# sheet: its sheet's picture when already read back.
static func _whole(frame: Texture2D, sheet: Image = null) -> Texture2D:
	if not frame is AtlasTexture:
		return frame
	var cut := frame as AtlasTexture
	var image := Image.create_empty(int(cut.get_width()), int(cut.get_height()), false, Image.FORMAT_RGBA8)
	var part := (sheet if sheet != null else cut.atlas.get_image()).get_region(Rect2i(cut.region))
	part.convert(Image.FORMAT_RGBA8)
	image.blit_rect(part, Rect2i(Vector2i.ZERO, part.get_size()), Vector2i(cut.margin.position))
	return ImageTexture.create_from_image(image)


# A stand-in: a strip from the middle toward each joined side.
func _draw_plain_road(on: CanvasItem, middle: Vector2, sides: Array[Vector2i], joins: int,
		color := Color.TRANSPARENT) -> void:
	if color == Color.TRANSPARENT:
		color = Color(_rules["road_color"] as String)
	var width := _map.tile / 2.0
	on.draw_rect(Rect2(middle - Vector2.ONE * width / 2.0, Vector2.ONE * width), color)
	for i in sides.size():
		if joins & (1 << i):
			on.draw_line(middle, middle + Vector2(sides[i]) * _map.tile / 2.0, color, width)


# Nearer pieces, those lower on screen, are drawn over farther ones. Still
# pieces are painted together; an animated one is a sprite in its turn. With
# Settings.less_white_snow, snowy pieces (_is_snowy) are painted in layers of
# their own, greyed.
func _add_scenery(pieces: Array) -> void:
	pieces.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["rect"].end.y < b["rect"].end.y)
	var still: Array = []
	var still_snowy := false
	for piece: Dictionary in pieces:
		var snowy := _snow_greyed and _is_snowy(piece)
		var frames := _scenery_frames(piece["id"])
		if frames == null and (still.is_empty() or snowy == still_snowy):
			still.append(piece)
			still_snowy = snowy
			continue
		if not still.is_empty():
			_add_still(still, still_snowy)
			still = []
		if frames == null:
			still.append(piece)
			still_snowy = snowy
			continue
		var sprite := AnimatedSprite2D.new()
		sprite.sprite_frames = frames
		sprite.centered = false
		# Its bottom right corner is that of its tiles, as for a still piece.
		var area := _scenery_area(piece)
		sprite.position = area.end - frames.get_frame_texture("idle", 0).get_size()
		if snowy:
			sprite.material = snow_material(_rules)
		add_child(sprite)
		sprite.play("idle")
	if not still.is_empty():
		_add_still(still, still_snowy)


# A layer of still scenery pieces, greyed when they are snowy.
func _add_still(pieces: Array, snowy: bool) -> void:
	var layer := _add_layer(_draw_scenery.bind(pieces))
	if snowy:
		layer.material = snow_material(_rules)


# The piece's frames when it has more than one, else null. Looked up once per
# id: a map has thousands of pieces of a few dozen kinds.
func _scenery_frames(id: String) -> SpriteFrames:
	if not _animated.has(id):
		var frames: SpriteFrames = null
		if not id.is_empty() and AssetDB.has_texture(id):
			frames = AssetDB.get_frames(id)
			if frames.get_frame_count("idle") <= 1:
				frames = null
		_animated[id] = frames
	return _animated[id]


# The tiles a scenery piece covers, in world pixels.
func _scenery_area(piece: Dictionary) -> Rect2:
	var rect: Rect2i = piece["rect"]
	return Rect2(_map.bounds.position + Vector2(rect.position * _map.tile), Vector2(rect.size * _map.tile))


# Paints still scenery pieces, or a soft blot where a piece's art is missing.
func _draw_scenery(on: CanvasItem, pieces: Array) -> void:
	for piece: Dictionary in pieces:
		var area := _scenery_area(piece)
		var id: String = piece["id"]
		if not id.is_empty() and AssetDB.has_texture(id):
			var art := AssetDB.get_texture(id)
			# Its bottom right corner is that of its tiles, as in the game.
			on.draw_texture(art, area.end - art.get_size())
		else:
			on.draw_set_transform(area.get_center(), 0.0, area.size / 2.0)
			on.draw_circle(Vector2.ZERO, 1.0, Color(_rules["scenery_colors"].get(piece["kind"], "00000080") as String))
			on.draw_set_transform(Vector2.ZERO)


# A terrain's ground art, kept; an AnimatedTexture when it has glowing steps
# (ui/ground/<terrain>_1, _2 ...).
func _art(terrain: String) -> Texture2D:
	if _ground_art.has(terrain):
		return _ground_art[terrain]
	# "edges/<terrain>" is that terrain's edge tiles.
	var id := "ui/ground" if terrain == GRASS else "ui/ground/" + terrain
	var art := AssetDB.get_texture(id)
	if _snow_greyed and terrain in [SNOW, "edges/" + SNOW]:
		art = _greyed(art)
	var steps := 1
	while steps < AnimatedTexture.MAX_FRAMES and AssetDB.has_texture("%s_%d" % [id, steps]):
		steps += 1
	if steps > 1:
		var cycle := AnimatedTexture.new()
		cycle.frames = steps
		# Stepped by _process from the GameClock, not by itself.
		cycle.pause = true
		cycle.set_frame_texture(0, art)
		for n in range(1, steps):
			cycle.set_frame_texture(n, AssetDB.get_texture("%s_%d" % [id, n]))
		_cycling.append(cycle)
		art = cycle
	_ground_art[terrain] = art
	return art


# Snow's art greyed for Settings.less_white_snow: each pixel multiplied by
# feel.json's ground.less_white_snow as far as its brightness squared, so white
# greys most and the dirt in edge tiles hardly changes.
func _greyed(art: Texture2D) -> Texture2D:
	var image := art.get_image()
	if image == null or not _rules.has("less_white_snow"):
		return art
	if image.is_compressed():
		image.decompress()
	var tint := Color(_rules["less_white_snow"] as String)
	for y in image.get_height():
		for x in image.get_width():
			var pixel := image.get_pixel(x, y)
			var bright := (pixel.r + pixel.g + pixel.b) / 3.0
			var by := Color.WHITE.lerp(tint, bright * bright)
			image.set_pixel(x, y, Color(pixel.r * by.r, pixel.g * by.g, pixel.b * by.b, pixel.a))
	return ImageTexture.create_from_image(image)



# Reads which scenery art is snow's own.
func _read_snow_scenery() -> void:
	_snow_scenery.clear()
	var path := AssetDB.imported_root() + WorldMap.CATALOG
	if not FileAccess.file_exists(path):
		return
	for piece: Dictionary in JsonFile.load_dict(path).get(SNOW, []):
		_snow_scenery[piece["id"]] = true


# Whether a scenery piece greys with the snow: snow's own art, wherever it
# stands (a mountain at the region's edge may have its middle on dirt), or any
# other with snow under its middle.
func _is_snowy(piece: Dictionary) -> bool:
	if _snow_scenery.has(piece["id"]):
		return true
	var rect: Rect2i = piece["rect"]
	return _map.terrain_of(rect.position + rect.size / 2) == SNOW


## The material for snowy art with Settings.less_white_snow, by feel.json's
## ground (rules): scenery is darkened by less_white_scenery; a map place, by
## less_white_snow as the ground is, as the snow at its feet must match it.
static func snow_material(rules: Dictionary, place := false) -> ShaderMaterial:
	if not _snow_materials.has(place):
		var material := ShaderMaterial.new()
		material.shader = preload("res://scripts/effects/less_white_snow.gdshader")
		material.set_shader_parameter("tint",
				Color(rules.get("less_white_snow" if place else "less_white_scenery", "ffffff") as String))
		material.set_shader_parameter("power", 2.0 if place else 1.0)
		_snow_materials[place] = material
	return _snow_materials[place]
