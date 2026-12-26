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
##   Each is armed arm_gap seconds after the one laid before it, so mines laid
##   among a crowd don't all blow at once.
## - Quicksand (hold above 0): scattered as mines are. A creature on foot
##   stepping on a patch is stuck there for hold seconds, once per patch.
## Scattered patches with most_patches above 0 never lie more than that many at
## once: a cast first takes away the oldest lying to make room for its own.
## - A field (block at 1, Force Field): a row as the wall's, across the way to
##   the nearest creature, halfway to it but at least min_reach from the Hero.
##   Creatures on foot can't enter it and are pushed out. With more_walls there
##   is a second on the Hero's other side, across the way of the nearest
##   creature there, or straight opposite without one. Each wall takes the art
##   leaning nearer its row (its "_back" art leans the other way; without
##   "rise_back" the rise art is mirrored for it) and is turned the rest of the way.
## A wall or field with most_walls above 0 never has more walls standing at once
## (Fire Wall's ring counts as one): a cast first takes away the oldest cast's
## walls to make room for its own.
## While any patch of the last cast lies, it isn't cast again unless casting
## when full.
## Ultimate: a wall with ring is laid as ring_count patches in a circle of
## ring_radius round the Hero (Fire Wall); a mine with chain sets off every mine
## within chain_reach of it chain_delay seconds later, each hurting all within
## chain_blast (Land Mine);
## sand with flyers catches those in the air too (Quicksand); a field with throw
## throws those who touch it that much further back, sliding there over
## throw_seconds (Force Field).
## A spell with "rise" or "end" art plays it once on each patch as it is laid, and
## as its time runs out, with the "effect" art between (Fire Wall).

## Laid patches: {"spots": Array[Vector2], "nodes": Array[SpellEffect], "until",
## "risen" (when the rise art is over), "look" (the art shown now), "lays"
## (the field: each patch's [turn, back], as _row_lay gives),
## "next" (the wall's next burn), "caught" (Quicksand: [patch index, creature's serial] -> true),
## "armed" (mines: when each may first blow), "lit" (mines: when a chain sets
## each off, INF for not)}, the last two in the spots' order.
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
	if scattered:
		_make_room(int(stat("count")))
	var spots := _mine_spots() if scattered else _row_spots(target, kind == "field")
	if kind == "wall" and stat("ring") > 0.0:
		spots = _ring_spots()
	var nodes: Array[SpellEffect] = []
	var look := "rise" if AssetDB.has_texture(art("rise")) else "effect"
	# The field's art laid along each wall's row: [turn, back, long] per picture.
	var lays: Array = []
	var walls := 0
	if kind == "wall":
		walls = 1
		_make_wall_room(walls)
	if kind == "field":
		var rows: Array = [spots]
		if stat("more_walls") > 0.0:
			rows.append(_other_side(spots))
		walls = rows.size()
		_make_wall_room(walls)
		var all: Array[Vector2] = []
		for row: Array[Vector2] in rows:
			# A wall 3 wide is HoMM3's one long picture, where the art has it.
			var long := row.size() >= 3 and AssetDB.has_texture(art("effect_long"))
			var lay := _row_lay(row, long)
			var places: Array[Vector2] = row
			if long:
				places = [_middle(row)]
			for at in places:
				var node := manager.take_effect(art(look), at, _art_size(look))
				_lay_field(node, look, lay)
				if look == "rise":
					node.play_once()
				nodes.append(node)
				lays.append(lay)
			all.append_array(row)
		spots = all
	else:
		for spot in spots:
			var node := manager.take_effect(art(look), spot, _art_size(look), scattered)
			# Flames stand on the ground; a mine or the sand lies flat on it.
			if node.stands_on_ground():
				node.lift(0.0)
			if look == "rise":
				node.play_once()
			nodes.append(node)
	var now := GameClock.now()
	var armed: Array[float] = []
	var lit: Array[float] = []
	for i in spots.size():
		armed.append(now + stat("arm_gap") * i)
		lit.append(INF)
	_groups.append({"spots": spots, "nodes": nodes, "until": now + stat("duration"), "next": now,
			"caught": {}, "armed": armed, "lit": lit, "look": look, "risen": now + _art_seconds("rise"),
			"lays": lays, "walls": walls})
	if kind != "mines":
		play_cast_sound()
	return true


# Each frame, per group of patches: gone when its time is up; otherwise mines
# blow, sand catches, a field pushes out, and a wall burns every hit_interval.
func update(_delta: float) -> void:
	var now := GameClock.now()
	for i in range(_groups.size() - 1, -1, -1):
		var group := _groups[i]
		_show_age(group)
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


