class_name CreatureBehavior
extends RefCounted
## How an enemy moves and attacks. One is made per creature. The default chases
## the Hero, keeping its distance from other creatures, and attacks from the edge
## of the space around the Hero (hero_clearance), which no enemy can enter.

const BALANCE_PATH := "res://data/balance.json"

## The shared settings, read once.
static var _rules: Dictionary = {}
## Settings every creature reads every frame, kept beside _rules so no lookup
## is needed: rules() fills them as it reads _rules, forget_rules() has them
## read again with it.
static var _have_rules := false
static var _clearance := 0.0
static var _fly_height := 0.0
static var _body_contact := false

## Pixels per second this creature is being pushed out of others.
var _push := Vector2.ZERO
## 0 to 1: how far the way to the Hero is taken up by others.
var _blocked := 0.0
var _next_attack := 0.0
var _frame := 0
## Which way round a mountain or lake, and until when that holds.
var _side := 0.0
var _side_until := 0.0
## Seconds spent at the foot of a wall with no way round it.
var _hop_wait := 0.0
## Going round the castle's walls, where nearness to the Hero says nothing about
## who is in front.
var _detour := false
## Given up on a crowded way round: heading straight for the wall to hop it.
var _climbing := false
## Steps left to the Hero when the current look at its pace began, how long it has
## walked since, and how many steps it could have made.
var _steps_then := -1
var _watched := 0.0
var _could := 0.0
## A hop over the wall or a mountain under way: from where to where, and how
## far along (0 to 1); negative when not hopping. It takes _hop_seconds and
## rises _hop_height at the top.
var _hop_from := Vector2.ZERO
var _hop_to := Vector2.ZERO
var _hop_done := -1.0
var _hop_seconds := 1.0
var _hop_height := 0.0
## No look for open ground past a mountain before then (none was found).
var _mountain_retry := 0.0
## Whether it may hop the castle's walls. Only wave enemies climb; the castle's
## own garrison (GarrisonBehavior) never does.
var may_climb := true
## For art that vanishes and appears instead of walking (Devils); null otherwise.
var _blink: Blink
var _blink_checked := false


## Shots this creature has let go, for shoot_wait.
var _shots_fired := 0
## Whether its first shot has been put off yet.
var _first_shot_set := false
## When the second blow or shot of one that attacks twice is due, on GameClock;
## negative for none.
var _second_at := -1.0
## A shooter's shot begun and not let go yet: {target, damage}; empty for none.
## It leaves at the shooting's climax frame (UnitSprite.climax_reached).
var _pending: Dictionary = {}
## A Harpy flies back from the Hero until then, after its blow.
var _retreat_until := 0.0


## Puts off a shooter's first shot by up to shoot_fuzz.first seconds, a
## different while for each creature, so a wave that comes into range together
## doesn't fire as one. True while it still waits.
func holds_first_shot(creature: Creature) -> bool:
	if not _first_shot_set:
		_first_shot_set = true
		var first := float(rules().get("shoot_fuzz", {}).get("first", 0.0))
		_next_attack = maxf(_next_attack, GameClock.now() + first * _fuzz(creature, -1))
	return GameClock.now() < _next_attack


## Frozen by Tactics, a shooter's reload waits too, or all in reach would shoot
## at once as the freeze ends.
func hold_reload(delta: float) -> void:
	_next_attack += delta
	if _second_at >= 0.0:
		_second_at += delta


## The wait until a shooter's next shot: shoot_interval, a little shorter or
## longer each time (shoot_fuzz.interval, a share of it), so shooters that began
## together drift apart.
func shoot_wait(creature: Creature) -> float:
	_shots_fired += 1
	var share := float(rules().get("shoot_fuzz", {}).get("interval", 0.0))
	return float(rules()["shoot_interval"]) * (1.0 + share * (_fuzz(creature, _shots_fired) * 2.0 - 1.0))


