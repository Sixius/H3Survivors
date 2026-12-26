class_name GrailHunt
extends Node2D
## Digging for the Grail and carrying it home.
##
## The dig key starts a dig: the Hero stands still while a ring fills round
## them. Moving, or a window opening, stops it without using the Day's dig. A
## finished dig always leaves a hole and uses the Day's one dig, as in HoMM3.
## On the Grail's tile it finds the Grail, which hops out of the hole as the
## Artifact hunt's finds do (grail_dug_up) and is carried
## for the rest of the run once picked up (take_grail). It does nothing while carried: Victory takes it home to the
## Hero's Town, Defeat loses it.
##
## In the Artifact hunt (a Town with its Grail building) the same tile holds a
## hoard instead: digging it up sends artifacts hopping out of the hole
## (artifacts_found; Run lays them out with ArtifactDrops).
##
## The same dig digs up a Seer's Hut's treasure (dig_up, set by the run) when
## the Hero stands near its spot. That needs no hunt and never uses the Day's
## dig; while a Seer's treasure is still buried the Hero may dig with the Day's
## dig used, and a miss then uses nothing. Such a dig doesn't search for the
## Grail: every tile says so alike, and its hole can be dug again another Day.
##
## Drawn on the ground: the holes. The ring is drawn above the units.

## The dig state changed, or the Grail was found: the HUD shows it again.
signal changed
## The Artifact hunt's hoard was dug up at that point.
signal artifacts_found(at: Vector2)
## The Grail was dug up at that point: it springs out of the hole to be picked up.
signal grail_dug_up(at: Vector2)

const BALANCE_PATH := "res://data/balance.json"
const FEEL_PATH := "res://data/feel.json"
## One picture per terrain: ui/map_object/hole_<terrain>.
const HOLE_ART := "ui/map_object/hole_"
const DIG_SOUND := "sfx/dig"
const FOUND_SOUND := "sfx/grail_found"
const NO_HUNT := "There is no Grail to hunt in this run."
const USED_UP := "You have already dug today. Try again tomorrow."
const ON_HOLE := "Someone has already dug here."
## For a dig on forest or mountain: HoMM3's own line, imported (GameText).
const NOT_CLEAR := "Only clear ground can be dug."
const MISS := "You dig, but find nothing here."
const MISS_USED_UP := "You find no treasure here. You have already dug for the Grail today."
const FOUND := "You take up the Grail!\nLost on Defeat"
const FOUND_OUT := "You dig up the Grail!"
const CARRIED := "You already carry the Grail."
const LIES_OUT := "The Grail lies on the ground. Pick it up."
const FOUND_ARTIFACTS := "You dig up a hoard of artifacts!"
const HOARD_TAKEN := "You have already dug up this land's artifacts."

## Shows a line of text over the map: func(text: String).
var announce: Callable = func(_text: String) -> void: pass
## Digs up a Seer's treasure buried within reach of a tile, saying so; whether
## one was: func(cell: Vector2i) -> bool (MapObjectManager.dig_up).
var dig_up: Callable = func(_cell: Vector2i) -> bool: return false
## Whether a Seer's treasure is still buried: func() -> bool.
var has_quest: Callable = func() -> bool: return false
## The Grail was dug up and picked up this run.
var carried := false
## The Grail was dug up and lies out of the hole, not yet picked up.
var grail_out := false
## The run is the Artifact hunt: the Grail's tile holds artifacts.
var artifact_hunt := false
## The Artifact hunt's hoard was dug up this run.
var hoard_found := false
## The Calendar Day of the last finished dig, 0 for none.
var dug_on_day := 0
## Tiles dug this run, in order.
var holes: Array[Vector2i] = []

var _hero: Hero
var _map: WorldMap
var _hunt := false
## Holes dug with the Day's dig used: not searched for the Grail yet.
var _unsearched: Array[Vector2i] = []
## GameClock time the dig began; below 0 when not digging.
var _dig_started := -1.0
var _dig_from := Vector2.ZERO
var _rules: Dictionary = {}
var _feel: Dictionary = {}
var _ring := Node2D.new()


func _ready() -> void:
	# Keeps watching while the game is paused, to stop a dig a window interrupts.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ring.z_as_relative = false
	_ring.z_index = 1
	_ring.draw.connect(_draw_ring)
	add_child(_ring)


