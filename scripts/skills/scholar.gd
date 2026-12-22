class_name Scholar
extends RefCounted
## Scholar: each Monday the Hero studies their own Spellbook, and one known spell
## of a spell level up to study_spell_level that isn't at Expert yet rises a
## level. The lowest spell level goes first, so it helps the weak ones. Ultimate
## (study_choice): the player chooses the spell in a window (request), or has
## chance choose among all of them for the rest of the run (Hero.study_by_chance).

const COLUMNS := 6


## Studies for the Week. Returns the line for the Week's message, or "" when
## nothing was learned. Week 1 opens the run, so it brings nothing.
static func study(hero: Hero, week: int) -> String:
	var limit := int(hero.stats.get_stat("study_spell_level"))
	if week <= 1 or limit <= 0:
		return ""
	var can_rise := candidates(hero)
	if can_rise.is_empty():
		return ""
	if hero.stats.get_stat("study_choice") > 0.0:
		return raise_any(hero)
	var lowest := _spell_level(hero, can_rise[0])
	var pool := can_rise.filter(func(id: String) -> bool: return _spell_level(hero, id) == lowest)
	return raise(hero, pool[Rng.randi_range(0, pool.size() - 1)])


## The spells study could raise, the lowest spell level first, in the
## Spellbook's order within a level.
static func candidates(hero: Hero) -> Array[String]:
	var limit := int(hero.stats.get_stat("study_spell_level"))
	var result: Array[String] = []
	for at in range(1, limit + 1):
		for id: String in hero.spellbook.ids():
			var spell := hero.spellbook.get_spell(id)
			if int(spell.data["spell_level"]) == at and spell.level < SpellBase.top_level(spell.data) \
					and not SpellData.is_name_only(spell.data) and not SpellData.is_artifact_only(spell.data):
				result.append(id)
	return result


## Raises one of the spells that can rise, whatever its level, by chance.
static func raise_any(hero: Hero) -> String:
	var pool := candidates(hero)
	return raise(hero, pool[Rng.randi_range(0, pool.size() - 1)])


## The window's answer: the spell chosen rises, or one by chance when its box
## was ticked.
static func answered(hero: Hero, chosen: String) -> String:
	return raise_any(hero) if hero.study_by_chance else raise(hero, chosen)


## Whether this Week's study asks the player: Ultimate Scholar with more than
## one spell to choose from, and the window not ticked away.
static func asks(hero: Hero, week: int) -> bool:
	return week > 1 and not hero.study_by_chance and hero.stats.get_stat("study_choice") > 0.0 and candidates(hero).size() > 1


## The window that asks (MapObjectWindow's request): a card for each spell, with
## the level it would rise to and that level's text.
static func request(hero: Hero) -> Dictionary:
	var choices: Array[Dictionary] = []
	for id in candidates(hero):
		var spell := hero.spellbook.get_spell(id)
		var texts := SpellData.level_texts(spell.data)
		choices.append({"id": id, "icon": "spell/" + id, "name": spell.data["name"],
				"detail": LevelUpPool.LEVEL_NAMES[spell.level], "description": texts[spell.level] if spell.level < texts.size() else ""})
	return {"title": UIText.t("Scholar"), "text": UIText.t("Choose a spell to raise a level."), "choices": choices,
			"per_row": COLUMNS, "on_skip": func() -> void: hero.study_by_chance = true,
			"skip_text": "Choose randomly for me",
			"skip_hint": "For the rest of this run, a random spell each Monday."}


# A known spell's own level in HoMM3, 1 to 5.
static func _spell_level(hero: Hero, id: String) -> int:
	return int(hero.spellbook.get_spell(id).data["spell_level"])


## Raises a spell a level. Returns the line that says so.
static func raise(hero: Hero, chosen: String) -> String:
	hero.spellbook.level_up(chosen)
	var spell := hero.spellbook.get_spell(chosen)
	return UIText.t("Scholar: %s rises to %s") % [spell.data["name"],
			LevelUpPool.LEVEL_NAMES[clampi(spell.level, 1, LevelUpPool.LEVEL_NAMES.size()) - 1]]
