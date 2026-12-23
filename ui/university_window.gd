extends Control
## HoMM3's University window (as the game draws it): the
## place's picture, the clerk's words (GENRLTXT.TXT), and up to four secondary
## skills, each with its name on a green bar over it and its price under it;
## OK leaves. Laid out at the original's positions on UNIVERS1.PCX, as VCMI's
## CUniversityWindow places things.
## The price bar is the game's green bar reading "2000 gold", red with too
## little Gold (or no room for a skill), and its gold bar reading "Learned"
## once the Hero knows the skill. A click on a skill that can be paid for buys it at once; the window
## stays, so more can be bought (no tuition window).
## The School of War and School of Magic sell their points in it too: two choices stand in the middle, with the other boxes covered,
## and where only one can be picked they stand further apart with "or" between
## them.
##
## request: {title, speech, picture (asset id), cost: {resource: amount},
## choices: [{id, icon, name, description}], status: func(id) -> String
## ("learned", "available", "poor" or "blocked"), buy: func(id) -> bool}, and maybe
## one_only: true where picking one shuts the other out;
## clerk: the imported texts (asset id) whose words stand in for speech; and
## words: some of WORDS in other words.

## "" as OK closes it.
signal chosen(choice: String)

const SIZE := Vector2(465, 388)
const ART := "ui/university/window"
const TEXTS := "text/university"
## Four boxes are painted on the picture.
const BOXES := 4
## A painted box with its two bars, from the left one's corner, to cover it with
## the leather the picture is painted from; LEATHER_AT is that leather's pixel
## in the picture's top left corner.
const COVER := Rect2i(23, 208, 106, 95)
## The same box without the leather round it: its two bars and the icon's frame.
const BOX_PARTS: Array[Rect2i] = [Rect2i(25, 210, 103, 21), Rect2i(52, 232, 48, 48), Rect2i(25, 280, 103, 21)]
const LEATHER := "ui/leather"
const LEATHER_AT := Vector2i(27, 60)
## Its places are in data/window_layouts.json (WindowLayout), window "university".
const LAYOUT := "university"

static var PICTURE_MIDDLE: Vector2:
	get: return WindowLayout.point(LAYOUT, "picture_middle")
static var SPEECH: Rect2:
	get: return WindowLayout.rect(LAYOUT, "speech")
static var FIRST_ICON: Vector2:
	get: return WindowLayout.point(LAYOUT, "first_icon")
const ICON_STEP := 104.0
static var PAIR_STEP: float:
	get: return WindowLayout.point(LAYOUT, "pair_step").x
static var ICON: Vector2:
	get: return WindowLayout.size(LAYOUT, "icon")
static var BAR_ABOVE: Vector2:
	get: return WindowLayout.point(LAYOUT, "bar_above")
static var BAR_BELOW: Vector2:
	get: return WindowLayout.point(LAYOUT, "bar_below")
static var BAR: Vector2:
	get: return WindowLayout.size(LAYOUT, "bar")
static var OK: Rect2:
	get: return WindowLayout.rect(LAYOUT, "ok")
static var STATUS: Rect2:
	get: return WindowLayout.rect(LAYOUT, "status")
const PRICE := "%d Gold"
## The small gold on a price bar, at its left end.
const GOLD_ART := "ui/resource_small/gold"
## What the window says of a skill; the hints take its name, and buy_hint the
## price too. A request's words replace them.
const WORDS := {"learned": "Learned", "learned_hint": "%s: learned", "buy_hint": "Learn Basic %s for %d Gold",
		"blocked_hint": "No room is left for another skill.", "leave_hint": "Leave the University"}

## By skill id, for tests and the bot.
var cards: Dictionary[String, ChoiceIcon] = {}
var ok_button: HommButton
## Each skill's price bar and its words, by skill id.
var price_bars: Dictionary[String, TextureRect] = {}
var price_labels: Dictionary[String, Label] = {}
## The small gold beside each price, by skill id; hidden once it is learned.
var price_icons: Dictionary[String, TextureRect] = {}

var _request: Dictionary = {}
var _armed := false


## What the window offers (see the request above).
func setup(request: Dictionary) -> void:
	_request = request


# Lays out the title, picture, clerk's words, the skills and OK; a key held
# from play can't buy at once.
func _ready() -> void:
	var center := UIKit.center_window(self)
	var window := ArtWindow.new(ART, SIZE)
	center.add_child(window)
	var clerk: String = _request.get("clerk", "")
	var texts: Dictionary = AssetDB.get_texts(clerk) if not clerk.is_empty() else {}
	window.label(Rect2(0, 11, SIZE.x, 24), String(_request.get("title", texts.get("title", "University"))),
			&"HommHeading")
	var art: String = _request.get("picture", "")
	if AssetDB.has_texture(art):
		var picture := window.picture(art, Vector2.ZERO)
		picture.position = (PICTURE_MIDDLE - picture.texture.get_size() / 2.0).round()
	# The game's small font, as HoMM3 writes the clerk's words.
	var speech := window.label(SPEECH, String(texts.get("speech", _request.get("speech", ""))), &"HommOutlinedLabel")
	speech.clip_text = false
	speech.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var choices: Array = _request.get("choices", [])
	# Two stand in the two middle boxes, or in copies of them further apart.
	var first := 1 if choices.size() == 2 else 0
	var pair: bool = choices.size() == 2 and _request.get("one_only", false)
	for box in BOXES:
		if pair or box < first or box >= first + choices.size():
			_cover_box(window, box)
		else:
			_add_skill(window, choices[box - first], FIRST_ICON + Vector2(ICON_STEP * box, 0))
	if pair:
		_add_pair(window, choices)
	ok_button = window.image_button("ui/ok", "OK", OK, _words("leave_hint"))
	ok_button.pressed.connect(func() -> void:
		if _armed:
			_armed = false
			chosen.emit(""))
	window.status_bar(STATUS)
	refresh()
	if not cards.is_empty():
		cards.values()[0].grab_focus()
	else:
		ok_button.grab_focus()
	# A key still held from play mustn't buy one.
	get_tree().create_timer(JsonFile.feel("level_up")["arm_seconds"], true).timeout.connect(
			func() -> void: _armed = true)


