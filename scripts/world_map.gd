# gdlint: disable=max-public-methods
class_name WorldMap
extends RefCounted
## A run's map: a square of tiles centred on the origin, made from the run's seed.
## It holds regions of terrain, roads that join them, and scenery (forests,
## mountains, lakes, craters, rocks and plants), which slows but never blocks, so
## nothing can be walled in. Settings are in balance.json under "map".
##
## Mountains surround the square. The Hero can ride a few tiles into them, very
## slowly (map.edge).
##
## Scenery is laid as HoMM3's own map maker does it: first a web of open paths
## between clearings, then everything left far from it becomes scenery, filled
## with the largest pieces that fit. Mountains ridge the borders between regions,
## with gaps where roads cross. Each region takes a few sets of pieces, so one
## looks alike throughout and unlike the next. The pieces and what tiles each
## covers come from the game (ui/scenery/catalog); without it, plain ovals.
##
## A region may hold one river (map.rivers) of its terrain's own kind, as in
## HoMM3: from one lake or mountain to another across open ground, its ends
## hidden under them. Rivers are only looked at: they slow nothing.
##
## Rolls are hashed from the seed and their number, so Rng's sequence is left
## alone.

const BALANCE_PATH := "res://data/balance.json"
const SIEGE_PATH := "res://data/siege.json"
## Read by path, not through AssetDB, so tools without autoloads can make maps.
const ASSET_DB := preload("res://scripts/autoload/asset_db.gd")
const CATALOG := "ui/scenery/catalog.json"
## In HoMM3's order of speed.
const ROADS: Array[String] = ["dirt", "gravel", "cobble"]
const NO_ROAD := -1
const FOREST := "forest"
const MOUNTAIN := "mountain"
const LAKE := "lake"
## HoMM3's river kinds, as in their art (ui/river/<kind>_<frame>).
const RIVERS: Array[String] = ["clear", "icy", "muddy", "lava"]
## Tries at a loop road, per one wanted.
const TRIES := 6
## How often smoothing may change one tile's terrain.
const MAX_CHANGES := 4
## grail_spot when the map has none.
const NO_SPOT := Vector2i(-1, -1)

## Tests set this for a smaller map, which is made much quicker; 0 for
## balance.json's map.size.
static var size_for_tests := 0

## Pixels along a tile's side.
var tile := 32
## Tiles along the map's side.
var size := 0
## In pixels.
var bounds := Rect2()
## Of {"id": art, "kind", "rect": the picture's tiles}.
var scenery: Array[Dictionary] = []
## The mountains around the map, as scenery; filled by lay_edge.
var edge_scenery: Array[Dictionary] = []
## The enemy castle's tiles (data/siege.json), empty when the map has none.
var siege := Rect2i()
## The rectangle around those tiles and the cleared grass beside them; the
## grass itself is rounded and ragged inside it (in_siege).
var siege_patch := Rect2i()
## What the castle's walls and moat do to movement; set by SiegeCastle, null
## when the map has no castle or its art is missing.
var siege_ground: SiegeGround
## Where the Grail lies buried: an open tile well inside the map (map.grail),
## never on a road, scenery or the castle's patch. Places keep off it. NO_SPOT
## when none was found.
var grail_spot := NO_SPOT
## The rivers, each {"kind": one of RIVERS, "cells": its tiles from end to end}.
var rivers: Array[Dictionary] = []

var _seed := 0
var _rolls := 0
var _rules: Dictionary = {}
var _terrains: Array[String] = []
## Indexes into _terrains of dirt and sand, -1 while the map has none.
var _dirt_kind := -1
var _sand_kind := -1
var _terrain := PackedByteArray()
## Index into _sites per tile.
var _region := PackedInt32Array()
var _road := PackedInt32Array()
## Per tile, 1 + the index into RIVERS of the river on it, 0 for none.
var _river := PackedByteArray()
## Per tile, which sides its river runs on through (north 1, east 2, south 4,
## west 8): a river beside another doesn't join it.
var _river_joins := PackedByteArray()
## Kind of scenery per tile, "" for open ground.
var _cover := PackedStringArray()
## 1 per tile whose scenery creatures turn aside from (is_rough), made from _cover
## on first use: hundreds of creatures ask each frame.
var _rough := PackedByteArray()
## Region middles, in tiles.
var _sites: Array[Vector2i] = []
## Index into _terrains per region.
var _site_kinds: Array[int] = []
## Tiles scenery keeps clear of, 1 for open.
var _open := PackedByteArray()
var _siege_rules: Dictionary = {}
var _siege_noise := FastNoiseLite.new()
## The tiles of the catapult sites, kept clear of the ragged edge.
var _catapult_tiles: Array[Vector2i] = []


## start_terrain is the region the Hero begins in; "" for the first listed.
func generate(run_seed: int, start_terrain: String) -> void:
	var rules: Variant = JsonFile.load_field(BALANCE_PATH, "map")
	if not rules is Dictionary:
		return
	_rules = rules
	_seed = run_seed
	_rolls = 0
	tile = int(_rules["tile"])
	size = size_for_tests if size_for_tests > 0 else int(_rules["size"])
	bounds = Rect2(Vector2.ONE * (-size / 2 * tile), Vector2.ONE * size * tile)
	scenery = []
	edge_scenery = []
	siege_ground = null
	_lay_regions(start_terrain)
	_lay_siege()
	_smooth_terrain()
	_lay_roads()
	_cover.resize(size * size)
	_cover.fill("")
	_rough.clear()
	_lay_scenery()
	_lay_rivers()
	_lay_grail()


## The tile under a point, counted from the map's top left.
func cell_at(pos: Vector2) -> Vector2i:
	return Vector2i(((pos - bounds.position) / tile).floor())


