class_name SaveMigrations
extends RefCounted
## Carries a save of an older version over to SaveData.VERSION, one step for each
## version (the versions are told in the head of scripts/autoload/save_data.gd).
## A step changes the save it is given, as read from its file, and trusts nothing
## in it: the save's shape is only checked afterwards (SaveData._read_save).
## A new version adds a step here, and its fields to ADDED in
## test/unit/test_save_migration.gd.


## A copy of the save, step by step up to SaveData.VERSION. One of a version
## without a step comes back as it is.
static func migrate(data: Dictionary) -> Dictionary:
	var steps: Dictionary[int, Callable] = {
		4: _add_artifacts,
		5: _add_towns_unlocked,
		6: _add_tavern,
		7: _give_artifacts_to_a_town,
		8: _add_tavern_months,
		9: _add_difficulties_won,
		10: _add_recent_runs,
		11: _add_research,
		12: _add_notices,
		13: _crumble_grails,
		14: _add_last_town,
		15: _add_prestige,
		16: _add_artifacts_seen,
		17: _add_secondary_heroes,
		18: _open_difficulties,
		19: _add_war_machine_options,
		20: _add_ultimate_seen,
		21: _add_plus_won,
		22: _keep_high_scores,
		23: _count_goal_wins,
	}
	var result := data.duplicate(true)
	while steps.has(int(result["version"])):
		var version := int(result["version"])
		steps[version].call(result)
		# A float, as every number read from JSON is.
		result["version"] = float(version + 1)
	return result


## The Tavern as a new save has it: nothing offered, no goal, the usual length.
static func empty_tavern() -> Dictionary:
	return {"offers": [], "goal": "", "mode": "instead", "months": 0}


## ARTIFACT_PRESETS empty presets.
static func empty_presets() -> Array:
	var result := []
	for i in SaveData.ARTIFACT_PRESETS:
		result.append([])
	return result


# A version 4 save has no artifacts: it starts with none, and empty presets.
static func _add_artifacts(result: Dictionary) -> void:
	result["artifacts"] = {}
	result["artifact_presets"] = empty_presets()
	result["artifact_preset"] = 0.0


# A version 5 save has no Towns unlocked: one that has played keeps the Towns and
# Heroes it could start with, and one that never has chooses them on New Game.
static func _add_towns_unlocked(result: Dictionary) -> void:
	var played: bool = result.get("high_scores") is Array and not result["high_scores"].is_empty()
	# Only the Towns of the Heroes it could pick: Tower came later.
	var first_towns := HeroData.first_free().map(func(id: String) -> String: return HeroData.find(id)["town"])
	result["towns_unlocked"] = HeroData.starting_towns().filter(
			func(id: String) -> bool: return id in first_towns) if played else []
	if played and result.get("heroes_freed") is Array:
		for id: String in HeroData.first_free():
			if not id in result["heroes_freed"]:
				result["heroes_freed"].append(id)


# A version 6 save has no war machines bought and no Tavern: nothing chosen,
# offers drawn when it is first opened.
static func _add_tavern(result: Dictionary) -> void:
	result["war_machines"] = []
	result["tavern"] = empty_tavern()


# A version 7 save has one artifact collection for every Town: it goes to the
# starting Town.
static func _give_artifacts_to_a_town(result: Dictionary) -> void:
	var home := _starting_town(result)
	var artifacts: Variant = result.get("artifacts")
	var presets: Variant = result.get("artifact_presets")
	var preset: Variant = result.get("artifact_preset")
	result["artifacts"] = {}
	result["artifact_presets"] = {}
	result["artifact_preset"] = {}
	if not home.is_empty():
		if artifacts is Dictionary and not artifacts.is_empty():
			result["artifacts"][home] = artifacts
		if presets is Array:
			result["artifact_presets"][home] = presets
		if preset is float:
			result["artifact_preset"][home] = preset


# A version 8 save has no game length chosen at the Tavern: the usual one.
static func _add_tavern_months(result: Dictionary) -> void:
	if result.get("tavern") is Dictionary:
		result["tavern"]["months"] = 0.0


# A version 9 save has won on no difficulty, so Impossible+ starts locked.
static func _add_difficulties_won(result: Dictionary) -> void:
	result["difficulties_won"] = []


# A version 10 save has no recent runs kept.
static func _add_recent_runs(result: Dictionary) -> void:
	result["recent_runs"] = []


# A version 11 save has no Mage Guild research.
static func _add_research(result: Dictionary) -> void:
	result["research"] = {}
	result["favored_skills"] = {}


# A version 12 save has no last siege Town and has seen no notices, except
# Impossible+'s when it is unlocked already; for a while two kinds of save were
# written as version 12, so what one of them holds already is kept.
static func _add_notices(result: Dictionary) -> void:
	if not result.has("research"):
		result["research"] = {}
	if not result.has("favored_skills"):
		result["favored_skills"] = {}
	if not result.has("last_siege_town"):
		result["last_siege_town"] = ""
	if not result.has("notices_seen"):
		var won: Variant = result.get("difficulties_won")
		result["notices_seen"] = ["impossible_plus"] if won is Array and "impossible" in won else []


