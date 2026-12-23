class_name TownRules
extends RefCounted
## What can be built in a Town and what it gives. The buildings are in
## buildings.json; what has been built and the resources are in SaveData.

const PATH := "res://data/buildings.json"
## In the game's own order.
const RESOURCES: Array[String] = ["wood", "mercury", "ore", "sulfur", "crystal", "gems", "gold"]

## Every Town's Grail building has this id: free, and built only while the Town
## holds a Grail brought home from a won run. Not in the Town Hall: opening the
## Town asks whether to build it, as HoMM3 does.
const GRAIL := "grail"
## What a Grail building needs, in place of other buildings.
const GRAIL_NEEDED := "The Grail, brought home from a won run"

## What a special building may give a run, as its keys in buildings.json (TownSpecials).
const SPECIAL_GIVES: Array[String] = ["primary", "start_effects", "siege_effects", "start_experience", "start_boost",
		"mana_fill_weeks", "spell_choices", "interest_per_week", "random_income_per_week"]

## Debug (town_unused): standing() also lists the unused buildings that have a place.
static var show_unused := false
## Debug (town_held_back) and tests: the held-back buildings (unused ones with a
## cost) count as the Town's own, so they show in the Town Hall, can be built
## and give what they give. Off, a held-back building gives nothing, built or not.
static var use_held_back := false
## Tests point this at a file of their own. The file is read once (JsonFile's
## cache); setting the path reads it again.
static var path := PATH:
	set(value):
		path = value
		JsonFile.forget(value)


## The Towns that have buildings.
static func town_ids() -> Array[String]:
	var result: Array[String] = []
	var towns: Variant = JsonFile.cached_field(path, "towns")
	if towns is Array:
		for entry: Dictionary in towns:
			result.append(entry["id"])
	return result


## The Town's entry, or {} for a Town with no buildings yet.
static func town(town_id: String) -> Dictionary:
	var towns: Variant = JsonFile.cached_field(path, "towns")
	if towns is Array:
		for entry: Dictionary in towns:
			if entry["id"] == town_id:
				return entry
	return {}


## The Town's buildings as buildings.json lists them (not the unused ones;
## the held-back ones only with use_held_back).
static func buildings(town_id: String) -> Array:
	var own: Array = town(town_id).get("buildings", [])
	return own + held_back(town_id) if use_held_back else own


## The unused buildings that are ready to be built (they have a cost), but
## held back from the game.
static func held_back(town_id: String) -> Array:
	return town(town_id).get("unused", []).filter(func(entry: Dictionary) -> bool:
		return entry.has("cost"))


## One building's entry, or {} when the Town has none of that id.
static func building(town_id: String, building_id: String) -> Dictionary:
	for entry: Dictionary in buildings(town_id):
		if entry["id"] == building_id:
			return entry
	return {}


## A Marketplace built in one Town stands in every Town, those added later too.
static func is_built(town_id: String, building_id: String) -> bool:
	return _stands(building(town_id, building_id), building_id, SaveData.built(town_id))


## The entries of every building that is_built(), in buildings()'s order.
static func all_built(town_id: String) -> Array:
	var bought := SaveData.built(town_id)
	return buildings(town_id).filter(func(entry: Dictionary) -> bool: return _stands(entry, entry["id"], bought))


# is_built() for an entry ({} for none of the Town's), with what the Town has bought.
static func _stands(entry: Dictionary, building_id: String, bought: Array) -> bool:
	if entry.get("from_start", false) or building_id in bought:
		return true
	return entry.get("market", false) and market_built()


## Whether any Town has bought its Marketplace.
static func market_built() -> bool:
	for town_id in town_ids():
		for entry: Dictionary in buildings(town_id):
			if entry.get("market", false) and entry["id"] in SaveData.built(town_id):
				return true
	return false


## The Town Hall's boxes, as {"id", "row", "col", "used"}: one per building,
## which moves on along its upgrades as each is built, and to a building
## shown after it ("hall_after": the Resource Silo after the Marketplace).
static func hall_slots(town_id: String) -> Array[Dictionary]:
	var upgrade_of := {}
	for entry: Dictionary in buildings(town_id):
		if entry.has("upgrades"):
			upgrade_of[entry["upgrades"]] = entry["id"]
		elif entry.has("hall_after"):
			upgrade_of[entry["hall_after"]] = entry["id"]
	var result: Array[Dictionary] = []
	var layout: Array = town(town_id).get("hall", [])
	for row in layout.size():
		for col: int in layout[row].size():
			var id: String = layout[row][col]
			while upgrade_of.has(id) and is_built(town_id, id):
				id = upgrade_of[id]
			result.append({"id": id, "row": row, "col": col, "used": not building(town_id, id).is_empty()})
	return result


## The newest built along an upgrade line, from its first building ("village_hall"
## gives "city_hall" once that stands); "" when not even the first is built.
static func newest_built(town_id: String, building_id: String) -> String:
	if not is_built(town_id, building_id):
		return ""
	var upgrade_of := {}
	for entry: Dictionary in buildings(town_id):
		if entry.has("upgrades"):
			upgrade_of[entry["upgrades"]] = entry["id"]
	var id := building_id
	while upgrade_of.has(id) and is_built(town_id, upgrade_of[id]):
		id = upgrade_of[id]
	return id


## Whether the Grail building still waits for a Grail (not built, none held).
static func needs_grail(town_id: String, building_id: String) -> bool:
	return building_id == GRAIL and not is_built(town_id, building_id) and not SaveData.holds_grail(town_id)


## The name of any building the Town Hall shows.
static func building_name(town_id: String, building_id: String) -> String:
	for entry: Dictionary in buildings(town_id) + town(town_id).get("unused", []):
		if entry["id"] == building_id:
			return entry["name"]
	return building_id.capitalize()


