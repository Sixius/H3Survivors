class_name ArtifactDrops
extends Node2D
## The Artifact hunt's find: artifacts that hop out of the dig hole one after
## another, land round it with a few smaller bounces, and lie there until the
## Hero comes within pickup range. Each is chosen when it springs out, so it
## shows its own picture, and taken only when picked up. A Seer's treasure
## springs out the same way as small resource piles (spawn_piles), each taken
## by collect_pile when picked up, and so does the Grail (spawn_grail), taken by
## collect_grail. Pooled sprites in the
## world; their shadows are drawn on the ground here. Looks: hop_* under
## grail_dig in feel.json. Time is GameClock's, so it stops while paused.

const FEEL_PATH := "res://data/feel.json"
const PILE := preload("res://scenes/resource_pile.tscn")
const ART := "artifact/"
const GRAIL_ART := "artifact/the_grail"
const PILE_ART := "ui/resource_pile/"
const SHADOW := Color(0, 0, 0, 0.35)
## A castle's treasure lies over the units, its glints on top.
const SHINING_Z := 3
const GLINTS_Z := 4

## Takes a picked-up artifact: func(artifact_id: String).
var collect: Callable = func(_id: String) -> void: pass
## Takes a picked-up resource pile: func(resource: String, amount: int).
var collect_pile: Callable = func(_resource: String, _amount: int) -> void: pass
## Takes the picked-up Grail: func().
var collect_grail: Callable = func() -> void: pass
## Whether a point is on a map place's picture (MapObjectManager.on_body), where
## nothing lands: func(at: Vector2) -> bool.
var on_place: Callable = func(_at: Vector2) -> bool: return false

var _hero: Hero
var _world: Node
var _feel: Dictionary = {}
var _pool := NodePool.new(PILE)
## Each: {sprite, id, from, to, start, shine}.
var _drops: Array[Dictionary] = []
## The glints on a castle's treasure.
var _glints := Node2D.new()


func _ready() -> void:
	_glints.z_as_relative = false
	_glints.z_index = GLINTS_Z
	_glints.draw.connect(_draw_glints)
	add_child(_glints)


## The sprites go into world, to sort with the units.
func setup(hero: Hero, world: Node, tile: float) -> void:
	_hero = hero
	_world = world
	var feel: Variant = JsonFile.load_field(FEEL_PATH, "grail_dig")
	_feel = feel if feel is Dictionary else {}
	_feel["tile"] = tile


## Artifacts springing out of the hole at from, in order, by the run's seed.
## With toward (a way, such as Vector2.DOWN), they all hop that way, a little
## spread, turning only as little as blocked ground needs: the siege castle's
## treasure lands below its door, outside the walls.
## shine: they come a moment later, one by one, and glints twinkle on each until
## it is picked up, which waits a while so it is seen even beside the Hero
## (feel.json reward_shine).
func spawn(from: Vector2, artifact_ids: Array[String], run_seed: int, toward := Vector2.ZERO,
		shine := false) -> void:
	var drops: Array[Dictionary] = []
	for id in artifact_ids:
		drops.append({"id": id, "art": ART + id})
	_spring(from, drops, run_seed, "", _feel.get("hop_distance", [2.2, 3.2]), float(_feel.get("hop_spread", 0.15)),
			toward, shine, int(_feel.get("hop_ring", 0)))


## The Grail springing out of the hole at from, as an artifact does.
func spawn_grail(from: Vector2, run_seed: int) -> void:
	var drops: Array[Dictionary] = [{"grail": true, "art": GRAIL_ART}]
	_spring(from, drops, run_seed, "grail", _feel.get("hop_distance", [2.2, 3.2]), 0.0)


## Resource piles springing out of the hole at from, in order, by the run's
## seed and key: piles as [{resource, amount}]. Nearer and quicker one after
## another than artifacts (pile_distance, pile_spread). toward, shine: as in spawn().
func spawn_piles(from: Vector2, piles: Array, run_seed: int, key := "", toward := Vector2.ZERO,
		shine := false) -> void:
	var drops: Array[Dictionary] = []
	for pile: Dictionary in piles:
		drops.append({"resource": pile["resource"], "amount": int(pile["amount"]),
				"art": PILE_ART + String(pile["resource"])})
	_spring(from, drops, run_seed, "piles" + key, _feel.get("pile_distance", [1.8, 3.4]),
			float(_feel.get("pile_spread", 0.06)), toward, shine)


