extends GutTest
## What a run's map is made of.

var map: WorldMap


func before_all() -> void:
	map = WorldMap.new()
	map.generate(5, "dirt")


func test_the_same_seed_makes_the_same_map() -> void:
	var again := WorldMap.new()
	again.generate(5, "dirt")
	assert_eq(again.scenery, map.scenery)
	var different := 0
	for cell in _cells():
		if again.terrain_of(cell) != map.terrain_of(cell) or again.road_of(cell) != map.road_of(cell):
			different += 1
	assert_eq(different, 0)


func test_the_hero_starts_on_their_own_ground_clear_of_scenery() -> void:
	var middle := map.cell_at(Vector2.ZERO)
	assert_eq(map.terrain_of(middle), "dirt")
	assert_eq(map.cover_of(middle), "")
	assert_eq(map.road_of(middle), "cobble")


func test_roads_are_one_network_and_stay_clear() -> void:
	var roads: Array[Vector2i] = []
	for cell in _cells():
		if not map.road_of(cell).is_empty():
			roads.append(cell)
			assert_eq(map.cover_of(cell), "", "scenery on the road at %s" % cell)
	var reached := {map.cell_at(Vector2.ZERO): true}
	var waiting: Array = reached.keys()
	while not waiting.is_empty():
		var cell: Vector2i = waiting.pop_back()
		for side: Vector2i in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			if not reached.has(cell + side) and not map.road_of(cell + side).is_empty():
				reached[cell + side] = true
				waiting.append(cell + side)
	assert_gt(roads.size(), map.size)
	assert_eq(reached.size(), roads.size())


func test_roads_speed_and_scenery_slows() -> void:
	var found: Dictionary = {}
	for cell in _cells():
		var factor := map.speed_factor(map.middle_of(cell))
		var kind := "road" if not map.road_of(cell).is_empty() else map.cover_of(cell)
		found[kind] = found.get(kind, 0) + 1
		match kind:
			"road": assert_gt(factor, 1.0)
			"": assert_eq(factor, 1.0)
			_: assert_between(factor, 0.1, 0.99)
	assert_gt(found.get("forest", 0), 2000)
	assert_gt(found.get("mountain", 0), 1000)


func test_scenery_pieces_cover_their_own_kind() -> void:
	var rules: Dictionary = JsonFile.load_field(WorldMap.BALANCE_PATH, "map")
	assert_gt(map.scenery.size(), 500)
	for piece: Dictionary in map.scenery:
		var rect: Rect2i = piece["rect"]
		assert_true(rules["scenery"]["speed"].has(piece["kind"]), "kind %s" % piece["kind"])
		var covered := 0
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				if map.cover_of(Vector2i(x, y)) == piece["kind"]:
					covered += 1
		assert_gt(covered, 0, "%s at %s covers nothing of its own" % [piece["id"], rect])


func test_mountains_surround_the_map_and_slow_by_nine_tenths() -> void:
	var rules: Dictionary = JsonFile.load_field(WorldMap.BALANCE_PATH, "map")
	var outside := map.bounds.position - Vector2.ONE * map.tile
	assert_almost_eq(map.speed_factor(outside), 0.1, 0.001)
	var farthest := map.clamp_to_edge(map.bounds.position - Vector2.ONE * 10000.0)
	assert_eq(farthest, map.bounds.position - Vector2.ONE * float(rules["edge"]["depth"]) * map.tile)
	map.lay_edge(8)
	assert_gt(map.edge_scenery.size(), map.size)
	var on_the_map := 0
	for piece: Dictionary in map.edge_scenery:
		var rect: Rect2i = piece["rect"]
		assert_eq(piece["kind"], "mountain")
		# A picture's bottom right corner is its tiles', so none lies wholly inside.
		if Rect2i(Vector2i.ZERO, Vector2i.ONE * map.size).encloses(rect):
			on_the_map += 1
	assert_eq(on_the_map, 0)


func test_points_are_kept_on_the_map() -> void:
	var beyond := map.bounds.end + Vector2.ONE * 100.0
	assert_true(map.bounds.has_point(map.clamp_inside(beyond, 8.0)))
	assert_true(map.bounds.has_point(map.mirror_inside(beyond, map.bounds.end - Vector2.ONE * 200.0)))


