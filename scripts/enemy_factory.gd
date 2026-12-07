class_name EnemyFactory
extends RefCounted
## Turns a raw HoMM3 creature (ContentFilter) into game stats, using the "enemies"
## block of balance.json. Difficulty never changes them, only how many come.

const BALANCE_PATH := "res://data/balance.json"


## {id, level, hit_points, speed, damage, min_damage, xp, radius, scale, flags}, or {} after
## an error. elite is "", "mini_boss" or "boss": tougher, harder hitting, larger.
## Stacks (several of a creature in one body) are made by create_stack().
static func create(raw: Dictionary, elite := "") -> Dictionary:
	var rules: Variant = JsonFile.cached_field(BALANCE_PATH, "enemies")
	if not rules is Dictionary:
		return {}
	var level := int(raw["level"])
	var stats := {
		"id": raw["id"],
		"level": level,
		"hit_points": raw["hp"] * rules["hp_scale"],
		"speed": curve(rules["speed_curve"], raw["speed"]),
		"damage": (raw["dmg_min"] + raw["dmg_max"]) / 2.0 * rules["damage_scale"],
		"min_damage": raw["dmg_min"] * rules["damage_scale"],
		"defense": raw["def"],
		"xp": maxi(roundi(raw["ai_value"] * rules["xp_scale"] * xp_level_mult(rules, level)), 1),
		"radius": rules["radius_base"] + rules["radius_per_level"] * level,
		"scale": rules["level_scale"][level - 1],
		"flags": raw["flags"].duplicate(),
	}
	if not elite.is_empty():
		var bonus: Dictionary = rules[elite]
		stats["hit_points"] *= bonus["hp"]
		stats["damage"] *= bonus["damage"]
		stats["min_damage"] *= bonus["damage"]
		# Rounded, not cut: a share such as 2.5 counts in full.
		stats["xp"] = maxi(roundi(stats["xp"] * float(bonus["xp"])), 1)
		stats["scale"] *= bonus["scale"]
		stats["radius"] *= bonus["scale"]
		stats["boss"] = true
		stats["elite"] = elite
	return stats


## A stack: count of a creature in one body, as a HoMM3 stack (enemies.stacks;
## tier is "blue" or "red"). It has the Hit Points and gives the Experience of
## that many. Its hits are set from the Week's creature, not its own: the
## tier's damage times a hit of week_raw (more for a larger red stack), and
## never less than its own. Its elite is its HoMM3 size name (stack_size()), and
## "stack" holds the count and "stack_tier" the tier ("blue" or "red"). It is not a boss. {} after an error.
static func create_stack(raw: Dictionary, tier: String, count: int, week_raw: Dictionary) -> Dictionary:
	var stats := create(raw)
	var week := create(week_raw)
	var look: Dictionary = stack_rules().get(tier, {})
	if stats.is_empty() or week.is_empty() or look.is_empty():
		return {}
	count = maxi(count, 1)
	var share := _stack_share(look["count"], count)
	var hit: float = week["damage"] * lerpf(look["damage"][0], look["damage"][1], share)
	var harder := maxf(hit / maxf(stats["damage"], 0.001), 1.0)
	var larger := lerpf(look["scale"][0], look["scale"][1], share)
	stats["hit_points"] *= count
	stats["damage"] *= harder
	stats["min_damage"] *= harder
	stats["xp"] *= count
	stats["scale"] *= larger
	stats["radius"] *= larger
	stats["elite"] = stack_size(count)
	stats["stack"] = count
	stats["stack_tier"] = tier
	return stats


## enemies.stacks, or {}.
static func stack_rules() -> Dictionary:
	var rules: Variant = JsonFile.cached_field(BALANCE_PATH, "enemies")
	return rules.get("stacks", {}) if rules is Dictionary else {}


## HoMM3's name for a stack of this many (enemies.stacks.sizes): "several",
## "pack", "horde" and so on; "" below the first.
static func stack_size(count: int) -> String:
	var size := ""
	for entry: Array in stack_rules().get("sizes", []):
		if count >= int(entry[0]):
			size = entry[1]
	return size


## The AI value a stack is worth, and costs a wave: that of all its creatures.
static func stack_cost(raw: Dictionary, count: int) -> float:
	return maxf(float(raw["ai_value"]), 1.0) * maxi(count, 1)


# Where count lies between a tier's smallest and largest stack, from 0 to 1,
# each doubling counting the same.
static func _stack_share(limits: Array, count: int) -> float:
	var least := maxf(float(limits[0]), 1.0)
	var most := float(limits[1])
	if most <= least:
		return 0.0
	return clampf(log(count / least) / log(most / least), 0.0, 1.0)


## enemies.xp_level_mult's share for a creature level, 1 when it isn't listed.
static func xp_level_mult(rules: Dictionary, level: int) -> float:
	var mults: Array = rules.get("xp_level_mult", [])
	return float(mults[level - 1]) if level >= 1 and level <= mults.size() else 1.0


## Straight lines between [x, y] points, flat beyond the ends.
static func curve(points: Array, x: float) -> float:
	var previous: Array = points[0]
	if x <= previous[0]:
		return previous[1]
	for point: Array in points:
		if x <= point[0]:
			return remap(x, previous[0], point[0], previous[1], point[1])
		previous = point
	return previous[1]
