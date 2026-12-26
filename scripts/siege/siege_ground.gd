class_name SiegeGround
extends RefCounted
## What the enemy castle does to movement: stage 2 of the siege plan.
##
## The ground around the castle is a grid of small cells. A cell is blocked where
## a wall, tower or the keep is drawn solid over it, so nobody stands where the
## tilted art would hide them. Shadows don't block. Each gate's passage is its own
## piece, and a breakable wall section's cells open when it breaks. Static walls
## and the arch give way where a broken section overlaps them or lies within
## static_give cells of them, so a breach is never plugged by the static wall
## drawn behind it; towers and the keep never do. The moat is where its picture is; a gate's
## drawbridge keeps its part dry once the gate is open. Pieces of the groups in
## base_only (the keep's tower) block only near their foot, so units walk
## behind and under the rest of their picture.
##
## Units on foot route through the openings with a distance field towards the
## Hero, laid only when the Hero moves to another cell. Where no way is open, an
## enemy waits at the wall's foot and hops over (see CreatureBehavior).

## Cells covered by a piece that never gives way.
const WALL := 1
## Cells covered by a static wall, which gives way under a broken section.
const STATIC := 2
## Section i is this bit shifted left by i.
const FIRST_SECTION := 4
## A pixel this opaque is wall, not shadow.
const SOLID_ALPHA := 0.9
## Units outside the grid this many cells apart share the way in they make for.
const WAY_IN_BLOCK := 4

## Map pixels along a cell's side.
var cell := 8.0
## The rules under "ground" in siege.json.
var rules: Dictionary = {}
## Section names, such as "gate_west"; section i is FIRST_SECTION << i in a cell.
var sections: Array[String] = []
## Returns game time in seconds. Set by the owner, as WorldMap is also made by
## tools that run without the autoloads.
var clock: Callable = func() -> float: return 0.0

var _origin := Vector2.ZERO
var _columns := 0
var _rows := 0
## The grid's box on the map, made with the grid.
var _box := Rect2()
## _box grown by more than _crosses_box() asks for on a map of any size in use.
var _wide_box := Rect2(-1e9, -1e9, 2e9, 2e9)
## Points left of, above, right of or below these lie two cells or more off the
## grid (far_from); infinite until the grid is made.
var _far_left := -INF
var _far_top := -INF
var _far_right := INF
var _far_bottom := INF
## Per cell: WALL, STATIC, and a bit for each section covering it.
var _bits := PackedInt32Array()
var _moat := PackedByteArray()
## The open steps out of each cell and their costs (_link()), and the moat's cost
## they were made for: NAN when they must be made again.
var _links := PackedInt32Array()
var _link_costs := PackedInt32Array()
var _linked_for := NAN
## Per cell: the bit of the gate whose drawbridge lies over it, 0 for none.
var _bridge := PackedInt32Array()
## Per STATIC cell: the bits of the sections within static_give cells of it.
var _near := PackedInt32Array()
## Bits of the sections opened or broken.
var _open := 0
## Baked from _bits and _open: 1 where nobody on foot can stand.
var _blocked := PackedByteArray()
## 1 for cells joined to the grid's edge with every gate shut and section whole.
var _outside := PackedByteArray()
## The castle's middle on the map.
var _middle := Vector2.ZERO

## The distance field to the Hero, and a second one for the garrison's way home
## to the keep (SiegeGarrison), so the two don't keep laying each other over.
var _field := RouteField.new()
var _home_field := RouteField.new()
## Every other cell round the grid's edge: the ways in for units outside it.
var _edge: Array[Vector2i] = []
## Ways in already worked out for areas outside the grid (WAY_IN_BLOCK cells
## a side), for the field they were worked out on (_way_in_stamp).
var _way_in_cache: Dictionary = {}
var _way_in_stamp: Array = []

const UNREACHED := 1 << 30
const STRAIGHT := 10
const DIAGONAL := 14
## NEIGHBORS' steps apart, for the flood's inner loop.
const STEP_X: Array[int] = [1, -1, 0, 0, 1, -1, 1, -1]
const STEP_Y: Array[int] = [0, 0, 1, -1, 1, 1, -1, -1]
const NEIGHBORS: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]


