extends GutTest
## Ultimate's unlocks (data/ultimate.json) by the number of Grail buildings, and
## the scrolls that tell of them.


func test_nothing_is_unlocked_without_a_grail_building() -> void:
	assert_eq(Ultimate.unlocked(0), [])
	assert_eq(Ultimate.opened_by(0), [])


func test_the_first_grail_building_unlocks_the_note() -> void:
	var ids := Ultimate.unlocked(1).map(func(entry: Dictionary) -> String: return entry["id"])
	assert_eq(ids, ["note"])
	assert_eq(Ultimate.opened_by(1).size(), 1)
	assert_eq(Ultimate.opened_by(1)[0]["scroll"].replace("\n", " "), "BUILD MORE GRAILS")


func test_unlocks_stay_open_with_more_grail_buildings() -> void:
	for grails in range(1, 10):
		var ids := Ultimate.unlocked(grails).map(func(entry: Dictionary) -> String: return entry["id"])
		assert_has(ids, "note", "with %d Grail buildings" % grails)
		assert_true(Ultimate.unlocked(grails).all(func(entry: Dictionary) -> bool:
			return int(entry["grails"]) <= grails))


func test_a_part_not_built_yet_never_unlocks() -> void:
	var enabled := Ultimate.unlocks().map(func(entry: Dictionary) -> String: return entry["id"])
	var all: Array = JsonFile.load_field(Ultimate.PATH, "unlocks")
	for entry: Dictionary in all:
		assert_eq(entry["id"] in enabled, entry["status"] == "enabled", entry["id"])


func test_the_scrolls_to_read_lie_in_a_row_and_the_log_lies_strewn() -> void:
	var entries: Array[Dictionary] = [
			{"id": "a", "scroll": "ONE"}, {"id": "b", "scroll": "TWO"}, {"id": "c", "scroll": "THREE"}]
	var reader := UltimateScrolls.new(entries, true)
	_screen().add_child(reader)
	assert_eq(reader.scrolls.size(), 3)
	assert_eq(reader.scrolls[0].position.y, reader.scrolls[2].position.y, "one row")
	assert_lt(reader.scrolls[0].position.x, reader.scrolls[1].position.x)
	assert_eq(reader.scrolls[1].get_child(1).text, "TWO")
	var strewn := UltimateScrolls.new(entries)
	_screen().add_child(strewn)
	var spots: Array = Ultimate.scroll_look()["spots"]
	for i in 3:
		assert_eq(strewn.scrolls[i].position, Vector2(spots[i]["x"], spots[i]["y"]))
	assert_eq(strewn.mouse_filter, Control.MOUSE_FILTER_IGNORE, "the pointer passes through the log")
	var turned := strewn.scrolls.filter(func(sheet: Control) -> bool: return sheet.rotation != 0.0)
	assert_eq(turned.size(), 3, "each lies a little turned")


func test_every_unlocks_scroll_has_its_own_place() -> void:
	var spots: Array = Ultimate.scroll_look()["spots"]
	_grail_buildings(TownRules.town_ids().size())
	assert_gte(spots.size(), Ultimate.scrolls().size(), "with every Town's Grail building")
	for i in spots.size():
		for j in i:
			assert_gt(Vector2(spots[i]["x"], spots[i]["y"]).distance_to(Vector2(spots[j]["x"], spots[j]["y"])), 60.0,
					"%d doesn't cover %d" % [i, j])


func test_ultimate_prestiges_scroll_takes_the_place_of_the_first() -> void:
	var words := func() -> Array: return Ultimate.scrolls().map(func(entry: Dictionary) -> String: return entry["id"])
	var towns := TownRules.town_ids().size()
	_grail_buildings(towns - 1)
	assert_eq(words.call()[0], "note")
	assert_false("prestige" in words.call())
	Ultimate.note_built(towns - 1)
	assert_false(Ultimate.burn_due, "nothing burns before")
	_grail_buildings(towns)
	assert_eq(words.call()[0], "prestige", "in the first one's place")
	assert_false("note" in words.call())
	assert_eq(words.call().size(), towns - 1)
	Ultimate.note_built(towns)
	assert_true(Ultimate.burn_due)
	Ultimate.burn_due = false


