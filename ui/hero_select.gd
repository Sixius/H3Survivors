extends Control
## New Game, laid out as HoMM3's scenario screen with the advanced options open:
## the Town and Hero on the left, what they start with, the goal and the
## difficulty on the right. What the original has and we don't is greyed out.
## Positions are the original's, on its two pictures.

signal closed
signal begin_requested(hero_id: String)
## A Town unlocked with no Hero yet was chosen: its first Hero is to be picked.
signal hero_pick_requested(town_id: String)

const BALANCE_PATH := "res://data/balance.json"
const ARTIFACTS := preload("res://ui/artifacts_screen.gd")
const TAVERN := preload("res://ui/tavern_window.gd")
const BLACKSMITH := preload("res://ui/blacksmith_window.gd")
const MAGE_GUILD := preload("res://ui/mage_guild_window.gd")
const FAVORED_SKILL := preload("res://ui/favored_skill_window.gd")
const BLACKSMITH_ID := "blacksmith"
const NO_GOAL_QUESTION := "No Victory goal is picked in the Tavern. Begin without one?"
const ARTIFACTS_CAPTION := "Artifacts"
## "NEW" in gold (GoldWords).
const ARTIFACTS_NEW := "Artifacts ({NEW})"
const ART := "ui/lobby"
const TAVERN_ART := "ui/map_object/tavern"
## How far the map's Tavern stands over the bonus box, above and below; it is
## moved from there by feel.json new_game.tavern.
const TAVERN_OVER := 7.0
## The right page's Hero, Victory and Loss boxes on its picture (info). feel.json new_game.goal_box_change makes
## the Victory and Loss boxes taller by that much each, the Hero box shorter by
## twice that; the boxes are then painted again from their pictures.
const HERO_BOX := Rect2(17, 124, 338, 147)
const VICTORY_BOX := Rect2(17, 276, 338, 57)
const LOSS_BOX := Rect2(17, 332, 338, 58)
const BOX_MARGIN := 4
## The marble both pages are painted from, plain and as inside their boxes, and
## its pixel in the top left corner of each page's picture (options and info).
const MARBLE := "ui/lobby/marble"
const MARBLE_BOX := "ui/lobby/marble_box"
const OPTIONS_MARBLE_AT := Vector2i(3, 6)
const INFO_MARBLE_AT := Vector2i(95, 251)
## How thick a box's line is: its marble starts inside it.
const BOX_LINE := 2.0
const SIZE := Vector2(763, 585)
const INFO_AT := Vector2(393, 0)
const TITLE := Rect2(55, 20, 334, 22)
const SUBTITLE := Rect2(60, 46, 324, 30)
## Two lines of the small font from the top, line under line, as VCMI places
## them (labelStartingTown, labelStartingHero).
const TOWN_HEADING := Rect2(163, 92, 70, 32)
const HERO_HEADING := Rect2(239, 92, 70, 32)
const ROW_AT := Vector2(54, 122)
const FLAG_AT := Vector2(11, 124)
## The flag's picture, AOFLGBR.DEF's frame.
const FLAG_SIZE := Vector2(39, 39)
const FLAG_HINT := "Your color: click to change it"
## In the player's row: the pictures as VCMI places them (OptionsTab:
## SelectedBox at y 2); the names inside the strips painted under them (36 to 44).
const TOWN_ICON := Rect2(119, 2, 48, 32)
const HERO_ICON := Rect2(195, 2, 48, 32)
const BONUS_ICON := Rect2(271, 2, 48, 32)
const TOWN_NAME := Rect2(107, 33, 72, 13)
const HERO_NAME := Rect2(183, 33, 72, 13)
## The arrows beside the Town and Hero. The bonus box has none: it is the Tavern.
const ARROWS := {"town": [107.0, 168.0], "hero": [183.0, 244.0]}
const ARROW := Vector2(11, 24)
## The turn timer's slider and the empty box beside it, painted on the picture
## under the status line: painted over with the box's marble, so the status line
## has the whole box. From the line between the two (row 548) down.
const TIMER := Rect2(55, 548, 333, 20)
## The end of its line on the box's right edge, drawn over with the edge above it.
const TIMER_EDGE := Rect2(388, 548, 2, 4)
const BARE_EDGE := Rect2(388, 540, 2, 4)
const STATUS := Rect2(55, 529, 334, 39)
const NAME := Rect2(419, 22, 318, 22)
const CLASS := Rect2(419, 46, 318, 18)
const SCENARIOS := Rect2(411, 74, 200, 20)
const RANDOM_MAP := Rect2(411, 99, 200, 20)
## Right of those two, as tall as both: the chosen Hero's Town's Mage Guild.
const MAGE_GUILD_AT := Rect2(616, 74, 130, 45)
const PRIMARY := Rect2(411, 134, 335, 18)
## The Hero's specialty, as HoMM3's Hero screen shows it: its picture, its name
## and what it does (no right-click needed to learn it).
const SPECIALTY_ICON := Rect2(417, 157, 44, 44)
const SPECIALTY_HEADING := Rect2(469, 155, 275, 18)
const SPECIALTY_TEXT := Rect2(469, 172, 275, 34)
const STARTS_CENTRE := Vector2(578, 210)
const START_BOX := Vector2(40, 40)
const START_STEP := 48.0
const SKILLS_LINE := Rect2(411, 253, 335, 18)
## Loaded when needed: it uses this script itself.
const HERO_PICK_PATH := "res://ui/hero_pick.gd"
const VICTORY_HEADING := Rect2(419, 277, 320, 18)
const VICTORY_ICON := Vector2(417, 302)
const VICTORY_TEXT := Rect2(453, 305, 290, 18)
const LOSS_HEADING := Rect2(419, 333, 320, 18)
const LOSS_ICON := Vector2(417, 359)
const LOSS_TEXT := Rect2(453, 362, 290, 18)
## In the painted box under the goals: what the chosen Hero's Town hunts for with its Obelisks.
const HUNT_TEXT := Rect2(411, 399, 335, 20)
const REVEAL_PUZZLE := preload("res://scripts/map_objects/behaviors/reveal_puzzle.gd")
## The hunt line per REVEAL_PUZZLE.hunt_kind, and its hint.
const HUNT_LINES := {
	"grail": ["Grail hunt: Obelisks lead to the buried Grail",
			"Visit Obelisks, read the puzzle map and dig ({dig}) for the Grail. Win the run to take it home"],
	"artifacts": ["Artifact hunt: Obelisks lead to buried artifacts",
			"This Town has its Grail building, so its Heroes hunt for a hoard of artifacts, one rare at least, buried where the Grail would lie"],
	"": ["No hunt: a Grail waits to be built in the Town",
			"Build this Town's Grail building to start the Artifact hunt"],
}
## The hunt line while Options' Grail hunt is off.
const HUNT_OFF: Array[String] = ["No hunt: the Grail hunt is off in Options",
		"Switch on Grail hunt under Options, Adventure, for Obelisks and the dig"]
const DIFFICULTY_HEADING := Rect2(493, 428, 179, 18)
const DIFFICULTY_NAME := Rect2(411, 464, 92, 18)
const DIFFICULTY_AT := Vector2(503, 450)
const DIFFICULTY_BOX := Vector2(30, 46)
const DIFFICULTY_STEP := 32.0
## Right of the Impossible piece, on the empty end of its strip: Impossible+'s
## raise and lower buttons, and its tier.
const PLUS_UP := Rect2(665, 451, 24, 20)
const PLUS_DOWN := Rect2(665, 474, 24, 20)
const PLUS_TIER := Rect2(692, 450, 52, 46)
## SaveData's id for the one-time notice that Impossible+ is unlocked.
const PLUS_NOTICE := "impossible_plus"
## The empty stretch of the left panel above the status line, where the chosen
## difficulty's changes are written; its top is feel.json new_game.difficulty_text_y.
const DIFFICULTY_TEXT := Rect2(63, 340, 316, 170)
## The inside of that box's bottom border on the picture.
const DIFFICULTY_BOTTOM := 518.0
## The highest that text may start when it is too long for its box (a long
## Impossible+ list): just below the Secondary Hero's cosmetic line.
const DIFFICULTY_TOP_MOST := 272.0
## Over Begin and Back, and as wide: the game's two buttons here are 200 and 128.
const ADVANCED := Rect2(411, 504, 166, 20)
const MORE := Rect2(581, 504, 166, 20)
## The wide button's arrow, kept unsquashed at its left end.
const ARROW_WIDTH := 22.0
const BEGIN := Rect2(411, 529, 166, 40)
## Ultimate Heroes: the Secondary Hero's row under the player's, its title where
## the player's name would be, and the tick box under it.
const SECONDARY_ROW_AT := Vector2(54, 180)
## The player row's three boxes left of the Town (name, who plays, handicap in
## HoMM3), on its picture: the Secondary row has one tall box there instead,
## the name box's picture stretched down over the other two.
const SECONDARY_TITLE := Rect2(4, 1, 100, 47)
const NAME_BOX := Rect2(4, 1, 100, 19)
const NAME_BOX_MARGIN := 3
## What the Secondary box shows for None: the starting bonus's random picture.
const NONE_ART := ART + "/bonus_random"
## The tick box lined up with the row's left edge, its words centred on it.
const JOINS_AT := Vector2(58, 235)
const JOINS_BOX := Vector2(32, 24)
const JOINS_TEXT := Rect2(96, 235, 286, 24)
## The Secondary row's choice with New Game's random Hero.
const RANDOM_SECONDARY := "Random"
## The Hero box's name and picture with random_hero, as the pick window's Random place.
const RANDOM := "Random"
const RANDOM_ART := "ui/lobby/random_hero"
const RANDOM_SECONDARY_INFO := "A Hero of the other kind from the drawn Hero's Town joins, drawn when the run begins."
const JOINS_LINE := "This Hero joins the run (cosmetic choice)"
const JOINS_INFO := "Ticked, the Secondary Hero rides beside your Hero through the run. Only for show: they never fight and are never hit."
const BACK := Rect2(581, 529, 166, 40)
## The war machines ticked "Show in New Game" at a Blacksmith: a heading,
## then their pictures in a row centred on the page, step apart, each with a
## tick when bought for the next run and a cross when not.
const MACHINES_HEADING := Rect2(55, 268, 334, 20)
const MACHINES_TOP := 292.0
const MACHINES_MIDDLE := 222.0
const MACHINES_STEP := 60.0
const MACHINE_BOX := Vector2(44, 44)
## The highest the difficulty's text may start with that row shown.
const DIFFICULTY_UNDER_MACHINES := 340.0
## With Random the right page's Hero box holds the dice and two lines, down its middle.
const RANDOM_PICTURE := Vector2(554, 172)
const RANDOM_HEADING := Rect2(411, 210, 335, 18)
const RANDOM_TEXT := Rect2(411, 228, 335, 18)