# From 0 up to 1, its own for each creature and shot, without drawing on Rng.
func _fuzz(creature: Creature, shot: int) -> float:
	return posmod(hash([Rng.current_seed, "shoot_fuzz", creature.serial, shot]), 10000) / 10000.0


## The behavior for a creature's flags.
static func for_flags(flags: Array) -> CreatureBehavior:
	if "ranged" in flags:
		return load("res://scripts/creature_behaviors/shooter.gd").new()
	if "flying" in flags:
		return load("res://scripts/creature_behaviors/flyer.gd").new()
	return CreatureBehavior.new()


## balance.json's enemy_behavior block, read once (forget_rules() reads it again).
static func rules() -> Dictionary:
	if _rules.is_empty():
		var loaded: Variant = JsonFile.load_field(BALANCE_PATH, "enemy_behavior")
		if loaded is Dictionary:
			_rules = loaded
			_have_rules = not _rules.is_empty()
			_clearance = float(_rules.get("hero_clearance", 0.0))
			_fly_height = float(_rules.get("fly_height", 0.0))
			_body_contact = true if _rules.get("contact_from_body", false) else false
	return _rules


## enemy_behavior.contact_from_body (Creature.contact_spot).
static func body_contact() -> bool:
	if not _have_rules:
		rules()
	return _body_contact


## A setting listed per creature level, 1 to 7.
static func by_level(key: String, level: int) -> float:
	var listed: Array = rules()[key]
	return listed[clampi(level, 1, listed.size()) - 1]


## Read balance.json again on next use.
static func forget_rules() -> void:
	_rules = {}
	_have_rules = false
	_clearance = 0.0
	_fly_height = 0.0
	_body_contact = false


## One step: walk toward the Hero, or strike when at the edge of the space round them.
func update(creature: Creature, delta: float) -> void:
	_chase(creature, delta, creature.contact_spot(creature.target))


## One step straight away from the Hero (Creature.flee()).
func flee(creature: Creature, delta: float) -> void:
	_pending = {}
	_second_at = -1.0
	var away := creature.target.position.direction_to(creature.position)
	if away.is_zero_approx():
		away = Vector2.RIGHT
	_move(creature, away * _speed(creature) * _ground(creature), delta, INF)


# update() with the creature's contact spot already worked out.
func _chase(creature: Creature, delta: float, spot: Vector2) -> void:
	var to_hero := spot - creature.position
	var velocity := Vector2.ZERO
	if GameClock.now() < _retreat_until:
		# Strike and return: away again, as far as its seconds take it.
		velocity = -to_hero.normalized() * _speed(creature)
	elif to_hero.length() > _reach(creature) + 1.0:
		velocity = _heading(creature, to_hero.normalized()) * _speed(creature) * _ground(creature)
	else:
		_attack_by_contact(creature)
	_move(creature, velocity, delta)


# As close as the creature's middle can come to the Hero.
func _reach(creature: Creature) -> float:
	if not _have_rules:
		rules()
	# Breath reaches a hex past the creature struck.
	var reach := creature.radius + _clearance + creature.ability_reach
	# In the air they are drawn higher up, so they hold further off.
	return reach + _fly_height if creature.airborne else reach


# Its speed now, slowing included.
func _speed(creature: Creature) -> float:
	return creature.speed * creature.speed_mult()


# Scenery slows those on foot. Roads are the Hero's advantage.
func _ground(creature: Creature) -> float:
	var map := creature.target.map
	return creature.resisted(minf(map.speed_factor(creature.position, 1.0 - map.enemy_slowing()), 1.0)) if map != null and not creature.airborne else 1.0


