class_name MoraleLuck
extends RefCounted
## HoMM3's morale and luck for the Hero's creatures, each -3 to +3. Each strike
## rolls: good morale may win an extra strike at once, bad morale loses the next
## one; good luck doubles the damage (bad luck does nothing in SoD unless the
## data gives it chances). HoMM3's army morale and the undead ignoring it are
## kept behind army_morale and undead_ignore_morale (off by design:
## only Leadership and Luck count). The rules are under
## morale_luck in balance.json.

const BALANCE_PATH := "res://data/balance.json"
const LIMIT := 3
## most() with no top (Ultimate Leadership or Luck).
const UNCAPPED := 1000
## The stats' sources that are secondary skills start with this.
const SKILL_SOURCE := "skill_"

static var _rules: Dictionary = {}


## balance.json's morale_luck block, read once (forget_rules() reads it again).
static func rules() -> Dictionary:
	if _rules.is_empty():
		var loaded: Variant = JsonFile.load_field(BALANCE_PATH, "morale_luck")
		if loaded is Dictionary:
			_rules = loaded
	return _rules


## Read balance.json again on next use.
static func forget_rules() -> void:
	_rules = {}


## What the army itself does to morale, as [name, value] pairs: one Town or
## several, and undead in it, behind army_morale; creatures that raise morale
## (Angels) always. creatures are entries from ContentFilter.
static func army_parts(creatures: Array) -> Array:
	var raised := AllyAbilities.morale_parts(creatures) + EnemyAbilities.hero_morale_parts()
	if creatures.is_empty() or rules().is_empty() or not rules().get("army_morale", true):
		return raised
	var towns := {}
	var undead := false
	for creature: Dictionary in creatures:
		towns[creature["town"]] = true
		undead = undead or "undead" in creature["flags"]
	var parts: Array = []
	if towns.size() == 1:
		parts.append([UIText.t("All troops of one Town"), int(rules()["one_town"])])
	else:
		parts.append([UIText.t("Troops of %d Towns") % towns.size(), 2 - towns.size()])
	if undead:
		parts.append([UIText.t("Undead in the army"), int(rules()["undead_in_army"])])
	return parts + raised


## Where a stat's points come from, as [name, value] pairs (skills, specialty).
static func stat_parts(stats: StatBlock, stat: String) -> Array:
	var parts: Array = []
	for source: Dictionary in stats.flat_sources(stat):
		var id: String = source["source"]
		var name := id.capitalize()
		if id.begins_with("skill_"):
			name = SkillManager.find(id.trim_prefix("skill_")).get("name", name)
		elif id.begins_with("map_object/"):
			var place := id.get_slice("/", 1)
			name = MapObjectManager.find(place).get("name", place.capitalize())
		parts.append([name, roundi(source["value"])])
	return parts


## The most morale or luck (stat) the Hero's creatures may have: LIMIT, HoMM3's;
## with the skill itself above LIMIT (Leadership or Luck at Ultimate, +4) there
## is no top at all, so artifacts and spells add on (was
## +4 at most).
static func most(stats: StatBlock, stat: String) -> int:
	for source: Dictionary in stats.flat_sources(stat):
		if String(source["source"]).begins_with(SKILL_SOURCE) and roundi(source["value"]) > LIMIT:
			return UNCAPPED
	return LIMIT


## The morale the Hero's creatures fight with, before a creature's own rule.
static func army_morale(stats: StatBlock, creatures: Array) -> int:
	var total := roundi(stats.get_stat("morale"))
	for part: Array in army_parts(creatures):
		total += int(part[1])
	return clampi(total, -LIMIT, most(stats, "morale"))


## A creature's morale: 0 for the undead when they ignore it; Minotaurs' at
## least +1.
static func morale_of(creature: Dictionary, stats: StatBlock, creatures: Array) -> int:
	if undead_ignore() and "undead" in creature.get("flags", []):
		return 0
	return AllyAbilities.least_morale(String(creature.get("id", "")), army_morale(stats, creatures))


## Whether the undead ignore morale (HoMM3), as the data says.
static func undead_ignore() -> bool:
	return bool(rules().get("undead_ignore_morale", true))


## The luck the Hero's creatures fight with, held within its limits, less what
## living enemies take from it (Devils).
static func luck_of(stats: StatBlock) -> int:
	return clampi(roundi(stats.get_stat("luck")) + EnemyAbilities.hero_luck(), -LIMIT, most(stats, "luck"))