var selected_id := ""
## Set at the Tavern: Begin starts the run with a random Hero of the chosen
## Hero's Town. Kept while New Game is open.
var random_hero := false
## For tests.
var picker: LobbyPicker
var town_spot: ChoiceIcon
var hero_spot: ChoiceIcon
var start_spots: Array[ChoiceIcon] = []
## The chosen Hero's specialty: its picture, and the line on what it does.
var specialty_spot: ChoiceIcon
var specialty_text: Label
var difficulty_spots: Dictionary[String, ChoiceIcon] = {}
## Impossible+: the tier, and the buttons that raise and lower it.
var plus_label: Label
## The one-time notice that Impossible+ is unlocked, while it is open.
var plus_notice: HommDialog
## The one-time notice that Ultimate took the Grail buildings away, while it is open.
var crumbled_notice: HommDialog
## Asks whether to begin with no Tavern goal picked, while open (_begin).
var goal_question: HommDialog
var plus_up: HommButton
var plus_down: HommButton
var begin_button: HommButton
var back_button: HommButton
var artifacts_button: HommButton
## In the places of the game's Show Available Scenarios and Random Map: the
## chosen Hero's Town's Tavern and Blacksmith, greyed out until built there.
var tavern_button: HommButton
## The starting bonus box: the Town's Tavern with a tick if built, a cross if not.
var tavern_spot: ChoiceIcon
var tavern_mark: TavernMark
var blacksmith_button: HommButton
## War machine id -> its picture on the left page, hidden unless ticked to show
## there; pressed, it is bought for the next run or the buy undone.
var machine_spots: Dictionary[String, ChoiceIcon] = {}
var _machine_marks: Dictionary[String, TavernMark] = {}
var _machines_heading: Label
## The chosen Hero's Town's Mage Guild, greyed out until built there.
var mage_guild_button: HommButton
## In the place of the game's More Options: the secondary skill the chosen
## Hero's Town favors, greyed out until its Mage Guild has researched it.
var favored_button: HommButton
## What the chosen Hero's Town hunts for: the Grail, artifacts or nothing.
var hunt_label: Label
## The player's flag, which changes their colour.
var flag_button: HommButton
## Ultimate Heroes, once unlocked (else null): the Secondary Hero's box, the
## Town's beside it, the tick box saying whether they join the run, and the
## pick window while open.
var secondary_spot: ChoiceIcon
var secondary_town: TextureRect
var joins_spot: ChoiceIcon
var joins_mark: TextureRect
var secondary_picker: LobbyPicker
## The Secondary Hero chosen for the chosen Hero; "" for none.
var secondary_id := ""
var _secondary_name: Label
## With random_hero: whether a random Secondary Hero joins. Set from the last
## run each time random_hero is switched on: random if it had a Secondary Hero.
var random_secondary := false
var _was_random := false
var _autobought := false
var _secondary_arrows: Array[HommButton] = []

## The Heroes that can be picked: freed or never locked, of a Town unlocked.
var _heroes: Array = []
## Ids of those still to be freed from a Prison, in the Towns unlocked.
var _locked: Array = []
## Ids of the Towns with Heroes that are not unlocked yet.
var _locked_towns: Array = []
## Ids of the Towns unlocked whose first Hero is still to be picked. One whose
## Heroes all left by Town Portal is closed until one belongs to it again.
var new_towns: Array = []
var _towns: Array = []
## {class id: [{id, name}]}, as the game lists its Heroes; {} without an import.
var _roster: Dictionary = {}
var _window: ArtWindow
## What changes with the chosen Hero.
var _detail: ArtWindow
var _arrows: Dictionary[String, Array] = {}
var _victory_text: Label
## The Blacksmith's shop while open (the shop has no Escape of its own).
var _shop: Control
## feel.json new_game: where the mini Tavern, the difficulty text and the goal boxes go.
var _layout: Dictionary = {}


# Sorts the Heroes and Towns into open, locked and new, builds both pages, and
# picks the Hero of the last run begun; then the one-time notices.
func _ready() -> void:
	theme = UIKit.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_heroes = HeroData.unlocked().filter(func(hero: Dictionary) -> bool:
		return HeroData.is_town_unlocked(hero["town"]))
	for hero: Dictionary in HeroData.all():
		if not HeroData.is_town_unlocked(hero["town"]):
			# A Town not yet in the game stays grey with no lock, its Heroes ready or not.
			if not hero["town"] in _locked_towns and hero["town"] in TownUnlocks.unlockable():
				_locked_towns.append(hero["town"])
		elif not HeroData.is_unlocked(hero):
			_locked.append(hero["id"])
	new_towns = SaveData.towns_unlocked().filter(func(id: String) -> bool:
		return id in HeroData.starting_towns() and _playable_of(id).is_empty() and not HeroData.was_left(id))
	_towns = ContentFilter.towns()
	_roster = AssetDB.get_texts("text/heroes")
	_layout = JsonFile.feel("new_game")
	# The war machines ticked for autobuy, before the row that shows them is built.
	# Once a visit: a new colour builds the screen again (next_player_color).
	if not _autobought:
		WarMachines.autobuy()
		_autobought = true
	add_backdrop(self)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	_window = ArtWindow.new(ART + "/options", SIZE)
	center.add_child(_window)
	_window.picture(ART + "/info", INFO_AT)
	_repaint_goal_boxes()
	_detail = ArtWindow.new("", SIZE)
	_detail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_options()
	_window.add_child(_detail)
	_build_goal()
	_build_difficulties()
	_build_buttons()
	# A long hint takes a second line in the box's height.
	_window.status_bar(STATUS).wrap_lines()

	if _heroes.is_empty():
		begin_button.set_enabled(false)
		back_button.grab_focus()
	else:
		# The Hero of the last run begun, while they can still be played.
		var first := String(_heroes[0]["id"])
		if _heroes.any(func(hero: Dictionary) -> bool: return hero["id"] == Settings.last_hero):
			first = Settings.last_hero
			random_hero = Settings.last_hero_random
		select(first)
		begin_button.grab_focus()
	_announce_impossible_plus()
	_tell_crumbled()


## The player's next colour (Settings.player_color, after the last the first):
## the screen is built again in it, keeping the chosen Hero.
func next_player_color() -> void:
	Settings.set("player_color", (Settings.player_color + 1) % Settings.PLAYER_COLORS.size())
	var keep := selected_id
	var kept_random := random_hero
	var kept_secondary := random_secondary
	for child in get_children():
		remove_child(child)
		child.queue_free()
	for held: Array in [_heroes, _locked, _locked_towns, new_towns, start_spots]:
		held.clear()
	difficulty_spots.clear()
	_arrows.clear()
	_ready()
	random_hero = kept_random
	if not keep.is_empty() and _heroes.any(func(hero: Dictionary) -> bool: return hero["id"] == keep):
		select(keep)
		# Not chosen afresh, as switching Random on would.
		random_secondary = kept_secondary
		_show_secondary()
	flag_button.grab_focus()


# A save from before Ultimate lost its Grail buildings as it was carried over.
# The first screen to open after says so, once (the Town screen does the same).
func _tell_crumbled() -> void:
	if not SaveData.grails_crumbled():
		return
	crumbled_notice = HommDialog.new("", UIText.t(Ultimate.CRUMBLED), false)
	crumbled_notice.confirmed.connect(SaveData.mark_grails_crumbled_told)
	crumbled_notice.cancelled.connect(SaveData.mark_grails_crumbled_told)
	crumbled_notice.tree_exited.connect(func() -> void: crumbled_notice = null)
	add_child(crumbled_notice)


# The first time New Game opens after a Victory on Impossible, it says that
# Impossible+ is unlocked and where to find it; never again after (SaveData's
# notices). plus_notice holds the box while it is open.
func _announce_impossible_plus() -> void:
	if plus_up == null or not Settings.impossible_plus_unlocked() or SaveData.notice_seen(PLUS_NOTICE):
		return
	SaveData.mark_notice_seen(PLUS_NOTICE)
	plus_notice = HommDialog.new(UIText.t("Impossible+ unlocked"), UIText.t("You have won on Impossible. Impossible+ is now open: ")
			+ UIText.t("choose Impossible, then raise it with + for more creatures and a little more Gold, up to +%d. ")
			% Settings.impossible_plus_open()
			+ UIText.t("A Victory on a tier opens %d tiers above it.") % _plus_open_above(), false)
	add_child(plus_notice)


# How many Impossible+ tiers a Victory opens above the one won (plus.open_above).
static func _plus_open_above() -> int:
	var blocks: Variant = JsonFile.cached_field(BALANCE_PATH, "difficulties")
	if not blocks is Dictionary or not blocks.get("impossible") is Dictionary:
		return 0
	return int(blocks["impossible"].get("plus", {}).get("open_above", 0))


## Picks a Hero: the right page, the Town's buttons, the Secondary row and the
## war machines follow.
func select(hero_id: String) -> void:
	selected_id = hero_id
	for hero: Dictionary in _heroes:
		if hero["id"] == hero_id:
			_show_detail(hero)
	if tavern_button != null:
		_show_town_buttons()
	if _victory_text != null:
		_show_goal()
	_show_secondary()
	_show_war_machines()


## Picks a Hero by name: unlike select(), it leaves Random.
func pick_hero(hero_id: String) -> void:
	random_hero = false
	select(hero_id)


## Ultimate Heroes: the Heroes who may join the chosen Hero, as ids.
func secondary_choices() -> Array:
	if random_hero:
		return [RANDOM_SECONDARY]
	return SecondaryHero.choices(HeroData.find(selected_id)).map(func(hero: Dictionary) -> String:
		return hero["id"])


