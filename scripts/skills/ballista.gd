class_name Ballista
extends Node2D
## Artillery: a Ballista rides beside the Hero, facing the way it goes. Every
## interval it fires at the enemy in range with the most others within
## group_radius of it (the thickest crowd; of equals, the one with the most Hit
## Points): waves of
## bolts by Artillery level (Basic two single bolts, Advanced one wave of three
## fanned out, Expert two such waves). Bolts fly straight and hit the first enemy
## in their way. As in HoMM3, its damage is 2 to 3 times the
## Hero's Attack + 1, and its own Attack plus the Hero's goes into the allies'
## formula. A war machine: it can't be hurt and isn't a creature.
## The Blacksmith's Ballista (WarMachines) rides along without Artillery too,
## firing without_skill's smaller volley. A second one
## (second, bought at the Weaponsmith) rides on the Hero's other side.
## Each wave plays HoMM3's shooting up, straight or down, and its bolts leave
## from the game's launch point at the shooting's climax frame, as in VCMI. It
## stands still from still_seconds before a wave starts until still_seconds
## after its bolts leave. Then it rolls back to the Hero slowly at first and
## quickly faster (catch_up: from `start` of follow_speed up to `peak` of it
## over `seconds`, until it is back at its spot). It comes into the run at the
## Hero's own spot and rolls out to its place beside them.
## As its bolts leave it hops: its picture kicks back from the shot, lifts and
## tips, and settles (hop; looks only).
## It changes sides only once the Hero has faced the other way for side_delay
## seconds, so a quick turn doesn't send it across. While it
## reloads, from aim.from of the way to its next volley, it turns to the crowd
## it would shoot at and tips its picture a little up or down toward it (aim;
## looks only). While it rolls it tips less and turns more slowly
## (aim.rolling_share), and it flips to the way it rolls only at flip_speed
## sideways, so it wobbles less as the Hero moves.
## Two Ballistas don't drive alike (fuzz): each one's speed swells and ebbs and
## its spot drifts a little round its place, on its own beat, and the second
## waits a little longer before changing sides.

const BALANCE_PATH := "res://data/balance.json"
const ART := "ui/war_machine/ballista"
const BOLT := "ui/war_machine/bolt"
const SHOOT_SOUND := "sfx/war_machine/ballista/shoot"
## Most enemies looked at as the middle of a crowd; with more in range, every
## few are.
const CROWD_TRIES := 48

## The Weaponsmith's second Ballista: present with two bought, on the other side.
var second := false
## The other Ballista, whose aim this one shies from (partner_apart); set by the run.
var partner: Ballista

var _hero: Hero
var _rules: Dictionary = {}
var _sprite := AnimatedSprite2D.new()
var _next_volley := 0.0
## Waves still to leave this volley, as their GameClock times.
var _queued: Array[float] = []
var _target: Creature
## Whether a wave's shooting has begun and its bolts have yet to leave: at
## _release_at on GameClock, at _wave_target (last seen alive at _wave_spot),
## from the launch point for _wave_aim (UnitSprite.aim_of()). _released_at: when
## the last bolts left.
var _wave_pending := false
var _wave_spot := Vector2.ZERO
var _release_at := 0.0
var _released_at := -INF
var _wave_target: Creature
var _wave_aim := "middle"
## Until when, on GameClock, it stands still after its last bolts left.
var _still_until := 0.0
## Of {"node": AnimatedSprite2D, "way": Vector2 (unit), "left": pixels still to
## fly, "number", "struck"}.
var _bolts: Array[Dictionary] = []
var _idle_bolts: Array[AnimatedSprite2D] = []
## Whether it was there last frame, and whether it stood still then.
var _was_present := false
var _was_still := false
## Since when, on GameClock, it rolls back to the Hero after a volley; -INF once
## it is back at its spot.
var _rolling_since := -INF
## Counts bolts, to vary the rolls without drawing on Rng.
var _fired := 0
## Under the Ballista, filling up until the next volley.
var cooldown_bar: WorldBar
## The other war machines riding with the Hero, which it keeps keep_apart
## pixels from while it rolls (set by the run).
var keep_clear_of: Array[Node2D] = []
## Which side of the Hero it keeps to: 1 as offset is written (the Hero facing
## right), -1 mirrored. _side_asked: since when, on GameClock, the Hero has
## faced the other way; -INF while they don't.
var _side := 1.0
var _side_asked := -INF
## While reloading: the enemy it aims at, when it next looks for one, and how
## far its picture is tipped toward it now (radians).
var _aim_target: Creature
var _aim_look_at := 0.0
var _aim_tilt := 0.0
## Whether it rolled faster than rolling_speed last frame: its aim tips and
## turns more slowly then (aim.rolling_share), so it wobbles less on the move.
var _rolling := false


