extends SpellBase
## Patches laid on the ground, each area in radius, lasting duration. Four kinds:
## - A wall (Fire Wall): count patches in a row across the way from the Hero to
##   the nearest creature within range, centred on it, gap apart. Every
##   hit_interval it burns each creature on it once, however many patches it
##   stands on.
## - Mines (once at 1, Land Mine): count patches scattered at random within
##   range of the Hero, at least min_reach away from them. Each blows on the
##   first creature to step on it, hurting it in full and every other within
##   blast of it for blast_mult of the damage, and is gone.
## - Quicksand (hold above 0): scattered as mines are. A creature on foot
##   stepping on a patch is stuck there for hold seconds, once per patch.
## - A field (block at 1, Force Field): a row as the wall's, across the way to
##   the nearest creature, halfway to it but at least min_reach from the Hero.
##   Creatures on foot can't enter it and are pushed out.
## While any patch of the last cast lies, it isn't cast again unless casting
## when full.
## Ultimate: a wall with ring is laid as ring_count patches in a circle of
## ring_radius round the Hero (Fire Wall); a mine with chain sets off every mine
## within chain_reach of it, each hurting all within chain_blast (Land Mine);
## sand with flyers catches those in the air too (Quicksand); a field with throw
## puts those it pushes out that much further back (Force Field).

## Laid patches: {"spots": Array[Vector2], "nodes": Array[SpellEffect], "until",
## "next" (the wall's next burn), "caught" (Quicksand: instance id -> true)}.
var _groups: Array[Dictionary] = []


static func needs(data: Dictionary) -> Array[String]:
	var base: Dictionary = data.get("base", {})
	var result: Array[String] = ["count", "area", "range", "duration"]
	if base.get("once", 0) > 0:
		result.append_array(["damage", "min_reach"])
	elif base.get("hold", 0) > 0:
		result.append("min_reach")
	elif base.get("block", 0) > 0:
		result.append_array(["gap", "min_reach"])
	else:
		result.append_array(["damage", "gap", "hit_interval"])
	return result


# A creature within range that it can hurt.
func has_target() -> bool:
	return _nearest() != null


# Busy while any patch of the last cast lies.
func is_busy() -> bool:
	return not _groups.is_empty()


# Lays the patches: in a row, a ring or scattered, by the spell's kind.
func fire() -> bool:
	var target := _nearest()
	if target == null and not Settings.cast_when_full:
		return false
	var kind := _kind()
	var scattered := kind == "mines" or kind == "sand"
	var spots := _mine_spots() if scattered else _row_spots(target, kind == "field")
	if kind == "wall" and stat("ring") > 0.0:
		spots = _ring_spots()
	var nodes: Array[SpellEffect] = []
	var width := _patch_width()
	for spot in spots:
		var node := manager.take_effect(art("effect"), spot, Vector2(width, 0.0), scattered)
		# Flames and the field stand on the ground; a mine or the sand lies flat on it.
		if node.stands_on_ground():
			node.lift(0.0)
		nodes.append(node)
	var now := GameClock.now()
	_groups.append({"spots": spots, "nodes": nodes, "until": now + stat("duration"), "next": now,
			"caught": {}})
	if kind != "mines":
		play_cast_sound()
	return true


# Each frame, per group of patches: gone when its time is up; otherwise mines
# blow, sand catches, a field pushes out, and a wall burns every hit_interval.
func update(_delta: float) -> void:
	var now := GameClock.now()
	for i in range(_groups.size() - 1, -1, -1):
		var group := _groups[i]
		if now >= group["until"]:
			_release(group)
			_groups.remove_at(i)
		elif _kind() == "mines":
			_set_off(group)
			if group["spots"].is_empty():
				_groups.remove_at(i)
		elif _kind() == "sand":
			_catch(group)
		elif _kind() == "field":
			_push_out(group)
		elif now >= group["next"]:
			group["next"] = now + stat("hit_interval")
			_burn(group)


# Takes every patch out of the world.
func clear() -> void:
	for group in _groups:
		_release(group)
	_groups.clear()


# "wall", "mines", "sand" or "field".
func _kind() -> String:
	if stat("once") > 0.0:
		return "mines"
	if stat("hold") > 0.0:
		return "sand"
	if stat("block") > 0.0:
		return "field"
	return "wall"


# The nearest creature within range the spell can hurt; null for none.
func _nearest() -> Creature:
	var best: Creature = null
	var closest := INF
	for creature in SpatialGrid.in_radius(hero.position, stat("range")):
		if ignores(creature):
			continue
		var distance := hero.position.distance_squared_to(creature.position)
		if distance < closest:
			closest = distance
			best = creature
	return best


# A row across the way to the target: centred on it, or with between halfway
# to it, at least min_reach from the Hero. Ahead of the Hero without one.
func _row_spots(target: Creature, between: bool) -> Array[Vector2]:
	var middle := hero.position + hero.facing.normalized() * stat("range") / 2.0
	if target != null:
		middle = target.position
	if between:
		var toward := middle - hero.position
		var direction := toward.normalized() if not toward.is_zero_approx() else hero.facing.normalized()
		middle = hero.position + direction * maxf(toward.length() / 2.0, stat("min_reach"))
	var way := middle - hero.position
	var across := (way if not way.is_zero_approx() else hero.facing).normalized().orthogonal()
	var count := int(stat("count"))
	var spots: Array[Vector2] = []
	for i in count:
		spots.append(middle + across * stat("gap") * (i - (count - 1) / 2.0))
	return spots


