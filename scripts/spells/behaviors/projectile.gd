extends SpellBase
## Shots fired at the nearest creature, or with crowd_aim along the line through
## the most creatures. With lone_aim, a little toward creatures standing apart:
## among the nearest, each other creature within lone_radius of one counts as
## lone_aim pixels further off. count fans them out by spread degrees, pierce is
## how many creatures a shot passes through, lifetime how long it flies.
## Ultimate: with fork, the first creature a shot strikes sends fork more shots
## on from there, the same way but each at its own angle within fork_spread
## degrees to either side and at least fork_gap off the shot's line, aimed where
## it catches the most creatures not struck yet; they fly fork_reach pixels, for fork_mult of the damage (Lightning Bolt). With shards, a shot used up on a creature breaks into that many
## smaller ones flying on, shard_spread degrees apart, for shard_life seconds
## and shard_mult of the damage (Ice Bolt).

## crowd_aim tries the lines towards this many of the nearest creatures, to keep
## its cost down in a crowd.
const CROWD_CANDIDATES := 24
## How many angles each Lightning Bolt fork tries in its part of the cone.
const FORK_TRIES := 8
## A shard's or fork's size, as a share of the shot's.
const SHARD_SIZE := 0.6

var _shots: Array[Dictionary] = []


static func needs(_data: Dictionary) -> Array[String]:
	return ["damage", "count", "area", "speed", "lifetime"]


# A shot's picture flying at angle (radians). Art drawn at several slants
# (feel spells.shot_slants: effect, effect_1, ...) gives the one nearest the
# way it flies, at the same scale, mirrored and turned the rest of the way.
func _take_shot(at: Vector2, size: Vector2, angle: float) -> SpellEffect:
	var node := manager.take_effect(art("effect"), at, size)
	var slants: Array = (JsonFile.feel("spells").get("shot_slants", {}) as Dictionary).get(id, [])
	if slants.is_empty():
		node.turn_to(angle)
		return node
	var way := Vector2.from_angle(angle)
	var drop := absf(atan2(way.y, absf(way.x)))
	var best := 0
	for k in slants.size():
		if k > 0 and not AssetDB.has_texture(art("effect_%d" % k)):
			continue
		if absf(deg_to_rad(float(slants[k])) - drop) < absf(deg_to_rad(float(slants[best])) - drop):
			best = k
	if best > 0:
		var drawn := _drawn_width(art("effect"))
		var part := art("effect_%d" % best)
		node.show_art(part, size * (_drawn_width(part) / drawn if drawn > 0.0 else 1.0), false,
				manager.effect_height)
	node.turn_slanted(angle, deg_to_rad(float(slants[best])))
	return node


# How wide the art's first frame is, 0 without the art.
static func _drawn_width(art_id: String) -> float:
	return AssetDB.get_frames(art_id).get_frame_texture("idle", 0).get_size().x


# A creature within the shots' reach.
func has_target() -> bool:
	return _target() != null


# Fires the shots, fanned out round the aim, from just clear of the Hero.
func fire() -> bool:
	var target := _target()
	if target == null and not Settings.cast_when_full:
		return false
	# With nothing in range, the way the Hero faces.
	var aim := (hero.facing if target == null else _aim_at(target) - hero.position).angle()
	var count := int(stat("count"))
	var feel: Dictionary = JsonFile.feel("spells")
	var size := Vector2(stat("area") * feel["projectile_width"], 0.0)
	# The shot sets off with its back end just clear of the Hero.
	var start := float(feel["projectile_gap"]) + size.x / 2.0
	for i in count:
		var angle := aim + deg_to_rad(stat("spread")) * (i - (count - 1) / 2.0)
		var direction := Vector2.from_angle(angle)
		var node := _take_shot(hero.position + direction * start, size, angle)
		node.z_index = ShotArt.FLYING_Z
		var shot := {
			"node": node,
			"direction": direction,
			# Its head start comes off the flight, so the reach from the Hero stays speed x lifetime.
			"until": GameClock.now() + stat("lifetime") - start / stat("speed"),
			"pierce": int(stat("pierce")),
			"hit": {},
		}
		# Creatures between the Hero and where the shot appears are still struck.
		if _strike(shot, hero.position, node.position):
			manager.release_effect(node)
		else:
			_shots.append(shot)
	play_cast_sound()
	return true