## Reads its rules and makes it ready for a run, beside the Hero.
func setup(hero: Hero) -> void:
	_hero = hero
	var rules: Variant = JsonFile.load_field(BALANCE_PATH, "skills")
	_rules = rules["ballista"] if rules is Dictionary else {}
	_sprite.sprite_frames = AssetDB.get_frames(ART)
	_sprite.scale = Vector2.ONE * float(_rules.get("scale", 1.0))
	if _sprite.get_parent() == null:
		add_child(_sprite)
		_sprite.animation_finished.connect(func() -> void: _play("idle"))
	if cooldown_bar == null:
		cooldown_bar = WorldBar.new("ballista")
		add_child(cooldown_bar)
	cooldown_bar.position = Vector2(0.0, _bar_drop())
	_play("idle")
	_next_volley = GameClock.now() + float(_rules.get("interval", 0.0))
	_fired = 0
	_wave_pending = false
	_wave_target = null
	_released_at = -INF
	_still_until = 0.0
	_was_still = false
	_rolling_since = -INF
	_side = -1.0 if hero.facing.x < 0.0 else 1.0
	_side_asked = -INF
	_aim_target = null
	_aim_look_at = 0.0
	_aim_tilt = 0.0
	_rolling = false
	position = _spot()
	visible = is_present()
	_was_present = visible


## While the Hero has Artillery or brought the Blacksmith's Ballista.
func is_present() -> bool:
	if _hero == null or _rules.is_empty():
		return false
	if second:
		return WarMachines.owned("ballista", _hero) >= 2
	return _hero.skills.level("artillery") > 0 or "ballista" in _hero.war_machines


## One bolt's damage against an enemy with the given Defense, before doubling.
func damage_against(enemy_defense: float, roll: int) -> float:
	return WarMachines.shot_damage(_hero, float(_rules["attack"]), enemy_defense, roll)


## How many bolts are in the air.
func bolts_flying() -> int:
	return _bolts.size()


## Fires a volley now (debug and tests). False with nothing in range.
func fire() -> bool:
	_target = _crowded()
	if _target == null:
		return false
	_queued.clear()
	for i in _by_level("waves"):
		_queued.append(GameClock.now() + i * float(_rules["shot_gap"]))
	return true


## Waves a volley fires, or bolts in each wave, at the Hero's Artillery level
## (without_skill's with none).
func _by_level(key: String) -> int:
	if _hero.skills.level("artillery") <= 0:
		return int(_rules["without_skill"][key])
	var per_level: Array = _rules[key]
	return int(per_level[clampi(_hero.skills.level("artillery"), 1, per_level.size()) - 1])


