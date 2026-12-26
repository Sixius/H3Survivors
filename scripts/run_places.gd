class_name RunPlaces
extends Node
## The map places' windows: those waiting their turn, and opening, answering
## and closing each kind (the Prison's show, a shop, the University, the puzzle
## map, a Seer's map, the plain place window). A child of the Run, which says
## when a window may open: these take turns with its level-ups and chests.

const PLACE_SOURCE := "map_object"
const PUZZLE_SOURCE := "puzzle"
const BLACKSMITH_WINDOW := preload("res://ui/blacksmith_window.gd")
const UNIVERSITY_WINDOW := preload("res://ui/university_window.gd")
const MARKET_WINDOW := preload("res://ui/market_window.gd")
const ARTIFACT_MARKET_WINDOW := preload("res://ui/artifact_market_window.gd")
const RECRUIT_WINDOW := preload("res://ui/recruit_window.gd")

var run: Run
## Places on the map whose windows wait their turn, as [site, request], oldest first.
var _pending_places: Array[Array] = []
var _place_window: MapObjectWindow
## The Prison's show, which takes a place window's turn.
var _prison_show: PrisonShow
## The Seer's map in the spell book, which takes a place window's turn.
var _seer_window: SeerMapWindow
## The War Machine Factory's shop (the Town Blacksmith's window), centred in
## its holder; it takes a place window's turn.
var _place_shop: Control
## The puzzle map: after an Obelisk (taking a place window's turn), or from its key.
var _puzzle_window: PuzzleWindow
## Opened from an Obelisk, so closing it answers the place.
var _puzzle_for_place := false
## The land around the Grail, drawn once for the puzzle window.
var _puzzle_picture := PuzzlePicture.new()
## The Seer's maps, by dig spot, each drawn when first shown.
var _seer_pictures: Dictionary[Vector2i, PuzzlePicture] = {}


## The run whose places these are.
func _init(for_run: Run) -> void:
	run = for_run


## Draws the land around the Grail, as the run starts.
func draw_puzzle(map: WorldMap) -> void:
	_puzzle_picture.setup(map, Rng.current_seed)
	run.add_child(_puzzle_picture)


## A map place asks for a window: queued, or said in a line when the player
## ticked that window away.
func request_window(site: MapSite, request: Dictionary) -> void:
	# A window ticked away with "Don't show again": a line says it instead.
	var shows: String = request.get("skip_setting", "")
	if not shows.is_empty() and not Settings.get(shows):
		run.announce("%s: %s" % [request["title"], request["caption"]])
		run.map_objects.answer(site, "")
		return
	queue(site, request)


## Has a window wait its turn. asker: the place (a MapSite), or a Callable that
## takes the choice's id once the window is answered.
func queue(asker: Variant, request: Dictionary) -> void:
	_pending_places.append([asker, request])
	# Deferred: a place's signal arrives in the middle of the managers' frame.
	show_next.call_deferred()


## Whether one of these windows holds the run now.
func is_open() -> bool:
	return _place_window != null or _prison_show != null or _seer_window != null or _place_shop != null \
			or _puzzle_window != null


## Whether the node is one of these windows, now open.
func is_window(node: Node) -> bool:
	return node in [_place_window, _prison_show, _seer_window, _place_shop, _puzzle_window]


## Shows the next waiting map place's window, of whatever kind it asks for: the
## Prison's show, a shop, the University, the puzzle map, a Seer's map, or the
## plain place window. Not while the Run has a window open, nor over the winning
## moment, which its pause would stop.
func show_next() -> void:
	if run._is_window_open() or run.is_winning() or _pending_places.is_empty() or run.hero == null or not run.hero.is_alive():
		return
	GameClock.pause(PLACE_SOURCE)
	var request: Dictionary = _pending_places[0][1]
	if request.get("show") == "prison":
		_show_prison(request)
		return
	if request.get("show") == "blacksmith":
		_show_blacksmith(request)
		return
	var shop_window := _shop_window(request)
	if shop_window != null:
		_show_shop(shop_window)
		return
	if request.get("show") == "university":
		_show_university(request)
		return
	if request.get("show") == "puzzle":
		_show_obelisk_puzzle(request)
		return
	if request.get("show") == "seer_map":
		_show_seer_map(request)
		return
	_show_plain(request)


