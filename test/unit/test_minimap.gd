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
