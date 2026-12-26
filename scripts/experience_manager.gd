class_name ExperienceManager
extends Node
## Defeated creatures drop Experience, the Hero's pickup_radius draws it in, and
## enough of it raises the level. Experience left behind off screen is dragged
## along just outside the view, joining whatever it meets there. Settings are in
## progression.json.

const PATH := "res://data/progression.json"
const PICKUP := preload("res://scenes/experience_pickup.tscn")

## Experience was taken in, at the Hero.
signal collected_at(position: Vector2)
## Experience came in. source: "creatures" (picked up where it fell),
## "learning_stone" (pulled in by pull_all), "chest" or "scroll".
signal gained(amount: float, source: String)

var level := 1
## All Experience gathered in the run.
var experience := 0.0

var _hero: Hero
var _world: Node
var _rules: Dictionary = {}
var _pool := NodePool.new(PICKUP)
var _pickups: Array[ExperiencePickup] = []
## The pickups pull_all set flying, to tell what they bring from the rest.
var _stone_pulled: Dictionary[ExperiencePickup, bool] = {}
## Pickups dropped this run, so each has a number of its own for its scatter.
var _dropped := 0
## The growth past the table that experience was last counted against (0 before
## the first look), so a change (Ultimate Learning) keeps the share of the level done.
var _growth_seen := 0.0
## Whether the view shows other land than the Hero's (the minimap's look around).
var looking_away := Callable()


## Pickups appear in world.
func setup(hero: Hero, world: Node) -> void:
	_hero = hero
	_world = world
	level = 1
	experience = 0.0
	_growth_seen = 0.0
	_stone_pulled.clear()
	_rules = JsonFile.load_dict(PATH)
	if not Events.creature_died.is_connected(_on_creature_died):
		Events.creature_died.connect(_on_creature_died)


## Total Experience needed to reach a level: HoMM3's table, scaled, and growing
## by growth() beyond it (or by the growth given).
func threshold(target_level: int, by := 0.0) -> float:
	var curve: Dictionary = _rules["experience"]
	var table: Array = curve["table"]
	var value: float
	if target_level <= table.size():
		value = table[maxi(target_level, 1) - 1]
	else:
		value = table.back() * pow(by if by > 0.0 else growth(), target_level - table.size())
	return value * curve["scale"]


## How many times the one before each level past the table needs:
## experience.growth_after less the Hero's xp_growth_cut (Ultimate Learning),
## never below 1.
func growth() -> float:
	var cut := _hero.stats.get_stat("xp_growth_cut") if _hero != null else 0.0
	return maxf(float(_rules["experience"]["growth_after"]) - cut, 1.0)


## The Experience the Hero's next level takes from the start of the present one.
func level_need() -> float:
	return threshold(level + 1) - threshold(level)


# When the growth has changed since last counted, moves experience so the share
# of the present level already done stays the same: no sudden level-ups.
func _keep_progress() -> void:
	var now := growth()
	if _growth_seen > 0.0 and not is_equal_approx(now, _growth_seen):
		var low := threshold(level, _growth_seen)
		var share := (experience - low) / maxf(threshold(level + 1, _growth_seen) - low, 0.001)
		experience = threshold(level, now) + share * (threshold(level + 1, now) - threshold(level, now))
	_growth_seen = now


## What a HoMM3 amount of Experience comes to here: scaled as the level table.
func scaled(amount: float) -> float:
	return amount * float(_rules["experience"]["scale"])


## Sends Events.level_up once for every level gained, and each heals the Hero
## level_up_heal Hit Points, none on Impossible+ from
## plus.no_level_gains_from. source: where it came from,
## for gained.
func gain(amount: float, source := "creatures") -> void:
	assert(is_finite(amount) and amount >= 0.0, "ExperienceManager: %s experience from %s" % [amount, source])
	_keep_progress()
	experience += amount
	gained.emit(amount, source)
	while experience >= threshold(level + 1):
		level += 1
		AudioDB.play_sfx("sfx/level_up")
		if _hero != null and float(_rules.get("level_up_heal", 0.0)) > 0.0 \
				and not Settings.plus_rule("no_level_gains_from"):
			_hero.heal(float(_rules["level_up_heal"]), "level_up")
		Events.level_up.emit(level)


## Gains what the next count levels take from where the Hero stands.
func gain_levels(count: int, source: String) -> void:
	# First, or gain() would shrink what the Hero has after the sum is made
	# (Ultimate Learning taken in the same moment).
	_keep_progress()
	gain(maxf(threshold(level + count) - experience, 0.0), source)


## A pickup worth amount. When there are too many, it joins the nearest one.
func drop(amount: int, at: Vector2) -> void:
	if _pickups.size() >= int(_rules["max_pickups"]):
		var nearest := _pickups[0]
		for pickup in _pickups:
			if pickup.position.distance_squared_to(at) < nearest.position.distance_squared_to(at):
				nearest = pickup
		nearest.add(amount)
		return
	var pickup: ExperiencePickup = _pool.take(_world)
	_stone_pulled.erase(pickup)
	pickup.position = at.round()
	pickup.setup(amount)
	# Its depth past the view's edge when dragged, from the run's seed and the drop's
	# number: an object's instance id differs between runs and made the bot's runs differ.
	_dropped += 1
	var share := posmod(hash([Rng.current_seed, "depth", _dropped]), 1000) / 1000.0
	pickup.drag_depth = share * float(_rules.get("edge_scatter", 0.0))
	_pickups.append(pickup)