# Each frame: moves bolts on, starts a volley when due, shoots its waves, keeps
# its side, aims while reloading, and rolls after the Hero when free to.
func _process(delta: float) -> void:
	visible = is_present()
	_fly(delta)
	if not visible:
		_was_present = false
		return
	if not _was_present:
		# New this run (Artillery learned, or bought at the Factory): it comes in
		# at the Hero and rolls out to its place.
		_was_present = true
		position = _hero.position
	if GameClock.now() >= _next_volley and _queued.is_empty() and not _wave_pending:
		_next_volley = GameClock.now() + float(_rules["interval"])
		fire()
	if _wave_pending and _alive(_wave_target):
		_wave_spot = _body_spot(_wave_target)
	_waves()
	_update_side()
	var aimed := _aim(delta)
	var still := holds_still()
	if _was_still and not still:
		_rolling_since = GameClock.now()
	_was_still = still
	if not still:
		var was := position
		position = position.lerp(_spot(), minf(float(_rules["follow_speed"]) * _pace() * _fuzz_pace() * delta, 1.0))
		position = kept_apart(position, keep_clear_of, float(_rules.get("keep_apart", 0.0)))
		_rolling = position.distance_to(was) > float(_rules.get("rolling_speed", 0.0)) * delta
		# Faces the way it rolls, except while it shoots or aims (it faces its target
		# then); only when it rolls sideways at flip_speed or more, so drifting
		# up or down beside the Hero doesn't flip it to and fro.
		if absf(position.x - was.x) > maxf(float(_rules.get("flip_speed", 0.0)) * delta, 0.05) \
				and not _shooting() and not aimed:
			_sprite.flip_h = position.x < was.x
	else:
		_rolling = false
	cooldown_bar.fraction = reload_fraction()
	var pose := hop_pose(_rules.get("hop", {}), GameClock.now() - _released_at, _sprite.flip_h)
	_sprite.position = pose[0]
	_sprite.rotation = pose[1] + _aim_tilt


## The point nearest at that is gap pixels or more from each of the others
## shown (the war machines riding with the Hero), so they don't stack on one
## another when they swap sides or catch up.
static func kept_apart(at: Vector2, others: Array, gap: float) -> Vector2:
	if gap <= 0.0:
		return at
	for other: Node2D in others:
		if other == null or not is_instance_valid(other) or not other.visible:
			continue
		var away := at - other.position
		if away.length() >= gap:
			continue
		if away.length() < 0.01:
			away = Vector2.DOWN
		at = other.position + away.normalized() * gap
	return at


## Which side of the Hero it keeps to: 1 as offset is written, -1 mirrored.
func side() -> float:
	return _side


## How far its picture is tipped toward the crowd it aims at, in radians.
func aim_tilt() -> float:
	return _aim_tilt


# The side follows the Hero's facing once they have kept it for side_delay.
func _update_side() -> void:
	var wanted := -1.0 if _hero.facing.x < 0.0 else 1.0
	if wanted == _side:
		_side_asked = -INF
		return
	if _side_asked == -INF:
		_side_asked = GameClock.now()
	var delay := float(_rules.get("side_delay", 0.0))
	if second:
		delay += float(_rules.get("fuzz", {}).get("side_delay", 0.0))
	if GameClock.now() - _side_asked >= delay:
		_side = wanted
		_side_asked = -INF


# While it reloads and nothing is being shot: turns to the crowd it would shoot
# at and tips toward it. Returns whether it is aiming at one.
func _aim(delta: float) -> bool:
	var rules: Dictionary = _rules.get("aim", {})
	var wanted := 0.0
	var aiming := false
	if not rules.is_empty() and not _shooting() and not _wave_pending and _queued.is_empty() \
			and reload_fraction() >= float(rules["from"]):
		if GameClock.now() >= _aim_look_at or not _alive(_aim_target):
			_aim_look_at = GameClock.now() + float(rules["look_seconds"])
			_aim_target = _crowded()
		if _aim_target != null:
			aiming = true
			var toward := _aim_target.global_position - global_position
			# Turns only when the crowd is clearly on the other side, so rolling
			# past it doesn't flip it to and fro.
			if absf(toward.x) > float(rules.get("turn_margin", 0.0)):
				_sprite.flip_h = toward.x < 0.0
			# Up or down by how steeply the crowd lies, mirrored when it faces left.
			var steep := clampf(toward.normalized().y, -1.0, 1.0)
			wanted = deg_to_rad(float(rules["tilt_degrees"])) * steep * (-1.0 if _sprite.flip_h else 1.0) \
					* (float(rules.get("rolling_share", 1.0)) if _rolling else 1.0)
	else:
		_aim_target = null
	var turn := float(rules.get("turn_speed", 0.0)) * (float(rules.get("rolling_share", 1.0)) if _rolling else 1.0)
	_aim_tilt = lerpf(_aim_tilt, wanted, minf(turn * delta, 1.0)) if not rules.is_empty() else 0.0
	return aiming


