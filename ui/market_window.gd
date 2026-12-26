extends ArtWindow
## HoMM3's Marketplace, opened from a built Marketplace: pick a resource of yours
## on the left and one to get on the right, choose how many lots with the slider,
## and trade. The rate is the game's for one Marketplace (MarketRules), or the
## one given: the Trading Post on the map opens it at its own.

signal closed

const SIZE := Vector2(601, 593)
## Its places are in data/window_layouts.json (WindowLayout), window "market".
const LAYOUT := "market"

static var TITLE: Rect2:
	get: return WindowLayout.rect(LAYOUT, "title")
static var TRADER: Rect2:
	get: return WindowLayout.rect(LAYOUT, "trader")
static var GIVE_HEADING: Rect2:
	get: return WindowLayout.rect(LAYOUT, "give_heading")
static var GET_HEADING: Rect2:
	get: return WindowLayout.rect(LAYOUT, "get_heading")
## The two panels of resources, and each resource's place in them, as the game
## lays them out: two rows of three, Gold alone below.
static var GIVE_PANEL: Vector2:
	get: return WindowLayout.point(LAYOUT, "give_panel")
static var GET_PANEL: Vector2:
	get: return WindowLayout.point(LAYOUT, "get_panel")
const SLOTS: Array[Vector2] = [Vector2(0, 0), Vector2(83, 0), Vector2(166, 0),
		Vector2(0, 79), Vector2(83, 79), Vector2(166, 79), Vector2(83, 158)]
static var SLOT: Vector2:
	get: return WindowLayout.size(LAYOUT, "slot")
## Within a slot.
static var ICON: Vector2:
	get: return WindowLayout.point(LAYOUT, "icon")
static var AMOUNT: Rect2:
	get: return WindowLayout.rect(LAYOUT, "amount")
## The amounts being traded, at the bottom.
static var GIVE_SHOWCASE: Vector2:
	get: return WindowLayout.point(LAYOUT, "give_showcase")
static var GET_SHOWCASE: Vector2:
	get: return WindowLayout.point(LAYOUT, "get_showcase")
## The slider's arrows sit at its ends; the knob runs between them.
static var SLIDER: Rect2:
	get: return WindowLayout.rect(LAYOUT, "slider")
const ARROW := 16.0
static var MAX: Rect2:
	get: return WindowLayout.rect(LAYOUT, "max")
static var TRADE: Rect2:
	get: return WindowLayout.rect(LAYOUT, "trade")
static var OK: Rect2:
	get: return WindowLayout.rect(LAYOUT, "ok")
static var STATUS: Rect2:
	get: return WindowLayout.rect(LAYOUT, "status")

const TRADE_SOUND := "sfx/pickup_1"
const HINT_START := "Pick a resource of yours on the left, then the one you want on the right."
const HINT_DONE := "Done. Anything else?"

## By resource, in TownRules.RESOURCES order.
var give_slots: Dictionary[String, ChoiceIcon] = {}
var get_slots: Dictionary[String, ChoiceIcon] = {}
var slider: TradeSlider
var max_button: HommButton
var trade_button: HommButton
var exit_button: HommButton
var give := ""
var get_resource := ""
## The rate, 0 for the Marketplace's own.
var rate := 0.0
## What the trader says, for tests.
var trader_text := ""

var _give_amounts: Dictionary[String, Label] = {}
var _get_amounts: Dictionary[String, Label] = {}
var _trader: Label
var _showcases: Array[Dictionary] = []
## A trade was just made: the trader says so until the slider moves or another
## resource is picked.
var _traded := false