## Chooses the Secondary Hero for the chosen Hero ("" for none), and saves it.
## With random_hero, RANDOM_SECONDARY or "" only, kept while New Game is open.
func choose_secondary(hero_id: String) -> void:
	if random_hero:
		random_secondary = hero_id == RANDOM_SECONDARY
	else:
		SaveData.set_secondary_hero(selected_id, hero_id)
		_show_detail(HeroData.find(selected_id))
	_show_secondary()


## Ticks or clears "This hero joins the run", and saves it.
func toggle_joins() -> void:
	SaveData.set_secondary_hero_joins(not SaveData.secondary_hero_joins())
	_show_secondary()


## The pick window for the Secondary Hero: the chosen Hero's Town only, its
## Heroes of the other kind, those still in Prisons greyed with a lock.
func open_secondary_picker() -> void:
	if random_hero:
		_step_secondary(1)
		return
	var hero := HeroData.find(selected_id)
	var town_id: String = hero["town"]
	var choices := secondary_choices()
	var others := _counter_roster(town_id)
	var locked: Array = others.map(func(entry: Dictionary) -> String: return entry["id"]).filter(
			func(id: String) -> bool: return id in _locked)
	secondary_picker = LobbyPicker.new(_towns.filter(func(town: Dictionary) -> bool: return town["id"] == town_id),
			_counter_roster, choices, locked)
	secondary_picker.offers_none = true
	secondary_picker.hero_chosen.connect(choose_secondary)
	add_child(secondary_picker)
	secondary_picker.show_choice(town_id, secondary_id)


# The Town's Heroes of the other kind than the chosen Hero, as town_roster gives them.
func _counter_roster(town_id: String) -> Array:
	var kind := SecondaryHero.kind_of(HeroData.find(selected_id))
	var other_classes: Array = []
	for town: Dictionary in ContentFilter.towns():
		for each: String in ["might", "magic"]:
			var title: Variant = town["hero_classes"].get(each)
			if each != kind and title is String:
				other_classes.append(title.to_lower().replace(" ", "_"))
	var ids_of_kind: Array = []
	for key: String in other_classes:
		ids_of_kind.append_array(_roster.get(key, []).map(func(entry: Dictionary) -> String: return entry["id"]))
	return town_roster(town_id, _roster).filter(func(entry: Dictionary) -> bool:
		var data := HeroData.all().filter(func(hero: Dictionary) -> bool: return hero["id"] == entry["id"])
		if not data.is_empty():
			var other := SecondaryHero.kind_of(data[0])
			return not other.is_empty() and other != kind
		return entry["id"] in ids_of_kind)


# Ultimate Heroes: a second row like the player's, for the Secondary Hero, and
# the tick box under it. Not there until Ultimate Heroes is unlocked.
func _build_secondary() -> void:
	_window.picture(ART + "/player_row", SECONDARY_ROW_AT)
	_one_tall_box()
	_wrapped(_window.label(_in_secondary(SECONDARY_TITLE), UIText.t("Secondary\nHero")))
	secondary_town = TextureRect.new()
	secondary_town.mouse_filter = Control.MOUSE_FILTER_IGNORE
	secondary_town.position = _in_secondary(TOWN_ICON).position
	secondary_town.size = TOWN_ICON.size
	_window.add_child(secondary_town)
	secondary_spot = _window.hotspot(_in_secondary(HERO_ICON), UIText.t("Choose the Secondary Hero"),
			open_secondary_picker)
	var picture := TextureRect.new()
	picture.name = "picture"
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	secondary_spot.add_child(picture)
	secondary_spot.move_child(picture, 0)
	var blank := _none_box()
	blank.name = "blank"
	secondary_spot.add_child(blank)
	secondary_spot.move_child(blank, 0)
	InfoPopup.attach(secondary_spot, _secondary_card)
	_secondary_name = _window.label(_in_secondary(HERO_NAME), "")
	_secondary_arrows.clear()
	for i in 2:
		var side: String = "left" if i == 0 else "right"
		var rect := _in_secondary(Rect2(Vector2(ARROWS["hero"][i], 5), ARROW))
		var arrow := _window.image_button("%s/%s" % [ART, side], "<" if i == 0 else ">", rect,
				UIText.t("Previous Secondary Hero") if i == 0 else UIText.t("Next Secondary Hero"))
		arrow.pressed.connect(_step_secondary.bind(-1 if i == 0 else 1))
		_secondary_arrows.append(arrow)
	joins_mark = TextureRect.new()
	joins_mark.position = JOINS_AT
	joins_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_window.add_child(joins_mark)
	joins_mark.size = JOINS_BOX
	joins_mark.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	_window.label(JOINS_TEXT, UIText.t(JOINS_LINE), &"HommOutlinedLabel", HORIZONTAL_ALIGNMENT_LEFT)
	joins_spot = _window.hotspot(Rect2(JOINS_AT, Vector2(JOINS_TEXT.end.x - JOINS_AT.x, JOINS_TEXT.size.y)),
			UIText.t(JOINS_LINE), toggle_joins)
	InfoPopup.attach(joins_spot, func() -> Control:
		return InfoCards.card(UIText.t(JOINS_LINE), null, [UIText.t(JOINS_INFO)]))


# Over the row picture's name box and the two boxes under it: the name box alone,
# stretched down, its marble tiled.
func _one_tall_box() -> void:
	_window.add_child(_piece_of(ART + "/player_row", NAME_BOX, _in_secondary(SECONDARY_TITLE), NAME_BOX_MARGIN))


# A rect given from the Secondary row's corner, on the window.
func _in_secondary(rect: Rect2) -> Rect2:
	return Rect2(SECONDARY_ROW_AT + rect.position, rect.size)


# The arrows beside the Secondary Hero: through the choices, and none.
func _step_secondary(by: int) -> void:
	var ids: Array = [""] + secondary_choices()
	choose_secondary(ids[posmod(ids.find(secondary_id) + by, ids.size())])


# The Secondary row as it is now: the Town, the Hero (or None), the arrows and
# the tick box.
func _show_secondary() -> void:
	if secondary_spot == null:
		return
	if random_hero and not _was_random:
		random_secondary = SecondaryHero.last_run_had_one()
	_was_random = random_hero
	var choices := secondary_choices()
	if random_hero:
		_show_random_secondary()
		return
	secondary_id = SaveData.secondary_hero(selected_id)
	if not secondary_id in choices:
		secondary_id = ""
	var town_art := "%s/town/%s" % [ART, _town_of(selected_id)]
	secondary_town.texture = AssetDB.get_texture(town_art) if AssetDB.has_texture(town_art) else null
	var title := UIText.t("None")
	if not secondary_id.is_empty():
		title = String(HeroData.find(secondary_id).get("name", ""))
	# With none, the box stays empty: the name under it says so.
	_set_row(secondary_spot, "hero/%s/portrait_small" % secondary_id if not secondary_id.is_empty() else "", "")
	_show_blank()
	_secondary_name.text = title
	secondary_spot.hint = UIText.t("Choose the Secondary Hero") if not choices.is_empty() \
			else UIText.t("No Hero of the other kind freed in this Town yet")
	for arrow: HommButton in _secondary_arrows:
		if choices.is_empty():
			_unused(arrow)
		else:
			arrow.set_enabled(true)
			arrow.modulate = Color.WHITE
	_show_joins()


# With random_hero: Random or None in the Secondary row.
func _show_random_secondary() -> void:
	secondary_id = RANDOM_SECONDARY if random_secondary else ""
	_set_row(secondary_spot, RANDOM_ART if random_secondary else "", "")
	_show_blank()
	_secondary_name.text = UIText.t(RANDOM_SECONDARY) if random_secondary else UIText.t("None")
	secondary_spot.hint = UIText.t("Random or no Secondary Hero")
	for arrow: HommButton in _secondary_arrows:
		arrow.set_enabled(true)
		arrow.modulate = Color.WHITE
	_show_joins()


# What the Secondary box shows for None: NONE_ART, the box's size.
func _none_box() -> Control:
	var box := TextureRect.new()
	box.texture = AssetDB.get_texture(NONE_ART) if AssetDB.has_texture(NONE_ART) else null
	box.size = HERO_ICON.size
	box.stretch_mode = TextureRect.STRETCH_SCALE
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return box


# The None picture shows while the box has no Hero's.
func _show_blank() -> void:
	(secondary_spot.get_node("blank") as Control).visible = \
			(secondary_spot.get_node("picture") as TextureRect).texture == null


# The tick box, ticked or not.
func _show_joins() -> void:
	var mark := "ui/check_on" if SaveData.secondary_hero_joins() else "ui/check_off"
	joins_mark.texture = AssetDB.get_texture(mark) if AssetDB.has_texture(mark) else null


# The card on right-click: the two Heroes together, or what Random does.
func _secondary_card() -> Control:
	if secondary_id.is_empty():
		return null
	if secondary_id == RANDOM_SECONDARY:
		return InfoCards.card(UIText.t(RANDOM_SECONDARY), AssetDB.get_texture(RANDOM_ART),
				[UIText.t(RANDOM_SECONDARY_INFO)])
	return load(HERO_PICK_PATH).pair_card(selected_id, secondary_id)


## Open the pick window for the Town and Hero.
func open_picker() -> void:
	picker = LobbyPicker.new(_towns, heroes_of, _heroes.map(func(hero: Dictionary) -> String: return hero["id"]),
			_locked, _locked_towns, new_towns)
	picker.town_chosen.connect(func(town_id: String) -> void:
		_select_town(town_id)
		picker.show_choice(town_id, "" if random_hero else selected_id))
	picker.offers_random = true
	picker.random_on = random_hero
	picker.hero_chosen.connect(pick_hero)
	picker.random_chosen.connect(func() -> void:
		random_hero = true
		select(selected_id))
	add_child(picker)
	picker.show_choice(_town_of(selected_id), "" if random_hero else selected_id)


## The Town's Heroes as [{id, name}]: all the game has, or only ours without an import.
func heroes_of(town_id: String) -> Array:
	return town_roster(town_id, _roster)