# A Prison: the Hero freed, in a show of its own.
func _show_prison(request: Dictionary) -> void:
	_prison_show = PrisonShow.new()
	_prison_show.setup(request)
	_prison_show.chosen.connect(answer)
	run._ui.add_child(_prison_show)


# What a shop's window is centred in: Escape leaves the shop, as in a Town.
func _shop_holder() -> Control:
	var holder := ShopHolder.new()
	holder.cancelled.connect(answer.bind(""))
	return holder


# The War Machine Factory: the Town Blacksmith's window.
func _show_blacksmith(request: Dictionary) -> void:
	_place_shop = _shop_holder()
	var center := UIKit.center_window(_place_shop)
	var shop := BLACKSMITH_WINDOW.new(UIText.t("Return to the map"), run.hero, int(request.get("copies", 1)),
			String(request.get("title", "Blacksmith")))
	center.add_child(shop)
	shop.closed.connect(answer.bind(""))
	run._ui.add_child(_place_shop)
	if not shop.picked.is_empty():
		shop.slots[shop.picked].grab_focus()


# One of _shop_window()'s, centred in its holder.
func _show_shop(shop_window: Control) -> void:
	_place_shop = _shop_holder()
	UIKit.center_window(_place_shop).add_child(shop_window)
	shop_window.closed.connect(answer.bind(""))
	run._ui.add_child(_place_shop)


# A University or a School: the skills taught there.
func _show_university(request: Dictionary) -> void:
	var university: Control = UNIVERSITY_WINDOW.new()
	university.setup(request)
	university.chosen.connect(answer)
	_place_shop = university
	run._ui.add_child(university)


# An Obelisk: the puzzle map, with its newest piece fading.
func _show_obelisk_puzzle(request: Dictionary) -> void:
	_open_puzzle_window(int(request["visited"]), int(request["total"]), int(request["visited"]) - 1)
	_puzzle_for_place = true
	run._show_obelisks()


# A Seer's Hut: the piece of map with the cross where the treasure lies.
func _show_seer_map(seer: Dictionary) -> void:
	var picture := _seer_picture(seer["spot"])
	seer["picture"] = picture.get_texture()
	seer["cross"] = picture.cross_at
	# A new quest: the HUD's dig and Seer's map buttons show.
	run._show_grail.call_deferred()
	_seer_window = SeerMapWindow.new()
	_seer_window.setup(seer)
	_seer_window.chosen.connect(answer)
	run._ui.add_child(_seer_window)


# Every other place: the window with a text and choices.
func _show_plain(request: Dictionary) -> void:
	_place_window = MapObjectWindow.new()
	_place_window.setup(request)
	_place_window.chosen.connect(answer)
	run._ui.add_child(_place_window)


# The window of a map place's shop that closes with closed: the Trading Post's
# Marketplace, the Black Market, the Freelancer's Guild; null for any other.
func _shop_window(request: Dictionary) -> Control:
	match request.get("show"):
		"market":
			var market := MARKET_WINDOW.new(String(request["title"]), "Return to the map", float(request["rate"]))
			market.give_slots[TownRules.RESOURCES[0]].grab_focus.call_deferred()
			return market
		"black_market":
			return ARTIFACT_MARKET_WINDOW.new(request)
		"recruit":
			return RECRUIT_WINDOW.new(request)
	return null


# The Seer's map for a dig spot: the land round it, the X in the middle.
func _seer_picture(spot: Vector2i) -> PuzzlePicture:
	if not _seer_pictures.has(spot):
		var picture := PuzzlePicture.new()
		var wanted: Array = JsonFile.feel("grail_puzzle")["seer_size"]
		picture.size = Vector2i(int(wanted[0]), int(wanted[1]))
		picture.draw_around(run.hero.map, Rng.current_seed, spot, Vector2(picture.size) / 2.0, true)
		run.add_child(picture)
		_seer_pictures[spot] = picture
	return _seer_pictures[spot]