## Whether a tile is on the map (not in the mountains round it).
func has_cell(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < size and cell.y < size


## The point at a tile's middle.
func middle_of(cell: Vector2i) -> Vector2:
	return bounds.position + (Vector2(cell) + Vector2.ONE * 0.5) * tile


## Cells off the map take the nearest edge's terrain.
func terrain_of(cell: Vector2i) -> String:
	var inside := cell.clamp(Vector2i.ZERO, Vector2i.ONE * (size - 1))
	return _terrains[_terrain[inside.y * size + inside.x]]


## Which of the cell's eight neighbours have another terrain, as TerrainEdges'
## bits; for dirt only those of sand, and none for sand, which has no edges.
func foreign_around(cell: Vector2i) -> int:
	var own := _kind_of(cell)
	if own == _sand_kind:
		return 0
	var inside := cell.x > 0 and cell.y > 0 and cell.x < size - 1 and cell.y < size - 1
	var at := cell.y * size + cell.x
	var t := _terrain
	if own == _dirt_kind:
		if _sand_kind < 0:
			return 0
		var sand := _sand_kind
		if inside:
			return int(t[at - size] == sand) | int(t[at + 1] == sand) << 1 | int(t[at + size] == sand) << 2 \
					| int(t[at - 1] == sand) << 3 | int(t[at - size - 1] == sand) << 4 \
					| int(t[at - size + 1] == sand) << 5 | int(t[at + size + 1] == sand) << 6 \
					| int(t[at + size - 1] == sand) << 7
		var sandy := 0
		for i in TerrainEdges.AROUND.size():
			if _kind_of(cell + TerrainEdges.AROUND[i]) == sand:
				sandy |= 1 << i
		return sandy
	var bits := 0
	if inside:
		# Well inside: straight from the array, in TerrainEdges.AROUND's order.
		return int(t[at - size] != own) | int(t[at + 1] != own) << 1 | int(t[at + size] != own) << 2 \
				| int(t[at - 1] != own) << 3 | int(t[at - size - 1] != own) << 4 | int(t[at - size + 1] != own) << 5 \
				| int(t[at + size + 1] != own) << 6 | int(t[at + size - 1] != own) << 7
	for i in TerrainEdges.AROUND.size():
		if _kind_of(cell + TerrainEdges.AROUND[i]) != own:
			bits |= 1 << i
	return bits


## Whether the cell's edge tile frays into sand rather than dirt: dirt's always
## does; another terrain's where every foreign neighbour is sand.
func edges_on_sand(cell: Vector2i) -> bool:
	var own := _kind_of(cell)
	if own == _dirt_kind:
		return true
	for side in TerrainEdges.AROUND:
		var kind := _kind_of(cell + side)
		if kind != own and kind != _sand_kind:
			return false
	return true


# The index of a terrain in _terrains, added if the map has none yet.
func _kind_for(terrain: String) -> int:
	if not terrain in _terrains:
		_terrains.append(terrain)
		_index_terrains()
	return _terrains.find(terrain)


# Notes where dirt and sand are in _terrains, for the edge tests.
func _index_terrains() -> void:
	_dirt_kind = _terrains.find(TerrainEdges.DIRT)
	_sand_kind = _terrains.find(TerrainEdges.SAND)


# The terrain index of a tile; off the map, the nearest edge tile's.
func _kind_of(cell: Vector2i) -> int:
	var inside := cell.clamp(Vector2i.ZERO, Vector2i.ONE * (size - 1))
	return _terrain[inside.y * size + inside.x]


## "dirt", "gravel", "cobble", or "" where there is no road.
func road_of(cell: Vector2i) -> String:
	if not has_cell(cell):
		return ""
	var kind := _road[cell.y * size + cell.x]
	return ROADS[kind] if kind != NO_ROAD else ""


## Whether a road runs on a tile within reach tiles of pos (a square round it).
func near_road(pos: Vector2, reach: int) -> bool:
	var middle := cell_at(pos)
	for y in range(-reach, reach + 1):
		for x in range(-reach, reach + 1):
			if not road_of(middle + Vector2i(x, y)).is_empty():
				return true
	return false


## One of RIVERS, or "" where no river runs.
func river_of(cell: Vector2i) -> String:
	if not has_cell(cell) or _river.is_empty():
		return ""
	var kind := _river[cell.y * size + cell.x]
	return RIVERS[kind - 1] if kind > 0 else ""


## Which sides the tile's river runs on through, as north 1, east 2, south 4,
## west 8; 0 where none does.
func river_joins(cell: Vector2i) -> int:
	return _river_joins[cell.y * size + cell.x] if has_cell(cell) and not _river_joins.is_empty() else 0


## "forest", "mountain" or "".
func cover_of(cell: Vector2i) -> String:
	return _cover[cell.y * size + cell.x] if has_cell(cell) else ""


## What movement speed on the ground at a point is multiplied by. Every terrain
## rides alike; roads are faster and scenery slower. scenery_cut (the Hero's
## Pathfinding) takes that share off scenery's slowing; road_mult (Ultimate
## Pathfinding's road_bonus_mult) multiplies what a road adds.
func speed_factor(pos: Vector2, scenery_cut := 0.0, road_mult := 1.0) -> float:
	var cell := cell_at(pos)
	if not has_cell(cell):
		return _rules["edge"]["speed"]
	var road := road_of(cell)
	if not road.is_empty():
		return 1.0 + (float(_rules["roads"]["speed"][road]) - 1.0) * road_mult
	var cover := cover_of(cell)
	if cover.is_empty():
		return 1.0
	return 1.0 - (1.0 - float(_rules["scenery"]["speed"][cover])) * (1.0 - clampf(scenery_cut, 0.0, 1.0))


## What a road at a point multiplies speed by, with road_mult times its bonus; 1 off roads.
func road_factor(pos: Vector2, road_mult := 1.0) -> float:
	var road := road_of(cell_at(pos))
	return 1.0 if road.is_empty() else 1.0 + (float(_rules["roads"]["speed"][road]) - 1.0) * road_mult


## The share of scenery's slowing enemy creatures feel.
func enemy_slowing() -> float:
	return float(_rules["scenery"]["enemy_slowing"])


## Scenery creatures on foot turn aside from: mountains and lakes.
func is_rough(pos: Vector2) -> bool:
	if _rough.size() != _cover.size():
		_rough.resize(_cover.size())
		var steer: Array = _rules["scenery"]["steer_around"]
		for i in _cover.size():
			_rough[i] = 1 if _cover[i] in steer else 0
	var cell := cell_at(pos)
	return has_cell(cell) and _rough[cell.y * size + cell.x] == 1


## Whether this map has an enemy castle.
func has_siege() -> bool:
	return siege.has_area()


## Where a point on HoMM3's siege battlefield lies on the map.
func siege_point(battlefield: Vector2) -> Vector2:
	var frame: Array = _siege_rules["frame"]
	return bounds.position + Vector2(siege.position * tile) \
			+ (battlefield - Vector2(frame[0], frame[1])) * float(_siege_rules["scale"])


## Inside the castle's cleared grass: its tiles, and a rounded patch around
## them with a ragged edge.
func in_siege(cell: Vector2i) -> bool:
	if not siege_patch.has_point(cell):
		return false
	if siege.grow(1).has_point(cell):
		return true
	var clear := float(_siege_rules.get("catapult", {}).get("clear", 0))
	for site in _catapult_tiles:
		if Vector2(cell - site).length() <= clear:
			return true
	var half := Vector2(siege_patch.size) / 2.0
	var from_middle := ((Vector2(cell) + Vector2.ONE * 0.5 - Vector2(siege_patch.position)) - half) / half
	var round_power: float = _siege_rules["round"]
	var reach := pow(absf(from_middle.x), round_power) + pow(absf(from_middle.y), round_power)
	var ragged: float = _siege_rules["ragged"]
	return reach <= 1.0 - ragged * (0.5 + 0.5 * _siege_noise.get_noise_2d(cell.x, cell.y))


## The nearest point at least margin inside the map.
func clamp_inside(pos: Vector2, margin: float) -> Vector2:
	var inner := bounds.grow(-margin)
	return pos.clamp(inner.position, inner.end)


## The nearest point the Hero may stand on: the map and the first tiles of the
## mountains around it.
func clamp_to_edge(pos: Vector2) -> Vector2:
	var outer := bounds.grow(float(_rules["edge"]["depth"]) * tile)
	return pos.clamp(outer.position, outer.end)


## Covers the tiles within reach tiles outside the map with mountains, which may
## overlap one another but never lie on the map itself. Only for looks, so a map
## that is never drawn skips it.
func lay_edge(reach: int) -> void:
	edge_scenery = []
	var path := ASSET_DB.imported_root() + CATALOG
	var catalog := JsonFile.load_dict(path) if FileAccess.file_exists(path) else {}
	var plain := _plain_pieces(_rules["scenery"])
	var mountains: Dictionary = {}
	var covered: Dictionary = {}
	for y in range(-reach, size + reach):
		for x in range(-reach, size + reach):
			var at := Vector2i(x, y)
			if has_cell(at) or covered.has(at):
				continue
			var terrain := terrain_of(at)
			if not mountains.has(terrain):
				mountains[terrain] = _mountains(catalog.get(terrain, []), plain)
			_lay_edge_piece(mountains[terrain], at, covered)


# The mountain pieces of a list, largest first, or the plain ones when it has none.
func _mountains(listed: Array, plain: Array) -> Array[Dictionary]:
	var pieces: Array[Dictionary] = []
	for source: Array in [listed, plain]:
		for piece: Dictionary in source:
			if piece["kind"] == MOUNTAIN:
				pieces.append(_prepared(piece))
		if not pieces.is_empty():
			break
	pieces.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["cells"].size() > b["cells"].size())
	return pieces


