extends GutTest
## Ultimate Spells (docs/ULTIMATE-PLAN.md): a 4th level of a spell, reached only
## once four Towns have their Grail building. It adds what the spell can do, not
## raw power: Magic Arrow pierces, creature buffs take the Hero's own primary
## skill, debuffs reach a second group, Haste stays for good.

const HERO := preload("res://scenes/hero.tscn")
const TOWNS: Array[String] = ["castle", "tower", "rampart", "necropolis"]

var hero: Hero


func before_each() -> void:
	Rng.seed_run(5)
	_grail_buildings(4)
	hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("sandro"))
	hero.set_process(false)
	hero.spellbook.set_process(false)


func after_each() -> void:
	_grail_buildings(0)


# Grail buildings in exactly the first `count` Towns.
func _grail_buildings(count: int) -> void:
	for town in TOWNS:
		SaveData.reset_town(town)
	for i in count:
		SaveData.add_building(TOWNS[i], TownRules.GRAIL, {})


# The Hero knows the spell at that level.
func _learn(id: String, level: int) -> SpellBase:
	hero.spellbook.acquire(id)
	for i in level - 1:
		hero.spellbook.level_up(id)
	return hero.spellbook.get_spell(id)


func test_spells_stop_at_expert_until_ultimate_spells_are_unlocked() -> void:
	_grail_buildings(3)
	var arrow := _learn("magic_arrow", 4)
	assert_eq(arrow.level, 3)
	assert_eq(SpellBase.top_level(arrow.data), 3)
	_grail_buildings(4)
	assert_true(hero.spellbook.level_up("magic_arrow"))
	assert_eq(arrow.level, 4)
	assert_false(hero.spellbook.level_up("magic_arrow"))


func test_ultimate_magic_arrow_pierces_and_hits_no_harder() -> void:
	var arrow := _learn("magic_arrow", 3)
	var damage := arrow.stat("damage")
	assert_eq(arrow.stat("pierce"), 0.0)
	hero.spellbook.level_up("magic_arrow")
	assert_gt(arrow.stat("pierce"), 100.0)
	assert_eq(arrow.stat("damage"), damage, "more to do, not more power")


func test_town_portal_has_no_levels_to_climb() -> void:
	var portal := _learn("town_portal", 4)
	assert_eq(portal.level, 3)
	assert_eq(int(portal.data["max_level"]), 3)


func test_every_other_working_spell_has_an_ultimate_level() -> void:
	for spell: Dictionary in SpellData.all():
		if spell["status"] == "enabled" and spell["id"] != "town_portal":
			assert_eq(int(spell["max_level"]), 4, spell["id"])


func test_ultimate_adds_what_a_spell_does_not_its_damage() -> void:
	for id: String in ["lightning_bolt", "ice_bolt", "chain_lightning", "fireball", "frost_ring", "death_ripple",
			"fire_wall", "land_mine", "destroy_undead"]:
		var spell := _learn(id, 3)
		var damage := spell.stat("damage")
		hero.spellbook.level_up(id)
		assert_eq(spell.level, 4, id)
		assert_eq(spell.stat("damage"), damage, id)
	assert_eq(hero.spellbook.get_spell("lightning_bolt").stat("fork"), 2.0)
	assert_eq(hero.spellbook.get_spell("ice_bolt").stat("shards"), 3.0)
	assert_eq(hero.spellbook.get_spell("chain_lightning").stat("count"), 10.0)
	assert_eq(hero.spellbook.get_spell("fire_wall").stat("ring_count"), 10.0)


func test_ultimate_destroy_undead_strikes_the_living_too() -> void:
	var spell := _learn("destroy_undead", 3)
	var living: Creature = autofree(Creature.new())
	living.creature_id = "pikeman"
	assert_true(spell.ignores(living))
	hero.spellbook.level_up("destroy_undead")
	assert_false(spell.ignores(living))


func test_ultimate_shield_and_air_shield_may_throw_a_hit_back() -> void:
	var was: bool = Settings.protection_on_creatures
	Settings.protection_on_creatures = false
	var shield := _learn("shield", 4)
	assert_true(shield.fire())
	assert_almost_eq(hero.stats.get_stat("contact_reflect_chance"), 0.3, 0.0001)
	var air := _learn("air_shield", 4)
	assert_true(air.fire())
	assert_almost_eq(hero.stats.get_stat("shot_reflect_chance"), 0.5, 0.0001)
	hero.spellbook.remove("shield")
	assert_eq(hero.stats.get_stat("contact_reflect_chance"), 0.0, "gone with the spell")
	Settings.protection_on_creatures = was


func test_a_hero_moved_by_town_portal_belongs_to_the_new_town() -> void:
	assert_eq(HeroData.find("sandro")["town"], "necropolis")
	SaveData.set_hero_town("sandro", "castle")
	var moved := HeroData.find("sandro")
	assert_eq(moved["town"], "castle")
	assert_eq(HeroData.home_town(moved), "necropolis")
	assert_eq(moved["class"], HeroData.find("sandro")["class"], "the same Hero")
	SaveData.set_hero_town("sandro", "")
	assert_eq(HeroData.find("sandro")["town"], "necropolis")
	assert_eq(HeroData.home_town(HeroData.find("sandro")), "necropolis")


