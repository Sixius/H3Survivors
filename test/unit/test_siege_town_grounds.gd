extends GutTest
## Every town's castle in siege.json, built on a map: sealed with all shut, each
## gate and section alone a way in, the keep's door reached from a gate, and a
## drawbridge over the moat where the town has one. Catches a gate box or a
## kitbashed wall that leaves a hole or a sealed section. A town whose art is
## not imported is skipped.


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