# Sets drops (each with its art id) hopping off round from, evenly round the
# hole with a little jitter, between reach tiles away. ring above 0: no more than
# that many in one ring, the rest in further ones hop_ring_gap tiles apart, each
# turned half a place from the last (not with toward, a fan).
func _spring(from: Vector2, drops: Array[Dictionary], run_seed: int, key: String, reach: Array, spread: float,
		toward := Vector2.ZERO, shine := false, ring := 0) -> void:
	var tile := float(_feel.get("tile", 32.0))
	var wait := 0.0
	if shine:
		var light := JsonFile.feel("reward_shine")
		wait = float(light["wait"])
		spread = float(light["spread"])
	var turn := _roll(run_seed, key + "turn") * TAU
	if ring <= 0:
		ring = drops.size()
	for i in drops.size():
		var drop := drops[i]
		var row := i / ring
		var in_row := mini(drops.size() - row * ring, ring)
		var angle := turn + TAU * (i % ring + row * 0.5) / in_row + (_roll(run_seed, i if key.is_empty() else key + str(i)) - 0.5) * 0.6
		if toward != Vector2.ZERO:
			# Fanned a little round the way: a sixth of a turn across in all.
			var fan := (i - (drops.size() - 1) / 2.0) * TAU / 18.0
			angle = toward.angle() + fan + (_roll(run_seed, key + "fan%d" % i) - 0.5) * 0.3
		var far := lerpf(float(reach[0]), float(reach[1]), _roll(run_seed, key + "far%d" % i))
		if toward == Vector2.ZERO:
			far += row * float(_feel.get("hop_ring_gap", 0.0))
		var distance := far * tile
		var sprite: PileSprite = _pool.take(_world)
		sprite.show_art(drop["art"])
		sprite.offset = Vector2(0.0, -sprite.texture.get_height() / 2.0) if sprite.texture != null else Vector2.ZERO
		sprite.position = from
		sprite.visible = false
		sprite.z_index = SHINING_Z if shine else 0
		drop.erase("art")
		drop.merge({"sprite": sprite, "from": from,
				"to": _landing(from, Vector2.from_angle(angle) * Vector2(1.0, 0.75) * distance, toward != Vector2.ZERO),
				"start": GameClock.now() + wait + i * spread, "shine": shine})
		_drops.append(drop)
	queue_redraw()


# How much nearer or farther a landing is tried, in turn, when every turn at
# its own distance falls on scenery.
const LANDING_REACHES: Array[float] = [1.0, 0.7, 1.3, 0.45, 1.6]


# Where one hopping off from by offset lands: turned round the hole, a twelfth at a
# time, off the castle's walls and other blocked ground and onto ground the Hero
# can reach, or it could never be picked up. It lands on a bare map tile, not on
# mountains, forests, lakes, the mountains round the map or a place's picture
# (the Dragon Utopia's), trying nearer and
# farther (LANDING_REACHES) before it settles for scenery. keep_way: first turned
# a 24th at a time to either side, up to a quarter, before any further.
func _landing(from: Vector2, offset: Vector2, keep_way := false) -> Vector2:
	var map := _hero.map if _hero != null else null
	if map == null:
		return from + offset
	var turns: Array[float] = []
	if keep_way:
		for step in 7:
			turns.append(TAU / 24.0 * ceili(step / 2.0) * (1 if step % 2 == 1 else -1))
	for step in 12:
		turns.append(TAU * step / 12.0)
	for bare: bool in [true, false]:
		for reach: float in (LANDING_REACHES if bare else [1.0]):
			for turned in turns:
				var at := from + (offset * reach).rotated(turned)
				if _can_land(map, from, at, bare):
					return at
	return map.clamp_to_edge(from + offset)


# Ground the Hero can reach, no castle wall, and not over it into a castle still
# shut; bare: also on the map, with no scenery.
func _can_land(map: WorldMap, from: Vector2, at: Vector2, bare: bool) -> bool:
	if not map.clamp_to_edge(at).is_equal_approx(at):
		return false
	var ground := map.siege_ground
	if ground != null and (ground.is_blocked(at)
			or (not ground.is_breached() and ground.is_inside(at) and not ground.is_inside(from))):
		return false
	if not bare:
		return true
	var cell := map.cell_at(at)
	return map.has_cell(cell) and map.cover_of(cell).is_empty() and not on_place.call(at)


## The winning moment: every artifact, Grail and pile lying, or landing, in
## view is picked up and flies into the Hero (VictorySweep). Returns how many.
func sweep(view: Rect2, seconds: float) -> int:
	var swept := 0
	for i in range(_drops.size() - 1, -1, -1):
		var drop := _drops[i]
		var sprite: Sprite2D = drop["sprite"]
		if not view.has_point(sprite.position) and not view.has_point(drop["to"]):
			continue
		_drops.remove_at(i)
		if drop.has("grail"):
			collect_grail.call()
		elif drop.has("resource"):
			collect_pile.call(drop["resource"], drop["amount"])
		else:
			collect.call(drop["id"])
		VictorySweep.fly(self, sprite, _hero, seconds, _pool.release.bind(sprite))
		swept += 1
	_redraw()
	return swept


## Artifacts lying out or still in the air.
func count() -> int:
	return _drops.size()


## Where they are bound, for tests and the debug console.
func spots() -> PackedVector2Array:
	var result := PackedVector2Array()
	for drop in _drops:
		result.append(drop["to"])
	return result


## Whether every one has landed and can be picked up.
func landed() -> bool:
	return _drops.all(func(drop: Dictionary) -> bool: return _age(drop) >= _pickable_after(drop))