## As heroes_of, from the game's Hero lists (AssetDB's "text/heroes").
static func town_roster(town_id: String, roster: Dictionary = AssetDB.get_texts("text/heroes")) -> Array:
	var found: Array = []
	for town: Dictionary in ContentFilter.towns():
		if town["id"] == town_id:
			for kind: String in ["might", "magic"]:
				var title: String = town["hero_classes"][kind] if town["hero_classes"][kind] != null else ""
				found.append_array(roster.get(title.to_lower().replace(" ", "_"), []))
	if found.is_empty():
		return HeroData.all().filter(func(hero: Dictionary) -> bool: return hero["town"] == town_id)
	# Heroes moved by the Ultimate Town Portal: gone from the Town they left,
	# and after the others in the Town they rode to.
	found = found.filter(func(hero: Dictionary) -> bool:
		var moved := SaveData.hero_town(String(hero["id"]))
		return moved.is_empty() or moved == town_id)
	for hero: Dictionary in HeroData.all():
		if hero["town"] == town_id and HeroData.home_town(hero) != town_id:
			found.append({"id": hero["id"], "name": hero["name"]})
	return found


# Escape closes the shop or guild open over New Game, or else New Game.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if is_instance_valid(_shop):
			_shop.closed.emit()
		else:
			closed.emit()


# The Heroes of a Town that can be picked.
func _playable_of(town_id: String) -> Array:
	return _heroes.filter(func(hero: Dictionary) -> bool: return hero["town"] == town_id)


# A pickable Hero's Town, "" for one not pickable.
func _town_of(hero_id: String) -> String:
	for hero: Dictionary in _heroes:
		if hero["id"] == hero_id:
			return hero["town"]
	return ""


# A Town picked: a new one asks for its first Hero; another picks its first
# Hero unless the chosen one is of it.
func _select_town(town_id: String) -> void:
	if town_id in new_towns:
		if is_instance_valid(picker):
			picker.close()
		hero_pick_requested.emit(town_id)
		return
	var own := _playable_of(town_id)
	if not own.is_empty() and _town_of(selected_id) != town_id:
		select(own[0]["id"])


## The plain colour round the main menu's art, over the whole view: for a window
## wider than that art, or shown before any art is imported.
static func add_border(screen: Control) -> void:
	var border := ColorRect.new()
	border.color = UIKit.theme().get_color("menu_border", "UIKit")
	border.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.add_child(border)


## The main menu's art behind a screen, at the size and place it has there.
static func add_backdrop(screen: Control) -> void:
	add_border(screen)
	var backdrop := TextureRect.new()
	backdrop.texture = AssetDB.get_texture("ui/main_menu_bg")
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var stage := Vector2(UIKit.size("stage_width"), UIKit.size("stage_height"))
	backdrop.set_anchors_preset(Control.PRESET_CENTER)
	backdrop.offset_left = -stage.x / 2.0
	backdrop.offset_top = -stage.y / 2.0
	backdrop.offset_right = stage.x / 2.0
	backdrop.offset_bottom = stage.y / 2.0
	screen.add_child(backdrop)


# The left page: the one player's row, and the bonus and timer we don't have.
func _build_options() -> void:
	_window.label(TITLE, UIText.t("Advanced Options"), &"HommTitle")
	_wrapped(_window.label(SUBTITLE, UIText.t("Select your starting Town and Hero.")))
	_heading(TOWN_HEADING, "Starting\nTown")
	_heading(HERO_HEADING, "Starting\nHero")
	_window.picture(ART + "/player_row", ROW_AT)
	# The player's flag picks their colour, as in VCMI's scenario options (was in Options): each press the next of HoMM3's eight.
	flag_button = _window.image_button(ART + "/flag", Settings.PLAYER_COLORS[Settings.player_color],
			Rect2(FLAG_AT, FLAG_SIZE), UIText.t(FLAG_HINT))
	flag_button.pressed.connect(next_player_color)

	town_spot = _row_spot(TOWN_ICON, UIText.t("Choose the Town and Hero"))
	hero_spot = _row_spot(HERO_ICON, UIText.t("Choose the Town and Hero"))
	# The bonus box shows whether the Hero's Town has a Tavern, which gives the run's goals.
	tavern_spot = _window.hotspot(_in_row(BONUS_ICON), "", func() -> void: open_tavern())
	tavern_spot.focus_mode = Control.FOCUS_NONE
	var tavern := TextureRect.new()
	tavern.name = "tavern"
	tavern.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tavern.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tavern.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tavern.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tavern_spot.add_child(tavern)
	tavern_mark = TavernMark.new()
	tavern_mark.position = BONUS_ICON.size - TavernMark.SIZE
	tavern_mark.size = TavernMark.SIZE
	tavern_spot.add_child(tavern_mark)

	for kind: String in ARROWS:
		var pair: Array = []
		for i in 2:
			var side: String = "left" if i == 0 else "right"
			var rect := _in_row(Rect2(Vector2(ARROWS[kind][i], 5), ARROW))
			var arrow := _window.image_button("%s/%s" % [ART, side], "<" if i == 0 else ">", rect,
					"%s %s" % ["Previous" if i == 0 else "Next", kind])
			arrow.pressed.connect(_step.bind(kind, -1 if i == 0 else 1))
			pair.append(arrow)
		_arrows[kind] = pair

	if SecondaryHero.is_open():
		_build_secondary()
	_build_war_machines()

	_window.add_child(_marble(MARBLE_BOX, TIMER, OPTIONS_MARBLE_AT))
	_window.add_child(_piece_of(ART + "/options", BARE_EDGE, TIMER_EDGE))


# A picture with its tick or cross for each war machine sold; _show_war_machines
# places those shown.
func _build_war_machines() -> void:
	_machines_heading = _window.label(MACHINES_HEADING, UIText.t("War Machines for the next run"))
	for entry: Dictionary in WarMachines.sold():
		var id: String = entry["id"]
		var spot := _window.hotspot(Rect2(Vector2.ZERO, MACHINE_BOX), "", _press_war_machine.bind(id), "artifact/" + id)
		InfoPopup.attach(spot, InfoCards.war_machine.bind(id))
		var mark := TavernMark.new()
		mark.position = MACHINE_BOX - TavernMark.SIZE
		mark.size = TavernMark.SIZE
		spot.add_child(mark)
		machine_spots[id] = spot
		_machine_marks[id] = mark


# A war machine pressed in the New Game row: the Blacksmith opens with it picked;
# without one in the Town (a machine bought elsewhere), its buy is undone.
func _press_war_machine(id: String) -> void:
	if open_blacksmith(id) == null:
		toggle_war_machine(id)
		# Its box goes with the buy.
		UIKit.refocus(self, machine_spots.values() + [begin_button])


## Buys the war machine for the next run, at the chosen Hero's Town's
## Blacksmith, or undoes its buy, giving back all it cost. False if neither.
func toggle_war_machine(id: String) -> bool:
	var done := false
	if id in SaveData.war_machines():
		done = WarMachines.undo(id)
	elif WarMachines.opens_shop(_town_of(selected_id), BLACKSMITH_ID):
		done = WarMachines.buy(id)
		if done:
			AudioDB.play_sfx("sfx/build")
	_show_war_machines()
	return done


# The war machines ticked to show, in a centred row, each saying what pressing
# it does.
func _show_war_machines() -> void:
	if _machines_heading == null:
		return
	var town_id := _town_of(selected_id)
	var has_shop := not town_id.is_empty() and WarMachines.opens_shop(town_id, BLACKSMITH_ID)
	var bought := SaveData.war_machines()
	# Without a Blacksmith in the chosen Hero's Town the row shows only what is
	# bought already; the tick boxes stay as they are for every Town.
	var shown := WarMachines.in_new_run().filter(func(id: String) -> bool: return has_shop or id in bought)
	_machines_heading.visible = not shown.is_empty()
	for id: String in machine_spots:
		var spot := machine_spots[id]
		spot.visible = id in shown
		if not spot.visible:
			continue
		var middle := MACHINES_MIDDLE + (shown.find(id) - (shown.size() - 1) / 2.0) * MACHINES_STEP
		spot.position = Vector2(roundf(middle - MACHINE_BOX.x / 2.0), MACHINES_TOP)
		_machine_marks[id].built = id in bought
		var entry := WarMachines.find(id)
		var cost := _cost_text(entry["cost"])
		if not has_shop:
			spot.hint = UIText.t("%s: bought. Click to undo and get back %s") % [entry["name"], cost]
		elif id in bought:
			spot.hint = UIText.t("%s: bought. Undo in the Blacksmith gives back %s") % [entry["name"], cost]
		elif WarMachines.status(id) == "unaffordable":
			spot.hint = UIText.t("%s: costs %s, more than you have. Click for the Blacksmith") % [entry["name"], cost]
		else:
			spot.hint = UIText.t("%s: buy it in the Blacksmith for %s") % [entry["name"], cost]
	# Its text makes room for the row.
	if not difficulty_spots.is_empty():
		_show_difficulty()


# "2500 Gold", then other resources' amounts and names.
func _cost_text(cost: Dictionary) -> String:
	var parts: Array[String] = []
	for resource: String in TownRules.RESOURCES:
		if cost.has(resource):
			parts.append("%d %s" % [int(cost[resource]), resource.capitalize()])
	return ", ".join(parts)


# Marble over a rect of a page's picture, running on from the marble round it;
# an empty Control without the art. page_at: the page's marble at its corner.
func _marble(id: String, rect: Rect2, page_at: Vector2i) -> Control:
	return UIKit.tiled(id, rect, page_at + Vector2i(rect.position)) if AssetDB.has_texture(id) else Control.new()


# A part of a picture stretched over a rect of the window; an empty Control without the art.
func _piece_of(art: String, part: Rect2, rect: Rect2, margin := 0) -> Control:
	if not AssetDB.has_texture(art):
		return Control.new()
	var region := AtlasTexture.new()
	region.atlas = AssetDB.get_texture(art)
	region.region = part
	var piece := NinePatchRect.new()
	piece.texture = region
	for side: Side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		piece.set_patch_margin(side, margin)
	piece.axis_stretch_horizontal = NinePatchRect.AXIS_STRETCH_MODE_TILE_FIT
	piece.axis_stretch_vertical = NinePatchRect.AXIS_STRETCH_MODE_TILE_FIT
	piece.mouse_filter = Control.MOUSE_FILTER_IGNORE
	piece.position = rect.position
	piece.size = rect.size
	return piece


