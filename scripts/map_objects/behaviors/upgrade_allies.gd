extends MapObjectBehavior
## Every creature with an upgrade fights as its upgraded kin for a Week (7 Days
## from the visit), for free: the Hill Fort. Left unused when there is nothing to
## upgrade, saying nothing_text as plain text over the Hero's head, no window. With
## "refresh_weeks" [low, high] it is ready again that many Weeks later, rolled
## per visit; text then names the Weeks with %d. The message shows a small
## picture of every creature upgraded, with its name.


static func problems(effect: Dictionary) -> PackedStringArray:
	var result := PackedStringArray()
	for field: String in ["text", "nothing_text"]:
		if not effect.has(field):
			result.append("needs '%s'" % field)
	if effect.has("refresh_weeks"):
		var weeks_problem := refresh_weeks_problem(effect)
		if not weeks_problem.is_empty():
			result.append(weeks_problem)
		if not "%d" in String(effect.get("text", "")):
			result.append(UIText.t("text: needs %d for the Weeks until it is ready again"))
	return result


# Upgrades every creature that can be for a Week, and shows which; with none,
# a note over the Hero's head.
func visit(site: MapSite) -> Dictionary:
	var effect: Dictionary = site.entry["effect"]
	var upgraded := manager.allies.upgrade_until_week()
	if upgraded.is_empty():
		manager.note.call(effect["nothing_text"])
		return {}
	site.use_up()
	var text: String = effect["text"]
	if effect.has("refresh_weeks"):
		var weeks := refresh_weeks(site)
		site.state["ready_week"] = Calendar.week + weeks
		text = text % weeks
	var caption := UIText.t("%d creature%s upgraded") % [upgraded.size(), "" if upgraded.size() == 1 else "s"]
	var result := message(site, text, "", caption)
	var names := {}
	for creature: Dictionary in ContentFilter.all_creatures():
		names[creature["id"]] = creature["name"]
	result["rewards"] = upgraded.map(func(id: String) -> Dictionary:
		return {"icon": "ui/creature_small/" + id, "caption": String(names.get(id, id.capitalize()))})
	return result

