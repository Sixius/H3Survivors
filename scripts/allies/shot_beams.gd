class_name ShotBeams
extends RefCounted
## The lines of light the Hero's creatures' shots leave: the beams of those whose
## shots strike at once (balance.json allies.beam_shooters) and the lightning that
## jumps on from a Titan's. Looks only, from "shots" in feel.json (beam, jump).

var _pool: NodePool
## {node, from, until} for each line shown.
var _shown: Array[Dictionary] = []


func _init(scene: PackedScene) -> void:
	_pool = NodePool.new(scene)


## A creature's beam between two points on the ground, each drawn lift pixels
## higher, in its ray's colors.
func beam(world: Node, creature_id: String, from: Vector2, lift: float, to: Vector2, end_lift: float) -> void:
	var feel: Dictionary = JsonFile.feel("shots")
	var look: Dictionary = feel["beam"]
	var colors: Array = feel["rays"].get(creature_id, ["ffffff", "ffffff"])
	var width := float((look["widths"] as Dictionary).get(creature_id, look["width"]))
	_line(world, from + Vector2.UP * lift, to + Vector2.UP * end_lift, Color(colors[0]),
			Color(colors[1]).lerp(Color.WHITE, float(look["core_white"])), width, 0.0, INF, float(look["seconds"]))


## Crooked lightning between two such points.
func jump(world: Node, from: Vector2, lift: float, to: Vector2, end_lift: float) -> void:
	var look: Dictionary = JsonFile.feel("shots")["jump"]
	_line(world, from + Vector2.UP * lift, to + Vector2.UP * end_lift, Color(look["outer"]), Color(look["core"]),
			float(look["width"]), float(look["jag"]), float(look["flicker"]), float(look["seconds"]))


## Call each frame: the lines fade, and go once their time is up.
func update() -> void:
	var now := GameClock.now()
	for i in range(_shown.size() - 1, -1, -1):
		var line := _shown[i]
		var node: SpellEffect = line["node"]
		if now >= float(line["until"]):
			_pool.release(node)
			_shown.remove_at(i)
		else:
			node.modulate.a = clampf((float(line["until"]) - now) / (float(line["until"]) - float(line["from"])), 0.0, 1.0)


## How many lines show now.
func shown() -> int:
	return _shown.size()


## Frees the waiting nodes; those shown are the world's to free.
func clear() -> void:
	_pool.clear()


func _line(world: Node, from: Vector2, to: Vector2, outer: Color, core: Color, width: float, jag: float,
		flicker: float, seconds: float) -> void:
	var node: SpellEffect = _pool.take(world)
	node.position = (from + to) / 2.0
	node.show_bolt(outer, core, from.distance_to(to), width, 0.0, jag, flicker)
	node.turn_to((to - from).angle())
	node.z_index = ShotArt.FLYING_Z
	_shown.append({"node": node, "from": GameClock.now(), "until": GameClock.now() + seconds})
