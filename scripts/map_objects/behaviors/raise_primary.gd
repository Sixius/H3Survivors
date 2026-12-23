extends MapObjectBehavior
## Primary skill points for the rest of the run: the Mercenary Camp, Marletto
## Tower, Star Axis and Garden of Revelation (+1 of one), the Schools of War and
## Magic (+1 of two, for Gold), the Arena (+2 of two) and the Library of
## Enlightenment (+2 of all four, from a Hero level).
##
## "primary" gives all its points at once; "choose" offers one of its entries as
## cards, with Decline. "cost" is paid from what is owned when the points are
## taken. "min_level" keeps the place shut below that Hero level, lowered by
## "level_skill" (Diplomacy for the Library): its levels' Hero levels in turn.
## Too low a level, too little to pay, or declining leaves the place for later.
## A "choose" with a "cost" (the Schools) shows the University's window, each
## choice with its price under it: a click trains it at
## once, and the other can't be trained any more. The request carries status and
## buy as learn_skill's does.
## "{gold}" in "poor_text" is the Gold the place costs.
## A window that only tells of points given ("primary") needs no "text": it
## shows the skill's picture over "+1 Attack", or all of them named. It can be
## ticked away for good: its request names SKIP_SETTING (MapObjectWindow, Run).

const ICON := "ui/primary/"
const SKIP_SETTING := "skill_place_windows"
## What the University's window says in place of its own words.
const WORDS := {"learned": "Trained", "learned_hint": "%s: trained", "buy_hint": "%s for %d Gold",
		"blocked_hint": "You can train here only once.", "leave_hint": "Return to the map"}
## Said of a School that can be paid: a click buys at once, and only once.
const ONE_PICK := "Only one can be trained, and it is paid for as you pick it."
const NAMES := {"attack": "Attack", "defense": "Defense", "spell_power": "Spell Power", "knowledge": "Knowledge"}


static func problems(effect: Dictionary) -> PackedStringArray:
	var result := PackedStringArray()
	if effect.has("primary") == effect.has("choose"):
		result.append(UIText.t("needs 'primary' or 'choose', not both"))
	var gains: Array = effect.get("choose", [])
	if effect.has("primary"):
		gains = [effect["primary"]]
	for gain: Dictionary in gains:
		if gain.is_empty():
			result.append(UIText.t("an empty set of points"))
		for skill: String in gain:
			if not NAMES.has(skill):
				result.append(UIText.t("unknown primary skill '%s'") % skill)
	if effect.has("choose") and not effect.has("text"):
		result.append(UIText.t("'choose' needs 'text'"))
	if effect.has("cost") and not effect.has("poor_text"):
		result.append(UIText.t("needs 'poor_text' with 'cost'"))
	if effect.has("min_level") and not effect.has("level_text"):
		result.append(UIText.t("needs 'level_text' with 'min_level'"))
	if effect.has("level_skill") and not effect.has("min_level"):
		result.append(UIText.t("needs 'min_level' with 'level_skill'"))
	return result


# Shut below its level, offers its choices for a price, too dear to pay, gives
# its points at once, or offers its choices for free.
func visit(site: MapSite) -> Dictionary:
	var effect: Dictionary = site.entry["effect"]
	var needed := required_level(effect)
	if manager.experience != null and manager.experience.level < needed:
		var shut := message(site, effect["level_text"] % needed)
		shut["decline"] = "Leave"
		return shut
	var cost: Dictionary = effect.get("cost", {})
	if effect.has("choose") and not cost.is_empty():
		var poor := not can_pay(cost)
		var text := String(effect["text"])
		if not poor:
			text += "\n" + UIText.t(ONE_PICK)
		var school := price_window(site, text, poor, _choices(effect), status.bind(site), buy.bind(site))
		school["words"] = WORDS
		school["one_only"] = true
		return school
	if not can_pay(cost):
		# A text that names the Gold says the cost already.
		var why := String(effect["poor_text"])
		var poor := message(site, why.replace("{gold}", str(int(cost.get("gold", 0)))),
				"", "" if "{gold}" in why else cost_line(cost))
		poor["cost_caption"] = true
		poor["decline"] = "Leave"
		return poor
	if effect.has("primary"):
		var gain: Dictionary = effect["primary"]
		_take(site, gain)
		var skills: Array = gain.keys()
		var given := message(site, effect.get("text", ""), ICON + skills[0] if skills.size() == 1 else "", gain_line(gain))
		if skills.size() > 1:
			given["rewards"] = skills.map(func(skill: String) -> Dictionary:
				return {"icon": ICON + skill, "caption": NAMES[skill]})
		given["skip_setting"] = SKIP_SETTING
		return given
	var request := message(site, effect["text"])
	request["choices"] = _choices(effect)
	request["decline"] = "Decline"
	return request