# Turns aside from a mountain or lake ahead, never more than sideways. It keeps to the
# side it took until the way has been clear a while, or it would turn back and
# forth on the spot. One already among them, or with no way round, goes straight on.
# The castle's walls come first.
func _heading(creature: Creature, straight: Vector2) -> Vector2:
	var map := creature.target.map
	if map == null or creature.airborne:
		return straight
	# Round the castle's walls through an opening, if one is open.
	var toward := straight
	if map.siege_ground != null and not _climbing:
		toward = map.siege_ground.steer(creature.position, creature.target.position, straight)
	_detour = toward != straight
	var ahead: float = map.tile * rules()["mountain_look_ahead"]
	var rough_ahead := map.is_rough(creature.position + toward * ahead)
	var rough_here := map.is_rough(creature.position)
	if not _detour and (rough_ahead or rough_here) and _hop_mountain(creature, map, toward):
		return toward
	if rough_here or not rough_ahead:
		return toward
	var sides: Array[float] = [_side]
	if GameClock.now() >= _side_until:
		var first := 1.0 if creature.serial % 2 == 0 else -1.0
		sides = [first, -first]
	for turn: float in [0.25, 0.5]:
		for side in sides:
			var way := toward.rotated(turn * PI * side)
			if not map.is_rough(creature.position + way * ahead):
				_side = side
				_side_until = GameClock.now() + rules()["mountain_side_seconds"]
				return way
	return toward


# Far from the Hero, with the option on, a leap over the mountain or lake ahead
# to the first open ground past it on the map, instead of going round. True when
# one starts.
func _hop_mountain(creature: Creature, map: WorldMap, toward: Vector2) -> bool:
	var hop: Dictionary = rules().get("mountain_hop", {})
	if not Settings.mountain_hop or hop.is_empty() or not may_climb or _hop_done >= 0.0 \
			or GameClock.now() < _mountain_retry \
			or creature.position.distance_to(creature.target.position) < float(hop["from_distance"]):
		return false
	var step := map.tile * 0.5
	var passed := map.is_rough(creature.position)
	for i in range(1, ceili(float(hop["most_tiles"]) * 2.0) + 1):
		var at := creature.position + toward * step * i
		if not map.has_cell(map.cell_at(at)):
			break
		if map.is_rough(at):
			passed = true
		elif passed and (map.siege_ground == null or not map.siege_ground.is_blocked(at)):
			# Half a tile further, so it lands clear of the edge.
			var landing := at + toward * step * 0.5
			if map.is_rough(landing):
				landing = at
			_start_hop(creature.position, landing,
					maxf(creature.position.distance_to(landing) / maxf(_speed(creature) * float(hop["pace"]), 1.0),
							float(hop["least_seconds"])),
					float(hop["height"]))
			return true
	_mountain_retry = GameClock.now() + float(hop["retry_seconds"])
	return false


# Begins a hop in an arc from one point to another.
func _start_hop(from: Vector2, to: Vector2, seconds: float, height: float) -> void:
	_hop_from = from
	_hop_to = to
	_hop_seconds = maxf(seconds, 0.01)
	_hop_height = height
	_hop_done = 0.0


## Whether it is in the air on a hop, which nothing may cut short or push aside:
## it could come down inside a wall.
func is_hopping() -> bool:
	return _hop_done >= 0.0


## Whether it is between a fade-out and the end of its fade-in (Devils): nothing
## freezes it until it has come out.
func is_teleporting() -> bool:
	return _blink != null and _blink.busy()


## Touching the Hero, any creature strikes by contact, shooters too. True when
## it is that close.
func bump(creature: Creature) -> bool:
	if creature.position.distance_to(creature.contact_spot(creature.target)) > _reach(creature) + 1.0:
		return false
	_attack_by_contact(creature)
	return true


