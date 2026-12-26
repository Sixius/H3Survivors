class_name EnemyFactory
extends RefCounted
## Turns a raw HoMM3 creature (ContentFilter) into game stats, using the "enemies"
## block of balance.json. Difficulty never changes a plain creature, only how
## many come. Bordered ones (bosses, mini bosses and stacks) get the
## difficulty's resistance (enemies.bordered_resist: to slowing and to Blind and
## Berserk, "resist" in the stats) and, on Impossible+, more Hit Points each
## tier (difficulties.impossible.plus.bordered_hp_per_tier). The Hero's Spell Power
## cuts that resistance to their Blind and Berserk (resist_cut()).
## A boss's and a mini boss's Hit Points are worked out in one place each
## (boss_life(), mini_boss_life()), whose answer names the rule that set them.

const BALANCE_PATH := "res://data/balance.json"


## Makes stats a creature of the waves: its blows and shots by the difficulty's
## crowd_blows and crowd_shots. For what the waves send, what is raised from
## their dead, a boss's escort and a mine's ambush; not for bosses, banks'
## guards or a castle's garrison.
static func join_crowd(stats: Dictionary) -> void:
	var blows := Settings.crowd_blows()
	stats["damage"] *= blows
	stats["min_damage"] *= blows
	stats["crowd_shots"] = Settings.crowd_shots()
	stats["crowd"] = true


## {id, level, hit_points, speed, damage, min_damage, defense, attack, xp, radius, scale, flags}, or {} after
## an error. elite is "", "mini_boss" or "boss": tougher, harder hitting, larger,
## with the Hit Points of elite_life(). A Month's boss comes from create_boss()
## and a Week's mini boss from create_mini_boss().
## Stacks (several of a creature in one body) are made by create_stack().
static func create(raw: Dictionary, elite := "") -> Dictionary:
	return _build(raw, elite, {} if elite.is_empty() else elite_life(raw, elite))


## A Month's boss of raw: create()'s boss with the Hit Points of boss_life(),
## the blows of boss_blows() and the Experience of boss_experience(). "life" and
## "blows" hold those two answers, which say how each number came about. week:
## the Week it comes in (0: the Month's last, when bosses come). {} after an error.
static func create_boss(raw: Dictionary, month: int, upgraded: bool, week := 0) -> Dictionary:
	var stats := _build(raw, "boss", boss_life(raw, month, upgraded, week))
	if stats.is_empty():
		return {}
	var blows := boss_blows(raw, month, upgraded)
	stats["xp"] = boss_experience(int(stats["xp"]), month)
	stats["damage"] *= blows["mult"]
	stats["min_damage"] *= blows["mult"]
	stats["blows"] = blows
	return stats


## A Week's mini boss of raw: create()'s mini boss with the Hit Points of
## mini_boss_life() ("life" holds its answer). Its blows stay its elite
## bonus's. {} after an error.
static func create_mini_boss(raw: Dictionary, week: int) -> Dictionary:
	return _build(raw, "mini_boss", mini_boss_life(raw, week))


# create(), with the Hit Points an elite gets (life: an answer of elite_life(),
# boss_life() or mini_boss_life(), kept as the stat "life").
static func _build(raw: Dictionary, elite: String, life: Dictionary) -> Dictionary:
	var rules: Variant = JsonFile.cached_field(BALANCE_PATH, "enemies")
	if not rules is Dictionary:
		return {}
	var level := int(raw["level"])
	var stats := {
		"id": raw["id"],
		"level": level,
		"hit_points": base_hp(raw) * rules["hp_scale"],
		"speed": curve(rules["speed_curve"], raw["speed"] + plus_speed(raw)),
		"damage": (raw["dmg_min"] + raw["dmg_max"]) / 2.0 * rules["damage_scale"],
		"min_damage": raw["dmg_min"] * rules["damage_scale"],
		"defense": raw["def"] + plus_points(false, level),
		"attack": raw.get("att", 0) + plus_points(true, level),
		"xp": maxi(roundi(raw["ai_value"] * rules["xp_scale"] * xp_level_mult(rules, level)), 1),
		"radius": rules["radius_base"] + rules["radius_per_level"] * level,
		"scale": rules["level_scale"][level - 1],
		"flags": raw["flags"].duplicate(),
	}
	if not elite.is_empty():
		var bonus: Dictionary = rules[elite]
		stats["hit_points"] = life["hit_points"]
		stats["life"] = life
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


## A creature's HoMM3 Hit Points, with Impossible+'s plus.more_hp from
## plus.more_hp_from.
static func base_hp(raw: Dictionary) -> float:
	return float(raw["hp"]) + (Settings.plus_value("more_hp") if Settings.plus_rule("more_hp_from") else 0.0)