# Lays out both panels of resources, the showcases, the slider and the buttons.
# trade_rate 0 is the Marketplace's own.
func _init(title := "Marketplace", exit_hint := "Return to the Town", trade_rate := 0.0) -> void:
	super("ui/market/bg", SIZE)
	rate = trade_rate
	label(TITLE, title, &"HommHeading")
	_trader = label(TRADER, "")
	_trader.clip_text = false
	_trader.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label(GIVE_HEADING, UIText.t("Kingdom Resources"))
	label(GET_HEADING, UIText.t("Available for Trade"))
	for i in TownRules.RESOURCES.size():
		var resource := TownRules.RESOURCES[i]
		_add_slot(GIVE_PANEL + SLOTS[i], resource, true)
		_add_slot(GET_PANEL + SLOTS[i], resource, false)
	for at: Vector2 in [GIVE_SHOWCASE, GET_SHOWCASE]:
		var icon := TextureRect.new()
		icon.position = at + ICON
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(icon)
		_showcases.append({"icon": icon, "amount": label(_in(at, AMOUNT), "")})

	_arrow("ui/market/left", "Fewer", Vector2(SLIDER.position.x, SLIDER.position.y), -1)
	_arrow("ui/market/right", "More", Vector2(SLIDER.end.x - ARROW, SLIDER.position.y), 1)
	slider = TradeSlider.new(Vector2(SLIDER.size.x - 2.0 * ARROW, SLIDER.size.y))
	slider.position = SLIDER.position + Vector2(ARROW, 0)
	slider.changed.connect(func(value: int) -> void:
		if value > 0:
			_traded = false
		_update())
	add_child(slider)

	status_bar(STATUS)
	max_button = image_button("ui/market/max", "Max", MAX, UIText.t("Trade as much as you can"))
	max_button.pressed.connect(func() -> void: slider.set_value(slider.max_value))
	trade_button = image_button("ui/market/trade", "Trade", TRADE, UIText.t("Make the trade"))
	trade_button.pressed.connect(make_trade)
	exit_button = image_button("ui/market/ok", "OK", OK, UIText.t(exit_hint))
	exit_button.pressed.connect(func() -> void: closed.emit())
	_update()


## Picks the resource to give.
func pick_give(resource: String) -> void:
	give = resource
	_picked()


## Picks the resource to get.
func pick_get(resource: String) -> void:
	get_resource = resource
	_picked()


## Makes the trade the slider shows; false if there is nothing to trade.
func make_trade() -> bool:
	if not MarketRules.trade(give, get_resource, slider.value, rate):
		return false
	# The game's sound of resources picked up, not the builders'.
	AudioDB.play_sfx(TRADE_SOUND)
	_traded = true
	slider.set_range(MarketRules.max_lots(give, get_resource, rate))
	_update()
	UIKit.refocus(self, [slider if slider.max_value > 0 else null, give_slots[give]])
	return true


# A resource's icon, amount and place to press, in the give or get panel.
func _add_slot(at: Vector2, resource: String, giving: bool) -> void:
	picture("ui/resource/" + resource, at + ICON)
	var amount := label(_in(at, AMOUNT), "")
	var hint := ("Give %s" if giving else "Get %s") % resource.capitalize()
	var spot := hotspot(Rect2(at, SLOT), hint, (pick_give if giving else pick_get).bind(resource))
	# The frame stays on the picked ones when the focus moves on.
	spot.focus_exited.connect(_show_picked)
	InfoPopup.attach(spot, InfoCards.resource.bind(resource))
	if giving:
		give_slots[resource] = spot
		_give_amounts[resource] = amount
	else:
		get_slots[resource] = spot
		_get_amounts[resource] = amount


# A small arrow that moves the slider by one lot.
func _arrow(art: String, text: String, at: Vector2, step: int) -> void:
	var button := image_button(art, text, Rect2(at, Vector2(ARROW, ARROW)), "%s lots" % text)
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(func() -> void: slider.set_value(slider.value + step))


# A new pair: the slider's top is what can be traded now.
func _picked() -> void:
	_traded = false
	slider.set_range(MarketRules.max_lots(give, get_resource, rate) if not give.is_empty() else 0)
	_show_picked()
	_update()


# Frames the picks, and the slot with the keyboard.
func _show_picked() -> void:
	for resource in give_slots:
		give_slots[resource].set_chosen(resource == give or give_slots[resource].has_focus())
		get_slots[resource].set_chosen(resource == get_resource or get_slots[resource].has_focus())