# One of the larger pieces that can cover the tile from outside the map, else
# any piece that can.
func _lay_edge_piece(pieces: Array[Dictionary], at: Vector2i, covered: Dictionary) -> void:
	var count := pieces.size()
	var large := maxi(count / 2, 1)
	var first := posmod(hash([_seed, "edge", at]), large)
	for i in count:
		var piece := pieces[(first + i) % large if i < large else i]
		for anchor: Vector2i in piece["cells"]:
			var corner := at - anchor
			if piece["cells"].any(func(cell: Vector2i) -> bool: return has_cell(corner + cell)):
				continue
			for cell: Vector2i in piece["cells"]:
				covered[corner + cell] = true
			edge_scenery.append({"id": piece["id"], "kind": MOUNTAIN, "rect": Rect2i(corner, piece["size"])})
			return


## The nearest point to pos with no scenery on its tile or the tiles around,
## so a thing laid there isn't drawn over or under scenery, and no road under
## it (beside a road is fine), nor a river: pos itself where it is clear, else the middle of
## the nearest clear tile within reach tiles. Where none is, the nearest tile
## with no scenery on it alone; else pos.
func open_spot(pos: Vector2, reach := 12) -> Vector2:
	var start := cell_at(pos)
	if _clear_around(start):
		return pos
	var bare := Vector2i(-1, -1)
	for ring in range(1, reach + 1):
		var best := Vector2i(-1, -1)
		for y in range(-ring, ring + 1):
			for x in range(-ring, ring + 1):
				if maxi(absi(x), absi(y)) != ring:
					continue
				var cell := start + Vector2i(x, y)
				if not has_cell(cell):
					continue
				if bare.x < 0 and cover_of(cell).is_empty():
					bare = cell
				if _clear_around(cell) and (best.x < 0
						or middle_of(cell).distance_squared_to(pos) < middle_of(best).distance_squared_to(pos)):
					best = cell
		if best.x >= 0:
			return middle_of(best)
	return middle_of(bare) if bare.x >= 0 else pos