## hunt: the run has Obelisks, so the Grail can be found; artifacts: it is
## the Artifact hunt, and the spot holds artifacts instead.
func setup(hero: Hero, map: WorldMap, hunt: bool, artifacts := false) -> void:
	_hero = hero
	_map = map
	_hunt = hunt and map.grail_spot != WorldMap.NO_SPOT
	artifact_hunt = artifacts
	var map_rules: Variant = JsonFile.load_field(BALANCE_PATH, "map")
	_rules = map_rules.get("grail", {}) if map_rules is Dictionary else {}
	var feel: Variant = JsonFile.load_field(FEEL_PATH, "grail_dig")
	_feel = feel if feel is Dictionary else {}
	_register_debug()


## Whether this run has a Grail (or a hoard) to dig for.
func has_hunt() -> bool:
	return _hunt


## Whether the Day's dig is still to be used.
func can_dig_today() -> bool:
	return _hunt and not hoard_found and dug_on_day != Calendar.day


## The tile the Grail (or the hoard) still lies buried in, else WorldMap.NO_SPOT.
func buried_spot() -> Vector2i:
	return _map.grail_spot if _hunt and not (carried or grail_out or hoard_found) else WorldMap.NO_SPOT


## True while a dig is under way.
func is_digging() -> bool:
	return _dig_started >= 0.0


## How far the dig has come, 0 to 1.
func dig_progress() -> float:
	if not is_digging():
		return 0.0
	return clampf((GameClock.now() - _dig_started) / dig_seconds(), 0.0, 1.0)


## How long a dig takes (balance.json map.grail.dig_seconds).
func dig_seconds() -> float:
	return maxf(float(_rules.get("dig_seconds", 3.0)), 0.01)


## The dig key: starts digging where the Hero stands, or says why not.
func start_dig() -> void:
	if _hero == null or not _hero.is_alive() or is_digging():
		return
	var refusal := _refusal()
	if refusal != "":
		announce.call(refusal)
		return
	_dig_started = GameClock.now()
	_dig_from = _hero.position
	changed.emit()


## Stops a dig before it is done. The Day's dig is not used.
func cancel_dig() -> void:
	if not is_digging():
		return
	_dig_started = -1.0
	_ring.queue_redraw()
	changed.emit()


## Digs where the Hero stands now: a hole, and the Grail (or the Artifact
## hunt's hoard) on its tile, or else a Seer's treasure near. A dig that could
## find the Grail uses the Day's dig, unless ignore_day (debug) or it finds a
## Seer's treasure. Returns what it found: "grail", "artifacts", "treasure",
## "nothing", or why it could not dig.
func dig(ignore_day := false) -> String:
	_dig_started = -1.0
	_ring.queue_redraw()
	var refusal := _refusal(ignore_day)
	if refusal != "":
		announce.call(refusal)
		changed.emit()
		return refusal
	var cell := _map.cell_at(_hero.position)
	if not cell in holes:
		holes.append(cell)
	queue_redraw()
	var for_grail := _grail_refusal(ignore_day) == ""
	var unsearched := not for_grail and buried_spot() != WorldMap.NO_SPOT
	_unsearched.erase(cell)
	if unsearched:
		_unsearched.append(cell)
	var found := for_grail and cell == _map.grail_spot
	# The Grail's own tile comes first, so a Seer's spot near it can't leave a
	# hole over it unfound.
	if not found and dig_up.call(cell):
		AudioDB.play_sfx(FOUND_SOUND)
		changed.emit()
		return "treasure"
	if for_grail:
		dug_on_day = Calendar.day
	if found and artifact_hunt:
		hoard_found = true
		AudioDB.play_sfx(FOUND_SOUND)
		announce.call(UIText.t(FOUND_ARTIFACTS))
		changed.emit()
		artifacts_found.emit(_map.middle_of(cell))
		return "artifacts"
	if found:
		grail_out = true
		AudioDB.play_sfx(FOUND_SOUND)
		announce.call(UIText.t(FOUND_OUT))
		grail_dug_up.emit(_map.middle_of(cell))
	else:
		AudioDB.play_sfx(DIG_SOUND)
		announce.call(UIText.t(MISS_USED_UP if unsearched else MISS))
	changed.emit()
	return "grail" if found else "nothing"


## The Grail dug up is picked up: the Hero carries it from now on.
func take_grail() -> void:
	grail_out = false
	carried = true
	announce.call(UIText.t(FOUND))
	changed.emit()


## At the run's end: on Victory a carried Grail is saved to the Town. Returns
## "kept", "lost", or "" when no Grail was carried.
func finish_run(won: bool, town_id: String) -> String:
	cancel_dig()
	if not carried:
		return ""
	if won:
		SaveData.add_grail(town_id)
		return "kept"
	return "lost"


