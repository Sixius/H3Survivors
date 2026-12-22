class_name Hoofbeats
extends Node
## The Hero's hoofbeats while riding: HoMM3's loop for the terrain under them,
## its own one on a road. A child of the Run, which calls it each frame.

const PREFIX := "sfx/hoof/"
const ROAD := "_road"

var run: Run


## The run whose Hero is heard.
func _init(for_run: Run) -> void:
	run = for_run


## The sound of riding over that terrain, on a road or off it.
static func sound(terrain: String, on_road: bool) -> String:
	return PREFIX + terrain + (ROAD if on_road else "")


## Plays the loop for the ground under the Hero while they ride, and none while
## they stand, have fallen, the end screen shows or Options turns it off.
func follow() -> void:
	var rules := JsonFile.feel("hoofbeats")
	if rules.is_empty():
		return
	var hero := run.hero
	var fade := float(rules["fade_seconds"])
	if not Settings.hoofbeats or hero == null or run.map == null or run._end_screen != null or not hero.is_alive() or hero.moving_for() <= 0.0:
		AudioDB.set_ride("", 0.0, fade)
		return
	var cell := run.map.cell_at(hero.position)
	AudioDB.set_ride(sound(run.map.terrain_of(cell), run.map.road_of(cell) != ""), float(rules["volume"]), fade)


# Leaving the run, riding or not.
func _exit_tree() -> void:
	AudioDB.set_ride("")
