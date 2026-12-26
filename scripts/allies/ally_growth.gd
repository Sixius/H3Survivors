class_name AllyGrowth
extends RefCounted
## How many creatures a friendly stack gains each Week. The Town's keep (Fort,
## Citadel, Castle: each level built counts) and its horde buildings add to a
## tier's growth; the Grail building then adds half of that, as in VCMI. Not HoMM3's
## growth: the numbers are much lower, the same for every Town but for the creatures
## in creature_mult, and live under "growth" in balance.json.

const BALANCE_PATH := "res://data/balance.json"

static var _rules: Dictionary = {}


## balance.json's growth block, read once (forget_rules() reads it again).
static func rules() -> Dictionary:
	if _rules.is_empty():
		var loaded: Variant = JsonFile.load_field(BALANCE_PATH, "growth")
		if loaded is Dictionary:
			_rules = loaded
	return _rules


## Read balance.json again on next use.
static func forget_rules() -> void:
	_rules = {}


## What one keep level adds to a tier (1 to 7) each Week, before creature_mult.
static func per_keep_level(tier: int) -> float:
	var listed: Array = rules()["per_keep_level"]
	return float(listed[clampi(tier, 1, listed.size()) - 1])


## The same for a Town's creature of that tier: more for one in creature_mult.
static func keep_level_growth(town_id: String, tier: int) -> float:
	var more: Dictionary = rules()["creature_mult"]
	return per_keep_level(tier) * float(more.get(base_creature(town_id, tier).get("id", ""), 1.0))


## Where a tier's weekly growth comes from, as {"id", "name", "amount"}: each keep
## level built, then each horde built for the tier, then a percent of all that
## from each building with growth_percent (the Grail building), then the Town's
## Growth upgrade's share of all before it (id UltimateUpgrades.GROWTH).
static func sources(town_id: String, tier: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var level := keep_level_growth(town_id, tier)
	var before := 0.0
	for entry: Dictionary in TownRules.buildings(town_id):
		var counts: bool = entry.get("keep", false) or int(entry.get("horde", 0)) == tier
		if counts and TownRules.is_built(town_id, entry["id"]):
			var amount := level * (float(rules()["horde_levels"]) if entry.has("horde") else 1.0)
			result.append({"id": entry["id"], "name": entry["name"], "amount": amount})
			before += amount
	for entry: Dictionary in TownRules.buildings(town_id):
		if entry.has("growth_percent") and TownRules.is_built(town_id, entry["id"]):
			result.append({"id": entry["id"], "name": entry["name"],
					"amount": before * float(entry["growth_percent"]) / 100.0})
	var share := UltimateUpgrades.growth_share(town_id)
	if share > 0.0:
		var total := 0.0
		for source in result:
			total += source["amount"]
		result.append({"id": UltimateUpgrades.GROWTH, "name": UIText.t("Ultimate Growth"), "amount": total * share})
	return result


## A tier's whole weekly growth: every source added up.
static func weekly(town_id: String, tier: int) -> float:
	var total := 0.0
	for source in sources(town_id, tier):
		total += source["amount"]
	return total


## What a building adds to each tier (1 to 7) each Week; zeros for most.
static func added_by(town_id: String, building_id: String) -> Array[float]:
	var entry := TownRules.building(town_id, building_id)
	var result: Array[float] = []
	for tier in range(1, 8):
		var amount := 0.0
		if entry.get("keep", false):
			amount = keep_level_growth(town_id, tier)
		elif int(entry.get("horde", 0)) == tier:
			amount = keep_level_growth(town_id, tier) * float(rules()["horde_levels"])
		result.append(amount)
	return result


## The heading over a building's growth rows.
const GROWTH_HEADING := "Weekly growth of your creatures"
## The same with its keywords marked, for InfoCards.keyword_label().
const GROWTH_KEYWORDS := "{Weekly growth} of your creatures"


## What a keep or horde building adds, as [creature name, "+0.67"] rows from tier 1
## up; one ["Every creature", "+50%"] row for a building with growth_percent;
## empty for any other building.
static func building_rows(town_id: String, building_id: String) -> Array[Array]:
	var percent: float = TownRules.building(town_id, building_id).get("growth_percent", 0.0)
	if percent > 0.0:
		var whole: Array[Array] = [[UIText.t("Every creature"), "+%s%%" % text(percent)]]
		return whole
	var added := added_by(town_id, building_id)
	var rows: Array[Array] = []
	for tier in range(1, 8):
		if added[tier - 1] > 0.0:
			rows.append([creature_name(town_id, tier), "+" + text(added[tier - 1])])
	return rows


## What a part of a creature in growth rows means, from the first row that adds
## up to one creature in a whole number of Weeks: "+0.33 means one more creature
## every 3 Weeks."; that parts add up when no row does; "" if no row has a part.
static func part_note(rows: Array[Array]) -> String:
	var has_part := false
	for row: Array in rows:
		var amount := (row[1] as String).trim_prefix("+").to_float()
		if amount <= 0.0 or is_equal_approx(amount, roundf(amount)):
			continue
		has_part = true
		var weeks := roundi(1.0 / amount)
		# Against the amount as it is shown, so 0.33 counts as a third.
		if weeks > 1 and text(1.0 / weeks) == text(amount):
			return UIText.t("+%s means one more creature every %d Weeks.") % [text(amount), weeks]
	return UIText.t("Parts add up over the Weeks until they make a whole creature.") if has_part else ""


## The Town's base creature of a tier; {} for none.
static func base_creature(town_id: String, tier: int) -> Dictionary:
	for creature: Dictionary in ContentFilter.creatures(town_id):
		if int(creature["level"]) == tier and not creature["upgraded"]:
			return creature
	return {}


## The name of the Town's base creature of a tier.
static func creature_name(town_id: String, tier: int) -> String:
	return base_creature(town_id, tier).get("name", "Level %d" % tier)


## A stack's size when it first joins a run: one Week's growth, and never fewer
## than start_min creatures.
static func starting_stack(weekly_growth: float) -> float:
	return maxf(weekly_growth, float(rules()["start_min"]))


## "2", "0.67" or "1.33": a decimal of at most two places, never a fraction.
static func text(amount: float) -> String:
	return String.num(snappedf(amount, 0.01), 2).trim_suffix(".0")
