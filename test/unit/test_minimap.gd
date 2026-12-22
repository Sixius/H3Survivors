extends GutTest
## The minimap: what it shows of a run's map and where.

var map: WorldMap
var hero: Node2D
var minimap: Minimap


func before_all() -> void:
	map = WorldMap.new()
	map.generate(5, "dirt")


func before_each() -> void:
	hero = autofree(Node2D.new())
	minimap = Minimap.new()
	minimap.size = Vector2(144, 144)
	add_child_autofree(minimap)
	minimap.setup(map, hero, null, Vector2.ZERO, Callable(), Callable())


func test_land_starts_unseen_but_for_around_the_hero() -> void:
	var middle := map.cell_at(Vector2.ZERO)
	assert_true(minimap.is_explored(middle), "the Hero's own tile is seen")
	assert_false(minimap.is_explored(Vector2i(0, 0)), "a far corner is not")
	assert_lt(minimap.explored_count(), map.size * map.size / 4)


func test_riding_away_shows_more_land() -> void:
	var before := minimap.explored_count()
	hero.position = map.middle_of(Vector2i(2, 2))
	minimap.refresh()
	assert_true(minimap.is_explored(Vector2i(2, 2)))
	assert_gt(minimap.explored_count(), before)
	assert_false(minimap.explore(Rect2i(2, 2, 1, 1)), "a seen tile is not new")


func test_tiles_take_their_terrains_colours() -> void:
	var rules := JsonFile.feel("minimap")
	var open := map.cell_at(Vector2.ZERO)
	assert_eq(minimap.tile_color(open), Color(rules["terrain"]["dirt"][0] as String), "open dirt")
	var castle_tiles := 0
	for cell in _cells():
		var cover := map.cover_of(cell)
		if map.has_siege() and map.siege.has_point(cell):
			castle_tiles += 1
			assert_eq(minimap.tile_color(cell), Color(rules["colors"]["castle"] as String), "the castle's %s" % cell)
			continue
		if cover == "lake":
			assert_eq(minimap.tile_color(cell), Color(rules["colors"]["water"] as String))
		elif not cover.is_empty():
			var pair: Array = rules["terrain"][map.terrain_of(cell)]
			assert_eq(minimap.tile_color(cell), Color(pair[1] as String), "covered %s" % cell)
	assert_gt(castle_tiles, 0, "this map has a castle")


func test_world_points_and_minimap_points_match() -> void:
	assert_eq(minimap.to_minimap(map.bounds.position), Vector2.ZERO)
	assert_eq(minimap.to_minimap(map.bounds.end), Vector2(144, 144))
	assert_eq(minimap.to_world(Vector2(72, 72)), map.bounds.get_center())


# Every tile of the map.
func _cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for x in map.size:
		for y in map.size:
			cells.append(Vector2i(x, y))
	return cells


func test_looking_at_unseen_land_shows_it_under_the_shroud() -> void:
	var camera := Camera2D.new()
	hero.add_child(camera)
	add_child(hero)
	var shroud: Shroud = add_child_autofree(Shroud.new())
	shroud.setup(map, 4)
	minimap.setup(map, hero, camera, Vector2.ZERO, Callable(), Callable())
	minimap.shroud = shroud
	assert_false(shroud.visible, "none while riding")
	minimap._start_peek(Vector2.ZERO)
	assert_true(minimap.is_peeking())
	assert_eq(camera.position, map.bounds.position - hero.global_position, "the unseen corner is looked at")
	assert_false(minimap.is_explored(Vector2i.ZERO), "looking there does not uncover it")
	assert_true(shroud.visible)
	var middle := map.cell_at(Vector2.ZERO)
	assert_eq(shroud._image.get_pixelv(middle).r, 0.0, "seen land is clear")
	assert_eq(shroud._image.get_pixelv(Vector2i.ZERO).r, 1.0, "unseen land is black")
	minimap._end_peek()
	assert_false(shroud.visible)
	assert_eq(camera.position, Vector2.ZERO)
	remove_child(hero)


func test_the_shroud_has_a_tile_for_every_edge() -> void:
	for bits in 256:
		assert_false(Shroud.tiles_for(bits).is_empty(), "a tile for the seen neighbours %d" % bits)
	assert_eq(Shroud.tiles_for(TerrainEdges.R), [Vector2i(2, 0), Vector2i(3, 0)] as Array[Vector2i], "open to the right")
	assert_eq(Shroud.tiles_for(TerrainEdges.L | TerrainEdges.TL), [Vector2i(2, 1), Vector2i(3, 1)] as Array[Vector2i],
			"mirrored; the corner goes with its side")