func test_ultimate_bloodlust_adds_the_heros_own_attack() -> void:
	var spell := _learn("bloodlust", 3)
	var at_expert: Dictionary = spell._stack_values()
	hero.spellbook.level_up("bloodlust")
	var own := float(hero.stats.primary_skills()["attack"])
	assert_gt(own, 0.0)
	assert_eq(spell._stack_values()["attack"], at_expert["attack"] + own)


func test_ultimate_prayer_adds_attack_and_defense() -> void:
	var spell := _learn("prayer", 3)
	var at_expert: Dictionary = spell._stack_values()
	hero.spellbook.level_up("prayer")
	var primary := hero.stats.primary_skills()
	assert_eq(spell._stack_values()["attack"], at_expert["attack"] + float(primary["attack"]))
	assert_eq(spell._stack_values()["defense"], at_expert["defense"] + float(primary["defense"]))
	assert_eq(spell._stack_values()["speed"], at_expert["speed"])


func test_ultimate_slayer_adds_the_heros_attack_against_those_it_names() -> void:
	var spell := _learn("slayer", 3)
	var at_expert: float = spell._stack_values()["attack_vs"]["attack"]
	hero.spellbook.level_up("slayer")
	var values: Dictionary = spell._stack_values()
	assert_eq(values["attack_vs"]["attack"], at_expert + float(hero.stats.primary_skills()["attack"]))
	assert_false(values.has("attack"), "not against everyone")


func test_next_tier_buffs_and_the_second_group() -> void:
	assert_eq(_learn("fortune", 4).stat("luck"), 3.0)
	assert_eq(_learn("mirth", 4).stat("morale"), 3.0)
	assert_almost_eq(_learn("bless", 4).stat("damage_bonus"), 0.06, 0.0001)
	var slow := _learn("slow", 3)
	assert_eq(slow.stat("groups"), 0.0)
	hero.spellbook.level_up("slow")
	assert_eq(slow.stat("groups"), 1.0, "one more group than the biggest")


func test_ultimate_haste_lasts_for_good() -> void:
	var haste := _learn("haste", 4)
	assert_eq(haste.stat("permanent"), 1.0)
	assert_eq(haste._stack_seconds(), haste.PERMANENT_SECONDS)
	assert_almost_eq(haste.stat("speed"), 0.5, 0.0001, "no faster than Expert")


func test_every_ultimate_level_has_its_text() -> void:
	for spell: Dictionary in SpellData.all():
		if int(spell["max_level"]) < 4:
			continue
		assert_true(spell["levels"].has("ultimate"), spell["id"])
		assert_eq(SpellData.level_texts(spell).size(), 4, spell["id"])


func test_a_moved_hero_is_listed_under_the_new_town_only() -> void:
	if AssetDB.get_texts("text/heroes").is_empty():
		pending("needs HoMM3's Hero lists imported (the Town's roster order)")
		return
	var select: Script = load("res://ui/hero_select.gd")
	var ids := func(town: String) -> Array:
		return select.town_roster(town).map(func(entry: Dictionary) -> String: return entry["id"])
	var necropolis: int = ids.call("necropolis").size()
	var castle: int = ids.call("castle").size()
	assert_has(ids.call("necropolis"), "sandro")
	SaveData.set_hero_town("sandro", "castle")
	assert_does_not_have(ids.call("necropolis"), "sandro")
	assert_eq(ids.call("necropolis").size(), necropolis - 1)
	assert_eq(ids.call("castle").back(), "sandro", "after the Town's own Heroes")
	assert_eq(ids.call("castle").size(), castle + 1)
	SaveData.set_hero_town("sandro", "")
	assert_eq(ids.call("castle").size(), castle, "nothing shows of it before a Hero has moved")
	assert_has(ids.call("necropolis"), "sandro")


func test_the_town_portal_window_has_no_cancel_unless_the_option_allows_it() -> void:
	var was: bool = Settings.town_portal_cancel
	Settings.town_portal_cancel = false
	var forced: TownPortalWindow = add_child_autofree(TownPortalWindow.new(["castle", "necropolis"], "necropolis"))
	assert_null(forced.cancel_button)
	assert_eq(forced.selected, "castle", "the first Town is picked to begin with")
	forced.select("necropolis")
	watch_signals(forced)
	forced.ok_button.pressed.emit()
	assert_signal_emitted_with_parameters(forced, "chosen", ["necropolis"])
	Settings.town_portal_cancel = true
	var free: TownPortalWindow = add_child_autofree(TownPortalWindow.new(["castle", "necropolis"], "necropolis"))
	assert_not_null(free.cancel_button)
	Settings.town_portal_cancel = was


func test_town_portal_is_offered_as_ultimate_once_ultimate_spells_are_unlocked() -> void:
	_grail_buildings(0)
	var portal := SpellData.find("town_portal")
	assert_eq(SpellData.shown_name(portal), "Town Portal", "no hint of Ultimate before")
	_grail_buildings(4)
	assert_eq(SpellData.shown_name(portal), "Ultimate Town Portal")
	assert_eq(SpellData.shown_name(SpellData.find("cure")), "Cure", "other spells keep their names")
