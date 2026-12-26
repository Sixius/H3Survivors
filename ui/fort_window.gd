extends ArtWindow
## HoMM3's creature overview, opened from the Fort: each level's dwelling and its
## creature, animated, with its stats and how many it gains each Week as your
## ally. Right-click the creature or its growth to see where the growth comes from.

signal building_picked(building_id: String)
signal closed

const SIZE := Vector2(800, 600)
## Its places are in data/window_layouts.json (WindowLayout), window "fort".
const LAYOUT := "fort"

static var TITLE: Rect2:
	get: return WindowLayout.rect(LAYOUT, "title")
const BOXES: Array[Vector2] = [Vector2(10, 22), Vector2(404, 22), Vector2(10, 155), Vector2(404, 155),
		Vector2(10, 288), Vector2(404, 288), Vector2(206, 421)]
static var BOX: Vector2:
	get: return WindowLayout.size(LAYOUT, "box")
## Within a box.
static var NAME: Rect2:
	get: return WindowLayout.rect(LAYOUT, "name")
static var BUILDING: Rect2:
	get: return WindowLayout.rect(LAYOUT, "building")
static var BUILDING_NAME: Rect2:
	get: return WindowLayout.rect(LAYOUT, "building_name")
static var CREATURE: Rect2:
	get: return WindowLayout.rect(LAYOUT, "creature")
static var FEET: Vector2:
	get: return WindowLayout.point(LAYOUT, "feet")
static var STAT_ICONS: Vector2:
	get: return WindowLayout.point(LAYOUT, "stat_icons")
const STAT_TOPS: Array[float] = [4, 24, 45, 65, 86, 106]
static var STAT: Rect2:
	get: return WindowLayout.rect(LAYOUT, "stat")
static var STATUS: Rect2:
	get: return WindowLayout.rect(LAYOUT, "status")
static var EXIT: Rect2:
	get: return WindowLayout.rect(LAYOUT, "exit")
static var RESOURCE_BAR: Vector2:
	get: return WindowLayout.point(LAYOUT, "resource_bar")

var boxes: Array[ChoiceIcon] = []
var exit_button: HommButton


# A box for each of the Town's dwellings, with its creature, stats and growth.
func _init(town_id: String) -> void:
	super("ui/town/overview_bg", SIZE)
	# As in the game: the keep standing now, Fort to Castle.
	var keep := TownRules.newest_built(town_id, "fort")
	label(TITLE, TownRules.building_name(town_id, keep) if not keep.is_empty() else "Fort", &"HommHeading")
	var dwellings := TownRules.dwellings(town_id)
	var creatures := ContentFilter.creatures(town_id)
	for i in mini(dwellings.size(), BOXES.size()):
		var dwelling: Dictionary = dwellings[i]
		var at := BOXES[i]
		var data: Dictionary = {}
		for creature: Dictionary in creatures:
			if creature["id"] == dwelling["creature"]:
				data = creature
		var building := TownRules.building_name(town_id, dwelling["id"])
		var creature_name: String = data.get("name", String(dwelling["creature"]).capitalize())

		label(_in(at, NAME), creature_name)
		var icon := picture("town/%s/icon/%s" % [town_id, dwelling["id"]], at + BUILDING.position)
		if icon != null and not dwelling["built"]:
			icon.modulate = theme.get_color("town_unbuilt", "UIKit")
		label(_in(at, BUILDING_NAME), building)
		add_child(CreatureCard.stage(town_id, dwelling["creature"], _in(at, CREATURE), FEET))
		picture("ui/town/stat_icons", at + STAT_ICONS)
		if not data.is_empty():
			var stats: Array = [["Attack", data["att"]], ["Defense", data["def"]],
					["Damage", _damage(int(data["dmg_min"]), int(data["dmg_max"]))], ["Health", data["hp"]],
					["Speed", data["speed"]],
					["Growth", "+" + AllyGrowth.text(AllyGrowth.weekly(town_id, int(data["level"])))]]
			for row in stats.size():
				var rect := _in(at + Vector2(0, STAT_TOPS[row]), STAT)
				label(rect, stats[row][0], &"HommOutlinedLabel", HORIZONTAL_ALIGNMENT_LEFT)
				var value: Variant = stats[row][1]
				# JSON numbers arrive as floats.
				label(rect, str(int(value)) if value is float else str(value), &"HommOutlinedLabel",
						HORIZONTAL_ALIGNMENT_RIGHT)

		var id: String = dwelling["id"]
		var box := hotspot(Rect2(at, BOX), "%s: %s" % [building, creature_name],
				func() -> void: building_picked.emit(id))
		boxes.append(box)
		var creature: String = dwelling["creature"]
		InfoPopup.attach(box, func() -> Control: return CreatureCard.new(town_id, creature))
		var tier := i + 1
		# Inside the box, so a click still goes through to it.
		for rect: Rect2 in [CREATURE, Rect2(STAT.position + Vector2(0, STAT_TOPS[STAT_TOPS.size() - 1]), STAT.size)]:
			var spot := Control.new()
			spot.position = rect.position
			spot.size = rect.size
			spot.mouse_filter = Control.MOUSE_FILTER_PASS
			box.add_child(spot)
			InfoPopup.attach(spot, _growth_card.bind(town_id, tier, creature_name))

	var bar := ResourceDateBar.new(ResourceDateBar.Style.NARROW)
	bar.position = RESOURCE_BAR
	add_child(bar)
	status_bar(STATUS)
	exit_button = image_button("ui/exit", "OK", EXIT, UIText.t("Return to the Town"))
	exit_button.pressed.connect(func() -> void: closed.emit())


## Where a tier's weekly growth comes from.
static func _growth_card(town_id: String, tier: int, creature_name: String) -> HommWindow:
	var lines: Array = AllyGrowth.sources(town_id, tier).map(func(source: Dictionary) -> String:
		return "%s: +%s" % [source["name"], AllyGrowth.text(source["amount"])])
	lines.append(UIText.t("Each Week: +%s") % AllyGrowth.text(AllyGrowth.weekly(town_id, tier)))
	return InfoCards.card("%s growth" % creature_name, null, lines)


# "2-3", or "50" for one that always deals the same.
static func _damage(low: int, high: int) -> String:
	return str(low) if low == high else "%d-%d" % [low, high]


# A box placed within a dwelling's box.
func _in(origin: Vector2, rect: Rect2) -> Rect2:
	return Rect2(origin + rect.position, rect.size)