# What "choose" offers, as a window's cards: a choice's id is its place in the list.
static func _choices(effect: Dictionary) -> Array:
	var choices: Array = []
	for i: int in effect["choose"].size():
		var gain: Dictionary = effect["choose"][i]
		var skill: String = gain.keys()[0]
		choices.append({"id": str(i), "icon": ICON + skill, "name": gain_line(gain),
				"description": InfoCards.PRIMARY[skill][1]})
	return choices


# A choice taken: pays and gives its points.
func answered(site: MapSite, choice: String) -> void:
	if choice != "":
		buy(choice, site)


## Trains a choice, paying the place's cost, and uses the place up. False when
## there is no such choice, one was trained here already or it can't be paid.
func buy(choice: String, site: MapSite) -> bool:
	var effect: Dictionary = site.entry["effect"]
	if not effect.has("choose") or not choice.is_valid_int() or status(choice, site) != "available":
		return false
	var index := int(choice)
	if index < 0 or index >= effect["choose"].size():
		return false
	site.state["trained"] = choice
	_take(site, effect["choose"][index])
	return true


## A choice's state for the University's window: "learned" (trained here),
## "blocked" (the other one was), "available" or "poor" (too little to pay).
func status(choice: String, site: MapSite) -> String:
	if site.state.has("trained"):
		return "learned" if site.state["trained"] == choice else "blocked"
	return "available" if can_pay(site.entry["effect"].get("cost", {})) else "poor"


## The Hero level the place asks for, lowered by the Hero's level of its skill.
func required_level(effect: Dictionary) -> int:
	var needed := int(effect.get("min_level", 0))
	var lowered: Array = effect.get("level_skill", {}).get("levels", [])
	var skill_level := 0
	if not lowered.is_empty() and manager.hero != null:
		skill_level = manager.hero.skills.level(effect["level_skill"]["skill"])
	if skill_level > 0:
		needed = mini(needed, int(lowered[mini(skill_level, lowered.size()) - 1]))
	return needed


## Whether the resources owned cover the cost.
static func can_pay(cost: Dictionary) -> bool:
	var owned := SaveData.resources()
	for resource: String in cost:
		if int(owned.get(resource, 0)) < int(cost[resource]):
			return false
	return true


## "+2 Attack", or "+2 to every primary skill" when it is all four alike.
static func gain_line(gain: Dictionary) -> String:
	var values := gain.values()
	if gain.size() == NAMES.size() and values.all(func(v: Variant) -> bool: return v == values[0]):
		return UIText.t("+%d to every primary skill") % int(values[0])
	var parts: Array = []
	for skill: String in gain:
		parts.append("+%d %s" % [int(gain[skill]), NAMES[skill]])
	return ", ".join(parts)


## "Costs 1000 Gold", or "" for nothing.
static func cost_line(cost: Dictionary) -> String:
	if cost.is_empty():
		return ""
	var parts: Array = []
	for resource: String in cost:
		parts.append("%d %s" % [int(cost[resource]), resource.capitalize()])
	return "Costs " + ", ".join(parts)


# Pays, adds the points to the Hero's own primary skills and uses the place up.
func _take(site: MapSite, gain: Dictionary) -> void:
	var cost: Dictionary = site.entry["effect"].get("cost", {})
	for resource: String in cost:
		SaveData.add_resource(resource, -int(cost[resource]))
	var primary := manager.hero.stats.base_primary_skills()
	for skill: String in gain:
		primary[skill] = int(primary.get(skill, 0)) + int(gain[skill])
	manager.hero.stats.set_primary_skills(primary)
	site.use_up()