## The HoMM3 Speed Impossible+ adds to a creature: plus.faster_speed from
## plus.faster_from if it is among the slowest plus.faster_share of
## creatures_h3.json; 0 otherwise.
static func plus_speed(raw: Dictionary) -> float:
	if not Settings.plus_rule("faster_from"):
		return 0.0
	return Settings.plus_value("faster_speed") if float(raw["speed"]) <= slow_speed_top() else 0.0


## The highest HoMM3 Speed among the slowest plus.faster_share of all
## creatures: a Speed counts while every creature at it or slower fits within
## the share. Below every Speed when none fits.
static func slow_speed_top() -> float:
	var share := Settings.plus_value("faster_share")
	if _slow_top_share == share:
		return _slow_top
	var speeds: Array[float] = []
	var rows: Variant = JsonFile.cached_field("res://data/creatures_h3.json", "creatures")
	for row: Dictionary in (rows if rows is Array else []):
		speeds.append(float(row["speed"]))
	speeds.sort()
	var top := -1.0
	for i: int in speeds.size():
		var last_at := i == speeds.size() - 1 or speeds[i + 1] > speeds[i]
		if last_at and i + 1 <= share * speeds.size():
			top = speeds[i]
	_slow_top_share = share
	_slow_top = top
	return top


static var _slow_top_share := -1.0
static var _slow_top := -1.0


## The Attack (attack true) or Defense Impossible+ adds to a creature of a
## level: a point every plus.attack_defense_every tiers, Attack and Defense in
## turn, Attack first; each level above the first starts
## plus.attack_defense_level_delay points later. tier: the one that counts now
## unless given.
static func plus_points(attack: bool, level: int, tier := Settings.plus_tier()) -> int:
	var every := int(Settings.plus_value("attack_defense_every"))
	if every <= 0:
		return 0
	var steps := maxi(floori(float(tier) / every)
			- int(Settings.plus_value("attack_defense_level_delay")) * maxi(level - 1, 0), 0)
	return ceili(steps / 2.0) if attack else floori(steps / 2.0)


## The Hit Points of an elite ("boss" or "mini_boss") by its bonus alone, the
## rule "elite": the creature's own (base: base_hp() times enemies.hp_scale) times
## the bonus's hp (elite) times Impossible+'s bordered_hp_per_tier (plus).
## {rule, base, elite, plus, hit_points}; {} after an error.
static func elite_life(raw: Dictionary, elite: String) -> Dictionary:
	var rules: Variant = JsonFile.cached_field(BALANCE_PATH, "enemies")
	if not rules is Dictionary:
		return {}
	var base: float = base_hp(raw) * rules["hp_scale"]
	var bonus := float(rules[elite]["hp"])
	var plus := Settings.plus_growth("bordered_hp_per_tier")
	return {"rule": "elite", "base": base, "elite": bonus, "plus": plus, "hit_points": base * bonus * plus}


## A Month's boss's Hit Points and the rule that set them, one of three:
## "life" on a difficulty and Month enemies.life lists: life_hit_points(), with
##   its parts army_dps, seconds, danger and plus;
## "ai_value" elsewhere: elite_life()'s (with its parts) times boss_ratio() (ratio);
## "elite" without enemies.boss.by_value: elite_life()'s alone.
## The first two are multiplied by slow_life_mult() (slow). week: the Week it
## comes in (0: the Month's last). {rule, hit_points, the rule's parts}.
static func boss_life(raw: Dictionary, month: int, upgraded: bool, week := 0) -> Dictionary:
	var life := elite_life(raw, "boss")
	if life.is_empty() or _by_value().is_empty():
		return life
	var listed := _listed_life(raw, "boss", week if week > 0 else month * 4)
	if not listed.is_empty():
		return listed
	life["rule"] = "ai_value"
	life["ratio"] = boss_ratio(raw, month, upgraded)
	life["slow"] = slow_life_mult(raw, "boss")
	life["hit_points"] = life["hit_points"] * life["ratio"] * life["slow"]
	return life


## A mini boss's Hit Points in this Week and the rule that set them: "life" on a
## difficulty enemies.life lists (life_hit_points(), with its parts army_dps,
## seconds, danger and plus), "elite" elsewhere (elite_life()'s, with its
## parts); both times slow_life_mult() (slow). {rule, hit_points, the rule's parts}.
static func mini_boss_life(raw: Dictionary, week: int) -> Dictionary:
	var listed := _listed_life(raw, "mini_boss", week)
	if not listed.is_empty():
		return listed
	var life := elite_life(raw, "mini_boss")
	if life.is_empty():
		return life
	life["slow"] = slow_life_mult(raw)
	life["hit_points"] = life["hit_points"] * life["slow"]
	return life