## Where Experience is lying.
func pickup_positions() -> PackedVector2Array:
	var result := PackedVector2Array()
	for pickup in _pickups:
		result.append(pickup.position)
	return result


## What each piece of Experience lying is worth, in pickup_positions()' order.
func pickup_values() -> PackedInt32Array:
	var result := PackedInt32Array()
	for pickup in _pickups:
		result.append(pickup.value)
	return result


## Sets every piece of Experience on the map flying to the Hero, as if it lay
## within reach: the Learning Stone. Returns how many pieces were lying, not
## counting those on their way already.
func pull_all() -> int:
	var lying := 0
	for pickup in _pickups:
		if not pickup.pulled:
			_stone_pulled[pickup] = true
			lying += 1
		pickup.pulled = true
	return lying


## How many pieces of Experience lie on the map.
func pickup_count() -> int:
	return _pickups.size()


## How many pickups wait in the pool (for the debug overlay).
func pooled_count() -> int:
	return _pool.idle()


## What the camera shows, in world coordinates.
func view_rect() -> Rect2:
	var viewport := get_viewport()
	return viewport.get_canvas_transform().affine_inverse() * viewport.get_visible_rect()


## Moves Experience lying outside view, grown by edge_margin, onto its border,
## where the pieces that meet combine. Experience already flying to the Hero stays.
func drag_along(view: Rect2) -> void:
	var edge := view.grow(_rules["edge_margin"])
	var cell := float(_rules["edge_merge_distance"])
	var reach := cell * cell
	var map := _hero.map
	var tile := float(map.tile) if map != null else 0.0
	# Dragged pickups by the cell of the edge they sit in.
	var grid := {}
	for i in range(_pickups.size() - 1, -1, -1):
		var pickup := _pickups[i]
		if pickup.pulled or edge.has_point(pickup.position):
			continue
		# Each piece keeps its own depth past the edge (set when dropped), so they lie
		# jumbled, not in a row.
		pickup.drag_depth = maxf(pickup.drag_depth, 0.0)
		# Pieces meet by where they touch the edge itself, whatever their depth.
		var base := pickup.position.clamp(edge.position, edge.end)
		var own := edge.grow(pickup.drag_depth)
		pickup.position = pickup.position.clamp(own.position, own.end)
		if map != null:
			base = map.clamp_inside(base, tile)
			# Against the map's border too each piece stops at its own depth, not on one line.
			pickup.position = map.clamp_inside(pickup.position, tile + pickup.drag_depth)
		var key := Vector2i((base / cell).floor())
		var near := _near_dragged(grid, key, base, reach)
		if near != null:
			near.add(pickup.value)
			_pool.release(pickup)
			_pickups.remove_at(i)
		else:
			if not grid.has(key):
				grid[key] = []
			grid[key].append([pickup, base])


# The first dragged pickup within reach (squared) of base, looking through the
# cells around key column by column; null when none is.
func _near_dragged(grid: Dictionary, key: Vector2i, base: Vector2, reach: float) -> ExperiencePickup:
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var cell: Variant = grid.get(key + Vector2i(dx, dy))
			if cell == null:
				continue
			for other: Array in cell:
				if (other[1] as Vector2).distance_squared_to(base) <= reach:
					return other[0]
	return null


# Drags far Experience along the view's edge, starts pieces within the Hero's
# reach flying (each faster the longer it flies), and gains those that arrive:
# the Learning Stone's apart, so the run log can tell them from the rest.
func _process(delta: float) -> void:
	if _hero == null or not _hero.is_alive():
		return
	_keep_progress()
	# Not while the minimap shows other land: its Experience stays where it is.
	if not (looking_away.is_valid() and looking_away.call()):
		drag_along(view_rect())
	var radius := _hero.stats.get_stat("pickup_radius")
	var collected := 0
	var from_stone := 0
	for i in range(_pickups.size() - 1, -1, -1):
		var pickup := _pickups[i]
		var distance := pickup.position.distance_to(_hero.position)
		if not pickup.pulled and distance <= radius:
			pickup.pulled = true
		if not pickup.pulled:
			continue
		pickup.speed += _rules["magnet_acceleration"] * delta
		pickup.position = pickup.position.move_toward(_hero.position, pickup.speed * delta)
		if pickup.position.distance_to(_hero.position) <= _rules["collect_distance"]:
			if _stone_pulled.erase(pickup):
				from_stone += pickup.value
			else:
				collected += pickup.value
			_pool.release(pickup)
			_pickups.remove_at(i)
	if collected > 0 or from_stone > 0:
		collected_at.emit(_hero.position)
	if collected > 0:
		gain(collected * _hero.stats.get_stat("xp_mult"))
	if from_stone > 0:
		gain(from_stone * _hero.stats.get_stat("xp_mult"), "learning_stone")


# A defeated creature leaves its Experience where it fell, kept inside the map.
func _on_creature_died(_creature_id: String, at: Vector2, xp: int) -> void:
	if xp > 0 and _hero != null:
		# Creatures may die past the map's edge, where nobody can ride.
		if _hero.map != null:
			at = _hero.map.clamp_inside(at, _hero.map.tile)
		# Deferred: this arrives while the creature is still being dealt with.
		drop.call_deferred(xp, at)


# The pool's waiting pickups are not in the tree, so they are freed here.
func _exit_tree() -> void:
	_pool.clear()
