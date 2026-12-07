extends MapObjectBehavior
## Hero levels, once a run: the Forest of Knowledge (10
## levels, free), after HoMM3's Tree of Knowledge. A place asks one of "costs"
## ({} is free), each as likely, rolled from the run's seed for the place, and
## gives "gives_levels" (1 without). Its window offers them as one card
## ("card_name") with Decline; "{price}" in "text" is free_word or the cost.
## Too little to pay ("poor_text") or declining leaves it for later. The levels
## are the Experience still needed for them, so each level-up's choice follows
## as usual.

const CHOICE := "level"
## The source ExperienceManager.gained names.
const SOURCE := "forest_of_knowledge"


static func problems(effect: Dictionary) -> PackedStringArray:
	var result := PackedStringArray()
	for field: String in ["text", "card_name", "costs", "free_word", "poor_text"]:
		if not effect.has(field):
			result.append("needs '%s'" % field)
	if (effect.get("costs", []) as Array).is_empty():
		result.append(UIText.t("'costs' is empty"))
	return result


# Offers the levels at this place's price, or says the Hero can't pay.
func visit(site: MapSite) -> Dictionary:
	var effect: Dictionary = site.entry["effect"]
	var raise_primary := MapObjectManager.BEHAVIORS["raise_primary"] as GDScript
	var cost := price(site)
	var price_text := String(effect["free_word"])
	if not cost.is_empty():
		price_text = ", ".join(cost.keys().map(func(resource: String) -> String:
				return "%d %s" % [int(cost[resource]), resource.capitalize()]))
	if not raise_primary.can_pay(cost):
		var poor := message(site, String(effect["poor_text"]).replace("{price}", price_text), "",
				raise_primary.cost_line(cost))
		poor["cost_caption"] = true
		poor["decline"] = "Leave"
		return poor
	var text := String(effect["text"]).replace("{price}", price_text)
	var request := message(site, text, "", raise_primary.cost_line(cost))
	request["cost_caption"] = not cost.is_empty()
	request["choices"] = [{"id": CHOICE, "icon": site.entry["art"], "name": effect["card_name"], "detail": "",
			"description": text}]
	request["decline"] = "Decline"
	return request


# Bought: pays and gives the Experience the levels need.
func answered(site: MapSite, choice: String) -> void:
	var raise_primary := MapObjectManager.BEHAVIORS["raise_primary"] as GDScript
	var cost := price(site)
	if choice != CHOICE or not raise_primary.can_pay(cost) or manager.experience == null:
		return
	for resource: String in cost:
		SaveData.add_resource(resource, -int(cost[resource]))
	site.use_up()
	var experience := manager.experience
	var levels := int(site.entry["effect"].get("gives_levels", 1))
	experience.gain(maxf(experience.threshold(experience.level + levels) - experience.experience, 0.0), SOURCE)


## What this place asks, {} when free: one of costs, from the run's seed.
func price(site: MapSite) -> Dictionary:
	var costs: Array = site.entry["effect"]["costs"]
	var index := mini(int(manager.roll(site.number, "forest_of_knowledge") * costs.size()), costs.size() - 1)
	return costs[index]
