class_name SkillManager
extends RefCounted
## The Hero's secondary skills. The modifiers of a skill's current level are put
## on the StatBlock under the source "skill_<id>".

const PATH := "res://data/skills.json"
const SPECIALTY_SOURCE := "specialty"
## The Secondary Hero's specialty's modifiers (Ultimate Heroes).
const SECONDARY_SOURCE := "secondary_specialty"
const BALANCE_PATH := "res://data/balance.json"

var _stats: StatBlock
var _levels: Dictionary[String, int] = {}
## The Hero's specialty, {skill or spell, per_level}, and the Hero level it counts.
var _specialty: Dictionary = {}
## The Secondary Hero's specialty (Ultimate Heroes), {} without one.
var _secondary: Dictionary = {}
## Creature id -> its entry, for creature specialties, once looked up.
var _creature_entries: Dictionary = {}
var _hero_level := 1
## The Hero level as specialties count it (counted_level()).
var _counted_level := 1.0


## The skill's entry, or {} when there is no such id.
static func find(skill_id: String) -> Dictionary:
	for skill: Dictionary in all():
		if skill["id"] == skill_id:
			return skill
	return {}


## What the skill does at a level (1 to 3), or "" when the level has no text.
## "{gold}" in it is the gold that level gives (a stat starting with "gold_").
## The flavor line (description) is never shown for now.
static func level_text(skill: Dictionary, at_level: int) -> String:
	var texts: Array = skill.get("level_descriptions", [])
	if at_level < 1 or at_level > texts.size():
		return ""
	var text: String = texts[at_level - 1]
	var levels: Array = skill.get("levels", [])
	if "{gold}" in text and at_level <= levels.size():
		for modifier: Dictionary in levels[at_level - 1]:
			if String(modifier.get("stat", "")).begins_with("gold_"):
				text = text.replace("{gold}", str(roundi(float(modifier["value"]))))
	return text


## The highest level the skill may reach now: its 4th, Ultimate, only once
## Ultimate Skills are unlocked (docs/ULTIMATE-PLAN.md).
static func top_level(skill: Dictionary) -> int:
	return Ultimate.top_level(int(skill.get("max_level", 0)), "skills")


## Every skill in skills.json, built or not (see each one's status).
static func all() -> Array:
	var skills: Variant = JsonFile.cached_field(PATH, "skills")
	return skills if skills is Array else []


## Starts afresh on a Hero's StatBlock: no skills, no specialty, Hero level 1.
## Whatever this manager put on its previous StatBlock is taken off.
func setup(stats: StatBlock) -> void:
	if _stats != null:
		for id: String in _levels.keys():
			_stats.remove_modifiers("skill_" + id)
		_stats.remove_modifiers(SPECIALTY_SOURCE)
		_stats.remove_modifiers(SECONDARY_SOURCE)
	_levels.clear()
	_stats = stats
	_specialty = {}
	_secondary = {}
	_hero_level = 1
	_counted_level = 1.0


## A HoMM3 specialty. For a skill, its bonus grows by per_level of itself for
## each Hero level; for a spell, see spell_mult(); a stat gains per_level
## (percent) for each Hero level, or a flat value at every level.
func set_specialty(specialty: Dictionary) -> void:
	_specialty = specialty
	_refresh_specialty()


## The Secondary Hero's specialty (Ultimate Heroes), which works beside the
## Hero's own as set_specialty's does. {} for none.
func set_secondary_specialty(specialty: Dictionary) -> void:
	_secondary = specialty
	_refresh_specialty()


## The Secondary Hero's specialty, or {} without one.
func secondary_specialty() -> Dictionary:
	return _secondary.duplicate()


## The Hero's level, which specialties grow with.
func set_hero_level(level: int) -> void:
	_hero_level = level
	_counted_level = counted(level)
	_refresh_specialty()


## The Hero's level.
func hero_level() -> int:
	return _hero_level


## The Hero level as specialties count it now.
func counted_level() -> float:
	return _counted_level


## How late Hero levels count for a specialty, in a line; "" when all count in full.
static func level_note() -> String:
	var rules: Dictionary = JsonFile.cached_field(BALANCE_PATH, "specialties")
	if int(rules.get("full_levels", 0)) <= 0 or float(rules.get("past_share", 1.0)) >= 1.0:
		return ""
	return UIText.t("Past Hero level %d, a level counts %d%%.") % [int(rules["full_levels"]),
			roundi(float(rules["past_share"]) * 100.0)]


