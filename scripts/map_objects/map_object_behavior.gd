class_name MapObjectBehavior
extends RefCounted
## What a kind of place on the map does. The effect's "type" in map_objects.json
## names one of these in MapObjectManager.BEHAVIORS; one instance serves every
## place of that type.
##
## A new kind of place: add a script beside this one that extends it, override
## what it needs, register it in MapObjectManager.BEHAVIORS and list its effect
## fields in the schema. The usual flow is: the Hero rides within reach, visit()
## says what window to show (or {} for none), and answered() hears the choice.
## Places that act over time (flags rising) override update() instead.
## docs/MAP-OBJECTS.md has the checklist, the design rules and the pitfalls.

## Set by MapObjectManager: the run's Hero, allies, resources and the rest.
var manager: MapObjectManager


## What is wrong with an entry's effect: missing or meaningless fields. The data
## check calls it, so each behavior keeps its own rules.
static func problems(_effect: Dictionary) -> PackedStringArray:
	return PackedStringArray()


## Whether places of this entry are laid or drift in this run at all, asked
## once as the run starts.
func can_appear(_entry: Dictionary) -> bool:
	return true


## How many of this entry are laid with the map in this run, asked once as the
## run starts. Most take the entry's count; with count_min, a number from
## count_min to count, rolled by the run's seed.
func run_count(entry: Dictionary) -> int:
	var most := int(entry.get("count", 0))
	if not entry.has("count_min"):
		return most
	var least := mini(int(entry["count_min"]), most)
	return least + mini(int(manager.roll(0, "count/" + String(entry["id"])) * (most - least + 1)), most - least)


## Each frame for each place not used up. near: the Hero is within reach and has
## not stayed there since the last visit.
func update(site: MapSite, near: bool, _delta: float) -> void:
	if near:
		manager.visit(site)


## The player clicked the place from afar (Ultimate Scouting): by default as if
## the Hero had just come within reach.
func called(site: MapSite) -> void:
	update(site, true, 0.0)


## The Hero arrived. Returns the window to show, as MapObjectWindow takes it,
## or {} for none. Mark the place used with site.use_up().
func visit(_site: MapSite) -> Dictionary:
	return {}


## The window's answer: a choice's id, or "" for OK or Decline.
func answered(_site: MapSite, _choice: String) -> void:
	pass


## The run is ending: anything this kind of place adds to its totals, as
## {resource: amount}.
func run_bonus(_sites: Array[MapSite], _collected: Dictionary) -> Dictionary:
	return {}


## Weeks until a place is ready again after this visit, within its effect's
## refresh_weeks [low, high], rolled per place and visit by the run's seed.
func refresh_weeks(site: MapSite) -> int:
	var weeks: Array = site.entry["effect"]["refresh_weeks"]
	var low := int(weeks[0])
	var span := int(weeks[1]) - low
	return low + mini(int(manager.roll(site.number, "refresh%d" % site.refills) * (span + 1)), span)


## The problem with an effect's refresh_weeks, or "" when there is none.
static func refresh_weeks_problem(effect: Dictionary) -> String:
	var weeks: Array = effect.get("refresh_weeks", [1, 1])
	if weeks.size() != 2 or int(weeks[0]) < 1 or int(weeks[0]) > int(weeks[1]):
		return UIText.t("refresh_weeks: two numbers of Weeks, the first at least 1 and not above the second")
	return ""


## The window of a place that sells choices, each for the effect's cost
## (ui/university_window.gd): the University and the Schools. text: what the
## place offers; the effect's poor_text follows it, with "{gold}" filled in, when
## poor. choices: [{id, icon, name, description}]; status and buy: that window's.
static func price_window(site: MapSite, text: String, poor: bool, choices: Array, status: Callable,
		buy: Callable) -> Dictionary:
	var effect: Dictionary = site.entry["effect"]
	var cost: Dictionary = effect["cost"]
	if poor:
		text += "\n" + String(effect["poor_text"]).replace("{gold}", str(int(cost.get("gold", 0))))
	var request := message(site, text)
	request.merge({"show": "university", "speech": text, "picture": site.entry["art"], "cost": cost,
			"choices": choices, "status": status, "buy": buy}, true)
	return request


## Window helpers.
static func message(site: MapSite, text: String, icon := "", caption := "") -> Dictionary:
	return {"title": site.entry["name"], "text": text, "icon": icon, "caption": caption, "choices": [], "decline": ""}
