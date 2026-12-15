extends GutTest
## What the editor's "Enabled in H3S" boxes switch off (tools/content_switches.py)
## stays out of the game: artifacts (not_offered) and creature abilities (off).


func after_each() -> void:
	JsonFile.forget()
	AllyAbilities.reset()
	EnemyAbilities.reset()


func test_an_artifact_switched_off_is_not_found() -> void:
	var treasures := ArtifactManager.all().filter(func(a: Dictionary) -> bool: return a["class"] == "treasure")
	for artifact: Dictionary in treasures:
		artifact["not_offered"] = true
	assert_eq(ArtifactManager.new().pick("treasure"), "")
	treasures[0].erase("not_offered")
	treasures[0]["status"] = ArtifactManager.WORKING
	assert_eq(ArtifactManager.new().pick("treasure"), treasures[0]["id"])


func test_a_combination_artifact_switched_off_is_not_forged() -> void:
	var whole := ArtifactManager.find("angelic_alliance")
	var owned := {}
	for part: String in whole["parts"]:
		owned[part] = 1
	whole.erase("not_offered")
	assert_true(ArtifactManager.can_forge("angelic_alliance", owned))
	whole["not_offered"] = true
	assert_false(ArtifactManager.can_forge("angelic_alliance", owned))
	assert_true(ArtifactManager.is_working("angelic_alliance"), "one already owned can still be worn")


func test_an_ability_switched_off_leaves_that_side_only() -> void:
	for side: Dictionary in [AllyAbilities.entry("curse"), EnemyAbilities.entry("curse")]:
		side.erase("off")
	AllyAbilities.reset()
	assert_has(AllyAbilities.of("dread_knight"), "curse")
	AllyAbilities.entry("curse")["off"] = true
	AllyAbilities.reset()
	assert_does_not_have(AllyAbilities.of("dread_knight"), "curse")
	assert_has(EnemyAbilities.of("dread_knight"), "curse")
