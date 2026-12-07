extends GutTest
## Where the puzzle map's X goes: picked from the run's seed, near the middle
## but never on it, and never on the edge.

const TILE := 32.0


func test_the_same_seed_gives_the_same_place() -> void:
	assert_eq(PuzzlePicture.cross_place(7, TILE), PuzzlePicture.cross_place(7, TILE))


func test_seeds_spread_the_x_near_the_middle_but_never_on_it() -> void:
	var places := {}
	var middle := Vector2(PuzzlePicture.SIZE) / 2.0
	var rules := JsonFile.feel("grail_puzzle")
	var low := Vector2(PuzzlePicture.SIZE) * float(rules["cross_min"])
	var high := Vector2(PuzzlePicture.SIZE) * float(rules["cross_max"])
	var sides := {}
	for run_seed in 200:
		var at := PuzzlePicture.cross_place(run_seed, TILE)
		places[at] = true
		var off := (at - middle).abs()
		assert_true(off.x >= low.x - 1.0 and off.y >= low.y - 1.0, "seed %d: %s is off the middle" % [run_seed, at])
		assert_true(off.x <= high.x + 1.0 and off.y <= high.y + 1.0, "seed %d: %s stays near it" % [run_seed, at])
		sides[(at - middle).sign()] = true
	assert_gt(places.size(), 150, "nearly every seed puts it somewhere else")
	assert_eq(sides.size(), 4, "every side of the middle comes up")


func test_the_x_keeps_off_the_edges() -> void:
	var margin := TILE * PuzzlePicture.CROSS_MARGIN_TILES
	for run_seed in 500:
		var at := PuzzlePicture.cross_place(run_seed, TILE)
		assert_true(at.x >= margin and at.y >= margin
				and at.x <= PuzzlePicture.SIZE.x - margin and at.y <= PuzzlePicture.SIZE.y - margin,
				"seed %d: %s stays %s pixels in" % [run_seed, at, margin])