## A Hero level as specialties count it: each level in full up to full_levels,
## each one past it as past_share of a level (balance.json specialties).
static func counted(level: int) -> float:
	var rules: Dictionary = JsonFile.cached_field(BALANCE_PATH, "specialties")
	var full := float(rules.get("full_levels", 0))
	if full <= 0.0 or level <= full:
		return float(level)
	return full + (level - full) * float(rules.get("past_share", 1.0))


## The specialty's skill id, or "".
func specialty_skill() -> String:
	return _specialty.get("skill", "")


## The specialty's spell id, or "".
func specialty_spell() -> String:
	return _specialty.get("spell", "")


## The specialty's stat, or "".
func specialty_stat() -> String:
	return _specialty.get("stat", "")


## The specialty's war machine id, or "".
func specialty_war_machine() -> String:
	return _specialty.get("war_machine", "")


## The war machines of both specialties, the Hero's and the Secondary Hero's.
func specialty_war_machines() -> Array:
	return _specialties().map(func(entry: Dictionary) -> String: return entry.get("war_machine", "")).filter(
			func(id: String) -> bool: return not id.is_empty())


## The specialty's resource id, or "".
func specialty_resource() -> String:
	return _specialty.get("resource", "")


## The specialty's creature id, or "".
func specialty_creature() -> String:
	return _specialty.get("creature", "")


## The creature specialty's creature entry, or {}.
func specialty_creature_entry() -> Dictionary:
	return _creature_of(specialty_creature())


## A creature's entry by id, as creature specialties name them, or {}.
func creature_entry(id: String) -> Dictionary:
	return _creature_of(id)


## Whether a creature specialty, the Hero's or the Secondary Hero's, covers this
## creature: as in HoMM3, the named creature and its upgrade, so the same Town
## and level.
func is_specialty_creature(creature: Dictionary) -> bool:
	for entry: Dictionary in _specialties():
		var named := _creature_of(entry.get("creature", ""))
		if not named.is_empty() and creature.get("town", "") == named["town"] \
				and int(creature.get("level", 0)) == int(named["level"]):
			return true
	return false


## Attack or Defense ("att" or "def") a creature specialty adds to a creature.
## HoMM3: 5% of the creature's own for each whole time its level goes into the
## Hero's, rounded up; stat_mult (balance.json allies.specialty) scales the 5%.
func creature_stat_bonus(creature: Dictionary, stat: String) -> float:
	if not is_specialty_creature(creature):
		return 0.0
	var rules: Dictionary = AllyManager.rules()["specialty"]
	var steps := floori(_counted_level / maxi(int(creature.get("level", 1)), 1))
	var percent: float = float(rules["percent_per_step"]) * float(rules["stat_mult"]) * steps
	return maxf(ceilf(float(creature.get(stat, 0)) * percent / 100.0 - 0.0001), 0.0)


## The share a creature specialty adds to the weekly growth of a creature's
## level (balance.json allies.specialty.growth_by_level), 0 for other creatures.
func creature_growth_share(creature: Dictionary) -> float:
	if not is_specialty_creature(creature):
		return 0.0
	var listed: Array = AllyManager.rules()["specialty"].get("growth_by_level", [])
	var level := int(creature.get("level", 0))
	return float(listed[level - 1]) if level >= 1 and level <= listed.size() else 0.0


## Speed a creature specialty adds to a creature (HoMM3: +1).
func creature_speed_bonus(creature: Dictionary) -> float:
	if not is_specialty_creature(creature):
		return 0.0
	return float(AllyManager.rules()["specialty"]["speed"])


## The specialty's {name, icon} for a stat specialty, or the whole entry.
func specialty() -> Dictionary:
	return _specialty.duplicate()


## Both specialties, the Hero's first; those that are empty left out.
func specialties() -> Array[Dictionary]:
	return _specialties()


## What a specialty multiplies this spell's damage by against a creature of the
## given level: as in HoMM3, more against weaker ones. Two specialties in the
## same spell add up.
func spell_mult(spell_id: String, creature_level: int) -> float:
	var mult := 1.0
	for entry: Dictionary in _specialties():
		if entry.get("spell", "") == spell_id:
			mult += float(entry.get("per_level", 0.0)) * _counted_level / maxi(creature_level, 1)
	return mult


