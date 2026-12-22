extends GutTest
## Rivers on a run's map: where they run, their pieces, and the Rivers switch.

const SEEDS: Array[int] = [1, 2, 3, 4, 5]

var maps: Array[WorldMap] = []
var rules: Dictionary


func before_all() -> void:
	rules = JsonFile.load_field(WorldMap.BALANCE_PATH, "map")["rivers"]
	for run_seed in SEEDS:
		var map := WorldMap.new()
		map.generate(run_seed, "grass")
		maps.append(map)


func after_each() -> void:
	Settings.rivers = true


func test_maps_have_rivers() -> void:
	var count := 0
	for map in maps:
		count += map.rivers.size()
	assert_gt(count, 0, "no river on any of %d maps" % maps.size())


func test_the_same_seed_lays_the_same_rivers() -> void:
	var again := WorldMap.new()
	again.generate(SEEDS[0], "grass")
	assert_eq(again.rivers, maps[0].rivers)


func test_each_river_is_its_terrains_own_kind_and_one_per_region() -> void:
	for map in maps:
		var regions := {}
		for river: Dictionary in map.rivers:
			var cells: Array = river["cells"]
			var region: int = map._region[cells[0].y * map.size + cells[0].x]
			assert_false(regions.has(region), "two rivers in region %d" % region)
			regions[region] = true
			for cell: Vector2i in cells:
				assert_eq(map.river_of(cell), river["kind"])
				assert_eq(rules["kinds"].get(map.terrain_of(cell)), river["kind"], "%s river on %s at %s" % [
						river["kind"], map.terrain_of(cell), cell])
				assert_eq(map._region[cell.y * map.size + cell.x], region, "river leaves its region at %s" % cell)


func test_a_river_runs_on_open_ground_between_ends_under_scenery() -> void:
	for map in maps:
		for river: Dictionary in map.rivers:
			var cells: Array = river["cells"]
			assert_between(cells.size(), int(rules["min_length"]), int(rules["max_length"]))
			assert_has(rules["end_covers"], map.cover_of(cells[0]), "start not hidden")
			assert_has(rules["end_covers"], map.cover_of(cells[-1]), "end not hidden")
			for i in range(1, cells.size() - 1):
				assert_eq(map.cover_of(cells[i]), "", "scenery on the river at %s" % cells[i])
				assert_false(map.in_siege(cells[i]))


func test_a_river_crosses_no_road_and_no_other_terrain() -> void:
	for map in maps:
		for river: Dictionary in map.rivers:
			for cell: Vector2i in river["cells"]:
				assert_eq(map.road_of(cell), "", "a river crosses a road at %s" % cell)
				for side: Vector2i in TerrainEdges.AROUND:
					assert_eq(map.terrain_of(cell + side), map.terrain_of(cell), "a river beside other terrain at %s" % cell)


func test_a_river_joins_only_along_itself() -> void:
	for map in maps:
		for river: Dictionary in map.rivers:
			var cells: Array = river["cells"]
			for i in cells.size():
				var joins := map.river_joins(cells[i])
				var expected := 0
				for other: int in [i - 1, i + 1]:
					if other >= 0 and other < cells.size():
						var side: Vector2i = cells[other] - cells[i]
						assert_eq(absi(side.x) + absi(side.y), 1, "river jumps at %s" % cells[i])
						expected |= WorldMap._side_bit(side)
				assert_eq(joins, expected, "joins at %s" % cells[i])


func test_rivers_slow_no_one_and_keep_the_grail_and_places_off() -> void:
	for map in maps:
		if map.grail_spot != WorldMap.NO_SPOT:
			assert_eq(map.river_of(map.grail_spot), "", "the Grail under a river")
		for river: Dictionary in map.rivers:
			var middle: Vector2i = river["cells"][river["cells"].size() / 2]
			var speed := map.speed_factor(map.middle_of(middle))
			var road := map.road_of(middle)
			assert_eq(speed, float(map._rules["roads"]["speed"][road]) if not road.is_empty() else 1.0)
			assert_ne(map.cell_at(map.open_spot(map.middle_of(middle))), middle, "a place on the river")


