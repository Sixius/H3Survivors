extends ArtWindow
## HoMM3's recruit window, for the Freelancer's Guild: its creatures on cards
## in a row, each animated in front of its Town; pick one, choose how many with
## the slider (or Max) and Recruit. The window stays open, so other kinds can
## be hired too; Cancel closes it.
##
## request: {title, offers: [{id, town, name, available, price}], buy:
## func(id, count) -> bool}, as hire_creatures.gd makes it. Its offers are the
## guild's own, so what is left shows as they are hired.

signal closed

const MARKET := preload("res://ui/market_window.gd")
const BACKGROUND := "ui/recruit/bg"
const SIZE := Vector2(485, 395)
## Its places are in data/window_layouts.json (WindowLayout), window "recruit".
const LAYOUT := "recruit"

static var TITLE: Rect2:
	get: return WindowLayout.rect(LAYOUT, "title")
static var CARD: Vector2:
	get: return WindowLayout.size(LAYOUT, "card")
const CARDS_TOP := 64.0
## The space between cards, at most.
const CARD_GAP := 18.0
static var STAGE_FEET: Vector2:
	get: return WindowLayout.point(LAYOUT, "stage_feet")
static var AVAILABLE_TITLE: Rect2:
	get: return WindowLayout.rect(LAYOUT, "available_title")
static var AVAILABLE: Rect2:
	get: return WindowLayout.rect(LAYOUT, "available")
static var RECRUIT_TITLE: Rect2:
	get: return WindowLayout.rect(LAYOUT, "recruit_title")
static var RECRUIT: Rect2:
	get: return WindowLayout.rect(LAYOUT, "recruit")
## The cost per troop and total cost boxes: the title band, the icon, the value band.
const COST_BOXES: Array[float] = [65.0, 323.0]
static var COST_TITLE: Rect2:
	get: return WindowLayout.rect(LAYOUT, "cost_title")
static var COST_ICON: Vector2:
	get: return WindowLayout.point(LAYOUT, "cost_icon")
static var COST_VALUE: Rect2:
	get: return WindowLayout.rect(LAYOUT, "cost_value")
static var SLIDER: Rect2:
	get: return WindowLayout.rect(LAYOUT, "slider")
const ARROW := 16.0
static var MAX: Rect2:
	get: return WindowLayout.rect(LAYOUT, "max")
static var BUY: Rect2:
	get: return WindowLayout.rect(LAYOUT, "buy")
static var CANCEL: Rect2:
	get: return WindowLayout.rect(LAYOUT, "cancel")
static var STATUS: Rect2:
	get: return WindowLayout.rect(LAYOUT, "status")
const BUY_SOUND := "sfx/pickup_1"

var cards: Array[ChoiceIcon] = []
var slider: Control
var max_button: HommButton
var buy_button: HommButton
var cancel_button: HommButton
## The offer picked, by index.
var picked := 0

var _request: Dictionary
var _offers: Array
var _title: Label
var _available: Label
var _recruit: Label
var _costs: Array[Label] = []