# A rect given from the player row's corner, on the window.
func _in_row(rect: Rect2) -> Rect2:
	return Rect2(ROW_AT + rect.position, rect.size)


# Its picture is set with the Hero.
func _row_spot(rect: Rect2, hint: String) -> ChoiceIcon:
	var spot := _window.hotspot(_in_row(rect), hint, open_picker)
	var picture := TextureRect.new()
	picture.name = "picture"
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spot.add_child(picture)
	spot.move_child(picture, 0)
	return spot


# The arrows beside the Town and Hero.
func _step(kind: String, by: int) -> void:
	if kind == "town":
		var towns: Array = _towns.map(func(town: Dictionary) -> String: return town["id"]).filter(
				func(id: String) -> bool: return not _playable_of(id).is_empty())
		_select_town(towns[posmod(towns.find(_town_of(selected_id)) + by, towns.size())])
	elif kind == "hero":
		var ids: Array = _playable_of(_town_of(selected_id)).map(
				func(hero: Dictionary) -> String: return hero["id"])
		# From Random, on to a Hero.
		pick_hero(ids[posmod(ids.find(selected_id) + by, ids.size())])


# How a run is won and lost.
func _build_goal() -> void:
	# Each box's top moves with goal_box_change; its picture and line sit in the
	# middle of the room under the heading.
	var change := _goal_change()
	var victory_top := Vector2(0, -2 * change)
	var victory_middle := Vector2(0, -1.5 * change)
	var loss_top := Vector2(0, -change)
	var loss_middle := Vector2(0, -0.5 * change)
	_heading(Rect2(VICTORY_HEADING.position + victory_top, VICTORY_HEADING.size),
			UIText.t("Victory Condition:"), HORIZONTAL_ALIGNMENT_LEFT)
	_window.picture(ART + "/victory", (VICTORY_ICON + victory_middle).round())
	# A goal chosen in a Tavern replaces surviving or joins it.
	_victory_text = _window.label(Rect2((VICTORY_TEXT.position + victory_middle).round(), VICTORY_TEXT.size), "",
			&"HommOutlinedLabel", HORIZONTAL_ALIGNMENT_LEFT)
	_victory_text.clip_text = true
	_show_goal()
	_heading(Rect2(LOSS_HEADING.position + loss_top, LOSS_HEADING.size), UIText.t("Loss Condition:"),
			HORIZONTAL_ALIGNMENT_LEFT)
	_window.picture(ART + "/loss", (LOSS_ICON + loss_middle).round())
	_window.label(Rect2((LOSS_TEXT.position + loss_middle).round(), LOSS_TEXT.size), UIText.t("Your Hero falls"),
			&"HommOutlinedLabel", HORIZONTAL_ALIGNMENT_LEFT)


# feel.json new_game.goal_box_change: how much taller each goal box is.
func _goal_change() -> int:
	return int(_layout.get("goal_box_change", 0))


# With goal_box_change: the Hero, Victory and Loss boxes painted again over the
# right page's picture at their new heights, on its plain marble.
func _repaint_goal_boxes() -> void:
	var change := _goal_change()
	if change == 0:
		return
	var art := ART + "/info"
	var whole := Rect2(HERO_BOX.position.x - 2, HERO_BOX.position.y - 2,
			HERO_BOX.size.x + 4, LOSS_BOX.end.y - HERO_BOX.position.y + 4)
	var hero := Rect2(HERO_BOX.position, HERO_BOX.size - Vector2(0, 2 * change))
	var victory := Rect2(VICTORY_BOX.position - Vector2(0, 2 * change), VICTORY_BOX.size + Vector2(0, change))
	var loss := Rect2(LOSS_BOX.position - Vector2(0, change), LOSS_BOX.size + Vector2(0, change))
	var marble := _marble(MARBLE, whole, INFO_MARBLE_AT)
	marble.position += INFO_AT
	_window.add_child(marble)
	for pair: Array in [[HERO_BOX, hero], [VICTORY_BOX, victory], [LOSS_BOX, loss]]:
		_window.add_child(_piece_of(art, pair[0], _on_info(pair[1]), BOX_MARGIN))
		var inside := _marble(MARBLE_BOX, (pair[1] as Rect2).grow(-BOX_LINE), INFO_MARBLE_AT)
		inside.position += INFO_AT
		_window.add_child(inside)


# A rect given on the right page's picture, on the window.
func _on_info(rect: Rect2) -> Rect2:
	return Rect2(INFO_AT + rect.position, rect.size)


# The Victory line: surviving until the Month after the last, and any Tavern
# goal, worded for what the chosen Hero's Town hunts.
func _show_goal() -> void:
	var days := TavernGoals.victory_days()
	var month := days / (Calendar.DAYS_PER_WEEK * Calendar.WEEKS_PER_MONTH) + 1
	var town_id := _town_of(selected_id)
	_victory_text.text = TavernGoals.condition_text(UIText.t("Survive until Month %d") % month,
			not town_id.is_empty() and REVEAL_PUZZLE.hunt_kind(town_id) == REVEAL_PUZZLE.ARTIFACT_HUNT, town_id)


# The chess pieces are painted on the picture.
func _build_difficulties() -> void:
	_heading(DIFFICULTY_HEADING, UIText.t("Difficulty Level:"))
	var blocks: Variant = JsonFile.load_field(BALANCE_PATH, "difficulties")
	var ids: Array = Settings.difficulty_ids()
	# One chosen before Reset Progress may be locked again.
	Settings.difficulty = Settings.open_difficulty(Settings.difficulty)
	if not Settings.impossible_plus_unlocked():
		Settings.impossible_plus = 0
	for i in ids.size():
		var id: String = ids[i]
		var title: String = blocks[id]["name"]
		var rect := Rect2(DIFFICULTY_AT + Vector2(i * DIFFICULTY_STEP, 0), DIFFICULTY_BOX)
		var open := Settings.difficulty_unlocked(id)
		var hint := "Difficulty: %s" % title if open 				else UIText.t("%s: win a run on %s to unlock") % [title, blocks[ids[i - 1]]["name"] if i > 0 else title]
		var spot := _window.hotspot(rect, hint, func() -> void:
			Settings.difficulty = id
			_show_difficulty()
			# A goal asks for more on a harder difficulty.
			if _victory_text != null:
				_show_goal())
		InfoPopup.attach(spot, difficulty_card.bind(id))
		if not open:
			spot.set_enabled(false)
			# The chess piece is painted on the picture, so it is shaded over.
			var shade := ColorRect.new()
			shade.name = "lock"
			shade.color = theme.get_color("dialog_dim", "UIKit")
			shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
			shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			spot.add_child(shade)
		# The frame marks the chosen difficulty, not the focus.
		for focus: Signal in [spot.focus_entered, spot.focus_exited]:
			for connection: Dictionary in focus.get_connections():
				if (connection["callable"] as Callable).get_method() == &"set_chosen":
					focus.disconnect(connection["callable"])
		if not AssetDB.has_texture(ART + "/info"):
			spot.text = title.left(2)
		spot.name = id
		difficulty_spots[id] = spot
	if difficulty_spots.has("impossible") and Settings.impossible_plus_max() > 0:
		plus_up = _small_button("+", PLUS_UP, UIText.t("Raise Impossible+"))
		plus_up.name = "plus_up"
		plus_up.pressed.connect(step_impossible_plus.bind(1))
		plus_down = _small_button("-", PLUS_DOWN, UIText.t("Lower Impossible+"))
		plus_down.name = "plus_down"
		plus_down.pressed.connect(step_impossible_plus.bind(-1))
		plus_label = _window.label(PLUS_TIER, "")
		plus_label.name = "plus"
	_window.label(DIFFICULTY_NAME, "").name = "difficulty"
	# Never past the left page's box: what doesn't fit is cut off.
	var top := float(_layout.get("difficulty_text_y", DIFFICULTY_TEXT.position.y))
	var text_at := Rect2(DIFFICULTY_TEXT.position.x, top, DIFFICULTY_TEXT.size.x,
			clampf(DIFFICULTY_BOTTOM - top, 0.0, DIFFICULTY_TEXT.size.y))
	var details := _window.label(text_at, "", &"HommOutlinedLabel", HORIZONTAL_ALIGNMENT_LEFT)
	details.name = "difficulty_details"
	details.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	details.clip_text = false
	details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.clip_contents = true
	_show_difficulty()


## Raises (step > 0) or lowers the Impossible+ tier from the one shown, within 0
## and balance.json's max. The setting may still hold a higher one of before a
## Reset Progress.
func step_impossible_plus(step: int) -> void:
	Settings.impossible_plus = Settings.plus_tier() + step
	_show_difficulty()


## A difficulty's right-click card: its name and what it changes.
static func difficulty_card(id: String) -> Control:
	return InfoCards.card(Settings.difficulty_name(id), null, difficulty_lines(id))


## What a difficulty changes, as short lines: creatures against Normal (and
## how many more each Week), gold found, and the mana it adds or takes.
## Impossible counts its Impossible+ tier, chosen or not, as its name does.
static func difficulty_lines(id: String) -> Array[String]:
	var blocks: Variant = JsonFile.load_field(BALANCE_PATH, "difficulties")
	var lines: Array[String] = []
	if not blocks is Dictionary or not (blocks as Dictionary).has(id):
		return lines
	var block: Dictionary = (blocks[id] as Dictionary).duplicate()
	var plus: Variant = block.get("plus")
	var tier := mini(Settings.impossible_plus, Settings.impossible_plus_open()) if id == "impossible" else 0
	if id == "impossible" and plus is Dictionary and tier > 0:
		for key: String in ["gold_mult", "mana_regen"]:
			block[key] = float(block[key]) + tier * float(plus.get(key, 0.0))
		block["heads"] = float(block["heads"]) * pow(float(plus.get("heads_mult", 1.0)), tier)
	var normal: float = float(blocks.get("normal", block).get("heads", 1.0))
	# Normal is the measure: only the others are "of Normal".
	lines.append(UIText.t("Creatures: 100%") if id == "normal"
			else UIText.t("Creatures: %d%% of Normal") % roundi(100.0 * float(block["heads"]) / maxf(normal, 0.001)))
	var per_week := float(block.get("heads_per_week", 0.0))
	if per_week > 0.0:
		lines.append(UIText.t("Each Week: %d%% more") % roundi(100.0 * per_week))
	lines.append("Gold: %d%%" % roundi(100.0 * float(block["gold_mult"])))
	var mana := float(block["mana_regen"])
	lines.append(UIText.t("Spell Points: unchanged") if is_zero_approx(mana) else UIText.t("Spell Points: %+.1f / second") % mana)
	if id == "impossible" and tier > 0:
		lines.append_array(plus_lines(tier))
	return lines