# The tile and the eight around it are on the map with no scenery, and the
# tile itself is no road or river.
func _clear_around(cell: Vector2i) -> bool:
	if not road_of(cell).is_empty() or not river_of(cell).is_empty():
		return false
	for y in range(-1, 2):
		for x in range(-1, 2):
			var at := cell + Vector2i(x, y)
			if not has_cell(at) or not cover_of(at).is_empty():
				return false
	return true


## A point off the map is moved to the other side of around, as far away.
func mirror_inside(pos: Vector2, around: Vector2) -> Vector2:
	var result := pos
	for axis in 2:
		if result[axis] < bounds.position[axis] + tile or result[axis] > bounds.end[axis] - tile:
			result[axis] = around[axis] * 2.0 - result[axis]
	return result


# Each region is the tiles nearest its middle, with the borders bent by noise.
func _lay_regions(start_terrain: String) -> void:
	var listed: Array = _rules["terrains"]
	_terrains.assign(listed)
	if not start_terrain.is_empty() and not start_terrain in _terrains:
		_terrains.append(start_terrain)
	_index_terrains()
	var per_side := int(_rules["regions"])
	var span := size / float(per_side)
	_sites = [Vector2i.ONE * (size / 2)]
	_site_kinds = [maxi(_terrains.find(start_terrain), 0)]
	for y in per_side:
		for x in per_side:
			var site := Vector2i((Vector2(x, y) + Vector2(_roll(), _roll()) * 0.6 + Vector2.ONE * 0.2) * span)
			# The start has its region already.
			if Vector2(site - _sites[0]).length() < span * 0.7:
				continue
			_sites.append(site)
			_site_kinds.append(int(_roll() * listed.size()))

	var noise := FastNoiseLite.new()
	noise.seed = _seed
	noise.frequency = _rules["border_frequency"]
	var bend: float = _rules["border_bend"]
	_terrain.resize(size * size)
	_region.resize(size * size)
	for y in size:
		for x in size:
			var at := Vector2(x, y) + Vector2(noise.get_noise_2d(x, y), noise.get_noise_2d(x + size, y)) * bend
			var nearest := 0
			var best := INF
			for i in _sites.size():
				var distance := at.distance_squared_to(Vector2(_sites[i]))
				if distance < best:
					best = distance
					nearest = i
			_terrain[y * size + x] = _site_kinds[nearest]
			_region[y * size + x] = nearest


# HoMM3 has no edge tile for a strip one tile wide or a notch beside an edge, so
# such a tile takes the terrain most of its neighbours have (sides first on a
# tie), and its neighbours are looked at again, until none is left. The
# castle's patch keeps its tiles: where one of them has no edge tile, its
# neighbours take the patch's terrain instead, as VCMI fills round a tile it
# paints.
func _smooth_terrain() -> void:
	var queue: Array[Vector2i] = []
	var queued := PackedByteArray()
	queued.resize(size * size)
	queued.fill(1)
	for y in size:
		for x in size:
			queue.append(Vector2i(x, y))
	# Each tile changes a few times at most, so tiles can't hand a strip back
	# and forth for ever.
	var changes := PackedByteArray()
	changes.resize(size * size)
	# One that still has no edge tile then becomes dirt, or sand, which needs
	# none, where dirt has no edge tile either.
	var dirt := _kind_for(TerrainEdges.DIRT)
	var head := 0
	while head < queue.size():
		var cell := queue[head]
		head += 1
		queued[cell.y * size + cell.x] = 0
		if TerrainEdges.shape(foreign_around(cell))[0] != TerrainEdges.INVALID:
			continue
		var changed: Array[Vector2i] = []
		var own := _kind_of(cell)
		if in_siege(cell):
			for side in TerrainEdges.AROUND:
				var next := cell + side
				if has_cell(next) and _kind_of(next) != own and not in_siege(next) \
						and changes[next.y * size + next.x] < MAX_CHANGES:
					changes[next.y * size + next.x] += 1
					_terrain[next.y * size + next.x] = own
					changed.append(next)
		elif changes[cell.y * size + cell.x] >= MAX_CHANGES:
			_terrain[cell.y * size + cell.x] = dirt
			if TerrainEdges.shape(foreign_around(cell))[0] == TerrainEdges.INVALID:
				_terrain[cell.y * size + cell.x] = _kind_for(TerrainEdges.SAND)
			changed.append(cell)
		else:
			changes[cell.y * size + cell.x] += 1
			var counts: Dictionary[int, int] = {}
			for side in TerrainEdges.AROUND:
				var kind := _kind_of(cell + side)
				if kind != own:
					counts[kind] = counts.get(kind, 0) + 1
			# The commonest neighbour that leaves the tile drawable, else the
			# commonest; on a tie the one met first (sides come first).
			var best := -1
			var best_drawable := -1
			for kind: int in counts:
				if best < 0 or counts[kind] > counts[best]:
					best = kind
				_terrain[cell.y * size + cell.x] = kind
				if TerrainEdges.shape(foreign_around(cell))[0] != TerrainEdges.INVALID \
						and (best_drawable < 0 or counts[kind] > counts[best_drawable]):
					best_drawable = kind
			_terrain[cell.y * size + cell.x] = best_drawable if best_drawable >= 0 else best
			changed.append(cell)
		for at in changed:
			for side: Vector2i in [Vector2i.ZERO] + TerrainEdges.AROUND:
				var next: Vector2i = at + side
				if has_cell(next) and not queued[next.y * size + next.x]:
					queued[next.y * size + next.x] = 1
					queue.append(next)
		# Compacts now and then, so the queue doesn't grow without end.
		if head > 4096:
			queue = queue.slice(head)
			head = 0


