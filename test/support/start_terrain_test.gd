extends GutTest
## The Hero starts on their own Town's native terrain. Whole maps are slow to
## make, so the Towns are shared out over PARTS test files, which run at the same
## time (tools/unit.ps1): test/unit/test_start_terrain_<part>.gd.

const PARTS := 3
const SEEDS := 12


# Checks every PARTS-th Town, from the part-th on (0 is the first).
func check_part(part: int) -> void:
	var towns := ContentFilter.towns()
	for i in range(part, towns.size(), PARTS):
		_check_town(towns[i])


# Passes, or fails at the first tile round a start that isn't native.
func _check_town(town: Dictionary) -> void:
	var home := ContentFilter.creatures(String(town["id"]))
	var native := "" if home.is_empty() else ContentFilter.native_terrain(home[0])
	if native.is_empty():
		pass_test("%s has no native terrain" % town["id"])
		return
	for run_seed in range(1, SEEDS + 1):
		var map := WorldMap.new()
		map.generate(run_seed, native)
		var start := map.cell_at(Vector2.ZERO)
		for y in range(-2, 3):
			for x in range(-2, 3):
				var cell := start + Vector2i(x, y)
				if map.terrain_of(cell) != native:
					fail_test("%s, seed %d: the start's tile %s is %s, not %s"
							% [town["id"], run_seed, cell, map.terrain_of(cell), native])
					return
	pass_test("%s starts on its own terrain" % town["id"])