## The Impossible+ rules a tier brings beyond the numbers above, as
## short lines. The one on Ultimate skill levels shows only once Ultimate skills
## are open. short: fewer lines, with Attack and Defense for the lowest and highest
## level alone.
static func plus_lines(tier := Settings.plus_tier(), short := false) -> Array[String]:
	var lines: Array[String] = []
	var points: Array[String] = []
	for level: int in range(1, 8):
		var attack := EnemyFactory.plus_points(true, level, tier)
		var defense := EnemyFactory.plus_points(false, level, tier)
		if attack + defense > 0:
			points.append(UIText.t("lv.%d: +%d/+%d") % [level, attack, defense])
	if short and points.size() > 1:
		lines.append(UIText.t("Attack/Defense: %s to %s") % [points[0], points[-1]])
	elif not points.is_empty():
		lines.append(UIText.t("Creatures' Attack/Defense:"))
		for first: int in range(0, points.size(), 4):
			lines.append(", ".join(points.slice(first, first + 4)))
	if Settings.plus_rule("faster_from", tier):
		lines.append(UIText.t("Slowest creatures: +%d Speed") % roundi(Settings.plus_value("faster_speed")))
	if Settings.plus_rule("more_hp_from", tier):
		lines.append(UIText.t("Creatures: +%d base Hit Points") % roundi(Settings.plus_value("more_hp")))
	if short and Settings.plus_rule("more_hp_from", tier) and Settings.plus_rule("faster_from", tier):
		# The two above on one line.
		lines.resize(lines.size() - 2)
		lines.append(UIText.t("Slowest: +%d Speed   All: +%d base Hit Points") % [
				roundi(Settings.plus_value("faster_speed")), roundi(Settings.plus_value("more_hp"))])
	if Settings.plus_rule("ultimate_skills_from", tier) and Ultimate.is_unlocked("skills"):
		lines.append(UIText.t("Ultimate skill levels delayed until Hero level %d") % roundi(Settings.plus_value("ultimate_skills_level")))
	if Settings.plus_rule("no_level_gains_from", tier):
		lines.append(UIText.t("Level-up: no Hit Points or Spell Points"))
		lines.append(UIText.t("No safety moment after a hit"))
	if Settings.plus_rule("spell_cost_from", tier):
		lines.append(UIText.t("Spells cost %d%% more Spell Points") % roundi(100.0 * (Settings.plus_value("spell_cost_mult", 1.0) - 1.0)))
	if Settings.plus_rule("next_rank_from", tier):
		lines.append(UIText.t("No single creatures: all come a rank higher"))
	if Settings.plus_rule("primary_loss_from", tier):
		lines.append(UIText.t("Level-up: another primary skill -1"))
	return lines


# Frames the chosen difficulty, shows Impossible+ and writes what it changes.
func _show_difficulty() -> void:
	for id: String in difficulty_spots:
		difficulty_spots[id].set_chosen(id == Settings.difficulty)
	if plus_label != null:
		var tier := Settings.plus_tier()
		# The highest tier open beside the one chosen: "+3 / 8".
		plus_label.text = ("+%d / %d" % [tier, Settings.impossible_plus_open()]) \
				if Settings.difficulty == "impossible" and Settings.impossible_plus_unlocked() else ""
		var open := Settings.difficulty == "impossible" and Settings.impossible_plus_unlocked()
		plus_up.set_enabled(open and Settings.impossible_plus < Settings.impossible_plus_open())
		plus_down.set_enabled(open and Settings.impossible_plus > 0)
		# Not shown at all until a Victory on Impossible.
		plus_up.visible = Settings.impossible_plus_unlocked()
		plus_down.visible = plus_up.visible
	# The tier stands right of the pieces: with it the name would fill its box to the edges.
	(_window.get_node("difficulty") as Label).text = Settings.difficulty_name().get_slice("+", 0)
	_fit_difficulty_text(_window.get_node("difficulty_details") as Label)


# What the chosen difficulty changes, under its name; short puts the numbers
# every difficulty has two to a line and leaves out the empty line, shortest
# Impossible+'s rules in fewer lines too (plus_lines).
func _difficulty_text(short: bool, shortest := false) -> String:
	var title := "Difficulty: %s" % Settings.difficulty_name()
	var lines := difficulty_lines(Settings.difficulty)
	if not short:
		return "%s\n\n%s" % [title, "\n".join(lines)]
	var plus := Settings.difficulty == "impossible" and Settings.plus_tier() > 0
	var numbers := lines.slice(0, lines.size() - (plus_lines().size() if plus else 0))
	if plus and shortest:
		lines = numbers + plus_lines(Settings.plus_tier(), true)
	var rows: Array[String] = [title]
	for first: int in range(0, numbers.size(), 2):
		rows.append("   ".join(numbers.slice(first, first + 2)))
	return "\n".join(rows + lines.slice(numbers.size()))


# Writes the difficulty's text from its usual top (feel.json
# new_game.difficulty_text_y), or higher as far as a long text needs, so it ends
# inside its box: up to DIFFICULTY_TOP_MOST, or the war machines' row while that
# shows. A text too long even so is written short, then shortest.
func _fit_difficulty_text(details: Label) -> void:
	var usual := float(_layout.get("difficulty_text_y", DIFFICULTY_TEXT.position.y))
	var top_most := DIFFICULTY_UNDER_MACHINES if _machines_heading != null and _machines_heading.visible \
			else DIFFICULTY_TOP_MOST
	details.text = _difficulty_text(false)
	details.size.y = 0.0
	if details.get_minimum_size().y > DIFFICULTY_BOTTOM - top_most:
		details.text = _difficulty_text(true)
		details.size.y = 0.0
	if details.get_minimum_size().y > DIFFICULTY_BOTTOM - top_most:
		details.text = _difficulty_text(true, true)
		details.size.y = 0.0
	var top := clampf(DIFFICULTY_BOTTOM - details.get_minimum_size().y, top_most, usual)
	details.position.y = top
	details.size.y = DIFFICULTY_BOTTOM - top


# Tavern, Blacksmith, Mage Guild, Artifacts, Favored Skill, Begin and Back.
func _build_buttons() -> void:
	tavern_button = _captioned("wide", UIText.t("Visit Tavern"), SCENARIOS, "")
	tavern_button.pressed.connect(open_tavern)
	blacksmith_button = _captioned("wide", UIText.t("Visit Blacksmith"), RANDOM_MAP, "")
	blacksmith_button.pressed.connect(open_blacksmith)
	mage_guild_button = _captioned("tall", UIText.t("Visit\nMage Guild"), MAGE_GUILD_AT, "")
	_fit(mage_guild_button, MAGE_GUILD_AT)
	mage_guild_button.pressed.connect(open_mage_guild)
	# The original's advanced options button opens the artifacts instead.
	artifacts_button = _captioned("wide", ARTIFACTS_CAPTION, ADVANCED,
			UIText.t("The artifacts the Hero starts with. Each Town keeps its own"))
	_fit(artifacts_button, ADVANCED, ARROW_WIDTH)
	artifacts_button.pressed.connect(open_artifacts)
	favored_button = _captioned("short", UIText.t("Favored Skill"), MORE, "")
	_fit(favored_button, MORE)
	favored_button.pressed.connect(open_favored_skill)
	_show_town_buttons()
	begin_button = _window.image_button(ART + "/begin", "Begin", BEGIN, UIText.t("Begin the run with this Hero"))
	begin_button.pressed.connect(_begin)
	back_button = _window.image_button(ART + "/back", "Back", BACK, UIText.t("Return to the main menu"))
	back_button.pressed.connect(func() -> void: closed.emit())


## Begin: starts the run, or first asks while the Hero's Town has a Tavern but
## no victory goal is picked there (goal_question holds the box while open).
func _begin() -> void:
	if goal_question != null:
		return
	var town_id := _town_of(selected_id)
	if town_id.is_empty() or not TownRules.is_built(town_id, TavernGoals.BUILDING) or not TavernGoals.chosen(town_id).is_empty():
		_start()
		return
	goal_question = HommDialog.new("", UIText.t(NO_GOAL_QUESTION))
	goal_question.start_on_cancel = true
	goal_question.confirmed.connect(_start)
	goal_question.tree_exited.connect(func() -> void: goal_question = null)
	add_child(goal_question)


# Begins the run, and keeps the choice for the next New Game.
func _start() -> void:
	Settings.last_hero = selected_id
	Settings.last_hero_random = random_hero
	begin_requested.emit(starting_hero())


## The Hero Begin starts the run with: the chosen one, or with random_hero one
## of their Town's drawn at random.
func starting_hero() -> String:
	var own := _playable_of(_town_of(selected_id))
	if not random_hero or own.is_empty():
		return selected_id
	var drawn := String(own[Rng.randi_range(0, own.size() - 1)]["id"])
	# Ultimate Heroes: Random draws one who may join the drawn Hero; None, none.
	if secondary_spot != null:
		SecondaryHero.next_run = SecondaryHero.draw(drawn) if random_secondary else ""
	return drawn


## The chosen Hero's Town's artifact collection and its presets, over New Game.
func open_artifacts() -> Control:
	var screen := ARTIFACTS.new()
	screen.town_id = String(HeroData.find(selected_id).get("town", ""))
	SaveData.see_artifacts(screen.town_id)
	screen.closed.connect(func() -> void:
		screen.queue_free()
		# Those forged there have been seen too.
		SaveData.see_artifacts(screen.town_id)
		# What the preset wears counts in the primary skills.
		select(selected_id)
		artifacts_button.grab_focus())
	UIKit.open_over(self, screen)
	return screen


