extends GutTest
## SpatialGrid's search for the creatures that crowd one another, against the
## plain in_radius() it stands in for: the same ones, in the same order, since
## the order decides how a seed's game goes.

const CREATURE := preload("res://scenes/creature.tscn")
const SPACING := 1.5


# Still creatures scattered over a square this wide, every fifth in the air.
func _crowd(count: int, width: float) -> Array[Creature]:
	var roll := RandomNumberGenerator.new()
	roll.seed = 7
	var crowd: Array[Creature] = []
	for i in count:
		var creature: Creature = add_child_autofree(CREATURE.instantiate())
		creature.position = Vector2(roll.randf(), roll.randf()) * width
		creature.setup("skeleton", 10.0, roll.randf_range(6.0, 20.0))
		creature.set_airborne(i % 5 == 0)
		crowd.append(creature)
	return crowd


# Those of in_radius() that creature and its neighbour are too near for.
func _expected(creature: Creature) -> Array[Creature]:
	var near: Array[Creature] = []
	for other in SpatialGrid.in_radius(creature.position, (creature.radius + SpatialGrid.max_radius()) * SPACING):
		var room := (creature.radius + other.radius) * SPACING
		if other != creature and other.airborne == creature.airborne \
				and creature.position.distance_squared_to(other.position) <= room * room * 1.001:
			near.append(other)
	return near


func _check(crowd: Array[Creature]) -> void:
	var found := 0
	var wrong := 0
	for creature in crowd:
		var near := SpatialGrid.crowding(creature, SPACING)
		found += near.size()
		wrong += int(near != _expected(creature))
	assert_eq(wrong, 0, "the same neighbours in the same order")
	assert_gt(found, 0, "and there were some")


func test_crowding_in_a_wide_crowd() -> void:
	_check(_crowd(120, 900.0))


func test_crowding_with_few_cells_in_use() -> void:
	_check(_crowd(12, 60.0))
