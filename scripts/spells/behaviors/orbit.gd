extends SpellBase
## Objects circling the Hero at radius area, speed degrees per second, for
## duration. A creature can be hit again after hit_interval. Ultimate: with
## burst, when the time is up each object flies straight outward for burst_reach
## at burst_speed, striking every creature in its way once (Fire Shield). They fly
## on while the next ones already circle.

var _objects: Array[SpellEffect] = []
var _angle := 0.0
var _until := 0.0
## Creature instance id -> time it may be hit again.
var _ready_at: Dictionary[int, float] = {}
## Objects flying outward: {"node", "direction", "left", "hit": {instance id: true}}.
var _flying: Array[Dictionary] = []


static func needs(_data: Dictionary) -> Array[String]:
	return ["damage", "count", "area", "size", "speed", "duration", "hit_interval"]


# Sets the objects circling the Hero for the spell's duration.
func fire() -> bool:
	_end_circling()
	for i in int(stat("count")):
		_objects.append(manager.take_effect(art("effect"), hero.position, Vector2(stat("size") * JsonFile.feel("spells")["orbit_width"], 0.0)))
	_until = GameClock.now() + stat("duration")
	_place()
	play_cast_sound()
	return true


# Creatures it can hurt a little beyond the orbit are about to walk into it.
func has_target() -> bool:
	return SpatialGrid.overlap_circle(hero.position, stat("area") * manager.orbit_reach).any(
			func(creature: Creature) -> bool: return not ignores(creature))


# Busy while the objects circle.
func is_busy() -> bool:
	return not _objects.is_empty()


# How long they still circle.
func time_left() -> float:
	return maxf(_until - GameClock.now(), 0.0) if is_busy() else 0.0


# Turns the objects round the Hero and hits what they touch (each creature again
# only after hit_interval); when the time is up they go, or burst outward.
func update(delta: float) -> void:
	_fly(delta)
	if _objects.is_empty():
		return
	if GameClock.now() >= _until:
		_end_circling()
		return
	_angle = fposmod(_angle + deg_to_rad(stat("speed")) * delta, TAU)
	_place()
	var now := GameClock.now()
	for object in _objects:
		for creature in SpatialGrid.overlap_circle(object.position, stat("size") / 2.0, true):
			var key := creature.get_instance_id()
			if now >= _ready_at.get(key, 0.0):
				_ready_at[key] = now + stat("hit_interval")
				hit(creature)


# The circling is over: with burst the objects fly outward from where they are,
# else they go.
func _end_circling() -> void:
	for object in _objects:
		if stat("burst") > 0.0:
			var way := object.position - hero.position
			_flying.append({"node": object, "left": stat("burst_reach"), "hit": {},
					"direction": way.normalized() if not way.is_zero_approx() else Vector2.RIGHT})
		else:
			manager.release_effect(object)
	_objects.clear()
	_ready_at.clear()


# Takes every object, circling or flying, out of the world.
func clear() -> void:
	for object in _objects:
		manager.release_effect(object)
	_objects.clear()
	_ready_at.clear()
	for flame in _flying:
		manager.release_effect(flame["node"])
	_flying.clear()


# Ultimate's burst: each object flies outward, hitting every creature in its way once.
func _fly(delta: float) -> void:
	for i in range(_flying.size() - 1, -1, -1):
		var flame := _flying[i]
		var node: SpellEffect = flame["node"]
		var step := minf(stat("burst_speed") * delta, flame["left"])
		var from := node.position
		node.position = from + (flame["direction"] as Vector2) * step
		flame["left"] -= step
		for creature in SpatialGrid.along_line(from, node.position, stat("size") / 2.0, true):
			var key := creature.get_instance_id()
			if not flame["hit"].has(key):
				flame["hit"][key] = true
				hit(creature)
		if flame["left"] <= 0.0:
			manager.release_effect(node)
			_flying.remove_at(i)


# Spreads the objects evenly round the Hero at the circle's angle now.
func _place() -> void:
	for i in _objects.size():
		_objects[i].position = hero.position \
				+ Vector2.from_angle(_angle + TAU * i / _objects.size()) * stat("area")