# The nearest creature within range the spell can hurt (no flyer, where flyers
# cross it unharmed); null for none. away_from:
# a way from the Hero; only creatures on their other side from it count.
func _nearest(away_from := Vector2.ZERO) -> Creature:
	var best: Creature = null
	var closest := INF
	var kind := _kind()
	var walkers_only := kind == "field" or kind == "sand" and stat("flyers") <= 0.0
	for creature in SpatialGrid.in_radius(hero.position, stat("range")):
		if walkers_only and creature.airborne:
			continue
		if ignores(creature) or (creature.position - hero.position).dot(away_from) > 0.0:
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


# How the field's art lies along a row of its spots, as [turn, back, long]:
# back takes the art leaning the other way, when it is there and nearer the
# row; turn (radians) turns the art the rest of the way, never upside down;
# long, the one long picture for the whole row.
func _row_lay(row: Array[Vector2], long: bool) -> Array:
	var along := row[-1] - row[0] if row.size() > 1 else hero.facing.orthogonal()
	var axis := wrapf(along.angle(), -PI / 2.0, PI / 2.0)
	# The art's long side, from the right towards the bottom: leaning right, up past the middle.
	var lean: float = JsonFile.feel("spells").get("field_lean_long" if long else "field_lean", 0.0)
	var leaning := PI / 2.0 - deg_to_rad(lean)
	var turn := wrapf(axis + leaning, -PI / 2.0, PI / 2.0)
	if AssetDB.has_texture(art("effect_long_back" if long else "effect_back")):
		var back_turn := wrapf(axis - leaning, -PI / 2.0, PI / 2.0)
		if absf(back_turn) < absf(turn):
			return [back_turn, true, long]
	return [turn, false, long]


# Shows a field picture's art as lay ([turn, back, long]) has it: the back art
# of look, or look's own mirrored without one, turned and standing on the ground.
func _lay_field(node: SpellEffect, look: String, lay: Array) -> void:
	var back: bool = lay[1]
	var part := look + ("_long" if lay[2] else "")
	var has_back := AssetDB.has_texture(art(part + "_back"))
	var shown := part + "_back" if back and has_back else part
	node.show_art(art(shown), _art_size(shown))
	node.stand_turned(float(lay[0]))
	node.mirror(back and not has_back)


# The middle of a row of spots.
static func _middle(row: Array[Vector2]) -> Vector2:
	var sum := Vector2.ZERO
	for spot in row:
		sum += spot
	return sum / maxf(row.size(), 1.0)


# The size to draw one of the spell's pictures at: every one at the scale that
# draws its effect art patch_width wide, so a longer or wider one stays so.
func _art_size(part: String) -> Vector2:
	var made := _drawn_width(art("effect"))
	var width := _drawn_width(art(part))
	return Vector2(_patch_width() * (width / made if made > 0.0 and width > 0.0 else 1.0), 0.0)


# How wide the art's first frame is, 0 without the art.
static func _drawn_width(art_id: String) -> float:
	if not AssetDB.has_texture(art_id):
		return 0.0
	return AssetDB.get_frames(art_id).get_frame_texture("idle", 0).get_size().x


# Force Field's second wall, on the Hero's other side from the first one's spots.
func _other_side(first: Array[Vector2]) -> Array[Vector2]:
	var middle := Vector2.ZERO
	for spot in first:
		middle += spot / first.size()
	var behind := _nearest(middle - hero.position)
	if behind != null:
		return _row_spots(behind, true)
	var spots: Array[Vector2] = []
	for spot in first:
		spots.append(hero.position * 2.0 - spot)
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


# Takes away the oldest lying patches until coming more fit within
# most_patches (none without it).
func _make_room(coming: int) -> void:
	var most := int(stat("most_patches"))
	if most <= 0:
		return
	var lying := 0
	for group in _groups:
		lying += group["spots"].size()
	while lying + coming > most and not _groups.is_empty():
		var group := _groups[0]
		manager.release_effect(group["nodes"][0])
		for key: String in ["spots", "nodes", "armed", "lit"]:
			group[key].remove_at(0)
		# Quicksand's caught counts by patch index: the rest move down one.
		var caught := {}
		for key: Array in group["caught"]:
			if int(key[0]) > 0:
				caught[[int(key[0]) - 1, key[1]]] = true
		group["caught"] = caught
		if group["spots"].is_empty():
			_groups.remove_at(0)
		lying -= 1


# Takes away the oldest casts' walls until coming more fit within most_walls
# (none without it).
func _make_wall_room(coming: int) -> void:
	var most := int(stat("most_walls"))
	if most <= 0:
		return
	var standing := 0
	for group in _groups:
		standing += int(group.get("walls", 0))
	while standing + coming > most and not _groups.is_empty():
		standing -= int(_groups[0].get("walls", 0))
		_release(_groups[0])
		_groups.remove_at(0)


# How wide a patch is drawn: Quicksand's by its own sand_width.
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


