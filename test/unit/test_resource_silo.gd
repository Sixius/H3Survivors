extends GutTest
## The Resource Silo (data/buildings.json): HoMM3's cost and resources, paid each
## Week of a run with its Town's Hero, shown in the Marketplace's Town Hall box.

const TOWN := "castle"


func before_each() -> void:
	SaveData.reset_town(TOWN)


func after_each() -> void:
	SaveData.reset_town(TOWN)


func test_every_town_has_one_needing_the_marketplace() -> void:
	for town_id: String in TownRules.town_ids():
		var silo := TownRules.building(town_id, "resource_silo")
		assert_false(silo.is_empty(), town_id + ": has a Resource Silo")
		assert_eq(silo.get("requires", []), ["marketplace"], town_id + ": needs the Marketplace")
		assert_eq(silo.get("cost", {}), {"ore": 5.0, "gold": 5000.0}, town_id + ": HoMM3's cost")
		assert_false((silo.get("income_per_week", {}) as Dictionary).is_empty(), town_id + ": gives resources")


func test_it_pays_only_once_built() -> void:
	SaveData.add_building(TOWN, "marketplace", {})
	assert_eq(TownRules.income_per_week(TOWN), {}, "nothing before it is built")
	SaveData.add_building(TOWN, "resource_silo", {})
	var income := TownRules.income_per_week(TOWN)
	assert_eq(int(income.get("wood", 0)), 1, "Castle's +1 Wood")
	assert_eq(int(income.get("ore", 0)), 1, "and +1 Ore")


func test_the_hall_box_moves_on_from_the_marketplace() -> void:
	SaveData.add_building(TOWN, "marketplace", {})
	var ids := TownRules.hall_slots(TOWN).map(func(slot: Dictionary) -> String: return slot["id"])
	assert_true("resource_silo" in ids, "the Marketplace's box shows the Silo once the Marketplace stands")
	assert_false("marketplace" in ids, "in the Marketplace's place")


func test_its_card_says_what_it_gives() -> void:
	var notes := " ".join(InfoCards.building_notes("rampart", "resource_silo"))
	assert_string_contains(notes, "+1 Crystal each Week")


func test_fortress_needs_it_for_mighty_gorgons_as_in_homm3() -> void:
	assert_true("resource_silo" in TownRules.building("fortress", "dwelling_5_upgraded")["requires"])
