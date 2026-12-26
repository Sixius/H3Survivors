extends Node
## Finds creatures by position, in place of physics bodies. Creatures sit in
## square cells, so a query only looks at the cells near it.
##
## Positions are those of the creatures' shared parent. A creature that moves
## must call update() (Creature.move_to does).

const BALANCE_PATH := "res://data/balance.json"

var _cell_size := 64.0
var _cells: Dictionary[Vector2i, Array] = {}
var _cell_of: Dictionary[Creature, Vector2i] = {}
## Largest radius registered, so shape queries reach far enough.
var _max_radius := 0.0
## Largest drawn height registered, so queries at body height reach far enough.
var _max_height := 0.0


func _ready() -> void:
	var rules: Variant = JsonFile.load_field(BALANCE_PATH, "spatial_grid")
	if rules is Dictionary:
		_cell_size = rules.get("cell_size", _cell_size)


## Starts tracking a creature at its current position. Registering one that is
## already tracked just moves it to its new cell.
func register(creature: Creature) -> void:
	if _cell_of.has(creature):
		update(creature)
		return
	var cell := _cell(creature.position)
	_cell_of[creature] = cell
	_insert(creature, cell)
	_max_radius = maxf(_max_radius, creature.radius)
	_max_height = maxf(_max_height, creature.body_height)


## Stops tracking a creature (it died or went back to its pool).
func unregister(creature: Creature) -> void:
	if not _cell_of.has(creature):
		return
	_remove(creature, _cell_of[creature])
	_cell_of.erase(creature)
	if _cell_of.is_empty():
		_max_radius = 0.0
		_max_height = 0.0


## Moves a creature to the cell of its new position. Cheap when it stays in the
## same cell, which is most frames.
func update(creature: Creature) -> void:
	if not _cell_of.has(creature):
		return
	var cell := _cell(creature.position)
	var previous: Vector2i = _cell_of[creature]
	if cell != previous:
		_remove(creature, previous)
		_insert(creature, cell)
		_cell_of[creature] = cell


## The largest body radius among the registered creatures.
func max_radius() -> float:
	return _max_radius


## How many creatures are tracked.
func count() -> int:
	return _cell_of.size()


## Every tracked creature, in no particular order.
func all() -> Array[Creature]:
	var result: Array[Creature] = []
	result.assign(_cell_of.keys())
	return result


## What is wrong inside the grid, one line each (for Invariants): a creature
## freed, dead or out of the tree while registered, or not in the cell of its
## position (moved without update()), or the cells holding another count.
func problems() -> PackedStringArray:
	var result: PackedStringArray = []
	var in_cells := 0
	for cell: Vector2i in _cells:
		in_cells += _cells[cell].size()
	if in_cells != _cell_of.size():
		result.append("SpatialGrid: %d in cells, %d registered" % [in_cells, _cell_of.size()])
	for creature: Variant in _cell_of:
		if not is_instance_valid(creature):
			result.append("SpatialGrid: a freed creature is registered")
		elif not creature.is_alive() or not creature.is_inside_tree():
			result.append("SpatialGrid: %s (%s) is registered while %s" % [creature.creature_id, creature.name,
					"dead" if not creature.is_alive() else "out of the tree"])
		elif _cell(creature.position) != _cell_of[creature]:
			result.append("SpatialGrid: %s (%s) is in cell %s but at %s" % [creature.creature_id, creature.name,
					_cell_of[creature], _cell(creature.position)])
	return result


## The creature whose centre is closest to pos, within max_dist. Null if none.
func nearest(pos: Vector2, max_dist: float) -> Creature:
	var best: Creature = null
	var best_distance := max_dist * max_dist
	# Search a small area first; most calls find something close by.
	var reach := minf(_cell_size, max_dist)
	while true:
		for creature: Creature in _candidates(Rect2(pos, Vector2.ZERO).grow(reach)):
			var distance := pos.distance_squared_to(creature.position)
			if distance <= best_distance:
				best = creature
				best_distance = distance
		# A hit inside the searched circle can't be beaten by anything outside it.
		if (best != null and best_distance <= reach * reach) or reach >= max_dist or count() == 0:
			break
		reach = minf(reach * 2.0, max_dist)
	return best


## Creatures whose centre is within r of pos.
func in_radius(pos: Vector2, r: float) -> Array[Creature]:
	var result: Array[Creature] = []
	var r_squared := r * r
	# The cells walked as in _candidates(), without gathering them first: the
	# creatures' crowding asks this many times a frame.
	var low := Vector2i(((pos - Vector2(r, r)) / _cell_size).floor())
	var high := Vector2i(((pos + Vector2(r, r)) / _cell_size).floor())
	if (high.x - low.x + 1.0) * (high.y - low.y + 1.0) > _cells.size():
		for creatures: Array in _cells.values():
			for creature: Creature in creatures:
				if pos.distance_squared_to(creature.position) <= r_squared:
					result.append(creature)
		return result
	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			var creatures: Variant = _cells.get(Vector2i(x, y))
			if creatures != null:
				for creature: Creature in creatures:
					if pos.distance_squared_to(creature.position) <= r_squared:
						result.append(creature)
	return result


