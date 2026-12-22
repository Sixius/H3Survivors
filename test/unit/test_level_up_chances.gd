extends GutTest
## The Mage Guild's tables of odds (LevelUpChances) against what a level-up and
## a shrine draw by (LevelUpPool.candidates).

const HERO := preload("res://scenes/hero.tscn")

var _difficulty := ""


func before_each() -> void:
	_difficulty = Settings.difficulty


func after_each() -> void:
	Settings.difficulty = _difficulty


func test_every_class_has_its_town() -> void:
	var classes := LevelUpChances.classes()
	assert_eq(classes.size(), 18)
	var known: Array = JsonFile.load_field(LevelUpPool.CLASSES_PATH, "classes").map(
			func(entry: Dictionary) -> String: return entry["id"])
	for entry in classes:
		assert_has(known, entry["id"])
	assert_eq([classes[0]["id"], classes[0]["town"], classes[1]["id"]], ["knight", "castle", "cleric"])


func test_the_shares_add_up_to_one() -> void:
	for entry in LevelUpChances.classes():
		assert_almost_eq(_sum(LevelUpChances.skill_shares(entry["id"], entry["town"])), 1.0, 0.001, entry["id"])
	Settings.difficulty = "normal"
	for level in LevelUpChances.spell_levels():
		for town: String in TownRules.town_ids():
			assert_almost_eq(_sum(LevelUpChances.spell_shares(level, town)), 1.0, 0.001, "%s, level %d" % [town, level])


func test_never_and_always() -> void:
	assert_eq(LevelUpChances.skill_shares("knight", "castle")["necromancy"], 0.0)
	assert_gt(LevelUpChances.skill_shares("necromancer", "necropolis")["necromancy"], 0.0)
	Settings.difficulty = "hard"
	assert_eq(LevelUpChances.spell_shares(4, "stronghold")["town_portal"], 1.0, "always offered from Hard up")
	Settings.difficulty = "normal"
	assert_does_not_have(LevelUpChances.spell_shares(4, "stronghold"), "town_portal")


func test_the_shares_are_what_a_run_draws_by() -> void:
	Settings.difficulty = "normal"
	var hero: Hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("sandro"))
	hero.set_process(false)
	hero.spellbook.set_process(false)
	hero.stats.add_modifier("test", "max_spell_level", "flat", 5.0)
	var fresh := LevelUpPool.candidates(hero, JsonFile.load_dict(LevelUpPool.PATH)).filter(
			func(offer: Dictionary) -> bool: return int(offer["from"]) == 0)
	var skills := LevelUpChances.skill_shares(hero.hero_class, hero.town)
	_same_odds(fresh.filter(func(offer: Dictionary) -> bool: return offer["kind"] == "skill"), skills)
	for level in LevelUpChances.spell_levels():
		var spells := fresh.filter(func(offer: Dictionary) -> bool:
			return offer["kind"] == "spell" and int(SpellData.find(offer["id"])["spell_level"]) == level)
		assert_false(spells.is_empty(), "level %d has spells to compare" % level)
		_same_odds(spells, LevelUpChances.spell_shares(level, hero.town))


# Every offer's weight stands to the first one's as their shares do.
func _same_odds(offers: Array, shares: Dictionary) -> void:
	for offer: Dictionary in offers:
		assert_almost_eq(float(offer["weight"]) * shares[offers[0]["id"]],
				float(offers[0]["weight"]) * shares[offer["id"]], 0.0001, offer["id"])


func _sum(shares: Dictionary) -> float:
	return shares.values().reduce(func(sum: float, share: float) -> float: return sum + share, 0.0)
