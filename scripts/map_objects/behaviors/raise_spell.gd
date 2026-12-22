extends MapObjectBehavior
## One known spell that isn't at its top level rises a level, chosen by chance:
## the Scholar. No window, so the game goes on; the spell's icon rises over the
## Hero's head (manager.spell_upgraded). With no spell to raise it says so and
## is left for later.


static func problems(effect: Dictionary) -> PackedStringArray:
	var result := PackedStringArray()
	if not effect.has("nothing_text"):
		result.append(UIText.t("needs 'nothing_text'"))
	return result


# Raises one of the spells that can rise, by the run's seed, or says there is none.
func visit(site: MapSite) -> Dictionary:
	var pool := raisable(manager.hero)
	if pool.is_empty():
		manager.announce.call(site.entry["effect"]["nothing_text"])
		return {}
	var chosen := pool[mini(int(manager.roll(site.number, "spell") * pool.size()), pool.size() - 1)]
	manager.hero.spellbook.level_up(chosen)
	site.use_up()
	if manager.spell_upgraded.is_valid():
		manager.spell_upgraded.call(chosen)
	return {}


## The ids of the Hero's spells below their top level. None whose levels change
## nothing (Town Portal), nor one only an artifact casts (Titan's Lightning Bolt).
static func raisable(hero: Hero) -> Array[String]:
	var pool: Array[String] = []
	if hero == null or hero.spellbook == null:
		return pool
	for id: String in hero.spellbook.ids():
		var spell := hero.spellbook.get_spell(id)
		# Its Ultimate level counts only once Ultimate Spells are unlocked.
		if spell.level < SpellBase.top_level(spell.data) and not SpellData.is_name_only(spell.data) \
				and not SpellData.is_artifact_only(spell.data):
			pool.append(id)
	return pool