## pieces: SiegeCastle's pieces with their mirror images, each with "image",
## "at", "flat", "mirrored", and optional "section", "moat" and "bridge".
func build(map: WorldMap, siege_rules: Dictionary, pieces: Array[Dictionary]) -> void:
	rules = siege_rules["ground"]
	var scale: float = siege_rules["scale"]
	cell = float(rules["cell"]) * scale
	var frame: Array = siege_rules["frame"]
	var margin := float(rules["margin"]) * scale
	_origin = map.siege_point(Vector2(frame[0], frame[1])) - Vector2.ONE * margin
	_columns = ceili((frame[2] * scale + margin * 2.0) / cell)
	_rows = ceili((frame[3] * scale + margin * 2.0) / cell)
	_box = Rect2(_origin, Vector2(_columns, _rows) * cell)
	_wide_box = _box.grow(maxf(_box.size.x, _box.size.y) + 100.0)
	_far_left = _origin.x - 2.0 * cell
	_far_top = _origin.y - 2.0 * cell
	_far_right = _origin.x + (_columns + 2) * cell
	_far_bottom = _origin.y + (_rows + 2) * cell
	_middle = map.siege_point(Vector2(siege_rules["mirror_x"], frame[1] + frame[3] / 2.0))
	var count := _columns * _rows
	_bits.resize(count)
	_bits.fill(0)
	_moat.resize(count)
	_moat.fill(0)
	_bridge.resize(count)
	_bridge.fill(0)
	sections = []
	_open = 0
	var feet := _group_feet(pieces)
	for piece in pieces:
		var side := "east" if piece["mirrored"] else "west"
		if piece.has("bridge"):
			var gate := _bit(piece["bridge"] + "_" + side)
			for i in _solid_cells(map, piece):
				_bridge[i] = gate
		elif piece.get("moat", false):
			for i in _solid_cells(map, piece):
				_moat[i] = 1
		elif not piece["flat"]:
			var bit := STATIC if piece.get("static", false) else WALL
			if piece.has("section"):
				bit = _bit(piece["section"] + "_" + side)
			var foot: Dictionary = feet.get(_foot_key(piece), {})
			var aside := 0 if foot.is_empty() else ceili(float(rules["base_only"].get("side_margin", 0.0)) * scale / cell)
			for i in _solid_cells(map, piece, foot):
				var column := i % _columns
				for x in range(maxi(0, column - aside), mini(_columns, column + aside + 1)):
					_bits[i - column + x] |= bit
	for gate: Dictionary in rules["gates"]:
		var box: Array = gate["box"]
		for mirrored: bool in [false, true]:
			var x: float = box[0]
			if mirrored:
				x = float(siege_rules["mirror_x"]) * 2.0 - box[0] - box[2]
			var bit := _bit(gate["section"] + ("_east" if mirrored else "_west"))
			var from := _cell_at(map.siege_point(Vector2(x, box[1])))
			var to := _cell_at(map.siege_point(Vector2(x + box[2], box[1] + box[3])))
			for y in range(from.y, to.y + 1):
				for column in range(from.x, to.x + 1):
					if _has(Vector2i(column, y)):
						_bits[y * _columns + column] = bit
	_mark_near(int(rules.get("static_give", 0)))
	_bake()
	_outside = _reach_from_edge()
	_edge = []
	for x in range(0, _columns, 2):
		_edge.append_array([Vector2i(x, 0), Vector2i(x, _rows - 1)])
	for y in range(2, _rows - 2, 2):
		_edge.append_array([Vector2i(0, y), Vector2i(_columns - 1, y)])
	_way_in_cache = {}


## A section by name: "gate_west", "upper_east" and so on.
func has_section(section: String) -> bool:
	return section in sections


## Opens or shuts a gate, or breaks or mends a wall section.
func set_open(section: String, open: bool) -> void:
	if not section in sections:
		return
	if open:
		_open |= _bit(section)
	else:
		_open &= ~_bit(section)
	_bake()


## Whether any gate or wall section is open: the walls are breached.
func is_breached() -> bool:
	return _open != 0


## Whether a gate is open or a section broken.
func is_open(section: String) -> bool:
	return section in sections and _open & _bit(section) != 0


## Whether a point is on the ground the castle covers.
func covers(pos: Vector2) -> bool:
	return _has(_cell_at(pos))


