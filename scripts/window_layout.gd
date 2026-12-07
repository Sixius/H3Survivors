class_name WindowLayout
extends RefCounted
## Where things go in the game's windows (data/window_layouts.json), moved by
## eye in the main editor's Windows tab over the game's own picture of each
## window. A window asks for its places by name each time it lays them out:
## rect() for a box, point() for a spot or a step, size() for a size, points()
## for a line of corners (kept from a box's top left when the place says
## "from"), number() for a single measure. The editor's picture tool
## (tools/window_shot.gd) puts unsaved places in with override(), which
## outlasts JsonFile.forget().

const PATH := "res://data/window_layouts.json"

## Tests point this at a file of their own.
static var path := PATH
static var _override: Dictionary = {}


## A box in the window (x, y, w, h).
static func rect(window: String, place: String) -> Rect2:
	var value := _place(window, place)
	return Rect2(float(value.get("x", 0)), float(value.get("y", 0)), float(value.get("w", 0)), float(value.get("h", 0)))


## A spot in the window, or a step between repeated things (x, y).
static func point(window: String, place: String) -> Vector2:
	var value := _place(window, place)
	return Vector2(float(value.get("x", 0)), float(value.get("y", 0)))


## The corners in the window: from the box named in "from", when there is one.
static func points(window: String, place: String) -> PackedVector2Array:
	var value := _place(window, place)
	var from := rect(window, String(value["from"])).position if value.has("from") else Vector2.ZERO
	var out := PackedVector2Array()
	for corner: Array in value.get("points", []):
		out.append(from + Vector2(float(corner[0]), float(corner[1])))
	return out


## A size (w wide, h high).
static func size(window: String, place: String) -> Vector2:
	var value := _place(window, place)
	return Vector2(float(value.get("w", 0)), float(value.get("h", 0)))


## A single measure (the place's "value").
static func number(window: String, place: String) -> float:
	return float(_place(window, place).get("value", 0.0))


## Places that stand in for the file's, by window: {window: {place: value}}.
## {} goes back to the file.
static func override(windows: Dictionary) -> void:
	_override = windows


# A place's entry: the editor's unsaved one if there is one, else the file's.
# A place missing from both is reported, and comes back as {} (all zeros).
static func _place(window: String, place: String) -> Dictionary:
	var own: Dictionary = _override.get(window, {})
	if own.has(place):
		return own[place]
	var windows: Dictionary = JsonFile.cached(path).get("windows", {})
	var places: Dictionary = (windows.get(window, {}) as Dictionary).get("places", {})
	if not places.has(place):
		push_error("%s: no place '%s' for window '%s'" % [path, place, window])
		return {}
	return places[place]
