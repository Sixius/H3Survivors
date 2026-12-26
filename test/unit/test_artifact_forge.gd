extends GutTest
## Ultimate Artifacts (ArtifactForge): Twinfacts and Quarterfacts forged from
## plain artifacts of one slot, each part working in full; one copy of each part
## and 1000 Gold a part are used up; no unforging, only trashing; and each
## artifact is worn only once in all, whatever it is in.

const TOWN := "castle"
const TOWNS: Array[String] = ["castle", "tower", "rampart", "necropolis", "inferno"]
const AXE := "centaurs_axe"
const SHARD := "blackshard_of_the_dead_knight"
const FLAIL := "greater_gnolls_flail"
const CLUB := "ogres_club_of_havoc"
const HELM := "skull_helmet"


func before_each() -> void:
	_clear()
	SaveData.add_resource("gold", 10000)
	_grail_buildings(2)
	for id: String in [AXE, SHARD, FLAIL, CLUB, HELM]:
		SaveData.add_artifact(TOWN, id)


func after_each() -> void:
	_clear()


# No artifacts, no buildings in the Towns and no Gold.
func _clear() -> void:
	SaveData.reset_artifacts()
	for town in TOWNS:
		SaveData.reset_town(town)
	SaveData.add_resource("gold", -100000000)


# Grail buildings in the first `count` Towns.
func _grail_buildings(count: int) -> void:
	for i in count:
		SaveData.add_building(TOWNS[i], TownRules.GRAIL, {})


func test_a_forged_id_names_its_kind_and_parts_whatever_their_order() -> void:
	var id := ArtifactForge.forged_id([SHARD, AXE])
	assert_eq(id, ArtifactForge.forged_id([AXE, SHARD]))
	assert_eq(ArtifactForge.kind(id), ArtifactForge.TWIN)
	assert_eq(ArtifactForge.parts(id), [SHARD, AXE] as Array[String], "sorted")
	assert_eq(ArtifactForge.kind(ArtifactForge.forged_id([AXE, SHARD, FLAIL, CLUB])), ArtifactForge.QUARTER)
	assert_eq(ArtifactForge.forged_id([AXE, SHARD, FLAIL]), "", "three is neither")
	assert_false(ArtifactForge.is_forged(AXE))


func test_twinfacting_uses_up_a_copy_of_each_part_and_1000_gold_a_part() -> void:
	var id := ArtifactForge.forge(TOWN, [AXE, SHARD])
	assert_eq(id, ArtifactForge.forged_id([AXE, SHARD]))
	var owned := SaveData.artifacts(TOWN)
	assert_eq(int(owned.get(id, 0)), 1)
	assert_false(owned.has(AXE))
	assert_false(owned.has(SHARD))
	assert_eq(SaveData.resources()["gold"], 8000)
	assert_eq(ArtifactForge.owned(TOWN).keys(), [id])


func test_a_twinfact_is_worn_in_its_parts_slot_and_gives_what_each_gives_in_full() -> void:
	var id := ArtifactForge.forge(TOWN, [AXE, SHARD])
	var data := ArtifactManager.find(id)
	assert_eq(data["slot"], "right_hand")
	assert_true(data["name"].begins_with("Twinfact of "))
	assert_true(data["name"].contains("Centaur's Axe") and data["name"].contains("Blackshard"))
	assert_true(ArtifactManager.is_working(id))
	assert_eq(ArtifactManager.needs(id), ["right_hand"] as Array[String], "one slot, nothing locked")
	var stats := StatBlock.new()
	var worn := ArtifactManager.new()
	worn.setup(stats)
	worn.wear([id])
	assert_eq(worn.ids(), [id] as Array[String])
	assert_eq(_attack_bonus(stats), 5, "the Axe's +2 and the Blackshard's +3")


