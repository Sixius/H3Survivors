extends GutTest
## An artifact's line about scenery reads as Pathfinding's does.


func test_a_share_of_the_slowing() -> void:
	assert_eq(InfoCards._effect_line({"stat": "scenery_cut", "kind": "flat", "value": 0.5}),
			"Forests, mountains and other scenery: slow you 50% less")


func test_all_of_the_slowing() -> void:
	assert_eq(InfoCards._effect_line({"stat": "scenery_cut", "kind": "flat", "value": 1.0}),
			"Forests, mountains and other scenery: don't slow you")