## Surely off the grid: two cells or more outside it, a margin no rounding in
## _cell_at can cross. False near the grid, on it, or before it is made.
func far_from(pos: Vector2) -> bool:
	return pos.x < _far_left or pos.y < _far_top or pos.x > _far_right or pos.y > _far_bottom


## Whether nobody on foot can stand at a point (a wall, tower or shut gate).
func is_blocked(pos: Vector2) -> bool:
	var at := _cell_at(pos)
	return _has(at) and _blocked[at.y * _columns + at.x] == 1


## In the moat's water, and not on an open gate's drawbridge.
func is_moat(pos: Vector2) -> bool:
	var at := _cell_at(pos)
	if not _has(at):
		return false
	return _wet(at.y * _columns + at.x)


# Cell i is the moat's water, not under an open gate's drawbridge.
func _wet(i: int) -> bool:
	return _moat[i] == 1 and _open & _bridge[i] == 0


## Inside the walls: ground that can't be reached from outside with every gate
## shut and every section whole.
func is_inside(pos: Vector2) -> bool:
	var at := _cell_at(pos)
	if not _has(at):
		return false
	var i := at.y * _columns + at.x
	return _blocked[i] == 0 and _outside[i] == 0 and _bits[i] == 0


## The point moved straight away from the castle's middle until it stands on
## open ground outside the walls.
func outside_point(pos: Vector2) -> Vector2:
	if not is_inside(pos) and not is_blocked(pos):
		return pos
	var away := _middle.direction_to(pos)
	if away.is_zero_approx():
		away = Vector2.LEFT
	var at := pos
	for _step in _columns + _rows:
		at += away * cell
		if not covers(at) or (not is_inside(at) and not is_blocked(at)):
			return at
	return at


## Whether both points lie inside the walls: only the keep stands between them,
## which is walked round, never climbed.
func both_inside(a: Vector2, b: Vector2) -> bool:
	return is_inside(a) and is_inside(b)


## How far something pushed straight from one point to another gets: to the other,
## or up to the first wall on the way.
func up_to_wall(from: Vector2, to: Vector2) -> Vector2:
	var steps := ceili(from.distance_to(to) / (cell / 2.0))
	var last := from
	for step in range(1, steps + 1):
		var at := from.lerp(to, float(step) / steps)
		if is_blocked(at):
			return last
		last = at
	return to


## Where a unit on foot moving from from to to ends up: it slides along a wall
## it runs into at its full pace, unless it walks almost straight into it. One
## standing in a wall (dropped there) steps out to the nearest open ground.
func slide(from: Vector2, to: Vector2) -> Vector2:
	if not is_blocked(to):
		return to
	if is_blocked(from):
		return nearest_open(from)
	var step := to - from
	var least := step.length() * float(rules["slide_min"])
	for axis: Vector2 in [Vector2.RIGHT, Vector2.DOWN]:
		var part := step.dot(axis)
		if absf(part) <= least:
			continue
		var full := from + axis * signf(part) * step.length()
		if not is_blocked(full):
			return full
		var projected := from + axis * part
		if not is_blocked(projected):
			return projected
	# Clipping a corner: open a cell further along the way, so step round it
	# sideways. Walking flat into a wall, that cell is wall too.
	if step.length() > 0.0 and not is_blocked(from + step.normalized() * cell):
		var minor := Vector2.DOWN if absf(step.x) >= absf(step.y) else Vector2.RIGHT
		var side := from + minor * signf(step.dot(minor)) * step.length()
		if not side.is_equal_approx(from) and not is_blocked(side):
			return side
	return from


## The middle of the nearest open cell, or the point itself when it is open.
func nearest_open(pos: Vector2) -> Vector2:
	if not is_blocked(pos):
		return pos
	var at := _cell_at(pos)
	for ring in range(1, _columns + _rows):
		var best := Vector2.INF
		for y in range(at.y - ring, at.y + ring + 1):
			for x in range(at.x - ring, at.x + ring + 1):
				if maxi(absi(x - at.x), absi(y - at.y)) != ring:
					continue
				var middle := _middle_of(Vector2i(x, y))
				if not is_blocked(middle) and middle.distance_squared_to(pos) < best.distance_squared_to(pos):
					best = middle
		if best != Vector2.INF:
			return best
	return pos


