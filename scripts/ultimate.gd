class_name Ultimate
## Ultimate, the endgame (docs/ULTIMATE-PLAN.md, data/ultimate.json): its parts
## unlock one by one as more Towns get their Grail building. The count is over
## the whole save. No autoloads but SaveData.

const PATH := "res://data/ultimate.json"
## What every save says once, after Ultimate took its Grail buildings away.
const CRUMBLED := "Your Grail buildings have crumbled"
## How many levels a skill or spell has without Ultimate: Basic, Advanced, Expert.
const BASE_LEVELS := 3

## An unlock that replaces another's scroll has just come, and no Grail
## building's window has shown it yet: the next one burns the old scroll. Not
## saved: after a restart the new scroll simply lies there.
static var burn_due := false


## How many different Towns have their Grail building built.
static func grail_buildings() -> int:
	var count := 0
	for town_id: String in TownRules.town_ids():
		if TownRules.is_built(town_id, TownRules.GRAIL):
			count += 1
	return count


## The unlocks in the game (status enabled), in the file's order.
static func unlocks() -> Array[Dictionary]:
	var entries: Variant = JsonFile.cached_field(PATH, "unlocks")
	var result: Array[Dictionary] = []
	if entries is Array:
		for entry: Dictionary in entries:
			if entry.get("status") == "enabled":
				result.append(entry)
	return result


## Those open with this many Grail buildings; by default, as many as stand.
static func unlocked(grails := -1) -> Array[Dictionary]:
	var count := grail_buildings() if grails < 0 else grails
	return unlocks().filter(func(entry: Dictionary) -> bool: return int(entry["grails"]) <= count)


## The scrolls round a Grail building's window: one for each unlock that is open,
## in their order, but one that replaces another's lies in its place.
static func scrolls() -> Array[Dictionary]:
	var open := unlocked()
	var result: Array[Dictionary] = []
	for entry in open:
		if entry.has("replaces") and open.any(func(other: Dictionary) -> bool: return other["id"] == entry["replaces"]):
			continue
		var by := open.filter(func(other: Dictionary) -> bool: return other.get("replaces", "") == entry["id"])
		result.append(entry if by.is_empty() else by[0])
	return result


## Notes that the Grail building just built made the count `grails`: when that
## unlocks what replaces another's scroll, the old one is to burn.
static func note_built(grails: int) -> void:
	burn_due = opened_by(grails).any(func(entry: Dictionary) -> bool: return entry.has("replaces"))


## Whether the unlock with this id is open with the Grail buildings standing now.
static func is_unlocked(unlock_id: String) -> bool:
	return unlocked().any(func(entry: Dictionary) -> bool: return entry["id"] == unlock_id)


## The highest level a skill or spell may reach now: its own (max_level), held at
## Expert until the unlock with that id is open.
static func top_level(max_level: int, unlock_id: String) -> int:
	return max_level if max_level <= BASE_LEVELS or is_unlocked(unlock_id) else BASE_LEVELS


## Those that the Grail building just built opened: it made the count `grails`.
static func opened_by(grails: int) -> Array[Dictionary]:
	return unlocks().filter(func(entry: Dictionary) -> bool: return int(entry["grails"]) == grails)


## The scrolls' look: scale, bob_height, bob_seconds, spots, burn.
static func scroll_look() -> Dictionary:
	var look: Variant = JsonFile.load_field(PATH, "scroll_look")
	return look if look is Dictionary else {}
