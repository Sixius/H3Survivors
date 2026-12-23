class_name AllyMovement
extends RefCounted
## Where one of the Hero's stacks (Ally) goes and how it gets there: each role
## decides where it wants to be (hunt, guard, support) and walk takes it there,
## on its leash, round castle walls, apart from the other stacks and off the
## Hero. Each Ally has one, as Ally.movement. Whom it goes for is
## AllyTargeting's; the numbers are balance.json's allies.

## Pixels walked since the last melee strike, for jousting.
var travelled := 0.0
## Held on the ground, with a flyer it has brought down, until this time.
var grounded_until := 0.0
## When a flying ally last took off or landed, on GameClock.
var airborne_changed := -INF
## When it last moved faster than still_speed, on GameClock, and which way.
var moved_at := -INF
var last_motion := Vector2.RIGHT
## Until when it flies back toward the Hero after a blow (a Harpy), on GameClock.
var return_until := 0.0
## For art that vanishes and appears instead of walking (Devils); null otherwise.
var blink: Blink

## Whether a flyer stands at its enemy, striking from there (_stands).
var _standing := false
## Since when a castle wall has cut it off from the Hero; negative when not.
var _cut_off_since := -1.0
## When an attacker next looks for a nearer enemy (retarget_seconds).
var _retarget_at := 0.0
var _ally: Ally
var _hero: Hero
var _manager: AllyManager


func _init(ally: Ally) -> void:
	_ally = ally


## Ally.setup calls it: whom it walks beside, and a stack that has yet to move.
func begin(hero: Hero, manager: AllyManager) -> void:
	_hero = hero
	_manager = manager
	travelled = 0.0
	grounded_until = 0.0
	airborne_changed = -INF
	moved_at = -INF
	last_motion = Vector2.RIGHT
	return_until = 0.0
	_standing = false


## One frame's move: each role decides where it wants to be; walk takes it there.
func move(delta: float) -> void:
	# Shooters stand still until a shot begun or still to follow has left: a
	# Marksman doesn't walk on between its two shots. Once
	# it has left they move on, sliding while the shooting plays out.
	if _ally.role == "support" and _ally.holds_for_shots():
		_ally.sprite.update_motion(Vector2.ZERO)
		return
	match _ally.role:
		"attacker":
			hunt(delta)
		"defender":
			guard(delta)
		_:
			support(delta)


## How much further than the rules say an attacker ranges from the Hero: 1 for
## an army of one, more with each other stack fighting beside the Hero
## (attacker_roam), who then has others to guard them. 1 for the other roles.
func roam() -> float:
	var rules: Dictionary = AllyManager.rules().get("attacker_roam", {})
	if _ally.role != "attacker" or rules.is_empty():
		return 1.0
	return minf(1.0 + float(rules["per_ally"]) * maxi(_manager.fighters().size() - 1, 0), float(rules["max"]))


## Whether a defender has been left behind by a riding Hero: further than
## defender_trail_distance from them while they ride. It then stops fighting and
## hurries back to its guard.
func trailing() -> bool:
	return _ally.role == "defender" and _hero.moving_for() > 0.0 \
			and _ally.position.distance_to(_hero.position) > float(AllyManager.rules().get("defender_trail_distance", INF))


## An attacker's move: it goes out after enemies, preferring one no other
## attacker has picked. Every retarget_seconds it looks again, and goes for one
## at least retarget_margin nearer to it (allies kept after
## far enemies), an enemy closing on the Hero counting hero_threat nearer and a
## strong one strong_pull.
func hunt(delta: float) -> void:
	var rules := AllyManager.rules()
	# A Harpy flies back toward the Hero after its blow.
	if GameClock.now() < return_until:
		_ally.target = null
		walk(formation_spot(), delta, null, true)
		return
	var reach: float = rules["hunt_radius"] * roam()
	if not AllyTargeting.worth_chasing(_ally, _ally.target, reach * rules["chase_slack"]):
		_ally.target = AllyTargeting.pick_prey(_ally, reach)
		_retarget_at = GameClock.now() + float(rules.get("retarget_seconds", INF))
	elif GameClock.now() >= _retarget_at:
		_retarget_at = GameClock.now() + float(rules.get("retarget_seconds", INF))
		var other := AllyTargeting.pick_prey(_ally, reach)
		var margin := float(rules.get("retarget_margin", 0.0))
		var target := _ally.target
		if other != null and other != target:
			var at := _ally.position
			var top := maxf(other.max_hp, target.max_hp)
			var nearer := at.distance_to(other.position) - AllyTargeting.hero_threat(_ally, other) \
					- AllyTargeting.strong_pull(_ally, other, top) - _pull(other)
			if nearer + margin < at.distance_to(target.position) - AllyTargeting.hero_threat(_ally, target) \
					- AllyTargeting.strong_pull(_ally, target, top) - _pull(target):
				_ally.target = other
	var prey := _ally.target
	if prey == null:
		walk(formation_spot(), delta, null)
		return
	if charge_short():
		walk(_run_up_spot(), delta, null, true)
		return
	if _stands(prey):
		walk(_ally.position, delta, prey)
		return
	var goal := prey.position + prey.position.direction_to(_ally.position) * (_ally.radius + prey.radius)
	walk(goal, delta, prey)


