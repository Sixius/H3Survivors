class_name SiegeRules
## data/siege.json for one town. The file is the default town's castle; each
## entry under "towns" is another town's, laid over it. No autoloads, so the map
## and tools can use it before the game has started.

const PATH := "res://data/siege.json"

## The town whose castle the next map lays (the siege_town command); empty for
## the one siege.json names.
static var town_choice := ""
## The town whose castle this run's map lays, set as the run starts (pick_town);
## town_choice wins over it.
static var run_town := ""


## siege.json for town (town_choice, else the file's "town"): the town's entry
## under "towns" laid over the rest, its dictionaries merged key by key and
## everything else replaced. Empty when the file is missing or the town unknown.
static func read(town := "") -> Dictionary:
	var rules := JsonFile.load_dict(PATH)
	if rules.is_empty():
		return rules
	if town.is_empty():
		town = town_choice if not town_choice.is_empty() else run_town if not run_town.is_empty() \
				else String(rules["town"])
	var towns: Dictionary = rules.get("towns", {})
	rules.erase("towns")
	if town == rules["town"]:
		return rules
	if not towns.has(town):
		push_warning("siege.json has no castle for %s" % town)
		return {}
	_lay_over(rules, towns[town])
	rules["town"] = town
	return rules


## The classes to look in for the artifact taking the castle in week gives
## (reward.artifact_by_week): the Week's own first, then the ones below it,
## nearest first, then the ones above.
static func reward_classes(rules: Dictionary, week: int) -> Array[String]:
	var ladder: Array[String] = []
	var own := 0
	for step: Dictionary in rules.get("reward", {}).get("artifact_by_week", []):
		if not String(step["class"]) in ladder:
			ladder.append(String(step["class"]))
		if week >= int(step["from"]):
			own = ladder.find(String(step["class"]))
	var result: Array[String] = []
	if ladder.is_empty():
		return result
	for i in range(own, -1, -1):
		result.append(ladder[i])
	for i in range(own + 1, ladder.size()):
		result.append(ladder[i])
	return result


## The Gold taking a castle gives whose garrison was worth that much AI value
## (reward.gold, reward.full_gold_at), before the difficulty's part.
static func gold_for(rules: Dictionary, garrison_value: float) -> int:
	var reward: Dictionary = rules.get("reward", {})
	if not reward.has("gold"):
		return 0
	var least := float(reward["gold"][0])
	var most := float(reward["gold"][1])
	return roundi(clampf(most * garrison_value / float(reward["full_gold_at"]), least, most))


## What taking the castle drops on a difficulty: {artifacts, weeks_ahead}
## (reward.by_difficulty); one artifact by the real Week where it isn't listed.
static func reward_on(rules: Dictionary, difficulty: String) -> Dictionary:
	var entry: Variant = rules.get("reward", {}).get("by_difficulty", {}).get(difficulty)
	if entry is not Dictionary:
		return {"artifacts": 1, "weeks_ahead": 0}
	return {"artifacts": maxi(int(entry["artifacts"]), 1), "weeks_ahead": maxi(int(entry["weeks_ahead"]), 0)}


## The towns siege.json has a castle for, the default one first.
static func towns() -> Array[String]:
	var rules := JsonFile.load_dict(PATH)
	var names: Array[String] = []
	if rules.is_empty():
		return names
	names.append(String(rules["town"]))
	for town: String in rules.get("towns", {}):
		names.append(town)
	return names


## The town whose castle a run lays: one of the locked Towns that have a castle
## and are marked siegable in town_unlocks.json, rolled from the run's seed, as
## taking it unlocks it. With none locked, any of those; with none, "" (the
## file's own castle). Never last, the previous run's, while another would do,
## so two runs in a row don't lay the same castle.
## Never own, the Hero's own Town, while another castle would do.
## unlocked: the ids of the Towns unlocked (SaveData.towns_unlocked()).
static func pick_town(run_seed: int, unlocked: Array, last := "", own := "") -> String:
	return pick_from(castles(), run_seed, unlocked, last, own)


## The Towns a run can lay the castle of: siege.json has one and
## town_unlocks.json marks them siegable. Read afresh.
static func castles() -> Array[String]:
	var flagged := TownUnlocks.siegable()
	return towns().filter(func(town: String) -> bool: return town in flagged)


## pick_town() from castles() already read.
static func pick_from(from: Array[String], run_seed: int, unlocked: Array, last := "", own := "") -> String:
	var all := from.duplicate()
	if all.is_empty():
		return ""
	if all.size() > 1:
		all.erase(own)
	var locked := all.filter(func(town: String) -> bool: return not town in unlocked)
	var pool: Array = locked if not locked.is_empty() else all
	if pool.size() > 1 and last in pool:
		pool.erase(last)
	elif pool.size() == 1 and pool[0] == last and all.size() > 1:
		# The only locked Town was last run's: another castle this time.
		pool = all.filter(func(town: String) -> bool: return town != last)
	return pool[posmod(hash([run_seed, "siege_town"]), pool.size())]


## How far the siege's difficulty has grown with the Towns unlocked: 0 with one
## Town (or none), 1 once every Town that can be unlocked is, never beyond.
static func unlock_share(unlocked: Array) -> float:
	var all := TownUnlocks.unlockable()
	for town in TownUnlocks.siegable():
		if not town in all:
			all.append(town)
	var have := all.filter(func(town: String) -> bool: return town in unlocked).size()
	if all.size() <= 1:
		return 0.0
	return clampf(float(have - 1) / float(all.size() - 1), 0.0, 1.0)


# Lays one dictionary over another: dictionaries merge key by key, the rest replace.
static func _lay_over(base: Dictionary, over: Dictionary) -> void:
	for key: String in over:
		if base.get(key) is Dictionary and over[key] is Dictionary:
			_lay_over(base[key], over[key])
		else:
			base[key] = over[key]
