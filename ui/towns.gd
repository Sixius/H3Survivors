extends Control
## HoMM3's town screen: the Town drawn with what has been built over the bottom
## panel. The village hall opens the Town Hall to build, the Fort the creature
## overview, a built Marketplace the trade window, a built Blacksmith its shop of
## war machines for the next run, a built Tavern the victory goals for the next
## run, a built Mage Guild its research. With more than one Town to build in, the list at the right of the
## panel picks between them. Opened from the main menu.

signal closed
## RUN: the New Game screen with this Town's Hero picked.
signal run_requested(hero_id: String)
## RUN in a Town with no Hero yet: choose its first Hero.
signal hero_pick_requested(town_id: String)

const ART := "town/%s/%s"
## The one-time notice (SaveData.notice_seen) that Towns has been opened: till
## then the end screen's Towns button glows.
const OPENED_NOTICE := "towns_opened"
const HALL := preload("res://ui/town_hall_window.gd")
const BUILD := preload("res://ui/build_window.gd")
const FORT := preload("res://ui/fort_window.gd")
const MARKET := preload("res://ui/market_window.gd")
const BLACKSMITH := preload("res://ui/blacksmith_window.gd")
const TAVERN := preload("res://ui/tavern_window.gd")
const MAGE_GUILD := preload("res://ui/mage_guild_window.gd")
const CREATURE_WINDOW := preload("res://ui/creature_window.gd")
const HERO_PICK := preload("res://ui/hero_pick.gd")
## For the Ultimate Prestige's questions, asked as Options asks them.
const OPTIONS := preload("res://ui/options.gd")
## Clicked in the Town picture, every stage of these opens the Town Hall or the Fort.
const HALLS: Array[String] = ["village_hall", "town_hall", "city_hall", "capitol"]
const FORTS: Array[String] = ["fort", "citadel", "castle"]
const PANEL_SIZE := Vector2(800, 226)
## On the 800x600 screen, as the panel's art is laid out.
const PORTRAIT := Vector2(15, 387)
const TITLE := Rect2(83, 386, 144, 20)
const HALL_ICON := Rect2(80, 413, 38, 38)
const FORT_ICON := Rect2(122, 413, 38, 38)
const HERO_SLOT := Rect2(241, 387, 58, 64)
const ARMY_LEFT := 305.0
const ARMY_STEP := 62.0
## The small creature pictures, centred in their boxes as the game draws them.
const SMALL_LEFT := 22.0
const SMALL_STEP := 55.0
const SMALL_TOPS: Array[float] = [459, 507]
## A built dwelling's weekly growth, in the red strip under its small creature's
## box; from the creature's corner.
const GROWTH := Rect2(-8, 32, 48, 16)
## A small creature picture's size, for clicking it.
const SMALL_SLOT := Vector2(32, 32)
## Under the coins: the gold the Town gives each Day of a run.
const INCOME := Rect2(164, 435, 62, 16)
## The Town list, from the panel's top: its slots and the arrows around them. It
## is one slot taller than the panel's art, up over the swap button, which has
## no use here: the art's up arrow and first slot, LIST_COVER,
## are drawn again at LIST_COVER_AT.
const LIST_LEFT := 744.0
const LIST_TOPS: Array[float] = [24, 56, 88, 120]
const LIST_SLOT := Vector2(48, 32)
const LIST_UP := Rect2(744, 9, 48, 15)
const LIST_DOWN := Rect2(744, 153, 48, 15)
const LIST_COVER := Rect2(741, 40, 54, 48)
const LIST_COVER_AT := Vector2(741, 8)
const STATUS := Rect2(9, 556, 732, 18)
## RUN, where the panel's art has its exit button; Esc still
## leaves. A blank slot of the panel's own art covers the check mark.
const RUN := Rect2(744, 544, 48, 28)
const RUN_COVER := Rect2(744, 56, 48, 28)
const RESOURCE_BAR := Vector2(3, 575)
## Seconds into the building moment: faded in, outline flash over, gold again, done.
const APPEAR := 0.5
const FLASH := 0.9
const SETTLE := 1.1
const DONE := 2.1
## Asked on entering a Town that holds a Grail.
const GRAIL_QUESTION := "Complete the Grail hunt for this Town?"
## Said under it, and once built: the Town's runs change to the Artifact hunt.
const ARTIFACT_HUNT_NEXT := "Once it is built, this Town's Heroes go on the Artifact hunt instead: Obelisks lead to buried artifacts, not to the Grail."
const ARTIFACT_HUNT_BEGUN := "%s built. This Town's Heroes now go on the Artifact hunt"
const SCROLL_HINT := "Read the scroll"
## How far down a new Grail building its scroll floats, as a part of its height.
const SCROLL_DOWN := 0.3
## The floating scroll stays this far inside the Town picture.
const SCROLL_MARGIN := 40.0
## Places for it are tried every this many pixels over the whole picture, the
## nearest to the Grail building first.
const SCROLL_STEP := 12.0
## It keeps this far clear of every building, on top of its rise and fall.
const SCROLL_CLEARANCE := 6.0
## Points checked each way across the scroll for a building under it.
const SCROLL_SAMPLES := 7