# How much nearer an enemy counts to a flyer for being at hand, or strong.
func _pull(enemy: Creature) -> float:
	return maxf(AllyTargeting.at_hand_pull(_ally, enemy), AllyTargeting.guarded_pull(_ally, enemy))


# Whether a flyer strikes enemy from where it stands: from touching it until it
# is out of reach, so it doesn't follow a slow one's every step.
func _stands(enemy: Creature) -> bool:
	var rules := AllyManager.rules()
	var most: float = rules["melee_reach"] if _standing else rules["arrive_distance"]
	_standing = _ally.is_flying() and AllyTargeting.gap(_ally, enemy) <= most
	return _standing


## Whether a jousting stack that takes a run-up (jousting.ram.run_up) has ridden too
## little since its last blow for a ram: it then rides for its charge before
## it strikes again.
func charge_short() -> bool:
	var ram := AllyAbilities.ram(_ally.creature_id)
	if not ram.get("run_up", false):
		return false
	return AllyAbilities.jousting_hexes(travelled, float(_ally.raw["speed"])) < float(ram["min_hexes"])


## A defender's move: it stands in the way of the enemy that would reach the
## Hero soonest (AllyTargeting.pick_threat), at guard_spot, so that one walks
## into its Defend before it gets to the Hero. With none near it keeps its
## place ahead of the Hero.
func guard(delta: float) -> void:
	_ally.target = AllyTargeting.pick_threat(_ally)
	if _ally.target == null:
		walk(formation_spot(), delta, null, trailing())
		return
	if _hero.moving_for() <= 0.0 and _stands(_ally.target):
		walk(_ally.position, delta, _ally.target)
		return
	# Left behind, it gets back to its guard first and strikes after.
	walk(guard_spot(_ally.target), delta, null if trailing() else _ally.target, trailing())


## Where a defender stands against enemy: on its way to the Hero, guard_distance
## out from them, or touching it from the Hero's side once it is nearer.
func guard_spot(enemy: Creature) -> Vector2:
	var rules := AllyManager.rules()
	var apart := enemy.position - _hero.position
	if apart.is_zero_approx():
		return formation_spot()
	var out := minf(float(rules["guard_distance"]), apart.length() - _ally.radius - enemy.radius)
	return _hero.position + apart.normalized() * maxf(out, _ally.radius + float(rules["hero_clearance"]))


## A shooter's move: it stays by the Hero, behind them as seen from the nearest
## enemy.
func support(delta: float) -> void:
	var rules := AllyManager.rules()
	var reach := _ally.shoot_range()
	var at := _ally.position
	if not (AllyTargeting.worth_chasing(_ally, _ally.target, INF) and at.distance_to(_ally.target.position) <= reach
			and _ally.target not in AllyTargeting.taken(_ally)):
		_ally.target = AllyTargeting.pick(_ally, SpatialGrid.in_radius(at, reach), at, reach)
	var target := _ally.target
	var goal := formation_spot()
	if target != null:
		goal = _hero.position + target.position.direction_to(_hero.position).rotated(
				rules["support_spread"] * (_ally.slot % 3 - 1)) * rules["follow_distance"]
	# Fallen behind, it hurries to catch up.
	walk(goal, delta, target, at.distance_to(_hero.position) > float(rules.get("support_trail_distance", INF)))


