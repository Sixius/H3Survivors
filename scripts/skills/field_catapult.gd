class_name FieldCatapult
extends Node2D
## Expert Ballistics: a catapult rides beside the Hero, on
## the other side from the Ballista. Every interval it lobs a stone at the
## strongest enemy in range: the one with the most Hit Points left, a boss only
## when there is no other. The stone lands where that enemy stands by
## then and hurts it (and, with splash_radius, those beside it). Its damage is
## the Ballista's rule with bigger numbers (a roll times the Hero's Attack + 1,
## its own Attack plus the Hero's in the allies' formula); bosses take only
## boss_mult of it, so it thins out strong creatures without felling bosses.
## A war machine: it can't be hurt and isn't a creature. The siege's own
## catapults (SiegeCatapults) are apart from it. Settings are in balance.json
## under skills.field_catapult.

const BALANCE_PATH := "res://data/balance.json"
const SKILL := "ballistics"

var _hero: Hero
var _rules: Dictionary = {}
var _sprite := AnimatedSprite2D.new()
## The picture's foot, from its top left corner, and its size.
var _anchor := Vector2.ZERO
var _size := Vector2.ZERO
var _next_throw := 0.0
## A throw begun whose stone has yet to leave, at this time on GameClock.
var _throwing := false
var _release_at := 0.0
var _released_at := -INF
var _target: Creature
var _spot_seen := Vector2.ZERO
var _still_until := 0.0
## Of {"sprite", "from", "to", "age", "target", "damage"}: stones in the air.
var _stones: Array[Dictionary] = []
## Of {"sprite", "left"}: bursts playing where stones landed.
var _bursts: Array[Dictionary] = []
var _was_present := false
## Counts throws, to vary the rolls without drawing on Rng.
var _thrown := 0
## Under the catapult, filling up until the next throw.
var cooldown_bar: WorldBar
## The run's Ballista: the catapult keeps to its side of the Hero and at least
## keep_apart pixels from it, so the two don't overlap.
var ballista: Ballista
## The other war machines riding with the Hero (the second Ballista), which it
## keeps keep_apart pixels from as well (set by the run).
var keep_clear_of: Array[Node2D] = []


## Reads its rules and makes it ready for a run, beside the Hero.
func setup(hero: Hero) -> void:
	_hero = hero
	var rules: Variant = JsonFile.load_field(BALANCE_PATH, "skills")
	_rules = rules.get("field_catapult", {}) if rules is Dictionary else {}
	if _rules.is_empty():
		visible = false
		return
	var frames := AssetDB.get_frames(_rules["art"])
	_sprite.sprite_frames = frames
	_sprite.centered = false
	var first := frames.get_frame_texture("idle", 0) if frames.has_animation("idle") else null
	_size = first.get_size() if first != null else Vector2.ZERO
	_anchor = (frames.get_meta("anchors", {}) as Dictionary).get("idle", Vector2(_size.x / 2.0, _size.y))
	_sprite.scale = Vector2.ONE * float(_rules["scale"])
	if _sprite.get_parent() == null:
		add_child(_sprite)
		_sprite.animation_finished.connect(func() -> void: _play("idle"))
	if cooldown_bar == null:
		cooldown_bar = WorldBar.new("ballista")
		add_child(cooldown_bar)
	cooldown_bar.position = Vector2(0.0, float(JsonFile.feel("world_bars").get("ballista", {}).get("below", 0.0)))
	_face(false)
	_play("idle")
	_next_throw = GameClock.now() + float(_rules["interval"])
	_thrown = 0
	_throwing = false
	_target = null
	_released_at = -INF
	_still_until = 0.0
	position = _spot()
	visible = is_present()
	_was_present = visible


## While the Hero's Ballistics is at from_level or above.
func is_present() -> bool:
	return _hero != null and not _rules.is_empty() and _hero.skills.level(SKILL) >= int(_rules["from_level"])


## A stone's damage against an enemy with the given Defense, before a boss's
## share.
func damage_against(enemy_defense: float, roll: int) -> float:
	return WarMachines.shot_damage(_hero, float(_rules["attack"]), enemy_defense, roll)


## What a stone does to this enemy: bosses, mini-bosses and banks' guards
## (Creature.is_boss) take boss_mult of it.
func damage_to(enemy: Creature, roll: int) -> float:
	var damage := damage_against(enemy.defense_now(), roll)
	return damage * float(_rules["boss_mult"]) if enemy.is_boss else damage