var _town_id := ""
var _stage := Control.new()
## The Town picture; its children are the buildings, back to front.
var _view := Control.new()
## Of {"entry", "node", "mask": Image, "outline": Sprite2D}, back to front; the
## last two only with imported art.
var _layers: Array[Dictionary] = []
var _hovered: Dictionary = {}
## The panel's contents, redrawn when something is built.
var _panel: Control
var _status: StatusBar
var _hall_button: ChoiceIcon
var _fort_button: ChoiceIcon
var _run_button: ChoiceIcon
## The Towns in the list, by id; empty when there is only one.
var _town_spots: Dictionary[String, ChoiceIcon] = {}
## The Town list's first slot's place in open_ids(); -1 puts the Town shown in sight.
var _list_first := -1
## What the Town list put on the panel, so it can be redrawn alone when scrolled.
var _list_nodes: Array[Control] = []
## One per resource, in TownRules.RESOURCES order.
var _resource_spots: Array[ChoiceIcon] = []
var _hall: HALL
var _fort: FORT
var _market: MARKET
var _blacksmith: BLACKSMITH
var _tavern: TAVERN
var _mage_guild: MAGE_GUILD
var _forge: ForgeWindow
## The building just built, and when.
var _new_layer: Dictionary = {}
var _built_at := 0.0
## Open while asking whether to build the Grail building.
var grail_question: HommDialog
## Ultimate Prestige's questions from a Grail building, while one is open.
var prestige_question: HommDialog
## The Hero's portrait, the creatures beside it and the small creature pictures in
## the panel, by creature.
var hero_spot: ChoiceIcon
var army_spots: Dictionary[String, ChoiceIcon] = {}
var small_spots: Dictionary[String, ChoiceIcon] = {}
## A creature's or the Hero's window, open over the Town; null otherwise.
var card_window: Control
## Open while saying that Ultimate took the Grail buildings away (Ultimate.CRUMBLED).
var crumbled_notice: HommDialog
## Floats by the last Grail building built that unlocked something of Ultimate,
## whenever its Town is shown, until another Town builds a Grail building
## (SaveData.grail_scroll_town). Picking it reads it.
var floating_scroll: FloatingScroll
## Open while reading the scrolls of what a new Grail building unlocked.
var scroll_reader: UltimateScrolls


# Shows the Town seen last (or the first), its music, any floating scroll, and
# the note on crumbled Grail buildings or the Grail question.
func _ready() -> void:
	theme = UIKit.theme()
	SaveData.mark_notice_seen(OPENED_NOTICE)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	set_process(false)
	var ids := open_ids()
	_town_id = ids[0] if not ids.is_empty() else ""
	# The Town shown last time comes first.
	if SaveData.last_town() in ids:
		_town_id = SaveData.last_town()
	_build_stage()
	_refresh()
	_float_scroll()
	_hall_button.grab_focus()
	AudioDB.play_music("music/town/" + _town_id)
	_tell_crumbled.call_deferred()


## The mouse wheel over the list of Towns scrolls the list; the Town shown stays.
func _input(event: InputEvent) -> void:
	var wheel := event as InputEventMouseButton
	if wheel == null or not wheel.pressed or not wheel.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		return
	if _panel == null or _window_open() or card_window != null:
		return
	var top := _view.size.y
	var list := Rect2(_panel.global_position + Vector2(LIST_UP.position.x, top + LIST_UP.position.y),
			Vector2(LIST_UP.size.x, LIST_DOWN.end.y - LIST_UP.position.y))
	if list.has_point(wheel.global_position):
		get_viewport().set_input_as_handled()
		scroll_list(-1 if wheel.button_index == MOUSE_BUTTON_WHEEL_UP else 1)


## Moves the Town list a slot up (-1) or down (1), as far as it goes.
func scroll_list(step: int) -> void:
	var ids := open_ids()
	if ids.size() <= LIST_TOPS.size():
		return
	var first := _list_start(ids)
	var to := clampi(first + step, 0, ids.size() - LIST_TOPS.size())
	if to == first:
		return
	_list_first = to
	var focused := _town_spots.values().any(func(spot: Control) -> bool: return spot.has_focus())
	_build_town_list(_panel, _view.size.y)
	# The slot that had the focus is gone: the Town shown takes it, or the first in sight.
	if focused:
		(_town_spots.get(_town_id, _town_spots.values()[0]) as Control).grab_focus()


## Shows the Town before (-1) or after (1) this one in the list, if there is one.
func step_town(step: int) -> void:
	var ids := open_ids()
	var to := clampi(ids.find(_town_id) + step, 0, ids.size() - 1)
	if to >= 0 and ids[to] != _town_id:
		select_town(ids[to])


# Escape closes the window open, or else leaves the Towns.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if _hall != null:
			close_hall()
		elif _fort != null:
			close_fort()
		elif _market != null:
			close_market()
		elif _blacksmith != null:
			close_blacksmith()
		elif _tavern != null:
			close_tavern()
		elif _mage_guild != null:
			close_mage_guild()
		elif _forge != null:
			close_forge()
		else:
			leave()


## The Hero RUN rides out with: the last one begun (Settings.last_hero) when
## they are this Town's and freed, else this Town's first freed Hero, or "" with
## none.
func run_hero() -> String:
	var first := ""
	for data: Dictionary in HeroData.unlocked():
		if data["town"] == _town_id:
			if data["id"] == Settings.last_hero:
				return data["id"]
			if first.is_empty():
				first = data["id"]
	return first