func test_parts_must_be_plain_working_and_of_one_slot() -> void:
	assert_string_contains(ArtifactForge.problem(TOWN, [AXE, HELM]), "same slot")
	assert_string_contains(ArtifactForge.problem(TOWN, [AXE, AXE]), "only once")
	assert_string_contains(ArtifactForge.problem(TOWN, [AXE, FLAIL, "titans_gladius", CLUB]), "can't be forged yet",
			"Quarterfacts open later")
	var id := ArtifactForge.forge(TOWN, [AXE, SHARD])
	assert_string_contains(ArtifactForge.problem(TOWN, [id, FLAIL]), "plain", "a forged item is never a part")
	assert_string_contains(ArtifactForge.problem(TOWN, [AXE, FLAIL]), "No copy")
	assert_false(ArtifactForge.can_be_part("wizards_well"), "nor is a combination artifact")
	assert_eq(ArtifactForge.forge(TOWN, [AXE, HELM]), "")


func test_forging_needs_the_gold() -> void:
	SaveData.add_resource("gold", -9000)
	assert_eq(ArtifactForge.problem(TOWN, [AXE, SHARD]), "Not enough Gold")
	assert_eq(ArtifactForge.forge(TOWN, [AXE, SHARD]), "")
	assert_true(SaveData.artifacts(TOWN).has(AXE), "nothing is used up")


func test_the_forge_is_shut_until_ultimate_unlocks_it() -> void:
	SaveData.reset_town(TOWNS[1])
	assert_false(ArtifactForge.is_open(ArtifactForge.TWIN), "one Grail building is not enough")
	assert_eq(ArtifactForge.forge(TOWN, [AXE, SHARD]), "")


func test_quarterfacts_open_with_five_grail_buildings() -> void:
	_grail_buildings(5)
	var id := ArtifactForge.forge(TOWN, [AXE, SHARD, FLAIL, CLUB])
	assert_eq(ArtifactForge.kind(id), ArtifactForge.QUARTER)
	assert_eq(SaveData.resources()["gold"], 6000, "1000 Gold for each of the four")
	assert_true(ArtifactManager.find(id)["name"].begins_with("Quarterfact of "))
	var stats := StatBlock.new()
	var worn := ArtifactManager.new()
	worn.setup(stats)
	worn.wear([id])
	assert_eq(_attack_bonus(stats), 14, "2 + 3 + 4 + 5")


func test_each_artifact_is_worn_only_once_whatever_it_is_in() -> void:
	var twin := ArtifactForge.forge(TOWN, [AXE, SHARD])
	SaveData.add_artifact(TOWN, AXE)
	assert_true(ArtifactManager.clashes(twin, AXE))
	assert_false(ArtifactManager.clashes(twin, FLAIL))
	assert_eq(ArtifactManager.put_on([twin], AXE), [AXE], "the plain Axe pushes out the Twinfact that holds it")
	assert_eq(ArtifactManager.put_on([AXE], twin), [twin])
	var other := ArtifactForge.forged_id([AXE, FLAIL])
	assert_true(ArtifactManager.clashes(twin, other), "two forged items sharing a part")
	var worn := ArtifactManager.new()
	worn.setup(StatBlock.new())
	worn.wear([twin])
	assert_false(worn.has_room(AXE), "a copy found in a run goes to the backpack")
	assert_false(worn.wants(AXE))
	worn.take(AXE)
	assert_eq(worn.backpack(), [AXE] as Array[String])


func test_a_worn_combination_artifact_counts_its_parts_too() -> void:
	assert_true(ArtifactManager.clashes("wizards_well", "charm_of_mana"))
	assert_eq(ArtifactManager.members("wizards_well").size(), 3)


func test_trashing_destroys_an_ultimate_artifact_and_nothing_else() -> void:
	var id := ArtifactForge.forge(TOWN, [AXE, SHARD])
	SaveData.set_artifact_preset(TOWN, 0, [id])
	assert_false(ArtifactForge.trash(TOWN, FLAIL), "plain artifacts can't be trashed")
	assert_true(SaveData.artifacts(TOWN).has(FLAIL))
	assert_true(ArtifactForge.trash(TOWN, id))
	assert_false(SaveData.artifacts(TOWN).has(id))
	assert_false(SaveData.artifacts(TOWN).has(AXE), "the parts are gone with it")
	assert_eq(SaveData.artifact_preset(TOWN, 0), [], "and it comes off the presets")
	assert_false(ArtifactForge.trash(TOWN, id))


