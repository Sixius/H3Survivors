extends MapObjectBehavior
## A secondary skill the Hero doesn't have, at Basic: the Witch Hut (one, free,
## taught at once) and the University (a choice of several, each for a price).
## The skills follow the level-up's rules (LevelUpPool.skill_offers: the class's
## chances, room for one more), and a place keeps the ones it first showed.
##
## "choices" is how many it holds. Without "cost" or "ask" the first that can
## still be learned is taught and the place is used up; its window only tells of
## it. With "cost" they are offered as cards with Decline, one bought a visit,
## paid from what is owned; with "ask" and no cost (the Witch Hut) the same, for free. The place is used up once all are taken.
## "{skill}" in "text" names the skill when there is only one. Nothing to
## learn (full_text when the Hero has no room for another skill, else
## nothing_text), too little to pay, or declining leaves the place for later.
## A place with no cost and no room left says full_text in a line, with no
## window.
## A place with a cost shows HoMM3's University window (show "university",
## ui/university_window.gd): every skill it holds, each with
## its price ("Learned" once the Hero knows it, red with too little Gold or no
## room); a click buys at once and the window stays, so several can be bought
## in one visit. The request carries status (func(id) -> String, see status())
## and buy (func(id) -> bool), and as speech, shown without the imported clerk's
## words, "text" with "poor_text" ("{gold}": the Gold a skill costs) after it.


static func problems(effect: Dictionary) -> PackedStringArray:
	var result := PackedStringArray()
	for field: String in ["choices", "text", "nothing_text"]:
		if not effect.has(field):
			result.append("needs '%s'" % field)
	if effect.has("cost") and not effect.has("poor_text"):
		result.append(UIText.t("needs 'poor_text' with 'cost'"))
	return result


# Says there is nothing to learn, teaches the skill at once, opens the
# University window, or offers the skills as cards, by how the place is set up.
func visit(site: MapSite) -> Dictionary:
	var effect: Dictionary = site.entry["effect"]
	var offers := _offers(site)
	if offers.is_empty():
		# A free place with no room left only says so in a line, without a
		# window or a pause (the Witch Hut).
		if _full(effect) and (effect.get("cost", {}) as Dictionary).is_empty():
			manager.announce.call(effect["full_text"])
			return {}
		var nothing := message(site, _nothing_text(effect))
		nothing["decline"] = "Leave"
		return nothing
	var cost: Dictionary = effect.get("cost", {})
	if not _asks(effect):
		var offer: Dictionary = offers[0]
		_teach(site, offer)
		site.use_up()
		return message(site, String(effect["text"]).replace("{skill}", offer["name"]), offer["icon"], offer["name"])
	var raise_primary := MapObjectManager.BEHAVIORS["raise_primary"] as GDScript
	# Too little to pay still shows what is taught, and
	# poor_text says why.
	var poor: bool = not cost.is_empty() and not raise_primary.can_pay(cost)
	var text := String(effect["text"])
	if offers.size() == 1:
		text = text.replace("{skill}", offers[0]["name"])
	if poor:
		text += "\n" + String(effect["poor_text"]).replace("{gold}", str(int(cost.get("gold", 0))))
	var request := message(site, text, "", raise_primary.cost_line(cost))
	request["cost_caption"] = not cost.is_empty()
	if not cost.is_empty():
		request["show"] = "university"
		request["speech"] = text
		request["picture"] = site.entry["art"]
		request["cost"] = cost
		request["choices"] = _held(site)
		request["status"] = status.bind(site)
		request["buy"] = buy.bind(site)
		return request
	request["choices"] = offers.map(func(offer: Dictionary) -> Dictionary:
		return {"id": offer["id"], "icon": offer["icon"], "name": offer["name"], "detail": offer["change"],
				"description": offer["description"]})
	request["decline"] = "Decline"
	return request