## RUN: the New Game screen with this Town's Hero picked; with none yet, the
## choice of the Town's first Hero.
func start_run() -> void:
	if _window_open():
		return
	var hero_id := run_hero()
	if hero_id.is_empty():
		hero_pick_requested.emit(_town_id)
		return
	run_requested.emit(hero_id)


## Back to the main menu, and its music.
func leave() -> void:
	AudioDB.play_music("music/main_menu")
	closed.emit()


## The Town Hall, to build.
func open_hall() -> void:
	if _window_open():
		return
	_hall = HALL.new(_town_id)
	_hall.building_picked.connect(pick_building)
	_hall.closed.connect(close_hall)
	_open(_hall)
	_hall.first_card().grab_focus()


## Closes the Town Hall.
func close_hall() -> void:
	if _hall == null:
		return
	_close(_hall)
	_hall = null
	_hall_button.grab_focus()


## The Fort's overview of the creatures.
func open_fort() -> void:
	if _window_open():
		return
	_fort = FORT.new(_town_id)
	_fort.building_picked.connect(pick_building)
	_fort.closed.connect(close_fort)
	_open(_fort)
	var first: Control = _fort.boxes[0] if not _fort.boxes.is_empty() else _fort.exit_button
	first.grab_focus()


## Closes the Fort.
func close_fort() -> void:
	if _fort == null:
		return
	_close(_fort)
	_fort = null
	_fort_button.grab_focus()


## The Marketplace, centred over the Town.
func open_market() -> void:
	if _window_open():
		return
	_market = MARKET.new()
	# Smaller than the screen, as in the game: centred over the town.
	_market.position = ((_stage.size - _market.size) / 2.0).floor()
	_market.closed.connect(close_market)
	_open(_market)
	_market.give_slots[TownRules.RESOURCES[0]].grab_focus()


# Trades change what is owned, which the panel shows.
func close_market() -> void:
	if _market == null:
		return
	_close(_market)
	_market = null
	_build_panel()
	_hall_button.grab_focus()


## The Blacksmith, with the Forge's button when the Town has one.
func open_blacksmith() -> void:
	if _window_open():
		return
	_blacksmith = BLACKSMITH.new()
	_blacksmith.position = ((_stage.size - _blacksmith.size) / 2.0).floor()
	_blacksmith.closed.connect(close_blacksmith)
	if ForgeWindow.available(_town_id):
		var forge_button: HommButton = _blacksmith.add_forge_button()
		forge_button.pressed.connect(open_forge)
		ForgeWindow.mark_button(forge_button)
	_open(_blacksmith)
	_blacksmith.slots[_blacksmith.picked].grab_focus()


# Buying changes what is owned, which the panel shows.
func close_blacksmith() -> void:
	if _blacksmith == null:
		return
	_close(_blacksmith)
	_blacksmith = null
	_build_panel()
	_hall_button.grab_focus()


## Ultimate's Artifact Forge for this Town, from its Blacksmith's Forge button.
func open_forge() -> ForgeWindow:
	close_blacksmith()
	if _window_open():
		return null
	_forge = ForgeWindow.new()
	_forge.town_id = _town_id
	_forge.closed.connect(close_forge)
	# Wider than the Town's stage with its list of combination artifacts: over
	# the whole screen, as from the Artifacts screen.
	_hover({})
	add_child(_forge)
	_set_reachable(false)
	return _forge


# Forging spends Gold, which the panel shows.
func close_forge() -> void:
	if _forge == null:
		return
	remove_child(_forge)
	_forge.queue_free()
	_set_reachable(true)
	_forge = null
	_build_panel()
	_hall_button.grab_focus()


## The victory goals for the next run, from a built Tavern.
func open_tavern() -> TAVERN:
	if _window_open():
		return null
	_tavern = TAVERN.new()
	_tavern.town_id = _town_id
	_tavern.closed.connect(close_tavern)
	_open(_tavern)
	var card := _tavern.first_card()
	if card != null:
		card.grab_focus()
	else:
		_tavern.exit_button.grab_focus()
	return _tavern


# Asking for other deeds costs Gold, which the panel shows.
func close_tavern() -> void:
	if _tavern == null:
		return
	_close(_tavern)
	_tavern = null
	_build_panel()
	_hall_button.grab_focus()


## The research for this Town's Heroes, from a built Mage Guild.
func open_mage_guild() -> MAGE_GUILD:
	if _window_open():
		return null
	_mage_guild = MAGE_GUILD.new(_town_id)
	_mage_guild.closed.connect(close_mage_guild)
	_open(_mage_guild)
	_mage_guild.first_button().grab_focus()
	return _mage_guild


# Research costs resources, which the panel shows.
func close_mage_guild() -> void:
	if _mage_guild == null:
		return
	_close(_mage_guild)
	_mage_guild = null
	_build_panel()
	_hall_button.grab_focus()


# Whether a window or question covers the Town.
func _window_open() -> bool:
	return _hall != null or _fort != null or _market != null or _blacksmith != null \
			or _tavern != null or _mage_guild != null or grail_question != null \
			or crumbled_notice != null or scroll_reader != null or _forge != null 			or prestige_question != null