## How many stones are in the air.
func stones_flying() -> int:
	return _stones.size()


## Throws now (debug and tests). False with nothing in range.
func fire() -> bool:
	if _throwing:
		return false
	_target = strongest()
	if _target == null:
		return false
	_throwing = true
	_spot_seen = _target.position
	_face(_target.position.x < position.x)
	_play("attack")
	AudioDB.play_sfx(_rules["sound_throw"])
	_release_at = GameClock.now() + float(_rules["release"])
	return true


## The enemy in range with the most Hit Points left, bosses only when there is
## no other. Null with none in range.
func strongest() -> Creature:
	var best: Creature = null
	for creature in SpatialGrid.in_radius(position, float(_rules["range"])):
		if not creature.is_alive():
			continue
		if best == null or (best.is_boss and not creature.is_boss) \
				or (best.is_boss == creature.is_boss and creature.hp > best.hp):
			best = creature
	return best


## From 0 just after a throw up to 1 when the next is due.
func reload_fraction() -> float:
	var interval := float(_rules.get("interval", 0.0))
	if interval <= 0.0:
		return 1.0
	return clampf(1.0 - (_next_throw - GameClock.now()) / interval, 0.0, 1.0)


# Each frame: moves stones and bursts on, throws when due, lets the stone go at
# its moment, rolls after the Hero when free to, and hops after a throw.
func _process(delta: float) -> void:
	_fly(delta)
	_burst(delta)
	visible = is_present()
	if not visible:
		_was_present = false
		return
	if not _was_present:
		# New this run (Ballistics just reached the level): it comes in at the Hero
		# and rolls out to its place.
		_was_present = true
		position = _hero.position
		_next_throw = GameClock.now() + float(_rules["interval"])
	var now := GameClock.now()
	if now >= _next_throw and not _throwing:
		_next_throw = now + float(_rules["interval"])
		fire()
	if _throwing:
		if _alive(_target):
			_spot_seen = _target.position
		if now >= _release_at:
			_release()
	if not holds_still():
		var was := position
		position = position.lerp(_spot(), minf(float(_rules["follow_speed"]) * delta, 1.0))
		if absf(position.x - was.x) > 0.05:
			_face(position.x < was.x)
		_keep_apart()
	cooldown_bar.fraction = reload_fraction()
	var pose := Ballista.hop_pose(_rules.get("hop", {}), now - _released_at, _sprite.flip_h)
	_sprite.position = pose[0]
	_sprite.rotation = pose[1]


## Whether it stands still: from still_seconds before a throw is due (with an
## enemy in range) until still_seconds after its stone leaves.
func holds_still() -> bool:
	var now := GameClock.now()
	if _throwing or now < _still_until:
		return true
	return _next_throw - now <= float(_rules["still_seconds"]) \
			and not SpatialGrid.in_radius(position, float(_rules["range"])).is_empty()


# The stone leaves, for where its enemy stands now (or was last seen alive).
func _release() -> void:
	_throwing = false
	_released_at = _release_at
	_still_until = _release_at + float(_rules["still_seconds"])
	_thrown += 1
	var sprite := AnimatedSprite2D.new()
	sprite.sprite_frames = AssetDB.get_frames(_rules["stone"])
	sprite.top_level = true
	sprite.z_index = ShotArt.FLYING_Z
	sprite.scale = Vector2.ONE * float(_rules["stone_scale"])
	sprite.play("idle")
	add_child(sprite)
	var from := global_position - Vector2(0.0, float(_rules["release_height"]))
	sprite.global_position = from
	var low := int(_rules["damage_min"])
	var roll := low + floori(_chance("roll") * (int(_rules["damage_max"]) - low + 1))
	_stones.append({"sprite": sprite, "from": from, "to": _spot_seen, "age": 0.0, "target": _target, "roll": roll})
	_target = null