# The nearest creature within the shots' reach (speed x lifetime).
func _target() -> Creature:
	var reach := stat("speed") * stat("lifetime")
	var nearest := SpatialGrid.nearest(hero.position, reach)
	if nearest == null or not ignores(nearest):
		return nearest
	var best: Creature = null
	var closest := INF
	for creature in SpatialGrid.in_radius(hero.position, reach):
		var distance := hero.position.distance_squared_to(creature.position)
		if distance < closest and not ignores(creature):
			closest = distance
			best = creature
	return best


# The nearest creature, or with crowd_aim the one whose line from the Hero, as
# wide as the shot and as long as its reach, passes through the most creatures;
# the nearer one on a tie. Aimed at the body's middle, where shots strike: at the
# feet a shot flew under tall creatures it wasn't fired straight up or down at.
func _aim_at(nearest: Creature) -> Vector2:
	if stat("lone_aim") > 0.0:
		return _loneliest(nearest).body_center()
	if stat("crowd_aim") <= 0.0:
		return nearest.body_center()
	var reach := stat("speed") * stat("lifetime")
	var tried := SpatialGrid.in_radius(hero.position, reach)
	tried.sort_custom(func(a: Creature, b: Creature) -> bool:
		return hero.position.distance_squared_to(a.position) < hero.position.distance_squared_to(b.position))
	var best := nearest.body_center()
	var most := 0
	for creature: Creature in tried.slice(0, CROWD_CANDIDATES):
		if ignores(creature) or creature.position.is_equal_approx(hero.position):
			continue
		var end := hero.position + hero.position.direction_to(creature.body_center()) * reach
		var caught := 0
		for other in SpatialGrid.along_line(hero.position, end, stat("area"), true):
			if not ignores(other):
				caught += 1
		if caught > most:
			most = caught
			best = creature.body_center()
	return best


# Of the nearest creatures in reach, the one nearest once each creature close
# beside it has added lone_aim to its distance.
func _loneliest(nearest: Creature) -> Creature:
	var tried := SpatialGrid.in_radius(hero.position, stat("speed") * stat("lifetime"))
	tried.sort_custom(func(a: Creature, b: Creature) -> bool:
		return hero.position.distance_squared_to(a.position) < hero.position.distance_squared_to(b.position))
	var best := nearest
	var best_score := INF
	for creature: Creature in tried.slice(0, CROWD_CANDIDATES):
		if ignores(creature):
			continue
		var crowd := SpatialGrid.in_radius(creature.position, stat("lone_radius")).size() - 1
		var score := hero.position.distance_to(creature.position) + maxi(crowd, 0) * stat("lone_aim")
		if score < best_score:
			best_score = score
			best = creature
	return best


# Moves each shot on; one used up or out of time goes.
func update(delta: float) -> void:
	for i in range(_shots.size() - 1, -1, -1):
		var shot := _shots[i]
		var node: SpellEffect = shot["node"]
		var from := node.position
		node.position += shot["direction"] * stat("speed") * delta
		if _strike(shot, from, node.position) or GameClock.now() >= shot["until"]:
			manager.release_effect(node)
			_shots.remove_at(i)


# Takes every shot out of the world.
func clear() -> void:
	for shot in _shots:
		manager.release_effect(shot["node"])
	_shots.clear()


# True when the shot is used up. The whole step is checked, so a fast shot can't
# jump over a creature, and nearer creatures are struck first.
func _strike(shot: Dictionary, from: Vector2, to: Vector2) -> bool:
	var touched := SpatialGrid.along_line(from, to, stat("area"), true)
	touched.sort_custom(func(a: Creature, b: Creature) -> bool:
		return from.distance_squared_to(a.position) < from.distance_squared_to(b.position))
	for creature in touched:
		var key := creature.get_instance_id()
		if shot["hit"].has(key):
			continue
		shot["hit"][key] = true
		# The shot flies on through a creature immune to it.
		if ignores(creature):
			creature.show_immune()
			continue
		# A creature slain goes back to its pool, so its place is kept first.
		var at := creature.position
		hit(creature, float(shot.get("mult", 1.0)))
		var split := false
		if not shot.get("forked", false):
			shot["forked"] = true
			# With fork_split the shot itself ends there: it splits into its forks.
			split = _fork(shot, at) and stat("fork_split") > 0.0
		shot["pierce"] -= 1
		if shot["pierce"] < 0 or split:
			_shatter(shot, at)
			return true
	return false


