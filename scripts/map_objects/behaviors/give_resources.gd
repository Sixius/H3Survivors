extends MapObjectBehavior
## Some of one resource, chosen from a list, once (each Week with "refresh":
## "week"): the Windmill. With "gold" in place of resources and amount, that
## much gold (scaled as data loads): the Water Wheel. No window: the
## amount rises over the Hero's head, as for a pile picked up.


static func problems(effect: Dictionary) -> PackedStringArray:
	var result := PackedStringArray()
	if effect.has("gold"):
		if effect.has("resources") or effect.has("amount"):
			result.append(UIText.t("'gold' takes the place of 'resources' and 'amount'"))
	else:
		for field: String in ["resources", "amount"]:
			if not effect.has(field):
				result.append("needs '%s'" % field)
	for field: String in ["amount", "gold"]:
		if effect.has(field) and effect[field][0] > effect[field][1]:
			result.append(UIText.t("%s: the first number must not be above the second") % field)
	return result


# Rolls the resource and the amount (afresh after each refill) and gives them.
func visit(site: MapSite) -> Dictionary:
	var effect: Dictionary = site.entry["effect"]
	var choices: Array = effect.get("resources", ["gold"])
	# A refilled place rolls afresh; the first visit keeps the old keys.
	var suffix := "" if site.refills == 0 else str(site.refills)
	var resource: String = choices[mini(int(manager.roll(site.number, "resource" + suffix) * choices.size()), choices.size() - 1)]
	var range_: Array = effect.get("gold", effect.get("amount"))
	var low := int(range_[0])
	var amount := low + mini(int(manager.roll(site.number, "amount" + suffix) * (int(range_[1]) - low + 1)),
			int(range_[1]) - low)
	manager.resources.pick_up(resource, amount)
	site.use_up()
	return {}