# Moves each stone along its arc, following its enemy, and lands it at the end.
func _fly(delta: float) -> void:
	if _stones.is_empty():
		return
	var seconds := float(_rules["stone_seconds"])
	for stone: Dictionary in _stones.duplicate():
		stone["age"] += delta
		# It follows its enemy down, so a walking one is still struck.
		var target: Variant = stone["target"]
		if _alive(target):
			stone["to"] = (target as Creature).position
		var t := minf(float(stone["age"]) / seconds, 1.0)
		var lift := sin(t * PI) * float(_rules["stone_height"])
		(stone["sprite"] as Node2D).global_position = (stone["from"] as Vector2).lerp(stone["to"], t) - Vector2(0.0, lift)
		if t >= 1.0:
			(stone["sprite"] as Node).queue_free()
			_stones.erase(stone)
			_land(stone)


# A stone lands: it hurts its enemy and those in the splash, with a burst.
func _land(stone: Dictionary) -> void:
	var at: Vector2 = stone["to"]
	var roll: int = stone["roll"]
	var struck: Array[Creature] = []
	var target: Variant = stone["target"]
	if _alive(target):
		struck.append(target as Creature)
	var splash := float(_rules["splash_radius"])
	if splash > 0.0:
		for creature in SpatialGrid.overlap_circle(at, splash):
			if creature.is_alive() and not creature in struck:
				struck.append(creature)
	for creature in struck:
		var damage := damage_to(creature, roll)
		DamageTally.add("catapult", creature, damage)
		creature.take_damage(damage)
	AudioDB.play_sfx(_rules["sound_hit"])
	var sprite := AnimatedSprite2D.new()
	var frames := AssetDB.get_frames(_rules["hit"])
	sprite.sprite_frames = frames
	sprite.top_level = true
	sprite.z_index = ShotArt.FLYING_Z
	sprite.scale = Vector2.ONE * float(_rules["hit_scale"])
	add_child(sprite)
	sprite.global_position = at
	sprite.play("idle")
	var fps := maxf(frames.get_animation_speed("idle"), 1.0) if frames.has_animation("idle") else 1.0
	var count := frames.get_frame_count("idle") if frames.has_animation("idle") else 0
	_bursts.append({"sprite": sprite, "left": count / fps})


# Frees each landing burst once it has played.
func _burst(delta: float) -> void:
	for burst: Dictionary in _bursts.duplicate():
		burst["left"] -= delta
		if burst["left"] <= 0.0:
			(burst["sprite"] as Node).queue_free()
			_bursts.erase(burst)


# Whether an enemy (which may have been freed) is still on the field and alive.
func _alive(creature: Variant) -> bool:
	return creature != null and is_instance_valid(creature) and (creature as Creature).is_inside_tree() \
			and (creature as Creature).is_alive()


# The picture throws to the right; mirrored about its foot to throw left.
func _face(left: bool) -> void:
	_sprite.flip_h = left
	_sprite.offset = Vector2(_anchor.x - _size.x, -_anchor.y) if left else -_anchor
	# The bar keeps under the middle of the picture.
	if cooldown_bar != null and _sprite.sprite_frames != null and _sprite.sprite_frames.has_animation("idle"):
		cooldown_bar.position.x = WorldBar.picture_middle(_sprite.sprite_frames.get_frame_texture("idle", 0),
				_anchor, left) * _sprite.scale.x


# Beside the Hero, behind the way they ride: on the Ballista's side while it
# rides along (it changes sides only after side_delay), so they don't cross.
func _spot() -> Vector2:
	var offset := Vector2(_rules.get("offset", [0, 0])[0], _rules.get("offset", [0, 0])[1])
	if _riding_ballista():
		offset.x *= ballista.side()
	elif _hero.facing.x < 0.0:
		offset.x = -offset.x
	return _hero.position + offset


# Whether a Ballista rides along now, whose side it keeps to.
func _riding_ballista() -> bool:
	return ballista != null and is_instance_valid(ballista) and ballista.visible


# Pushes it away from the Ballista while they are nearer than keep_apart.
func _keep_apart() -> void:
	var others: Array = keep_clear_of.duplicate()
	if not ballista in others:
		others.append(ballista)
	position = Ballista.kept_apart(position, others, float(_rules.get("keep_apart", 0.0)))


# Plays an animation the art has; others are skipped.
func _play(group: String) -> void:
	if _sprite.sprite_frames != null and _sprite.sprite_frames.has_animation(group):
		_sprite.play(group)


# From 0 up to 1, from the run's seed without drawing on Rng.
func _chance(key: String) -> float:
	return posmod(hash([Rng.current_seed, "field_catapult", _thrown, key]), 1000000) / 1000000.0
