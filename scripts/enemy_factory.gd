class_name EnemyFactory
extends RefCounted
## Turns a raw HoMM3 creature (ContentFilter) into game stats, using the "enemies"
## block of balance.json. Difficulty never changes a plain creature, only how
## many come. Bordered ones (bosses, mini bosses and stacks) get the
## difficulty's resistance (enemies.bordered_resist: to slowing and to Blind and
## Berserk, "resist" in the stats) and, on Impossible+, more Hit Points each
## tier (difficulties.impossible.plus.bordered_hp_mult). The Hero's Spell Power
## cuts that resistance to their Blind and Berserk (resist_cut()).

const BALANCE_PATH := "res://data/balance.json"


## {id, level, hit_points, speed, damage, min_damage, defense, attack, xp, radius, scale, flags}, or {} after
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
		"attack": raw.get("att", 0),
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
		_border(stats, rules)
	return stats


## A Month's boss scaled by AI value (enemies.boss.by_value): its Hit Points
## times boss_ratio() and its blows times boss_ratio() ^ damage_power. Nothing
## without by_value.
## Its Experience goes through boss_experience().
## On a difficulty enemies.life lists, its Hit Points come from life_hit_points()
## instead. Slow ones get more (slow_life_mult()). week: the Week it comes in
## (0: the Month's last, when bosses come).
static func scale_boss(stats: Dictionary, raw: Dictionary, month: int, upgraded: bool, week := 0) -> void:
	stats["xp"] = boss_experience(int(stats["xp"]), month)
	var by: Dictionary = JsonFile.cached_field(BALANCE_PATH, "enemies")["boss"].get("by_value", {})
	if by.is_empty():
		return
	var ratio := boss_ratio(raw, month, upgraded)
	var hits := pow(ratio, float(by["damage_power"])) * blows_mult(month)
	var lives := life_hit_points(raw, "boss", week if week > 0 else month * 4)
	stats["hit_points"] = (lives if lives > 0.0 else stats["hit_points"] * ratio) * slow_life_mult(raw)
	stats["damage"] *= hits
	stats["min_damage"] *= hits


## The Experience a Month's boss gives, of what it is worth: past the Month's
## enemies.boss.xp_soft_cap "from" only the share "over" counts, so an early
## boss doesn't raise the Hero many levels at once. A Month past the list gives all.
static func boss_experience(worth: int, month: int) -> int:
	var caps: Array = JsonFile.cached_field(BALANCE_PATH, "enemies")["boss"].get("xp_soft_cap", [])
	if month < 1 or month > caps.size():
		return worth
	var from := float(caps[month - 1]["from"])
	if worth <= from:
		return worth
	return roundi(from + (worth - from) * float(caps[month - 1]["over"]))


## What a Month's boss's blows are multiplied by on the run's difficulty
## (enemies.boss.by_value.blows_by_month: one per Month, the last standing for
## later ones; 1 where not listed).
static func blows_mult(month: int) -> float:
	var by: Dictionary = JsonFile.cached_field(BALANCE_PATH, "enemies")["boss"].get("by_value", {})
	var months: Array = by.get("blows_by_month", {}).get(Settings.difficulty, [])
	if months.is_empty():
		return 1.0
	return float(months[clampi(month, 1, months.size()) - 1])


## A mini boss's Hit Points from life_hit_points() on a difficulty enemies.life
## lists, its elite bonus's elsewhere; more for a slow one (slow_life_mult()).
## Its blows stay its elite bonus's.
static func scale_mini_boss(stats: Dictionary, raw: Dictionary, week: int) -> void:
	var lives := life_hit_points(raw, "mini_boss", week)
	stats["hit_points"] = (lives if lives > 0.0 else stats["hit_points"]) * slow_life_mult(raw)


## What a boss's or mini boss's Hit Points are multiplied by for being slow
## (enemies.slow_life): a little for each 10 pixels a second below the fastest
## creature, more for each 10 below the Hero's base speed, the bonus divided by
## its danger() and times the difficulty's share (by_difficulty). 1 without one.
static func slow_life_mult(raw: Dictionary) -> float:
	var rules: Dictionary = JsonFile.cached_field(BALANCE_PATH, "enemies")
	var slow: Dictionary = rules.get("slow_life", {})
	var share := float(slow.get("by_difficulty", {}).get(Settings.difficulty, 0.0))
	if share <= 0.0:
		return 1.0
	var points: Array = rules["speed_curve"]
	var fastest := float(points[points.size() - 1][1])
	var hero := float(JsonFile.cached_field(BALANCE_PATH, "stats")["base"]["move_speed"])
	var speed := curve(points, raw["speed"])
	var above := maxf(fastest - maxf(speed, hero), 0.0) * float(slow["above_hero"])
	var below := maxf(hero - speed, 0.0) * float(slow["below_hero"])
	return 1.0 + (above + below) / 10.0 / danger(raw) * share


