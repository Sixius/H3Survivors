extends GutTest
## What the enemy castle's walls and moat do to movement. Needs the castle's art
## imported; without it the castle blocks nothing and these are pending.

const KEEP_ART := "ui/siege/castle/keep"

var map: WorldMap
var ground: SiegeGround
var rules: Dictionary
## A spot outside the walls, west of the moat, and one in the courtyard.
var outside: Vector2
var courtyard: Vector2


func before_all() -> void:
	if not AssetDB.has_texture(KEEP_ART):
		return
	map = WorldMap.new()
	map.generate(5, "dirt")
	var castle: SiegeCastle = autofree(SiegeCastle.new())
	var units: Node2D = autofree(Node2D.new())
	castle.setup(map, units)
	ground = map.siege_ground
	rules = JsonFile.load_dict(SiegeCastle.PATH)
	var frame: Array = rules["frame"]
	outside = map.siege_point(Vector2(frame[0] - 60.0, frame[1] + frame[3] / 2.0))
	var inside: Array = rules["inside"]
	courtyard = map.siege_point(Vector2(inside[0], inside[1]))


func before_each() -> void:
	if ground == null:
		pending("needs the castle's art imported")
		return
	for section in ground.sections:
		ground.set_open(section, false)


func test_the_sealed_castle_has_no_way_in() -> void:
	if ground == null:
		return
	assert_true(ground.is_inside(courtyard))
	assert_false(ground.is_inside(outside))
	assert_false(ground.can_reach(outside, courtyard))
	assert_false(ground.can_reach(courtyard, outside))


func test_each_gate_and_each_section_alone_is_a_way_in() -> void:
	if ground == null:
		return
	assert_eq(ground.sections.size(), 10, "gate and four sections, west and east")
	for section in ground.sections:
		ground.set_open(section, true)
		assert_true(ground.can_reach(outside, courtyard), section + " lets in")
		ground.set_open(section, false)
		assert_false(ground.can_reach(outside, courtyard), section + " shut again")


func test_sliding_never_enters_a_wall() -> void:
	if ground == null:
		return
	for start: Vector2 in [outside, courtyard]:
		for turn in 16:
			var at: Vector2 = start
			var way := Vector2.from_angle(TAU * turn / 16.0)
			for step in 200:
				at = ground.slide(at, at + way * 3.0)
				assert_false(ground.is_blocked(at))
				if ground.is_blocked(at):
					return


func test_an_enemy_hops_into_the_courtyard_and_out_again() -> void:
	if ground == null:
		return
	var foot := outside
	var inward := outside.direction_to(courtyard)
	while not ground.is_blocked(foot + inward * ground.cell):
		foot += inward * ground.cell / 2.0
	var landing := ground.hop_target(foot, inward)
	assert_ne(landing, Vector2.INF)
	assert_true(ground.is_inside(landing), "lands inside the walls")
	var back := ground.hop_target(landing, -inward)
	assert_true(back == Vector2.INF or not ground.is_inside(back))


func test_nothing_is_pushed_inside_the_walls_to_spawn() -> void:
	if ground == null:
		return
	var moved := ground.outside_point(courtyard)
	assert_false(ground.is_inside(moved))
	assert_false(ground.is_blocked(moved))
	assert_eq(ground.outside_point(outside), outside)


func test_the_road_over_the_moat_is_wet_until_its_gate_opens() -> void:
	if ground == null:
		return
	var bridged := Vector2.INF
	for y in ground._rows:
		for x in ground._columns:
			var i := y * ground._columns + x
			if ground._moat[i] == 1 and ground._bridge[i] != 0 and bridged == Vector2.INF:
				bridged = ground._middle_of(Vector2i(x, y))
	assert_ne(bridged, Vector2.INF, "a drawbridge lies over the moat")
	assert_true(ground.is_moat(bridged))
	for side: String in ["west", "east"]:
		ground.set_open("gate_" + side, true)
	assert_false(ground.is_moat(bridged))