## How many extra strikes now (1, or from multi_from on sometimes 2 or 3), -1 to
## lose the next strike, 0 for neither. roll is from 0 up to 1.
static func morale_roll(morale: int, roll: float) -> int:
	if morale < 0:
		return -1 if roll * float(rules()["dice"]) < _sides("bad_morale", -morale) else 0
	return wins("good_morale", morale, roll)


## What a strike's damage is multiplied by. roll is from 0 up to 1.
static func luck_mult(luck: int, roll: float) -> float:
	if luck < 0:
		return float(rules()["unlucky_mult"]) if roll * float(rules()["dice"]) < _sides("bad_luck", -luck) else 1.0
	match wins("good_luck", luck, roll):
		1:
			return float(rules()["lucky_mult"])
		2:
			return float(rules()["double_luck_mult"])
		3:
			return float(rules()["triple_luck_mult"])
	return 1.0


## What a roll of good morale or luck (key: "good_morale" or "good_luck") wins at
## points of it: 0 nothing, 1 an ordinary win, 2 one that counts double, 3
## triple. The triples are the lowest part of the winning rolls, then the doubles,
## so no second roll is needed. roll is from 0 up to 1.
static func wins(key: String, points: int, roll: float) -> int:
	var sides := _sides(key, points)
	var rolled := roll * float(rules()["dice"])
	if rolled >= sides:
		return 0
	var triple := share("triple_share", points)
	if rolled < sides * triple:
		return 3
	return 2 if rolled < sides * (triple + share("double_share", points)) else 1


## The share of good morale's or luck's wins that count double or triple (kind:
## "double_share" or "triple_share") at points of it: none below multi_from (only
## Ultimate Leadership or Luck reaches past 3); past the list's end, its last.
static func share(kind: String, points: int) -> float:
	var from := int(rules().get("multi_from", UNCAPPED))
	var listed: Array = rules().get(kind, [])
	if points < from or listed.is_empty():
		return 0.0
	return float(listed[mini(points - from, listed.size() - 1)])


## What an enemy's blow is multiplied by: good luck as the Hero's creatures'
## (lucky_mult on good_luck's sides), and luck lowered by Misfortune below 0
## unlucky_mult on enemy_bad_luck[points - 1] sides. roll is from 0 up to 1.
static func enemy_luck_mult(luck: int, roll: float) -> float:
	if luck > 0:
		return luck_mult(luck, roll)
	if luck < 0 and roll * float(rules()["dice"]) < _sides("enemy_bad_luck", -luck):
		return float(rules()["unlucky_mult"])
	return 1.0


## The highest luck or morale an enemy may have: LIMIT while
## Settings.enemy_morale_luck allows it, else 0. Every enemy starts at 0.
static func enemy_most() -> int:
	return LIMIT if Settings.enemy_morale_luck else 0


## The chance of the good (or for negative values, the bad) event, 0 to 1.
static func chance(kind: String, value: int) -> float:
	var key := ("good_" if value > 0 else "bad_") + kind
	return _sides(key, absi(value)) / float(rules()["dice"]) if value != 0 else 0.0


## The game's icon for a value, -3 to +3. kind: "morale" or "luck", or
## "morale_small" or "luck_small" for the small ones.
static func icon(kind: String, value: int) -> String:
	return "ui/%s/%d" % [kind, clampi(value, -LIMIT, LIMIT) + LIMIT]


## What the icon is drawn tinted with: the game has no bad luck pictures (its
## -3 to -1 are the neutral one), so bad luck is drawn red.
static func icon_tint(kind: String, value: int) -> Color:
	return Color(1.0, 0.4, 0.35) if kind.begins_with("luck") and value < 0 else Color.WHITE


# The die's sides that win for points: the list's, and past its end (morale or
# luck above +4, with Ultimate) its last step again for each point more, at
# most the whole die.
static func _sides(key: String, points: int) -> float:
	var listed: Array = rules().get(key, [])
	if listed.is_empty() or points <= 0:
		return 0.0
	if points <= listed.size():
		return float(listed[points - 1])
	var last := float(listed[-1])
	var step := last - float(listed[-2]) if listed.size() > 1 else last
	return minf(last + step * (points - listed.size()), float(rules().get("dice", last)))