## The HUD's Seer's map button: the map of the nearest Seer's treasure still
## buried, as its Hut shows it again.
func open_seer_map() -> void:
	if run._is_window_open() or run.hero == null or not run.hero.is_alive():
		return
	var open := run.map_objects.dig_quests()
	if not open.is_empty():
		run.map_objects.show_seer_map(open[0])


## The place window now open, or null.
func place_window() -> MapObjectWindow:
	return _place_window


## The Seer's map now open, or null.
func seer_window() -> SeerMapWindow:
	return _seer_window


## The Prison's show now playing, or null.
func prison_show() -> PrisonShow:
	return _prison_show


## The War Machine Factory's shop now open (its holder), or null.
func place_shop() -> Control:
	return _place_shop


## The puzzle window now open, or null.
func puzzle_window() -> PuzzleWindow:
	return _puzzle_window


## Answers the open place window with a choice's id, or "" for OK or Decline.
## The Prison's show and an Obelisk's puzzle window answer "" when they close.
func answer(choice: String) -> void:
	if _place_window == null and _prison_show == null and _seer_window == null and _place_shop == null \
			and not (_puzzle_window != null and _puzzle_for_place):
		return
	var waiting: Array = _pending_places.pop_front()
	_close_place_window()
	if waiting[0] is Callable:
		(waiting[0] as Callable).call(choice)
	else:
		run.map_objects.answer(waiting[0], choice)
	run._show_waiting.call_deferred()


## The run ends: nothing waits any more, and the window open closes, the puzzle
## map too (an Obelisk's, or one opened from its key).
func end_run() -> void:
	_pending_places.clear()
	if _place_window != null or _prison_show != null or _seer_window != null or _place_shop != null \
			or (_puzzle_window != null and _puzzle_for_place):
		_close_place_window()
	if _puzzle_window != null:
		run._ui.remove_child(_puzzle_window)
		_puzzle_window.queue_free()
		_puzzle_window = null
		GameClock.resume(PUZZLE_SOURCE)


# Closes whichever place window is open and lets the game run again.
func _close_place_window() -> void:
	var windows: Array[Control] = [_place_window, _prison_show, _seer_window, _place_shop]
	if _puzzle_for_place:
		windows.append(_puzzle_window)
		_puzzle_window = null
		_puzzle_for_place = false
	for window: Control in windows:
		if window != null:
			run._ui.remove_child(window)
			window.queue_free()
	_place_window = null
	_prison_show = null
	_seer_window = null
	_place_shop = null
	GameClock.resume(PLACE_SOURCE)


## The puzzle map, paused, from its key or the HUD. In a run with no Grail to
## hunt it only says so.
func open_puzzle() -> void:
	if run._is_window_open() or run.hero == null or not run.hero.is_alive():
		return
	var counts := run.map_objects.obelisks()
	if counts.y == 0:
		run.announce(UIText.t("There is no Grail to hunt in this run."))
		return
	GameClock.pause(PUZZLE_SOURCE)
	_open_puzzle_window(counts.x, counts.y, -1)
	_puzzle_window.closed.connect(_close_puzzle)


# Opening from an Obelisk: closing answers the place instead.
func _open_puzzle_window(visited: int, total: int, fade_from: int) -> void:
	_puzzle_window = PuzzleWindow.new()
	_puzzle_window.setup(_puzzle_picture.get_texture(), run.hero.town, visited, total, fade_from,
			_puzzle_picture.cross_at)
	_puzzle_window.closed.connect(func() -> void:
		if _puzzle_for_place:
			answer(""))
	run._ui.add_child(_puzzle_window)


# Closes a puzzle map opened from its key (one from an Obelisk answers the place).
func _close_puzzle() -> void:
	if _puzzle_window == null or _puzzle_for_place:
		return
	run._ui.remove_child(_puzzle_window)
	_puzzle_window.queue_free()
	_puzzle_window = null
	GameClock.resume(PUZZLE_SOURCE)
	run._show_waiting()


## Holds a shop's window, which has no Escape of its own.
class ShopHolder extends Control:
	signal cancelled


	func _unhandled_input(event: InputEvent) -> void:
		if event is not InputEventMouse and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")):
			get_viewport().set_input_as_handled()
			cancelled.emit()