func test_the_old_scroll_burns_and_the_new_one_lies_there() -> void:
	_grail_buildings(TownRules.town_ids().size())
	var log_shown := UltimateScrolls.new(Ultimate.scrolls())
	_screen().add_child(log_shown)
	log_shown.burn_replaced()
	assert_eq(log_shown.burning.get_child(1).text, "BUILD\nMORE\nGRAILS")
	assert_eq(log_shown.burning.position, log_shown.scrolls[0].position)
	assert_false(log_shown.scrolls[0].visible)
	var look: Dictionary = Ultimate.scroll_look()["burn"]
	await wait_seconds(float(look["wait_seconds"]) + float(look["swap_seconds"]) + 0.3)
	assert_null(log_shown.burning)
	assert_true(log_shown.scrolls[0].visible)


func test_the_parchment_is_paler_behind_the_words() -> void:
	for to_read: bool in [true, false]:
		var sheet := UltimateScrolls.scroll({"id": "a", "scroll": "ONE"}, to_read)
		autofree(sheet)
		var paper: ShaderMaterial = sheet.get_child(0).material
		assert_eq(paper.get_shader_parameter("strength"), Ultimate.scroll_look()["glow"])


# A holder of HoMM3's screen size, as the Town screen's stage is.
func _screen() -> Control:
	var holder := Control.new()
	holder.size = Vector2(800, 600)
	add_child_autofree(holder)
	return holder


# Ultimate Skills: a 4th level of each skill, reached only once
# three Towns have their Grail building.
var grail_towns: Array[String] = TownRules.town_ids()


# Grail buildings in exactly the first `count` Towns.
func _grail_buildings(count: int) -> void:
	for town in grail_towns:
		SaveData.reset_town(town)
	for i in count:
		SaveData.add_building(grail_towns[i], TownRules.GRAIL, {})


func after_each() -> void:
	_grail_buildings(0)


func test_skills_stop_at_expert_until_ultimate_skills_are_unlocked() -> void:
	_grail_buildings(2)
	var offense := SkillManager.find("offense")
	assert_eq(SkillManager.top_level(offense), 3)
	var skills := SkillManager.new()
	skills.setup(StatBlock.new())
	skills.acquire("offense")
	assert_true(skills.level_up("offense"))
	assert_true(skills.level_up("offense"))
	assert_false(skills.level_up("offense"), "Expert is the top")
	_grail_buildings(3)
	assert_eq(SkillManager.top_level(offense), 4)
	assert_true(skills.level_up("offense"))
	assert_eq(skills.level("offense"), 4)
	assert_false(skills.level_up("offense"))
	assert_eq(SkillManager.top_level(SkillManager.find("wisdom")), 4, "Wisdom too")


func test_every_skill_has_an_ultimate_level_with_its_text() -> void:
	for skill: Dictionary in SkillManager.all():
		assert_eq(int(skill["max_level"]), 4, skill["id"])
		assert_ne(SkillManager.level_text(skill, 4), "", skill["id"])
	assert_eq(LevelUpPool.LEVEL_NAMES[3], "Ultimate")


func test_only_the_ultimate_skill_lifts_luck_s_top() -> void:
	var stats := StatBlock.new()
	stats.add_modifier("skill_luck", "luck", "flat", 3)
	stats.add_modifier("artifacts", "luck", "flat", 2)
	assert_eq(MoraleLuck.luck_of(stats), 3, "Expert Luck and artifacts stop at +3")
	stats.remove_modifiers("skill_luck")
	stats.add_modifier("skill_luck", "luck", "flat", 4)
	assert_eq(MoraleLuck.luck_of(stats), 6, "Ultimate Luck has no top: the artifacts add on")
	assert_almost_eq(MoraleLuck.chance("luck", 4), 1.0 / 6.0, 0.0001)
	assert_almost_eq(MoraleLuck.chance("luck", 6), 6.0 / 24.0, 0.0001, "past +4 each point adds the last step")
	var morale := StatBlock.new()
	morale.add_modifier("skill_leadership", "morale", "flat", 4)
	assert_eq(MoraleLuck.army_morale(morale, []), 4)


