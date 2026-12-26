extends MapObjectBehavior
## A choice of spells of one level, or Decline: the shrines. The offers follow
## the level-up's rules (LevelUpPool.spell_offers). Declining, or finding nothing
## to learn, leaves the shrine for later; taking a spell uses it up. A full
## spell book is said in the note over the Hero's head, with no window, as is
## too little Wisdom from the second visit on.


static func problems(effect: Dictionary) -> PackedStringArray:
	var result := PackedStringArray()
	for field: String in ["spell_level", "choices", "text", "nothing_text"]:
		if not effect.has(field):
			result.append("needs '%s'" % field)
	return result


# Offers the shrine's spells, or says why there are none.
func visit(site: MapSite) -> Dictionary:
	var effect: Dictionary = site.entry["effect"]
	# The same shrine offers the same spells while what can be learned is unchanged.
	# The Hero's Town's Library adds to the choices.
	var choices := int(effect["choices"]) + int(TownSpecials.total(manager.hero.town, "spell_choices"))
	var offers := LevelUpPool.spell_offers(manager.hero, int(effect["spell_level"]), choices, "site%d" % site.number)
	site.state["offers"] = offers
	if offers.is_empty():
		var why := _nothing_text(effect)
		# A full spell book is said over the Hero's head, without a window.
		if effect.has("full_text") and why == effect["full_text"]:
			manager.note.call(why)
			return {}
		# Too little Wisdom: a window the first time, a note after.
		if effect.has("wisdom_text") and why == effect["wisdom_text"]:
			if site.state.get("wisdom_told", false):
				manager.note.call(why)
				return {}
			site.state["wisdom_told"] = true
		var nothing := message(site, why)
		nothing["decline"] = "Leave"
		return nothing
	var request := message(site, effect["text"])
	request["choices"] = offers.map(func(offer: Dictionary) -> Dictionary:
		return {"id": offer["id"], "icon": offer["icon"], "name": offer["name"], "detail": offer["change"],
				"description": offer["description"],
				"mark": LevelUpPool.school_mark(offer["id"], manager.hero)})
	request["decline"] = "Decline"
	return request


# Why nothing is offered, in one plain line: too little Wisdom, a full spell
# book, or else the shrine's own line.
func _nothing_text(effect: Dictionary) -> String:
	var hero := manager.hero
	if effect.has("wisdom_text") and int(effect["spell_level"]) > hero.stats.get_stat("max_spell_level"):
		return effect["wisdom_text"]
	var cap := int(JsonFile.load_dict(LevelUpPool.PATH)["spell_cap"])
	if effect.has("full_text") and hero.spellbook.learned_count() >= cap:
		return effect["full_text"]
	return effect["nothing_text"]


# A spell taken: learned (or raised), and the shrine is used up. One that can't
# be learned any more (a level-up answered first took it, or the last place in
# the spell book) leaves the shrine for later.
func answered(site: MapSite, choice: String) -> void:
	for offer: Dictionary in site.state.get("offers", []):
		if offer["id"] != choice:
			continue
		var level := int(site.entry["effect"]["spell_level"])
		var still := LevelUpPool.spell_offers(manager.hero, level, SpellData.all().size(), "site%d" % site.number).filter(
				func(now: Dictionary) -> bool: return now["id"] == choice)
		if still.is_empty():
			manager.announce.call(_nothing_text(site.entry["effect"]))
			return
		LevelUpPool.apply(still[0], manager.hero, manager.experience)
		Events.upgrade_chosen.emit(still[0]["kind"], choice)
		site.use_up()
		return