# The castle's spot: far from the start, away from region middles so roads can
# go round it, with its patch of grass. Rolls have their own key, so the rest of
# the map is as it would be without it.
func _lay_siege() -> void:
	siege = Rect2i()
	siege_patch = Rect2i()
	_catapult_tiles = []
	_siege_rules = SiegeRules.read()
	if _siege_rules.is_empty():
		return
	_siege_noise.seed = _seed + 4
	_siege_noise.frequency = _siege_rules["ragged_frequency"]
	var rules := _siege_rules
	var frame: Array = rules["frame"]
	var scale: float = rules["scale"]
	var cells := Vector2i((Vector2(frame[2], frame[3]) * scale / tile).ceil())
	var margin: Array = rules["margin"]
	var distance: Array = rules["distance"]
	var map_rect := Rect2i(Vector2i.ZERO, Vector2i.ONE * size)
	for attempt in int(rules["tries"]):
		var angle := _siege_roll(attempt, "angle") * TAU
		var far := lerpf(distance[0], distance[1], _siege_roll(attempt, "far")) * size / 2.0
		var corner := _sites[0] + Vector2i((Vector2.from_angle(angle) * far).round()) - cells / 2
		var patch := Rect2i(corner - Vector2i(margin[0], margin[1]),
				cells + Vector2i(margin[0] + margin[2], margin[1] + margin[3]))
		if not map_rect.grow(-2).encloses(patch):
			continue
		var crowded := patch.grow(int(rules["site_clear"]))
		if _sites.any(func(site: Vector2i) -> bool: return crowded.has_point(site)):
			continue
		siege = Rect2i(corner, cells)
		siege_patch = patch
		break
	if not has_siege():
		return
	for site in catapult_sites():
		_catapult_tiles.append(cell_at(site))
	# Grass, or the town's own ground (patch_terrain), such as a Tower's snow.
	var ground := String(rules.get("patch_terrain", "grass"))
	var kind := _kind_for(ground)
	for y in range(siege_patch.position.y, siege_patch.end.y):
		for x in range(siege_patch.position.x, siege_patch.end.x):
			if in_siege(Vector2i(x, y)):
				_terrain[y * size + x] = kind


## Where catapults can stand, on the map: the west side's sites, then their
## mirror images on the east side.
func catapult_sites() -> Array[Vector2]:
	var sites: Array[Vector2] = []
	if not has_siege() or not _siege_rules.has("catapult"):
		return sites
	var listed: Array = _siege_rules["catapult"]["sites"]
	var mirror_x: float = _siege_rules["mirror_x"]
	for mirrored: bool in [false, true]:
		for point: Array in listed:
			var x: float = mirror_x * 2.0 - point[0] if mirrored else point[0]
			sites.append(siege_point(Vector2(x, point[1])))
	return sites


## The tile in front of each gate.
func siege_gates() -> Array[Vector2i]:
	var gates: Array[Vector2i] = []
	for point: Array in _siege_rules.get("gates", []):
		gates.append(cell_at(siege_point(Vector2(point[0], point[1]))))
	return gates


# A road from a gate, straight out of the patch on its side, then to the nearest road.
func _lay_siege_road(grid: AStarGrid2D, gate: Vector2i) -> void:
	var west := gate.x < siege.get_center().x
	for x: int in (range(siege_patch.position.x, gate.x + 1) if west else range(gate.x, siege_patch.end.x)):
		grid.set_point_solid(Vector2i(x, gate.y), false)
	var nearest := Vector2i(-1, -1)
	var best := INF
	for y in size:
		for x in size:
			var distance := Vector2(Vector2i(x, y) - gate).length_squared()
			if _road[y * size + x] != NO_ROAD and not in_siege(Vector2i(x, y)) and distance < best:
				best = distance
				nearest = Vector2i(x, y)
	if nearest.x < 0:
		return
	_pave(grid, gate, nearest, maxi(ROADS.find(_siege_rules["road"]), 0))


# From 0 up to, but not reaching, 1.
func _siege_roll(attempt: int, key: String) -> float:
	return posmod(hash([_seed, "siege", attempt, key]), 1000000) / 1000000.0


# Every region middle is joined to the start's network, plus a few loops. Paths
# wander over uneven costs and follow a road already there rather than run beside.
func _lay_roads() -> void:
	_road.resize(size * size)
	_road.fill(NO_ROAD)
	var rules: Dictionary = _rules["roads"]
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(Vector2i.ZERO, Vector2i.ONE * size)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	grid.update()
	var noise := FastNoiseLite.new()
	noise.seed = _seed + 1
	noise.frequency = rules["wander_frequency"]
	for y in size:
		for x in size:
			grid.set_point_weight_scale(Vector2i(x, y), 1.0 + (noise.get_noise_2d(x, y) + 1.0) * rules["wander"])
	if has_siege():
		for y in range(siege_patch.position.y, siege_patch.end.y):
			for x in range(siege_patch.position.x, siege_patch.end.x):
				grid.set_point_solid(Vector2i(x, y), in_siege(Vector2i(x, y)))

	var joined: Array[int] = [0]
	var linked: Dictionary = {}
	while joined.size() < _sites.size():
		var from := -1
		var to := -1
		var best := INF
		for a in joined:
			for b in _sites.size():
				var distance := Vector2(_sites[a]).distance_squared_to(Vector2(_sites[b]))
				if not b in joined and distance < best:
					best = distance
					from = a
					to = b
		joined.append(to)
		linked[Vector2i(mini(from, to), maxi(from, to))] = true
		# The roads out of the start are paved.
		var kind := ROADS.size() - 1 if from == 0 else int(_roll() * (ROADS.size() - 1))
		_pave(grid, _sites[from], _sites[to], kind)

	var loops := int(rules["loops"])
	for attempt in loops * TRIES:
		if loops <= 0:
			break
		var a := int(_roll() * _sites.size())
		var b := -1
		var best := INF
		for other in _sites.size():
			var distance := Vector2(_sites[a]).distance_squared_to(Vector2(_sites[other]))
			if other != a and not linked.has(Vector2i(mini(a, other), maxi(a, other))) and distance < best:
				best = distance
				b = other
		if b < 0:
			continue
		linked[Vector2i(mini(a, b), maxi(a, b))] = true
		_pave(grid, _sites[a], _sites[b], 0)
		loops -= 1
	if has_siege():
		for gate in siege_gates():
			_lay_siege_road(grid, gate)


