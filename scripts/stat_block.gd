class_name StatBlock
extends RefCounted
## Derived stats: (base + flat modifiers) x (1 + percent modifiers), then limited.
## Percent values are fractions, so 0.2 is +20%. Primary skills are turned into
## flat modifiers using the mapping in balance.json. A limit with soft_from gives
## diminishing returns past it.

signal changed

const BALANCE_PATH := "res://data/balance.json"
const PRIMARY_SOURCE := "primary_skills"
const KINDS: Array[String] = ["flat", "percent"]
const FILTER_KEYS: Array[String] = ["school", "behavior"]

var _base: Dictionary = {}
var _primary_map: Dictionary = {}
var _limits: Dictionary = {}
var _primary: Dictionary = {}
## Points worn on top of the primary skills, from artifacts.
var _bonus: Dictionary = {}
var _modifiers: Array[Dictionary] = []
## get_stat() answers until a modifier changes: by stat, or [stat, filter].
var _known: Dictionary = {}


func _init() -> void:
	var rules: Variant = JsonFile.load_field(BALANCE_PATH, "stats")
	if rules is Dictionary:
		_base = rules.get("base", {})
		_primary_map = rules.get("primary_skills", {})
		_limits = rules.get("limits", {})


## {attack, defense, spell_power, knowledge}. Replaces the previous values.
func set_primary_skills(skills: Dictionary) -> void:
	_primary = skills.duplicate()
	_apply_primary()


## Points on top of the Hero's own, which may be negative. Replaces the previous ones.
func set_primary_bonus(bonus: Dictionary) -> void:
	_bonus = bonus.duplicate()
	_apply_primary()


# Works out afresh what the primary skills, with what is worn, add to every stat.
func _apply_primary() -> void:
	var skills := primary_skills()
	_erase(PRIMARY_SOURCE)
	for skill: String in skills:
		if not _primary_map.has(skill):
			push_error("%s: missing field 'stats.primary_skills.%s'" % [BALANCE_PATH, skill])
			continue
		for rule: Dictionary in _primary_map[skill]:
			_add(PRIMARY_SOURCE, rule["stat"], "flat",
					rule["per_point"] * _effective(rule, skills[skill]), {})
	changed.emit()


# Diminishing returns, where a rule has them: points past soft_cap count for
# only beyond_factor each.
func _effective(rule: Dictionary, points: float) -> float:
	if not rule.has("soft_cap") or points <= rule["soft_cap"]:
		return points
	return rule["soft_cap"] + (points - rule["soft_cap"]) * rule.get("beyond_factor", 1.0)


## With what is worn counted in, and never below nothing.
func primary_skills() -> Dictionary:
	var result := _primary.duplicate()
	for skill: String in _bonus:
		result[skill] = maxi(int(result.get(skill, 0)) + int(_bonus[skill]), 0)
	return result


## The Hero's own, without what is worn.
func base_primary_skills() -> Dictionary:
	return _primary.duplicate()


func stat_names() -> Array:
	return _base.keys()


## A filtered modifier counts only when get_stat is asked with a matching filter.
func add_modifier(source_id: String, stat: String, kind: String, value: float,
		filter: Dictionary = {}) -> void:
	if not _base.has(stat):
		push_error("StatBlock: unknown stat '%s'" % stat)
		return
	if not kind in KINDS:
		push_error("StatBlock: kind must be one of %s, got '%s'" % [KINDS, kind])
		return
	if not filter.keys().all(func(key: String) -> bool: return key in FILTER_KEYS):
		push_error("StatBlock: filter keys must be from %s, got %s" % [FILTER_KEYS, filter.keys()])
		return
	_add(source_id, stat, kind, value, filter)
	changed.emit()


## Takes off every modifier added under source_id.
func remove_modifiers(source_id: String) -> void:
	_erase(source_id)
	changed.emit()


