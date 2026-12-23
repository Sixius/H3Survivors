class_name MageGuild
extends RefCounted
## Research bought in a Town's Mage Guild (data/mage_guild.json): what there is,
## what a Town has bought and what that gives its Heroes. A tier opens at that
## guild level. What is bought, and the skill favored on New Game, are kept for
## each Town in SaveData; the charges of a run are the run's own.

const PATH := "res://data/mage_guild.json"
## The first building of the guild's line, in every Town.
const BUILDING := "mage_guild"
const DESCRIPTION := "{Research}: visit it to buy\n{permanent upgrades} for this Town's Heroes. Higher levels open more."

## Tests point this at a file of their own.
static var path := PATH:
	set(value):
		path = value
		JsonFile.forget(value)


## One of the Mage Guild window's own words (data/mage_guild.json, texts), by key.
static func text(key: String) -> String:
	var texts: Variant = JsonFile.cached_field(path, "texts")
	return String(texts.get(key, "")) if texts is Dictionary else ""


## The researches there are now: one with "unlock" (an Ultimate unlock's id)
## only once that is open, as if it weren't there before (Favored Skill, behind
## Ultimate Skills). Bought before, it waits unused.
static func all() -> Array:
	var data: Variant = JsonFile.cached_field(path, "researches")
	if not data is Array:
		return []
	return data.filter(_is_open)


## {} when there is no such research now.
static func find(research_id: String) -> Dictionary:
	var data: Variant = JsonFile.cached_field(path, "researches")
	if data is Array:
		for entry: Dictionary in data:
			# Asked of this one only: an unlock counts every Town's Grail building.
			if entry["id"] == research_id and _is_open(entry):
				return entry
	return {}


static func _is_open(entry: Dictionary) -> bool:
	return not entry.has("unlock") or Ultimate.is_unlocked(String(entry["unlock"]))


## The tiers there are, lowest first.
static func tiers() -> Array[int]:
	var result: Array[int] = []
	var data: Variant = JsonFile.cached_field(path, "tiers")
	if data is Array:
		for entry: Dictionary in data:
			result.append(int(entry["tier"]))
	result.sort()
	return result


## The researches of one tier.
static func of_tier(tier: int) -> Array:
	return all().filter(func(entry: Dictionary) -> bool: return int(entry["tier"]) == tier)


## What each research of the tier costs, as {resource: amount}.
static func tier_cost(tier: int) -> Dictionary:
	var data: Variant = JsonFile.cached_field(path, "tiers")
	if data is Array:
		for entry: Dictionary in data:
			if int(entry["tier"]) == tier:
				return entry["cost"]
	return {}


## What a research costs (its tier's price); {} for one that doesn't exist.
static func cost(research_id: String) -> Dictionary:
	var entry := find(research_id)
	return tier_cost(int(entry["tier"])) if not entry.is_empty() else {}


## "1000 Gold, 2 Mercury", in the game's order of resources.
static func cost_text(price: Dictionary) -> String:
	var parts: Array[String] = []
	for resource: String in TownRules.RESOURCES:
		if int(price.get(resource, 0)) > 0:
			parts.append("%d %s" % [int(price[resource]), resource.capitalize()])
	return ", ".join(parts)


## Whether the building is a Mage Guild of any level.
static func is_guild(building_id: String) -> bool:
	return building_id == BUILDING or building_id.begins_with(BUILDING + "_")


## The level of the Town's Mage Guild: 0 with none built.
static func level(town_id: String) -> int:
	var newest := TownRules.newest_built(town_id, BUILDING)
	if newest.is_empty():
		return 0
	return maxi(int(newest.trim_prefix(BUILDING + "_")), 1)


## Ids of the researches the Town has bought that still exist.
static func researched(town_id: String) -> Array:
	return SaveData.researched(town_id).filter(func(id: String) -> bool: return not find(id).is_empty())


## "researched", "available", "unaffordable" or "locked" (the guild's level or
## another research first).
static func status(town_id: String, research_id: String) -> String:
	var entry := find(research_id)
	if entry.is_empty():
		return "locked"
	var bought := researched(town_id)
	if research_id in bought:
		return "researched"
	if int(entry["tier"]) > level(town_id) or (entry.has("requires") and not entry["requires"] in bought):
		return "locked"
	return "available" if TownRules.missing_resources(cost(research_id)).is_empty() else "unaffordable"


## Whether some Town has the research, or could buy it now but for the cost
## (its guild high enough, what it needs bought).
static func within_reach(research_id: String) -> bool:
	return TownRules.town_ids().any(func(town_id: String) -> bool:
		return status(town_id, research_id) != "locked")


## Why a locked research can't be bought yet, for the window.
static func locked_text(town_id: String, research_id: String) -> String:
	var entry := find(research_id)
	if entry.is_empty():
		return ""
	if int(entry["tier"]) > level(town_id):
		return UIText.t("Needs Mage Guild Level %d") % int(entry["tier"])
	if entry.has("requires") and not entry["requires"] in researched(town_id):
		return UIText.t("Needs %s first") % find(entry["requires"]).get("name", entry["requires"])
	return ""


## Pays for it and keeps it for the Town. False unless it was available.
static func research(town_id: String, research_id: String) -> bool:
	if status(town_id, research_id) != "available":
		return false
	SaveData.add_research(town_id, research_id, cost(research_id))
	return true


## A field summed over what the Town has researched: "rerolls" gives the
## rerolls of each run.
static func total(town_id: String, field: String) -> float:
	var sum := 0.0
	for id: String in SaveData.researched(town_id):
		sum += float(find(id).get(field, 0.0))
	return sum


## Whether anything the Town researched gives some of field.
static func has(town_id: String, field: String) -> bool:
	return total(town_id, field) > 0.0


## The secondary skill the Town's Heroes are offered more often: the one picked
## on New Game, or "" with none picked or the research not bought.
static func favored(town_id: String) -> String:
	if not has(town_id, "favored_weight"):
		return ""
	var id := SaveData.favored_skill(town_id)
	return id if not SkillManager.find(id).is_empty() else ""


## Picks it, or none with "". False for a skill that doesn't exist.
static func set_favored(town_id: String, skill_id: String) -> bool:
	if not skill_id.is_empty() and SkillManager.find(skill_id).is_empty():
		return false
	SaveData.set_favored_skill(town_id, skill_id)
	return true


## The secondary skills a class can be offered, as skills.json has them: what
## New Game lets a Hero of the class favor.
static func class_skills(class_id: String) -> Array:
	var weights := {}
	var classes: Variant = JsonFile.load_field(LevelUpPool.CLASSES_PATH, "classes")
	if classes is Array:
		for entry: Dictionary in classes:
			if entry["id"] == class_id:
				weights = entry.get("skill_weights", {})
	return SkillManager.all().filter(func(skill: Dictionary) -> bool:
		return skill["status"] == "enabled" and float(weights.get(skill["id"], 0)) > 0.0)