# A blow at the Hero when its next one is due, unless bad morale lets it go by.
func _attack_by_contact(creature: Creature) -> void:
	if _blink != null and _blink.busy():
		return
	# Held by a stack's Defend, with the option on: no blows.
	if Settings.held_no_contact and creature.held_by_allies():
		return
	# The second blow of one that strikes twice (a Crusader) comes through the
	# short safety its first blow gave the Hero.
	if _second_at >= 0.0 and GameClock.now() >= _second_at:
		# Not one left over from before the Hero rode out of reach.
		var late := GameClock.now() - _second_at > float(rules()["contact_interval"])
		_second_at = -1.0
		if not late:
			_strike(creature, true)
	if GameClock.now() < _next_attack:
		return
	_next_attack = GameClock.now() + float(rules()["contact_interval"]) * creature.blow_gap_mult()
	# Bad morale may let the blow go by; good morale wins a quick extra one.
	var morale := creature.morale_roll()
	if morale < 0:
		return
	if morale > 0:
		_next_attack = GameClock.now() + extra_blow_gap()
	_strike(creature, false)
	var gap := EnemyAbilities.second_attack_gap(creature, "double_strike")
	if gap >= 0.0:
		_second_at = GameClock.now() + gap
	if "strike_and_return" in creature.abilities:
		_retreat_until = GameClock.now() + float(EnemyAbilities.entry("strike_and_return")["seconds"])


# One blow at the Hero, with what the creature's abilities add to it.
func _strike(creature: Creature, follow_up: bool) -> void:
	var hero := creature.target
	creature.sprite.attack_at(hero.position - creature.position, float(rules()["contact_interval"]))
	AudioDB.play_sfx("sfx/creature/%s/attack" % creature.creature_id)
	var damage := creature.blow() * EnemyAbilities.blow_mult(creature, hero, true)
	var taken := hero.take_damage(damage, true, false, "contact/" + creature.log_name(), creature, follow_up,
			creature.attack)
	if follow_up and taken > 0.0:
		EnemyAbilities.count("double_strike", taken)
	EnemyAbilities.on_hit(creature, hero, taken, true)


# A shot at the Hero that is due, unless bad morale lets it go by.
func _attack_by_shot(creature: Creature) -> void:
	_next_attack = GameClock.now() + shoot_wait(creature) * creature.blow_gap_mult()
	# Bad morale may let the shot go by; good morale wins a quick extra one.
	var morale := creature.morale_roll()
	if morale < 0:
		return
	if morale > 0:
		_next_attack = GameClock.now() + extra_blow_gap()
	_shoot(creature)
	var gap := EnemyAbilities.second_attack_gap(creature, "double_shot")
	if gap >= 0.0:
		_second_at = GameClock.now() + gap


# The second shot of one that shoots twice (a Marksman), when it is due.
func _second_shot(creature: Creature) -> void:
	if _second_at < 0.0 or GameClock.now() < _second_at:
		return
	_second_at = -1.0
	if creature.shots != null:
		_shoot(creature)
		EnemyAbilities.count("double_shot")


# Begins one shot at the Hero, with what the creature's abilities add to it; it
# leaves at the animation's climax. One still waiting goes first.
func _shoot(creature: Creature) -> void:
	if not _pending.is_empty():
		_release(creature)
	creature.sprite.face(creature.target.position.x - creature.position.x)
	creature.sprite.shoot_at(creature.target.position - creature.position)
	AudioDB.play_sfx("sfx/creature/%s/shoot" % creature.creature_id)
	_pending = {"target": creature.target, "damage": creature.blow() * creature.shot_mult()
			* EnemyAbilities.blow_mult(creature, creature.target, false)}
	if creature.sprite.climax_reached():
		_release(creature)


# Lets the shot begun go, from where the art lets it go, at the target as it
# stands now.
func _release(creature: Creature) -> void:
	var target: Variant = _pending["target"]
	var damage: float = _pending["damage"]
	_pending = {}
	if not (is_instance_valid(target) and (target as Node2D).is_inside_tree()) or creature.shots == null:
		return
	var launch := ShotArt.launch(creature.sprite, creature.position, (target as Node2D).position,
			rules()["shot_height"])
	creature.shots.fire(launch["from"], target as Hero, damage, creature.creature_id, creature.level, null,
			0.0, 0.0, launch["lift"], creature)