# Blows each armed mine a creature it can hurt stands on, and each a chain has
# reached by now.
func _set_off(group: Dictionary) -> void:
	var now := GameClock.now()
	var spots: Array = group["spots"]
	for i in range(spots.size() - 1, -1, -1):
		var spot: Vector2 = spots[i]
		if now >= group["lit"][i]:
			for creature in SpatialGrid.overlap_circle(spot, stat("chain_blast")):
				if creature.is_alive() and not ignores(creature):
					hit(creature)
			manager.animate(art("hit"), spot)
		elif now < group["armed"][i] or not _step_on(spot):
			continue
		play_cast_sound()
		manager.release_effect(group["nodes"][i])
		for part: String in ["spots", "nodes", "armed", "lit"]:
			(group[part] as Array).remove_at(i)
		if stat("chain") > 0.0:
			# Mines of other casts lying near are lit too.
			for other in _groups:
				_light_near(other, spot, now + stat("chain_delay"))


# Blows the mine at a spot under the first creature on it that it can hurt, and
# on those beside it. False when nobody stands there.
func _step_on(spot: Vector2) -> bool:
	for victim in SpatialGrid.overlap_circle(spot, stat("area")):
		if not victim.is_alive() or ignores(victim):
			continue
		# The blast is the spell's hit art, playing on the victim.
		hit(victim)
		if stat("blast") > 0.0:
			for other in SpatialGrid.overlap_circle(spot, stat("blast")):
				if other != victim and other.is_alive() and not ignores(other):
					hit(other, stat("blast_mult"), 0.0)
		return true
	return false


# A blast's chain: the mines within chain_reach of it that aren't lit yet go off
# at that time, even if the spell's own time is up before.
func _light_near(group: Dictionary, from: Vector2, at: float) -> void:
	var spots: Array = group["spots"]
	for i in spots.size():
		if is_inf(group["lit"][i]) and from.distance_to(spots[i]) <= stat("chain_reach"):
			group["lit"][i] = at
			group["until"] = maxf(group["until"], at + 1.0)


# Quicksand: those on foot stepping on a patch are stuck, once per patch.
func _catch(group: Dictionary) -> void:
	var spots: Array = group["spots"]
	for i in spots.size():
		for creature in SpatialGrid.overlap_circle(spots[i], stat("area")):
			# By serial: a pooled creature comes back as another.
			var key := [i, creature.serial]
			if (creature.airborne and stat("flyers") <= 0.0) or not creature.is_alive() or ignores(creature) \
					or group["caught"].has(key):
				continue
			group["caught"][key] = true
			creature.stick(stat("hold"))
			manager.impact(art("hit"), creature.position, creature)


# Force Field: those on foot inside a patch are put back at its edge, or with
# throw slide back from it. The enemy castle's walls stop them.
func _push_out(group: Dictionary) -> void:
	for spot: Vector2 in group["spots"]:
		for creature in SpatialGrid.overlap_circle(spot, stat("area")):
			if creature.airborne or not creature.is_alive() or creature.is_thrown() \
					or (creature.behavior != null and creature.behavior.is_hopping()):
				continue
			var away := creature.position - spot
			var direction := away.normalized() if away.length() > 0.01 else Vector2.from_angle(creature.serial)
			var edge := spot + direction * (stat("area") + creature.radius)
			var throw := stat("throw")
			var to := edge + direction * throw
			if hero.map != null and hero.map.siege_ground != null:
				to = hero.map.siege_ground.up_to_wall(creature.position, to)
			# With a wall right behind it, it isn't thrown on the spot over and over.
			if throw > 0.0 and to.distance_to(creature.position) > 1.0:
				creature.throw_to(to, stat("throw_seconds"))
			else:
				creature.move_to(to)


# Goes from the rise art to the effect art once it has played, and to the end
# art when just enough time is left for it.
func _show_age(group: Dictionary) -> void:
	var now := GameClock.now()
	var look: String = group["look"]
	var closing := _art_seconds("end")
	if closing > 0.0 and now >= float(group["until"]) - closing:
		look = "end"
	elif look == "rise" and now >= group["risen"]:
		look = "effect"
	if look == group["look"]:
		return
	group["look"] = look
	var lays: Array = group.get("lays", [])
	for i in group["nodes"].size():
		var node: SpellEffect = group["nodes"][i]
		if i < lays.size():
			_lay_field(node, look, lays[i])
		else:
			node.show_art(art(look), _art_size(look))
		if look == "end":
			node.play_once()


# How long one of the spell's animations takes; 0 without it.
func _art_seconds(part: String) -> float:
	if not AssetDB.has_texture(art(part)):
		return 0.0
	var frames := AssetDB.get_frames(art(part))
	return frames.get_frame_count("death") / frames.get_animation_speed("death")


# Takes a group's patches out of the world.
func _release(group: Dictionary) -> void:
	for node: SpellEffect in group["nodes"]:
		manager.release_effect(node)