## Whether a unit on foot at from can walk to goal: through an opening, or
## round the outside. home: on the garrison's own field (see steer).
func can_reach(from: Vector2, goal: Vector2, home := false) -> bool:
	if not covers(from):
		return true
	var field := _lay(goal, home)
	var at := _cell_at(from)
	return field.distance[at.y * _columns + at.x] < UNREACHED


## Steps left along the way from a point to goal (10 a cell), UNREACHED where
## there is no way, and -1 off the castle's ground.
func steps_to(from: Vector2, goal: Vector2) -> int:
	if not covers(from):
		return -1
	var field := _lay(goal, false)
	var at := _cell_at(from)
	return field.distance[at.y * _columns + at.x]


## The way a unit on foot at from should head for goal: straight at it when
## nothing is in the way, else along the distance field round the walls.
## toward is the straight way, returned when the castle has no say. home: on the
## garrison's own field, for a goal that stays put (the keep), instead of the one
## laid towards the Hero.
func steer(from: Vector2, goal: Vector2, toward: Vector2, home := false) -> Vector2:
	# Both well off to the same side of the castle: _way_in() finds nothing in the way.
	if (from.x < _wide_box.position.x and goal.x < _wide_box.position.x) or (from.x > _wide_box.end.x and goal.x > _wide_box.end.x) \
			or (from.y < _wide_box.position.y and goal.y < _wide_box.position.y) or (from.y > _wide_box.end.y and goal.y > _wide_box.end.y):
		return toward
	var at := _cell_at(from)
	if not _has(at):
		# Outside the grid, with the castle's ground in the way: make for the
		# edge cell whose way to the goal is shortest all told.
		var way_in := _way_in(from, goal, home)
		return toward if way_in == Vector2.INF else from.direction_to(way_in)
	var field := _lay(goal, home)
	var distance := field.distance
	var here := distance[at.y * _columns + at.x]
	if here >= UNREACHED:
		return toward
	# Nearly as short as the straight line: straight on, if the next few cells
	# that way are clear. Against a wall's flat face sliding alone can stall.
	# Not into the moat that way, though: the field may lead round it.
	var ahead := from + toward * cell * float(rules["look_ahead"])
	if here <= _octile(at, field.goal) + int(rules["straight_slack"]) * STRAIGHT \
			and _clear(from, ahead) and (is_moat(from) or not _crosses_moat(from, ahead)):
		return toward
	# Down the field a few cells, aiming at the furthest one in plain view.
	var aim := _middle_of(at)
	var next := at
	for _step in int(rules["look_ahead"]):
		var best := next
		var best_distance := distance[next.y * _columns + next.x]
		for n in NEIGHBORS.size():
			var other: Vector2i = next + NEIGHBORS[n]
			if not _has(other) or distance[other.y * _columns + other.x] >= best_distance:
				continue
			if n >= 4 and (_blocked[next.y * _columns + other.x] == 1 or _blocked[other.y * _columns + next.x] == 1):
				continue
			best = other
			best_distance = distance[other.y * _columns + other.x]
		if best == next:
			break
		# The first step is always taken; sliding deals with a corner on the way.
		if next != at and not _clear(from, _middle_of(best)):
			break
		next = best
		aim = _middle_of(next)
	var way := from.direction_to(aim)
	return way if not way.is_zero_approx() else toward


# From outside the grid, where to enter it on the way to goal: the edge cell
# whose straight way there plus the field from there is shortest. INF when the
# straight line to the goal misses the grid, or no edge cell is reached yet.
func _way_in(from: Vector2, goal: Vector2, home: bool) -> Vector2:
	if not _box.has_point(goal) and not _crosses_box(_box, from, goal):
		return Vector2.INF
	var field := _lay(goal, home)
	if field.distance.size() != _bits.size():
		return Vector2.INF
	var stamp := [home, field.goal, field.laid_at]
	if stamp != _way_in_stamp:
		_way_in_cache.clear()
		_way_in_stamp = stamp
	var block := cell * WAY_IN_BLOCK
	var key := Vector3i(floori(from.x / block), floori(from.y / block), int(home))
	if _way_in_cache.has(key):
		return _way_in_cache[key]
	var best := Vector2.INF
	var best_cost := INF
	for at in _edge:
		var left := field.distance[at.y * _columns + at.x]
		if left >= UNREACHED:
			continue
		var spot := _middle_of(at)
		var cost := from.distance_to(spot) / cell * STRAIGHT + left
		if cost < best_cost:
			best_cost = cost
			best = spot
	_way_in_cache[key] = best
	return best


