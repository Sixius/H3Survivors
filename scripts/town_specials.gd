class_name TownSpecials
extends RefCounted
## What the Towns' special buildings give a run with a Hero of their Town, read
## from buildings.json: primary skill points and stats from the start, stats
## while besieging a castle or facing a Month's boss (HoMM3's bonuses for
## defending the Town), Experience and a map place's boost at the start, mana
## filled as a Week starts, one more spell at the shrines, and resources and
## interest each Week. Only built buildings give anything; one built over
## (the Mystic Pond under the Fountain of Fortune) still gives its own.

## The stats' source from the start of a run, and while besieging.
const SOURCE := "town_building"
const SIEGE_SOURCE := "town_building/siege"


## Every building built in the Town, those built over among them.
static func built(town_id: String) -> Array:
	return TownRules.buildings(town_id).filter(func(entry: Dictionary) -> bool:
		return TownRules.is_built(town_id, entry["id"]))


## A number summed over the Town's built buildings.
static func total(town_id: String, field: String) -> float:
	var sum := 0.0
	for entry: Dictionary in built(town_id):
		sum += float(entry.get(field, 0.0))
	return sum


## Primary skill points the Town's Heroes start with, as {skill: points}.
static func primary(town_id: String) -> Dictionary:
	var points := {}
	for entry: Dictionary in built(town_id):
		var own: Dictionary = entry.get("primary", {})
		for skill: String in own:
			points[skill] = int(points.get(skill, 0)) + int(own[skill])
	return points


## The stat changes of a list ("start_effects" or "siege_effects") over the
## Town's built buildings.
static func effects(town_id: String, list: String) -> Array:
	var result: Array = []
	for entry: Dictionary in built(town_id):
		result.append_array(entry.get(list, []))
	return result


## Puts the buildings' lasting stats on the Hero, as a run starts.
static func apply_start(hero: Hero) -> void:
	hero.stats.remove_modifiers(SOURCE)
	for effect: Dictionary in effects(hero.town, "start_effects"):
		hero.stats.add_modifier(SOURCE, effect["stat"], effect["kind"], float(effect["value"]))


## The siege stats go on (the Hero is near a castle that stands, or a Month's
## boss is on screen) or come off. Returns whether anything changed.
static func set_besieging(hero: Hero, on: bool, was_on: bool) -> bool:
	if on == was_on:
		return false
	hero.stats.remove_modifiers(SIEGE_SOURCE)
	var changed := false
	if on:
		for effect: Dictionary in effects(hero.town, "siege_effects"):
			hero.stats.add_modifier(SIEGE_SOURCE, effect["stat"], effect["kind"], float(effect["value"]))
			changed = true
	return changed or was_on


## The map places' boosts a run starts with, each as {"source", "stat",
## "percent", "seconds", "fade_text", "text"}: the place's own boost, under its
## own source, so a visit to the place itself starts it again.
static func start_boosts(town_id: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for entry: Dictionary in built(town_id):
		if not entry.has("start_boost"):
			continue
		var place := MapObjectManager.find(entry["start_boost"]["place"])
		var effect: Dictionary = place.get("effect", {})
		if not effect.has("stat") or not effect.has("percent"):
			continue
		var days := float(entry["start_boost"]["days"])
		var text: String = effect.get("text", "")
		result.append({"source": "map_object/" + String(place["id"]), "stat": effect["stat"],
				"percent": float(effect["percent"]), "seconds": days * Calendar.day_seconds(),
				"fade_text": effect.get("fade_text", ""),
				"text": "%s: %s" % [entry["name"], text % int(days) if "%d" in text else text]})
	return result


## Whether the Town's buildings fill the Hero's mana as that Week starts.
static func fills_mana(town_id: String, week: int) -> bool:
	return built(town_id).any(func(entry: Dictionary) -> bool:
		return entry.has("mana_fill_weeks") and (week - 1) % int(entry["mana_fill_weeks"]) == 0)


## What the Town's buildings add as a Week starts, as {resource: amount}: one
## of a building's resources by the roll (func(key: String) -> float, from 0 up
## to 1), and interest on the gold the run has gathered so far.
static func week_income(town_id: String, roll: Callable, gathered_gold: int) -> Dictionary:
	var income := {}
	for entry: Dictionary in built(town_id):
		if entry.has("random_income_per_week"):
			var pond: Dictionary = entry["random_income_per_week"]
			var resources: Array = pond["resources"]
			var resource: String = resources[mini(int(float(roll.call(entry["id"] + "/resource")) * resources.size()), resources.size() - 1)]
			var least := int(pond["amount"][0])
			var spread := int(pond["amount"][1]) - least + 1
			var amount := least + mini(int(float(roll.call(entry["id"] + "/amount")) * spread), spread - 1)
			income[resource] = int(income.get(resource, 0)) + amount
		if entry.has("interest_per_week"):
			var interest := floori(gathered_gold * float(entry["interest_per_week"]))
			if interest > 0:
				income["gold"] = int(income.get("gold", 0)) + interest
	return income
