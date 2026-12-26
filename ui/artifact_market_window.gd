extends ArtWindow
## The Black Market on the map, in HoMM3's Artifact Merchants window: pick one of
## your resources on the left (Gold at first) and an artifact on the right,
## each priced in the resource picked (red if it can't be paid), and Trade buys it. The art holds 7
## squares; the 8th and 9th (the Black Market's Relics) go either side of the
## 7th, framed with a copy of the art's own first square. Several may be bought
## in one visit; one sold leaves its square empty, with the Days until
## new stock in place of its price. Its Relics shine (RareShine).
##
## request: {title, stock: [artifact ids, "" for one sold], price: func(id, resource) -> int,
## buy: func(id, resource) -> bool}, as sell_artifacts.gd makes it.

signal closed

const MARKET := preload("res://ui/market_window.gd")
const BACKGROUND := "ui/market/artifacts_bg"
## An artifact's square within its slot, and the one at the bottom.
const ARTIFACT := Vector2(13, -1)
const GET_ARTIFACT := Vector2(14, -2)
const ARTIFACT_SIZE := Vector2(44, 44)
## The slots past the art's 7, beside the last row's one.
const EXTRA_SLOTS: Array[Vector2] = [Vector2(0, 158), Vector2(166, 158)]
## A square and its price box on the art, from a slot's corner, copied for them.
const FRAME := Rect2(0, -3, 69, 70)
const HINT_START := "Pick a resource of yours on the left, then the artifact you want on the right."
const HINT_DONE := "Done. Anything else?"
## Always the last line of what the trader says.
const RESTOCK := "New stock comes only next Month."

var give := "gold"
## The artifact picked, "" for none.
var wanted := ""
var give_slots: Dictionary[String, ChoiceIcon] = {}
## By position in the stock; an empty square once sold.
var artifact_slots: Array[ChoiceIcon] = []
## The glints by position in the stock, for the rare ones still for sale.
var shines: Dictionary[int, RareShine] = {}
var trade_button: HommButton
var exit_button: HommButton
## What the trader says, for tests.
var trader_text := ""

var _request: Dictionary
var _stock: Array = []
var _give_amounts: Dictionary[String, Label] = {}
var _prices: Array[Label] = []
var _pictures: Array[TextureRect] = []
var _trader: Label
var _showcases: Array[Dictionary] = []
var _bought := false


# Lays out the resources, the artifacts with their prices, the two showcases,
# the trader's words and the buttons.
func _init(request: Dictionary) -> void:
	super(BACKGROUND, MARKET.SIZE)
	_request = request
	_stock = (request["stock"] as Array).duplicate()
	label(MARKET.TITLE, String(request["title"]), &"HommHeading")
	_trader = label(MARKET.TRADER, "")
	_trader.clip_text = false
	_trader.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label(MARKET.GIVE_HEADING, UIText.t("Kingdom Resources"))
	label(MARKET.GET_HEADING, UIText.t("Artifacts for Sale"))
	for i in TownRules.RESOURCES.size():
		var resource := TownRules.RESOURCES[i]
		var at: Vector2 = MARKET.GIVE_PANEL + MARKET.SLOTS[i]
		picture("ui/resource/" + resource, at + MARKET.ICON)
		_give_amounts[resource] = label(_in(at, MARKET.AMOUNT), "")
		var spot := hotspot(Rect2(at, MARKET.SLOT), "Pay in %s" % resource.capitalize(), pick_give.bind(resource))
		spot.focus_exited.connect(_show_picked)
		InfoPopup.attach(spot, InfoCards.resource.bind(resource))
		give_slots[resource] = spot
	var slots: Array = MARKET.SLOTS + EXTRA_SLOTS
	for i in mini(_stock.size(), slots.size()):
		var at: Vector2 = MARKET.GET_PANEL + slots[i]
		if i >= MARKET.SLOTS.size():
			_add_frame(at)
		_pictures.append(picture("artifact/" + String(_stock[i]), at + ARTIFACT))
		if RareShine.is_rare(String(_stock[i])):
			shines[i] = RareShine.new(Rect2(at + ARTIFACT, ARTIFACT_SIZE))
			add_child(shines[i])
		_prices.append(label(_in(at, MARKET.AMOUNT), ""))
		var artifact_name: String = ArtifactManager.find(_stock[i]).get("name", _stock[i])
		var spot := hotspot(Rect2(at, MARKET.SLOT), "" if String(_stock[i]).is_empty() else "Buy the %s" % artifact_name, pick_wanted.bind(i))
		spot.focus_exited.connect(_show_picked)
		InfoPopup.attach(spot, func() -> Control:
			return InfoCards.artifact(String(_stock[i])) if not String(_stock[i]).is_empty() else null)
		artifact_slots.append(spot)
	for at: Vector2 in [MARKET.GIVE_SHOWCASE + MARKET.ICON, MARKET.GET_SHOWCASE + GET_ARTIFACT]:
		var icon := TextureRect.new()
		icon.position = at
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(icon)
		_showcases.append({"icon": icon})
	_showcases[0]["amount"] = label(_in(MARKET.GIVE_SHOWCASE, MARKET.AMOUNT), "")
	status_bar(MARKET.STATUS)
	trade_button = image_button("ui/market/trade", "Trade", MARKET.TRADE, UIText.t("Buy the artifact"))
	trade_button.pressed.connect(buy)
	exit_button = image_button("ui/market/ok", "OK", MARKET.OK, UIText.t("Return to the map"))
	exit_button.pressed.connect(func() -> void: closed.emit())
	_show_picked()
	_update()