## The Towns shown: those with buildings that have been unlocked, in the order
## they were unlocked in.
static func open_ids() -> Array[String]:
	var known := TownRules.town_ids()
	var result: Array[String] = []
	for id: String in SaveData.towns_unlocked():
		if id in known and not id in result:
			result.append(id)
	return result


## Shows another of the Towns that have buildings.
func select_town(town_id: String) -> void:
	if town_id == _town_id or _window_open() or not town_id in open_ids():
		return
	_town_id = town_id
	_list_first = -1
	SaveData.set_last_town(town_id)
	_new_layer = {}
	_status.clear_hint(_view)
	_refresh()
	_float_scroll()
	_town_spots[town_id].grab_focus()
	AudioDB.play_music("music/town/" + town_id)
	_offer_grail()


# A save from before Ultimate lost its Grail buildings as it was carried over.
# The first screen to open after says so, once; then the Town goes on as usual.
func _tell_crumbled() -> void:
	if not SaveData.grails_crumbled():
		_offer_grail()
		return
	crumbled_notice = HommDialog.new("", UIText.t(Ultimate.CRUMBLED), false)
	var told := func() -> void:
		SaveData.mark_grails_crumbled_told()
		_offer_grail.call_deferred()
	crumbled_notice.confirmed.connect(told)
	crumbled_notice.cancelled.connect(told)
	crumbled_notice.tree_exited.connect(func() -> void: crumbled_notice = null)
	add_child(crumbled_notice)


# As in HoMM3, a Town holding a Grail asks on entering whether to build its Grail
# building. No keeps the Grail, and the Town asks again next time.
func _offer_grail() -> void:
	if grail_question != null or not SaveData.holds_grail(_town_id) \
			or TownRules.status(_town_id, TownRules.GRAIL) != "available":
		return
	grail_question = HommDialog.new(TownRules.building_name(_town_id, TownRules.GRAIL),
			UIText.t(GRAIL_QUESTION) + "\n\n" + UIText.t(ARTIFACT_HUNT_NEXT))
	var icon := TextureRect.new()
	icon.texture = AssetDB.get_texture(ART % [_town_id, "icon/" + TownRules.GRAIL])
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	grail_question.add_content(icon)
	grail_question.confirmed.connect(_buy.bind(TownRules.GRAIL))
	grail_question.tree_exited.connect(func() -> void: grail_question = null)
	add_child(grail_question)


## A building picked: bought at once while quick_buy (Ctrl) is held and it can
## be, else its window. The Grail building always asks first.
func pick_building(building_id: String) -> void:
	if Input.is_action_pressed("quick_buy") and building_id != TownRules.GRAIL and _buy(building_id):
		return
	show_building(building_id)


## The window about one building, from which it is bought.
func show_building(building_id: String) -> BUILD:
	var window := BUILD.new(_town_id, building_id)
	window.confirmed.connect(_buy.bind(building_id))
	_stage.add_child(window)
	# Every Grail building keeps Ultimate's scrolls so far, strewn round its window.
	if building_id == TownRules.GRAIL and TownRules.is_built(_town_id, building_id):
		var scrolls := UltimateScrolls.new(Ultimate.scrolls())
		window.add_child(scrolls)
		if Ultimate.burn_due:
			Ultimate.burn_due = false
			scrolls.burn_replaced()
		# And the Ultimate Prestige, once unlocked.
		if Ultimate.is_unlocked(OPTIONS.PRESTIGE):
			window.add_prestige(ask_prestige)
	return window


## Ultimate Prestige, as Options' asks it: twice, then gives up every unlock
## for the badge (SaveData.take_prestige), tells so and goes back to the main
## menu, as no Town is open any more.
func ask_prestige() -> void:
	_prestige_step(0)


# One of Options' questions, or with step past them the telling.
func _prestige_step(step: int) -> void:
	var questions: Array[String] = OPTIONS.PRESTIGE_QUESTIONS
	var last := step >= questions.size()
	if last:
		SaveData.take_prestige()
	prestige_question = HommDialog.new("", UIText.t(OPTIONS.PRESTIGE_DONE) % SaveData.prestige() if last
			else UIText.t(questions[step]), not last)
	prestige_question.confirmed.connect(leave if last else _prestige_step.bind(step + 1), CONNECT_DEFERRED)
	# Escape on the telling leaves too: no Town is open any more.
	if last:
		prestige_question.cancelled.connect(leave, CONNECT_DEFERRED)
	# The next question is up before this one has gone.
	var asked := prestige_question
	asked.tree_exited.connect(func() -> void:
		if prestige_question == asked:
			prestige_question = null)
	add_child(asked)


# As in HoMM3, building returns to the town, where the new building appears.
# False when it couldn't be built.
func _buy(building_id: String) -> bool:
	if not TownRules.build(_town_id, building_id):
		return false
	AudioDB.play_sfx("sfx/build")
	close_hall()
	close_fort()
	_refresh()
	_new_layer = {}
	for layer in _layers:
		if building_id in [layer["entry"]["id"], layer["entry"].get("drawn_with", "")]:
			_new_layer = layer
	_built_at = GameClock.now()
	_hall_button.grab_focus()
	set_process(true)
	_animate()
	var built := UIText.t(ARTIFACT_HUNT_BEGUN) if building_id == TownRules.GRAIL else "%s built"
	_status.show_hint(built % TownRules.building_name(_town_id, building_id))
	if building_id == TownRules.GRAIL:
		# The scroll moves here, or goes when this Grail building unlocks nothing.
		SaveData.set_grail_scroll_town(
				"" if Ultimate.opened_by(Ultimate.grail_buildings()).is_empty() else _town_id)
		Ultimate.note_built(Ultimate.grail_buildings())
		_float_scroll()
	return true