# Lays a road of the kind along the cheapest path, keeping roads already there,
# and makes the road cheap to follow so later roads join it instead of running
# beside it.
func _pave(grid: AStarGrid2D, from: Vector2i, to: Vector2i, kind: int) -> void:
	for cell: Vector2i in grid.get_id_path(from, to):
		var at := cell.y * size + cell.x
		if _road[at] == NO_ROAD:
			_road[at] = kind
			grid.set_point_weight_scale(cell, 0.5)


# Where scenery lies: far from the web of open paths, and along region borders
# away from roads; mountains, lakes or forest by broad patches of noise.
func _lay_scenery() -> void:
	var rules: Dictionary = _rules["scenery"]
	var from_open := _distances(_open_paths(rules))
	var roads := PackedByteArray()
	roads.resize(size * size)
	for at in size * size:
		roads[at] = 1 if _road[at] != NO_ROAD else 0
	var from_road := _distances(roads)
	var noise := FastNoiseLite.new()
	noise.seed = _seed + 2
	noise.frequency = rules["noise_frequency"]
	var clear: float = _rules["start_clear"]
	var ridge := int(rules["ridge"])
	var wanted := PackedStringArray()
	wanted.resize(size * size)
	for y in size:
		for x in size:
			var at := y * size + x
			var cell := Vector2i(x, y)
			if _road[at] != NO_ROAD or Vector2(cell - _sites[0]).length() < clear or in_siege(cell):
				continue
			var edge: float = rules["open_width"] + noise.get_noise_2d(x * 4.0, y * 4.0) * rules["edge_bend"]
			if from_road[at] > rules["road_gap"] and _near_border(cell, ridge):
				wanted[at] = MOUNTAIN
			elif from_open[at] > edge:
				if noise.get_noise_2d(x, y) > rules["mountain_above"]:
					wanted[at] = MOUNTAIN
				elif noise.get_noise_2d(x + size * 2, y) > rules["lake_above"]:
					wanted[at] = LAKE
				else:
					wanted[at] = FOREST
	_fill(wanted, _biomes(rules), rules)


# Clearings about spacing apart, from the start outwards, each joined by a
# winding path to the nearest open tile. Roads and the start are open already.
func _open_paths(rules: Dictionary) -> PackedByteArray:
	_open.resize(size * size)
	for at in size * size:
		_open[at] = 1 if _road[at] != NO_ROAD else 0
	_open_around(_sites[0], _rules["start_clear"])
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(Vector2i.ZERO, Vector2i.ONE * size)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ALWAYS
	grid.update()
	var noise := FastNoiseLite.new()
	noise.seed = _seed + 3
	noise.frequency = rules["wander_frequency"]
	for y in size:
		for x in size:
			grid.set_point_weight_scale(Vector2i(x, y), 1.0 + (noise.get_noise_2d(x, y) + 1.0) * rules["wander"])

	var spacing: float = rules["spacing"]
	var points: Array[Vector2i] = []
	var inside := Rect2i(Vector2i.ONE * 2, Vector2i.ONE * (size - 4))
	for y in int(size / spacing):
		for x in int(size / spacing):
			var point := Vector2i((Vector2(x, y) + Vector2(_roll(), _roll()) * 0.6 + Vector2.ONE * 0.2) * spacing)
			if inside.has_point(point):
				points.append(point)
	var start := _sites[0]
	points.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return (a - start).length_squared() < (b - start).length_squared())
	var clearing: Array = rules["clearing"]
	for point in points:
		var near := _nearest_open(point, int(spacing * 2.0))
		for cell: Vector2i in grid.get_id_path(point, near):
			_open[cell.y * size + cell.x] = 1
		_open_around(point, clearing[0] + _roll() * (clearing[1] - clearing[0]))
	return _open


# Marks every tile within radius of middle as open ground.
func _open_around(middle: Vector2i, radius: float) -> void:
	var reach := ceili(radius)
	for y in range(-reach, reach + 1):
		for x in range(-reach, reach + 1):
			var cell := middle + Vector2i(x, y)
			if has_cell(cell) and Vector2(x, y).length() <= radius:
				_open[cell.y * size + cell.x] = 1


# The nearest open tile within reach, or the start's middle if none is.
func _nearest_open(from: Vector2i, reach: int) -> Vector2i:
	var best := _sites[0]
	var best_distance := INF
	for y in range(maxi(from.y - reach, 0), mini(from.y + reach + 1, size)):
		for x in range(maxi(from.x - reach, 0), mini(from.x + reach + 1, size)):
			var distance := Vector2(x - from.x, y - from.y).length_squared()
			if _open[y * size + x] == 1 and distance < best_distance:
				best_distance = distance
				best = Vector2i(x, y)
	return best


# How far each tile is from the nearest marked one, in tiles, near enough:
# a pass down and a pass back up, each taking the best of the neighbours done.
func _distances(marked: PackedByteArray) -> PackedFloat32Array:
	var far := PackedFloat32Array()
	far.resize(size * size)
	for at in size * size:
		far[at] = 0.0 if marked[at] == 1 else 1e9
	var steps: Array = [[Vector2i(-1, 0), 1.0], [Vector2i(0, -1), 1.0], [Vector2i(-1, -1), sqrt(2.0)], [Vector2i(1, -1), sqrt(2.0)]]
	for backwards: bool in [false, true]:
		for row in size:
			var y := size - 1 - row if backwards else row
			for column in size:
				var x := size - 1 - column if backwards else column
				var at := y * size + x
				for step: Array in steps:
					var offset: Vector2i = step[0]
					var from := Vector2i(x, y) + (-offset if backwards else offset)
					if has_cell(from):
						far[at] = minf(far[at], far[from.y * size + from.x] + step[1])
	return far


