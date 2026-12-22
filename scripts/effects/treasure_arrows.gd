class_name TreasureArrows
extends Node2D
## The Cartographer's arrows: HoMM3's green arrows of a
## Hero's path stand round the Hero, one toward each buried treasure (the Grail
## or the Artifact hunt's hoard, and every Seer's treasure, which the
## Cartographer has buried for Huts not visited yet), and the path's green X lies on each spot. Near
## a spot only the X is left. Off until the Cartographer's map is bought. Only
## drawn: nothing in the game reads it. Numbers: feel.json treasure_arrows.

## HoMM3's straight path arrows, by eighths of a turn from east (the map's y
## runs south), as dig_quest.gd's DIRECTIONS.
const ARROWS: Array[String] = ["e", "se", "s", "sw", "w", "nw", "n", "ne"]
const ART := "ui/path/arrow_"
const CROSS_ART := "ui/path/cross"
## The arrows stand over the units, the X lies on the ground above the holes.
const ARROWS_Z := 4
const CROSS_Z := -7

## Whether the arrows show.
var on := false:
	set(value):
		on = value
		set_process(value)
		_refresh()
## The buried treasures' spots on the map: func() -> Array[Vector2].
var spots: Callable = func() -> Array[Vector2]: return []

var _hero: Hero
var _shown: Array[Vector2] = []
var _crosses := Node2D.new()


func _ready() -> void:
	z_index = ARROWS_Z
	_crosses.z_as_relative = false
	_crosses.z_index = CROSS_Z
	_crosses.draw.connect(_draw_crosses)
	add_child(_crosses)
	set_process(on)


func setup(hero: Hero) -> void:
	_hero = hero


func _process(_delta: float) -> void:
	_refresh()


# Reads the spots anew: one dug up goes at once, a new quest's joins.
func _refresh() -> void:
	_shown.assign(spots.call() if on and _hero != null and _hero.is_alive() else [])
	queue_redraw()
	_crosses.queue_redraw()


## The arrows for a Hero at from, [{at, way}]: at is where one stands, way its
## index in ARROWS. Each is "distance" pixels out, or further by "apart" while
## another stands closer than that; none for a spot within "near" pixels.
static func layout(from: Vector2, targets: Array[Vector2], rules: Dictionary) -> Array[Dictionary]:
	var arrows: Array[Dictionary] = []
	var apart := float(rules["apart"])
	for target in targets:
		var offset := target - from
		if offset.length() <= float(rules["near"]):
			continue
		var out := float(rules["distance"])
		var at := from + offset.normalized() * out
		while arrows.any(func(other: Dictionary) -> bool: return at.distance_to(other["at"]) < apart):
			out += apart
			at = from + offset.normalized() * out
		arrows.append({"at": at, "way": posmod(roundi(offset.angle() / (TAU / 8.0)), 8)})
	return arrows


func _draw() -> void:
	if _shown.is_empty():
		return
	var rules := JsonFile.feel("treasure_arrows")
	for arrow in layout(_hero.position - Vector2(0.0, float(rules["lift"])), _shown, rules):
		_draw_art(self, ART + ARROWS[arrow["way"]], arrow["at"])


func _draw_crosses() -> void:
	for spot in _shown:
		_draw_art(_crosses, CROSS_ART, spot)


# A picture with its middle at a point, on whole pixels.
func _draw_art(canvas: Node2D, id: String, at: Vector2) -> void:
	var texture := AssetDB.get_texture(id)
	canvas.draw_texture(texture, (at - texture.get_size() / 2.0).round())
