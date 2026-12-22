class_name VictoryGoal
extends RefCounted
## The Tavern's goal followed through a run (TavernGoals, data/tavern.json).
## The run feeds it creatures defeated and artifacts found, and calls check()
## with what the map shows; met is sent once, as the goal is met.

signal met

## The chosen goal with its "mode"; {} for a plain survival.
var goal: Dictionary = {}
## How far along: creatures, bosses, artifacts or places so far, the Hero's level, or 1
## when a one-off goal is done.
var progress := 0
var is_met := false
## Why the goal was dropped at the start ("" when it stands).
var dropped := ""

var _freed_at_start := 0


## goal: TavernGoals.chosen(). Dropped (a plain survival) when the map can't
## offer it: laid says how many of what it asks for the map holds.
func setup(chosen: Dictionary, laid: int) -> void:
	goal = chosen
	progress = 0
	is_met = false
	dropped = ""
	_freed_at_start = SaveData.heroes_freed().size()
	if goal.is_empty():
		return
	if laid < count():
		dropped = goal["name"]
		goal = {}


## Whether a goal is being followed (not none, and not dropped).
func is_active() -> bool:
	return not goal.is_empty()


## Victory only through the goal, and Defeat at the last Day without it.
func replaces_survival() -> bool:
	return is_active() and goal["mode"] == TavernGoals.INSTEAD


## How much progress meets the goal: 1 for a one-off goal.
func count() -> int:
	return int(goal.get("count", 1))


## boss: one of the Months' bosses (elite "boss"), not a bank's guard.
func on_creature_died(level: int, flags: Array, boss: bool) -> void:
	if not is_active() or is_met:
		return
	match goal["kind"]:
		"defeat_bosses":
			if boss:
				_advance(progress + 1)
		"defeat_creatures":
			if _counts(level, flags):
				_advance(progress + 1)


## Counts an artifact for a find_artifacts goal, if it is of a class the goal asks for.
func on_artifact_found(artifact_id: String) -> void:
	if not is_active() or is_met or goal["kind"] != "find_artifacts":
		return
	var classes: Array = goal.get("classes", [])
	if classes.is_empty() or ArtifactManager.find(artifact_id).get("class", "") in classes:
		_advance(progress + 1)


## state: {level, grail (carried), castle (taken), banks (guards beaten, those
## the goal counts), mines (flagged), obelisks (visited), treasures (Seers', dug up)}.
func check(state: Dictionary) -> void:
	if not is_active() or is_met:
		return
	match goal["kind"]:
		"hero_level":
			_advance(int(state.get("level", 0)))
		"find_grail":
			if state.get("grail", false):
				_advance(1)
		"take_castle":
			if state.get("castle", false):
				_advance(1)
		"clear_bank":
			_advance(int(state.get("banks", 0)))
		"flag_mines":
			_advance(int(state.get("mines", 0)))
		"solve_puzzle":
			_advance(int(state.get("obelisks", 0)))
		"dig_treasures":
			_advance(int(state.get("treasures", 0)))
		"free_prison":
			if SaveData.heroes_freed().size() > _freed_at_start:
				_advance(1)


## The reward on a Victory: the goal's multiplier when met, else 1.
func reward_mult(won: bool) -> float:
	return float(goal.get("reward_mult", 1.0)) if won and is_met else 1.0


## "Slayer: 640/2500" or "Slayer: met".
func progress_text() -> String:
	if not is_active():
		return "none" if dropped.is_empty() else UIText.t("%s (dropped: not on this map)") % dropped
	if is_met:
		return "%s: met" % goal["name"]
	if count() <= 1:
		return UIText.t("%s: not yet") % goal["name"]
	return "%s: %d/%d" % [goal["name"], mini(progress, count()), count()]


# Whether a creature defeated counts for defeat_creatures: high enough a level,
# and with the goal's flag (such as "undead") when it names one.
func _counts(level: int, flags: Array) -> bool:
	if level < int(goal.get("min_level", 0)):
		return false
	var flag: String = goal.get("flag", "")
	return flag.is_empty() or flag in flags


# Raises progress (never lowers it) and sends met once it reaches the goal.
func _advance(to: int) -> void:
	progress = maxi(progress, to)
	if progress >= count():
		is_met = true
		met.emit()