func test_the_picture_shows_every_part_in_a_piece_of_its_own() -> void:
	var twin := ArtifactForge.forged_id([AXE, SHARD])
	var layout := ArtifactForge.layout(twin)
	layout.sort()
	assert_eq(layout, ArtifactForge.parts(twin))
	var size := AssetDB.get_texture("artifact/" + AXE).get_size()
	assert_eq(AssetDB.get_texture("artifact/" + twin).get_size(), size)
	var quarter := ArtifactForge.forged_id([AXE, SHARD, FLAIL, CLUB])
	assert_eq(ArtifactForge.layout(quarter).size(), 4)
	assert_eq(AssetDB.get_texture("artifact/" + quarter).get_size(), size)


func test_the_forge_window_lays_parts_on_the_anvil_and_forges_them() -> void:
	var window := ForgeWindow.new()
	window.town_id = TOWN
	add_child_autofree(window)
	assert_true(ForgeWindow.available(TOWN))
	assert_true(window.collection_spots.has(AXE))
	assert_true(window.kind_buttons[ArtifactForge.QUARTER].disabled, "Quarterfacts are shut at two Grail buildings")
	window.collection_spots[AXE].grab_focus()
	window.add_part(AXE)
	assert_eq(get_viewport().gui_get_focus_owner(), window.collection_spots[AXE], "drawn afresh, the box keeps the keyboard")
	assert_false(window.can_add(HELM), "another slot")
	window.add_part(HELM)
	assert_eq(window.chosen, [AXE] as Array[String])
	assert_true(window.forge_button.disabled)
	window.add_part(SHARD)
	assert_eq(window.part_spots.size(), 2)
	assert_false(window.forge_button.disabled)
	window.forge_button.grab_focus()
	var id := window.forge()
	assert_true(ArtifactForge.is_forged(id))
	assert_true(window.owned_spots.has(id))
	assert_eq(window.selected, id)
	assert_true(window.chosen.is_empty())
	assert_eq(get_viewport().gui_get_focus_owner(), window.owned_spots[id], "Forge is off: the keyboard goes to the new one")
	window.trash_button.grab_focus()
	window.trash()
	assert_true(window.is_ancestor_of(get_viewport().gui_get_focus_owner()), "and stays in the window")
	assert_true(window.owned_spots.is_empty())
	assert_false(SaveData.artifacts(TOWN).has(id))


func test_a_part_as_many_presets_wear_as_there_are_copies_stays_off_the_anvil() -> void:
	SaveData.add_artifact(TOWN, AXE)
	SaveData.set_artifact_preset(TOWN, 0, [AXE])
	SaveData.set_artifact_preset(TOWN, 1, [AXE])
	var window := ForgeWindow.new()
	window.town_id = TOWN
	add_child_autofree(window)
	assert_true(window.is_held_by_preset(AXE), "2 copies in 2 presets")
	assert_false(window.can_add(AXE))
	assert_false(window.is_held_by_preset(SHARD), "worn in none")
	SaveData.add_artifact(TOWN, AXE)
	assert_false(window.is_held_by_preset(AXE), "a third to spare")
	assert_true(window.can_add(AXE))


func test_a_list_breaks_only_between_names() -> void:
	var names: Array = ArtifactManager.find("angelic_alliance")["parts"].map(
			func(part: String) -> String: return ArtifactManager.find(part)["name"])
	var lines := UIKit.listed(names, "?").split("\n")
	assert_gt(lines.size(), 1)
	assert_eq(" ".join(lines), ", ".join(names) + "?")
	for i in lines.size() - 1:
		assert_true(lines[i].ends_with(","), lines[i])


