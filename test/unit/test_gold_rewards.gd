extends GutTest
## Gold rewards are HoMM3 numbers in data/ and game numbers once loaded.

const RULES := {
	"scales": {"default": 0.1, "town_building": 0.01},
	"fields": [
		{"file": "a.json", "path": "list.*.gold", "scale": "default"},
		{"file": "a.json", "path": "hall.gold_per_day", "scale": "town_building"},
	],
	"not_rewards": [{"file": "a.json", "path": "cost.gold", "reason": "cost"}],
}


func test_listed_fields_are_scaled_and_rounded() -> void:
	var data := {"list": [{"gold": 2500.0}, {"gold": 1234.0}, {"wood": 5.0}],
			"hall": {"gold_per_day": 500.0}, "cost": {"gold": 1000.0}}
	GoldRewards.apply("a.json", data, RULES)
	assert_eq(data["list"][0]["gold"], 250.0)
	assert_eq(data["list"][1]["gold"], 123.0, "whole gold")
	assert_eq(data["list"][2], {"wood": 5.0}, "no gold, nothing added")
	assert_eq(data["hall"]["gold_per_day"], 5.0, "its own scale")
	assert_eq(data["cost"]["gold"], 1000.0, "a cost stays")


func test_another_file_is_left_alone() -> void:
	var data := {"list": [{"gold": 2500.0}]}
	GoldRewards.apply("b.json", data, RULES)
	assert_eq(data["list"][0]["gold"], 2500.0)


func test_unlisted_gold_numbers_are_found() -> void:
	var data := {"list": [{"gold": 1.0}], "cost": {"gold": 1.0}, "piles": {"gold": [2.0, 4.0]},
			"effects": [{"stat": "gold_per_day", "value": 5.0}], "specialty": {"resource": "gold", "amount": 3.0},
			"immunity": {"gold_dragon": 4.0, "gold_golem": 1.0}}
	assert_eq(Array(GoldRewards.unlisted("a.json", data, RULES)),
			["piles.gold.*", "effects.*.value", "specialty.amount"], "a Gold Dragon or Golem isn't gold")


func test_the_game_sees_todays_numbers() -> void:
	assert_eq(int(TownRules.building("castle", "village_hall")["gold_per_day"]), 5)
	assert_eq(int(TownRules.building("castle", "capitol")["gold_per_day"]), 40)
	assert_eq(int(TownRules.building("castle", "grail")["gold_per_day"]), 50)
	assert_eq(int(TownRules.building("castle", "capitol")["cost"]["gold"]), 10000, "costs stay HoMM3's")
	var chests: Array = JsonFile.load_field("res://data/balance.json", "chests")["outcomes"]
	assert_eq(chests.map(func(outcome: Dictionary) -> int: return int(outcome["gold"])), [200, 300, 400])
	for entry: Dictionary in JsonFile.load_field("res://data/map_objects.json", "objects"):
		if entry["id"] == "water_wheel":
			assert_eq(entry["effect"]["gold"].map(func(gold: float) -> int: return int(gold)), [50, 50], "the Water Wheel's")
		if entry["id"] == "dwarven_treasury":
			assert_eq(entry["effect"]["levels"].map(
					func(level: Dictionary) -> int: return int(level["resources"]["gold"])), [250, 400, 500, 750])


func test_texts_take_gold_from_data() -> void:
	for skill: Dictionary in SkillManager.all():
		if skill["id"] == "estates":
			assert_eq(SkillManager.level_text(skill, 2), "+10 gold each Day")