func test_the_ultimate_skill_picture_is_the_expert_one_marked() -> void:
	var expert := AssetDB.get_texture("skill/offense_expert")
	var ultimate := AssetDB.get_texture("skill/offense_ultimate")
	assert_eq(ultimate.get_size(), expert.get_size())
	assert_ne(ultimate.get_image().get_data(), expert.get_image().get_data(), "the U is drawn on it")


func test_magic_schools_cut_mana_cost_more_at_each_level() -> void:
	var air := SkillManager.find("air_magic")
	var cuts: Array = []
	for level: Array in air["levels"]:
		for modifier: Dictionary in level:
			if modifier["stat"] == "mana_cost_mult":
				cuts.append(modifier["value"])
	assert_eq(cuts, [-0.05, -0.1, -0.15, -0.2])


# Ultimate Upgrades: with all nine Grail buildings and a Mage Guild, Gold buys
# lasting primary skill points for a Town's Heroes, each dearer than the last.
func test_ultimate_upgrades_cost_1000_gold_times_the_level_bought() -> void:
	var towns := TownRules.town_ids()
	for town in towns:
		SaveData.reset_town(town)
	SaveData.reset_ultimate_upgrades()
	SaveData.add_resource("gold", -100000000)
	SaveData.add_resource("gold", 3500)
	for town in towns:
		SaveData.add_building(town, TownRules.GRAIL, {})
	assert_false(UltimateUpgrades.is_open("castle"), "the Town needs its Mage Guild")
	SaveData.add_building("castle", "mage_guild", {})
	assert_true(UltimateUpgrades.is_open("castle"))
	assert_false(UltimateUpgrades.is_open("tower"))
	assert_eq(UltimateUpgrades.cost("castle", "attack"), {"gold": 1000})
	assert_true(UltimateUpgrades.buy("castle", "attack"))
	assert_eq(UltimateUpgrades.cost("castle", "attack"), {"gold": 2000})
	assert_eq(UltimateUpgrades.cost("castle", "defense"), {"gold": 1000}, "each skill has its own price track")
	assert_true(UltimateUpgrades.buy("castle", "attack"))
	assert_eq(SaveData.resources()["gold"], 500)
	assert_false(UltimateUpgrades.buy("castle", "attack"), "3000 Gold is more than is left")
	assert_eq(UltimateUpgrades.bonus("castle"), {"attack": 2})
	assert_eq(UltimateUpgrades.bonus("tower"), {}, "bought for that Town only")
	assert_eq(UltimateUpgrades.bonus_text("castle"), "+2 Attack")
	var stats := StatBlock.new()
	var base := {"attack": 1, "defense": 1, "spell_power": 1, "knowledge": 1}
	for skill: String in UltimateUpgrades.bonus("castle"):
		base[skill] += UltimateUpgrades.bonus("castle")[skill]
	stats.set_primary_skills(base)
	assert_eq(int(stats.primary_skills()["attack"]), 3)
	# Down to 6 Grail buildings, one fewer than the upgrades need.
	for town: String in towns.filter(func(id: String) -> bool: return id != "castle").slice(0, 3):
		SaveData.reset_town(town)
	assert_eq(UltimateUpgrades.bonus("castle"), {}, "nothing counts while Ultimate Upgrades are locked")
	for town in towns:
		SaveData.reset_town(town)
	SaveData.reset_ultimate_upgrades()
	SaveData.add_resource("gold", -100000000)