# The last Grail building built that unlocked something of Ultimate has a scroll
# floating by it whenever its Town is shown; picking it shows what it says, and
# it stays until another Town builds a Grail building. The words also stay in
# every Grail building's window.
func _float_scroll() -> void:
	_drop_floating_scroll()
	if _town_id.is_empty() or SaveData.grail_scroll_town() != _town_id \
			or not TownRules.is_built(_town_id, TownRules.GRAIL):
		return
	var entries := Ultimate.opened_by(Ultimate.grail_buildings())
	if entries.is_empty():
		return
	floating_scroll = FloatingScroll.new(_scroll_spot(), UIText.t(SCROLL_HINT))
	floating_scroll.pressed.connect(read_scrolls.bind(entries))
	_stage.add_child(floating_scroll)
	# Under any window opened before it, such as the one that asked to build.
	_stage.move_child(floating_scroll, _view.get_index() + 1)


# Where the floating scroll's middle rests: as near the Grail building as it
# can be without lying over any building, anywhere inside the picture, even as
# it rises and falls (it hovered in front of buildings).
# With no such place, over the building's upper part.
func _scroll_spot() -> Vector2:
	var inside := Rect2(Vector2.ZERO, _view.size).grow(-SCROLL_MARGIN)
	var grail := {}
	for layer in _layers:
		if TownRules.GRAIL in [layer["entry"]["id"], layer["entry"].get("drawn_with", "")]:
			grail = layer
	if grail.is_empty():
		return _view.size / 2.0
	var node: Node = grail["node"]
	var box: Vector2 = node.size if node is Control \
			else Vector2(node.sprite_frames.get_frame_texture("idle", 0).get_size())
	var building := Rect2(node.position, box)
	var scroll := Vector2(AssetDB.get_texture(UltimateScrolls.ROLLED_SCROLL).get_size())
	var middle := building.get_center()
	var room := scroll / 2.0 + Vector2(SCROLL_CLEARANCE,
			SCROLL_CLEARANCE + float(Ultimate.scroll_look().get("bob_height", 0.0)))
	var spots: Array[Vector2] = []
	var x := inside.position.x
	while x <= inside.end.x:
		var y := inside.position.y
		while y <= inside.end.y:
			spots.append(Vector2(x, y))
			y += SCROLL_STEP
		x += SCROLL_STEP
	spots.sort_custom(func(a: Vector2, b: Vector2) -> bool:
		return a.distance_squared_to(middle) < b.distance_squared_to(middle))
	for spot in spots:
		if _is_clear(Rect2(spot - room, room * 2.0)):
			return spot
	return (node.position + box * Vector2(0.5, SCROLL_DOWN)).clamp(inside.position, inside.end)


# Whether no building shows anywhere under a rectangle of the Town picture.
func _is_clear(rect: Rect2) -> bool:
	for column in SCROLL_SAMPLES:
		for row in SCROLL_SAMPLES:
			var point := rect.position + rect.size * Vector2(column, row) / float(SCROLL_SAMPLES - 1)
			if not building_at(point).is_empty():
				return false
	return true


## Shows scrolls to read, over the Town; the floating scroll stays by its
## Grail building.
func read_scrolls(entries: Array[Dictionary]) -> void:
	if _window_open():
		return
	scroll_reader = UltimateScrolls.new(entries, true)
	scroll_reader.tree_exited.connect(func() -> void: scroll_reader = null)
	_stage.add_child(scroll_reader)


# Takes the floating scroll away.
func _drop_floating_scroll() -> void:
	if floating_scroll != null:
		floating_scroll.queue_free()
		floating_scroll = null


# Runs only while a new building appears.
func _process(_delta: float) -> void:
	_animate()


# The new building fades in, its outline flashes and settles; then it stops.
func _animate() -> void:
	if _new_layer.is_empty():
		set_process(false)
		return
	var passed := GameClock.now() - _built_at
	var node: CanvasItem = _new_layer["node"]
	node.modulate.a = clampf(passed / APPEAR, 0.0, 1.0)
	var outline: Sprite2D = _new_layer.get("outline")
	if outline != null:
		outline.visible = passed >= APPEAR and passed < DONE
		var bright := theme.get_color("town_flash", "UIKit")
		outline.modulate = bright.lerp(Color.WHITE, clampf((passed - FLASH) / (SETTLE - FLASH), 0.0, 1.0))
	if passed >= DONE:
		node.modulate.a = 1.0
		_new_layer = {}


# Windows cover the screen; what is under them is out of reach until they close.
func _open(window: Control) -> void:
	_hover({})
	_stage.add_child(window)
	_set_reachable(false)