## The ally's own place around the Hero when there is nothing to do: attackers
## stand guard in a ring further out than the defenders and shooters, and
## defenders in a row ahead of the Hero, the way they ride.
func formation_spot() -> Vector2:
	var rules := AllyManager.rules()
	if _ally.role == "defender":
		var ahead := _hero.facing if _hero.facing.length() > 0.1 else Vector2.RIGHT
		return _hero.position + ahead.rotated(_defender_spread()) * float(rules["follow_distance"])
	var angle := TAU * _ally.slot / maxi(_manager.fighters().size(), 1) + PI / 2.0
	var distance: float = rules["attacker_follow_distance"] if _ally.role == "attacker" else rules["follow_distance"]
	return _hero.position + Vector2.from_angle(angle) * distance


## Takes off or lands, noting when, so it doesn't bob up and down.
func set_airborne(up: bool) -> void:
	if _ally.airborne != up:
		_ally.airborne = up
		airborne_changed = GameClock.now()


## Lands and stays down for seconds, with a flyer it has brought down.
func ground(seconds: float) -> void:
	set_airborne(false)
	grounded_until = GameClock.now() + seconds


## Steps toward goal, keeping apart from other allies and off the Hero.
## look_at_creature: the enemy it faces once it stands, or null.
## catch_up: never slower than a hurry, to get back to a Hero riding away.
func walk(goal: Vector2, delta: float, look_at_creature: Creature, catch_up := false) -> void:
	var rules := AllyManager.rules()
	var role := _ally.role
	var at := _ally.position
	var pace := _pace(look_at_creature == null and not catch_up)
	var hero_speed := _hero.stats.get_stat("move_speed")
	var from_hero := at.distance_to(_hero.position)
	# An attacker's leash is longer the more creatures fight beside the Hero;
	# defenders and shooters keep guard_leash, close by.
	var close: Dictionary = rules.get("guard_leash", {}) if role != "attacker" else {}
	var leash: float = float(close.get("leash", rules["leash"])) * roam()
	# Never left behind: it hurries when far off, and rejoins when very far.
	if from_hero > leash * rules["rejoin_leashes"]:
		_ally.position = _rejoin_spot()
		return
	var hurry := maxf(pace, hero_speed * rules["hurry"])
	if catch_up:
		pace = hurry
	if from_hero > leash:
		pace = hurry
		goal = _hero.position
	else:
		# The leash tightens the further out it is: its goal bends toward the
		# Hero and it hurries, more and more, from leash_pull_from to leash.
		var from: float = float(close.get("pull_from", rules["leash_pull_from"])) * roam()
		var pull := clampf((from_hero - from) / maxf(leash - from, 1.0), 0.0, 1.0)
		if pull > 0.0:
			goal = goal.lerp(_hero.position, pull * pull)
			pace = lerpf(pace, hurry, pull)
	var ground_now := _hero.map.siege_ground if _hero.map != null else null
	# While flyers stay outside the castle, its walls stop them in the air too.
	var kept_out: bool = ground_now != null and _ally.is_flying() and not ground_now.far_from(at) \
			and _manager.flyers_wait.call()
	if kept_out:
		goal = ground_now.outside_point(goal)
	if ground_now != null and (kept_out or not _ally.airborne):
		if not ground_now.can_reach(at, _hero.position):
			# Allies can't climb: cut off, it rejoins beside the Hero after a while.
			if _cut_off_since < 0.0:
				_cut_off_since = GameClock.now()
			elif GameClock.now() >= _cut_off_since + float(ground_now.rules["ally_rejoin_seconds"]):
				_cut_off_since = -1.0
				_ally.position = _rejoin_spot()
				return
		else:
			_cut_off_since = -1.0
			# Round the walls towards the Hero while they are in the way.
			var straight := at.direction_to(goal)
			var way := ground_now.steer(at, _hero.position, straight)
			if way != straight:
				goal = at + way * at.distance_to(goal)
		if not _ally.airborne and ground_now.is_moat(at):
			pace *= float(ground_now.rules["moat_speed"])
	# Ultimate Pathfinding: the Hero's creatures ride the roads' bonus too.
	var roads := _hero.stats.get_stat("road_bonus_mult")
	if roads > 1.0 and _hero.map != null:
		pace *= _hero.map.road_factor(at, roads)
	var velocity := Vector2.ZERO
	if at.distance_to(goal) > rules["arrive_distance"]:
		velocity = at.direction_to(goal) * minf(pace, at.distance_to(goal) / maxf(delta, 0.001))
	# Not shoved along while fading in or out, or it would be seen to slide.
	var still := false
	if blink != null:
		velocity = blink.velocity(_ally.sprite, velocity, at.distance_to(goal), delta)
		still = blink.busy() and velocity.is_zero_approx()
	# Not sliding along mid-blow; a shooter whose shots have left may.
	if _ally.sprite.holds_still() and not (role == "support" and not _ally.holds_for_shots()):
		velocity = Vector2.ZERO
		still = true
	var next := _kept_apart(at + velocity * delta, still, delta)
	if _ally.is_flying():
		_take_off_or_land(next.distance_to(goal), look_at_creature)
	if ground_now != null and (kept_out or not _ally.airborne):
		next = ground_now.slide(at, next)
	var moved := (next - at) / maxf(delta, 0.001)
	travelled += at.distance_to(next)
	_ally.position = next
	_show_motion(moved, look_at_creature)


