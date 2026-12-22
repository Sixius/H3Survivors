extends GutTest
## An artifact's lines: scenery reads as Pathfinding's does, the others as "who: how much".


func test_a_share_of_the_slowing() -> void:
	assert_eq(InfoCards._effect_line({"stat": "scenery_cut", "kind": "flat", "value": 0.5}),
			"Forests, mountains and other scenery: slow you 50% less")


func test_all_of_the_slowing() -> void:
	assert_eq(InfoCards._effect_line({"stat": "scenery_cut", "kind": "flat", "value": 1.0}),
			"Forests, mountains and other scenery: don't slow you")


func test_whom_it_helps_comes_before_how_much() -> void:
	assert_eq(InfoCards._effect_line({"stat": "ranged_damage_mult", "kind": "percent", "value": 0.1}),
			"Shooting creatures: +10% damage")
	assert_eq(InfoCards._effect_line({"stat": "damage_mult", "kind": "percent", "value": 0.5, "filter": {"school": "fire"}}),
			"Fire spells: +50% damage")
	assert_eq(InfoCards._effect_line({"stat": "spell_duration_mult", "kind": "percent", "value": 0.1}), "Spell duration: +10%")


func test_a_combination_names_its_parts_whole_and_its_skills_in_order() -> void:
	var lines := InfoCards.artifact_lines("power_of_the_dragon_father")
	var made_of := String(lines[0]).split("\n")
	assert_eq(made_of[0], "Made of:")
	for part: String in ArtifactManager.find("power_of_the_dragon_father")["parts"]:
		var name: String = ArtifactManager.find(part)["name"]
		assert_true(Array(made_of).any(func(line: String) -> bool: return name in line), "%s on one line" % name)
	var skills := lines.filter(func(line: String) -> bool: return line.begins_with("+"))
	assert_eq(skills.map(func(line: String) -> String: return line.get_slice(" ", 1)), ["Attack", "Defense", "Spell", "Knowledge"])
