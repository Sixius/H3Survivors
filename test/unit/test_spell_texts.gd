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
	assert_eq(SpellData.power_note(SpellData.find("fireball")), "Past 12 Spell Power, each point counts only 60%")
	assert_eq(SpellData.power_note(SpellData.find("haste")), "")