## Seconds to good morale's extra blow or shot, as for the Hero's creatures.
static func extra_blow_gap() -> float:
	return float(MoraleLuck.rules()["extra_strike_gap"])


## What the creature leaves of the Experience it is worth as it dies: all of it.
func experience_left(creature: Creature) -> int:
	return creature.xp


## Gives up what it had begun when something else takes it over: a shot or second
## blow, which would leave long after, and a fade-out (Devils), coming back into
## view where it stands.
func drop_begun(creature: Creature) -> void:
	_pending = {}
	_second_at = -1.0
	_show_again(creature)


# Breaks off a jump begun (Devils): one fading out comes back where it stands.
func _show_again(creature: Creature) -> void:
	if _blink == null or not _blink.busy():
		return
	if creature.sprite.current_group() == "vanish":
		creature.sprite.play("appear")
	_blink.reset()


## Berserk: goes for the nearest other creature within its seek and strikes it
## by contact, leaving the Hero alone. With none near it stands.
func rampage(creature: Creature, delta: float) -> void:
	drop_begun(creature)
	var victim: Creature = null
	var closest := INF
	for other in SpatialGrid.in_radius(creature.position, creature.berserk_seek()):
		var distance := creature.position.distance_squared_to(other.position)
		if other != creature and other.is_alive() and distance < closest:
			closest = distance
			victim = other
	var velocity := Vector2.ZERO
	if victim != null:
		var to := victim.position - creature.position
		creature.sprite.face(to.x)
		# As near as the crowding lets two creatures come, and a pixel more.
		if to.length() > (creature.radius + victim.radius) * float(rules()["separation_spacing"]) + 1.0:
			velocity = to.normalized() * _speed(creature)
		elif GameClock.now() >= _next_attack:
			_next_attack = GameClock.now() + rules()["contact_interval"]
			var morale := creature.morale_roll()
			if morale > 0:
				_next_attack = GameClock.now() + extra_blow_gap()
			if morale >= 0:
				creature.sprite.attack_at(to, float(rules()["contact_interval"]))
				AudioDB.play_sfx("sfx/creature/%s/attack" % creature.creature_id)
				var damage := creature.blow()
				DamageTally.add("spell/berserk", victim, damage)
				victim.take_damage(damage)
				creature.spread_berserk(victim)
	if creature.sprite.holds_still():
		velocity = Vector2.ZERO
	var next := _outside_hero(creature, creature.position + velocity * delta)
	# On foot the castle's walls stop it, as they stop everyone else.
	var ground := creature.target.map.siege_ground if creature.target.map != null else null
	if ground != null and not creature.airborne:
		next = ground.slide(creature.position, next)
	creature.sprite.update_motion(velocity)
	if not next.is_equal_approx(creature.position):
		creature.move_to(next)


# Moves the creature: the hop under way, or its walk with the crowd's push,
# waiting behind those in front, kept out of the Hero's space and off walls.
# to_go: how far it is going, which a Devil's jump never passes; below 0 as far
# as the Hero.
func _move(creature: Creature, velocity: Vector2, delta: float, to_go := -1.0) -> void:
	if _hop_done >= 0.0:
		_hop(creature, delta)
		return
	_update_crowding(creature)
	# Those behind others wait instead of pressing into them.
	var waiting := 0.0 if _detour else _blocked
	var push := _push
	if not _blink_checked:
		_blink_checked = true
		_blink = Blink.new(creature.creature_id, creature.serial) if Blink.can(creature.sprite) else null
	if _blink != null:
		var limit := to_go
		if limit < 0.0:
			limit = creature.position.distance_to(creature.contact_spot(creature.target)) - _reach(creature)
		velocity = _blink.velocity(creature.sprite, velocity * (1.0 - waiting), limit, delta)
		waiting = 0.0
		# Not shoved along while fading in or out, or it would be seen to slide.
		if _blink.busy() and velocity.is_zero_approx():
			push = Vector2.ZERO
	# Not sliding along mid-blow.
	if creature.sprite.holds_still():
		velocity = Vector2.ZERO
		push = Vector2.ZERO
	var step := (velocity * (1.0 - waiting) + push) * delta
	# Also when the Hero rides into them: they are shoved to the edge.
	var next := _past_walls(creature, _outside_hero(creature, creature.position + step), delta)
	var moving := waiting < 1.0 and not next.is_equal_approx(creature.position)
	creature.sprite.update_motion(velocity if moving else Vector2.ZERO)
	# Standing still, it faces the Hero; walking, the way it goes.
	if not moving or velocity.is_zero_approx():
		creature.sprite.face(creature.target.position.x - creature.position.x)
	if not next.is_equal_approx(creature.position):
		creature.move_to(next)