## A skill's state, as the request's status says.
func status_of(skill_id: String) -> String:
	var asked: Variant = _request.get("status")
	return String((asked as Callable).call(skill_id)) if asked is Callable else "available"


## Buys a skill that can be paid for; the bars then show what changed. False
## when it can't be bought.
func buy(skill_id: String) -> bool:
	var paid: Variant = _request.get("buy")
	if status_of(skill_id) != "available" or not paid is Callable or not (paid as Callable).call(skill_id):
		return false
	AudioDB.play_sfx("sfx/build")
	refresh()
	return true


## The first skill that can be paid for, or "": for the balance bot.
func first_affordable() -> String:
	for choice: Dictionary in _request.get("choices", []):
		if status_of(choice["id"]) == "available":
			return choice["id"]
	return ""


## Each price bar after a purchase: green with the price, red when it can't be
## paid or learned, gold with "Learned" once known; and each skill's line for the status bar.
func refresh() -> void:
	var gold := int((_request.get("cost", {}) as Dictionary).get("gold", 0))
	for choice: Dictionary in _request.get("choices", []):
		var id: String = choice["id"]
		if not cards.has(id):
			continue
		var state := status_of(id)
		var red := state == "poor" or state == "blocked"
		var look := "gold" if state == "learned" else "red" if red else "green"
		price_bars[id].texture = AssetDB.get_texture("ui/university/bar_" + look)
		price_labels[id].text = _words("learned") if state == "learned" else UIText.t(PRICE) % gold
		price_icons[id].visible = state != "learned"
		match state:
			"learned":
				cards[id].hint = _words("learned_hint") % choice["name"]
			"poor":
				cards[id].hint = UIText.t("Not enough Gold: %d needed.") % gold
			"blocked":
				cards[id].hint = _words("blocked_hint")
			_:
				cards[id].hint = _words("buy_hint") % [choice["name"], gold]
		cards[id].refresh_hint()


# One of WORDS, or the request's in its place; the University's for no room is
# the game's own line.
func _words(id: String) -> String:
	var own: Dictionary = _request.get("words", {})
	if own.has(id):
		return UIText.t(own[id])
	return GameText.line(TEXTS, "blocked", WORDS[id]) if id == "blocked_hint" else UIText.t(WORDS[id])


# Lays bare leather over a painted box with nothing for sale.
func _cover_box(window: ArtWindow, box: int) -> void:
	var cover := Rect2i(COVER.position + Vector2i(int(ICON_STEP) * box, 0), COVER.size)
	if AssetDB.has_texture(ART) and AssetDB.has_texture(LEATHER):
		window.add_child(UIKit.tiled(LEATHER, cover, cover.position + LEATHER_AT))


# Two choices of which one can be picked, evenly round the boxes' middle, with "or" between.
func _add_pair(window: ArtWindow, choices: Array) -> void:
	var middle := FIRST_ICON.x + ICON_STEP * (BOXES - 1) / 2.0
	for i in 2:
		var at := Vector2(roundf(middle + (i - 0.5) * PAIR_STEP), FIRST_ICON.y)
		if AssetDB.has_texture(ART):
			for part in BOX_PARTS:
				window.add_child(UIKit.cut_from(ART, part, Vector2(part.position) + at - FIRST_ICON))
		_add_skill(window, choices[i], at)
	window.label(Rect2(middle + (ICON.x - PAIR_STEP) / 2.0, FIRST_ICON.y, PAIR_STEP, ICON.y), UIText.t("or"), &"")


# A skill's icon, its name on the green bar over it and its price under it.
func _add_skill(window: ArtWindow, choice: Dictionary, at: Vector2) -> void:
	var id: String = choice["id"]
	window.picture("ui/university/bar_green", at + BAR_ABOVE)
	window.label(Rect2(at + BAR_ABOVE, BAR), choice["name"])
	var bar := TextureRect.new()
	bar.position = at + BAR_BELOW
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	window.add_child(bar)
	price_bars[id] = bar
	price_labels[id] = window.label(Rect2(at + BAR_BELOW, BAR), "")
	var gold := TextureRect.new()
	gold.texture = AssetDB.get_texture(GOLD_ART) if AssetDB.has_texture(GOLD_ART) else null
	gold.position = at + BAR_BELOW
	gold.mouse_filter = Control.MOUSE_FILTER_IGNORE
	window.add_child(gold)
	price_icons[id] = gold
	var card := window.hotspot(Rect2(at, ICON), "", func() -> void:
		if _armed:
			buy(id), choice["icon"])
	InfoPopup.attach(card, InfoCards.card.bind(choice["name"], AssetDB.get_texture(choice["icon"]),
			[choice.get("description", "")] if not String(choice.get("description", "")).is_empty() else []))
	cards[id] = card


# Escape leaves; never System Options.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		if _armed:
			_armed = false
			chosen.emit("")
