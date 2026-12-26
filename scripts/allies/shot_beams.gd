class_name ShotBeams
extends RefCounted
## The lightning that jumps on from a Titan's shot. Looks only, from "shots" in
## feel.json (jump).

var _pool: NodePool
## {node, from, until} for each line shown.
var _shown: Array[Dictionary] = []


func _init(scene: PackedScene) -> void:
	_pool = NodePool.new(scene)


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
