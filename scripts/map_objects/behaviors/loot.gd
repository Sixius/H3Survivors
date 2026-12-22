extends MapObjectBehavior
## One of several finds, once, chosen by chance: the Wagon. Each outcome is
## {chance, artifact: class} or {chance, resources: [...], amount: [low, high]},
## or {chance} alone for nothing. An artifact class with none left that work
## gives the next outcome's resources instead. No window: a resource rises over
## the Hero's head, an artifact is announced, and nothing says empty_text.
## An outcome's "gold" [low, high] is Gold given too, or alone: with an amount
## it is as far up its range as the amount is up its own (the Campfire: 100 Gold
## for each of the resource). With "refresh": "week" the place fills again each
## Week and rolls afresh (the Mystical Garden). "boost" is a flat change to one
## of the Hero's stats for some Days that comes with whatever is found: the
## Warrior's Tomb's lost Morale.


static func problems(effect: Dictionary) -> PackedStringArray:
	var result := PackedStringArray()
	for field: String in ["outcomes", "empty_text"]:
		if not effect.has(field):
			result.append("needs '%s'" % field)
	for outcome: Dictionary in effect.get("outcomes", []):
		if not outcome.has("chance"):
			result.append(UIText.t("outcomes: each needs 'chance'"))
		if outcome.has("resources") != outcome.has("amount"):
			result.append(UIText.t("outcomes: 'resources' and 'amount' go together"))
		for field: String in ["amount", "gold"]:
			if outcome.has(field) and int(outcome[field][0]) > int(outcome[field][1]):
				result.append(UIText.t("outcomes: %s's first number must not be above the second") % field)
	if effect.has("boost"):
		for field: String in ["stat", "amount", "days", "text"]:
			if not effect["boost"].has(field):
				result.append(UIText.t("boost: needs '%s'") % field)
	return result


# Rolls the outcome (afresh after each refill), gives the boost, then the
# artifact, or the resource and Gold, or says there was nothing.
func visit(site: MapSite) -> Dictionary:
	var effect: Dictionary = site.entry["effect"]
	var outcomes: Array = effect["outcomes"]
	var chances := outcomes.map(func(outcome: Dictionary) -> float: return float(outcome["chance"]))
	# A refilled place rolls afresh; the first visit keeps the old keys.
	var suffix := "" if site.refills == 0 else str(site.refills)
	var index := MapObjectManager._pick(chances, manager.roll(site.number, "outcome" + suffix))
	site.use_up()
	if effect.has("boost"):
		var boost: Dictionary = effect["boost"]
		manager.boost("map_object/" + String(site.entry["id"]), boost["stat"], float(boost["amount"]),
				float(boost["days"]) * Calendar.day_seconds(), boost.get("fade_text", ""), "", 0.0, "flat")
		manager.show_stat_change(boost["stat"], int(boost["amount"]))
		var told: String = boost["text"]
		manager.announce.call(told % int(boost["days"]) if "%d" in told else told)
	var outcome: Dictionary = outcomes[index]
	if outcome.has("artifact"):
		if manager.give_artifact.is_valid() and manager.give_artifact.call(outcome["artifact"], site.position, site.entry["id"]):
			return {}
		# Nothing of that class left: the first resource outcome stands in.
		for other: Dictionary in outcomes:
			if other.has("resources"):
				outcome = other
				break
	# How far up its range the amount is; the gold with it goes as far up its own.
	var share := manager.roll(site.number, "amount" + suffix)
	if outcome.has("resources"):
		var choices: Array = outcome["resources"]
		var resource: String = choices[mini(int(manager.roll(site.number, "resource" + suffix) * choices.size()),
				choices.size() - 1)]
		var low := int(outcome["amount"][0])
		var span := int(outcome["amount"][1]) - low
		var more := mini(int(share * (span + 1)), span)
		manager.resources.pick_up(resource, low + more)
		share = float(more) / span if span > 0 else 0.0
	if outcome.has("gold"):
		var least := int(outcome["gold"][0])
		var most := int(outcome["gold"][1])
		var gold := least + (roundi(share * (most - least)) if outcome.has("resources")
				else mini(int(share * (most - least + 1)), most - least))
		manager.resources.pick_up("gold", gold)
	if outcome.has("resources") or outcome.has("gold"):
		return {}
	manager.announce.call(effect["empty_text"])
	return {}