func test_the_way_round_counts_the_moat_as_longer() -> void:
	if ground == null:
		return
	var wet := Vector2.INF
	for y in ground._rows:
		for x in ground._columns:
			var i := y * ground._columns + x
			if wet == Vector2.INF and ground._moat[i] == 1 and ground._blocked[i] == 0 \
					and ground._bridge[i] == 0:
				wet = ground._middle_of(Vector2i(x, y))
	assert_ne(wet, Vector2.INF, "open moat water")
	var cost: Variant = ground.rules.get("moat_cost")
	ground.rules["moat_cost"] = 1.0
	ground._field.dirty = true
	var plain := ground.steps_to(wet, outside)
	ground.rules["moat_cost"] = 3.0
	ground._field.dirty = true
	var averse := ground.steps_to(wet, outside)
	if cost == null:
		ground.rules.erase("moat_cost")
	else:
		ground.rules["moat_cost"] = cost
	ground._field.dirty = true
	assert_lt(plain, SiegeGround.UNREACHED, "the moat is reached from outside")
	assert_gt(averse, plain)


func test_posts_inside_the_walls_lie_inside() -> void:
	if ground == null:
		return
	var everywhere := ground.inside_points()
	var by_walls := ground.inside_points(2)
	assert_gt(by_walls.size(), 0)
	assert_lt(by_walls.size(), everywhere.size(), "only some lie by the walls")
	for point in everywhere:
		assert_true(ground.is_inside(point))
		if not ground.is_inside(point):
			return


# The garrison never climbs, so following the field must get anyone out of the
# courtyard through an open gate, past the keep's flat faces, and back home.
func test_walking_by_the_field_leaves_the_courtyard_and_comes_home() -> void:
	if ground == null:
		return
	ground.set_open("gate_west", true)
	var points := ground.inside_points()
	var door: Array = rules["garrison"]["door"]
	var home := ground.nearest_open(map.siege_point(Vector2(door[0], door[1])))
	for i in range(0, points.size(), 40):
		var at := _walk(points[i], outside, false)
		assert_false(ground.is_inside(at), "out from %s" % points[i])
		if ground.is_inside(at):
			return
		at = _walk(at, home, true)
		assert_lt(at.distance_to(home), ground.cell * 2.0, "back from %s" % points[i])
		if at.distance_to(home) >= ground.cell * 2.0:
			return


# Steers and slides in 4-pixel steps until it is near goal.
func _walk(from: Vector2, goal: Vector2, homeward: bool) -> Vector2:
	var at := from
	for step in 900:
		if at.distance_to(goal) < ground.cell:
			break
		var way := ground.steer(at, goal, at.direction_to(goal), homeward)
		at = ground.slide(at, at + way * 4.0)
	return at


# A moving Hero's new way is worked out a share a frame, so no frame waits for
# all of it (the siege stuttered).
func test_a_new_way_is_laid_in_shares_while_the_old_one_serves() -> void:
	if ground == null:
		return
	ground.set_open("gate_west", true)
	var field := ground._lay(outside, false)
	assert_false(field.laying, "after a gate changed it is laid at once")
	var old_goal := field.goal
	var target := ground._cell_at(courtyard)
	ground._begin(field, target)
	ground._advance(field, 200)
	assert_true(field.laying)
	assert_eq(field.goal, old_goal, "the old way serves meanwhile")
	var shares := 1
	while field.laying and shares < 1000:
		ground._advance(field, 200)
		shares += 1
	assert_gt(shares, 3, "it took several shares")
	assert_eq(field.goal, target)
	var in_shares := field.distance
	ground._begin(field, target)
	ground._advance(field, 0)
	assert_eq(field.distance, in_shares, "the same way as one laid at once")


func test_a_berserk_creature_does_not_walk_through_the_walls() -> void:
	if ground == null:
		return
	var hero: Hero = add_child_autofree(preload("res://scenes/hero.tscn").instantiate())
	hero.setup(HeroData.find("sandro"))
	hero.set_process(false)
	hero.spellbook.set_process(false)
	hero.map = map
	hero.position = outside + Vector2(-600, 0)
	var foes: Array[Creature] = []
	for at: Vector2 in [courtyard, outside]:
		var foe: Creature = add_child_autofree(preload("res://scenes/creature.tscn").instantiate())
		foe.launch(EnemyFactory.create(ContentFilter.creatures("castle")[0]), hero, null)
		foe.set_process(false)
		foe.move_to(at)
		foes.append(foe)
	foes[0].go_berserk(60.0, 2000.0)
	for i in 1200:
		foes[0].behavior.rampage(foes[0], 1.0 / 60.0)
		if ground.is_blocked(foes[0].position) or not ground.is_inside(foes[0].position):
			break
	assert_ne(foes[0].position, courtyard, "it set out")
	assert_true(ground.is_inside(foes[0].position), "still inside the sealed walls")