## A war machine's picture age seconds after it shot, as [offset, rotation]: it
## kicks back from its aim, lifts and tips back, then settles over hop.seconds.
## Nothing once that is over, or without a hop.
static func hop_pose(hop: Dictionary, age: float, faces_left: bool) -> Array:
	var seconds := float(hop.get("seconds", 0.0))
	if seconds <= 0.0 or age < 0.0 or age >= seconds:
		return [Vector2.ZERO, 0.0]
	var t := age / seconds
	# Thrown back at once, easing home; up and down again in the first part.
	var kick := minf(t * 8.0, 1.0) * (1.0 - t) * (1.0 - t)
	var lift := sin(PI * minf(t / 0.6, 1.0))
	var away := 1.0 if faces_left else -1.0
	return [Vector2(away * float(hop.get("back", 0.0)) * kick, -float(hop.get("height", 0.0)) * lift),
			away * deg_to_rad(float(hop.get("tilt_degrees", 0.0))) * kick]


# Starts the waves that are due and lets their bolts go at the climax frame. A
# wave waits for the last one's bolts to leave, so as not to cut its shooting
# short. Times run from when each was due, so a long frame loses none.
func _waves() -> void:
	var now := GameClock.now()
	while true:
		if _wave_pending:
			if now < _release_at:
				return
			_release_wave()
		elif not _queued.is_empty() and now >= _queued[0]:
			var start := maxf(float(_queued.pop_front()), _released_at)
			if not _alive(_target):
				_target = _crowded()
			if _target != null:
				_wave(_target, start)
		else:
			return


## Whether it stands still: from still_seconds before a wave is due (with an
## enemy in range) until still_seconds after its bolts leave.
func holds_still() -> bool:
	var now := GameClock.now()
	if _wave_pending or now < _still_until:
		return true
	var still := float(_rules.get("still_seconds", 0.0))
	if not _queued.is_empty():
		return _queued[0] - now <= still
	return _next_volley - now <= still and not SpatialGrid.in_radius(position, float(_rules["range"])).is_empty()


# Whether an enemy (which may have been freed) is still on the field and alive.
func _alive(creature: Creature) -> bool:
	return creature != null and is_instance_valid(creature) and creature.is_inside_tree() and creature.is_alive()


# Whether a shooting animation is playing.
func _shooting() -> bool:
	return String(_sprite.animation).begins_with("shoot") and _sprite.is_playing()


# Seconds from the start of the shooting on screen to its climax frame, at which
# the bolts leave (HoMM3's, as VCMI times it). Zero for art without one.
func _climax_seconds() -> float:
	var frames := _sprite.sprite_frames
	if frames == null or not frames.has_animation(_sprite.animation):
		return 0.0
	var count := frames.get_frame_count(_sprite.animation)
	var climax := clampi(int(frames.get_meta("climax", 1)), 1, maxi(count, 1))
	return (climax - 1) / maxf(frames.get_animation_speed(_sprite.animation), 0.001)


## From 0 just after a volley up to 1 when the next is due.
func reload_fraction() -> float:
	var interval := float(_rules.get("interval", 0.0))
	if interval <= 0.0:
		return 1.0
	return clampf(1.0 - (_next_volley - GameClock.now()) / interval, 0.0, 1.0)