# Whether the line from a to b crosses the box's edge.
static func _crosses_box(box: Rect2, a: Vector2, b: Vector2) -> bool:
	# A line whose bounding box stays clear of the box grown by its longer side
	# never crosses it, even as segment_intersects_segment's tolerance has it:
	# that may stretch an edge by up to its own length where the line runs
	# almost along it. The last term covers the rounding.
	var grow := maxf(box.size.x, box.size.y) + 1.0 + 0.0001 * (absf(a.x) + absf(a.y) + absf(b.x) + absf(b.y)
			+ absf(box.position.x) + absf(box.position.y) + absf(box.end.x) + absf(box.end.y))
	if maxf(a.x, b.x) < box.position.x - grow or minf(a.x, b.x) > box.end.x + grow \
			or maxf(a.y, b.y) < box.position.y - grow or minf(a.y, b.y) > box.end.y + grow:
		return false
	var corners: Array[Vector2] = [box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)]
	for i in 4:
		if Geometry2D.segment_intersects_segment(a, b, corners[i], corners[(i + 1) % 4]) != null:
			return true
	return false


## Where a unit at from lands hopping over the wall towards a direction: the
## first open ground past the blocked cells, or Vector2.INF when the wall is
## thicker than the reach.
func hop_target(from: Vector2, direction: Vector2) -> Vector2:
	var crossed := false
	var reach := float(rules["hop_reach"]) * cell / float(rules["cell"])
	var walked := 0.0
	while walked < reach:
		walked += cell / 2.0
		var at := from + direction * walked
		if is_blocked(at):
			crossed = true
		elif crossed:
			return at
	return Vector2.INF


## For the debug view: [blocked cells, moat cells, open sections' cells], each
## as Rect2 on the map.
func debug_cells() -> Array[Array]:
	var blocked: Array[Rect2] = []
	var moat: Array[Rect2] = []
	var opened: Array[Rect2] = []
	for y in _rows:
		for x in _columns:
			var i := y * _columns + x
			var box := Rect2(_origin + Vector2(x, y) * cell, Vector2.ONE * cell)
			if _blocked[i] == 1:
				blocked.append(box)
			elif _bits[i] != 0:
				opened.append(box)
			elif is_moat(box.get_center()):
				moat.append(box)
	return [blocked, moat, opened]


## The middles of the cells inside the walls (is_inside). wall_within above 0
## keeps only those within that many cells of a blocked one.
func inside_points(wall_within := 0) -> Array[Vector2]:
	var points: Array[Vector2] = []
	for y in _rows:
		for x in _columns:
			var middle := _middle_of(Vector2i(x, y))
			if is_inside(middle) and (wall_within <= 0 or _near_blocked(Vector2i(x, y), wall_within)):
				points.append(middle)
	return points


## The courtyard, as Rect2 cells on the map: the ground inside the walls, and the
## cells under walls within grow cells of it, so its edge lies under the art.
func courtyard_cells(grow: int) -> Array[Rect2]:
	var reach := PackedInt32Array()
	reach.resize(_bits.size())
	reach.fill(-1)
	var queue: Array[Vector2i] = []
	for y in _rows:
		for x in _columns:
			if is_inside(_middle_of(Vector2i(x, y))):
				reach[y * _columns + x] = 0
				queue.append(Vector2i(x, y))
	var head := 0
	while head < queue.size():
		var at := queue[head]
		head += 1
		var steps := reach[at.y * _columns + at.x]
		if steps >= grow:
			continue
		for offset: Vector2i in NEIGHBORS:
			var other := at + offset
			if not _has(other):
				continue
			var i := other.y * _columns + other.x
			if reach[i] < 0 and _bits[i] != 0 and _outside[i] == 0:
				reach[i] = steps + 1
				queue.append(other)
	var found: Array[Rect2] = []
	for y in _rows:
		for x in _columns:
			if reach[y * _columns + x] >= 0:
				found.append(Rect2(_origin + Vector2(x, y) * cell, Vector2.ONE * cell))
	return found


