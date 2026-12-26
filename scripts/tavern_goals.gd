class_name TavernGoals
extends RefCounted
## The Tavern's victory goals (data/tavern.json): what is offered for the next
## run, what was chosen and how, and the words for them; and how many Months
## runs last. What is offered and chosen is kept in SaveData; VictoryGoal
## follows the chosen one in a run.

## find_grail's name and words in a run that hunts buried artifacts (for_hunt).
const HUNT_NAME := "Find the Artifacts"
const HUNT_TEXT := "Dig up the buried artifacts"
const PATH := "res://data/tavern.json"
const BALANCE_PATH := "res://data/balance.json"
## The chosen goal replaces surviving: Victory as it is met (scored by the Days
## played, and no way to open Impossible+), Defeat at the last Day.
const INSTEAD := "instead"
## Surviving still wins; the goal met as well brings its reward.
const ALSO := "also"
## Said of INSTEAD on Impossible; Impossible+ isn't named, as it is hidden until opened.
const NO_IMPOSSIBLE_WIN := "It doesn't count as a win on Impossible."
const MODES: Array[String] = [INSTEAD, ALSO]
## The building that offers them, in every Town; its own text is HoMM3's hiring.
const BUILDING := "tavern"
const DESCRIPTION := "Pick a {Victory goal} for your next run and how many {Months} runs last. Visit it from {New Game}."


## tavern.json's rules in one place: offers (how many), goals, modes and
## reroll_cost; {} when the file has no goals.
static func rules() -> Dictionary:
	var data: Variant = JsonFile.cached_field(PATH, "goals")
	if not data is Array:
		return {}
	return {"offers": int(JsonFile.cached_field(PATH, "offers")), "goals": data,
			"modes": JsonFile.cached_field(PATH, "modes"),
			"reroll_cost": JsonFile.cached_field(PATH, "reroll_cost")}


## The game lengths the Tavern offers, in Months.
static func month_choices() -> Array:
	var data: Variant = JsonFile.cached_field(PATH, "months")
	return data.map(func(n: Variant) -> int: return int(n)) if data is Array else []


## How many Months runs last: the one chosen at the Tavern, or else balance.json's victory_days.
static func months() -> int:
	var chosen := SaveData.tavern_months()
	if chosen in month_choices():
		return chosen
	return ceili(usual_days() / float(days_per_month()))


## The last Day a run must be survived to (Victory on the next): the Months chosen
## at the Tavern, or else balance.json's victory_days.
static func victory_days() -> int:
	var chosen := SaveData.tavern_months()
	return chosen * days_per_month() if chosen in month_choices() else usual_days()


## About how many minutes of play that many Days take, to the whole minute;
## windows that stop the game aren't counted.
static func minutes(days: int) -> int:
	return maxi(roundi(days * Calendar.day_seconds() / 60.0), 1)


## How long the next run takes: "About 15 minutes", or "Up to about 15 minutes"
## for a goal that wins in place of surviving, as it may be met sooner.
static func length_text(goal: Dictionary) -> String:
	var sooner: bool = goal.get("mode", "") == INSTEAD
	return (UIText.t("Up to about %d minutes") if sooner else UIText.t("About %d minutes")) % minutes(victory_days())


## 28: HoMM3's 7 Days a Week, 4 Weeks a Month.
static func days_per_month() -> int:
	return Calendar.DAYS_PER_WEEK * Calendar.WEEKS_PER_MONTH


## How long a run lasts when no length is chosen (balance.json victory_days).
static func usual_days() -> int:
	var days: Variant = JsonFile.cached_field(BALANCE_PATH, "victory_days")
	return int(days) if days != null else 84


## Picks one of month_choices for every run from now on. False when it isn't one.
static func choose_months(count: int) -> bool:
	if not count in month_choices():
		return false
	SaveData.set_tavern_months(count)
	return true


## Every goal in tavern.json, asking for what the chosen difficulty does.
static func all() -> Array:
	return rules().get("goals", []).map(_for_difficulty)


## Whether the chosen difficulty's maps can hold what the goal asks (its
## difficulties); none has Obelisks or a Grail while the Grail hunt is off, and
## none a Prison for a Town with no Hero left to free. town_id: the Town the
## next run's Hero is of, "" where it isn't known (no Prison is ruled out then).
static func is_offered(goal: Dictionary, town_id := "") -> bool:
	if goal.get("kind", "") == "free_prison" and not town_id.is_empty() and HeroData.locked_of_town(town_id).is_empty():
		return false
	if not Settings.grail_hunt and goal.get("kind", "") in ["find_grail", "solve_puzzle"]:
		return false
	return Settings.difficulty in goal.get("difficulties", [Settings.difficulty])


# A goal with its count for the chosen difficulty (counts) in place of its own.
static func _for_difficulty(goal: Dictionary) -> Dictionary:
	if not goal.has("counts"):
		return goal
	var fitted := goal.duplicate()
	fitted["count"] = int(goal["counts"].get(Settings.difficulty, goal["count"]))
	return fitted


## {} when there is no such goal.
static func find(goal_id: String) -> Dictionary:
	for goal: Dictionary in all():
		if goal["id"] == goal_id:
			return goal
	return {}


