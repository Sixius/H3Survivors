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
## "{gold}" in "poor_text" is the Gold the place costs.
## A window that only tells of points given ("primary") needs no "text": it
## shows the skill's picture over "+1 Attack", or all of them named. It can be
## ticked away for good: its request names SKIP_SETTING (MapObjectWindow, Run).

const ICON := "ui/primary/"
const SKIP_SETTING := "skill_place_windows"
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


# Shut below its level, too dear to pay, gives its points at once, or offers
# its choices.
func visit(site: MapSite) -> Dictionary:
	var effect: Dictionary = site.entry["effect"]
	var needed := required_level(effect)
	if manager.experience != null and manager.experience.level < needed:
		var shut := message(site, effect["level_text"] % needed)
		shut["decline"] = "Leave"
		return shut
	var cost: Dictionary = effect.get("cost", {})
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
	var request := message(site, effect["text"], "", cost_line(cost))
	request["cost_caption"] = not cost.is_empty()
	var choices: Array = []
	for i: int in effect["choose"].size():
		var gain: Dictionary = effect["choose"][i]
		var skill: String = gain.keys()[0]
		choices.append({"id": str(i), "icon": ICON + skill, "name": gain_line(gain),
				"description": InfoCards.PRIMARY[skill][1]})
	request["choices"] = choices
	request["decline"] = "Decline"
	return request


# A choice taken: pays and gives its points.
func answered(site: MapSite, choice: String) -> void:
	var effect: Dictionary = site.entry["effect"]
	if choice == "" or not effect.has("choose") or not choice.is_valid_int():
		return
	var index := int(choice)
	if index < 0 or index >= effect["choose"].size() or not can_pay(effect.get("cost", {})):
		return
	_take(site, effect["choose"][index])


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