# How far under the Ballista's middle its bar sits: below its drawn body.
func _bar_drop() -> float:
	var below := float(JsonFile.feel("world_bars").get("ballista", {}).get("below", 0.0))
	var frames := _sprite.sprite_frames
	if frames == null or not frames.has_animation(&"idle") or frames.get_frame_count(&"idle") == 0:
		return below
	var art := frames.get_frame_texture(&"idle", 0)
	if art == null:
		return below
	# The sprite is drawn centred; the bar goes under the lowest drawn pixel.
	var image := art.get_image()
	var bottom := float(image.get_used_rect().end.y) - image.get_height() / 2.0 + _sprite.offset.y
	return bottom * _sprite.scale.y + below


# Beside the Hero, on the side away from where they ride.
func _spot() -> Vector2:
	var offset := Vector2(_rules.get("offset", [0, 0])[0], _rules.get("offset", [0, 0])[1])
	offset.x *= -_side if second else _side
	return _hero.position + offset + _fuzz_drift()


# Its own beat for fuzz: the second Ballista's is slower and out of step with
# the first's. As [period stretch, phase in radians].
func _fuzz_beat() -> Array:
	return [1.37, 2.2] if second else [1.0, 0.0]


## How much faster or slower than follow_speed it rolls now: 1 give or take
## fuzz.speed, swelling and ebbing over fuzz.seconds on its own beat.
func _fuzz_pace() -> float:
	var fuzz: Dictionary = _rules.get("fuzz", {})
	if fuzz.is_empty():
		return 1.0
	var beat := _fuzz_beat()
	var period := maxf(float(fuzz["seconds"]) * float(beat[0]), 0.001)
	return 1.0 + float(fuzz["speed"]) * sin(GameClock.now() * TAU / period + float(beat[1]))


## How far its spot has drifted from its place now: up to fuzz.drift pixels
## each way, on its own beat.
func _fuzz_drift() -> Vector2:
	var fuzz: Dictionary = _rules.get("fuzz", {})
	if fuzz.is_empty():
		return Vector2.ZERO
	var beat := _fuzz_beat()
	var period := maxf(float(fuzz["seconds"]) * float(beat[0]), 0.001)
	var t := GameClock.now() * TAU / period + float(beat[1])
	return Vector2(sin(t * 0.83), sin(t * 0.61 + 1.3)) * float(fuzz["drift"])


## How fast it follows, as a share of follow_speed: 1, but after a volley from
## catch_up.start up to catch_up.peak over catch_up.seconds, quickening as it
## goes, and at peak until it is back at its spot.
func _pace() -> float:
	var rules: Dictionary = _rules.get("catch_up", {})
	if rules.is_empty() or _rolling_since == -INF:
		return 1.0
	if position.distance_to(_spot()) <= float(rules["near"]):
		_rolling_since = -INF
		return 1.0
	var share := clampf((GameClock.now() - _rolling_since) / maxf(float(rules["seconds"]), 0.001), 0.0, 1.0)
	return lerpf(float(rules["start"]), float(rules["peak"]), share * share)


# The enemy in range with the most enemies within group_radius of it; of
# equals, the one with the most Hit Points. Null with none in range. With two
# Ballistas, one within partner_apart.within of the other's aim counts only
# partner_apart.share of its crowd, so they mostly shoot at different crowds.
func _crowded() -> Creature:
	var near := SpatialGrid.in_radius(position, float(_rules["range"]))
	var reach := float(_rules.get("group_radius", 0.0))
	var apart: Dictionary = _rules.get("partner_apart", {})
	var aim: Creature = null
	if partner != null and partner.is_present() and not apart.is_empty():
		aim = partner.aimed_at()
	var best: Creature = null
	var most := -1.0
	var step := maxi(ceili(near.size() / float(CROWD_TRIES)), 1)
	for i in range(0, near.size(), step):
		var creature: Creature = near[i]
		var count := 0.0
		if reach > 0.0:
			for other: Creature in near:
				if other.position.distance_squared_to(creature.position) <= reach * reach:
					count += 1.0
		if aim != null and aim.position.distance_to(creature.position) <= float(apart["within"]):
			count *= float(apart["share"])
		if count > most or (count == most and creature.hp > best.hp):
			best = creature
			most = count
	return best