## What a goal asks, as the Tavern and New Game say it: "Defeat 2500 creatures".
## A goal as worded for a run that hunts buried artifacts instead of the Grail
## (a Town with its Grail building): find_grail is met by digging them up.
## Other goals, and every goal with artifacts false, come back as they are.
static func for_hunt(goal: Dictionary, artifacts: bool) -> Dictionary:
	if not artifacts or goal.get("kind", "") != "find_grail":
		return goal
	var worded := goal.duplicate()
	worded["name"] = UIText.t(HUNT_NAME)
	worded["text"] = UIText.t(HUNT_TEXT)
	return worded


## The goal's words with its count filled in ("Defeat 2500 creatures").
static func text(goal: Dictionary) -> String:
	var line: String = goal.get("text", "")
	if int(goal.get("count", 1)) == 1:
		line = goal.get("text_one", line)
	return line % int(goal["count"]) if "%d" in line else line


## The name the Tavern shows for a mode (instead or also).
static func mode_name(mode: String) -> String:
	return rules().get("modes", {}).get(mode, {}).get("name", "")


## The words that explain a mode.
static func mode_text(mode: String) -> String:
	var words: String = rules().get("modes", {}).get(mode, {}).get("text", "")
	if mode == INSTEAD and Settings.difficulty == "impossible":
		return "%s %s" % [words, UIText.t(NO_IMPOSSIBLE_WIN)]
	return words


## "x1.5 Gold and score".
static func reward_text(goal: Dictionary) -> String:
	return UIText.t("x%s Gold and score") % String.num(float(goal.get("reward_mult", 1.0)), 2)


## What drawing new offers costs, by resource.
static func reroll_cost() -> Dictionary:
	var cost: Variant = rules().get("reroll_cost")
	return cost if cost is Dictionary else {}


## Whether the resources owned pay for a reroll.
static func can_afford_reroll() -> bool:
	var owned := SaveData.resources()
	var cost := reroll_cost()
	return cost.keys().all(func(resource: String) -> bool:
		return int(owned.get(resource, 0)) >= int(cost[resource]))


## Goal ids on offer now; drawn and saved on first asking. One gone from
## tavern.json or not offered (is_offered) makes way for another.
static func offers(town_id := "") -> Array:
	var before := SaveData.tavern_offers()
	var saved := before.filter(func(id: String) -> bool:
		var goal := find(id)
		return not goal.is_empty() and is_offered(goal, town_id))
	if saved.is_empty() or saved.size() < before.size():
		var others := draw(before + [SaveData.tavern_goal().get("goal", "")], town_id)
		saved.append_array(others.slice(0, int(rules().get("offers", 3)) - saved.size()))
		SaveData.set_tavern_offers(saved)
	return saved


## A new set of goal ids, none of those left out where enough others exist.
static func draw(leave_out: Array, town_id := "") -> Array:
	var count := int(rules().get("offers", 3))
	var pool := all().filter(is_offered.bind(town_id)).map(func(goal: Dictionary) -> String: return goal["id"])
	var fresh := pool.filter(func(id: String) -> bool: return not id in leave_out)
	var result := []
	while result.size() < count and not pool.is_empty():
		var from := fresh if not fresh.is_empty() else pool
		var id: String = from[Rng.randi_range(0, from.size() - 1)]
		result.append(id)
		fresh.erase(id)
		pool.erase(id)
	return result


## Pays and draws new offers. False when it can't be paid.
static func reroll(town_id := "") -> bool:
	if not can_afford_reroll():
		return false
	var cost := reroll_cost()
	for resource: String in cost:
		SaveData.add_resource(resource, -int(cost[resource]))
	SaveData.set_tavern_offers(draw(offers(town_id) + [SaveData.tavern_goal().get("goal", "")], town_id))
	return true


## Picks an offered goal for the next run. False when it isn't on offer.
static func choose(goal_id: String, mode: String, town_id := "") -> bool:
	if not goal_id in offers(town_id) or not mode in MODES:
		return false
	SaveData.set_tavern_goal(goal_id, mode)
	return true


## The goal the next run plays, with "mode"; {} when none is chosen, or the chosen
## difficulty or the Town can't have it (is_offered).
static func chosen(town_id := "") -> Dictionary:
	var saved := SaveData.tavern_goal()
	var goal := find(saved.get("goal", ""))
	if goal.is_empty() or not is_offered(goal, town_id):
		return {}
	goal = goal.duplicate()
	goal["mode"] = saved.get("mode", INSTEAD) if saved.get("mode", "") in MODES else INSTEAD
	return goal


## After a run: the chosen goal is used up, and new offers leave out the old
## ones and the one just played. One the run's difficulty couldn't have, or that
## was dropped as its map had nothing to meet it with, wasn't played: it stays
## chosen, and the offers with it.
static func finish_run(dropped := false) -> void:
	if (dropped or chosen().is_empty()) and not find(SaveData.tavern_goal().get("goal", "")).is_empty():
		return
	var played: String = SaveData.tavern_goal().get("goal", "")
	SaveData.set_tavern_offers(draw(SaveData.tavern_offers() + [played]))
	SaveData.set_tavern_goal("", INSTEAD)


## New Game's Victory Condition line; artifact_hunt as for_hunt's, town_id as is_offered's.
static func condition_text(survive: String, artifact_hunt := false, town_id := "") -> String:
	var goal := for_hunt(chosen(town_id), artifact_hunt)
	if goal.is_empty():
		return survive
	if goal["mode"] == INSTEAD:
		return text(goal)
	return "%s, and: %s" % [survive, goal["name"]]