func test_the_growth_upgrade_adds_a_share_of_every_creature_s_growth() -> void:
	var towns := TownRules.town_ids()
	for town in towns:
		SaveData.reset_town(town)
	SaveData.reset_ultimate_upgrades()
	SaveData.add_resource("gold", -100000000)
	SaveData.add_resource("gold", 1000)
	SaveData.add_building("castle", "fort", {})
	var before := AllyGrowth.weekly("castle", 1)
	assert_eq(UltimateUpgrades.status("castle", UltimateUpgrades.GROWTH), "locked", "locked with the other upgrades")
	for town in towns:
		SaveData.add_building(town, TownRules.GRAIL, {})
	SaveData.add_building("castle", "mage_guild", {})
	var with_grail := AllyGrowth.weekly("castle", 1)
	assert_true(UltimateUpgrades.buy("castle", UltimateUpgrades.GROWTH))
	var share := UltimateUpgrades.growth_share("castle")
	assert_gt(share, 0.0)
	assert_almost_eq(AllyGrowth.weekly("castle", 1), with_grail * (1.0 + share), 0.0001)
	assert_eq(UltimateUpgrades.bonus("castle"), {}, "no primary skill points")
	assert_gt(with_grail, before - 0.0001)
	for town in towns:
		SaveData.reset_town(town)
	SaveData.reset_ultimate_upgrades()
	SaveData.add_resource("gold", -100000000)


func test_ultimate_wisdom_raises_every_spell_two_levels() -> void:
	_grail_buildings(3)
	var hero: Hero = preload("res://scenes/hero.tscn").instantiate()
	add_child_autofree(hero)
	hero.setup(HeroData.find("adelaide"))
	hero.spellbook.acquire("magic_arrow")
	hero.skills.level_up("wisdom")
	hero.spellbook.give_level_bonus()
	assert_eq(hero.skills.level("wisdom"), 3)
	assert_eq(hero.spellbook.get_spell("magic_arrow").level, 2, "Expert Wisdom: one level")
	assert_true(hero.skills.level_up("wisdom"))
	hero.spellbook.give_level_bonus()
	assert_eq(hero.spellbook.get_spell("magic_arrow").level, 3, "Ultimate Wisdom: one level more")
	hero.spellbook.acquire("haste")
	assert_eq(hero.spellbook.get_spell("haste").level, 3, "a spell learned later rises both levels")
	hero.spellbook.acquire("frost_ring") # known already: no change
	assert_eq(hero.spellbook.get_spell("frost_ring").level, 3, "Ultimate stays shut without Ultimate Spells")


func test_with_ultimate_spells_ultimate_wisdom_reaches_the_ultimate_level() -> void:
	_grail_buildings(4)
	var hero: Hero = preload("res://scenes/hero.tscn").instantiate()
	add_child_autofree(hero)
	hero.setup(HeroData.find("adelaide"))
	var spell := hero.spellbook.get_spell("frost_ring")
	spell.level_up()
	spell.level_up()
	hero.skills.level_up("wisdom")
	hero.spellbook.give_level_bonus()
	assert_eq(spell.level, 3, "Expert Wisdom stops at Expert")
	assert_true(hero.skills.level_up("wisdom"))
	hero.spellbook.give_level_bonus()
	assert_eq(spell.level, 4, "Ultimate Wisdom: the spell's Ultimate level")


func test_find_the_grail_is_worded_for_the_artifact_hunt() -> void:
	var grail := TavernGoals.find("find_grail")
	var worded := TavernGoals.for_hunt(grail, true)
	assert_eq(worded["name"], TavernGoals.HUNT_NAME)
	assert_eq(TavernGoals.text(worded), TavernGoals.HUNT_TEXT)
	assert_eq(TavernGoals.for_hunt(grail, false), grail, "the Grail hunt keeps its words")
	assert_eq(grail["name"], "Find the Grail", "the goal itself is left alone")