# A section's bit, naming it on first use.
func _bit(section: String) -> int:
	if not section in sections:
		sections.append(section)
	return FIRST_SECTION << sections.find(section)


# A base_only group's pieces on one side, or "" for a piece that blocks whole.
func _foot_key(piece: Dictionary) -> String:
	var base: Dictionary = rules.get("base_only", {})
	var group: String = piece.get("group", "")
	if group.is_empty() or not group in base.get("groups", []) or piece["flat"]:
		return ""
	return "%s/%s" % [group, piece["mirrored"]]


# For each base_only group and side: battlefield column -> the lowest solid row
# of any of its pieces there, the group's foot. Columns hanging more than
# base_only's overhang above the group's lowest row have none.
func _group_feet(pieces: Array[Dictionary]) -> Dictionary:
	var feet := {}
	var solid := int(SOLID_ALPHA * 255.0)
	for piece in pieces:
		var key := _foot_key(piece)
		if key.is_empty():
			continue
		if not feet.has(key):
			feet[key] = {}
		var art: Image = piece["image"].duplicate()
		art.convert(Image.FORMAT_RGBA8)
		var data := art.get_data()
		var width := art.get_width()
		var corner: Vector2 = piece["at"]
		for x in range(0, width, 2):
			for y in range(art.get_height() - 1, -1, -1):
				if data[(y * width + x) * 4 + 3] >= solid:
					var column := int(corner.x) + (width - 1 - x if piece["mirrored"] else x)
					feet[key][column] = maxf(float(feet[key].get(column, -INF)), corner.y + y)
					break
	var overhang := float(rules.get("base_only", {}).get("overhang", INF))
	for key: String in feet:
		var columns: Dictionary = feet[key]
		if columns.is_empty():
			continue
		var lowest := float(columns.values().max())
		for column: int in columns.keys():
			if float(columns[column]) < lowest - overhang:
				columns.erase(column)
	return feet


# The cells under a piece's solid pixels; with feet (battlefield column -> its
# group's lowest solid row), only those within base_only's depth of that row.
# Every other pixel is enough for cells several pixels wide.
func _solid_cells(map: WorldMap, piece: Dictionary, feet := {}) -> PackedInt32Array:
	var art: Image = piece["image"].duplicate()
	art.convert(Image.FORMAT_RGBA8)
	var data := art.get_data()
	var width := art.get_width()
	var height := art.get_height()
	var solid := int(SOLID_ALPHA * 255.0)
	var corner: Vector2 = piece["at"]
	var found := PackedInt32Array()
	var depth := float(rules.get("base_only", {}).get("depth", 0.0))
	for y in range(0, height, 2):
		for x in range(0, width, 2):
			if data[(y * width + x) * 4 + 3] < solid:
				continue
			var column := width - 1 - x if piece["mirrored"] else x
			if not feet.is_empty() and corner.y + y < float(feet.get(int(corner.x) + column, INF)) - depth:
				continue
			var at := _cell_at(map.siege_point(corner + Vector2(column, y) + Vector2.ONE * 0.5))
			if _has(at):
				found.append(at.y * _columns + at.x)
	return found


# For each static cell, the sections with a cell within reach cells of it
# (straight or diagonal steps): those take the static wall with them.
func _mark_near(reach: int) -> void:
	_near.resize(_bits.size())
	_near.fill(0)
	if reach <= 0:
		return
	for y in _rows:
		for x in _columns:
			var i := y * _columns + x
			if _bits[i] & STATIC == 0:
				continue
			var near := 0
			for other_y in range(maxi(0, y - reach), mini(_rows, y + reach + 1)):
				for other_x in range(maxi(0, x - reach), mini(_columns, x + reach + 1)):
					near |= _bits[other_y * _columns + other_x]
			_near[i] = near & ~(WALL | STATIC)


# Works out which cells block now, from what covers them and what is open, and
# marks both distance fields to be laid again.
func _bake() -> void:
	_blocked.resize(_bits.size())
	for i in _bits.size():
		var bits := _bits[i]
		var whole := bits & ~(WALL | STATIC) & ~_open
		var standing := bits & WALL != 0 or (bits & STATIC != 0 and (bits | _near[i]) & _open == 0)
		_blocked[i] = 1 if standing or whole != 0 else 0
	_field.dirty = true
	_home_field.dirty = true
	_linked_for = NAN