## A stat's value: (base + flat modifiers) x (1 + percent modifiers), held
## within its limits. With a filter ({school: "fire"}), modifiers for that
## filter count as well. Answers are kept until a modifier changes.
func get_stat(stat: String, filter: Dictionary = {}) -> float:
	var key: Variant = stat if filter.is_empty() else [stat, filter]
	var known: Variant = _known.get(key)
	if known != null:
		return known
	if not _base.has(stat):
		push_error("StatBlock: unknown stat '%s'" % stat)
		return 0.0
	var flat: float = _base[stat]
	var percent := 0.0
	# For a spell of all schools: {kind -> {school -> total}}; only the best counts.
	var by_school := {"flat": {}, "percent": {}}
	for modifier in _modifiers:
		if modifier["stat"] != stat:
			continue
		var school: String = modifier["filter"].get("school", "")
		if query_school_is_all(filter) and not school.is_empty():
			var rest: Dictionary = modifier["filter"].duplicate()
			rest.erase("school")
			if _matches(rest, filter):
				var totals: Dictionary = by_school[modifier["kind"]]
				totals[school] = totals.get(school, 0.0) + modifier["value"]
		elif _matches(modifier["filter"], filter):
			if modifier["kind"] == "flat":
				flat += modifier["value"]
			else:
				percent += modifier["value"]
	flat += _best(by_school["flat"])
	percent += _best(by_school["percent"])
	var result := _limited(stat, flat * (1.0 + percent))
	# A copy of the filter, so the caller changing theirs leaves the key alone.
	_known[stat if filter.is_empty() else [stat, filter.duplicate()]] = result
	return result


## A stat's value as get_stat() gives it without a filter, leaving out what one
## source adds (WarMachines: Archery doesn't help a Ballista).
func get_stat_without(stat: String, source_id: String) -> float:
	var flat: float = _base.get(stat, 0.0)
	var percent := 0.0
	for modifier in _modifiers:
		if modifier["stat"] != stat or modifier["source"] == source_id or not modifier["filter"].is_empty():
			continue
		if modifier["kind"] == "flat":
			flat += modifier["value"]
		else:
			percent += modifier["value"]
	return _limited(stat, flat * (1.0 + percent))


# A value held within its stat's limits. With soft_from, what is past it counts
# for less and less, so the value nears max but never reaches it.
func _limited(stat: String, value: float) -> float:
	var limit: Dictionary = _limits.get(stat, {})
	if limit.has("soft_from") and limit.has("max") and value > float(limit["soft_from"]):
		var room := float(limit["max"]) - float(limit["soft_from"])
		return float(limit["soft_from"]) + room * (1.0 - exp(-(value - float(limit["soft_from"])) / room))
	return clampf(value, limit.get("min", -INF), limit.get("max", INF))


## The flat, unfiltered modifiers of a stat, as {source, value}, for telling
## what makes up a number.
func flat_sources(stat: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for modifier in _modifiers:
		if modifier["stat"] == stat and modifier["kind"] == "flat" and modifier["filter"].is_empty():
			result.append({"source": modifier["source"], "value": modifier["value"]})
	return result


## Whether the query is for a spell of all schools (Magic Arrow and the like).
func query_school_is_all(filter: Dictionary) -> bool:
	return filter.get("school") == "all"


# The largest change, whichever way it points.
func _best(totals: Dictionary) -> float:
	var best := 0.0
	for value: float in totals.values():
		if absf(value) > absf(best):
			best = value
	return best


# Whether a modifier's filter is met by the query: every key it names has the same value there.
func _matches(required: Dictionary, query: Dictionary) -> bool:
	for key: String in required:
		if query.get(key) != required[key]:
			return false
	return true


# Adds a modifier without checking it, and forgets the kept answers.
func _add(source_id: String, stat: String, kind: String, value: float, filter: Dictionary) -> void:
	_modifiers.append({"source": source_id, "stat": stat, "kind": kind, "value": value,
			"filter": filter.duplicate()})
	_known.clear()


# Drops a source's modifiers, and forgets the kept answers.
func _erase(source_id: String) -> void:
	_modifiers.assign(_modifiers.filter(
			func(modifier: Dictionary) -> bool: return modifier["source"] != source_id))
	_known.clear()