## The skill whose specialists get more from captured mines, or "".
static func mine_skill() -> String:
	return String(JsonFile.cached_field(BALANCE_PATH, "specialties").get("mines", {}).get("skill", ""))


## What the specialties multiply a captured mine's share of the run's resources
## by (balance.json specialties.mines): 1.0 without that skill as specialty.
func mine_mult() -> float:
	var rules: Dictionary = JsonFile.cached_field(BALANCE_PATH, "specialties").get("mines", {})
	var skill := String(rules.get("skill", ""))
	var mult := 1.0
	for entry: Dictionary in _specialties():
		if not skill.is_empty() and entry.get("skill", "") == skill:
			mult += (_mult_of(entry) - 1.0) * float(rules.get("share", 0.0))
	return mult


## What the specialty multiplies its skill's bonus by now.
func specialty_mult() -> float:
	return _mult_of(_specialty)


## What a specialty (one of specialties()) multiplies its skill's or stat's bonus by now.
func specialty_mult_of(entry: Dictionary) -> float:
	return _mult_of(entry)


# What a specialty multiplies its skill's or stat's bonus by now.
func _mult_of(entry: Dictionary) -> float:
	return 1.0 + float(entry.get("per_level", 0.0)) * _counted_level


# What both specialties multiply this skill's bonus by: added, if both are in it.
func _skill_mult(skill_id: String) -> float:
	var mult := 1.0
	for entry: Dictionary in _specialties():
		if entry.get("skill", "") == skill_id:
			mult += _mult_of(entry) - 1.0
	return mult


# The Hero's specialty and the Secondary Hero's, leaving out any that is empty.
func _specialties() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for entry: Dictionary in [_specialty, _secondary]:
		if not entry.is_empty():
			found.append(entry)
	return found


# A creature's entry by id, or {} for none.
func _creature_of(id: String) -> Dictionary:
	if id.is_empty():
		return {}
	# Kept, as allies ask every frame.
	if not _creature_entries.has(id):
		_creature_entries[id] = {}
		for creature: Dictionary in ContentFilter.all_creatures():
			if creature["id"] == id:
				_creature_entries[id] = creature
	return _creature_entries[id]


# Puts the specialties' modifiers on again for the Hero level now: a skill
# specialty's skill is re-applied with its new multiplier, and a stat
# specialty's modifier replaced.
func _refresh_specialty() -> void:
	for pair: Array in [[_specialty, SPECIALTY_SOURCE], [_secondary, SECONDARY_SOURCE]]:
		var entry: Dictionary = pair[0]
		if _levels.has(entry.get("skill", "")):
			_apply(entry["skill"])
		_stats.remove_modifiers(pair[1])
		var stat: String = entry.get("stat", "")
		if stat.is_empty():
			continue
		if entry.has("value"):
			_stats.add_modifier(pair[1], stat, "flat", float(entry["value"]))
		else:
			_stats.add_modifier(pair[1], stat, "percent", _mult_of(entry) - 1.0)


## Learns a skill at Basic. False if it is unknown or already known.
func acquire(id: String) -> bool:
	if _levels.has(id):
		return false
	if find(id).is_empty():
		push_error("%s: no skill with id '%s'" % [PATH, id])
		return false
	_levels[id] = 1
	_apply(id)
	return true


## False if the skill isn't known or is already at its highest level.
func level_up(id: String) -> bool:
	if not _levels.has(id) or _levels[id] >= top_level(find(id)):
		return false
	_levels[id] += 1
	_apply(id)
	if _levels[id] > Ultimate.BASE_LEVELS:
		SaveData.mark_ultimate_seen("skills", id)
	return true


## 0 for a skill the Hero doesn't have.
func level(id: String) -> int:
	return _levels.get(id, 0)


## The ids of the skills the Hero has.
func ids() -> Array:
	return _levels.keys()


# Puts a skill's modifiers for its current level on the StatBlock, in place of
# the last level's, multiplied by any specialty in it.
func _apply(id: String) -> void:
	_stats.remove_modifiers("skill_" + id)
	# An unbuilt skill can be had but does nothing.
	if find(id).get("status") != "enabled":
		return
	for modifier: Dictionary in find(id)["levels"][_levels[id] - 1]:
		var mult := _skill_mult(id) if modifier.get("specialty", true) else 1.0
		_stats.add_modifier("skill_" + id, modifier["stat"], modifier["kind"], modifier["value"] * mult,
				modifier.get("filter", {}))
