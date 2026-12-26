class_name Diplomacy
extends Node
## Diplomacy: an enemy up to join_max_level rolls once, the first time it comes
## within reach of the Hero, to change sides (join_chance, twice as likely for
## the Hero's own Town). One that joins fights for the Hero as an ally of its
## kind for `days` Days, the one it joined on counting as the first (2 Days, was until the next Day), then walks off. It gives no Experience, takes
## no army slot and isn't saved.

const BALANCE_PATH := "res://data/balance.json"
## How far the debug command looks, about a screen.
const PARLEY_RADIUS := 800.0
## How far a tall creature's contact spot may lie from the Hero's feet, for the search.
const SPOT_ROOM := 80.0

## Creatures won over this run, for the end screen.
var won_over := 0
## Creatures that ran from the Hero this run (Ultimate).
var fled := 0
## Takes a creature off the field without it dying, such as Run.dismiss_creature.
var dismiss: Callable = func(_creature: Creature) -> void: pass

var _hero: Hero
var _allies: AllyManager
var _rules: Dictionary = {}
## Creature.serial -> true for those that have rolled.
var _rolled: Dictionary = {}
## The Day each guest walks off at the start of.
var _leaves: Dictionary[Ally, int] = {}
## Creature id -> its entry, for its Town and an ally's stats.
var _entries: Dictionary = {}


## Starts a run: nobody has rolled to join yet.
func setup(hero: Hero, allies: AllyManager) -> void:
	_hero = hero
	_allies = allies
	won_over = 0
	fled = 0
	_rolled.clear()
	_leaves.clear()
	_entries.clear()
	for entry: Dictionary in ContentFilter.all_creatures():
		_entries[entry["id"]] = entry
	var rules: Variant = JsonFile.load_field(BALANCE_PATH, "skills")
	_rules = rules["diplomacy"] if rules is Dictionary else {}
	if not Events.day_started.is_connected(_on_day_started):
		Events.day_started.connect(_on_day_started)


## Whether this creature could change sides at all: weak enough and no boss.
func may_join(creature: Creature, max_level: int) -> bool:
	return creature.is_alive() and creature.level <= max_level and not creature.is_boss \
			and creature.elite.is_empty() and _entries.has(creature.creature_id)


## The highest creature level that may join, for this creature: join_max_level,
## or join_own_level where that is higher and it is of the Hero's own Town.
func level_limit(creature: Creature) -> int:
	var limit := int(_hero.stats.get_stat("join_max_level"))
	if _is_own(creature):
		limit = maxi(limit, int(_hero.stats.get_stat("join_own_level")))
	return limit


# Whether a creature is of the Hero's own Town.
func _is_own(creature: Creature) -> bool:
	return _entries.has(creature.creature_id) and _entries[creature.creature_id]["town"] == _hero.town


## The chance this creature joins when it first reaches the Hero.
func chance_for(creature: Creature) -> float:
	var chance := _hero.stats.get_stat("join_chance")
	if _is_own(creature):
		chance *= float(_rules["own_town_factor"])
	return chance


# Each enemy that comes within reach rolls once to join.
func _process(_delta: float) -> void:
	if _hero == null or _rules.is_empty() or _hero.stats.get_stat("join_chance") <= 0.0:
		return
	var reach := float(_rules["reach"])
	var widest := reach + _air_room() + _hero.body_middle() + SPOT_ROOM + SpatialGrid.max_radius()
	for creature in SpatialGrid.in_radius(_hero.position, widest):
		if _rolled.has(creature.serial) or not in_reach(creature, reach):
			continue
		# One that can't join yet keeps its roll for when it can.
		if not may_join(creature, level_limit(creature)):
			continue
		_rolled[creature.serial] = true
		if _allies.guests().size() < int(_rules["max_at_once"]) and Rng.randf() < chance_for(creature):
			join(creature)
		else:
			_may_flee(creature)


# Ultimate Diplomacy: one that could have joined and didn't may run from the
# Hero instead (refuse_flee_chance), for flee_seconds.
func _may_flee(creature: Creature) -> void:
	var chance := _hero.stats.get_stat("refuse_flee_chance")
	if chance > 0.0 and Rng.randf() < chance:
		creature.flee(float(_rules.get("flee_seconds", 0.0)))
		fled += 1


## Whether a creature has come up to the Hero: its edge within reach pixels,
## body to body as its blows measure. A flyer in the air counts from where it
## hovers waiting for room to land, which is further off.
func in_reach(creature: Creature, reach: float) -> bool:
	var room := reach + creature.radius + (_air_room() if creature.airborne else 0.0)
	return creature.position.distance_squared_to(creature.contact_spot(_hero)) <= room * room


# How much further off a flyer in the air hovers than one on the ground stands.
func _air_room() -> float:
	var rules := CreatureBehavior.rules()
	return float(rules["fly_height"]) + float(rules["landing_distance"])


## The kind a creature fights as once it has joined: its upgrade with Ultimate
## Diplomacy (join_upgraded) where it has one, else itself.
func joins_as(creature_id: String) -> Dictionary:
	var entry: Dictionary = _entries[creature_id]
	if _hero.stats.get_stat("join_upgraded") <= 0.0:
		return entry
	var better := _allies.upgrade_of(entry)
	return entry if better.is_empty() else better


## The creature changes sides now. False if it can't.
func join(creature: Creature) -> bool:
	if not _entries.has(creature.creature_id) or not creature.is_alive():
		return false
	var at := creature.position
	dismiss.call(creature)
	var guest := _allies.add_guest(joins_as(creature.creature_id), at)
	_leaves[guest] = Calendar.day + maxi(int(_rules.get("days", 1)), 1)
	won_over += 1
	return true


## The nearest enemy that could join (debug). Without Diplomacy, up to level 4.
func nearest_candidate() -> Creature:
	var max_level := int(_hero.stats.get_stat("join_max_level"))
	if max_level <= 0:
		max_level = 4
	var best: Creature = null
	for creature in SpatialGrid.in_radius(_hero.position, PARLEY_RADIUS):
		if may_join(creature, max_level) and (best == null \
				or creature.position.distance_squared_to(_hero.position) < best.position.distance_squared_to(_hero.position)):
			best = creature
	return best


# Guests whose Days are up walk off.
func _on_day_started(day: int) -> void:
	if _allies == null:
		return
	# Those whose Days are up; one with no Day noted goes too.
	_allies.dismiss_guests(float(_rules.get("leave_seconds", 0.0)),
			func(ally: Ally) -> bool: return day >= int(_leaves.get(ally, day)))
	for ally: Ally in _leaves.keys():
		if not ally in _allies.guests():
			_leaves.erase(ally)