# Why the Hero can't dig here now, or "". While a Seer's treasure is buried
# only a hole stops a dig, and not one still to be searched for the Grail.
func _refusal(ignore_day := false) -> String:
	if not has_quest.call():
		var reason := _grail_refusal(ignore_day)
		if reason != "":
			return reason
	# The mountains round the map are no clear ground either.
	var cell := _map.cell_at(_hero.position)
	if not _map.has_cell(cell) or not _map.cover_of(cell).is_empty():
		return GameText.line(GameText.GENERAL, "dig_not_clear", NOT_CLEAR)
	if cell in holes and not (cell in _unsearched and _grail_refusal(ignore_day) == ""):
		return UIText.t(ON_HOLE)
	return ""


# Why a dig here now can't find the Grail (or the hoard), or "".
func _grail_refusal(ignore_day := false) -> String:
	if not _hunt:
		return UIText.t(NO_HUNT)
	if carried:
		return UIText.t(CARRIED)
	if grail_out:
		return UIText.t(LIES_OUT)
	if hoard_found:
		return UIText.t(HOARD_TAKEN)
	if not ignore_day and dug_on_day == Calendar.day:
		return UIText.t(USED_UP)
	return ""


# While digging: stops the dig if the Hero moves, a window pauses the game or
# the Hero falls; otherwise fills the ring and digs once it is full.
func _process(_delta: float) -> void:
	if not is_digging():
		return
	var moved := _hero.position.distance_to(_dig_from) > float(_feel.get("stillness", 1.0))
	if GameClock.is_paused() or moved or not _hero.is_alive():
		cancel_dig()
		return
	_ring.queue_redraw()
	if dig_progress() >= 1.0:
		dig()


# The holes, each on its tile, in the terrain's own art.
func _draw() -> void:
	for cell in holes:
		var texture := _hole_texture(_map.terrain_of(cell))
		var middle := _map.middle_of(cell)
		if texture != null:
			draw_texture(texture, middle - texture.get_size() / 2.0)
		else:
			draw_set_transform(middle, 0.0, Vector2(1.0, 0.55))
			draw_circle(Vector2.ZERO, _map.tile * 0.4, _color("hole_color"))
			draw_set_transform(Vector2.ZERO)


# The hole's picture for a terrain, else dirt's; null when neither is imported.
func _hole_texture(terrain: String) -> Texture2D:
	for id: String in [HOLE_ART + terrain, HOLE_ART + "dirt"]:
		if AssetDB.has_texture(id):
			return AssetDB.get_texture(id)
	return null


# A ring round the Hero that fills as the dig does.
func _draw_ring() -> void:
	if not is_digging() or _hero == null:
		return
	var middle := _hero.position + Vector2(0.0, -float(_feel.get("ring_lift", 0.0)))
	var reach := float(_feel.get("ring_radius", 20.0))
	_ring.draw_arc(middle, reach, 0.0, TAU, 48, _color("ring_back"), 2.0)
	_ring.draw_arc(middle, reach, -PI / 2.0, -PI / 2.0 + TAU * dig_progress(), 48, _color("ring_color"), 2.0)


# A colour from feel.json's grail_dig block, white when it is missing.
func _color(key: String) -> Color:
	return Color.html(str(_feel.get(key, "ffffff")))


# The grail, grail_spot and dig console commands.
func _register_debug() -> void:
	DebugConsole.register_command("grail", _command_grail)
	DebugConsole.register_command("grail_spot", _command_grail_spot)
	DebugConsole.register_command("dig", _command_dig)


# Gives the Hero the Grail now.
func _command_grail() -> String:
	if _hero == null:
		return UIText.t("no run")
	carried = true
	changed.emit()
	return UIText.t("the Hero carries the Grail") + ("" if _hunt else UIText.t(" (this run has no hunt)"))


# Takes the Hero to the Grail's tile.
func _command_grail_spot() -> String:
	if _hero == null or _map.grail_spot == WorldMap.NO_SPOT:
		return UIText.t("this map has no Grail")
	_hero.position = _map.middle_of(_map.grail_spot)
	return UIText.t("the Hero stands on the Grail's tile")


# Digs where the Hero stands at once, whether or not the Day's dig is used.
func _command_dig() -> String:
	if _hero == null:
		return UIText.t("no run")
	var result := dig(true)
	return {"grail": UIText.t("dug up the Grail"), "artifacts": UIText.t("dug up the artifacts"), "treasure": UIText.t("dug up a Seer's treasure"),
			"nothing": UIText.t("dug, found nothing")}.get(result, UIText.t("can't dig: ") + result)