# Flood from the grid's border over open cells, as laid when built.
func _reach_from_edge() -> PackedByteArray:
	var reached := PackedByteArray()
	reached.resize(_bits.size())
	reached.fill(0)
	var queue: Array[Vector2i] = []
	for y in _rows:
		for x in _columns:
			if (x == 0 or y == 0 or x == _columns - 1 or y == _rows - 1) and _bits[y * _columns + x] == 0:
				reached[y * _columns + x] = 1
				queue.append(Vector2i(x, y))
	var head := 0
	while head < queue.size():
		var at := queue[head]
		head += 1
		for offset: Vector2i in NEIGHBORS.slice(0, 4):
			var other := at + offset
			if _has(other) and reached[other.y * _columns + other.x] == 0 and _bits[other.y * _columns + other.x] == 0:
				reached[other.y * _columns + other.x] = 1
				queue.append(other)
	return reached


# The distance field to goal, laid again only when the goal has moved to another
# cell, and then no more often than route_every seconds, unless an opening
# changed or the goal moved where the old field doesn't reach. home picks the
# garrison's field. A new field for a goal that only moved is laid a share a
# frame (route_cells_a_frame), so no frame waits for the whole of it; the old
# one serves until it is done.
func _lay(goal: Vector2, home: bool) -> RouteField:
	var field := _home_field if home else _field
	var target := _cell_at(goal).clamp(Vector2i.ZERO, Vector2i(_columns - 1, _rows - 1))
	if _blocked[target.y * _columns + target.x] == 1:
		if target == field.asked and not field.dirty:
			target = field.asked_open
		else:
			var asked := target
			target = _cell_at(nearest_open(_middle_of(target)))
			field.asked = asked
			field.asked_open = target
	var frame := Engine.get_process_frames()
	if field.laying and not field.dirty and frame != field.advanced_on:
		field.advanced_on = frame
		_advance(field, int(rules.get("route_cells_a_frame", 0)))
	if target == field.goal and not field.dirty:
		return field
	# A goal gone to ground the old field can't reach, such as through a gate, is
	# laid for at once.
	var cut_off := field.distance.size() == _bits.size() and field.distance[target.y * _columns + target.x] >= UNREACHED
	if field.dirty or cut_off or field.distance.size() != _bits.size():
		_begin(field, target)
		_advance(field, 0)
		return field
	if field.laying or clock.call() < field.laid_at + float(rules["route_every"]):
		return field
	_begin(field, target)
	field.advanced_on = frame
	_advance(field, int(rules.get("route_cells_a_frame", 0)))
	return field


# Starts a new field to target beside the one in use.
func _begin(field: RouteField, target: Vector2i) -> void:
	field.laid_at = clock.call()
	field.dirty = false
	field.laying = true
	field.next_goal = target
	var distance := PackedInt32Array()
	distance.resize(_bits.size())
	distance.fill(UNREACHED)
	distance[target.y * _columns + target.x] = 0
	field.next_distance = distance
	# Dial's algorithm: a bucket per distance, as the steps cost 10 or 14.
	field.buckets = [PackedInt32Array([target.y * _columns + target.x])]
	field.reached = 0


# The steps out of every cell that nothing blocks, up to 8 a cell (the rest -1), and
# what each costs. Made once until an opening or the moat's cost changes, as every
# field laid goes over all of them.
func _link() -> void:
	# Steps into the moat cost more, so the way goes round it when that is not much longer.
	var wet := float(rules.get("moat_cost", 1.0))
	if _linked_for == wet:
		return
	_linked_for = wet
	var wet_straight := roundi(STRAIGHT * wet)
	var wet_diagonal := roundi(DIAGONAL * wet)
	var links := PackedInt32Array()
	links.resize(_bits.size() * 8)
	links.fill(-1)
	var costs := PackedInt32Array()
	costs.resize(_bits.size() * 8)
	var columns := _columns
	var rows := _rows
	for y in rows:
		for x in columns:
			var k := (y * columns + x) * 8
			for n in 8:
				var other_x := x + STEP_X[n]
				var other_y := y + STEP_Y[n]
				if other_x < 0 or other_y < 0 or other_x >= columns or other_y >= rows:
					continue
				var j := other_y * columns + other_x
				if _blocked[j] == 1:
					continue
				# No cutting a wall's corner.
				if n >= 4 and (_blocked[y * columns + other_x] == 1 or _blocked[other_y * columns + x] == 1):
					continue
				var in_water := _moat[j] == 1 and _open & _bridge[j] == 0
				links[k] = j
				if n >= 4:
					costs[k] = wet_diagonal if in_water else DIAGONAL
				else:
					costs[k] = wet_straight if in_water else STRAIGHT
				k += 1
	_links = links
	_link_costs = costs