# The rule "life" for a boss or mini boss (kind) of raw in this Week, or {}
# where enemies.life gives it no Hit Points.
static func _listed_life(raw: Dictionary, kind: String, week: int) -> Dictionary:
	var lives := life_hit_points(raw, kind, week)
	if lives <= 0.0:
		return {}
	var slow := slow_life_mult(raw, kind)
	return {"rule": "life", "army_dps": army_dps(week), "seconds": life_seconds(kind, week), "danger": danger(raw),
			"plus": Settings.plus_growth("bordered_hp_per_tier"), "slow": slow, "hit_points": lives * slow}


## What a Month's boss's blows are multiplied by, beside its elite bonus's
## damage: boss_ratio() ^ enemies.boss.by_value.damage_power (ratio: the
## ratio itself) times blows_mult() (by_month). {mult, ratio, by_month}; a mult
## of 1 without by_value.
static func boss_blows(raw: Dictionary, month: int, upgraded: bool) -> Dictionary:
	var by := _by_value()
	if by.is_empty():
		return {"mult": 1.0, "ratio": 1.0, "by_month": 1.0}
	var ratio := boss_ratio(raw, month, upgraded)
	var by_month := blows_mult(month)
	return {"mult": pow(ratio, float(by["damage_power"])) * by_month, "ratio": ratio, "by_month": by_month}


# enemies.boss.by_value, or {}.
static func _by_value() -> Dictionary:
	return JsonFile.cached_field(BALANCE_PATH, "enemies")["boss"].get("by_value", {})


# The value for a Month in a list of one per Month, the last standing for
# later ones.
static func _of_month(months: Array, month: int) -> float:
	return float(months[clampi(month, 1, months.size()) - 1])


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
	var months: Array = _by_value().get("blows_by_month", {}).get(Settings.difficulty, [])
	return 1.0 if months.is_empty() else _of_month(months, month)


## What a boss's or mini boss's (kind) Hit Points are multiplied by for being
## slow (enemies.slow_life): a little for each 10 pixels a second below the
## fastest creature, more for each 10 below the Hero's base speed (below_hero; a
## Month's boss below_hero_boss where given), the bonus divided by its danger()
## and times the difficulty's share (by_difficulty). 1 without one.
static func slow_life_mult(raw: Dictionary, kind := "mini_boss") -> float:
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
	var below_rate := float(slow.get("below_hero_boss", slow["below_hero"]) if kind == "boss" else slow["below_hero"])
	var below := maxf(hero - speed, 0.0) * below_rate
	return 1.0 + (above + below) / 10.0 / danger(raw) * share


## The Hit Points a boss or mini boss (kind) of raw has in this Week by
## enemies.life: the damage a typical army deals a second then (army_dps()),
## times the seconds it should live (life_seconds()), over its danger
## (enemies.boss.by_value.danger), times Impossible+'s bordered_hp_per_tier. 0 on a
## difficulty life doesn't list.
static func life_hit_points(raw: Dictionary, kind: String, week: int) -> float:
	var seconds := life_seconds(kind, week)
	if seconds <= 0.0:
		return 0.0
	return army_dps(week) * seconds / danger(raw) * Settings.plus_growth("bordered_hp_per_tier")


## The seconds a boss or mini boss (kind) should live in this Week on the run's
## difficulty (enemies.life's boss_seconds and mini_boss_seconds: a number, or
## one per Month, the last standing for later ones). 0 where not listed.
static func life_seconds(kind: String, week: int) -> float:
	var listed: Variant = _life().get(kind + "_seconds", {}).get(Settings.difficulty, 0.0)
	if listed is Array:
		return 0.0 if (listed as Array).is_empty() else _of_month(listed, ceili(week / 4.0))
	return float(listed)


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
	return maxf(float(_by_value().get("danger", {}).get(raw["id"], 1.0)), 0.01)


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
	var by := _by_value()
	if by.is_empty():
		return 1.0
	var factor := _of_month(by["by_difficulty"].get(Settings.difficulty, [1.0]), month)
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


# A bordered creature's resistance on the run's difficulty.
static func _border(stats: Dictionary, rules: Dictionary) -> void:
	var resist := float(rules.get("bordered_resist", {}).get(Settings.difficulty, 0.0))
	if resist > 0.0:
		stats["resist"] = resist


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
	stats["hit_points"] *= Settings.plus_growth("bordered_hp_per_tier")
	return stats


## A Creature Bank's guard: size of a creature in one body, with the Hit Points
## of that many and the Experience of one (the bank is the reward), drawn
## larger times (the banks' scale). Kept out of Diplomacy and the like as bosses are
## ("boss"); its elite is "guard". It gets no bordered resistance and no
## Impossible+ Hit Points here: a bank sets its guards' resistance itself.
## {} after an error.
static func create_guard(raw: Dictionary, size: int, larger: float) -> Dictionary:
	var stats := create(raw)
	if stats.is_empty():
		return {}
	stats["hit_points"] *= size
	stats["scale"] *= larger
	stats["radius"] *= larger
	stats["boss"] = true
	stats["elite"] = "guard"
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