# A version 13 save has never seen Ultimate: its Grail buildings are unbuilt (a
# Grail held and not yet built stays), and grails_crumbled says so until the
# player has been told.
static func _crumble_grails(result: Dictionary) -> void:
	var crumbled := false
	var towns: Variant = result.get("towns")
	if towns is Dictionary:
		for town_id: Variant in towns:
			if towns[town_id] is Array and TownRules.GRAIL in towns[town_id]:
				towns[town_id].erase(TownRules.GRAIL)
				crumbled = true
	result["grails_crumbled"] = crumbled


# A version 14 save doesn't know the Towns screen's last Town, nor the Town of the
# floating Grail scroll.
static func _add_last_town(result: Dictionary) -> void:
	result["last_town"] = ""
	result["grail_scroll_town"] = ""


# A version 15 save was written before the Ultimate Prestige: none taken.
static func _add_prestige(result: Dictionary) -> void:
	result["prestige"] = 0.0


# A version 16 save doesn't know which artifacts have been shown: what is in the
# collections already counts as seen.
static func _add_artifacts_seen(result: Dictionary) -> void:
	var seen := {}
	var held: Variant = result.get("artifacts")
	if held is Dictionary:
		for town_id: Variant in held:
			if held[town_id] is Dictionary:
				seen[town_id] = (held[town_id] as Dictionary).keys()
	result["artifacts_seen"] = seen


# A version 17 save was written before Ultimate Heroes: no Secondary Heroes chosen.
static func _add_secondary_heroes(result: Dictionary) -> void:
	result["secondary_heroes"] = {}
	result["secondary_hero_joins"] = false


# A version 18 save keeps every difficulty open: only new saves start with some
# locked.
static func _open_difficulties(result: Dictionary) -> void:
	result["difficulties_unlocked"] = Settings.difficulty_ids()


# A version 19 save has no war machine ticked to be bought each run or shown on
# New Game.
static func _add_war_machine_options(result: Dictionary) -> void:
	result["war_machine_options"] = {}


# A version 20 save has seen no spell or skill at its Ultimate level.
static func _add_ultimate_seen(result: Dictionary) -> void:
	result["ultimate_seen"] = {}


# A version 21 save doesn't know which Hero won on Impossible: Impossible+ opens
# from tier 0 again, as after a Victory on Impossible.
static func _add_plus_won(result: Dictionary) -> void:
	result["plus_won"] = {}


# A version 22 save has no review on its high scores, and they stay so: their rows
# open nothing.
static func _keep_high_scores(_result: Dictionary) -> void:
	pass


# A version 23 save didn't count a win on Impossible by a goal in place of
# surviving: those among the high scores and recent runs do now, from the game
# version records count from (SaveData.is_record). After an Ultimate Prestige
# only recent runs played since count, as their log tells; a high score doesn't.
static func _count_goal_wins(result: Dictionary) -> void:
	var won: Variant = result.get("difficulties_won")
	var tiers: Variant = result.get("plus_won")
	if not won is Array or not tiers is Dictionary:
		return
	var prestige: Variant = result.get("prestige")
	var taken := int(prestige) if prestige is float else 0
	for list: String in ["high_scores", "recent_runs"]:
		var runs: Variant = result.get(list)
		if not runs is Array:
			continue
		for run: Variant in runs:
			if not run is Dictionary or not run.get("victory") is bool or not run["victory"]:
				continue
			var log: Dictionary = run["log"] if run.get("log") is Dictionary else {}
			var ultimate: Dictionary = log["ultimate"] if log.get("ultimate") is Dictionary else {}
			var since: Variant = ultimate.get("prestige")
			if taken > 0 and not (since is float and int(since) >= taken):
				continue
			var tier := _impossible_tier(str(run.get("difficulty", "")))
			if tier < 0 or not run.get("hero") is String \
					or not SaveData.is_record(str(run.get("game_version", log.get("game_version", "")))):
				continue
			if not "impossible" in won:
				won.append("impossible")
			var best: Variant = tiers.get(run["hero"], -1.0)
			if best is float and tier > int(best):
				tiers[run["hero"]] = float(tier)


# The Impossible+ tier in a kept run's difficulty ("Impossible+14"), 0 for
# Impossible itself; -1 for any other.
static func _impossible_tier(difficulty: String) -> int:
	if difficulty == "Impossible":
		return 0
	var tier := difficulty.trim_prefix("Impossible+")
	return tier.to_int() if tier != difficulty and tier.is_valid_int() else -1


# The first Town unlocked, or else the first Hero's; empty if neither is known.
static func _starting_town(data: Dictionary) -> String:
	var unlocked: Variant = data.get("towns_unlocked")
	if unlocked is Array and not unlocked.is_empty() and unlocked[0] is String:
		return unlocked[0]
	var freed: Variant = data.get("heroes_freed")
	if freed is Array and not freed.is_empty() and freed[0] is String:
		return String(HeroData.find(freed[0]).get("town", ""))
	return ""
