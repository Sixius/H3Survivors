extends MapObjectBehavior
## Every piece of Experience lying on the map flies to the Hero: the Learning
## Stone. No window, so the game goes on while it comes in. Left unused when
## there is none lying.


static func problems(effect: Dictionary) -> PackedStringArray:
	var result := PackedStringArray()
	for field: String in ["text", "nothing_text"]:
		if not effect.has(field):
			result.append("needs '%s'" % field)
	return result


# Sets every piece of Experience flying in; says so (or that there is none).
func visit(site: MapSite) -> Dictionary:
	var effect: Dictionary = site.entry["effect"]
	if manager.experience == null or manager.experience.pull_all() == 0:
		manager.announce.call(effect["nothing_text"])
		return {}
	site.use_up()
	manager.announce.call(effect["text"])
	return {}