# Ultimate Fire Wall: ring_count patches evenly round the Hero.
func _ring_spots() -> Array[Vector2]:
	var spots: Array[Vector2] = []
	var count := maxi(int(stat("ring_count")), 1)
	for i in count:
		spots.append(hero.position + Vector2.from_angle(TAU * i / count) * stat("ring_radius"))
	return spots


## How often a scattered patch is rolled again to keep it out of the scenery
## and off the other patches.
const SCATTER_TRIES := 16


# Scattered patches lie on open ground, never among trees or on mountains
# their whole picture off them, and never on another
# patch of the spell: a spot that fails is rolled again,
# and after SCATTER_TRIES one in scenery is moved to the nearest open tile.
func _mine_spots() -> Array[Vector2]:
	var spots: Array[Vector2] = []
	var map := hero.map
	var width := _patch_width()
	var lying: Array[Vector2] = []
	for group in _groups:
		lying.append_array(group["spots"])
	for i in int(stat("count")):
		var spot := hero.position
		for attempt in SCATTER_TRIES:
			var distance := lerpf(stat("min_reach"), stat("range"), sqrt(Rng.randf()))
			spot = hero.position + Vector2.from_angle(Rng.randf() * TAU) * distance
			if _open_ground(map, spot, width / 2.0) \
					and not (spots + lying).any(func(other: Vector2) -> bool: return other.distance_to(spot) < width):
				break
		if map != null and not map.cover_of(map.cell_at(spot)).is_empty():
			spot = map.open_spot(spot)
		spots.append(spot)
	return spots


# How wide a patch is drawn: Quicksand's wider, by about a body (sand_width).
func _patch_width() -> float:
	var feel: Dictionary = JsonFile.feel("spells")
	var times: float = feel.get("sand_width", feel["patch_width"]) if _kind() == "sand" else feel["patch_width"]
	return stat("area") * times


# Whether a patch half wide round spot lies clear of scenery: its middle and
# four points round its edge.
static func _open_ground(map: WorldMap, spot: Vector2, half: float) -> bool:
	if map == null:
		return true
	for offset: Vector2 in [Vector2.ZERO, Vector2(half, 0), Vector2(-half, 0), Vector2(0, half), Vector2(0, -half)]:
		if not map.cover_of(map.cell_at(spot + offset)).is_empty():
			return false
	return true


# Burns every creature on the wall once, however many patches it stands on.
func _burn(group: Dictionary) -> void:
	var burnt := {}
	for spot: Vector2 in group["spots"]:
		for creature in SpatialGrid.overlap_circle(spot, stat("area")):
			var key := creature.get_instance_id()
			if burnt.has(key) or not creature.is_alive():
				continue
			burnt[key] = true
			hit(creature)


# Blows each mine a creature it can hurt stands on.
func _set_off(group: Dictionary) -> void:
	var spots: Array = group["spots"]
	var nodes: Array = group["nodes"]
	var blown: Array[Vector2] = []
	for i in range(spots.size() - 1, -1, -1):
		var victim: Creature = null
		for creature in SpatialGrid.overlap_circle(spots[i], stat("area")):
			if creature.is_alive() and not ignores(creature):
				victim = creature
				break
		if victim == null:
			continue
		# The blast is the spell's hit art, playing on the victim.
		hit(victim)
		if stat("blast") > 0.0:
			for other in SpatialGrid.overlap_circle(spots[i], stat("blast")):
				if other != victim and other.is_alive() and not ignores(other):
					hit(other, stat("blast_mult"), 0.0)
		play_cast_sound()
		blown.append(spots[i])
		manager.release_effect(nodes[i])
		spots.remove_at(i)
		nodes.remove_at(i)
	if stat("chain") <= 0.0:
		return
	# Each blast sets off the mines near it, and those the ones near them.
	while not blown.is_empty():
		var from: Vector2 = blown.pop_back()
		for i in range(spots.size() - 1, -1, -1):
			var spot: Vector2 = spots[i]
			if spot.distance_to(from) > stat("chain_reach"):
				continue
			for creature in SpatialGrid.overlap_circle(spot, stat("chain_blast")):
				if creature.is_alive() and not ignores(creature):
					hit(creature)
			manager.animate(art("hit"), spot)
			blown.append(spot)
			manager.release_effect(nodes[i])
			spots.remove_at(i)
			nodes.remove_at(i)


# Quicksand: those on foot stepping on a patch are stuck, once per patch.
func _catch(group: Dictionary) -> void:
	var spots: Array = group["spots"]
	for i in spots.size():
		for creature in SpatialGrid.overlap_circle(spots[i], stat("area")):
			var key := [i, creature.get_instance_id()]
			if (creature.airborne and stat("flyers") <= 0.0) or not creature.is_alive() or ignores(creature) \
					or group["caught"].has(key):
				continue
			group["caught"][key] = true
			creature.stick(stat("hold"))
			manager.impact(art("hit"), creature.position, creature)


# Force Field: those on foot inside a patch are put back at its edge.
func _push_out(group: Dictionary) -> void:
	for spot: Vector2 in group["spots"]:
		for creature in SpatialGrid.overlap_circle(spot, stat("area")):
			if creature.airborne or not creature.is_alive():
				continue
			var away := creature.position - spot
			var direction := away.normalized() if away.length() > 0.01 else Vector2.from_angle(creature.serial)
			creature.move_to(spot + direction * (stat("area") + creature.radius + stat("throw")))


# Takes a group's patches out of the world.
func _release(group: Dictionary) -> void:
	for node: SpellEffect in group["nodes"]:
		manager.release_effect(node)
