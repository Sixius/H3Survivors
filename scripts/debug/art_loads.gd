class_name ArtLoads
extends Node
## The bot's --art-loads: every art load on the main thread, as DebugConsole
## times them, with the frame it fell in, and at the end how many frames were
## held up by them and for how long. Run it in a window with "--fixed-fps 60" in
## front of "--": the seed then plays the same game each time, with its real art.

## A frame's loads, together, in milliseconds, from which the summary counts them.
const STEPS: Array[float] = [2.0, 4.0, 8.0, 16.0]
## Loads that aren't a first use: what is finished ahead of it (AssetDB.load_ahead)
## and working out which (ArtAhead).
const AHEAD := "ahead "

## {frame, day, at, id, msec}, in order; the run's first frame is left out.
var loads: Array[Dictionary] = []
var _first_frame := 0


## From the next frame on.
func start() -> void:
	_first_frame = Engine.get_process_frames() + 1
	DebugConsole.load_listener = _note


func _exit_tree() -> void:
	DebugConsole.load_listener = Callable()


# DebugConsole's listener: keeps one load, unless it fell in the first frame.
func _note(id: String, msec: float) -> void:
	var frame := Engine.get_process_frames() - _first_frame
	if frame > 0:
		loads.append({"frame": frame, "day": Calendar.day, "at": GameClock.now(), "id": id, "msec": msec})


## The report's lines: every load, then the summary.
func report() -> PackedStringArray:
	var lines: PackedStringArray = []
	var by_frame: Dictionary[int, float] = {}
	var ahead := 0.0
	var first := 0.0
	var ahead_count := 0
	for load_of in loads:
		var frame: int = load_of["frame"]
		by_frame[frame] = by_frame.get(frame, 0.0) + load_of["msec"]
		if str(load_of["id"]).begins_with(AHEAD):
			ahead += load_of["msec"]
			ahead_count += 1
		else:
			first += load_of["msec"]
		lines.append("Art load: frame %d, Day %d, %.2f s, %.2f ms, %s" % [
				frame, load_of["day"], load_of["at"], load_of["msec"], load_of["id"]])
	lines.append("Art loads: %d on first use, %.0f ms; %d ahead of it, %.0f ms" % [
			loads.size() - ahead_count, first, ahead_count, ahead])
	var held: PackedStringArray = []
	for step in STEPS:
		held.append("%d of %.0f ms or more" % [
				by_frame.values().filter(func(msec: float) -> bool: return msec >= step).size(), step])
	lines.append("Frames by their art loads: %s; worst %.1f ms" % [
			", ".join(held), by_frame.values().max() if not by_frame.is_empty() else 0.0])
	return lines