# Lays out the cards, the counts and costs, the slider with its arrows and the
# buttons, and picks the first offer.
func _init(request: Dictionary) -> void:
	super(BACKGROUND, SIZE)
	_request = request
	_offers = request["offers"]
	_title = label(TITLE, "", &"HommHeading")
	var gap := minf(CARD_GAP, (SIZE.x - 50.0 - CARD.x * _offers.size()) / maxf(_offers.size() - 1, 1))
	var left := SIZE.x / 2.0 - (CARD.x * _offers.size() + gap * (_offers.size() - 1)) / 2.0
	for i in _offers.size():
		var offer: Dictionary = _offers[i]
		var at := Vector2(roundf(left + i * (CARD.x + gap)), CARDS_TOP)
		add_child(CreatureCard.stage(offer["town"], offer["id"], Rect2(at + Vector2.ONE, CARD - Vector2(2, 2)),
				STAGE_FEET))
		var card := hotspot(Rect2(at, CARD), UIText.t("Recruit %s") % offer["name"], pick.bind(i))
		card.focus_exited.connect(_show_picked)
		# Hired stacks don't grow.
		InfoPopup.attach(card, func() -> Control: return CreatureCard.new(offer["town"], offer["id"], null, null, 0.0))
		cards.append(card)
	label(AVAILABLE_TITLE, UIText.t("Available"))
	_available = label(AVAILABLE, "")
	label(RECRUIT_TITLE, UIText.t("Recruit"))
	_recruit = label(RECRUIT, "")
	for i in COST_BOXES.size():
		var x := COST_BOXES[i]
		label(Rect2(COST_TITLE.position + Vector2(x, 0), COST_TITLE.size),
				UIText.t("Cost Per Troop" if i == 0 else "Total Cost"))
		picture("ui/resource/gold", COST_ICON + Vector2(x, 0))
		_costs.append(label(Rect2(COST_VALUE.position + Vector2(x, 0), COST_VALUE.size), ""))
	_arrow("ui/market/left", "Fewer", SLIDER.position, -1)
	_arrow("ui/market/right", "More", Vector2(SLIDER.end.x - ARROW, SLIDER.position.y), 1)
	slider = MARKET.TradeSlider.new(Vector2(SLIDER.size.x - 2.0 * ARROW, SLIDER.size.y))
	slider.position = SLIDER.position + Vector2(ARROW, 0)
	slider.changed.connect(func(_value: int) -> void: _update())
	add_child(slider)
	status_bar(STATUS)
	max_button = image_button("ui/market/max", "Max", MAX, UIText.t("As many as you can pay for"))
	max_button.pressed.connect(func() -> void: slider.set_value(slider.max_value))
	buy_button = image_button("ui/recruit/buy", "Recruit", BUY, UIText.t("Recruit these creatures"))
	buy_button.pressed.connect(recruit)
	cancel_button = image_button("ui/recruit/cancel", "Cancel", CANCEL, UIText.t("Return to the map"))
	cancel_button.pressed.connect(func() -> void: closed.emit())
	pick(0)


# The picked card takes the keyboard.
func _ready() -> void:
	if not cards.is_empty():
		cards[picked].grab_focus.call_deferred()


## Picks an offer; the slider starts at one if any can be hired.
func pick(index: int) -> void:
	picked = clampi(index, 0, maxi(_offers.size() - 1, 0))
	slider.set_range(most())
	if slider.max_value > 0:
		slider.set_value(1)
	_show_picked()
	_update()


## How many of the picked kind can be hired now: as many as are left and paid for.
func most() -> int:
	if _offers.is_empty():
		return 0
	var offer: Dictionary = _offers[picked]
	var price := maxi(int(offer["price"]), 1)
	return mini(int(offer["available"]), int(SaveData.resources().get("gold", 0)) / price)


## Hires what the slider shows; false if nothing is.
func recruit() -> bool:
	if _offers.is_empty() or slider.value <= 0:
		return false
	if not _request["buy"].call(_offers[picked]["id"], slider.value):
		return false
	AudioDB.play_sfx(BUY_SOUND)
	pick(picked)
	UIKit.refocus(self, [buy_button, cards[picked]])
	return true


# A small arrow that moves the slider by one.
func _arrow(art: String, text: String, at: Vector2, step: int) -> void:
	var button := image_button(art, text, Rect2(at, Vector2(ARROW, ARROW)), text)
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(func() -> void: slider.set_value(slider.value + step))


# Frames the picked card, and the one with the keyboard.
func _show_picked() -> void:
	for i in cards.size():
		cards[i].set_chosen(i == picked or cards[i].has_focus())


# The title, counts and costs of the picked offer; the buttons work when they can.
func _update() -> void:
	if _offers.is_empty():
		return
	var offer: Dictionary = _offers[picked]
	_title.text = UIText.t("Recruit %s") % offer["name"]
	_available.text = str(int(offer["available"]))
	_recruit.text = str(slider.value)
	_costs[0].text = str(int(offer["price"]))
	MARKET.mark_short(_costs[0], int(SaveData.resources().get("gold", 0)) < int(offer["price"]))
	_costs[1].text = str(int(offer["price"]) * slider.value)
	max_button.set_enabled(slider.max_value > 0)
	buy_button.set_enabled(slider.value > 0)