func test_the_castle_lies_far_out_on_cleared_grass_with_a_road_to_each_gate() -> void:
	assert_true(map.has_siege())
	var rules := JsonFile.load_dict(WorldMap.SIEGE_PATH)
	var start := map.cell_at(Vector2.ZERO)
	var distance: Array = rules["distance"]
	var far := Vector2(map.siege.get_center() - start).length() / (map.size / 2.0)
	assert_between(far, distance[0] - 0.1, distance[1] + 0.1)
	var gates := map.siege_gates()
	assert_eq(gates.size(), 2)
	assert_lt(gates[0].x, map.siege.get_center().x, "a gate on the west")
	assert_gt(gates[1].x, map.siege.get_center().x, "a gate on the east")
	for gate in gates:
		assert_true(map.siege.grow(1).has_point(gate), "the gate is at the castle")
		assert_eq(map.road_of(gate), rules["road"])
	var rows := gates.map(func(gate: Vector2i) -> int: return gate.y)
	for cell in _cells():
		if not map.in_siege(cell):
			continue
		assert_eq(map.cover_of(cell), "", "scenery in the castle's patch at %s" % cell)
		assert_eq(map.terrain_of(cell), "grass")
		# Only the roads to the gates run into the patch, and not through the castle.
		if not map.road_of(cell).is_empty():
			assert_true(cell.y in rows and (cell.x <= gates[0].x or cell.x >= gates[1].x),
					"a road through the castle at %s" % cell)


func test_catapult_sites_lie_on_cleared_grass_three_a_side() -> void:
	var sites := map.catapult_sites()
	assert_eq(sites.size(), 6)
	var middle := map.siege_point(Vector2(JsonFile.load_dict(WorldMap.SIEGE_PATH)["mirror_x"], 0.0)).x
	for i in sites.size():
		var cell := map.cell_at(sites[i])
		assert_true(map.in_siege(cell), "site %d on the cleared patch" % i)
		assert_eq(map.cover_of(cell), "", "no scenery on site %d" % i)
		assert_eq(sites[i].x < middle, i < 3, "sites 0 to 2 west, 3 to 5 east")


func test_the_castle_spot_is_the_same_for_the_same_seed_and_differs_by_seed() -> void:
	var again := WorldMap.new()
	again.generate(5, "dirt")
	assert_eq(again.siege, map.siege)
	var other := WorldMap.new()
	other.generate(6, "dirt")
	assert_ne(other.siege, map.siege)


# Every tile of the map, row by row.
func _cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for y in map.size:
		for x in map.size:
			cells.append(Vector2i(x, y))
	return cells


func test_every_tile_has_a_homm3_edge_tile_outside_the_castle() -> void:
	var keep := map.siege.grow(1) if map.has_siege() else Rect2i()
	var left := 0
	for cell in _cells():
		if not keep.has_point(cell) and TerrainEdges.shape(map.foreign_around(cell))[0] == TerrainEdges.INVALID:
			left += 1
	assert_eq(left, 0)


func test_edge_shapes_and_their_mirrors() -> void:
	var edges := TerrainEdges
	assert_eq(edges.shape(0), [edges.PLAIN, false, false])
	assert_eq(edges.shape(edges.L | edges.TL | edges.BL), [edges.LEFT, false, false])
	assert_eq(edges.shape(edges.R), [edges.LEFT, true, false])
	assert_eq(edges.shape(edges.B | edges.BR), [edges.TOP, false, true])
	assert_eq(edges.shape(edges.T | edges.L | edges.TL), [edges.OUTER, false, false])
	assert_eq(edges.shape(edges.B | edges.R | edges.BR), [edges.OUTER, true, true])
	assert_eq(edges.shape(edges.TL), [edges.INNER, true, true])
	assert_eq(edges.shape(edges.TR | edges.BL), [edges.OPPOSITE, true, false])
	# A strip one tile wide, and an edge with a notch beside it.
	assert_eq(edges.shape(edges.L | edges.R)[0], edges.INVALID)
	assert_eq(edges.shape(edges.T | edges.BR)[0], edges.INVALID)