## The victory goals for the next run, from the chosen Hero's Town's Tavern.
func open_tavern() -> Control:
	if not TownRules.is_built(_town_of(selected_id), TavernGoals.BUILDING):
		return null
	var window := TAVERN.new()
	window.town_id = _town_of(selected_id)
	window.closed.connect(func() -> void:
		window.queue_free()
		select(selected_id)
		tavern_button.grab_focus())
	UIKit.open_over(self, window)
	window.exit_button.hint = UIText.t("Return to New Game")
	window.exit_button.refresh_hint()
	var card: Control = window.first_card()
	(card if card != null else window.exit_button).grab_focus()
	return window


## The pick of the secondary skill the chosen Hero's Town favors, once its Mage
## Guild has researched Favored Skill.
func open_favored_skill() -> Control:
	var town_id := _town_of(selected_id)
	if not MageGuild.has(town_id, "favored_weight"):
		return null
	var window := FAVORED_SKILL.new(town_id, String(HeroData.find(selected_id).get("class", "")))
	window.closed.connect(func() -> void:
		window.queue_free()
		_show_town_buttons()
		favored_button.grab_focus())
	UIKit.open_over(self, window)
	window.first_spot().grab_focus()
	return window


## The chosen Hero's Town's Blacksmith: its shop of war machines for the next
## run, as in the Town, over New Game. machine_id: the war machine picked in it
## (pressed in the New Game row), else the first.
func open_blacksmith(machine_id := "") -> Control:
	if not WarMachines.opens_shop(_town_of(selected_id), BLACKSMITH_ID):
		return null
	var holder := Control.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	UIKit.add_dim(holder)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.add_child(center)
	var shop := BLACKSMITH.new("Return to New Game")
	center.add_child(shop)
	shop.closed.connect(func() -> void:
		holder.queue_free()
		# Its tick boxes and buys show on New Game at once.
		_show_war_machines()
		var back: Control = machine_spots.get(machine_id, blacksmith_button)
		if not back.visible:
			back = blacksmith_button
		back.grab_focus())
	UIKit.open_over(self, holder)
	_shop = shop
	if shop.slots.has(machine_id):
		shop.pick(machine_id)
	shop.slots[shop.picked].grab_focus()
	return shop


## The chosen Hero's Town's Mage Guild and its research, as in the Town, over New Game.
func open_mage_guild() -> Control:
	var town_id := _town_of(selected_id)
	if MageGuild.level(town_id) == 0:
		return null
	var holder := Control.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	UIKit.add_dim(holder)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.add_child(center)
	var guild := MAGE_GUILD.new(town_id)
	center.add_child(guild)
	guild.exit_button.hint = UIText.t("Return to New Game")
	guild.closed.connect(func() -> void:
		holder.queue_free()
		# Research bought there (Favored Skill, rerolls) shows on New Game at once.
		select(selected_id)
		mage_guild_button.grab_focus())
	UIKit.open_over(self, holder)
	_shop = guild
	guild.first_button().grab_focus()
	return guild


# Usable only once built in the chosen Hero's Town.
func _show_town_buttons() -> void:
	var town_id := _town_of(selected_id)
	var named := _towns.filter(func(town: Dictionary) -> bool: return town["id"] == town_id)
	var town_name: String = named[0]["name"] if not named.is_empty() else UIText.t("this Town")
	var tavern_built := not town_id.is_empty() and TownRules.is_built(town_id, TavernGoals.BUILDING)
	_show_town_button(tavern_button, tavern_built,
			UIText.t("Pick a Victory goal for the next run"), UIText.t("Build a Tavern in %s first") % town_name)
	var tavern := tavern_spot.get_node("tavern") as TextureRect
	tavern.texture = tavern_picture(town_id)
	# The map's Tavern is a tall house: it stands over the box's top and bottom,
	# as tall as the row. The Town's own picture fills the box.
	var over := TAVERN_OVER if AssetDB.has_texture(TAVERN_ART) else 0.0
	tavern.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var moved: Dictionary = _layout.get("tavern", {})
	tavern.offset_left = float(moved.get("x", 0))
	tavern.offset_right = float(moved.get("x", 0))
	tavern.offset_top = -over + float(moved.get("y", 0))
	tavern.offset_bottom = over + float(moved.get("y", 0))
	tavern_mark.built = tavern_built
	tavern_spot.hint = (UIText.t("Tavern built in %s: pick a Victory goal for the next run") % town_name) if tavern_built \
			else (UIText.t("No Tavern in %s: build one for Victory goals") % town_name)
	_show_town_button(blacksmith_button, not town_id.is_empty() and WarMachines.opens_shop(town_id, BLACKSMITH_ID),
			UIText.t("Buy war machines for the next run"), UIText.t("Build a Blacksmith in %s first") % town_name)
	_show_town_button(mage_guild_button, not town_id.is_empty() and MageGuild.level(town_id) > 0,
			UIText.t("Research for this Town's Heroes"), UIText.t("Build a Mage Guild in %s first") % town_name)
	# Not there at all until its research is (behind Ultimate Skills) and some
	# Town has it or can buy it.
	favored_button.visible = MageGuild.within_reach("favored_skill")
	var favored: String = SkillManager.find(MageGuild.favored(town_id)).get("name", "")
	_show_town_button(favored_button, not town_id.is_empty() and MageGuild.has(town_id, "favored_weight"),
			UIText.t("Pick the secondary skill offered more often at level-ups"),
			UIText.t("Research Favored Skill in %s's Mage Guild first") % town_name)
	_set_caption(favored_button, "Favored: %s" % favored if not favored.is_empty() else UIText.t("Favored Skill"))
	# Artifacts found that its Artifacts screen hasn't shown yet.
	_set_caption(artifacts_button, UIText.t(ARTIFACTS_NEW if SaveData.has_unseen_artifacts(town_id) else ARTIFACTS_CAPTION))


## The Tavern for the starting bonus box: the adventure map's Tavern, cut to its painted part so it fills the box. Without that art,
## the Town's own Tavern picture; null with neither.
static func tavern_picture(town_id: String) -> Texture2D:
	if AssetDB.has_texture(TAVERN_ART):
		var whole := AssetDB.get_texture(TAVERN_ART)
		var painted := whole.get_image().get_used_rect()
		if painted.size.x > 0 and painted.size.y > 0:
			var cut := AtlasTexture.new()
			cut.atlas = whole
			cut.region = painted
			return cut
		return whole
	var town_art := "town/%s/icon/%s" % [town_id, TavernGoals.BUILDING]
	return AssetDB.get_texture(town_art) if AssetDB.has_texture(town_art) else null


# A Town's button usable when built there, else greyed with what it needs.
func _show_town_button(button: HommButton, built: bool, hint: String, unbuilt_hint: String) -> void:
	button.hint = hint if built else unbuilt_hint
	if built:
		button.set_enabled(true)
		button.modulate = Color.WHITE
	else:
		_unused(button)


# A blank button of the game's with its words written on, for a place not used yet.
func _captioned(art: String, text: String, rect: Rect2, hint := "") -> HommButton:
	var button := _window.image_button("%s/%s" % [ART, art], text, rect,
			hint if not hint.is_empty() else UIText.t("%s: not in the game yet") % text)
	if button is HommImageButton:
		var caption := Label.new()
		caption.text = text
		caption.theme_type_variation = &"HommOutlinedLabel"
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		caption.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		button.add_child(caption)
	return button


# Fits a _captioned button's art to the rect: its border is kept, and the first
# `left` pixels too; its marble is cut off or repeated, never stretched.
func _fit(button: HommButton, rect: Rect2, left := 3.0) -> void:
	if not button is HommImageButton:
		return
	button.custom_minimum_size = rect.size
	button.size = rect.size
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var box := button.get_theme_stylebox(state)
		if box is StyleBoxTexture:
			box.set_texture_margin_all(3.0)
			box.set_texture_margin(SIDE_LEFT, left)
			box.set_content_margin_all(0.0)
			box.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
			box.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE


# The words written on a _captioned button.
func _set_caption(button: HommButton, text: String) -> void:
	if button is HommImageButton:
		for child in button.get_children():
			if child is Label:
				child.text = text
				# Braces turn gold only on a label being looked at (GoldWords).
				GoldWords.check(child)
	else:
		button.text = text


## A small button on the lobby's blue button art (as More Options...), squeezed
## to the rect with its border kept.
func _small_button(text: String, rect: Rect2, hint: String) -> HommButton:
	var button := _window.image_button(ART + "/short", text, rect, hint)
	if button is HommImageButton:
		button.text = text
		button.custom_minimum_size = rect.size
		button.size = rect.size
		for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			var box := button.get_theme_stylebox(state)
			if box is StyleBoxTexture:
				box.set_texture_margin_all(3.0)
				box.set_content_margin_all(0.0)
		# The outlined labels have no colour of their own: asked for theirs, the theme says black.
		button.add_theme_color_override("font_color", theme.get_color("font_color", "Label"))
	return button


# Greys a button out.
func _unused(button: HommButton) -> void:
	button.set_enabled(false)
	button.self_modulate = Color.WHITE
	button.modulate = theme.get_color("lobby_unused", "UIKit")


