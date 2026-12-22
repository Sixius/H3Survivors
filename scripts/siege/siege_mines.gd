class_name SiegeMines
extends Node2D
## Land mines in front of a castle's walls, for towns that have them instead of
## a moat (Tower; "mines" in data/siege.json, docs/SIEGE-PLAN.md).
##
## The mines are shown, scattered over a strip outside each side's walls: near to
## far from the walls' foot, kept apart by spacing and away from the roads' ends
## at the gates. Only the Hero sets one off. It blows, hurts the Hero as the moat
## does, and is gone for the run.
##
## Mines are drawn flat by this node, under the units; blasts play above them.

## Above the castle's strips and the units, as the catapults' stones.
const AIR_Z := 60
## Battlefield pixels between the points tried along each row of the strip.
const STEP := 4.0

var _map: WorldMap
var _hero: Hero
## The rules under "mines" in siege.json; empty for a castle without mines.
var _rules: Dictionary = {}
var _siege: Dictionary = {}
## Armed mines, as map points.
var _mines: Array[Vector2] = []
## How many each side was laid with, and its armed mines' sides.
var _laid := 0
var _sides: Array[String] = []
## Of {"sprite", "left"}: blasts playing.
var _blasts: Array[Dictionary] = []
## Blast sprites done playing, kept to play again.
var _spare: Array[AnimatedSprite2D] = []
var _air := Node2D.new()
var _art: Texture2D
var _anchor := Vector2.ZERO
var _size := 1.0


## siege_rules: SiegeRules.read() for the castle. hero: who sets mines off; null
## lays them without anyone to set them off (tools, tests).
func setup(map: WorldMap, hero: Hero, siege_rules: Dictionary) -> void:
	_map = map
	_hero = hero
	if _air.get_parent() == null:
		_air.z_as_relative = false
		_air.z_index = AIR_Z
		add_child(_air)
	_siege = siege_rules
	_rules = siege_rules.get("mines", {})
	if _rules.is_empty() or map.siege_ground == null:
		return
	_size = float(_rules["scale"]) * float(siege_rules["scale"])
	var frames := AssetDB.get_frames(_rules["art"])
	_art = frames.get_frame_texture("idle", 0)
	if _art != null:
		var anchors: Dictionary = frames.get_meta("anchors", {})
		_anchor = anchors.get("idle", _art.get_size() / 2.0)
	lay()


## Lays every mine again, on both sides.
func lay() -> void:
	_mines.clear()
	_sides.clear()
	if _rules.is_empty():
		return
	var west := spots()
	var mirror_x := float(_siege["mirror_x"])
	var east: Array[Vector2] = []
	for spot in west:
		east.append(Vector2(mirror_x * 2.0 - spot.x, spot.y))
	_laid = int(_rules["count"])
	for side: Array in [["west", west], ["east", east]]:
		for spot in _scatter(side[1]):
			_mines.append(_map.siege_point(spot))
			_sides.append(side[0])
	queue_redraw()


## Where a west mine may lie, in battlefield pixels: outside the walls, near to
## far from the first wall met coming from the west along each row, and away
## from the roads' ends at the gates.
func spots() -> Array[Vector2]:
	var found: Array[Vector2] = []
	var ground := _map.siege_ground
	if _rules.is_empty() or ground == null:
		return found
	var frame: Array = _siege["frame"]
	var cell := float(_siege["ground"]["cell"])
	var start := float(frame[0]) - float(_siege["ground"]["margin"])
	var mirror_x := float(_siege["mirror_x"])
	var near := float(_rules["near"])
	var far := float(_rules["far"])
	var clear := float(_rules["gate_clear"])
	var y := float(frame[1])
	while y < float(frame[1]) + float(frame[3]):
		var x := start
		while x < mirror_x and not ground.is_blocked(_map.siege_point(Vector2(x, y))):
			x += STEP / 2.0
		if x < mirror_x:
			var at := maxf(start, x - far)
			while at <= x - near:
				var spot := Vector2(at, y)
				var by_gate := (_siege["gates"] as Array).any(func(gate: Array) -> bool:
					return spot.distance_to(Vector2(gate[0], gate[1])) < clear)
				if not by_gate and not ground.is_blocked(_map.siege_point(spot)):
					found.append(spot)
				at += STEP
		y += cell
	return found


