extends MapObjectBehavior
## The Obelisk: the first touch counts it and uncovers part of the puzzle
## picture of the land around the buried Grail. The place
## stays standing, drawn as used, and a later touch does nothing.
##
## A run has the entry's count of Obelisks, whatever Grail buildings are built
## (always 8); none while Settings.grail_hunt is off. A Town that has its Grail building hunts for buried
## artifacts instead, the Artifact hunt; one holding a Grail not yet built has
## no hunt at all.

## Every Town's Grail building has this id in data/buildings.json.
const GRAIL_BUILDING := TownRules.GRAIL
## hunt_kind's answers.
const GRAIL_HUNT := "grail"
const ARTIFACT_HUNT := "artifacts"
const NO_HUNT := ""
## The Artifact hunt as the player reads of it, on New Game and in the Town.
const ARTIFACT_HUNT_NAME := "The Artifact hunt"
const ARTIFACT_HUNT_TEXT := "Obelisks lead to buried artifacts in place of the Grail"


static func problems(effect: Dictionary) -> PackedStringArray:
	var result := PackedStringArray()
	for field: String in ["text", "caption"]:
		if not effect.has(field):
			result.append("needs '%s'" % field)
	return result


# Obelisks only in runs that hunt something.
func can_appear(_entry: Dictionary) -> bool:
	return manager.hero != null and has_hunt(manager.hero.town)


## Opens the puzzle window (show "puzzle"), the pieces this visit uncovers
## fading away. The message fields serve a window without the puzzle.
func visit(site: MapSite) -> Dictionary:
	site.use_up()
	var effect: Dictionary = site.entry["effect"]
	var counts := visited(manager.sites)
	var request := message(site, effect["text"], "", effect["caption"] % [counts.x, counts.y])
	request["show"] = "puzzle"
	request["visited"] = counts.x
	request["total"] = counts.y
	return request


## Obelisks visited and laid, among sites.
static func visited(sites: Array[MapSite]) -> Vector2i:
	var obelisks := sites.filter(func(site: MapSite) -> bool:
		return site.entry["effect"]["type"] == "reveal_puzzle")
	return Vector2i(obelisks.filter(func(site: MapSite) -> bool: return site.used).size(), obelisks.size())


## Whether runs of that Town's Heroes have a hunt (hunt_kind).
static func has_hunt(town_id: String) -> bool:
	return hunt_kind(town_id) != NO_HUNT


## What runs of that Town's Heroes hunt for: the Grail (GRAIL_HUNT) until the
## Town has its Grail building, then buried artifacts (ARTIFACT_HUNT). While it
## holds a Grail it hasn't built, or while Settings.grail_hunt is off, nothing (NO_HUNT).
static func hunt_kind(town_id: String) -> String:
	if not Settings.grail_hunt:
		return NO_HUNT
	if TownRules.is_built(town_id, GRAIL_BUILDING):
		return ARTIFACT_HUNT
	return NO_HUNT if SaveData.holds_grail(town_id) else GRAIL_HUNT