## One per creature level, as {"id": the dwelling that now gives the creature, or
## would, "creature", "built"}.
static func dwellings(town_id: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry: Dictionary in buildings(town_id):
		if not entry.has("creature") or entry.has("upgrades"):
			continue
		var shown := entry
		for other: Dictionary in buildings(town_id):
			if other.get("upgrades", "") == entry["id"] and is_built(town_id, other["id"]):
				shown = other
		result.append({"id": shown["id"], "creature": shown["creature"], "built": is_built(town_id, entry["id"])})
	return result


## What the Town picture shows, back to front: the decorations and the built
## buildings, an upgrade in place of what it upgrades. A decoration with a
## "with" building shows once that is built, and stays through its upgrades.
static func standing(town_id: String) -> Array:
	var result: Array = town(town_id).get("decorations", []).filter(func(entry: Dictionary) -> bool:
		return not entry.has("with") or is_built(town_id, entry["with"]))
	# The town_unused debug command: the buildings the game leaves out, where they would stand.
	if show_unused:
		result.append_array(town(town_id).get("unused", []).filter(func(entry: Dictionary) -> bool:
			return entry.has("x") and not (use_held_back and entry.has("cost"))))
	var replaced := buildings(town_id).filter(func(entry: Dictionary) -> bool:
		return entry.has("upgrades") and is_built(town_id, entry["id"])).map(
			func(entry: Dictionary) -> String: return entry["upgrades"])
	result.append_array(buildings(town_id).filter(func(entry: Dictionary) -> bool:
		return is_built(town_id, entry["id"]) and not entry["id"] in replaced and not entry.has("horde")))
	# A horde built is drawn in place of its tier's dwelling, which it still opens:
	# "art" is the picture to show, "drawn_with" the horde.
	var shown := dwellings(town_id)
	for horde: Dictionary in buildings(town_id):
		if not horde.has("horde") or not is_built(town_id, horde["id"]) or int(horde["horde"]) > shown.size():
			continue
		var dwelling_id: String = shown[int(horde["horde"]) - 1]["id"]
		for i in result.size():
			if result[i].get("id") != dwelling_id:
				continue
			var drawn: Dictionary = result[i].duplicate()
			var upgraded := drawn.has("upgrades") and horde.has("upgraded_picture")
			var place: Dictionary = horde["upgraded_picture"] if upgraded else horde
			drawn["art"] = horde["id"] + ("_upgraded" if upgraded else "")
			drawn["drawn_with"] = horde["id"]
			drawn["x"] = place["x"]
			drawn["y"] = place["y"]
			drawn["z"] = horde["z"]
			result[i] = drawn
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["z"] < b["z"])
	return result


## A field summed over the buildings standing in the Town: of an upgrade line,
## only the newest built counts.
static func standing_total(town_id: String, field: String) -> float:
	var total := 0.0
	for entry: Dictionary in standing(town_id):
		total += float(entry.get(field, 0.0))
	return total


## Gold a Town's buildings give each Day of a run with a Hero of that Town,
## before any bonus. Only the Hero's own Town pays.
static func gold_per_day(town_id: String) -> int:
	return roundi(standing_total(town_id, "gold_per_day"))


## Resources a Town's buildings add each Week of a run with a Hero of that
## Town, as {resource: amount} (the Resource Silo). Only the Hero's own Town pays.
static func income_per_week(town_id: String) -> Dictionary:
	var total := {}
	for entry: Dictionary in standing(town_id):
		var income: Dictionary = entry.get("income_per_week", {})
		for resource: String in income:
			total[resource] = int(total.get(resource, 0)) + int(income[resource])
	return total


## Ids of the buildings still needed before this one.
static func missing_requirements(town_id: String, building_id: String) -> Array:
	var entry := building(town_id, building_id)
	var needed: Array = entry.get("requires", []).duplicate()
	if entry.has("upgrades"):
		needed.push_front(entry["upgrades"])
	return needed.filter(func(id: String) -> bool: return not is_built(town_id, id))


## {resource: how much more is needed}; empty when it can be paid.
static func missing_resources(cost: Dictionary) -> Dictionary:
	var owned := SaveData.resources()
	var missing := {}
	for resource: String in cost:
		var short := int(cost[resource]) - int(owned.get(resource, 0))
		if short > 0:
			missing[resource] = short
	return missing


## "built", "available", "unaffordable" or "locked" (something else first).
static func status(town_id: String, building_id: String) -> String:
	if is_built(town_id, building_id):
		return "built"
	if not missing_requirements(town_id, building_id).is_empty() or needs_grail(town_id, building_id):
		return "locked"
	return "available" if missing_resources(building(town_id, building_id)["cost"]).is_empty() else "unaffordable"


## Pays for and builds it. False unless it was available. The Grail building
## uses up the Town's Grail.
static func build(town_id: String, building_id: String) -> bool:
	if status(town_id, building_id) != "available":
		return false
	SaveData.add_building(town_id, building_id, building(town_id, building_id)["cost"])
	if building_id == GRAIL:
		SaveData.remove_grail(town_id)
	return true


## The creatures the built dwellings give: for each, the upgraded one if built.
static func creatures(town_id: String) -> Array[String]:
	var by_dwelling := {}
	for entry: Dictionary in buildings(town_id):
		if not entry.has("creature") or not is_built(town_id, entry["id"]):
			continue
		var dwelling: String = entry.get("upgrades", entry["id"])
		if entry.has("upgrades") or not by_dwelling.has(dwelling):
			by_dwelling[dwelling] = entry["creature"]
	var result: Array[String] = []
	result.assign(by_dwelling.values())
	return result