# The castle's walls stop those on foot, who slide along them. With no way to
# the Hero at all, or when the way round is jammed, an enemy waits at the wall's
# foot, then hops over it. Being jostled while waiting doesn't start the wait
# again.
# gdlint: disable=max-returns
func _past_walls(creature: Creature, next: Vector2, delta: float) -> Vector2:
	var map := creature.target.map
	var ground := map.siege_ground if map != null else null
	if ground == null or creature.airborne:
		_hop_wait = 0.0
		_stop_climbing()
		return next
	# Well off the castle's ground, what the checks below come to there: nothing
	# blocks and the way is open (can_reach lays no field for a point off it).
	if ground.far_from(creature.position) and (not may_climb or not _climbing):
		_hop_wait = 0.0
		if may_climb:
			_watch_jam(creature, ground, delta)
		return next if ground.far_from(next) else ground.slide(creature.position, next)
	# Over the wall and in with the Hero: round the keep on foot from here.
	if _climbing and ground.both_inside(creature.position, creature.target.position):
		_stop_climbing()
	if ground.is_blocked(creature.position) or not may_climb:
		_hop_wait = 0.0
		return ground.slide(creature.position, next)
	if not _climbing and ground.can_reach(creature.position, creature.target.position):
		_hop_wait = 0.0
		_watch_jam(creature, ground, delta)
		return ground.slide(creature.position, next)
	var toward := creature.position.direction_to(creature.target.position)
	if not ground.is_blocked(creature.position + toward * ground.cell * float(ground.rules["wall_foot_cells"])):
		return ground.slide(creature.position, next)
	_hop_wait += delta
	if _hop_wait < float(ground.rules["hop_wait"]):
		return creature.position if ground.is_blocked(next) else next
	_hop_wait = 0.0
	_stop_climbing()
	var landing := ground.hop_target(creature.position, toward)
	if landing == Vector2.INF:
		return ground.slide(creature.position, next)
	_start_hop(creature.position, landing, float(ground.rules["hop_seconds"]), float(ground.rules["hop_height"]))
	return creature.position
# gdlint: enable=max-returns


# Up in an arc over the wall or mountain and down on the far side. A placeholder
# look: the picture rises and falls while the creature slides across.
func _hop(creature: Creature, delta: float) -> void:
	_hop_done = minf(_hop_done + delta / _hop_seconds, 1.0)
	creature.move_to(_hop_from.lerp(_hop_to, _hop_done))
	creature.sprite.position.y = -sin(PI * _hop_done) * _hop_height
	creature.sprite.update_motion(_hop_to - _hop_from)
	# Over the wall's picture while in the air, as flyers are.
	creature.z_index = 1
	if _hop_done >= 1.0:
		creature.sprite.position.y = 0.0
		creature.z_index = 0
		_hop_done = -1.0


