extends Node
## The only way the game reads towns and creatures.

const TOWNS_PATH := "res://data/towns.json"
const CREATURES_PATH := "res://data/creatures_h3.json"
## The "town" of creatures that belong to none, and their alignment.
const NEUTRAL := "neutral"

var _towns: Array = []
var _creatures: Array = []


## Every Town in towns.json, as a copy the caller may change.
func towns() -> Array:
	_load()
	return _towns.duplicate()


## The Town's creatures. Empty for a Town not in towns.json.
func creatures(town_id: String) -> Array:
	_load()
	# _towns itself: towns() would copy the whole list just to look through it.
	if town_id != NEUTRAL and not _towns.any(func(town: Dictionary) -> bool: return town["id"] == town_id):
		return []
	return _creatures.filter(func(creature: Dictionary) -> bool: return creature["town"] == town_id)


## The spells a Town's Mage Guild never holds (towns.json banned_spells); empty
## for a Town that lists none or isn't there.
func banned_spells(town_id: String) -> Array:
	_load()
	for town: Dictionary in _towns:
		if town["id"] == town_id:
			var banned: Variant = town.get("banned_spells")
			return banned if banned is Array else []
	return []


## The highest spell level the Town's Mage Guild holds (towns.json); 0 for a Town
## that isn't there.
func guild_top_level(town_id: String) -> int:
	_load()
	for town: Dictionary in _towns:
		if town["id"] == town_id:
			return int(town["mage_guild_max_level"])
	return 0


## Every creature that may appear, of all Towns and of none.
func all_creatures() -> Array:
	var result := creatures(NEUTRAL)
	for town: Dictionary in towns():
		result.append_array(creatures(town["id"]))
	return result


## "good", "evil" or "neutral".
func alignment(creature: Dictionary) -> String:
	var value: Variant = _town_of(creature).get("alignment")
	return value if value != null else NEUTRAL


## Which creatures go together: those of Towns by alignment, and those of no Town
## only among themselves, apart from the neutral Towns.
func kinship(creature: Dictionary) -> String:
	return "no_town" if creature["town"] == NEUTRAL else alignment(creature)


## The terrain its Town stands on, or "" for a creature of no Town.
func native_terrain(creature: Dictionary) -> String:
	var value: Variant = _town_of(creature).get("native_terrain")
	return value if value != null else ""


## Read the files again, so edits apply to the next run.
func reload() -> void:
	_towns = []
	_creatures = []


# Reads the supplied towns and creatures files the first time they are needed.
func _load() -> void:
	if _towns.is_empty():
		var towns_data: Variant = JsonFile.load_field(TOWNS_PATH, "towns")
		_towns = towns_data if towns_data is Array else []
	if _creatures.is_empty():
		var creature_data: Variant = JsonFile.load_field(CREATURES_PATH, "creatures")
		_creatures = creature_data if creature_data is Array else []


# The Town entry a creature belongs to; {} for a neutral creature.
func _town_of(creature: Dictionary) -> Dictionary:
	_load()
	for town: Dictionary in _towns:
		if town["id"] == creature["town"]:
			return town
	return {}