# The pace it walks at before its leash and the ground have their say.
# guarding: it stands guard by the Hero, with no enemy to go for and no
# catching up to do.
func _pace(guarding: bool) -> float:
	var rules := AllyManager.rules()
	var pace := _ally.speed * (1.0 + _ally.buff("speed")) * _hero.stats.get_stat("ally_speed_mult")
	var hero_speed := _hero.stats.get_stat("move_speed")
	# A defender's place is by the Hero: it is never slower than a hurry, or a
	# slow creature would fall behind a riding Hero and guard no one.
	if _ally.role == "defender":
		pace = maxf(pace, hero_speed * float(rules["hurry"]))
	# Standing guard by the Hero (no enemy to go for), a faster creature keeps the
	# Hero's pace, so it doesn't dash ahead, stop and dash again.
	# A defender may go a little faster, to get back in front of a moving Hero.
	if guarding:
		pace = minf(pace, hero_speed * (float(rules["hurry"]) if _ally.role == "defender" else 1.0))
	return pace


# Where a step to next ends once the other stacks and the Hero have had their
# room. still: it isn't moving by itself (fading, mid-blow), and isn't pushed.
func _kept_apart(next: Vector2, still: bool, delta: float) -> Vector2:
	var rules := AllyManager.rules()
	var radius := _ally.radius
	# spacing_push is the share made up at 60 frames a second, the same each second
	# at any frame rate.
	var push := 1.0 - pow(1.0 - float(rules["spacing_push"]), delta * 60.0)
	for other in (_manager.fighters() if not still else []):
		var room: float = (radius + other.radius) * rules["spacing"]
		if other != _ally and next.distance_to(other.position) < room:
			next += other.position.direction_to(next) * (room - next.distance_to(other.position)) * push
	var clear: float = radius + rules["hero_clearance"]
	if next.distance_to(_hero.position) < clear and not still:
		# It gives way slowly, so the Hero rides through rather than shoving it along.
		next = next.move_toward(_hero.position + _hero.position.direction_to(next) * clear,
				rules["hero_push_speed"] * delta)
	return next


# A flyer's choice, left pixels from its goal: up once the Hero has ridden a
# while, or for a long journey; down on arrival once the Hero has stood still a
# while. Each lasts a least time, so short stops, dodges and blows nearby don't
# keep it bobbing. Beside its enemy it comes down and stays down while the enemy
# is near, though the Hero rides on.
func _take_off_or_land(left: float, enemy: Creature) -> void:
	var rules := AllyManager.rules()
	var airborne := _ally.airborne
	var resting: bool = _hero.still_for() >= float(rules["land_after_still"])
	var held: float = rules["min_air_seconds"] if airborne else rules["min_ground_seconds"]
	var near := AllyTargeting.gap(_ally, enemy)
	if near <= float(rules["slide_distance"]) and _clear_of_castle():
		if airborne and near <= float(rules["melee_reach"]) and GameClock.now() >= airborne_changed + held:
			set_airborne(false)
		return
	# With the Hero standing, any enemy in reach will do: it strikes from the ground.
	if airborne and _hero.moving_for() <= 0.0 and GameClock.now() >= airborne_changed + held \
			and _clear_of_castle() and _any_in_reach():
		set_airborne(false)
		return
	if GameClock.now() >= airborne_changed + held:
		if not airborne and GameClock.now() >= grounded_until \
				and (_hero.moving_for() >= float(rules["takeoff_after_moving"]) or left > rules["takeoff_distance"]):
			set_airborne(true)
		elif airborne and resting and left <= rules["land_distance"]:
			set_airborne(false)


