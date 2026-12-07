extends GutTest
## ContentFilter: the nine Towns and each Town's creatures.


func after_each() -> void:
	ContentFilter.reload()


func test_the_nine_towns() -> void:
	assert_eq(_ids(ContentFilter.towns()), ["castle", "rampart", "tower", "inferno", "necropolis",
			"dungeon", "stronghold", "fortress", "conflux"])


func test_creatures_are_those_of_the_town() -> void:
	var creatures := ContentFilter.creatures("necropolis")
	assert_eq(creatures.size(), 14)
	assert_true(creatures.all(func(c: Dictionary) -> bool: return c["town"] == "necropolis"))


func test_an_unknown_town_has_no_creatures() -> void:
	assert_eq(ContentFilter.creatures("atlantis"), [])


func _ids(entries: Array) -> Array:
	return entries.map(func(entry: Dictionary) -> String: return entry["id"])
