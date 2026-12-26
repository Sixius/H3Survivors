extends MapObjectBehavior
## The Black Market: artifacts for any resource. As in HoMM3 it holds one of
## each of "classes" (3 Treasure, 3 Minor, 1 Major), new stock each Month. An
## artifact costs its price in artifacts.json times "price_mult" in Gold (the
## 2), or in another resource at half that resource's
## market value (MarketRules.price_in, HoMM3's artifact merchants' way). It
## opens HoMM3's Artifact Merchants window (show "black_market",
## ui/artifact_market_window.gd); several may be bought in one visit, each
## going at once where found artifacts go (the manager's take_artifact). One
## sold leaves "" in its place in the stock, so its square stays empty until the
## next Month. "empty_text" once all is sold.


static func problems(effect: Dictionary) -> PackedStringArray:
	var result := PackedStringArray()
	for field: String in ["classes", "price_mult", "empty_text"]:
		if not effect.has(field):
			result.append("needs '%s'" % field)
	if float(effect.get("price_mult", 0.0)) <= 0.0:
		result.append(UIText.t("'price_mult' must be above 0"))
	return result


# Opens the Artifact Merchants window on this Month's stock, or says all is sold.
func visit(site: MapSite) -> Dictionary:
	var stock := _stock(site)
	if stock.all(func(id: String) -> bool: return id.is_empty()):
		var empty := message(site, site.entry["effect"]["empty_text"])
		empty["decline"] = "Leave"
		return empty
	return {"show": "black_market", "title": String(site.entry["name"]), "stock": stock.duplicate(),
			"price": price.bind(site), "buy": buy.bind(site)}


## Buys an artifact held here with a resource. False when it isn't held or
## can't be paid.
func buy(artifact_id: String, resource: String, site: MapSite) -> bool:
	var stock := _stock(site)
	var cost := price(artifact_id, resource, site)
	if not artifact_id in stock or cost <= 0 or int(SaveData.resources().get(resource, 0)) < cost:
		return false
	SaveData.add_resource(resource, -cost)
	stock[stock.find(artifact_id)] = ""
	if manager.take_artifact.is_valid():
		manager.take_artifact.call(artifact_id)
	elif manager.hero != null:
		manager.hero.artifacts.take(artifact_id)
	return true


## What an artifact costs here in a resource.
func price(artifact_id: String, resource: String, site: MapSite) -> int:
	var data := ArtifactManager.find(artifact_id)
	var gold := roundi(float(data.get("cost", 0)) * float(site.entry["effect"]["price_mult"]))
	return MarketRules.price_in(gold, resource)


# The Month's goods, new each Month: one of each class the Hero can still find,
# none twice, and "" for one sold.
func _stock(site: MapSite) -> Array:
	if int(site.state.get("month", 0)) != Calendar.month:
		site.state["month"] = Calendar.month
		var stock: Array = []
		if manager.hero != null:
			for artifact_class: String in site.entry["effect"]["classes"]:
				var id := manager.hero.artifacts.pick(artifact_class, stock)
				if not id.is_empty():
					stock.append(id)
		site.state["stock"] = stock
	return site.state["stock"]
