class_name TownUnlocks
## data/town_unlocks.json: which Towns can be won, as the first game's Town
## (unlockable) and by taking their castle in a siege (siegable). Read afresh
## each time, so edits apply to the next New Game. No autoloads.

const PATH := "res://data/town_unlocks.json"


## Ids of the Towns marked unlockable, in the file's order.
static func unlockable() -> Array[String]:
	return _flagged("unlockable")


## Ids of the Towns marked siegable, in the file's order.
static func siegable() -> Array[String]:
	return _flagged("siegable")


# Ids of the Towns whose entry has this flag set to true.
static func _flagged(flag: String) -> Array[String]:
	var towns: Variant = JsonFile.load_field(PATH, "towns")
	var ids: Array[String] = []
	if towns is Dictionary:
		for id: String in towns:
			if towns[id].get(flag) == true:
				ids.append(id)
	return ids