# Lays on from where it stopped, about budget cells more (0: all the rest), and
# puts the new field in use once it is whole.
func _advance(field: RouteField, budget: int) -> void:
	# Filled in a local copy and handed back, as packed arrays are copied on write.
	var distance := field.next_distance
	field.next_distance = PackedInt32Array()
	var buckets := field.buckets
	var reached := field.reached
	_link()
	var links := _links
	var costs := _link_costs
	var done := 0
	while reached < buckets.size() and (budget <= 0 or done < budget):
		var bucket := buckets[reached]
		for i in bucket:
			if distance[i] != reached:
				continue
			done += 1
			for k in range(i * 8, i * 8 + 8):
				var j := links[k]
				if j < 0:
					break
				var step := reached + costs[k]
				if step < distance[j]:
					distance[j] = step
					while buckets.size() <= step:
						buckets.append(PackedInt32Array())
					buckets[step].append(j)
		reached += 1
	if reached < buckets.size():
		field.next_distance = distance
		field.reached = reached
		return
	field.distance = distance
	field.goal = field.next_goal
	field.buckets = []
	field.laying = false


# Whether a blocked cell lies within that many cells (a square round it).
func _near_blocked(at: Vector2i, within: int) -> bool:
	for y in range(at.y - within, at.y + within + 1):
		for x in range(at.x - within, at.x + within + 1):
			if _has(Vector2i(x, y)) and _blocked[y * _columns + x] == 1:
				return true
	return false


# Nothing blocked on the straight line between two points.
func _clear(from: Vector2, to: Vector2) -> bool:
	var steps := ceili(from.distance_to(to) / (cell / 2.0))
	for i in range(1, steps + 1):
		if is_blocked(from.lerp(to, float(i) / steps)):
			return false
	return true


# Moat water somewhere on the straight line between two points.
func _crosses_moat(from: Vector2, to: Vector2) -> bool:
	var steps := ceili(from.distance_to(to) / (cell / 2.0))
	for i in range(1, steps + 1):
		if is_moat(from.lerp(to, float(i) / steps)):
			return true
	return false


# The shortest grid distance between two cells with diagonal steps, in the
# field's units (10 straight, 14 diagonal).
func _octile(a: Vector2i, b: Vector2i) -> int:
	var dx := absi(a.x - b.x)
	var dy := absi(a.y - b.y)
	return STRAIGHT * maxi(dx, dy) + (DIAGONAL - STRAIGHT) * mini(dx, dy)


# The grid cell a map point falls in (it may lie outside the grid).
func _cell_at(pos: Vector2) -> Vector2i:
	return Vector2i(((pos - _origin) / cell).floor())


# The map point at a cell's middle.
func _middle_of(at: Vector2i) -> Vector2:
	return _origin + (Vector2(at) + Vector2.ONE * 0.5) * cell


# Whether a cell is inside the grid.
func _has(at: Vector2i) -> bool:
	return at.x >= 0 and at.y >= 0 and at.x < _columns and at.y < _rows


## Steps of a distance field to its goal; UNREACHED where there is no way.
class RouteField:
	var distance := PackedInt32Array()
	var goal := Vector2i(-1, -1)
	var laid_at := -INF
	var dirty := true
	## A field being laid a share a frame, until it takes distance's place:
	## its goal, its distances so far, the flood's buckets and how far it got.
	var laying := false
	var next_goal := Vector2i(-1, -1)
	var next_distance := PackedInt32Array()
	var buckets: Array[PackedInt32Array] = []
	var reached := 0
	## The frame it was last laid on in.
	var advanced_on := -1
	## The last goal asked for that lay in a wall, and the open cell used for it.
	var asked := Vector2i(-1, -1)
	var asked_open := Vector2i(-1, -1)
