extends MapObjectBehavior
## The Freelancer's Guild: creatures of other Towns for
## hire, who fight beside the Hero for the rest of the run (AllyManager.
## add_hired). A guild rolls its "offers" kinds once, on the first visit: only
## a new guild has new kinds. Their tiers rise with the Weeks: the highest is
## top_tier_by_week's for the Week (its last after that), the lowest
## tiers_below under it. Never of the Hero's Town or the run's enemy castle's.
## Each kind comes in its Week's growth, filled up again as each Week starts,
## at HoMM3's recruit price in Gold (creature_costs.json). Hired stacks don't
## grow: more are hired here. It opens HoMM3's recruit window (show "recruit",
## ui/recruit_window.gd); "empty_text" once every one is hired until the Week
## ends.


static func problems(effect: Dictionary) -> PackedStringArray:
	var result := PackedStringArray()
	for field: String in ["offers", "top_tier_by_week", "tiers_below", "empty_text"]:
		if not effect.has(field):
			result.append("needs '%s'" % field)
	if (effect.get("top_tier_by_week", []) as Array).is_empty():
		result.append(UIText.t("'top_tier_by_week' is empty"))
	return result


# Opens the recruit window, or says every one is hired until the Week ends.
func visit(site: MapSite) -> Dictionary:
	var offers := offers_of(site)
	if offers.all(func(offer: Dictionary) -> bool: return int(offer["available"]) <= 0):
		var empty := message(site, site.entry["effect"]["empty_text"])
		empty["decline"] = "Leave"
		return empty
	return {"show": "recruit", "title": String(site.entry["name"]), "offers": offers,
			"buy": buy.bind(site)}


## Hires count of a kind the guild offers, paid in Gold. False when it isn't
## offered, too few are left or it can't be paid.
func buy(creature_id: String, count: int, site: MapSite) -> bool:
	for offer: Dictionary in offers_of(site):
		if offer["id"] != creature_id:
			continue
		var cost := int(offer["price"]) * count
		if count <= 0 or count > int(offer["available"]) or int(SaveData.resources().get("gold", 0)) < cost:
			return false
		SaveData.add_resource("gold", -cost)
		offer["available"] = int(offer["available"]) - count
		if manager.allies != null and manager.hero != null:
			manager.allies.add_hired(_creature(creature_id), count, manager.hero.position)
		return true
	return false


## The kinds this guild offers: [{id, town, name, level, available, growth,
## price}], rolled on the first visit; available fills up to growth each Week.
func offers_of(site: MapSite) -> Array:
	if site.state.has("offers"):
		if int(site.state.get("week", 0)) != Calendar.week:
			site.state["week"] = Calendar.week
			for offer: Dictionary in site.state["offers"]:
				offer["available"] = offer["growth"]
		return site.state["offers"]
	var effect: Dictionary = site.entry["effect"]
	var tops: Array = effect["top_tier_by_week"]
	var top := int(tops[clampi(Calendar.week - 1, 0, tops.size() - 1)])
	var lowest := maxi(top - int(effect["tiers_below"]), 1)
	var left_out := left_out_towns()
	var pool := ContentFilter.all_creatures().filter(func(creature: Dictionary) -> bool:
		var level := int(creature["level"])
		return not creature["town"] in left_out and not creature["upgraded"] \
				and level >= lowest and level <= top and MarketRules.creature_price(creature["id"]) > 0)
	var offers: Array = []
	for i in int(effect["offers"]):
		if pool.is_empty():
			break
		var creature: Dictionary = pool[mini(int(manager.roll(site.number, "freelancer/%d" % i) * pool.size()),
				pool.size() - 1)]
		pool.erase(creature)
		var growth := maxi(int(creature["growth"]), 1)
		offers.append({"id": creature["id"], "town": creature["town"], "name": creature["name"],
				"level": int(creature["level"]), "available": growth, "growth": growth,
				"price": MarketRules.creature_price(creature["id"])})
	site.state["offers"] = offers
	site.state["week"] = Calendar.week
	return offers


## The Towns whose creatures are never offered: none of no Town, the Hero's,
## and the run's enemy castle's.
func left_out_towns() -> Array:
	var towns: Array = [ContentFilter.NEUTRAL]
	if manager.hero != null:
		towns.append(manager.hero.town)
		if manager.hero.map != null and manager.hero.map.has_siege():
			towns.append(String(SiegeRules.read().get("town", "")))
	return towns


# A creature's entry by id, or {} for none.
static func _creature(creature_id: String) -> Dictionary:
	for creature: Dictionary in ContentFilter.all_creatures():
		if creature["id"] == creature_id:
			return creature
	return {}
