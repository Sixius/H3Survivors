extends ArtWindow
## The Blacksmith's shop, opened from a built Blacksmith or the War Machine
## Factory on the map: the four war machines
## in a row, each with its price and a Gold icon, or "Bought", under it (red if it
## can't be paid).
## The picked one shows in the art's picture frame, with what it does; buy it for
## the next run only (WarMachines); opened with a run's Hero (the Factory), for
## this run, at once. Under the row, the picked one's two tick boxes (autobuy
## each run, show on New Game). When the picked one can be undone, Undo stands
## in Buy's place and gives back all it cost. During a run there are neither:
## a buy there is final.

signal closed

const SIZE := Vector2(395, 520)
## Its places are in data/window_layouts.json (WindowLayout), window "blacksmith".
const LAYOUT := "blacksmith"

static var TITLE: Rect2:
	get: return WindowLayout.rect(LAYOUT, "title")
## The art's picture frame, and its two text boxes.
static var PICTURE: Rect2:
	get: return WindowLayout.rect(LAYOUT, "picture")
static var DESCRIPTION: Rect2:
	get: return WindowLayout.rect(LAYOUT, "description")
static var STATE: Rect2:
	get: return WindowLayout.rect(LAYOUT, "state")
## The row of war machines under the boxes, centred, step apart.
const ROW_TOP := 318.0
const ROW_STEP := 82.0
static var SLOT: Vector2:
	get: return WindowLayout.size(LAYOUT, "slot")
## Under each war machine.
static var PRICE: Rect2:
	get: return WindowLayout.rect(LAYOUT, "price")
static var BUY: Rect2:
	get: return WindowLayout.rect(LAYOUT, "buy")
static var CLOSE: Rect2:
	get: return WindowLayout.rect(LAYOUT, "close")
static var STATUS: Rect2:
	get: return WindowLayout.rect(LAYOUT, "status")
## Between Buy and Close: the Town's Artifact Forge (Ultimate), when it has one.
static var FORGE: Rect2:
	get: return WindowLayout.rect(LAYOUT, "forge")
const GOLD_ART := "ui/resource_small/gold"
## The picked one's tick boxes, one under the other, lined up with Buy; the words after the box.
static var OPTION_AT: Vector2:
	get: return Vector2(BUY.position.x, 390)
const OPTION_STEP := 26.0
static var OPTION_BOX: Vector2:
	get: return WindowLayout.size(LAYOUT, "option_box")
const OPTION_TEXT_WIDTH := 200.0
const OPTION_ART := {true: "ui/check_on", false: "ui/check_off"}
const OPTION_LINES := {"autobuy": "Autobuy each run", "in_new_run": "Show in New Game"}

## By war machine id, in the order sold.
var slots: Dictionary[String, ChoiceIcon] = {}
var buy_button: HommButton
var close_button: HommButton
## By WarMachines.OPTIONS: the tick box of the picked war machine.
var option_spots: Dictionary[String, ChoiceIcon] = {}
## In Buy's place while the picked one can be undone: gives back all it cost.
var undo_button: HommButton
## Added by add_forge_button; null without it.
var forge_button: HommButton
var picked := ""
## What the window says about the picked one, for tests.
var state_text := ""

var _prices: Dictionary[String, Label] = {}
## The Gold icon after each price, hidden once bought.
var _gold_icons: Dictionary[String, TextureRect] = {}
var _picture := TextureRect.new()
var _description: Label
var _state: Label
## The run's Hero when opened during a run, else null.
var _hero: Hero
## How many of each may be had: 2 at the Weaponsmith.
var _most := 1
var _option_marks: Dictionary[String, TextureRect] = {}