## The enemy this Ballista is shooting or about to shoot at, while alive; null otherwise.
func aimed_at() -> Creature:
	for creature: Creature in [_wave_target if _wave_pending else null, _target]:
		if _alive(creature):
			return creature
	return null


# A wave's shooting at the target, begun at start on GameClock, with one sound:
# up, straight or down as the target lies. Its bolts leave at the climax frame.
func _wave(target: Creature, start: float) -> void:
	var toward := target.global_position - global_position
	_sprite.flip_h = toward.x < 0.0
	_wave_aim = UnitSprite.aim_of(toward)
	var group := "shoot_" + _wave_aim
	_play(group if _sprite.sprite_frames != null and _sprite.sprite_frames.has_animation(group) else "shoot")
	AudioDB.play_sfx(SHOOT_SOUND)
	_wave_target = target
	_wave_spot = _body_spot(target)
	_wave_pending = true
	_release_at = start + _climax_seconds()


# The wave's bolts, fanned round the line from the launch point to its target,
# or to where it was last seen should it have died meanwhile: they fly on and
# hit whatever is in their way.
func _release_wave() -> void:
	_wave_pending = false
	_released_at = _release_at
	_still_until = _release_at + float(_rules.get("still_seconds", 0.0))
	# At the middle of the body, as high as spells fly to meet it.
	var spot := _body_spot(_wave_target) if _alive(_wave_target) else _wave_spot
	_wave_target = null
	var from := global_position + _launch_offset()
	var aim := from.direction_to(spot)
	if aim.is_zero_approx():
		aim = Vector2.RIGHT
	var count := _by_level("bolts")
	var spread := deg_to_rad(float(_rules["spread_degrees"]))
	for i in count:
		_shoot(from, aim.rotated((i - (count - 1) / 2.0) * spread))


# Where the wave's bolts leave from the Ballista's middle, as drawn: HoMM3's
# launch point for its aim, turned the way it faces. Zero for art without one.
func _launch_offset() -> Vector2:
	var frames := _sprite.sprite_frames
	if frames == null:
		return Vector2.ZERO
	var points: Dictionary = frames.get_meta("launch", {})
	var animation := _sprite.animation
	if points.is_empty() or frames.get_frame_count(animation) == 0:
		return Vector2.ZERO
	var anchors: Dictionary = frames.get_meta("anchors", {})
	var size := frames.get_frame_texture(animation, 0).get_size()
	# The sprite is drawn centred on the node; launch points are from the anchor.
	var anchor: Vector2 = anchors.get(String(animation), size / 2.0)
	var point: Vector2 = anchor - size / 2.0 + (points.get(_wave_aim, Vector2.ZERO) as Vector2) + _sprite.offset
	if _sprite.flip_h:
		point.x = -point.x
	return point * _sprite.scale


# One bolt, flying straight along way from from.
func _shoot(from: Vector2, way: Vector2) -> void:
	_fired += 1
	var node: AnimatedSprite2D = _idle_bolts.pop_back() if not _idle_bolts.is_empty() else AnimatedSprite2D.new()
	if node.get_parent() == null:
		node.sprite_frames = AssetDB.get_frames(BOLT)
		node.top_level = true
		node.z_index = ShotArt.FLYING_Z
		node.scale = _sprite.scale
		add_child(node)
	node.visible = true
	node.global_position = from
	_aim_bolt(node, way)
	_bolts.append({"node": node, "way": way, "left": float(_rules["range"]), "number": _fired,
			"struck": []})


