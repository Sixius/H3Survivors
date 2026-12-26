class_name RunLevelUps
extends Node
## The Hero's level-ups: those waiting their turn, the window that offers the
## choices, and its rerolls and banishes. A child of the Run, which says when a
## window may open (these take turns with its chests and places) and keeps the
## charges (Run.rerolls_left, banishes_left, banished).

const LEVEL_SOURCE := "level_up"
const LEVEL_UP := preload("res://ui/level_up_screen.tscn")

var run: Run
## Levels reached but not yet chosen for, oldest first.
var _pending_levels: Array[int] = []
var _level_screen: Control
var _offers: Array = []
## The level now being chosen for, the ids turned down at it by a reroll or
## banish, and the redraws so far in the run (each rolls its own way).
var _level_shown := 0
var _rejected: Array[String] = []
var _redraws := 0


## The run whose level-ups these are.
func _init(for_run: Run) -> void:
	run = for_run


## A level is reached: it waits its turn. Several at once wait in order.
func queue(level: int) -> void:
	_pending_levels.append(level)
	# Deferred: the signal arrives in the middle of collecting.
	show_next.call_deferred()


## Whether the level-up window holds the run now.
func is_open() -> bool:
	return _level_screen != null


## Whether the node is the level-up window, now open.
func is_window(node: Node) -> bool:
	return node == _level_screen


## The level-up window now open, or null.
func window() -> Control:
	return _level_screen


## Shows the next waiting level-up, unless a window is open, nothing waits or the
## winning moment plays. The primary skill rises at once (and on high Impossible+
## tiers another falls); the window offers the rest.
func show_next() -> void:
	var hero := run.hero
	if run._is_window_open() or run.is_winning() or _pending_levels.is_empty() or hero == null or not hero.is_alive():
		return
	GameClock.pause(LEVEL_SOURCE)
	var level: int = _pending_levels.pop_front()
	var primary := LevelUpPool.gain_primary(hero, level)
	var lost := LevelUpPool.lose_primary(hero, level, primary)
	_offers = LevelUpPool.offers(hero, level, run.banished)
	run.log.offered(_offers)
	_level_shown = level
	_rejected = []
	# Everything learned: only the primary skill rises, with no window. With one
	# choice only and its window skipped for this run, that choice is taken.
	var taken: Dictionary = _offers[0] if _offers.size() == 1 and run.skip_single_level_ups else {}
	if _offers.is_empty() or not taken.is_empty():
		GameClock.resume(LEVEL_SOURCE)
		var gained: String = InfoCards.PRIMARY[primary][0] + " +1" if InfoCards.PRIMARY.has(primary) else ""
		if InfoCards.PRIMARY.has(lost):
			gained += (", " if not gained.is_empty() else "") + InfoCards.PRIMARY[lost][0] + " -1"
		if not taken.is_empty():
			LevelUpPool.apply(taken, hero, run.experience)
			Events.upgrade_chosen.emit(taken["kind"], taken["id"])
			var to := int(taken.get("to", 0))
			var learned: String = String(taken["name"])
			if to > 0 and not taken.get("name_only", false):
				learned = "%s %s" % [LevelUpPool.LEVEL_NAMES[to - 1], learned]
			gained += (", " if not gained.is_empty() else "") + learned
		_offers = []
		run.announce("Level %d" % level + (": " + gained if not gained.is_empty() else ""))
		if _pending_levels.is_empty():
			run._show_chest()
			run.places.show_next()
		else:
			show_next.call_deferred()
		return
	_level_screen = LEVEL_UP.instantiate()
	_level_screen.setup(hero, level, primary, _offers, lost)
	_level_screen.set_charges(_level_charges())
	_level_screen.chosen.connect(_on_choice)
	_level_screen.reroll_requested.connect(reroll)
	_level_screen.banish_requested.connect(banish)
	run._ui.add_child(_level_screen)


## The choices of the level-up now waiting, or [] when none is.
func offers() -> Array:
	return _offers if _level_screen != null else []


## Answers it with one of offers(), as the level-up window does.
func choose(offer: Dictionary) -> void:
	if _level_screen != null and offer in _offers:
		_on_choice(offer)


## Draws the waiting level-up's skill cards again for one of the run's
## rerolls_left: all of them, or with the Careful Reroll research only the one
## at index (all of them when every one is a Basic skill). False when there is
## no reroll left or no other skill to draw.
func reroll(index := -1) -> bool:
	if _level_screen == null or run.rerolls_left <= 0:
		return false
	var which := _skill_cards()
	if MageGuild.has(run.hero.town, "single_reroll") and not LevelUpPool.all_basic(_offers):
		which = which.filter(func(i: int) -> bool: return i == index)
	if which.is_empty() or not LevelUpPool.has_others(run.hero, _offers, run.banished):
		return false
	run.rerolls_left -= 1
	_redraw(which, "reroll")
	return true


## Banishes the skill of the card at index for one of the run's banishes_left:
## it isn't offered again in this run, and another takes its place. False when
## there is no banish left or the card is no skill.
func banish(index: int) -> bool:
	if _level_screen == null or run.banishes_left <= 0 or not index in _skill_cards():
		return false
	run.banishes_left -= 1
	run.banished.append(_offers[index]["id"])
	_redraw([index], "banish")
	return true


## The run ends: no level waits any more.
func forget_waiting() -> void:
	_pending_levels.clear()


## The run ends: the window open goes, with its pause left to the run's end.
func end_run() -> void:
	if _level_screen != null:
		run._ui.remove_child(_level_screen)
		_level_screen.queue_free()
		_level_screen = null


# Indexes of the waiting level-up's skill cards.
func _skill_cards() -> Array:
	return range(_offers.size()).filter(func(i: int) -> bool: return _offers[i]["kind"] == "skill")


# effect: what the level-up window shows over the cards drawn again.
func _redraw(which: Array, effect: String) -> void:
	for i: int in which:
		_rejected.append(_offers[i]["id"])
	_redraws += 1
	_offers = LevelUpPool.redraw(run.hero, _level_shown, _offers, which, _redraws, run.banished, _rejected)
	if _offers.is_empty():
		# The last card was banished with nothing to take its place.
		run.log.none_taken()
		_close()
	else:
		run.log.offered(_offers)
		_level_screen.set_charges(_level_charges())
		_level_screen.show_offers(_offers, effect, which)


# What the level-up window's Reroll and Banish buttons show.
func _level_charges() -> Dictionary:
	var town := run.hero.town
	return {"rerolls": run.rerolls_left, "banishes": run.banishes_left,
			"can_reroll": MageGuild.has(town, "rerolls"), "can_banish": MageGuild.has(town, "banishes"),
			"single": MageGuild.has(town, "single_reroll"),
			"others": LevelUpPool.has_others(run.hero, _offers, run.banished)}


# The player took a card: it is applied and the window closes.
func _on_choice(offer: Dictionary) -> void:
	LevelUpPool.apply(offer, run.hero, run.experience)
	Events.upgrade_chosen.emit(offer["kind"], offer["id"])
	_close()


# Closes the level-up window, then shows the next level-up, or what waited.
func _close() -> void:
	_level_screen.queue_free()
	run._ui.remove_child(_level_screen)
	_level_screen = null
	_offers = []
	if _pending_levels.is_empty():
		GameClock.resume(LEVEL_SOURCE)
		run._show_chest()
		run.places.show_next()
	else:
		show_next()
		# None is shown once the run is won: the winning moment must go on.
		if _level_screen == null:
			GameClock.resume(LEVEL_SOURCE)