# A card taken in a place that asks: buys that skill.
func answered(site: MapSite, choice: String) -> void:
	if choice == "" or not _asks(site.entry["effect"]):
		return
	# What it offered may be known, or its room gone, since the cards were made (a
	# level-up answered first).
	if not buy(choice, site):
		manager.announce.call(_nothing_text(site.entry["effect"]))


## Teaches a skill the place holds, paying its cost from what is owned. False
## when it isn't held here, is known, or can't be learned or paid for now. The
## place is used up once the Hero knows every skill it holds.
func buy(skill_id: String, site: MapSite) -> bool:
	var cost: Dictionary = site.entry["effect"].get("cost", {})
	var raise_primary := MapObjectManager.BEHAVIORS["raise_primary"] as GDScript
	for offer: Dictionary in _offers(site):
		if offer["id"] != skill_id or (not cost.is_empty() and not raise_primary.can_pay(cost)):
			continue
		for resource: String in cost:
			SaveData.add_resource(resource, -int(cost[resource]))
		_teach(site, offer)
		if site.state["skills"].all(func(id: String) -> bool: return manager.hero.skills.level(id) > 0):
			site.use_up()
		return true
	return false


## A held skill's state: "learned" (the Hero knows it), "available", "poor"
## (too little to pay) or "blocked" (it can't be learned now: no room).
func status(skill_id: String, site: MapSite) -> String:
	if manager.hero.skills.level(skill_id) > 0:
		return "learned"
	if not _offers(site).any(func(offer: Dictionary) -> bool: return offer["id"] == skill_id):
		return "blocked"
	var raise_primary := MapObjectManager.BEHAVIORS["raise_primary"] as GDScript
	var cost: Dictionary = site.entry["effect"].get("cost", {})
	return "available" if cost.is_empty() or raise_primary.can_pay(cost) else "poor"


# Every skill the place holds, known or not, as the University window shows them.
func _held(site: MapSite) -> Array:
	_offers(site)
	return (site.state["skills"] as Array).map(func(id: String) -> Dictionary:
		var skill := SkillManager.find(id)
		return {"id": id, "icon": "skill/" + id, "name": skill.get("name", id.capitalize()),
				"description": SkillManager.level_text(skill, 1)})


# Whether the skills are offered as cards with Decline, not taught at once.
static func _asks(effect: Dictionary) -> bool:
	return not (effect.get("cost", {}) as Dictionary).is_empty() or bool(effect.get("ask", false))


## The skills the place holds that the Hero can learn now, as level-up offers.
## It holds the ones first drawn for it.
func _offers(site: MapSite) -> Array:
	var hero := manager.hero
	if not site.state.has("skills"):
		var drawn := LevelUpPool.skill_offers(hero, int(site.entry["effect"]["choices"]), "site%d" % site.number)
		site.state["skills"] = drawn.map(func(offer: Dictionary) -> String: return offer["id"])
		site.state["taught"] = []
	var held: Array = site.state["skills"]
	var taught: Array = site.state["taught"]
	return LevelUpPool.skill_offers(hero, -1, "site%d" % site.number).filter(func(offer: Dictionary) -> bool:
		return offer["id"] in held and not offer["id"] in taught)


# Teaches a skill and notes it as taught here.
func _teach(site: MapSite, offer: Dictionary) -> void:
	LevelUpPool.apply(offer, manager.hero, manager.experience)
	Events.upgrade_chosen.emit(offer["kind"], offer["id"])
	site.state["taught"].append(offer["id"])


# Why nothing is taught, in one plain line: no room for another skill, or else
# the place's own line.
func _nothing_text(effect: Dictionary) -> String:
	return effect["full_text"] if _full(effect) else effect["nothing_text"]


# The place has a line for it and the Hero has no room for another skill.
func _full(effect: Dictionary) -> bool:
	var hero := manager.hero
	return effect.has("full_text") and hero.skills.ids().size() >= LevelUpPool.skill_cap(hero)