## Armed mines, as map points.
func points() -> Array[Vector2]:
	return _mines.duplicate()


## Armed mines on a side ("west" or "east").
func left(side: String) -> int:
	return _sides.count(side)


## How many each side was laid with.
func laid() -> int:
	return _laid


## Sets off the armed mine at index: the blast, the sound, the Hero's hurt.
func set_off(index: int) -> void:
	if index < 0 or index >= _mines.size():
		return
	var at := _mines[index]
	_mines.remove_at(index)
	_sides.remove_at(index)
	queue_redraw()
	AudioDB.play_sfx(_rules["sound"])
	_play_blast(at)
	if _hero != null and _hero.is_alive():
		_hero.take_damage(float(_rules["damage"]), false, false, "mine")


## The armed mine nearest pos, or -1 when none are left.
func nearest(pos: Vector2) -> int:
	var best := -1
	for i in _mines.size():
		if best < 0 or pos.distance_squared_to(_mines[i]) < pos.distance_squared_to(_mines[best]):
			best = i
	return best


# Sets off the mine the Hero rides onto, and takes back blasts that have played.
func _process(delta: float) -> void:
	if _hero != null and _hero.is_alive() and not _mines.is_empty():
		var reach := float(_rules["reach"])
		var index := nearest(_hero.position)
		if _hero.position.distance_to(_mines[index]) <= reach:
			set_off(index)
	for blast: Dictionary in _blasts.duplicate():
		blast["left"] -= delta
		if blast["left"] <= 0.0:
			var sprite: AnimatedSprite2D = blast["sprite"]
			sprite.visible = false
			sprite.stop()
			_spare.append(sprite)
			_blasts.erase(blast)


# The armed mines, flat on the ground.
func _draw() -> void:
	if _art == null:
		return
	for at in _mines:
		draw_set_transform(at, 0.0, Vector2.ONE * _size)
		draw_texture(_art, -_anchor)
	draw_set_transform(Vector2.ZERO)


# count spots picked at random from spots, each at least spacing from the others.
func _scatter(spots: Array[Vector2]) -> Array[Vector2]:
	var pool := spots.duplicate()
	for i in range(pool.size() - 1, 0, -1):
		var j := Rng.randi_range(0, i)
		var swap: Vector2 = pool[i]
		pool[i] = pool[j]
		pool[j] = swap
	var spacing := float(_rules["spacing"])
	var picked: Array[Vector2] = []
	for spot: Vector2 in pool:
		if picked.size() >= _laid:
			break
		if picked.all(func(other: Vector2) -> bool: return other.distance_to(spot) >= spacing):
			picked.append(spot)
	return picked


# A blast at a point, on a spare sprite when there is one.
func _play_blast(at: Vector2) -> void:
	var frames := AssetDB.get_frames(_rules["blast"])
	var sprite: AnimatedSprite2D = _spare.pop_back() if not _spare.is_empty() else null
	if sprite == null:
		sprite = AnimatedSprite2D.new()
		sprite.centered = false
		_air.add_child(sprite)
	sprite.sprite_frames = frames
	var anchors: Dictionary = frames.get_meta("anchors", {})
	sprite.offset = -(anchors.get("idle", Vector2.ZERO) as Vector2)
	sprite.scale = Vector2.ONE * _size
	sprite.position = at.round()
	sprite.visible = true
	sprite.play("idle")
	var fps := maxf(frames.get_animation_speed("idle"), 1.0)
	_blasts.append({"sprite": sprite, "left": frames.get_frame_count("idle") / fps})
