extends MapObjectBehavior
## Pandora's Box: opened, it lets out a horde for the rest of the run (the
## spawner's pandora rules in balance.json: as many enemies as the game can
## hold, waves without pause), and each Day from then on counts "score_mult"
## times in the score. Its window warns ("text") and offers
## the box as one card ("card_name") with Decline; declining leaves it shut for
## later. Opened, it is used up and "open_text" is announced.

const CHOICE := "open"


static func problems(effect: Dictionary) -> PackedStringArray:
	var result := PackedStringArray()
	for field: String in ["text", "card_name", "open_text", "score_mult"]:
		if not effect.has(field):
			result.append("needs '%s'" % field)
	if float(effect.get("score_mult", 1.0)) < 1.0:
		result.append(UIText.t("'score_mult' below 1"))
	return result


# The warning, with the box as one card and Decline.
func visit(site: MapSite) -> Dictionary:
	var effect: Dictionary = site.entry["effect"]
	var request := message(site, String(effect["text"]).replace("{mult}", _mult_text(effect)))
	request["choices"] = [{"id": CHOICE, "icon": site.entry["art"], "name": effect["card_name"], "detail": "",
			"description": String(effect["text"]).replace("{mult}", _mult_text(effect))}]
	request["decline"] = "Decline"
	return request


# Opened: the horde comes and the score counts more from today.
func answered(site: MapSite, choice: String) -> void:
	if choice != CHOICE:
		return
	var effect: Dictionary = site.entry["effect"]
	site.use_up()
	if manager.open_pandora.is_valid():
		manager.open_pandora.call(float(effect["score_mult"]))
	manager.announce.call(String(effect["open_text"]).replace("{mult}", _mult_text(effect)))


# score_mult as words: "2", or "1.5".
static func _mult_text(effect: Dictionary) -> String:
	var mult := float(effect.get("score_mult", 1.0))
	return str(int(mult)) if is_equal_approx(mult, roundf(mult)) else str(mult)