# Whether another region lies within reach tiles.
func _near_border(cell: Vector2i, reach: int) -> bool:
	var own := _region[cell.y * size + cell.x]
	for y in range(-reach, reach + 1):
		for x in range(-reach, reach + 1):
			var other := cell + Vector2i(x, y)
			if has_cell(other) and _region[other.y * size + other.x] != own:
				return true
	return false


# Per region, the sets of pieces it takes, as {kind: [piece, largest first]}.
# A piece is {"id", "size", "cells": the tiles it covers, top row first}.
func _biomes(rules: Dictionary) -> Array[Dictionary]:
	var path := ASSET_DB.imported_root() + CATALOG
	var catalog := JsonFile.load_dict(path) if FileAccess.file_exists(path) else {}
	var counts: Dictionary = rules["sets"]
	var biomes: Array[Dictionary] = []
	for region in _sites.size():
		var listed: Array = catalog.get(_terrains[_site_kinds[region]], [])
		if listed.is_empty():
			listed = _plain_pieces(rules)
		var sets: Dictionary = {}
		for piece: Dictionary in listed:
			var of_kind: Dictionary = sets.get_or_add(piece["kind"], {})
			of_kind.get_or_add(piece["set"], []).append(piece)
		var biome: Dictionary = {}
		for kind: String in sets:
			var names: Array = sets[kind].keys()
			names.sort()
			var pieces: Array[Dictionary] = []
			for pick in mini(int(counts.get(kind, 1)), names.size()):
				for piece: Dictionary in sets[kind][names.pop_at(int(_roll() * names.size()))]:
					pieces.append(_prepared(piece))
			pieces.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["cells"].size() > b["cells"].size())
			biome[kind] = pieces
		biomes.append(biome)
	return biomes


# A catalog piece made ready for laying: its covered tiles sorted top row first.
func _prepared(piece: Dictionary) -> Dictionary:
	var cells: Array[Vector2i] = []
	for cell: Array in piece["blocked"]:
		cells.append(Vector2i(int(cell[0]), int(cell[1])))
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or a.y == b.y and a.x < b.x)
	return {"id": piece["id"], "size": Vector2i(int(piece["size"][0]), int(piece["size"][1])), "cells": cells}


# Without the game's catalog: ovals filling rectangles, drawn plainly.
func _plain_pieces(rules: Dictionary) -> Array:
	var pieces: Array = []
	var plain: Dictionary = rules["plain_pieces"]
	for kind: String in plain:
		for shape: Array in plain[kind]:
			var half := Vector2(shape[0], shape[1]) / 2.0
			var blocked: Array = []
			for y in int(shape[1]):
				for x in int(shape[0]):
					if ((Vector2(x, y) + Vector2.ONE * 0.5 - half) / half).length_squared() <= 1.0:
						blocked.append([x, y])
			pieces.append({"id": "", "kind": kind, "set": "plain", "size": shape, "blocked": blocked})
	return pieces


# In reading order, each tile still wanted takes the largest piece of the kind
# wanted there, or of a stand-in kind, whose tiles are all wanted for the same in
# the same region (mountains may cross, or ridges would break up); it lies with its
# first tile there. A tile nothing fits is left open.
func _fill(wanted: PackedStringArray, biomes: Array[Dictionary], rules: Dictionary) -> void:
	var stand_ins: Dictionary = rules["stand_ins"]
	var recent: Array[String] = []
	var remembered := int(rules["recent"])
	for y in size:
		for x in size:
			var at := y * size + x
			var kind := wanted[at]
			if kind.is_empty():
				continue
			var biome := biomes[_region[at]]
			var options: Array = [kind]
			options.append_array(stand_ins.get(kind, []))
			for option: String in options:
				var piece := _pick(biome.get(option, []), Vector2i(x, y), wanted, recent)
				if piece.is_empty():
					continue
				var corner: Vector2i = Vector2i(x, y) - piece["cells"][0]
				for cell: Vector2i in piece["cells"]:
					var on := (corner.y + cell.y) * size + corner.x + cell.x
					wanted[on] = ""
					_cover[on] = option
					_rough.clear()
				scenery.append({"id": piece["id"], "kind": option, "rect": Rect2i(corner, piece["size"])})
				recent.append(piece["id"])
				if recent.size() > remembered:
					recent.pop_front()
				break
			wanted[at] = ""


# One of the largest pieces that fit, passing over those used lately while others do.
func _pick(pieces: Array, at: Vector2i, wanted: PackedStringArray, recent: Array[String]) -> Dictionary:
	for allow_recent: bool in [false, true]:
		var fitting: Array[Dictionary] = []
		for piece: Dictionary in pieces:
			if not fitting.is_empty() and piece["cells"].size() < fitting[0]["cells"].size():
				break
			if (allow_recent or not piece["id"] in recent) and _fits(piece, at - piece["cells"][0], wanted, at):
				fitting.append(piece)
		if not fitting.is_empty():
			return fitting[int(_roll() * fitting.size())]
	return {}


# Whether every tile of the piece, laid from corner, is on the map, still wanted
# for the same kind, and (except for mountains) in the same region.
func _fits(piece: Dictionary, corner: Vector2i, wanted: PackedStringArray, at: Vector2i) -> bool:
	var kind := wanted[at.y * size + at.x]
	var region := _region[at.y * size + at.x]
	for cell: Vector2i in piece["cells"]:
		var on := corner + cell
		if not has_cell(on) or wanted[on.y * size + on.x] != kind \
				or kind != MOUNTAIN and _region[on.y * size + on.x] != region:
			return false
	return true


