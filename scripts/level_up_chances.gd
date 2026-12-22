class_name LevelUpChances
extends RefCounted
## The odds LevelUpPool draws by, for reading (the Mage Guild's tables): how
## likely each new secondary skill is for each class, and each new spell of a
## spell level for each Town. Luck is left out (progression.json, luck_flatten).

const KINDS: Array[String] = ["might", "magic"]


## Every class in its Town's order, Might before Magic: {id, name, town, town_name}.
static func classes() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for town: Dictionary in ContentFilter.towns():
		for kind in KINDS:
			var title: Variant = town["hero_classes"].get(kind)
			if title is String:
				result.append({"id": title.to_lower().replace(" ", "_"), "name": title,
						"town": town["id"], "town_name": town["name"]})
	return result


## The secondary skills in the game.
static func skills() -> Array:
	return SkillManager.all().filter(func(skill: Dictionary) -> bool: return skill["status"] == "enabled")


## Each skill's share (0 to 1) of what a class is offered, for a Hero with no
## skills yet, by id; 0 for one the class is never offered. The Town's favored
## skill (MageGuild) counts as the level-up counts it.
static func skill_shares(class_id: String, town_id: String) -> Dictionary:
	var weights := {}
	var entries: Variant = JsonFile.load_field(LevelUpPool.CLASSES_PATH, "classes")
	if entries is Array:
		for entry: Dictionary in entries:
			if entry["id"] == class_id:
				weights = entry.get("skill_weights", {})
	var favored := MageGuild.favored(town_id)
	var result := {}
	for skill: Dictionary in skills():
		var id: String = skill["id"]
		result[id] = float(weights.get(id, 0)) * (MageGuild.total(town_id, "favored_weight") if id == favored else 1.0)
	return _shares(result)


## The spell levels there are new spells of.
static func spell_levels() -> Array[int]:
	var result: Array[int] = []
	for level in range(1, 6):
		if not spells(level).is_empty():
			result.append(level)
	return result


## The spells of a level that can be learned in a run.
static func spells(level: int) -> Array:
	return SpellData.all().filter(func(spell: Dictionary) -> bool:
		return int(spell["spell_level"]) == level and spell["status"] == "enabled" \
				and SpellData.is_offered(spell) and not SpellData.is_artifact_only(spell))


## Each spell's share (0 to 1) of a level's new spells for a Town's Heroes, by
## id; 0 for one the Town bans. One always offered (Town Portal) has 1 and is
## no part of the others' shares, as it is not drawn.
static func spell_shares(level: int, town_id: String) -> Dictionary:
	var rules := JsonFile.load_dict(LevelUpPool.PATH)
	var guild_top := ContentFilter.guild_top_level(town_id)
	var drawn := {}
	var sure := {}
	for spell: Dictionary in spells(level):
		if SpellData.is_always_offered(spell):
			sure[spell["id"]] = 1.0
		else:
			drawn[spell["id"]] = LevelUpPool.spell_chance(spell, town_id, rules, guild_top)
	return _shares(drawn).merged(sure)


# Weights as shares of their sum.
static func _shares(weights: Dictionary) -> Dictionary:
	var total := 0.0
	for id: String in weights:
		total += maxf(weights[id], 0.0)
	var result := {}
	for id: String in weights:
		result[id] = maxf(weights[id], 0.0) / total if total > 0.0 else 0.0
	return result