# Ultimate Lightning Bolt: fork more shots from where the shot first struck,
# the shot's way but turned. The cone fork_spread to either side is split into
# fork parts, the shot's own line left out, and each fork takes the angle in
# its part whose line catches the most creatures not struck yet (its part's
# middle when none). Returns whether any forked.
func _fork(shot: Dictionary, at: Vector2) -> bool:
	var more := int(stat("fork"))
	if more <= 0:
		return false
	var way: float = (shot["direction"] as Vector2).angle()
	var spread := deg_to_rad(stat("fork_spread"))
	var reach := stat("fork_reach")
	# The shot's own line, as wide as itself and at least fork_gap, is kept clear
	# of the forks, so they fly well apart.
	var gap := minf(maxf(atan2(stat("area"), maxf(reach, 1.0)), deg_to_rad(stat("fork_gap"))), spread * 0.5)
	var feel: Dictionary = JsonFile.feel("spells")
	var size := Vector2(stat("area") * feel["projectile_width"] * SHARD_SIZE, 0.0)
	for i in more:
		var low := -spread + 2.0 * spread * i / more
		var high := low + 2.0 * spread / more
		var turn := _fork_turn(shot, at, way, low, high, gap, reach)
		var angle := way + turn
		var node := _take_shot(at, size, angle)
		node.z_index = ShotArt.FLYING_Z
		_shots.append({"node": node, "direction": Vector2.from_angle(angle),
				"until": GameClock.now() + reach / maxf(stat("speed"), 1.0), "pierce": int(stat("pierce")),
				"hit": (shot["hit"] as Dictionary).duplicate(), "forked": true, "mult": stat("fork_mult")})
	return true


# The turn, from low to high radians off the shot's way and never within gap
# of it, whose line from at catches the most creatures the shot hasn't struck.
func _fork_turn(shot: Dictionary, at: Vector2, way: float, low: float, high: float, gap: float,
		reach: float) -> float:
	if low < 0.0 and high > 0.0:
		# A part across the shot's line (an odd fork count): its middle is the line itself.
		low = gap if absf(low) < absf(high) else low
		high = -gap if low < 0.0 else high
	else:
		low = maxf(low, gap) if low >= 0.0 else low
		high = minf(high, -gap) if high <= 0.0 else high
	var best := (low + high) / 2.0
	var most := 0
	for step in FORK_TRIES:
		var turn := lerpf(low, high, (step + 0.5) / FORK_TRIES)
		var end := at + Vector2.from_angle(way + turn) * reach
		var caught := 0
		for creature in SpatialGrid.along_line(at, end, stat("area"), true):
			if creature.is_alive() and not ignores(creature) and not shot["hit"].has(creature.get_instance_id()):
				caught += 1
		if caught > most:
			most = caught
			best = turn
	return best


# Ultimate Ice Bolt: the shot breaks on its target into shards that fly on.
func _shatter(shot: Dictionary, at: Vector2) -> void:
	var count := int(stat("shards"))
	if count <= 0 or shot.get("shard", false):
		return
	var feel: Dictionary = JsonFile.feel("spells")
	var size := Vector2(stat("area") * feel["projectile_width"] * SHARD_SIZE, 0.0)
	var way: float = (shot["direction"] as Vector2).angle()
	for i in count:
		var angle := way + deg_to_rad(stat("shard_spread")) * (i - (count - 1) / 2.0)
		var node := _take_shot(at, size, angle)
		node.z_index = ShotArt.FLYING_Z
		_shots.append({"node": node, "direction": Vector2.from_angle(angle),
				"until": GameClock.now() + stat("shard_life"), "pierce": 0,
				"hit": (shot["hit"] as Dictionary).duplicate(), "shard": true, "forked": true,
				"mult": stat("shard_mult")})
