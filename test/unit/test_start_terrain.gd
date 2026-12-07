extends GutTest
## The Hero starts on their own Town's native terrain.

const SEEDS := 12


func test_the_hero_starts_on_their_towns_native_terrain() -> void:
	for town: Dictionary in ContentFilter.towns():
		var home := ContentFilter.creatures(String(town["id"]))
		if home.is_empty():
			continue
		var native := ContentFilter.native_terrain(home[0])
		if native.is_empty():
			continue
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
	pass_test("every Town starts on its own terrain")
