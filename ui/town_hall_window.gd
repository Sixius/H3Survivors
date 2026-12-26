extends ArtWindow
## HoMM3's Town Hall: every building in its box. Picking one with a use here
## asks for its window.

signal building_picked(building_id: String)
signal closed

const SIZE := Vector2(800, 600)
## Its places are in data/window_layouts.json (WindowLayout), window "town_hall".
const LAYOUT := "town_hall"

static var TITLE: Rect2:
	get: return WindowLayout.rect(LAYOUT, "title")
const ROW_TOP := 35.0
const ROW_STEP := 104.0
const COLUMN_STEP := 194.0
static var RESOURCE_BAR: Vector2:
	get: return WindowLayout.point(LAYOUT, "resource_bar")
static var STATUS: Rect2:
	get: return WindowLayout.rect(LAYOUT, "status")
static var EXIT: Rect2:
	get: return WindowLayout.rect(LAYOUT, "exit")

var cards: Array[BuildingCard] = []
var exit_button: HommButton


# The Town's buildings in HoMM3's rows, each row centred.
func _init(town_id: String) -> void:
	super("town/%s/hall_bg" % town_id, SIZE)
	# As in the game: the hall standing now, Village Hall to Capitol.
	var hall := TownRules.newest_built(town_id, "village_hall")
	label(TITLE, TownRules.building_name(town_id, hall) if not hall.is_empty() else UIText.t("Town Hall"), &"HommHeading")
	var slots := TownRules.hall_slots(town_id)
	var in_row := {}
	for slot: Dictionary in slots:
		in_row[slot["row"]] = int(in_row.get(slot["row"], 0)) + 1
	for slot: Dictionary in slots:
		var count: int = in_row[slot["row"]]
		var card := BuildingCard.new(town_id, slot["id"])
		var left := SIZE.x / 2.0 - count * BuildingCard.BOX.x / 2.0 - (count - 1) * (COLUMN_STEP - BuildingCard.BOX.x) / 2.0
		card.position = Vector2(left + COLUMN_STEP * slot["col"], ROW_TOP + ROW_STEP * slot["row"])
		if slot["used"]:
			card.pressed.connect(func() -> void: building_picked.emit(card.building_id))
		add_child(card)
		cards.append(card)
		InfoPopup.attach(card, InfoCards.building.bind(town_id, card.building_id))

	var bar := ResourceDateBar.new(ResourceDateBar.Style.NARROW)
	bar.position = RESOURCE_BAR
	add_child(bar)
	status_bar(STATUS)
	exit_button = image_button("ui/exit", "OK", EXIT, UIText.t("Return to the Town"))
	exit_button.pressed.connect(func() -> void: closed.emit())


## The box to start on: the first that has a use here.
func first_card() -> BuildingCard:
	for card in cards:
		if card.status != "unused":
			return card
	return cards[0] if not cards.is_empty() else null
