class_name UltimateUpgrades
## Ultimate Upgrades (docs/ULTIMATE-PLAN.md), the last of Ultimate's unlocks: in a
## Town's Mage Guild, Gold buys lasting points of the four primary skills for
## every Hero belonging to that Town. Each skill has its own price track in each
## Town: the next point costs cost_per_level times the level bought
## (data/ultimate.json, upgrades). No limit, no refunds. The points are part of
## the Hero's own primary skills from the start of a run. A fifth track, Growth,
## adds growth_per_level to the weekly growth of every creature of the Town's
## for each point.

const PATH := "res://data/ultimate.json"
const UNLOCK := "upgrades"
const SKILLS: Array[String] = ["attack", "defense", "spell_power", "knowledge"]
## The Growth upgrade's id, beside the primary skills'.
const GROWTH := "growth"
## Everything a Town can buy points of: the primary skills, then Growth.
const KINDS: Array[String] = ["attack", "defense", "spell_power", "knowledge", "growth"]


## Whether the Town can buy upgrades now: Ultimate Upgrades are unlocked and its
## Mage Guild is built.
static func is_open(town_id: String) -> bool:
	return Ultimate.is_unlocked(UNLOCK) and MageGuild.level(town_id) > 0


## Points of a primary skill the Town has bought.
static func level(town_id: String, skill: String) -> int:
	return int(SaveData.ultimate_upgrades(town_id).get(skill, 0))


## What the Town's next point of a primary skill costs, by resource.
static func cost(town_id: String, skill: String) -> Dictionary:
	var rules: Variant = JsonFile.cached_field(PATH, "upgrades")
	var result := {}
	if rules is Dictionary:
		for resource: String in rules.get("cost_per_level", {}):
			result[resource] = int(rules["cost_per_level"][resource]) * (level(town_id, skill) + 1)
	return result


## "available", "unaffordable" or "locked" (not unlocked, or no Mage Guild).
static func status(town_id: String, skill: String) -> String:
	if not skill in KINDS or not is_open(town_id):
		return "locked"
	return "available" if TownRules.missing_resources(cost(town_id, skill)).is_empty() else "unaffordable"


## Pays for and adds one point. False unless it was available.
static func buy(town_id: String, skill: String) -> bool:
	if status(town_id, skill) != "available":
		return false
	SaveData.add_ultimate_upgrade(town_id, skill, cost(town_id, skill))
	return true


## What the Town's Heroes get: primary skill -> points. Empty until Ultimate
## Upgrades are unlocked.
static func bonus(town_id: String) -> Dictionary:
	var result := {}
	if not Ultimate.is_unlocked(UNLOCK):
		return result
	var bought := SaveData.ultimate_upgrades(town_id)
	for skill in SKILLS:
		if int(bought.get(skill, 0)) > 0:
			result[skill] = int(bought[skill])
	return result


## The share the Growth upgrade adds to the Town's creatures' weekly growth
## (0.2 for +20%); 0 until Ultimate Upgrades are unlocked.
static func growth_share(town_id: String) -> float:
	if not Ultimate.is_unlocked(UNLOCK):
		return 0.0
	var rules: Variant = JsonFile.cached_field(PATH, "upgrades")
	var each := float(rules.get("growth_per_level", 0.0)) if rules is Dictionary else 0.0
	return each * level(town_id, GROWTH)


## "+3 Attack, +1 Knowledge" for a Town's upgrades; "" with none.
static func bonus_text(town_id: String) -> String:
	var parts: Array[String] = []
	var points := bonus(town_id)
	for skill in SKILLS:
		if points.has(skill):
			parts.append("%+d %s" % [int(points[skill]), InfoCards.PRIMARY[skill][0]])
	return ", ".join(parts)
