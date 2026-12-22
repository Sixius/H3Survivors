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
##
## request: {title, speech, picture (asset id), cost: {resource: amount},
## choices: [{id, icon, name, description}], status: func(id) -> String
## ("learned", "available", "poor" or "blocked"), buy: func(id) -> bool}.

## "" as OK closes it.
signal chosen(choice: String)

const SIZE := Vector2(465, 388)
const TEXTS := "text/university"
## Its places are in data/window_layouts.json (WindowLayout), window "university".
const LAYOUT := "university"

static var PICTURE_MIDDLE: Vector2:
	get: return WindowLayout.point(LAYOUT, "picture_middle")
static var SPEECH: Rect2:
	get: return WindowLayout.rect(LAYOUT, "speech")
static var FIRST_ICON: Vector2:
	get: return WindowLayout.point(LAYOUT, "first_icon")
const ICON_STEP := 104.0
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
const LEARNED := "Learned"
const PRICE := "%d gold"

## By skill id, for tests and the bot.
var cards: Dictionary[String, ChoiceIcon] = {}
var ok_button: HommButton
## Each skill's price bar and its words, by skill id.
var price_bars: Dictionary[String, TextureRect] = {}
var price_labels: Dictionary[String, Label] = {}

var _request: Dictionary = {}
var _armed := false


## What the window offers (see the request above).
func setup(request: Dictionary) -> void:
	_request = request


# Lays out the title, picture, clerk's words, the skills and OK; a key held
# from play can't buy at once.
func _ready() -> void:
	var center := UIKit.center_window(self)
	var window := ArtWindow.new("ui/university/window", SIZE)
	center.add_child(window)
	var texts: Dictionary = AssetDB.get_texts(TEXTS)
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
	for i in mini(choices.size(), 4):
		_add_skill(window, choices[i], FIRST_ICON + Vector2(ICON_STEP * i, 0))
	ok_button = window.image_button("ui/ok", "OK", OK, UIText.t("Leave the University"))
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
		price_labels[id].text = UIText.t(LEARNED) if state == "learned" else UIText.t(PRICE) % gold
		match state:
			"learned":
				cards[id].hint = UIText.t("%s: learned") % choice["name"]
			"poor":
				cards[id].hint = UIText.t("Not enough Gold: %d needed.") % gold
			"blocked":
				cards[id].hint = GameText.line(TEXTS, "blocked", "No room is left for another skill.")
			_:
				cards[id].hint = UIText.t("Learn Basic %s for %d Gold") % [choice["name"], gold]
		cards[id].refresh_hint()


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