## The Hit Points a boss or mini boss (kind) of raw has in this Week by
## enemies.life: the damage a typical army deals a second then (army_dps()),
## times the seconds it should live on the run's difficulty (a number, or one
## per Month, the last standing for later ones), over its danger
## (enemies.boss.by_value.danger), times Impossible+'s bordered_hp_mult. 0 on a
## difficulty life doesn't list.
static func life_hit_points(raw: Dictionary, kind: String, week: int) -> float:
	var life := _life()
	var listed: Variant = life.get(kind + "_seconds", {}).get(Settings.difficulty, 0.0)
	var seconds := 0.0
	if listed is Array and not (listed as Array).is_empty():
		seconds = float(listed[clampi(ceili(week / 4.0), 1, (listed as Array).size()) - 1])
	elif not listed is Array:
		seconds = float(listed)
	if seconds <= 0.0:
		return 0.0
	return army_dps(week) * seconds / danger(raw) * Settings.plus_mult("bordered_hp_mult")


## The damage a second a typical army of the run's difficulty deals a boss in
## this Week (enemies.life.army_dps: one number per Month, at its boss's Week;
## Week 1 at week_one of Month 1's; straight lines between, flat past the last).
## 0 on a difficulty it doesn't list.
static func army_dps(week: int) -> float:
	var life := _life()
	var months: Array = life.get("army_dps", {}).get(Settings.difficulty, [])
	if months.is_empty():
		return 0.0
	var points: Array = [[1.0, float(months[0]) * float(life.get("week_one", 1.0))]]
	for i in months.size():
		points.append([4.0 * (i + 1), float(months[i])])
	return curve(points, float(week))


## How much deadlier than its AI value says a creature is as a boss
## (enemies.boss.by_value.danger), 1 for most.
static func danger(raw: Dictionary) -> float:
	var by: Dictionary = JsonFile.cached_field(BALANCE_PATH, "enemies")["boss"].get("by_value", {})
	return maxf(float(by.get("danger", {}).get(raw["id"], 1.0)), 0.01)


# enemies.life, or {}.
static func _life() -> Dictionary:
	var rules: Variant = JsonFile.cached_field(BALANCE_PATH, "enemies")
	var life: Variant = rules.get("life") if rules is Dictionary else null
	return life if life is Dictionary else {}


## How much a Month's boss of raw is scaled: the mean AI value of the Towns'
## level 7 creatures (upgraded ones when upgraded) times the difficulty's
## factor for the Month, over raw's AI value times its danger, within least
## and most. 1 without enemies.boss.by_value.
static func boss_ratio(raw: Dictionary, month: int, upgraded: bool) -> float:
	var by: Dictionary = JsonFile.cached_field(BALANCE_PATH, "enemies")["boss"].get("by_value", {})
	if by.is_empty():
		return 1.0
	var months: Array = by["by_difficulty"].get(Settings.difficulty, [1.0])
	var factor := float(months[clampi(month, 1, months.size()) - 1])
	var ratio := _town_level7_value(upgraded) * factor / (maxf(float(raw["ai_value"]), 1.0) * danger(raw))
	return clampf(ratio, float(by["least"]), float(by["most"]))


# The mean AI value of the Towns' level 7 creatures, base or upgraded.
static func _town_level7_value(upgraded: bool) -> float:
	var total := 0.0
	var count := 0
	for creature: Dictionary in ContentFilter.all_creatures():
		if int(creature["level"]) == 7 and creature["town"] != ContentFilter.NEUTRAL and bool(creature["upgraded"]) == upgraded:
			total += float(creature["ai_value"])
			count += 1
	return total / count if count > 0 else 1.0


## The share of a bordered creature's resistance (Creature.control_resist) that
## Blind or Berserk cast with this Spell Power takes off (enemies.resist_cut).
static func resist_cut(spell_power: float) -> float:
	var rules: Variant = JsonFile.cached_field(BALANCE_PATH, "enemies")
	var cut: Variant = rules.get("resist_cut") if rules is Dictionary else null
	if not cut is Dictionary:
		return 0.0
	return clampf(float(cut["per_spell_power"]) * maxf(spell_power, 0.0), 0.0, float(cut["most"]))


# A bordered creature's share of the difficulty: resistance and, on
# Impossible+, more Hit Points.
static func _border(stats: Dictionary, rules: Dictionary) -> void:
	var resist := float(rules.get("bordered_resist", {}).get(Settings.difficulty, 0.0))
	if resist > 0.0:
		stats["resist"] = resist
	stats["hit_points"] *= Settings.plus_mult("bordered_hp_mult")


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
	var rules: Variant = JsonFile.cached_field(BALANCE_PATH, "enemies")
	_border(stats, rules if rules is Dictionary else {})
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
