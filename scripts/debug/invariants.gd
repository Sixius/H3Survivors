class_name Invariants
## What should always hold in a run, checked across the whole of it: the
## creature pool, SpatialGrid and the pauses. Each problem is one line; none
## means all is well. For the debug command check_invariants and the autoplay
## bot (once a Day). Reads the Run's own fields, as RunDebug does.


## Every problem found in the run now, one line each; empty when all is well.
static func check(run: Run) -> PackedStringArray:
	var problems: PackedStringArray = []
	problems.append_array(_creatures(run))
	problems.append_array(SpatialGrid.problems())
	problems.append_array(_pauses(run))
	return problems


# The pool's count against the creatures in the run, and the living ones
# against SpatialGrid: a creature not given back, or alive and not findable.
static func _creatures(run: Run) -> PackedStringArray:
	var problems: PackedStringArray = []
	var living := {}
	var out := 0
	for node in run._units.get_children():
		if node is Creature:
			out += 1
			# A bank's guard asleep at its post is out of SpatialGrid on purpose.
			var resting: bool = node.behavior is BankGuardBehavior and not node.behavior.awake
			if node.is_alive() and not resting:
				living[node] = true
	if out != run._creatures.in_use():
		problems.append("creature pool: %d in use, %d in the run" % [run._creatures.in_use(), out])
	var registered := {}
	for creature in SpatialGrid.all():
		registered[creature] = true
	for creature: Creature in living:
		if not registered.has(creature):
			problems.append("%s (%s) is alive but not in SpatialGrid" % [creature.creature_id, creature.name])
	return problems


# Each pause has a source; a window's source is held only while it is open.
static func _pauses(run: Run) -> PackedStringArray:
	var problems: PackedStringArray = []
	var sources := GameClock.pause_sources()
	if run.get_tree().paused and sources.is_empty():
		problems.append("the game is paused with no pause source")
	var windows := {Run.PAUSE_SOURCE: run._options, Run.HERO_SOURCE: run._hero_screen,
			Run.BOOK_SOURCE: run._spell_book, RunLevelUps.LEVEL_SOURCE: run.level_ups.window(), Run.END_SOURCE: run._end_screen}
	for source: String in windows:
		if source in sources and windows[source] == null:
			problems.append("pause '%s' is held with its window closed" % source)
	return problems