## The others that crowd a creature: in the air or on the ground as it is, and
## nearer than both radii together times spacing, or a hair past that. In
## in_radius()'s order.
func crowding(creature: Creature, spacing: float) -> Array[Creature]:
	var result: Array[Creature] = []
	var pos := creature.position
	var own := creature.radius
	var airborne := creature.airborne
	var r := (own + _max_radius) * spacing
	var low := Vector2i(((pos - Vector2(r, r)) / _cell_size).floor())
	var high := Vector2i(((pos + Vector2(r, r)) / _cell_size).floor())
	# Few cells in use: in_radius() goes over those instead, in another order.
	if (high.x - low.x + 1.0) * (high.y - low.y + 1.0) > _cells.size():
		for other in in_radius(pos, r):
			var near := (own + other.radius) * spacing
			if pos.distance_squared_to(other.position) <= near * near * 1.001 and other.airborne == airborne and other != creature:
				result.append(other)
		return result
	for x in range(low.x, high.x + 1):
		for y in range(low.y, high.y + 1):
			var creatures: Variant = _cells.get(Vector2i(x, y))
			if creatures == null:
				continue
			for other: Creature in creatures:
				# No square root, as most stand well clear.
				var room := (own + other.radius) * spacing
				if pos.distance_squared_to(other.position) <= room * room * 1.001 and other.airborne == airborne and other != creature:
					result.append(other)
	return result


## Creatures whose body touches the circle. at_body: the circle is something
## flying at body height (a spell's orb), met at Creature.body_center().
func overlap_circle(pos: Vector2, r: float, at_body := false) -> Array[Creature]:
	var result: Array[Creature] = []
	for creature: Creature in _candidates(_reach_area(Rect2(pos, Vector2.ZERO).grow(r + _max_radius), at_body)):
		var reach := r + creature.radius
		var center := creature.body_center() if at_body else creature.position
		if pos.distance_squared_to(center) <= reach * reach:
			result.append(creature)
	return result


## Creatures whose body touches the beam from `from` to `to` that is `width`
## wide. at_body: the beam flies at body height, as at overlap_circle().
func along_line(from: Vector2, to: Vector2, width: float, at_body := false) -> Array[Creature]:
	var result: Array[Creature] = []
	var area := Rect2(from, Vector2.ZERO).expand(to).grow(width / 2.0 + _max_radius)
	for creature: Creature in _candidates(_reach_area(area, at_body)):
		var center := creature.body_center() if at_body else creature.position
		var closest := Geometry2D.get_closest_point_to_segment(center, from, to)
		var reach := width / 2.0 + creature.radius
		if closest.distance_squared_to(center) <= reach * reach:
			result.append(creature)
	return result


## Creatures whose body as it is drawn, from its feet to its head, the line from
## `from` to `to` that is `width` wide crosses. Both ends are points on the
## picture, not on the ground.
func across_bodies(from: Vector2, to: Vector2, width: float) -> Array[Creature]:
	var result: Array[Creature] = []
	var area := Rect2(from, Vector2.ZERO).expand(to).grow(width / 2.0 + _max_radius)
	# Half a body more, for those drawn higher than they stand (in the air).
	area = area.grow_individual(0.0, 0.0, 0.0, _max_height * 1.5)
	for creature: Creature in _candidates(area):
		var body := creature.body_column()
		var closest := Geometry2D.get_closest_points_between_segments(from, to, body[0], body[1])
		var reach := width / 2.0 + creature.radius
		if closest[0].distance_squared_to(closest[1]) <= reach * reach:
			result.append(creature)
	return result


# Body centres stand above the feet the grid files creatures by, so a query at
# body height also looks below its area.
func _reach_area(area: Rect2, at_body: bool) -> Rect2:
	return area.grow_individual(0.0, 0.0, 0.0, _max_height) if at_body else area


# Every creature in the cells that the area covers. Some will be outside the
# area itself; callers check the exact distance.
func _candidates(area: Rect2) -> Array:
	var low := area.position / _cell_size
	var high := area.end / _cell_size
	var result: Array = []
	# For a huge area it is cheaper to walk the occupied cells.
	if (high.x - low.x + 1.0) * (high.y - low.y + 1.0) > _cells.size():
		for creatures: Array in _cells.values():
			result.append_array(creatures)
		return result
	for x in range(floori(low.x), floori(high.x) + 1):
		for y in range(floori(low.y), floori(high.y) + 1):
			var creatures: Variant = _cells.get(Vector2i(x, y))
			if creatures != null:
				result.append_array(creatures)
	return result


# The cell a position falls in.
func _cell(pos: Vector2) -> Vector2i:
	# Debug builds only: a NaN or infinite position would land in a cell no query reaches.
	# Only then: the message would be put together on every call.
	if not pos.is_finite():
		assert(false, "SpatialGrid: a creature at %s" % pos)
	return Vector2i((pos / _cell_size).floor())


# Puts a creature in a cell's list, made when it is the first there.
func _insert(creature: Creature, cell: Vector2i) -> void:
	if not _cells.has(cell):
		_cells[cell] = []
	_cells[cell].append(creature)


# Takes a creature out of its cell's list; an empty cell goes, so none pile up.
func _remove(creature: Creature, cell: Vector2i) -> void:
	assert(_cells.has(cell) and creature in _cells[cell], "SpatialGrid: %s is not in its cell" % creature.name)
	_cells[cell].erase(creature)
	if _cells[cell].is_empty():
		_cells.erase(cell)
