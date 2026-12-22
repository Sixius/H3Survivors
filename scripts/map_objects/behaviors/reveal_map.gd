extends MapObjectBehavior
## The Cartographer: free, or for an optional "cost", the whole map shows on the
## minimap, every place on it with it, and the whole puzzle map, and green arrows point to buried treasure (TreasureArrows), through the manager's reveal_map. Its window offers the map
## as one card ("card_name") with Decline; too little to pay ("poor_text", "{gold}" the Gold it costs) or declining leaves it for
## later. Once bought the place is used up.

const CHOICE := "map"


static func problems(effect: Dictionary) -> PackedStringArray:
	var result := PackedStringArray()
	for field: String in ["text", "card_name", "done_text"]:
		if not effect.has(field):
			result.append("needs '%s'" % field)
	if effect.has("cost") and not effect.has("poor_text"):
		result.append(UIText.t("needs 'poor_text' with 'cost'"))
	return result


# Offers the map for its cost, or says the Hero can't pay.
func visit(site: MapSite) -> Dictionary:
	var effect: Dictionary = site.entry["effect"]
	var raise_primary := MapObjectManager.BEHAVIORS["raise_primary"] as GDScript
	var cost: Dictionary = effect.get("cost", {})
	if not raise_primary.can_pay(cost):
		var poor := message(site, String(effect["poor_text"]).replace("{gold}", str(int(cost.get("gold", 0)))),
				"", raise_primary.cost_line(cost))
		poor["cost_caption"] = true
		poor["decline"] = "Leave"
		return poor
	var request := message(site, effect["text"], "", raise_primary.cost_line(cost))
	request["cost_caption"] = not cost.is_empty()
	request["choices"] = [{"id": CHOICE, "icon": site.entry["art"], "name": effect["card_name"], "detail": "",
			"description": effect["text"]}]
	request["decline"] = "Decline"
	return request


# Bought: pays, shows the whole map and uses the place up.
func answered(site: MapSite, choice: String) -> void:
	var effect: Dictionary = site.entry["effect"]
	var raise_primary := MapObjectManager.BEHAVIORS["raise_primary"] as GDScript
	var cost: Dictionary = effect.get("cost", {})
	if choice != CHOICE or not raise_primary.can_pay(cost):
		return
	for resource: String in cost:
		SaveData.add_resource(resource, -int(cost[resource]))
	if manager.reveal_map.is_valid():
		manager.reveal_map.call()
	site.use_up()
	manager.announce.call(String(effect["done_text"]))
