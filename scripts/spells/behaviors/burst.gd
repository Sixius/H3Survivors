extends SpellBase
## Marks a spot, waits delay, then damages everything within area of it. The spot
## is a random creature within range (the most crowded of aim_picks random ones,
## where the spell has it), or a random point if there is none. With a
## hole the middle is spared, and the spot is set beside the creature's way to
## the Hero, so that it stands in the ring when the blast lands. With no_mark, or Settings.spell_circles off, the spot isn't
## shown before it lands. Ultimate: with burn, the ground burns for that many
## seconds after, hurting those on it every burn_interval for burn_mult of the
## damage (Fireball); a Fire Field (the spell's "burn" art) lies there meanwhile,
## fading in and out (feel.json spells.burn_width, burn_fade). With repeat, that many
## more blasts land on the same spot, repeat_delay apart (Inferno). With
## from_hero (Ultimate Frost Ring) the blast starts at the Hero instead and
## spreads out over ring_spread_seconds to 1 + ring_spread times its area,
## striking each enemy once as it reaches it. Of what makes the Hero's spells
## larger (Water Magic), only ring_size_share counts for that spread.

var _pending: Array[Dictionary] = []
## Ground left burning: {"spot", "from", "until", "next", "field"} (field: its Fire Field, or null).
var _burning: Array[Dictionary] = []
## Blasts spreading out from where the Hero stood: {"spot", "began", "struck":
## {instance id: true}, "node": its art or null}.
var _spreading: Array[Dictionary] = []


static func needs(_data: Dictionary) -> Array[String]:
	return ["damage", "count", "area", "range", "delay"]


# A creature within range to drop it on, or within what a blast from the Hero reaches.
func has_target() -> bool:
	var reach := spread_reach() if stat("from_hero") > 0.0 else stat("range")
	return SpatialGrid.in_radius(hero.position, reach).any(func(creature: Creature) -> bool: return not ignores(creature))


## How far a blast from the Hero spreads.
func spread_reach() -> float:
	var larger := maxf(hero.stats.get_stat("area_mult", filter()), 0.001)
	return stat("area") / larger * (1.0 + (larger - 1.0) * stat("ring_size_share")) * (1.0 + stat("ring_spread"))


# Picks the spots, marks them when shown, and lets them land after delay.
func fire() -> bool:
	if stat("from_hero") > 0.0:
		_start_spreading()
		return true
	var targets: Array[Creature] = []
	for creature in SpatialGrid.in_radius(hero.position, stat("range")):
		if not ignores(creature):
			targets.append(creature)
	for i in int(stat("count")):
		var spot: Vector2
		if targets.is_empty():
			spot = hero.position + Vector2.from_angle(Rng.randf() * TAU) * Rng.randf() * stat("range")
		else:
			var aimed := _aim(targets)
			spot = _ring_spot(aimed) if stat("hole") > 0.0 else aimed.position
		var mark: Variant = null
		if stat("no_mark") <= 0.0 and Settings.spell_circles:
			mark = manager.take_effect(art("area"), spot, Vector2.ONE * stat("area") * 2.0, true)
		_pending.append({"spot": spot, "at": GameClock.now() + stat("delay"), "mark": mark,
				"repeat": int(stat("repeat"))})
	return true


# Whom to drop it on: a random creature, or with aim_picks the one of that
# many random ones with the most enemies within area of it.
func _aim(targets: Array[Creature]) -> Creature:
	var best := targets[Rng.randi_range(0, targets.size() - 1)]
	var most := -1
	for i in int(stat("aim_picks")) - 1:
		if most < 0:
			most = SpatialGrid.overlap_circle(best.position, stat("area")).size()
		var other := targets[Rng.randi_range(0, targets.size() - 1)]
		var caught := SpatialGrid.overlap_circle(other.position, stat("area")).size()
		if caught > most:
			most = caught
			best = other
	return best


# A ring's middle, beside the creature: halfway along the way it may walk to the
# Hero before the blast lands, set off to one side by the ring's middle width.
# Standing or walking, it is then within the ring when it lands (a ring set off
# toward the Hero let a fast creature walk into the spared middle).
func _ring_spot(creature: Creature) -> Vector2:
	var toward := creature.position.direction_to(hero.position)
	var walk := minf(creature.speed * stat("delay"), creature.position.distance_to(hero.position))
	var side := Vector2(-toward.y, toward.x) * (1.0 if Rng.randf() < 0.5 else -1.0)
	if toward.is_zero_approx():
		side = Vector2.RIGHT
	return creature.position + toward * walk / 2.0 + side * (stat("hole") + stat("area")) / 2.0