## close_hint: what Close says it does (the War Machine Factory on the map opens
## this shop too). most: how many of each may be had; title: the shop's name
## (the Weaponsmith on the map sells a second of each).
func _init(close_hint := "Return to the Town", hero: Hero = null, most := 1, title := "Blacksmith") -> void:
	super("ui/town/build_bg", SIZE)
	_hero = hero
	_most = most
	label(TITLE, title, &"HommHeading")
	_picture.position = PICTURE.position
	_picture.size = PICTURE.size
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_picture)
	var sold := WarMachines.sold()
	for i in sold.size():
		var entry: Dictionary = sold[i]
		var id: String = entry["id"]
		var middle := SIZE.x / 2.0 + (i - (sold.size() - 1) / 2.0) * ROW_STEP
		var at := Vector2(roundf(middle - SLOT.x / 2.0), ROW_TOP)
		var spot := hotspot(Rect2(at, SLOT), entry["name"], _slot_pressed.bind(id), "artifact/" + id)
		# The frame stays on the picked one when the focus moves on.
		spot.focus_exited.connect(_show_picked)
		InfoPopup.attach(spot, InfoCards.war_machine.bind(id))
		slots[id] = spot
		_add_price(id, Rect2(at + PRICE.position, PRICE.size))
	_description = _wrapped(DESCRIPTION, &"HommOutlinedLabel")
	_state = _wrapped(STATE, &"HommOutlinedLabel")
	status_bar(STATUS)
	buy_button = image_button("ui/buy", "Buy", BUY, UIText.t("Buy it for this run") if _hero != null else UIText.t("Buy it for your next run"))
	buy_button.pressed.connect(buy)
	if _hero == null:
		for i in WarMachines.OPTIONS.size():
			_add_option(WarMachines.OPTIONS[i], OPTION_AT + Vector2(0, i * OPTION_STEP))
	undo_button = HommButton.new(UIText.t("Undo"), "")
	undo_button.custom_minimum_size = BUY.size
	undo_button.position = BUY.position
	undo_button.size = BUY.size
	undo_button.pressed.connect(undo)
	add_child(undo_button)
	close_button = image_button("ui/cancel", "Close", CLOSE, close_hint)
	close_button.pressed.connect(func() -> void: closed.emit())
	if not sold.is_empty():
		pick(sold[0]["id"])


## Adds the button to the Town's Artifact Forge; the Town screen opens it.
func add_forge_button() -> HommButton:
	if forge_button == null:
		forge_button = HommButton.new("Forge", UIText.t("Open the Artifact Forge"))
		forge_button.custom_minimum_size = FORGE.size
		forge_button.position = FORGE.position
		forge_button.size = FORGE.size
		add_child(forge_button)
		_link_focus()
	return forge_button


## Picks a war machine: its picture, words and boxes show.
func pick(id: String) -> void:
	picked = id
	_show_picked()
	_update()


# A war machine clicked: picked, and bought at once while quick_buy (Ctrl) is held.
func _slot_pressed(id: String) -> void:
	pick(id)
	if Input.is_action_pressed("quick_buy"):
		buy()


## Buys the picked war machine; false if it can't be bought.
func buy() -> bool:
	if not WarMachines.buy(picked, _hero, _most):
		return false
	AudioDB.play_sfx("sfx/build")
	_update()
	UIKit.refocus(self, [undo_button, buy_button, slots[picked]])
	return true


## Takes back the picked war machine, giving back all it cost; false if it
## can't be undone.
func undo() -> bool:
	if not can_undo(picked) or not WarMachines.undo(picked):
		return false
	_update()
	UIKit.refocus(self, [undo_button, buy_button, slots[picked]])
	return true


## Whether a buy of the war machine can be taken back here: one bought for the
## next run, never during a run.
func can_undo(id: String) -> bool:
	return _hero == null and id in SaveData.war_machines()


## Ticks or unticks one of the picked war machine's boxes (WarMachines.OPTIONS).
func toggle_option(option: String) -> void:
	if WarMachines.find(picked).is_empty():
		return
	SaveData.set_war_machine_option(picked, option, not SaveData.war_machine_option(picked, option))
	_update()


func _ready() -> void:
	_link_focus()


# Along the war machines, then down their boxes to the buttons.
func _link_focus() -> void:
	if is_inside_tree():
		UIKit.link_focus(find_children("*", "BaseButton", true, false))


# Frames the picked one, and the one with the keyboard.
func _show_picked() -> void:
	for id in slots:
		slots[id].set_chosen(id == picked or slots[id].has_focus())


