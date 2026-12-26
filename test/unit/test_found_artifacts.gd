extends GutTest
## ArtifactManager.found_lines: what the player is told of artifacts found
## together: those put on, then the rest with the Town's collection named once.


func test_one_put_on() -> void:
	assert_eq(ArtifactManager.found_lines(["centaurs_axe"], [], "castle"), PackedStringArray(["You found the Centaur's Axe"]))


func test_one_for_the_collection() -> void:
	assert_eq(ArtifactManager.found_lines([], ["centaurs_axe"], "castle"),
			PackedStringArray(["You found the Centaur's Axe. It goes to the Castle collection"]))


func test_several_name_the_collection_once() -> void:
	var lines := ArtifactManager.found_lines(["titans_gladius", "clover_of_fortune"],
			["centaurs_axe", "sword_of_hellfire", "greater_gnolls_flail"], "castle")
	assert_eq(lines, PackedStringArray(["You found the Titan's Gladius and the Clover of Fortune",
			"You found the Centaur's Axe, the Sword of Hellfire and the Greater Gnoll's Flail. They go to the Castle collection"]))