# Closes a window; the Town is in reach again.
func _close(window: Control) -> void:
	_stage.remove_child(window)
	window.queue_free()
	_set_reachable(true)


# Whether keyboard and gamepad reach the panel's buttons.
func _set_reachable(on: bool) -> void:
	for button: ChoiceIcon in [_hall_button, _fort_button, _run_button] + _resource_spots + _town_spots.values():
		button.focus_mode = Control.FOCUS_ALL if on else Control.FOCUS_NONE


# The border, the stage of HoMM3's screen size, and the Town picture on it.
func _build_stage() -> void:
	var border := ColorRect.new()
	border.color = theme.get_color("menu_border", "UIKit")
	border.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(border)

	# HoMM3's screen size, which its art is drawn for. It stays centred and unscaled.
	var base := Vector2(UIKit.size("stage_width"), UIKit.size("stage_height"))
	_stage.set_anchors_preset(Control.PRESET_CENTER)
	_stage.offset_left = -base.x / 2.0
	_stage.offset_top = -base.y / 2.0
	_stage.offset_right = base.x / 2.0
	_stage.offset_bottom = base.y / 2.0
	add_child(_stage)

	var view_size := Vector2(UIKit.size("town_view_width"), UIKit.size("town_view_height"))
	_view.size = view_size
	_view.clip_contents = true
	_view.gui_input.connect(_on_view_input)
	_view.mouse_exited.connect(_hover.bind({}))
	_stage.add_child(_view)


# Redraws everything that depends on what has been built and what is owned.
func _refresh() -> void:
	_hovered = {}
	_layers = []
	for child in _view.get_children():
		_view.remove_child(child)
		child.queue_free()
	var background := TextureRect.new()
	background.texture = AssetDB.get_texture(ART % [_town_id, "background"])
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.size = _view.size
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.add_child(background)
	for entry: Dictionary in TownRules.standing(_town_id):
		_add_layer(entry)
	_build_panel()


# Everything is placed at its position on the whole screen.
func _build_panel() -> void:
	if _panel != null:
		_stage.remove_child(_panel)
		_panel.queue_free()
	var top := _view.size.y
	# No picture of its own: the Town above must show through.
	var panel := ArtWindow.new("", Vector2(PANEL_SIZE.x, top + PANEL_SIZE.y))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel = panel
	_stage.add_child(panel)
	if panel.picture("ui/town/panel", Vector2(0, top)) == null:
		var plain := Panel.new()
		plain.add_theme_stylebox_override("panel", theme.get_stylebox("panel", "HommPanel"))
		plain.position.y = top
		plain.size = PANEL_SIZE
		panel.add_child(plain)

	panel.picture(ART % [_town_id, "portrait"], PORTRAIT)
	panel.label(TITLE, _town_id.capitalize(), &"HommHeading", HORIZONTAL_ALIGNMENT_LEFT)
	# As in the game, the two icons show the hall and the keep standing now.
	var hall := TownRules.newest_built(_town_id, "village_hall")
	var keep := TownRules.newest_built(_town_id, "fort")
	_hall_button = panel.hotspot(HALL_ICON, UIText.t("%s: build in your Town") % _name_or(hall, UIText.t("Town Hall")), open_hall,
			_level_icon("hall_icon", hall, "village_hall"))
	_fort_button = panel.hotspot(FORT_ICON, UIText.t("%s: your creatures") % _name_or(keep, "Fort"), open_fort,
			_level_icon("fort_icon", keep, "fort"))

	# The Hero and the creatures that ride out with them; no Hero while the Town
	# has none freed. For the mouse only: the Fort tells the same to keyboard and
	# gamepad.
	var rider := run_hero()
	hero_spot = null
	small_spots = {}
	if not rider.is_empty():
		hero_spot = panel.hotspot(HERO_SLOT, HeroData.find(rider)["name"], show_hero.bind(rider),
				"hero/%s/portrait" % rider)
		hero_spot.focus_mode = Control.FOCUS_NONE
		InfoPopup.attach(hero_spot, func() -> Control: return HERO_PICK.hero_card(rider))
	var army := TownRules.creatures(_town_id)
	army_spots = {}
	for i in army.size():
		var rect := Rect2(Vector2(ARMY_LEFT + i * ARMY_STEP, HERO_SLOT.position.y), HERO_SLOT.size)
		var creature := army[i]
		var icon := panel.hotspot(rect, creature.capitalize(), show_creature.bind(creature), "ui/creature_big/" + creature)
		icon.focus_mode = Control.FOCUS_NONE
		army_spots[creature] = icon
		InfoPopup.attach(icon, func() -> Control: return CreatureCard.new(_town_id, creature))
	var dwellings := TownRules.dwellings(_town_id)
	for i in dwellings.size():
		if dwellings[i]["built"]:
			var corner := Vector2(SMALL_LEFT + (i % 4) * SMALL_STEP, SMALL_TOPS[i / 4])
			# Either button brings the creature up: the left
			# its window, the right its card while held.
			var small: String = dwellings[i]["creature"]
			var spot := panel.hotspot(Rect2(corner, SMALL_SLOT), small.capitalize(), show_creature.bind(small),
					"ui/creature_small/" + small)
			spot.focus_mode = Control.FOCUS_NONE
			InfoPopup.attach(spot, func() -> Control: return CreatureCard.new(_town_id, small))
			small_spots[small] = spot
			panel.label(Rect2(corner + GROWTH.position, GROWTH.size),
					"+" + AllyGrowth.text(AllyGrowth.weekly(_town_id, i + 1)))
	panel.label(INCOME, str(roundi(TownRules.standing_total(_town_id, "gold_per_day"))))

	var bar := ResourceDateBar.new(ResourceDateBar.Style.WIDE, true)
	bar.position = RESOURCE_BAR
	panel.add_child(bar)
	_resource_spots.assign(bar.spots)
	_status = panel.status_bar(STATUS)
	_panel_cut(panel, RUN_COVER, RUN.position)
	_panel_cut(panel, LIST_COVER, LIST_COVER_AT + Vector2(0, top))
	panel.label(RUN, "RUN", &"HommHeading")
	var hint := UIText.t("New Game with %s") % HeroData.find(rider)["name"] if not rider.is_empty() \
			else UIText.t("No Hero of this Town yet: choose one")
	_run_button = panel.hotspot(RUN, hint, start_run)

	# Two rows: the buttons, and under them the resources, there for their information.
	var buttons: Array[ChoiceIcon] = [_hall_button, _fort_button, _run_button]
	_link_row(buttons, null, _resource_spots[0])
	_link_row(_resource_spots, _hall_button, null)
	_build_town_list(panel, top)