# A heading in the headings' gold.
func _heading(rect: Rect2, text: String, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var line := _window.label(rect, text, &"HommOutlinedLabel", align)
	line.add_theme_color_override("font_color", theme.get_color("font_color", "HommHeading"))
	return line


# Lets a label wrap.
func _wrapped(line: Label) -> void:
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


# The Town and Hero in the row, then who they are, their primary skills, and the
# spell and skills they start with: with a Secondary Hero, both Heroes' together
# (SecondaryHero.combined).
func _show_detail(hero: Dictionary) -> void:
	for child in _detail.get_children():
		_detail.remove_child(child)
		child.queue_free()
	start_spots = []
	var id: String = hero["id"]
	var town_id: String = hero["town"]
	var town_name := _town_name(town_id)
	_set_row(town_spot, "%s/town/%s" % [ART, town_id], town_name)
	_set_row(hero_spot, RANDOM_ART if random_hero else "hero/%s/portrait_small" % id, hero["name"])
	_detail.label(_in_row(TOWN_NAME), town_name)
	_detail.label(_in_row(HERO_NAME), UIText.t(RANDOM) if random_hero else hero["name"])
	var towns_open := _towns.filter(func(town: Dictionary) -> bool: return not _playable_of(town["id"]).is_empty())
	for pair: Array in [["town", towns_open.size()], ["hero", _playable_of(town_id).size()]]:
		for arrow: HommButton in _arrows[pair[0]]:
			if pair[1] > 1:
				arrow.set_enabled(true)
				arrow.modulate = Color.WHITE
			else:
				_unused(arrow)

	_show_hunt(town_id)
	var title := _detail.label(NAME, UIText.t(RANDOM) if random_hero else hero["name"], &"HommTitle",
			HORIZONTAL_ALIGNMENT_LEFT)
	title.name = "hero_name"
	if random_hero:
		_show_random_detail(town_id)
		return
	_detail.label(CLASS, ", ".join(HeroData.belonging(hero)) if hero["town"] != HeroData.home_town(hero)
			else "%s of %s" % [String(hero["class"]).capitalize(), town_name],
			&"HommOutlinedLabel", HORIZONTAL_ALIGNMENT_LEFT)

	var secondary := SecondaryHero.chosen(id)
	var both := SecondaryHero.combined(hero, secondary)
	var skills := Hero.primary_at_start(hero, secondary)
	var primary: PackedStringArray = []
	for key: String in InfoCards.PRIMARY:
		var label: String = "Power" if key == "spell_power" else InfoCards.PRIMARY[key][0]
		primary.append("%s %d" % [label, int(skills.get(key, 0))])
	var primary_line := _detail.label(PRIMARY, "   ".join(primary))
	primary_line.name = "primary_skills"
	primary_line.tooltip_text = _primary_sources(hero, secondary, skills)
	if not primary_line.tooltip_text.is_empty():
		primary_line.mouse_filter = Control.MOUSE_FILTER_STOP

	var hero_pick: Script = load(HERO_PICK_PATH)
	var special: Array = hero_pick.specialty_icon(hero["specialty"])
	var heading_text := UIText.t("Specialty: %s") % special[1]
	var does: String = hero_pick.specialty_line(hero["specialty"])
	var card: Callable = hero_pick.hero_card.bind(id)
	if not secondary.is_empty():
		var theirs: Array = hero_pick.specialty_icon(secondary["specialty"])
		heading_text = UIText.t("Specialties: %s, %s") % [special[1], theirs[1]]
		does = UIText.t("Both count in the run: %s's and %s's. Right-click for what each does.") \
				% [hero["name"], secondary["name"]]
		card = hero_pick.pair_card.bind(id, secondary["id"])
	specialty_spot = _detail.hotspot(SPECIALTY_ICON, heading_text, func() -> void: pass, special[0])
	specialty_spot.focus_mode = Control.FOCUS_NONE
	InfoPopup.attach(specialty_spot, card)
	var heading := _detail.label(SPECIALTY_HEADING, heading_text, &"HommOutlinedLabel",
			HORIZONTAL_ALIGNMENT_LEFT)
	heading.add_theme_color_override("font_color", theme.get_color("font_color", "HommHeading"))
	specialty_text = _detail.label(SPECIALTY_TEXT, does, &"HommOutlinedLabel", HORIZONTAL_ALIGNMENT_LEFT)
	specialty_text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_wrapped(specialty_text)

	var starts: Array = []
	for spell: String in both["spells"]:
		var spell_name := String(SpellData.find(spell).get("name", spell.capitalize()))
		starts.append(["spell/%s" % spell, spell_name, InfoCards.spell.bind(spell, 1), spell_name])
	for skill: Dictionary in both["starting_skills"]:
		var level := int(skill["level"])
		starts.append(["skill/" + skill["id"] + LevelUpPool.SKILL_ICON_SUFFIXES[level - 1],
				"%s %s" % [LevelUpPool.LEVEL_NAMES[level - 1], String(skill["id"]).capitalize()],
				InfoCards.skill.bind(skill["id"], level), String(skill["id"]).capitalize()])
	var names: PackedStringArray = []
	var left := STARTS_CENTRE.x - (START_STEP * (starts.size() - 1) + START_BOX.x) / 2.0
	for i in starts.size():
		var rect := Rect2(Vector2(floorf(left) + i * START_STEP, STARTS_CENTRE.y - 2 * _goal_change()), START_BOX)
		var spot := _detail.hotspot(rect, starts[i][1], func() -> void: pass, starts[i][0])
		# Only shown, never picked: right-click tells about it.
		spot.focus_mode = Control.FOCUS_NONE
		InfoPopup.attach(spot, starts[i][2])
		start_spots.append(spot)
		names.append(starts[i][1])
	var starts_line := _detail.label(Rect2(SKILLS_LINE.position - Vector2(0, 2 * _goal_change()), SKILLS_LINE.size),
			UIText.t("Starts with: ") + ", ".join(names))
	# Two Heroes' worth may not fit: then without the levels (the pictures show
	# them), then the names alone, and cut short at worst; the whole line on hover.
	if _too_wide(starts_line):
		starts_line.tooltip_text = starts_line.text
		starts_line.mouse_filter = Control.MOUSE_FILTER_STOP
		var plain := ", ".join(starts.map(func(entry: Array) -> String: return entry[3]))
		starts_line.text = UIText.t("Starts with: ") + plain
		if _too_wide(starts_line):
			starts_line.text = plain
		starts_line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS


# What the primary skills shown are made of besides the Hero's own, a line each;
# "" when they are only the Hero's.
func _primary_sources(hero: Dictionary, secondary: Dictionary, skills: Dictionary) -> String:
	var town_id: String = hero["town"]
	var lines: PackedStringArray = []
	if not secondary.is_empty():
		lines.append(UIText.t("%s and %s together") % [hero["name"], secondary["name"]])
	var own := Hero.own_primary(SecondaryHero.combined(hero, secondary)["primary_skills"], town_id)
	var worn := {}
	for skill: String in skills:
		worn[skill] = int(skills[skill]) - int(own.get(skill, 0))
	for source: Array in [[UIText.t("Town upgrades: %s"), UltimateUpgrades.bonus(town_id)],
			[UIText.t("Town buildings: %s"), TownSpecials.primary(town_id)], [UIText.t("Artifacts worn: %s"), worn]]:
		var points := InfoCards.primary_points(source[1])
		if not points.is_empty():
			lines.append(source[0] % points)
	return "\n".join(lines)


# With random_hero the right page names no Hero, as none is drawn yet: the dice
# and how many of the Town's Heroes it may be.
func _show_random_detail(town_id: String) -> void:
	specialty_spot = null
	specialty_text = null
	_detail.label(CLASS, UIText.t("A Hero of %s") % _town_name(town_id), &"HommOutlinedLabel", HORIZONTAL_ALIGNMENT_LEFT)
	_detail.picture(RANDOM_ART, RANDOM_PICTURE)
	var heading := _detail.label(RANDOM_HEADING, UIText.t("Drawn when the run begins"))
	heading.add_theme_color_override("font_color", theme.get_color("font_color", "HommHeading"))
	var count := _playable_of(town_id).size()
	_detail.label(RANDOM_TEXT, UIText.t("One of your %d Heroes of %s") % [count, _town_name(town_id)] if count > 1
			else UIText.t("Your only Hero of %s") % _town_name(town_id))


# What the Town's Heroes hunt for, in the box under the goals.
func _show_hunt(town_id: String) -> void:
	var hunt: Array = HUNT_LINES[REVEAL_PUZZLE.hunt_kind(town_id)] if Settings.grail_hunt else HUNT_OFF
	hunt_label = _detail.label(HUNT_TEXT, hunt[0])
	hunt_label.tooltip_text = InputBindings.fill(UIText.t(hunt[1]))
	hunt_label.mouse_filter = Control.MOUSE_FILTER_STOP


# Whether a label's text is wider than the label.
func _too_wide(line: Label) -> bool:
	var font := line.get_theme_font("font")
	return font.get_string_size(line.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			line.get_theme_font_size("font_size")).x > line.size.x


# A row box's picture; its words without the art.
func _set_row(spot: ChoiceIcon, art_id: String, title: String) -> void:
	var picture: TextureRect = spot.get_node("picture")
	picture.texture = AssetDB.get_texture(art_id) if AssetDB.has_texture(art_id) else null
	spot.text = "" if picture.texture != null else title


# A Town's name from towns.json.
func _town_name(town_id: String) -> String:
	for town: Dictionary in ContentFilter.towns():
		if town["id"] == town_id and town["name"] != null:
			return town["name"]
	return town_id.capitalize()


## The Town Hall's tick or cross in the corner of a box (built or not); drawn
## lines only before the art is imported.
class TavernMark extends Control:
	const SIZE := Vector2(16, 16)
	const ART := {true: "ui/town/mark_built", false: "ui/town/mark_locked"}
	var built := false:
		set(value):
			built = value
			queue_redraw()

	# Lets the mouse through to the box.
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	# The Town Hall's mark; without its art, a dark-edged tick or cross.
	func _draw() -> void:
		var art: String = ART[built]
		if AssetDB.has_texture(art):
			var texture := AssetDB.get_texture(art)
			draw_texture(texture, ((SIZE - texture.get_size()) / 2.0).floor())
			return
		var kit := UIKit.theme()
		# A tick when built, else a cross.
		var lines: Array[PackedVector2Array] = []
		if built:
			lines.append(PackedVector2Array([Vector2(2, 7), Vector2(6, 11), Vector2(14, 2)]))
		else:
			lines.append(PackedVector2Array([Vector2(3, 2), Vector2(13, 11)]))
			lines.append(PackedVector2Array([Vector2(13, 2), Vector2(3, 11)]))
		var color := kit.get_color("town_available" if built else "town_unaffordable", "UIKit")
		for line in lines:
			draw_polyline(line, kit.get_color("menu_border", "UIKit"), 4.0)
		for line in lines:
			draw_polyline(line, color.lightened(0.25), 2.0)