func test_the_question_names_the_presets_that_wear_a_part() -> void:
	const PARTS: Array[String] = ["armor_of_wonder", "sword_of_judgement"]
	for part in PARTS:
		SaveData.add_artifact(TOWN, part)
	SaveData.set_artifact_preset(TOWN, 0, [PARTS[1]])
	var window := ForgeWindow.new()
	window.town_id = TOWN
	add_child_autofree(window)
	assert_eq(window._worn_parts(PARTS), "Preset 1 wears:\nSword of Judgement")
	SaveData.set_artifact_preset(TOWN, 1, PARTS)
	assert_eq(window._worn_parts(PARTS),
			"Preset 1 wears:\nSword of Judgement\nPreset 2 wears:\nArmor of Wonder, Sword of Judgement")
	SaveData.set_artifact_preset(TOWN, 1, [])
	SaveData.add_artifact(TOWN, PARTS[1])
	assert_eq(window._worn_parts(PARTS), "", "one to spare: nothing to say")


func test_a_forge_open_for_combinations_only_says_nothing_of_the_anvil() -> void:
	for town in TOWNS:
		SaveData.reset_town(town)
	SaveData.add_artifact(TOWN, "angelic_alliance")
	SaveData.set_artifact_preset(TOWN, 0, [AXE])
	assert_false(ArtifactForge.is_open(ArtifactForge.TWIN))
	assert_true(ForgeWindow.available(TOWN))
	var window := ForgeWindow.new()
	window.town_id = TOWN
	add_child_autofree(window)
	for id: String in [AXE, SHARD, "angelic_alliance"]:
		var spot: ChoiceIcon = window.collection_spots[id]
		assert_false(spot.hint.contains("forge"), spot.hint)
		assert_eq(spot.modulate.a, 1.0, "nor is it dimmed")
	assert_string_contains(window.collection_spots[AXE].hint, "Currently worn in Preset 1")
	assert_true(window.worn_marks.is_empty())


func test_with_fewer_copies_than_presets_the_last_not_chosen_loses_it() -> void:
	for i in 2:
		SaveData.add_artifact(TOWN, AXE)
	for preset in 3:
		SaveData.set_artifact_preset(TOWN, preset, [AXE, HELM] if preset == 0 else [AXE])
	SaveData.choose_artifact_preset(TOWN, 2)
	assert_true(SaveData.trash_artifact(TOWN, AXE), "3 copies in 3 presets, one gone")
	assert_eq(_wearing(AXE), [0, 2], "the last but the chosen one loses it")
	assert_true(SaveData.trash_artifact(TOWN, AXE))
	assert_eq(_wearing(AXE), [2], "the chosen one keeps it longest")
	assert_eq(SaveData.artifact_preset(TOWN, 0), [HELM], "the rest stays on")
	assert_true(SaveData.trash_artifact(TOWN, AXE))
	assert_eq(_wearing(AXE), [], "none left")


func test_a_combination_artifact_takes_its_part_off_a_preset_too_many() -> void:
	var combined := "armor_of_the_damned"
	for id: String in ArtifactManager.find(combined)["parts"]:
		SaveData.add_artifact(TOWN, id)
	assert_eq(int(SaveData.artifacts(TOWN)[SHARD]), 2)
	SaveData.set_artifact_preset(TOWN, 0, [SHARD])
	SaveData.set_artifact_preset(TOWN, 1, [SHARD])
	SaveData.choose_artifact_preset(TOWN, 1)
	assert_true(SaveData.forge_artifact(TOWN, combined))
	assert_eq(_wearing(SHARD), [1], "one copy left, for the chosen preset")


# The presets that wear the artifact.
func _wearing(id: String) -> Array:
	return range(SaveData.ARTIFACT_PRESETS).filter(func(i: int) -> bool: return id in SaveData.artifact_preset(TOWN, i))


# The Attack the artifacts add to the Hero's own.
func _attack_bonus(stats: StatBlock) -> int:
	return int(stats.primary_skills().get("attack", 0)) - int(stats.base_primary_skills().get("attack", 0))