# How long from springing out until this drop can be picked up.
func _pickable_after(drop: Dictionary) -> float:
	return hop_time() + float(JsonFile.feel("reward_shine")["rest"]) if drop["shine"] else pickable_after()


## How long from springing out until it can be picked up: lying still on the
## ground for hop_rest seconds first, so it is always seen to land.
func pickable_after() -> float:
	return hop_time() + float(_feel.get("hop_rest", 0.0))


## How long from springing out to lying still: the hop, then bounces each half
## as long as the one before.
func hop_time() -> float:
	var first := float(_feel.get("hop_seconds", 0.55))
	var result := first
	for i in int(_feel.get("hop_bounces", 2)):
		result += first * pow(0.5, i + 1)
	return result


# Moves each drop along its hop, shows it once its turn to spring out has
# come, and hands over those the Hero picks up after they have landed.
func _process(_delta: float) -> void:
	if _drops.is_empty():
		return
	var radius := _hero.stats.get_stat("pickup_radius") if _hero != null and _hero.is_alive() else -1.0
	for i in range(_drops.size() - 1, -1, -1):
		var drop := _drops[i]
		var age := _age(drop)
		var sprite: Sprite2D = drop["sprite"]
		sprite.visible = age >= 0.0
		var lift := _place(drop, age, sprite)
		if lift <= 0.0 and age >= _pickable_after(drop) and radius >= 0.0 \
				and sprite.position.distance_to(_hero.position) <= radius:
			_take(i)
	_redraw()


# The shadows and the glints, also once the last drop is gone.
func _redraw() -> void:
	queue_redraw()
	_glints.queue_redraw()


## Hands over the landed drop whose picture lies within slack pixels of a point,
## wherever the Hero is. True when there was one.
func take_at(at: Vector2, slack: float) -> bool:
	for i in range(_drops.size() - 1, -1, -1):
		if _age(_drops[i]) >= _pickable_after(_drops[i]) \
				and ResourceManager.reach_of(_drops[i]["sprite"], at) <= slack:
			_take(i)
			_redraw()
			return true
	return false


# Takes a drop off the map and hands it over.
func _take(index: int) -> void:
	var drop := _drops[index]
	_pool.release(drop["sprite"])
	_drops.remove_at(index)
	if drop.has("grail"):
		collect_grail.call()
	elif drop.has("resource"):
		collect_pile.call(drop["resource"], drop["amount"])
	else:
		collect.call(drop["id"])


# Moves the sprite along its hop; returns how high it is off the ground.
func _place(drop: Dictionary, age: float, sprite: Sprite2D) -> float:
	var first := float(_feel.get("hop_seconds", 0.55))
	var height := float(_feel.get("hop_height", 36.0))
	var ground: Vector2 = drop["to"]
	var lift := 0.0
	if age < first:
		var t := clampf(age / first, 0.0, 1.0)
		ground = (drop["from"] as Vector2).lerp(drop["to"], t)
		lift = height * 4.0 * t * (1.0 - t)
	else:
		# Each bounce half as long and a quarter as high as the one before.
		var left := age - first
		var span := first
		for i in int(_feel.get("hop_bounces", 2)):
			span *= 0.5
			height *= 0.25
			if left < span:
				var t := left / span
				lift = height * 4.0 * t * (1.0 - t)
				break
			left -= span
	sprite.position = ground - Vector2(0.0, lift)
	drop["ground"] = ground
	return lift


# Seconds since the drop sprang out; below 0 while it waits its turn.
func _age(drop: Dictionary) -> float:
	return GameClock.now() - float(drop["start"])


# Whether glints twinkle on a drop: a castle's treasure, once it has landed.
func _sparkles(drop: Dictionary) -> bool:
	return drop["shine"] and drop.has("ground") and _age(drop) >= float(_feel.get("hop_seconds", 0.55))


# The glints over the castle's treasure, spread over each piece's picture.
func _draw_glints() -> void:
	var rules := JsonFile.feel("reward_shine")
	for drop in _drops:
		if _sparkles(drop):
			var sprite: Sprite2D = drop["sprite"]
			var area := sprite.get_rect()
			Sparkle.draw(_glints, (drop["to"] as Vector2) + area.get_center(), area.size / 2.0, rules)


# The shadows, smaller while high.
func _draw() -> void:
	for drop in _drops:
		if _age(drop) < 0.0 or not drop.has("ground"):
			continue
		var sprite: Sprite2D = drop["sprite"]
		var lift: float = (drop["ground"] as Vector2).y - sprite.position.y
		var size := 9.0 * clampf(1.0 - lift / 80.0, 0.4, 1.0)
		draw_set_transform(drop["ground"], 0.0, Vector2(1.0, 0.45))
		draw_circle(Vector2.ZERO, size, SHADOW)
	draw_set_transform(Vector2.ZERO)


# From 0 up to, but not reaching, 1. Rng's sequence is left alone.
func _roll(run_seed: int, key: Variant) -> float:
	return posmod(hash([run_seed, "artifact_drops", key]), 1000000) / 1000000.0


# Sprites still out go with the world.
func _exit_tree() -> void:
	_pool.clear()
