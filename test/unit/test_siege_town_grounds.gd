extends GutTest
## Every town's castle in siege.json, built on a map: sealed with all shut, each
## gate and section alone a way in, the keep's door reached from a gate, and a
## drawbridge over the moat where the town has one. Catches a gate box or a
## kitbashed wall that leaves a hole or a sealed section. A town whose art is
## not imported is skipped.


## How far above the keep's lowest pixel a real foot column ends at most (Fortress's 60).
const TALLEST_FOOT := 60.0
## Room kept beside the keep's foot, at least this many battlefield pixels.
const ROOM_BESIDE := 16.0


func after_each() -> void:
	SiegeRules.town_choice = ""


func test_each_towns_castle_is_sealed_and_each_section_opens_it() -> void:
	var built := 0
	for town in SiegeRules.towns():
		if not AssetDB.has_texture("ui/siege/%s/keep" % town):
			continue
		built += 1
		SiegeRules.town_choice = town
		var rules := SiegeRules.read()
		var map := WorldMap.new()
		map.generate(5, "dirt")
		var castle: SiegeCastle = autofree(SiegeCastle.new())
		var units: Node2D = autofree(Node2D.new())
		castle.setup(map, units)
		var ground: SiegeGround = map.siege_ground
		var frame: Array = rules["frame"]
		var outside := map.siege_point(Vector2(frame[0] - 60.0, frame[1] + frame[3] / 2.0))
		var inside: Array = rules["inside"]
		var courtyard := map.siege_point(Vector2(inside[0], inside[1]))
		var door: Array = rules["garrison"]["door"]
		var home := ground.nearest_open(map.siege_point(Vector2(door[0], door[1])))

		assert_true(ground.is_inside(courtyard), town + ": the courtyard is inside")
		assert_true(ground.is_inside(home), town + ": the keep's door is inside")
		assert_false(ground.can_reach(outside, courtyard), town + ": sealed")
		assert_eq(ground.sections.size(), 10, town + ": gate and four sections, west and east")
		for section in ground.sections:
			ground.set_open(section, true)
			assert_true(ground.can_reach(outside, courtyard), "%s: %s lets in" % [town, section])
			assert_true(ground.can_reach(outside, home), "%s: the door is reached through %s" % [town, section])
			ground.set_open(section, false)
		for gate: Array in rules["gates"]:
			var road_end := map.siege_point(Vector2(gate[0], gate[1]))
			assert_false(ground.is_blocked(road_end), town + ": the road ends on open ground")
			assert_false(ground.is_inside(road_end), town + ": the road ends outside the walls")

		_check_behind_the_keep(town, ground, map, rules)
		_check_keep_sorts_by_its_foot(town, castle)
		_check_room_beside_the_keep(town, castle, ground, map, rules)
		_check_bridges(town, castle)
		if rules["pieces"].any(func(piece: Dictionary) -> bool: return piece.get("moat", false)):
			var bridged := 0
			var wet := 0
			for i in ground._moat.size():
				if ground._moat[i] == 1:
					wet += 1
					if ground._bridge[i] != 0:
						bridged += 1
			assert_gt(wet, 0, town + ": the moat is on the ground grid")
			assert_gt(bridged, 0, town + ": a drawbridge lies over the moat")
	if built == 0:
		pending("needs the castles' art imported")


# Every strip of the keep sorts by a foot on the ground, its overhanging
# battlement too: a creature behind the tower isn't drawn over some strips only.
func _check_keep_sorts_by_its_foot(town: String, castle: SiegeCastle) -> void:
	var highest := INF
	var lowest := -INF
	for strip: Dictionary in castle._group_laid[castle._keep_group]:
		highest = minf(highest, strip["foot"])
		lowest = maxf(lowest, strip["foot"])
	assert_lte(lowest - highest, TALLEST_FOOT, town + ": every strip of the keep sorts by its foot")


# The keep blocks a little to the left and right of its foot too, so a wide
# creature beside it doesn't stand half inside its picture.
func _check_room_beside_the_keep(town: String, castle: SiegeCastle, ground: SiegeGround, map: WorldMap, rules: Dictionary) -> void:
	var bare_rules := rules.duplicate(true)
	bare_rules["ground"]["base_only"]["side_margin"] = 0
	var pieces := castle._with_mirrored(bare_rules["pieces"], bare_rules["mirror_x"])
	for piece in pieces:
		piece["image"] = AssetDB.get_texture(piece["art"]).get_image()
	var bare := SiegeGround.new()
	bare.build(map, bare_rules, pieces)
	var box := castle.keep_box()
	var foot := 0
	var tight := 0
	for y in range(int(box.end.y) - 60, int(box.end.y), 8):
		for x in range(int(box.position.x), int(box.end.x), 8):
			var at := map.siege_point(Vector2(x, y))
			if not bare.is_blocked(at):
				continue
			foot += 1
			for side: float in [-ROOM_BESIDE, ROOM_BESIDE]:
				if not ground.is_blocked(at + Vector2(side, 0.0)):
					tight += 1
	assert_gt(foot, 0, town + ": the keep has a foot")
	assert_eq(tight, 0, town + ": room is kept beside the keep's foot")


# The keep blocks at its foot only: the courtyard behind its tower is open, with
# no wall standing where the battlement is wider than the foot.
func _check_behind_the_keep(town: String, ground: SiegeGround, map: WorldMap, rules: Dictionary) -> void:
	var base: Dictionary = rules["ground"]["base_only"]
	var top := INF
	var lowest := -INF
	var left := INF
	for piece: Dictionary in rules["pieces"]:
		if piece.get("group", "") != "keep":
			continue
		var used := AssetDB.get_texture(piece["art"]).get_image().get_used_rect()
		top = minf(top, float(piece["at"][1]) + used.position.y)
		left = minf(left, float(piece["at"][0]) + used.position.x)
		lowest = maxf(lowest, float(piece["at"][1]) + used.end.y)
	var right := float(rules["mirror_x"]) * 2.0 - left
	var foot := lowest - float(base["depth"]) - TALLEST_FOOT - ground.cell
	var blocked := 0
	for y in range(int(maxf(top, foot - 100.0)), int(foot), 4):
		for x in range(int(left), int(right), 4):
			if ground.is_blocked(map.siege_point(Vector2(x, y))):
				blocked += 1
	assert_eq(blocked, 0, town + ": the ground behind the keep's tower is open")


# Each gate's bridge swings for a moment, then its chain hangs over it; a shut
# or broken gate has none.
func _check_bridges(town: String, castle: SiegeCastle) -> void:
	assert_eq(castle._chains.size(), 2, town + ": a chain at each gate")
	for gate: String in castle._chains:
		var chain: Sprite2D = castle._chains[gate]
		assert_false(chain.visible, "%s: %s shut" % [town, gate])
		castle.set_open(gate, true)
		assert_true(castle._swinging.has(gate), "%s: %s on its way" % [town, gate])
		assert_false(chain.visible)
		GameClock._elapsed += 1.0
		castle._process(0.0)
		assert_false(castle._swinging.has(gate))
		assert_true(chain.visible, "%s: %s down" % [town, gate])
		castle.set_state(gate, SiegeCastle.DESTROYED)
		assert_false(chain.visible, "%s: %s broken" % [town, gate])
		castle.set_state(gate, SiegeCastle.INTACT)
		assert_false(chain.visible, "%s: %s mended and shut" % [town, gate])
