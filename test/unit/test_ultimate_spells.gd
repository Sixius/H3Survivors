extends GutTest
## Ultimate Spells (docs/ULTIMATE-PLAN.md): a 4th level of a spell, reached only
## once four Towns have their Grail building. It adds what the spell can do, not
## raw power: Magic Arrow pierces, creature buffs take the Hero's own primary
## skill, debuffs reach a second group, Haste stays for good.

const HERO := preload("res://scenes/hero.tscn")
const CREATURE := preload("res://scenes/creature.tscn")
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
		if spell["status"] == "enabled" and spell["id"] != "town_portal" and not SpellData.is_artifact_only(spell):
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
	assert_eq(hero.spellbook.get_spell("ice_bolt").stat("shards"), 5.0)
	assert_eq(hero.spellbook.get_spell("chain_lightning").stat("forks"), 1.0, "two chains")
	assert_eq(hero.spellbook.get_spell("chain_lightning").stat("count"), 8.0, "the first enemy and 7 more")
	assert_eq(hero.spellbook.get_spell("fire_wall").stat("ring_count"), 10.0)


# The mines of a spell left lying, at these spots and all armed or not.
func _lay_mines(mines: SpellBase, at: Array[Vector2], armed: bool) -> Dictionary:
	Settings.cast_when_full = true
	mines.fire()
	Settings.cast_when_full = false
	var group: Dictionary = mines._groups[-1]
	for i in (group["spots"] as Array).size():
		group["spots"][i] = at[mini(i, at.size() - 1)]
		if armed:
			group["armed"][i] = 0.0
	return group


# A tough enemy standing there.
func _enemy_at(at: Vector2) -> Creature:
	var enemy: Creature = add_child_autofree(preload("res://scenes/creature.tscn").instantiate())
	enemy.launch(EnemyFactory.create(ContentFilter.creatures("castle")[6], "boss"), hero, null)
	enemy.set_process(false)
	enemy.max_hp = 1e6
	enemy.hp = 1e6
	enemy.move_to(at)
	return enemy


func test_mines_laid_under_a_crowd_blow_one_after_another() -> void:
	var mines := _learn("land_mine", 3)
	var at := Vector2(4000, 4000)
	_enemy_at(at)
	var group := _lay_mines(mines, [at], false)
	var count: int = (group["spots"] as Array).size()
	mines.update(0.0)
	assert_eq((group["spots"] as Array).size(), count - 1, "only the first is armed")
	await wait_seconds(mines.stat("arm_gap") * count + 0.1)
	mines.update(0.0)
	assert_eq((group["spots"] as Array).size(), 0)


func test_an_ultimate_mines_chain_runs_from_mine_to_mine() -> void:
	var mines := _learn("land_mine", 4)
	var at := Vector2(4000, 4000)
	var row: Array[Vector2] = []
	for i in int(mines.stat("count")):
		row.append(at + Vector2(70.0 * i, 0.0))
	_enemy_at(at)
	var group := _lay_mines(mines, row, true)
	var left: Array[int] = []
	for step in 3:
		mines.update(0.0)
		left.append((group["spots"] as Array).size())
		await wait_seconds(mines.stat("chain_delay") + 0.03)
	assert_eq(left, [row.size() - 1, row.size() - 2, row.size() - 3] as Array[int], "one link at a time")


func test_an_ultimate_mines_chain_lights_another_casts_mines() -> void:
	var mines := _learn("land_mine", 4)
	var at := Vector2(4000, 4000)
	_enemy_at(at)
	var earlier := _lay_mines(mines, [at + Vector2(float(mines.stat("chain_reach")) - 10.0, 0.0)], true)
	var far := _lay_mines(mines, [at + Vector2(0.0, 2000.0)], true)
	_lay_mines(mines, [at], true)
	mines.update(0.0)
	assert_false((earlier["lit"] as Array).has(INF), "lit from the cast beside it")
	assert_eq((far["lit"] as Array).min(), INF, "those out of reach are not")


func test_destroy_undead_passes_the_living_by_at_every_level() -> void:
	var spell := _learn("destroy_undead", 3)
	var living: Creature = autofree(Creature.new())
	living.creature_id = "pikeman"
	assert_true(spell.ignores(living))
	hero.spellbook.level_up("destroy_undead")
	assert_true(spell.ignores(living))


func test_ultimate_shield_stops_the_first_blows_and_goes_with_the_spell() -> void:
	var was: bool = Settings.protection_on_creatures
	Settings.protection_on_creatures = false
	var shield := _learn("shield", 4)
	assert_true(shield.fire())
	assert_eq(hero.blocks_left(), 3)
	assert_almost_eq(hero.stats.get_stat("contact_damage_reduction"), 0.3, 0.0001, "Expert's share")
	hero.spellbook.remove("shield")
	assert_eq(hero.blocks_left(), 0, "gone with the spell")
	Settings.protection_on_creatures = was


func test_shield_and_air_shield_on_creatures_stop_at_expert() -> void:
	var was: bool = Settings.protection_on_creatures
	Settings.protection_on_creatures = false
	var own := _learn("shield", 4)
	assert_eq(own.level, 4, "on the Hero it has an Ultimate level")
	Settings.protection_on_creatures = true
	assert_eq(own.shown_level(), 3, "raised before it went on creatures")
	for id: String in ["shield", "air_shield"]:
		hero.spellbook.remove(id)
		var spell := _learn(id, 4)
		assert_eq(spell.level, 3, id)
		assert_eq(SpellBase.top_level(spell.data), 3, id)
		assert_eq(spell.shown_level(), 3, id)
		var rules: Dictionary = JsonFile.load_dict(LevelUpPool.PATH)
		assert_false(LevelUpPool.candidates(hero, rules).any(
				func(offer: Dictionary) -> bool: return offer["id"] == id), id + " is offered no more")
		var card := InfoCards.spell(id, 4)
		assert_false(_says(card, "Ultimate"), id + "'s card")
		card.free()
		var reference := InfoCards.spell_reference(id)
		assert_false(_says(reference, "Ultimate"), id + " in the browser")
		reference.free()
	assert_eq(_learn("stone_skin", 4).level, 4, "Stone Skin has one there")
	Settings.protection_on_creatures = was


