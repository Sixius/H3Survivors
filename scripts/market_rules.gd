class_name MarketRules
extends RefCounted
## The Marketplace's trades, at HoMM3's rate for one Marketplace whatever the
## number built (a design choice). Values and rate are in buildings.json.
## A map place may trade at its own rate (effectiveness, as buildings.json's:
## the Trading Post's). The Black Market prices artifacts in any resource.

const CREATURE_COSTS := "res://data/creature_costs.json"

## In place of the game's text, which promises better rates for more Marketplaces.
const DESCRIPTION := "{Trade} your resources for others. Built in one Town, it stands in {every Town}."


## Whether a built building in the Town opens the Marketplace.
static func opens_market(town_id: String, building_id: String) -> bool:
	return TownRules.building(town_id, building_id).get("market", false) \
			and TownRules.is_built(town_id, building_id)


## One lot of a trade, as (amount given, amount got); (0, 0) for the same
## resource or one the market doesn't know. HoMM3's formula: the wanted
## resource costs its value divided by the market's effectiveness (or the one
## given, above 0).
static func offer(give: String, get_resource: String, effectiveness := 0.0) -> Vector2i:
	var market: Dictionary = _market()
	var values: Dictionary = market.get("values", {})
	if give == get_resource or not values.has(give) or not values.has(get_resource):
		return Vector2i.ZERO
	var rate := effectiveness if effectiveness > 0.0 else float(market["effectiveness"])
	return _lot(float(values[give]), float(values[get_resource]) / rate)


## What a thing priced in Gold costs in another resource, HoMM3's artifact
## merchants' way: the resource is worth half its value, at least 1 is asked.
static func price_in(gold_price: int, resource: String) -> int:
	if resource == "gold":
		return gold_price
	var value := float(_market().get("values", {}).get(resource, 0))
	return maxi(roundi(gold_price / (value / 2.0)), 1) if value > 0.0 else 0


## What one creature costs to recruit in Gold, 0 when unknown (the Freelancer's Guild).
static func creature_price(creature_id: String) -> int:
	var prices: Variant = JsonFile.cached_field(CREATURE_COSTS, "gold")
	return int(prices.get(creature_id, 0)) if prices is Dictionary else 0


## How many lots of the trade the resources owned pay for, and that fit whole
## under the most that can be held (SaveData.resource_cap).
static func max_lots(give: String, get_resource: String, effectiveness := 0.0) -> int:
	var lot := offer(give, get_resource, effectiveness)
	if lot.x <= 0:
		return 0
	var owned := SaveData.resources()
	var lots := int(owned.get(give, 0)) / lot.x
	var cap := SaveData.resource_cap()
	return lots if cap < 0 else mini(lots, maxi(cap - int(owned.get(get_resource, 0)), 0) / lot.y)


## Makes lots of the trade. False, and nothing changes, if they can't be paid.
static func trade(give: String, get_resource: String, lots: int, effectiveness := 0.0) -> bool:
	if lots <= 0 or lots > max_lots(give, get_resource, effectiveness):
		return false
	var lot := offer(give, get_resource, effectiveness)
	SaveData.exchange(give, lot.x * lots, get_resource, lot.y * lots)
	return true


## "25" for 25 of the wanted per one given, "1/10" for one per ten, as the game
## writes it under each resource.
static func lot_text(lot: Vector2i) -> String:
	if lot.x <= 0:
		return "n/a"
	return str(lot.y) if lot.x == 1 else "%d/%d" % [lot.y, lot.x]


## lot_text() for the trade of give for get_resource.
static func rate_text(give: String, get_resource: String, effectiveness := 0.0) -> String:
	return lot_text(offer(give, get_resource, effectiveness))


# HoMM3's lot for a thing worth given against one worth wanted.
static func _lot(given: float, wanted: float) -> Vector2i:
	if given > wanted:
		return Vector2i(1, ceili(given / wanted))
	return Vector2i(roundi(wanted / given), 1)


# buildings.json's market block: each resource's value and the effectiveness.
static func _market() -> Dictionary:
	var market: Variant = JsonFile.load_field(TownRules.path, "market")
	return market if market is Dictionary else {}
