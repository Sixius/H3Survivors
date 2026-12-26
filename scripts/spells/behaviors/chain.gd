extends SpellBase
## Lightning that strikes the nearest creature within range, then leaps to the
## nearest one not yet struck within jump of the last, count creatures in all.
## Each leap deals falloff times the damage of the one before (HoMM3's half),
## and a long leap less again: jump_falloff of it lost at the full jump, in
## proportion for shorter ones (HoMM3's reach, the whole
## battlefield, without a far leap being as good as a near one).
## The first strike comes down as the spell's hit animation, drawn at
## feel.json spells.chain_ray first_scale; every leap is a crooked, flickering
## bolt (chain_ray) to the next, lasting duration seconds, with a burst of
## sparks where it strikes (smaller first bolt, then flashy
## leaps). The leaps follow one another leap_gap seconds apart (over a short time, was all at once), each picking its creature
## as it leaps. Ultimate: with forks, that many more chains leap from the first
## creature struck, each to creatures none of them has struck.
## The first strike goes to the creature in range that is nearest once each
## other within group_radius of it counts group_pull pixels off its distance,
## so it starts in a crowd rather than on a straggler.
## It strikes and leaps only to creatures the Hero's camera shows.

## The chains still leaping, of {"from": Vector2, "mult": float, "left": int,
## "at": GameClock seconds of its next leap}.
var _chains: Array[Dictionary] = []
## Instance ids of the creatures this cast has struck.
var _struck: Dictionary = {}


static func needs(_data: Dictionary) -> Array[String]:
	return ["damage", "count", "range", "jump", "falloff", "duration"]


# A creature in range and in view that it can hurt.
func has_target() -> bool:
	return _nearest(hero.position, stat("range"), {}, _view()) != null


# Strikes the first creature, then sets the chain (and forks) leaping from it.
func fire() -> bool:
	# A cast before the last one's leaps are done lets those go at once, before
	# it looks for its own target: they may slay it.
	_leap(INF)
	var creature := _first_target()
	if creature == null:
		return false
	var look: Dictionary = JsonFile.feel("spells")["chain_ray"]
	_struck = {creature.get_instance_id(): true}
	# A creature slain by the strike goes back to its pool, so its place is kept first.
	var first := creature.position
	hit(creature, 1.0, float(look.get("first_scale", 1.0)))
	var gap := float(look.get("leap_gap", 0.0))
	for chain in 1 + maxi(int(stat("forks")), 0):
		_chains.append({"from": first, "mult": stat("falloff"), "left": int(stat("count")) - 1,
				"at": GameClock.now() + gap})
	if gap <= 0.0:
		_leap(INF)
	play_cast_sound()
	return true


# The leaps due by now.
func update(_delta: float) -> void:
	_leap(GameClock.now())


# Stops every chain still leaping.
func clear() -> void:
	_chains.clear()
	_struck.clear()


# Every leap due by now, each chain's in turn, leap_gap apart from when each
# was due.
func _leap(now: float) -> void:
	if _chains.is_empty():
		return
	var look: Dictionary = JsonFile.feel("spells")["chain_ray"]
	var gap := float(look.get("leap_gap", 0.0))
	var view := _view()
	for chain: Dictionary in _chains.duplicate():
		while int(chain["left"]) > 0 and float(chain["at"]) <= now:
			var from: Vector2 = chain["from"]
			var next := _nearest(from, stat("jump"), _struck, view)
			if next == null:
				chain["left"] = 0
				break
			_struck[next.get_instance_id()] = true
			var at := next.position
			_bolt(from, at, look)
			_sparks(at, look)
			hit(next, float(chain["mult"]) * leap_share(from.distance_to(at)), 0.0)
			chain["from"] = at
			chain["mult"] *= stat("falloff")
			chain["left"] -= 1
			chain["at"] += gap
		if int(chain["left"]) <= 0:
			_chains.erase(chain)


## The share of its damage a leap of that many pixels keeps: 1 for none, down
## to 1 - jump_falloff at the full jump.
func leap_share(distance: float) -> float:
	var jump := stat("jump")
	if jump <= 0.0:
		return 1.0
	return 1.0 - stat("jump_falloff") * clampf(distance / jump, 0.0, 1.0)


# The creature the lightning first strikes: the nearest in range, each other
# creature within group_radius of it counting group_pull pixels nearer.
func _first_target() -> Creature:
	var radius := stat("group_radius")
	var pull := stat("group_pull")
	var view := _view()
	if radius <= 0.0 or pull <= 0.0:
		return _nearest(hero.position, stat("range"), {}, view)
	var best: Creature = null
	var best_score := INF
	for creature in SpatialGrid.in_radius(hero.position, stat("range")):
		if ignores(creature) or not creature.is_alive() or not view.has_point(creature.global_position):
			continue
		var others := 0
		for other in SpatialGrid.in_radius(creature.position, radius):
			if other != creature and other.is_alive():
				others += 1
		var score := hero.position.distance_to(creature.position) - pull * others
		if score < best_score:
			best_score = score
			best = creature
	return best


# The nearest creature within reach of a point and inside view that the spell
# can hurt and has not struck yet; null for none.
func _nearest(from: Vector2, reach: float, struck: Dictionary, view: Rect2) -> Creature:
	var best: Creature = null
	var closest := INF
	for creature in SpatialGrid.in_radius(from, reach):
		if struck.has(creature.get_instance_id()) or ignores(creature) or not creature.is_alive() \
				or not view.has_point(creature.global_position):
			continue
		var distance := from.distance_squared_to(creature.position)
		if distance < closest:
			closest = distance
			best = creature
	return best


# What the Hero's camera shows, in world coordinates; without a camera (tests),
# everywhere.
func _view() -> Rect2:
	var camera := hero.get_node_or_null("Camera2D") as Camera2D
	if camera == null or not camera.is_inside_tree():
		return Rect2(-Vector2.ONE * 1e9, Vector2.ONE * 2e9)
	var size := camera.get_viewport().get_visible_rect().size / camera.zoom
	return Rect2(camera.get_screen_center_position() - size / 2.0, size)


# A crooked bolt from one creature to the next.
func _bolt(from: Vector2, to: Vector2, look: Dictionary) -> void:
	var node := manager.flash(art("effect"), (from + to) / 2.0, Vector2.ZERO, stat("duration"))
	node.show_bolt(Color(look["outer"]), Color(look["core"]), from.distance_to(to), look["width"],
			manager.effect_height, float(look.get("jag", 0.0)), float(look.get("flicker", 0.05)))
	node.turn_to((to - from).angle())


# Short crossed bolts round where a leap strikes.
func _sparks(at: Vector2, look: Dictionary) -> void:
	var count := int(look.get("sparks", 0))
	var length := float(look.get("spark_length", 0.0))
	for i in count:
		var node := manager.flash(art("effect"), at, Vector2.ZERO, stat("duration") * 0.6)
		node.show_bolt(Color(look["outer"]), Color(look["core"]), length, float(look["width"]) * 0.6,
				manager.effect_height, float(look.get("jag", 0.0)) * 0.4, float(look.get("flicker", 0.05)))
		node.turn_to(PI * i / count + float(posmod(hash([at.x, at.y]), 100)) / 100.0)