# The resource picked takes the keyboard.
func _ready() -> void:
	give_slots[give].grab_focus.call_deferred()


## Picks the resource to pay in.
func pick_give(resource: String) -> void:
	give = resource
	_bought = false
	_show_picked()
	_update()


## Picks the artifact in that square; a sold square picks none.
func pick_wanted(index: int) -> void:
	wanted = String(_stock[index]) if index < _stock.size() else ""
	_bought = false
	_show_picked()
	_update()


## Buys the artifact picked with the resource picked; false if it can't be.
func buy() -> bool:
	if wanted.is_empty() or not _request["buy"].call(wanted, give):
		return false
	AudioDB.play_sfx(MARKET.TRADE_SOUND)
	var index := _stock.find(wanted)
	_stock[index] = ""
	_pictures[index].texture = null
	artifact_slots[index].hint = ""
	if shines.has(index):
		shines[index].queue_free()
		shines.erase(index)
	wanted = ""
	_bought = true
	_show_picked()
	_update()
	UIKit.refocus(self, [give_slots[give]])
	return true


## What the artifact costs in the resource, 0 for a sold square.
func price(index: int, resource: String) -> int:
	var id := String(_stock[index])
	return 0 if id.is_empty() else int(_request["price"].call(id, resource))


# Frames the picks, and the square with the keyboard.
func _show_picked() -> void:
	for resource in give_slots:
		give_slots[resource].set_chosen(resource == give or give_slots[resource].has_focus())
	for i in artifact_slots.size():
		artifact_slots[i].set_chosen((not wanted.is_empty() and _stock[i] == wanted) or artifact_slots[i].has_focus())


# Amounts, prices, the showcases and what the trader says; Trade works when
# the artifact can be paid for.
func _update() -> void:
	var owned := SaveData.resources()
	for resource in give_slots:
		_give_amounts[resource].text = str(int(owned.get(resource, 0)))
	for i in _prices.size():
		var asked := price(i, give)
		_prices[i].text = days_text(Calendar.days_to_next_month()) if String(_stock[i]).is_empty() else str(asked)
		MARKET.mark_short(_prices[i], int(owned.get(give, 0)) < asked)
	var cost := price(_stock.find(wanted), give) if not wanted.is_empty() else 0
	var can_pay := cost > 0 and int(owned.get(give, 0)) >= cost
	_showcases[0]["icon"].texture = AssetDB.get_texture("ui/resource/" + give) if not wanted.is_empty() else null
	_showcases[0]["amount"].text = str(cost) if not wanted.is_empty() else ""
	_showcases[1]["icon"].texture = AssetDB.get_texture("artifact/" + wanted) if not wanted.is_empty() else null
	if not wanted.is_empty():
		var artifact_name: String = ArtifactManager.find(wanted).get("name", wanted)
		trader_text = UIText.t("The %s is yours for %d %s.") % [artifact_name, cost, give.capitalize()]
		if not can_pay:
			trader_text += " " + UIText.t("You have too little.")
	else:
		trader_text = UIText.t(HINT_DONE) if _bought else UIText.t(HINT_START)
	trader_text += "\n" + UIText.t(RESTOCK)
	_trader.text = UIKit.balanced(trader_text, MARKET.TRADER.size.x, _trader.theme_type_variation)
	trade_button.set_enabled(can_pay)


## How long a sold square waits for new stock: "12 Days".
static func days_text(days: int) -> String:
	return UIText.t("1 Day") if days == 1 else UIText.t("%d Days") % days


# A copy of the art's first artifact square and price box, for a slot it lacks.
func _add_frame(at: Vector2) -> void:
	if not AssetDB.has_texture(BACKGROUND):
		return
	var frame := AtlasTexture.new()
	frame.atlas = AssetDB.get_texture(BACKGROUND)
	frame.region = Rect2(MARKET.GET_PANEL + MARKET.SLOTS[0] + FRAME.position, FRAME.size)
	var art := TextureRect.new()
	art.texture = frame
	art.position = at + FRAME.position
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(art)


# A rect given from a slot's corner, on the window.
func _in(origin: Vector2, rect: Rect2) -> Rect2:
	return Rect2(origin + rect.position, rect.size)