# A piece of the panel's own art, drawn again at the given place.
func _panel_cut(panel: Control, region: Rect2, at: Vector2) -> void:
	if not AssetDB.has_texture("ui/town/panel"):
		return
	var cut := AtlasTexture.new()
	cut.atlas = AssetDB.get_texture("ui/town/panel")
	cut.region = region
	var piece := TextureRect.new()
	piece.texture = cut
	piece.position = at
	piece.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(piece)


## The creature's window, over the Town.
func show_creature(creature_id: String) -> Control:
	if _window_open() or card_window != null:
		return null
	card_window = CREATURE_WINDOW.new(_town_id, creature_id)
	card_window.tree_exited.connect(func() -> void: card_window = null)
	add_child(card_window)
	return card_window


## The Hero's card as a window, over the Town.
func show_hero(hero_id: String) -> Control:
	if _window_open() or card_window != null:
		return null
	card_window = CardWindow.new(HERO_PICK.hero_card(hero_id))
	card_window.tree_exited.connect(func() -> void: card_window = null)
	add_child(card_window)
	return card_window


# A building's name, or the fallback for none.
func _name_or(building_id: String, fallback: String) -> String:
	return TownRules.building_name(_town_id, building_id) if not building_id.is_empty() else fallback


# The game's picture of the hall or keep standing now; the first one's for the
# first, or until the others are imported.
static func _level_icon(piece: String, standing: String, first: String) -> String:
	var id := "ui/town/%s_%s" % [piece, standing]
	return id if standing != first and AssetDB.has_texture(id) else "ui/town/" + piece


# The first slot's place: where the wheel left it, or else so that the Town
# shown has its neighbors in sight.
func _list_start(ids: Array[String]) -> int:
	var last := maxi(ids.size() - LIST_TOPS.size(), 0)
	if _list_first >= 0:
		return mini(_list_first, last)
	return clampi(ids.find(_town_id) - 1, 0, last)


# As many slots as the panel has; keyboard and gamepad reach the rest by moving
# along it, the mouse by the wheel or the arrows.
func _build_town_list(panel: ArtWindow, top: float) -> void:
	for node in _list_nodes:
		if is_instance_valid(node):
			node.queue_free()
	_list_nodes = []
	_town_spots = {}
	var ids := open_ids()
	if ids.size() < 2:
		return
	var first := _list_start(ids)
	var spots: Array[ChoiceIcon] = []
	for i in mini(ids.size(), LIST_TOPS.size()):
		var id := ids[first + i]
		var rect := Rect2(Vector2(LIST_LEFT, top + LIST_TOPS[i]), LIST_SLOT)
		var spot := panel.hotspot(rect, id.capitalize(), select_town.bind(id), "town/" + id)
		_list_nodes.append(spot)
		if not AssetDB.has_texture("town/" + id):
			_list_nodes.append(panel.label(rect, id.left(3).capitalize()))
		if id == _town_id:
			# The frame stays on the Town shown when the focus moves on.
			spot.set_chosen(true)
			spot.focus_exited.connect(func() -> void: spot.set_chosen(true))
		_town_spots[id] = spot
		spots.append(spot)

	# For the mouse, once there are more Towns than slots: they scroll the list as
	# the wheel does.
	if ids.size() > LIST_TOPS.size():
		for step: int in [-1, 1]:
			var rect := LIST_UP if step < 0 else LIST_DOWN
			rect.position.y += top
			var arrow := panel.hotspot(rect, UIText.t("Scroll up") if step < 0 else UIText.t("Scroll down"),
					scroll_list.bind(step))
			arrow.focus_mode = Control.FOCUS_NONE
			_list_nodes.append(arrow)

	# A column above the exit button, entered from the Fort's right as well.
	for i in spots.size():
		var spot := spots[i]
		spot.focus_neighbor_left = spot.get_path_to(_fort_button)
		spot.focus_neighbor_right = NodePath(".")
		spot.focus_neighbor_top = spot.get_path_to(spots[maxi(i - 1, 0)])
		spot.focus_neighbor_bottom = spot.get_path_to(spots[i + 1] if i + 1 < spots.size() else _run_button)
	_run_button.focus_neighbor_top = _run_button.get_path_to(spots.back())