# Everything that depends on what is picked, owned and on the slider.
func _update() -> void:
	var owned := SaveData.resources()
	for resource in give_slots:
		_give_amounts[resource].text = str(int(owned.get(resource, 0)))
		_get_amounts[resource].text = "" if give.is_empty() else MarketRules.rate_text(give, resource, rate)
	var lot := MarketRules.offer(give, get_resource, rate)
	var can_trade := lot.x > 0
	var pair: Array[String] = [give, get_resource]
	for i in _showcases.size():
		var showcase := _showcases[i]
		var icon: TextureRect = showcase["icon"]
		icon.texture = AssetDB.get_texture("ui/resource/" + pair[i]) if can_trade else null
		showcase["amount"].text = str((lot.x if i == 0 else lot.y) * slider.value) if can_trade else ""
	if _traded:
		trader_text = UIText.t(HINT_DONE)
	elif can_trade:
		trader_text = UIText.t("I can offer you %d %s for %d %s.") % [lot.y, get_resource.capitalize(),
				lot.x, give.capitalize()]
	else:
		trader_text = UIText.t(HINT_START)
	_trader.text = UIKit.balanced(trader_text, TRADER.size.x, _trader.theme_type_variation)
	max_button.set_enabled(can_trade and slider.max_value > 0)
	trade_button.set_enabled(can_trade and slider.value > 0)


## A price in red while it can't be paid, as at the Blacksmith.
static func mark_short(price: Label, short: bool) -> void:
	if short:
		price.add_theme_color_override("font_color", UIKit.theme().get_color("town_unaffordable", "UIKit"))
	else:
		price.remove_theme_color_override("font_color")


# A rect given from a slot's corner, on the window.
func _in(origin: Vector2, rect: Rect2) -> Rect2:
	return Rect2(origin + rect.position, rect.size)


## How many lots to trade: a knob on the track painted on the window. Click or
## drag it, turn the mouse wheel over it, or use left and right while it has
## the focus.
class TradeSlider extends Control:
	signal changed(value: int)

	const KNOB := "ui/market/knob"
	const KNOB_SIZE := 16.0
	## Lots a turn of the mouse wheel adds or takes.
	const WHEEL_STEPS := {MOUSE_BUTTON_WHEEL_UP: 1, MOUSE_BUTTON_WHEEL_RIGHT: 1,
			MOUSE_BUTTON_WHEEL_DOWN: -1, MOUSE_BUTTON_WHEEL_LEFT: -1}

	var value := 0
	var max_value := 0
	var _knob: Texture2D

	# A track of that size, which takes the keyboard.
	func _init(box: Vector2) -> void:
		size = box
		custom_minimum_size = box
		focus_mode = Control.FOCUS_ALL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		_knob = AssetDB.get_texture(KNOB) if AssetDB.has_texture(KNOB) else null
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)

	## A new top; the knob goes back to the start.
	func set_range(top: int) -> void:
		max_value = maxi(top, 0)
		value = 0
		queue_redraw()
		changed.emit(value)

	## Moves the knob, kept between 0 and the top.
	func set_value(to: int) -> void:
		to = clampi(to, 0, max_value)
		if to == value:
			return
		value = to
		queue_redraw()
		changed.emit(value)

	# Click or drag puts the knob there; the wheel and left/right move it by one.
	func _gui_input(event: InputEvent) -> void:
		var dragging: bool = event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT
		var clicked: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
		if (dragging or clicked) and max_value > 0:
			var travel := maxf(size.x - KNOB_SIZE, 1.0)
			set_value(roundi(clampf((event.position.x - KNOB_SIZE / 2.0) / travel, 0.0, 1.0) * max_value))
			accept_event()
		elif event is InputEventMouseButton and event.pressed and event.button_index in WHEEL_STEPS:
			# The mouse wheel moves the knob one lot at a time.
			set_value(value + WHEEL_STEPS[event.button_index])
			accept_event()
		elif UIKit.steps(event, "ui_left") and value > 0:
			set_value(value - 1)
			accept_event()
		elif UIKit.steps(event, "ui_right") and value < max_value:
			set_value(value + 1)
			accept_event()
		elif UIKit.rests(event) and value > 0 and value < max_value:
			accept_event()

	# The knob along the track (greyed with nothing to trade), framed with the keyboard.
	func _draw() -> void:
		var ratio := float(value) / max_value if max_value > 0 else 0.0
		var at := Vector2(roundf(ratio * (size.x - KNOB_SIZE)), 0)
		if _knob != null:
			draw_texture(_knob, at, Color.WHITE if max_value > 0 else Color(1, 1, 1, 0.5))
		else:
			draw_rect(Rect2(at, Vector2(KNOB_SIZE, size.y)), Color(0.8, 0.7, 0.4))
		if has_focus():
			draw_rect(Rect2(Vector2.ZERO, size), get_theme_color("town_focus", "UIKit"), false, 2.0)