func test_every_join_has_a_piece_in_the_art() -> void:
	for joins in 16:
		var piece: Array = TerrainGround.RIVER_PIECES[joins]
		assert_between(int(piece[0]), 0, 12)
		assert_between(int(piece[0]) + int(piece[1]) - 1, 0, 12, "piece for joins %d past the art's 13 frames" % joins)


func test_rivers_switched_off_draw_nothing() -> void:
	var map := _map_with_river()
	if map == null:
		pending("no map with a river")
		return
	var ground := TerrainGround.new()
	add_child_autofree(ground)
	ground.show_map(map, 1)
	assert_gt(ground.drawn_river_tiles(), 0, "rivers on are drawn")
	Settings.rivers = false
	assert_eq(ground.drawn_river_tiles(), 0, "rivers off are not drawn")
	var fresh := TerrainGround.new()
	add_child_autofree(fresh)
	fresh.show_map(map, 1)
	assert_eq(fresh.drawn_river_tiles(), 0, "a map shown while rivers are off draws none")


func test_the_minimap_shows_rivers_only_while_switched_on() -> void:
	var map := _map_with_river()
	if map == null:
		pending("no map with a river")
		return
	var cells: Array = map.rivers[0]["cells"]
	var cell: Vector2i = cells[cells.size() / 2]
	var minimap := Minimap.new()
	add_child_autofree(minimap)
	minimap.setup(map, autofree(Node2D.new()), null, Vector2.ZERO, Callable(), Callable())
	minimap.explore(Rect2i(cell, Vector2i.ONE))
	var colors := JsonFile.feel("minimap")
	assert_eq(minimap.tile_color(cell), Color(colors["rivers"][map.river_of(cell)] as String))
	Settings.rivers = false
	var land: Array = colors["terrain"][map.terrain_of(cell)]
	assert_eq(minimap.tile_color(cell), Color(land[0] as String), "off: the land's own colour")


# The first of the test maps that has a river, null for none.
func _map_with_river() -> WorldMap:
	for map in maps:
		if not map.rivers.is_empty():
			return map
	return null


func test_less_white_snow_greys_snows_river_and_snows_own_scenery() -> void:
	if not AssetDB.has_texture("ui/river/icy_0") or not FileAccess.file_exists(AssetDB.imported_root() + WorldMap.CATALOG):
		pending("needs the rivers' and scenery's art imported")
		return
	var map := WorldMap.new()
	map.generate(1, "snow")
	var ground: TerrainGround = add_child_autofree(TerrainGround.new())
	ground.show_map(map, 1)
	var white := _brightness(ground._river_texture("icy_0"))
	var clear := _brightness(ground._river_texture("clear_0"))
	Settings.less_white_snow = true
	var greyed := _brightness(ground._river_texture("icy_0"))
	assert_lt(greyed, white * 0.95, "the icy river greys")
	assert_almost_eq(_brightness(ground._river_texture("clear_0")), clear, 0.001, "another river stays")
	var away := Vector2i.ZERO
	for x in map.size:
		if map.terrain_of(Vector2i(x, 0)) != "snow":
			away = Vector2i(x, 0)
			break
	assert_ne(map.terrain_of(away), "snow")
	assert_true(ground._is_snowy({"id": "ui/scenery/avlmtsn1", "rect": Rect2i(away, Vector2i.ONE)}),
			"a snowy mountain greys on other ground too")
	assert_false(ground._is_snowy({"id": "ui/scenery/other", "rect": Rect2i(away, Vector2i.ONE)}))
	Settings.less_white_snow = false


# The mean brightness of a picture's solid pixels.
func _brightness(art: Texture2D) -> float:
	var image := art.get_image()
	var sum := 0.0
	var count := 0
	for y in image.get_height():
		for x in image.get_width():
			var pixel := image.get_pixel(x, y)
			if pixel.a > 0.5:
				sum += pixel.get_luminance()
				count += 1
	return sum / maxi(count, 1)
