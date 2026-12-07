class_name Scholar
extends RefCounted
## Scholar: each Monday the Hero studies their own Spellbook, and one known spell
## of a spell level up to study_spell_level that isn't at Expert yet rises a
## level. The lowest spell level goes first, so it helps the weak ones.


## Studies for the Week. Returns the line for the Week's message, or "" when
## nothing was learned. Week 1 opens the run, so it brings nothing.
static func study(hero: Hero, week: int) -> String:
	var limit := int(hero.stats.get_stat("study_spell_level"))
	if week <= 1 or limit <= 0:
		return ""
	var lowest := limit + 1
	var pool: Array[String] = []
	for id: String in hero.spellbook.ids():
		var spell := hero.spellbook.get_spell(id)
		var spell_level := int(spell.data["spell_level"])
		if spell_level > limit or spell.level >= SpellBase.top_level(spell.data) or SpellData.is_name_only(spell.data):
			continue
		if spell_level < lowest:
			lowest = spell_level
			pool.clear()
		if spell_level == lowest:
			pool.append(id)
	if pool.is_empty():
		return ""
	var chosen := pool[Rng.randi_range(0, pool.size() - 1)]
	hero.spellbook.level_up(chosen)
	var spell := hero.spellbook.get_spell(chosen)
	return UIText.t("Scholar: %s rises to %s") % [spell.data["name"],
			LevelUpPool.LEVEL_NAMES[clampi(spell.level, 1, LevelUpPool.LEVEL_NAMES.size()) - 1]]