# Prices, the picked one's picture, words and state, Buy or Undo, and its boxes.
func _update() -> void:
	var short := theme.get_color("town_unaffordable", "UIKit")
	for id in _prices:
		var status := WarMachines.status(id, _hero, _most)
		_prices[id].text = "Bought" if status == "bought" else UIText.t("Not sold") if status == "no_use" \
				else _price_text(WarMachines.find(id)["cost"])
		_gold_icons[id].visible = not status in ["bought", "no_use"] and WarMachines.find(id)["cost"].has("gold")
		if status == "unaffordable":
			_prices[id].add_theme_color_override("font_color", short)
		else:
			_prices[id].remove_theme_color_override("font_color")
	var entry := WarMachines.find(picked)
	var status := WarMachines.status(picked, _hero, _most) if not entry.is_empty() else ""
	var owned := WarMachines.owned(picked, _hero) if _hero != null and not entry.is_empty() else 0
	var when := UIText.t("this run") if _hero != null else UIText.t("your next run")
	_picture.texture = AssetDB.get_texture("artifact/" + picked) if not entry.is_empty() else null
	_description.text = entry.get("description", "")
	match status:
		"bought":
			state_text = UIText.t("%s: bought. It rides with you in %s.") % [entry["name"], when]
		"available":
			state_text = UIText.t("%s: rides with you in %s only.") % [entry["name"], when]
			if owned > 0:
				state_text = UIText.t("%s: one rides with you. A second rides with you in %s only.") % [entry["name"], when]
		"no_use":
			state_text = UIText.t("%s: your Ballistics already gives you as many.") % entry["name"]
		"unaffordable":
			state_text = UIText.t("%s: not enough resources.") % entry["name"]
		_:
			state_text = ""
	_state.text = state_text
	buy_button.set_enabled(status == "available")
	var refund := _price_text(entry.get("cost", {}))
	var undoable := not entry.is_empty() and can_undo(picked)
	undo_button.visible = undoable
	buy_button.visible = not undoable
	undo_button.hint = UIText.t("Undo the buy: get back %s Gold") % refund if entry.get("cost", {}).keys() == ["gold"] \
			else UIText.t("Undo the buy: get back %s") % refund
	for option: String in _option_marks:
		var on := not entry.is_empty() and SaveData.war_machine_option(picked, option)
		var art: String = OPTION_ART[on]
		_option_marks[option].texture = AssetDB.get_texture(art) if AssetDB.has_texture(art) else null
		option_spots[option].set_enabled(not entry.is_empty())
	_link_focus()


# A tick box at `at` with its words after it, all one place to press.
func _add_option(option: String, at: Vector2) -> void:
	var mark := TextureRect.new()
	mark.position = at
	mark.size = OPTION_BOX
	mark.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(mark)
	_option_marks[option] = mark
	var line: String = UIText.t(OPTION_LINES[option])
	label(Rect2(at + Vector2(OPTION_BOX.x + 4, 0), Vector2(OPTION_TEXT_WIDTH, OPTION_BOX.y)), line,
			&"HommOutlinedLabel", HORIZONTAL_ALIGNMENT_LEFT)
	var hint := UIText.t("Buy it again before every run, if you can pay") if option == "autobuy" \
			else UIText.t("Show it on New Game, to buy or undo there")
	option_spots[option] = hotspot(Rect2(at, Vector2(OPTION_BOX.x + 4 + OPTION_TEXT_WIDTH, OPTION_BOX.y)),
			hint, toggle_option.bind(option))


# The price and the Gold icon after it, centred in rect.
func _add_price(id: String, rect: Rect2) -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 2)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	row.position = rect.position
	row.size = rect.size
	var price := Label.new()
	price.theme_type_variation = &"HommOutlinedLabel"
	price.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(price)
	var icon := TextureRect.new()
	icon.texture = AssetDB.get_texture(GOLD_ART)
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	_prices[id] = price
	_gold_icons[id] = icon


# "2500" (the Gold icon follows), then other resources' amounts and names.
func _price_text(cost: Dictionary) -> String:
	var parts: Array[String] = []
	for resource: String in TownRules.RESOURCES:
		if cost.has(resource):
			parts.append(str(int(cost[resource])) if resource == "gold" else "%d %s" % [int(cost[resource]), resource.capitalize()])
	return ", ".join(parts)


# An empty label that wraps in its box.
func _wrapped(rect: Rect2, variation: StringName) -> Label:
	var line := label(rect, "", variation)
	line.clip_text = false
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return line