# Per region, by its own rolls, maybe one river of its terrain's kind: between
# two tiles under a lake or mountain, at least min_length apart, through the
# region's open ground of its own terrain, as HoMM3 lays rivers: never on a
# road or where another terrain meets it (its edge tiles have no river). It
# wanders, keeps a tile from roads where it can, and never touches itself (a
# cheapest path can't).
func _lay_rivers() -> void:
	rivers = []
	_river.resize(size * size)
	_river.fill(0)
	_river_joins.resize(size * size)
	_river_joins.fill(0)
	var rules: Dictionary = _rules.get("rivers", {})
	if rules.is_empty():
		return
	var noise := FastNoiseLite.new()
	noise.seed = _seed + 4
	noise.frequency = rules["wander_frequency"]
	var ends_by_region: Array[Array] = []
	ends_by_region.resize(_sites.size())
	var boxes: Array[Rect2i] = []
	boxes.resize(_sites.size())
	var covers: Array = rules["end_covers"]
	for y in size:
		for x in size:
			var cell := Vector2i(x, y)
			var region := _region[y * size + x]
			boxes[region] = Rect2i(cell, Vector2i.ONE) if boxes[region].size == Vector2i.ZERO \
					else boxes[region].expand(cell).expand(cell + Vector2i.ONE)
			if cover_of(cell) in covers and _river_ground(cell, region, true):
				for side: Vector2i in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
					if has_cell(cell + side) and _river_ground(cell + side, region, false):
						ends_by_region[region].append(cell)
						break
	var grid := AStarGrid2D.new()
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	for region in _sites.size():
		var kind := RIVERS.find(String(rules["kinds"].get(_terrains[_site_kinds[region]], "")))
		var ends: Array = ends_by_region[region]
		if kind < 0 or ends.size() < 2 or _hashed_roll(["river", region]) >= float(rules["chance"]):
			continue
		grid.region = boxes[region]
		grid.update()
		for y in range(boxes[region].position.y, boxes[region].end.y):
			for x in range(boxes[region].position.x, boxes[region].end.x):
				var cell := Vector2i(x, y)
				var cost := 1.0 + (noise.get_noise_2d(x, y) + 1.0) * float(rules["wander"])
				if _beside_road(cell):
					cost += float(rules["beside_road_cost"])
				grid.set_point_weight_scale(cell, cost)
				grid.set_point_solid(cell, not _river_ground(cell, region, false))
		for attempt in int(rules["tries"]):
			var from: Vector2i = ends[int(_hashed_roll(["river", region, attempt, "from"]) * ends.size())]
			var to: Vector2i = ends[int(_hashed_roll(["river", region, attempt, "to"]) * ends.size())]
			if Vector2(to - from).length() < float(rules["min_length"]):
				continue
			grid.set_point_solid(from, false)
			grid.set_point_solid(to, false)
			var path := grid.get_id_path(from, to)
			grid.set_point_solid(from, true)
			grid.set_point_solid(to, true)
			if path.size() < int(rules["min_length"]) or path.size() > int(rules["max_length"]):
				continue
			for i in path.size():
				_river[path[i].y * size + path[i].x] = kind + 1
				for other: int in [i - 1, i + 1]:
					if other >= 0 and other < path.size():
						_river_joins[path[i].y * size + path[i].x] |= _side_bit(path[other] - path[i])
			rivers.append({"kind": RIVERS[kind], "cells": path})
			break


# Ground a river of the region may run on: the region's own terrain all round
# it (the tile and its eight neighbours), no road, not the castle's patch nor
# another river; and open, or under scenery when covered.
func _river_ground(cell: Vector2i, region: int, covered: bool) -> bool:
	var at := cell.y * size + cell.x
	if _region[at] != region or _river[at] != 0 or _road[at] != NO_ROAD or in_siege(cell) \
			or _cover[at].is_empty() == covered:
		return false
	for side: Vector2i in [Vector2i.ZERO] + TerrainEdges.AROUND:
		if _kind_of(cell + side) != _site_kinds[region]:
			return false
	return true


# North 1, east 2, south 4, west 8.
static func _side_bit(side: Vector2i) -> int:
	return {Vector2i.UP: 1, Vector2i.RIGHT: 2, Vector2i.DOWN: 4, Vector2i.LEFT: 8}.get(side, 0)


# Whether a road runs on a tile next to this one (not corner to corner).
func _beside_road(cell: Vector2i) -> bool:
	for side: Vector2i in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
		if not road_of(cell + side).is_empty():
			return true
	return false


# A random open tile at least edge tiles inside the map, as HoMM3 buries it, and
# outside the start's clearing. Not on a road either: the puzzle picture hides
# roads, so one under the X would mislead. Rolled on its own key, so the map's
# other rolls are left alone.
func _lay_grail() -> void:
	grail_spot = NO_SPOT
	var rules: Dictionary = _rules.get("grail", {})
	if rules.is_empty():
		return
	var edge := int(rules["edge"])
	var span := size - 2 * edge
	if span <= 0:
		return
	for attempt in int(rules["tries"]):
		var cell := Vector2i(edge, edge) + Vector2i(
				int(_hashed_roll(["grail", attempt, "x"]) * span), int(_hashed_roll(["grail", attempt, "y"]) * span))
		if is_grail_ground(cell):
			grail_spot = cell
			return


## Ground the Grail may lie under: open, off roads and rivers, well inside the map, away
## from the start and the castle.
func is_grail_ground(cell: Vector2i) -> bool:
	var edge := int(_rules.get("grail", {}).get("edge", 0))
	if cell.x < edge or cell.y < edge or cell.x >= size - edge or cell.y >= size - edge:
		return false
	return cover_of(cell).is_empty() and road_of(cell).is_empty() and river_of(cell).is_empty() and not in_siege(cell) \
			and Vector2(cell - _sites[0]).length() >= float(_rules["start_clear"])


# From 0 up to 1, fixed by the seed and the key, apart from _roll()'s count.
func _hashed_roll(key: Array) -> float:
	return posmod(hash([_seed] + key), 1000000) / 1000000.0


# From 0 up to, but not reaching, 1.
func _roll() -> float:
	_rolls += 1
	return posmod(hash([_seed, "map", _rolls]), 1000000) / 1000000.0