# A blast begins at the Hero, its art small at first.
func _start_spreading() -> void:
	var width: String = "ring_width" if stat("hole") > 0.0 else "blast_width"
	var shown := manager.animate(art("effect"), hero.position, Vector2(spread_reach() * JsonFile.feel("spells")[width], 0.0))
	if shown == null:
		manager.flash(art("effect"), hero.position, Vector2(spread_reach() * JsonFile.feel("spells")[width], 0.0),
				JsonFile.feel("spells")["blast_seconds"])
	else:
		shown.modulate.a = float(JsonFile.feel("spells")["ring_spread_alpha"])
		shown.smooth()
	_spreading.append({"spot": hero.position, "began": GameClock.now(), "struck": {}, "node": shown,
			"width": spread_reach() * float(JsonFile.feel("spells")[width])})
	play_cast_sound()
	_spread()


# Blasts from the Hero spread on, striking each enemy once as they reach it.
func _spread() -> void:
	var now := GameClock.now()
	var most := spread_reach()
	for i in range(_spreading.size() - 1, -1, -1):
		var blast := _spreading[i]
		var share := clampf((now - float(blast["began"])) / maxf(stat("ring_spread_seconds"), 0.001), 0.0, 1.0)
		var reach := most * share
		for creature in SpatialGrid.overlap_circle(blast["spot"], reach):
			var key := creature.get_instance_id()
			if not blast["struck"].has(key):
				blast["struck"][key] = true
				hit(creature)
		var node: Variant = blast["node"]
		if node != null and is_instance_valid(node) and (node as SpellEffect).is_inside_tree():
			(node as SpellEffect).fit_width(maxf(float(blast["width"]) * share, 1.0))
		if share >= 1.0:
			_spreading.remove_at(i)


# Burning ground hurts; each blast due lands, hitting what stands in its area
# (or ring), plays its art and sound, and may leave fire or a repeat.
func update(_delta: float) -> void:
	_burn()
	_spread()
	for i in range(_pending.size() - 1, -1, -1):
		var blast := _pending[i]
		if GameClock.now() < blast["at"]:
			continue
		for creature in SpatialGrid.overlap_circle(blast["spot"], stat("area")):
			if creature.position.distance_to(blast["spot"]) >= stat("hole"):
				hit(creature)
		if blast["mark"] != null:
			manager.release_effect(blast["mark"])
		# The game's blast plays through; the stand-in just fades.
		# A ring's art has its own width, set so it spreads to about the area.
		var width: String = "ring_width" if stat("hole") > 0.0 else "blast_width"
		var size := Vector2(stat("area") * JsonFile.feel("spells")[width], 0.0)
		var shown := manager.animate(art("effect"), blast["spot"], size)
		if shown == null:
			manager.flash(art("effect"), blast["spot"], size, JsonFile.feel("spells")["blast_seconds"])
		play_cast_sound()
		_pending.remove_at(i)
		if stat("burn") > 0.0:
			_start_burning(blast["spot"])
		if int(blast.get("repeat", 0)) > 0:
			_pending.append({"spot": blast["spot"], "at": GameClock.now() + stat("repeat_delay"), "mark": null,
					"repeat": int(blast["repeat"]) - 1})


# The ground a blast left burning, with its Fire Field on the ground under the creatures.
func _start_burning(spot: Vector2) -> void:
	var now := GameClock.now()
	var field: Variant = null
	if AssetDB.has_texture(art("burn")):
		var width: float = stat("area") * float(JsonFile.feel("spells")["burn_width"])
		field = manager.take_effect(art("burn"), spot, Vector2(width, width), true)
		(field as Node2D).modulate.a = 0.0
	_burning.append({"spot": spot, "from": now, "until": now + stat("burn"), "next": now + stat("burn_interval"),
			"field": field})


# Ultimate Fireball: the ground a blast left burning hurts those standing on it.
func _burn() -> void:
	var now := GameClock.now()
	var fade := float(JsonFile.feel("spells")["burn_fade"])
	for i in range(_burning.size() - 1, -1, -1):
		var fire := _burning[i]
		if now >= fire["next"]:
			# From when it was due, or late frames would push the last one past the end.
			fire["next"] += stat("burn_interval")
			for creature in SpatialGrid.overlap_circle(fire["spot"], stat("area")):
				hit(creature, stat("burn_mult"), 0.0)
			# Without the Fire Field the area's art flashes once a burn.
			if fire["field"] == null and AssetDB.has_texture(art("area")):
				manager.flash(art("area"), fire["spot"], Vector2.ONE * stat("area") * 2.0, stat("burn_interval"), true)
		if now >= fire["until"]:
			if fire["field"] != null:
				manager.release_effect(fire["field"])
			_burning.remove_at(i)
		elif fire["field"] != null:
			var shown := 1.0 if fade <= 0.0 else minf(minf(now - fire["from"], fire["until"] - now) / fade, 1.0)
			(fire["field"] as Node2D).modulate.a = clampf(shown, 0.0, 1.0)


# Takes the marks and fire fields out of the world.
func clear() -> void:
	for blast in _pending:
		if blast["mark"] != null:
			manager.release_effect(blast["mark"])
	_pending.clear()
	for fire in _burning:
		if fire["field"] != null:
			manager.release_effect(fire["field"])
	_burning.clear()
	_spreading.clear()