# Whether the stack's blow reaches any enemy from where it is.
func _any_in_reach() -> bool:
	return SpatialGrid.overlap_circle(_ally.position, _ally.radius + float(AllyManager.rules()["melee_reach"])) \
			.any(func(enemy: Creature) -> bool: return enemy.is_alive())


# Off the castle's ground: on it a flyer that came down could be shut in.
func _clear_of_castle() -> bool:
	var ground_now := _hero.map.siege_ground if _hero.map != null else null
	return ground_now == null or not ground_now.covers(_ally.position)


# Whether a flyer on the ground slides after its enemy instead of flying: the
# enemy is no further than slide_distance and it wasn't flying already. After a
# blow it so keeps up with a slow enemy, or goes for one right beside it.
func _slides(enemy: Creature) -> bool:
	return _ally.is_flying() and not _ally.airborne and blink == null \
			and _ally.sprite.current_group() not in ["move", "move_start"] \
			and AllyTargeting.gap(_ally, enemy) <= float(AllyManager.rules()["slide_distance"])


# Shows the step just taken, at moved pixels a second: walking, standing, or
# facing look_at_creature.
func _show_motion(moved: Vector2, look_at_creature: Creature) -> void:
	var rules := AllyManager.rules()
	var sprite := _ally.sprite
	var walking: bool = moved.length() > rules["still_speed"]
	if walking and _slides(look_at_creature):
		sprite.update_motion(Vector2.ZERO)
		sprite.face(look_at_creature.position.x - _ally.position.x)
		return
	if walking:
		moved_at = GameClock.now()
		last_motion = moved
	# Trailing a riding Hero it stops and starts from frame to frame; it keeps its
	# walk a moment after stopping, and a flyer in the air always flies, so it
	# isn't seen landing and taking off many times a second.
	var keeps_going := _ally.airborne or GameClock.now() < moved_at + float(rules["motion_hold_seconds"])
	if walking:
		sprite.update_motion(moved)
	elif keeps_going and not sprite.holds_still():
		sprite.update_motion(last_motion)
	else:
		sprite.update_motion(Vector2.ZERO)
	# Walking, it faces the way it goes, so it never walks backwards.
	if look_at_creature != null and not walking:
		sprite.face(look_at_creature.position.x - _ally.position.x)


# Where a stack taking its run-up rides to gather its charge: back to the attackers'
# ring round the Hero when that is far enough, else along the ring, so its next
# charge goes out from the Hero through those closing on them.
func _run_up_spot() -> Vector2:
	var ram := AllyAbilities.ram(_ally.creature_id)
	var need := float(ram["min_hexes"]) * float(AllyAbilities.entry("jousting")["hex_pixels"]) - travelled
	var ring := float(AllyManager.rules()["attacker_follow_distance"])
	var out := _ally.position - _hero.position
	var way := out.normalized() if not out.is_zero_approx() else Vector2.RIGHT
	# With room to spare, or it would stop short of its charge on arriving.
	if out.length() - ring >= need + 2.0 * float(AllyManager.rules()["arrive_distance"]):
		return _hero.position + way * ring
	var side := 1.0 if _ally.slot % 2 == 0 else -1.0
	return _hero.position + way.rotated(side * (need + ring * 0.5) / ring) * ring


# Its place around the Hero, or beside the Hero when a castle wall is in the way.
func _rejoin_spot() -> Vector2:
	var spot := formation_spot()
	var ground_now := _hero.map.siege_ground if _hero.map != null else null
	if ground_now == null:
		return spot
	spot = ground_now.nearest_open(spot)
	return spot if ground_now.can_reach(spot, _hero.position) else _hero.position


# The angle off the middle a defender takes among the defenders at their
# places ahead of the Hero, so they stand side by side rather than on each other.
func _defender_spread() -> float:
	var defenders := _manager.all().filter(func(a: Ally) -> bool: return a.role == "defender")
	return (defenders.find(_ally) - (defenders.size() - 1) / 2.0) * float(AllyManager.rules()["defender_spread"])