# Left and right along the row; up and down to the given buttons, or nowhere.
func _link_row(row: Array[ChoiceIcon], above: Control, below: Control) -> void:
	for i in row.size():
		var button := row[i]
		button.focus_neighbor_left = button.get_path_to(row[maxi(i - 1, 0)])
		button.focus_neighbor_right = button.get_path_to(row[mini(i + 1, row.size() - 1)])
		button.focus_neighbor_top = NodePath(".") if above == null else button.get_path_to(above)
		button.focus_neighbor_bottom = NodePath(".") if below == null else button.get_path_to(below)


# A building in the Town picture, animated, with its click shape and outline;
# its name in a box without the art.
func _add_layer(entry: Dictionary) -> void:
	# A horde's picture stands in for its dwelling's.
	var art: String = entry.get("art", entry["id"])
	var id := ART % [_town_id, art]
	var position_in_view := Vector2(entry["x"], entry["y"])
	var layer := {"entry": entry}
	if AssetDB.has_texture(id):
		var sprite := AnimatedSprite2D.new()
		sprite.sprite_frames = AssetDB.get_frames(id)
		sprite.centered = false
		sprite.position = position_in_view
		_view.add_child(sprite)
		sprite.play("idle")
		layer["node"] = sprite
		# The game's own click shape, or the picture where there is none.
		var area := ART % [_town_id, "area/" + art]
		layer["mask"] = AssetDB.get_texture(area).get_image() if AssetDB.has_texture(area) \
				else sprite.sprite_frames.get_frame_texture("idle", 0).get_image()
		var outline_id := ART % [_town_id, "outline/" + art]
		if AssetDB.has_texture(outline_id):
			var outline := Sprite2D.new()
			outline.texture = AssetDB.get_texture(outline_id)
			outline.centered = false
			outline.position = position_in_view
			outline.visible = false
			_view.add_child(outline)
			layer["outline"] = outline
	else:
		# Without imported art each building is its name, where it would stand.
		var box := PanelContainer.new()
		box.theme_type_variation = &"HommPanel"
		box.position = position_in_view
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var name_label := Label.new()
		name_label.text = TownRules.building_name(_town_id, entry["id"])
		box.add_child(name_label)
		_view.add_child(box)
		layer["node"] = box
	_layers.append(layer)


## The frontmost building at a point of the Town picture, or {}.
func building_at(point: Vector2) -> Dictionary:
	for i in range(_layers.size() - 1, -1, -1):
		var layer := _layers[i]
		# Decorations are scenery: the pointer passes through to what is behind.
		if TownRules.building(_town_id, layer["entry"]["id"]).is_empty():
			continue
		var local: Vector2 = point - layer["node"].position
		if layer.has("mask"):
			var mask: Image = layer["mask"]
			# Half-clear pixels are shadow.
			if Rect2(Vector2.ZERO, mask.get_size()).has_point(local) and mask.get_pixelv(Vector2i(local)).a > 0.9:
				return layer
		elif Rect2(Vector2.ZERO, layer["node"].size).has_point(local):
			return layer
	return {}


# Right-click a building for its card; pointing outlines it; a click opens
# what it opens, or its build window.
func _on_view_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.is_action_pressed("info"):
		var pointed := building_at(event.position)
		if not pointed.is_empty():
			InfoPopup.open(_view, InfoCards.building(_town_id, pointed["entry"]["id"]))
	elif event is InputEventMouseMotion:
		_hover(building_at(event.position))
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var layer := building_at(event.position)
		if layer.is_empty():
			return
		AudioDB.play_sfx("sfx/button")
		var id: String = layer["entry"]["id"]
		if id in HALLS:
			open_hall()
		elif id in FORTS:
			open_fort()
		elif MarketRules.opens_market(_town_id, id):
			open_market()
		elif WarMachines.opens_shop(_town_id, id):
			open_blacksmith()
		elif id == TavernGoals.BUILDING and TownRules.status(_town_id, id) == "built":
			open_tavern()
		elif MageGuild.is_guild(id) and TownRules.status(_town_id, id) == "built":
			open_mage_guild()
		elif not TownRules.building(_town_id, id).is_empty():
			pick_building(id)


# Outlines the building pointed at and names it in the status bar.
func _hover(layer: Dictionary) -> void:
	if layer == _hovered:
		return
	if _hovered.has("outline"):
		_hovered["outline"].visible = false
		_hovered["outline"].modulate = Color.WHITE
	_hovered = layer
	if layer.is_empty():
		_status.clear_hint(_view)
		_view.mouse_default_cursor_shape = Control.CURSOR_ARROW
		return
	if layer.has("outline"):
		layer["outline"].visible = true
	var entry: Dictionary = layer["entry"]
	var hint := TownRules.building_name(_town_id, entry["id"])
	if entry.has("creature"):
		hint = "%s: %s" % [hint, String(entry["creature"]).capitalize()]
	_status.show_hint(hint, _view)
	_view.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