# Whether any label in node has the word.
func _says(node: Node, word: String) -> bool:
	return ("text" in node and word in String(node.get("text"))) \
			or node.get_children().any(func(child: Node) -> bool: return _says(child, word))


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
	assert_eq(_given(spell)["attack"], at_expert["attack"] + own)


func test_ultimate_prayer_adds_attack_and_defense() -> void:
	var spell := _learn("prayer", 3)
	var at_expert: Dictionary = spell._stack_values()
	hero.spellbook.level_up("prayer")
	var primary := hero.stats.primary_skills()
	assert_eq(_given(spell)["attack"], at_expert["attack"] + float(primary["attack"]))
	assert_eq(_given(spell)["defense"], at_expert["defense"] + float(primary["defense"]))
	assert_eq(_given(spell)["speed"], at_expert["speed"])


func test_a_specialty_leaves_the_heros_own_skill_alone() -> void:
	hero.skills.set_specialty({"spell": "bloodlust", "per_level": 0.03})
	hero.skills.set_hero_level(10)
	var spell := _learn("bloodlust", 4)
	var own := float(hero.stats.primary_skills()["attack"])
	var plain: float = spell._stack_values()["attack"]
	var mult := hero.skills.spell_mult("bloodlust", 1)
	assert_gt(mult, 1.0)
	assert_almost_eq(float(_given(spell)["attack"]), plain * mult + own, 0.0001, "only the spell's part grows")


# What a stack of level 1 creatures is given by the spell.
func _given(spell: SpellBase) -> Dictionary:
	var stack: Ally = autofree(Ally.new())
	stack.raw = {"level": 1}
	return spell._for_stack(spell._stack_values(), stack)


func test_ultimate_slayer_names_every_level_7_creature_and_adds_damage() -> void:
	var spell := _learn("slayer", 3)
	var at_expert: float = spell._stack_values()["attack_vs"]["attack"]
	hero.spellbook.level_up("slayer")
	var values: Dictionary = spell._stack_values()
	assert_eq(values["attack_vs"]["attack"], at_expert)
	assert_eq(values["attack_vs"]["level"], 7)
	assert_eq(values["attack_vs"]["damage"], 8.0)
	assert_false(values.has("attack"), "not against everyone")


func test_next_tier_buffs_and_the_second_group() -> void:
	assert_almost_eq(_learn("bless", 4).stat("damage_bonus"), 0.2, 0.0001)
	var blind := _learn("blind", 3)
	assert_eq(blind.stat("groups"), 0.0)
	hero.spellbook.level_up("blind")
	assert_eq(blind.stat("groups"), 1.0, "one more group than the biggest")


func test_the_reworked_ultimates_keep_experts_numbers() -> void:
	for pair: Array in [["fortune", "luck"], ["mirth", "morale"], ["stone_skin", "effect"], ["slow", "effect"],
			["curse", "effect"], ["weakness", "effect"], ["misfortune", "effect"], ["sorrow", "effect"],
			["counterstrike", "counter"], ["resurrection", "raise"], ["animate_dead", "raise"]]:
		var spell := _learn(pair[0], 3)
		var expert := spell.stat(pair[1])
		var everyone := spell.stat("all")
		hero.spellbook.level_up(pair[0])
		assert_eq(spell.level, 4, pair[0])
		assert_eq(spell.stat(pair[1]), expert, pair[0])
		assert_eq(spell.stat("all"), everyone, pair[0])
		assert_eq(spell.stat("groups"), 0.0, pair[0])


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


func test_a_town_its_heroes_left_is_no_new_one() -> void:
	var freed := SaveData.free_hero("sandro")
	assert_false(HeroData.was_left("necropolis"))
	SaveData.set_hero_town("sandro", "castle")
	assert_true(HeroData.was_left("necropolis"))
	assert_false(HeroData.was_left("castle"))
	SaveData.set_hero_town("sandro", "")
	assert_false(HeroData.was_left("necropolis"))
	if freed:
		SaveData._heroes_freed.erase("sandro")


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
	assert_eq(forced.selected, "necropolis", "the Hero's own Town is picked to begin with")
	assert_true(forced.town_buttons["necropolis"].has_focus(), "and has the keyboard")
	forced.select("castle")
	watch_signals(forced)
	forced.ok_button.pressed.emit()
	assert_signal_emitted_with_parameters(forced, "chosen", ["castle"])
	var strange: TownPortalWindow = add_child_autofree(TownPortalWindow.new(["castle", "necropolis"], "tower"))
	assert_eq(strange.selected, "castle", "the first Town when the Hero's own isn't listed")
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


func test_destroy_undead_waits_for_an_undead_near() -> void:
	var spell := _learn("destroy_undead", 3)
	var near: Creature = add_child_autofree(CREATURE.instantiate())
	near.launch(EnemyFactory.create(EnemyAbilities.raw_of("pikeman")), hero, null)
	near.set_process(false)
	near.move_to(hero.position + Vector2(40, 0))
	assert_false(spell.fire(), "only a living enemy: it isn't cast")
	near.flags.assign(["undead"])
	assert_true(spell.fire())