func test_sand_has_no_edges_and_dirt_frays_only_into_sand() -> void:
	var seen: Dictionary = {}
	for cell in _cells():
		var terrain := map.terrain_of(cell)
		if terrain == TerrainEdges.SAND:
			seen[terrain] = true
			assert_eq(map.foreign_around(cell), 0, "sand at %s" % cell)
		elif terrain == TerrainEdges.DIRT:
			seen[terrain] = true
			var sandy := 0
			for i in TerrainEdges.AROUND.size():
				if map.terrain_of(cell + TerrainEdges.AROUND[i]) == TerrainEdges.SAND:
					sandy |= 1 << i
			assert_eq(map.foreign_around(cell), sandy, "dirt at %s" % cell)
			assert_eq(map.border_points(cell).x, 0, "dirt at %s borders on dirt" % cell)
	assert_true(seen.has(TerrainEdges.DIRT), "dirt on the map")


# Seeds whose castle leaves sand meeting two other terrains beside it.
func test_edges_fray_into_sand_wherever_they_meet_it() -> void:
	var wrong := PackedStringArray()
	var both := 0
	for run_seed: int in [9, 11, 62]:
		var laid := WorldMap.new()
		laid.lay_ground(run_seed, "dirt")
		for y in laid.size:
			for x in laid.size:
				var cell := Vector2i(x, y)
				var foreign := laid.foreign_around(cell)
				if foreign == 0:
					continue
				var points := laid.border_points(cell)
				both += int(points.x != 0 and points.y != 0)
				for i in TerrainEdges.AROUND.size():
					var sandy := laid.terrain_of(cell + TerrainEdges.AROUND[i]) == TerrainEdges.SAND
					if sandy and points.y & (1 << i) == 0 or points.x & points.y != 0:
						wrong.append("%d: %s" % [run_seed, cell])
				# The tile to the right, of either terrain, has the same at the side they share.
				var right := cell + Vector2i.RIGHT
				if laid.terrain_of(cell) == TerrainEdges.DIRT or laid.foreign_around(right) == 0 \
						or laid.terrain_of(right) == TerrainEdges.DIRT:
					continue
				var beside := laid.border_points(right)
				for pair: Array in [[TerrainEdges.TR, TerrainEdges.TL], [TerrainEdges.R, TerrainEdges.L],
						[TerrainEdges.BR, TerrainEdges.BL]]:
					if (points.y & pair[0] != 0) != (beside.y & pair[1] != 0):
						wrong.append("%d: %s and %s" % [run_seed, cell, right])
	assert_eq(wrong.size(), 0, ", ".join(wrong.slice(0, 5)))
	assert_gt(both, 0, "tiles meeting dirt and sand")


func test_tiles_meeting_dirt_and_sand() -> void:
	var edges := TerrainEdges
	assert_eq(edges.mixed(edges.TL, edges.BR), ["opposite", false, false])
	assert_eq(edges.mixed(edges.L | edges.TL, edges.BL), ["side_sand_end", true, false])
	assert_eq(edges.mixed(edges.L | edges.BL, edges.T | edges.TL | edges.TR), ["outer_sand_floor", true, true])
	# Sand at both ends of a corner: not imported, so it is blended.
	assert_eq(edges.mixed(edges.R | edges.B | edges.BR, edges.TR | edges.BL)[0], edges.PLAIN)
	assert_eq(edges.sand_shares(edges.R | edges.B | edges.BR, edges.TR | edges.BL),
			PackedFloat32Array([1.0, 0.0, 0.0, 1.0, 0.0, 1.0, 0.0, 1.0]))
	var frames: Dictionary = JsonFile.load_field(TerrainGround.FEEL_PATH, "ground")["mixed_edge_frames"]
	assert_eq(frames.keys(), edges.MIXED.keys(), "feel.json has a frame for each")


func test_things_are_laid_beside_a_road_never_on_it() -> void:
	var tried := 0
	for cell in _cells():
		if map.road_of(cell).is_empty():
			continue
		tried += 1
		var spot := map.open_spot(map.middle_of(cell))
		var landed := map.cell_at(spot)
		assert_eq(map.road_of(landed), "", "laid on the road at %s" % cell)
		assert_eq(map.cover_of(landed), "", "laid on scenery by the road at %s" % cell)
		if tried >= 60:
			break
	assert_gt(tried, 0)


func test_nothing_is_laid_inside_the_enemy_castle() -> void:
	var before := map.siege
	map.siege = Rect2i(map.cell_at(Vector2.ZERO) - Vector2i(4, 3), Vector2i(8, 6))
	var landed := map.cell_at(map.open_spot(map.middle_of(map.siege.get_center())))
	assert_false(map.siege.grow(1).has_point(landed), "laid at %s, in the castle at %s" % [landed, map.siege])
	map.siege = before