# Going round, an enemy that gets along the way at well under its own pace is
# stuck in a crowd, at a gate or a breach, and climbs instead. Only the time it
# could walk counts: one held (Tactics, Blind, Quicksand) isn't jammed.
func _watch_jam(creature: Creature, ground: SiegeGround, delta: float) -> void:
	if not _detour:
		_stop_climbing()
		return
	var steps := ground.steps_to(creature.position, creature.target.position)
	if _steps_then < 0:
		_look_from(steps)
		return
	var pace := _speed(creature)
	if pace <= 0.0:
		return
	_watched += delta
	_could += pace * delta / ground.cell * SiegeGround.STRAIGHT
	if _watched < float(ground.rules["jam_seconds"]):
		return
	# Inside with the Hero no opening is jammed: it waits its turn in the crowd.
	if _steps_then - steps < _could * float(ground.rules["jam_pace"]) \
			and not ground.both_inside(creature.position, creature.target.position):
		_climbing = true
	_look_from(steps)


# Starts a look at its pace, with so many steps left.
func _look_from(steps: int) -> void:
	_steps_then = steps
	_watched = 0.0
	_could = 0.0


# Back to going round the walls instead of over them.
func _stop_climbing() -> void:
	_climbing = false
	_steps_then = -1


# The point, pushed out to the edge of the Hero's space when it lies inside it.
# The space is round the contact spot, where blows and pressing measure from too.
func _outside_hero(creature: Creature, at: Vector2) -> Vector2:
	var spot := creature.contact_spot(creature.target)
	var from_hero := at - spot
	var closest := _reach(creature)
	if from_hero.length() >= closest:
		return at
	var direction := from_hero.normalized() if from_hero.length() > 0.01 \
			else Vector2.from_angle(creature.serial % 628 / 100.0)
	# Ahead of a riding Hero it is shoved on the way they ride, more than out
	# from them, so the crowd is pushed along instead of flowing round the sides.
	var hero := creature.target
	var straight := float(rules().get("shove", {}).get("straight", 0.0))
	var ahead := from_hero.dot(hero.facing)
	if straight > 0.0 and ahead > 0.0 and hero.moving_for() > 0.0:
		var across := from_hero - hero.facing * ahead
		var pushed_on := across + hero.facing * sqrt(maxf(closest * closest - across.length_squared(), 0.0))
		direction = (direction * closest).lerp(pushed_on, straight).normalized()
	return spot + direction * closest


# Looking for neighbors is the costly part, so each creature does it every few
# frames and keeps the result in between.
func _update_crowding(creature: Creature) -> void:
	_frame += 1
	var tuning := rules()
	var every := int(tuning["separation_every_frames"])
	if (_frame + creature.serial) % every != 0:
		return
	var spacing: float = tuning["separation_spacing"]
	var landing_push: float = tuning["landing_push"]
	var queue_cone: float = tuning["queue_cone"]
	var queue_strength: float = tuning["queue_strength"]
	var ahead := creature.position.direction_to(creature.target.position)
	var my_distance := creature.position.distance_squared_to(creature.target.position)
	var landed_flyer := creature.flies
	var airborne := creature.airborne
	var here := creature.position
	var goal := creature.target.position
	_push = Vector2.ZERO
	_blocked = 0.0
	# The air and the ground are separate: each only crowds its own.
	for other in SpatialGrid.crowding(creature, spacing):
		var away := here - other.position
		var room := (creature.radius + other.radius) * spacing
		var distance := away.length()
		var overlap := room - distance
		if overlap <= 0.0:
			continue
		# Two on the same spot still need a direction to part in.
		var direction := away / distance if distance > 0.01 \
				else Vector2.from_angle(creature.serial % 628 / 100.0)
		# A flyer that has come down shoves the others aside and holds its ground.
		var weight := 1.0
		if other.flies and not landed_flyer:
			weight = landing_push
		elif landed_flyer and not other.flies:
			weight = 1.0 / landing_push
		_push += direction * overlap * weight
		# Someone nearer the Hero stands in the way.
		if not airborne and -direction.dot(ahead) > queue_cone and other.position.distance_squared_to(goal) < my_distance:
			_blocked = maxf(_blocked, clampf(overlap / room * queue_strength, 0.0, 1.0))
	_push = (_push * tuning["separation_strength"]).limit_length(tuning["separation_max_speed"])
