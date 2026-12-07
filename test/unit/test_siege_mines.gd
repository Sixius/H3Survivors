extends GutTest
## Tower's land mines in front of its walls (SiegeMines). Needs Tower's castle
## art imported; without it the castle blocks nothing and these are pending.

const KEEP_ART := "ui/siege/tower/keep"

var map: WorldMap
var castle: SiegeCastle
var mines: SiegeMines
var units: Node2D
var rules: Dictionary


func before_all() -> void:
	if not AssetDB.has_texture(KEEP_ART):
		return
	SiegeRules.town_choice = "tower"
	map = WorldMap.new()
	map.generate(5, "dirt")
	castle = SiegeCastle.new()
	units = Node2D.new()
	castle.setup(map, units)
	rules = SiegeRules.read()
	# Made without a Hero the castle leaves its mines out; lay them here.
	mines = castle.mines
	add_child(castle)
	castle.add_child(mines)
	mines.setup(map, null, rules)
	SiegeRules.town_choice = ""


func after_all() -> void:
	if castle != null:
		castle.free()
		units.free()


func before_each() -> void:
	if mines == null:
		pending("needs Tower's castle art imported")
		return
	mines.lay()


func test_each_side_gets_its_count() -> void:
	if mines == null:
		return
	var count := int(rules["mines"]["count"])
	assert_eq(mines.laid(), count)
	assert_eq(mines.left("west"), count, "west side")
	assert_eq(mines.left("east"), count, "east side")


func test_mines_lie_outside_the_walls_and_apart() -> void:
	if mines == null:
		return
	var ground := map.siege_ground
	var points := mines.points()
	var spacing := float(rules["mines"]["spacing"]) * float(rules["scale"])
	for i in points.size():
		assert_false(ground.is_blocked(points[i]), "not under a wall")
		assert_false(ground.is_inside(points[i]), "not in the courtyard")
		for j in range(i + 1, points.size()):
			assert_gte(points[i].distance_to(points[j]), spacing - 0.01, "kept apart")


func test_no_mine_lies_at_a_gate() -> void:
	if mines == null:
		return
	var clear := float(rules["mines"]["gate_clear"])
	for spot in mines.spots():
		for gate: Array in rules["gates"]:
			assert_gte(spot.distance_to(Vector2(gate[0], gate[1])), clear)


func test_a_mine_blows_once_and_is_gone() -> void:
	if mines == null:
		return
	var before := mines.points().size()
	var index := mines.nearest(mines.points()[0])
	mines.set_off(index)
	assert_eq(mines.points().size(), before - 1)
	assert_eq(mines.left("west") + mines.left("east"), before - 1)


func test_without_a_hero_nothing_sets_them_off() -> void:
	if mines == null:
		return
	var before := mines.points().size()
	mines._process(0.1)
	assert_eq(mines.points().size(), before, "creatures walking over them don't count")


func test_castle_has_no_mines() -> void:
	if mines == null:
		return
	assert_false(SiegeRules.read("castle").has("mines"))
	assert_false(SiegeRules.read("necropolis").has("mines"))