# The game draws the bolt in ShotArt.AIMS frames, from straight up to straight
# down facing right: the one drawn nearest the way it flies (ShotArt.aim_frame),
# mirrored for the left. It flies straight, without turning through them. Other
# art is turned instead.
func _aim_bolt(node: AnimatedSprite2D, way: Vector2) -> void:
	node.stop()
	node.animation = &"idle"
	var frames := 0
	if node.sprite_frames != null and node.sprite_frames.has_animation(&"idle"):
		frames = node.sprite_frames.get_frame_count(&"idle")
	if frames < ShotArt.AIMS:
		node.frame = 0
		node.flip_h = false
		# Such art points up.
		node.rotation = way.angle() + PI / 2.0
		return
	node.rotation = 0.0
	node.flip_h = way.x < 0.0
	node.frame = ShotArt.aim_frame(way, frames)


# Moves each bolt straight on; the first enemy it touches is hurt, and the bolt
# stops there unless Ultimate Artillery lets it pierce.
func _fly(delta: float) -> void:
	for i in range(_bolts.size() - 1, -1, -1):
		var bolt := _bolts[i]
		var node: AnimatedSprite2D = bolt["node"]
		var step := minf(float(_rules["bolt_speed"]) * delta, bolt["left"])
		var from := node.global_position
		node.global_position = from + (bolt["way"] as Vector2) * step
		bolt["left"] -= step
		# Ultimate Artillery: the bolt flies on through every enemy, striking each once.
		var pierces := _hero.stats.get_stat("bolt_pierce") > 0.0
		var hit := _first_hit(from, node.global_position, bolt["struck"])
		var stops := hit != null and not pierces
		# Piercing, it may meet several in one frame.
		while hit != null:
			var low := int(_rules["damage_min"])
			var roll := low + floori(_roll_of(bolt["number"]) * (int(_rules["damage_max"]) - low + 1))
			var damage := damage_against(hit.defense_now(), roll)
			DamageTally.add("ballista", hit, damage)
			hit.take_damage(damage)
			bolt["struck"].append(hit)
			if not pierces:
				break
			hit = _first_hit(from, node.global_position, bolt["struck"])
		if stops or bolt["left"] <= 0.0:
			node.visible = false
			_idle_bolts.append(node)
			_bolts.remove_at(i)


# Where a bolt meets a creature on screen: its body's middle, as high as a
# spell flying at spell_effect_height meets it (Creature.body_center), drawn
# that height up.
func _body_spot(creature: Creature) -> Vector2:
	return creature.body_center() - Vector2(0.0, _effect_height())


# How high spells (and bolts) fly over the ground (balance.json).
func _effect_height() -> float:
	return float(JsonFile.cached_field(EnemyFactory.BALANCE_PATH, "spell_effect_height"))


# The living enemy nearest the start of this step that the bolt touched, or null.
# The bolt is drawn at body height, so it is met at the creatures' bodies.
func _first_hit(from: Vector2, to: Vector2, struck: Array = []) -> Creature:
	var best: Creature = null
	var down := Vector2(0.0, _effect_height())
	for creature in SpatialGrid.along_line(to_local(from) + position + down, to_local(to) + position + down,
			float(_rules["bolt_radius"]) * 2.0, true):
		if creature.is_alive() and not creature in struck and (best == null or from.distance_squared_to(creature.global_position) < from.distance_squared_to(best.global_position)):
			best = creature
	return best


# A bolt's damage roll, from 0 up to 1, from the run's seed.
func _roll_of(number: int) -> float:
	return posmod(hash([Rng.current_seed, _key(), number, "roll"]), 1000000) / 1000000.0


# The rolls' own key: the second Ballista's differs, or its bolts would roll
# the same as the first's of the same number.
func _key() -> String:
	return "ballista_2" if second else "ballista"


# Plays an animation the art has; others are skipped.
func _play(group: String) -> void:
	if _sprite.sprite_frames != null and _sprite.sprite_frames.has_animation(group):
		_sprite.play(group)
