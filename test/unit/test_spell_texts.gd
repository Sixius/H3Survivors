extends GutTest
## Damage spells' texts say what they deal: a whole number for each point of
## Spell Power, and the level's own damage.


func test_every_level_text_says_the_damage_a_point_of_spell_power_adds() -> void:
	var checked := 0
	for spell: Dictionary in JsonFile.load_field(SpellData.PATH, "spells"):
		if spell["status"] != "enabled" or not SpellData.uses_power(spell):
			continue
		var base: Dictionary = spell["base"]
		var potency := float(base.get("potency", 1.0))
		var point := SpellBase.power_damage(float(base["per_power"]), potency)
		assert_eq(point, roundf(point), spell["id"])
		var bonus := float(base["damage"])
		for i in spell["level_descriptions"].size():
			bonus += float(spell["levels"].get(SpellBase.LEVEL_KEYS[i], {}).get("damage", 0.0))
			var text: String = spell["level_descriptions"][i]
			assert_string_contains(text, "%d x Spell Power + " % point)
			var said := text.get_slice("x Spell Power + ", 1).to_int()
			assert_almost_eq(float(said), bonus * float(SpellBase.damage_rules()["scale"]) * potency, 1.0,
					"%s level %d" % [spell["id"], i + 1])
		checked += 1
	assert_gt(checked, 10)


func test_only_damage_spells_say_how_high_spell_power_counts() -> void:
	assert_eq(SpellData.power_note(SpellData.find("fireball")), "Spell Power past 12 counts 60%")
	assert_eq(SpellData.power_note(SpellData.find("haste")), "")


func test_the_cost_shown_at_a_level_is_the_one_paid() -> void:
	var teleport := SpellData.find("teleport")
	var costs := range(1, 4).map(func(level: int) -> int: return roundi(SpellBase.cost_at(teleport, level)))
	assert_eq(costs, [36, 18, 9])
	var hero: Hero = add_child_autofree(preload("res://scenes/hero.tscn").instantiate())
	hero.setup(HeroData.find("sandro"))
	hero.set_process(false)
	hero.spellbook.set_process(false)
	hero.skills.acquire("water_magic")
	for id: String in ["teleport", "cure"]:
		hero.spellbook.acquire(id)
		var spell: SpellBase = hero.spellbook.get_spell(id)
		for level in range(1, 4):
			assert_almost_eq(SpellBase.cost_at(spell.data, level, hero), spell.mana_cost(), 0.001, "%s level %d" % [id, level])
			spell.level_up()
	assert_lt(SpellBase.cost_at(teleport, 1, hero), 36.0, "Water Magic makes it cheaper")


func test_spells_that_last_days_say_so_and_last_that_long() -> void:
	var hero: Hero = add_child_autofree(preload("res://scenes/hero.tscn").instantiate())
	hero.setup(HeroData.find("sandro"))
	hero.set_process(false)
	hero.spellbook.set_process(false)
	var checked := 0
	for spell: Dictionary in SpellData.all():
		var days := int(spell.get("base", {}).get("duration_days", 0))
		if days == 0:
			continue
		var said := "%d Day%s" % [days, "s" if days > 1 else ""]
		for i in 3:
			assert_string_contains(spell["level_descriptions"][i], said)
		hero.spellbook.acquire(spell["id"])
		var known: SpellBase = hero.spellbook.get_spell(spell["id"])
		assert_almost_eq(known.stat("duration"),
				days * Calendar.day_seconds() * hero.stats.get_stat("spell_duration_mult", known.filter()), 0.001, spell["id"])
		checked += 1
	assert_eq(checked, 14)
