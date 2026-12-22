class_name GarrisonBehavior
extends CreatureBehavior
## One of the enemy castle's defenders (SiegeGarrison): stage 4 of
## docs/SIEGE-PLAN.md.
##
## Each has a post inside the walls. Shooters stand at theirs and fire over the
## walls at the Hero in reach. Flyers sally out over the walls while the Hero is
## within the leash. Walkers wait at their posts and come out once a gate or a
## breach gives them a way to the Hero within the leash. Leash broken or way
## gone, they go back to their posts: walkers through an opening, flyers over
## the walls. The garrison never climbs the walls. A shooter that comes no nearer
## its post (the keep stands in its way) makes its post where it is.

const SHOOTER := "shooter"
const FLYER := "flyer"
const WALKER := "walker"
## A shooter inside the walls that has come less than this many pixels nearer
## its post in this many seconds stays where it is.
const STUCK_NEARER := 4.0
const STUCK_SECONDS := 1.0

## SHOOTER, FLYER or WALKER.
var role := WALKER
## Where it waits, on the map.
var post := Vector2.ZERO
var garrison: SiegeGarrison
## How it fights once out: the plain behavior for its flags, never climbing.
var _out: CreatureBehavior
## A shooter's shot begun but not yet let go, as {"target", "damage"}; empty
## when none. It leaves at the shooting's climax frame (UnitSprite.climax_reached).
var _pending: Dictionary = {}
## A shooter on its way: how near its post it had come when last found getting
## nearer, and the seconds since.
var _nearest := INF
var _stalled := 0.0


## The role for a creature's flags.
static func role_for(flags: Array) -> String:
	if "ranged" in flags:
		return SHOOTER
	if "flying" in flags:
		return FLYER
	return WALKER


func _init(owner: SiegeGarrison, flags: Array, at: Vector2) -> void:
	garrison = owner
	role = role_for(flags)
	post = at
	may_climb = false
	_out = CreatureBehavior.for_flags(flags)
	_out.may_climb = false


# Shooters hold their post and shoot; the others fight while the garrison is
# engaged, and go home when it isn't.
func update(creature: Creature, delta: float) -> void:
	if role == SHOOTER:
		_hold_and_shoot(creature, delta)
	elif garrison.engaged(creature, role):
		_out.update(creature, delta)
	else:
		_go_home(creature, delta)


## Whether it stands at its post.
func at_post(creature: Creature) -> bool:
	return creature.position.distance_to(post) <= creature.radius + float(garrison.rules["home_slack"])


# At its post it fires at the Hero in reach, over the walls; anywhere else it
# walks back first.
func _hold_and_shoot(creature: Creature, delta: float) -> void:
	if not _pending.is_empty() and creature.sprite.climax_reached():
		_release(creature)
	if creature.sprite.current_group() != "shoot" and not at_post(creature):
		_go_home(creature, delta)
		_settle_when_stuck(creature, delta)
		return
	_nearest = INF
	_stalled = 0.0
	_move(creature, Vector2.ZERO, delta)
	if creature.sprite.current_group() != "shoot" and bump(creature):
		return
	if creature.sprite.current_group() == "shoot" or creature.shots == null or creature.shot_mult() <= 0.0:
		return
	var reach := by_level("shoot_distance", creature.level) + float(garrison.rules["shooter_reach"])
	if creature.position.distance_to(creature.target.position) > reach or holds_first_shot(creature) \
			or GameClock.now() < _next_attack:
		return
	_next_attack = GameClock.now() + shoot_wait(creature) * creature.blow_gap_mult()
	# Bad morale may let the shot go by; good morale wins a quick extra one.
	var morale := creature.morale_roll()
	if morale < 0:
		return
	if morale > 0:
		_next_attack = GameClock.now() + extra_blow_gap()
	creature.sprite.face(creature.target.position.x - creature.position.x)
	creature.sprite.shoot_at(creature.target.position - creature.position)
	AudioDB.play_sfx("sfx/creature/%s/shoot" % creature.creature_id)
	_pending = {"target": creature.target, "damage": creature.blow() * creature.shot_mult()}
	if creature.sprite.climax_reached():
		_release(creature)


# A shooter walks straight to its post, so the keep may hold it for good, and it
# would never shoot: inside the walls it then makes its post where it stands.
func _settle_when_stuck(creature: Creature, delta: float) -> void:
	var ground := creature.target.map.siege_ground if creature.target.map != null else null
	var left := creature.position.distance_to(post)
	if left <= _nearest - STUCK_NEARER or ground == null or not ground.is_inside(creature.position):
		_nearest = left
		_stalled = 0.0
		return
	_stalled += delta
	if _stalled >= STUCK_SECONDS:
		post = creature.position


# Lets the shot begun go, from where the art lets it go. Its target is the Hero,
# who outlasts the run.
func _release(creature: Creature) -> void:
	var target: Variant = _pending["target"]
	var damage: float = _pending["damage"]
	_pending = {}
	if not (is_instance_valid(target) and (target as Node2D).is_inside_tree()) or creature.shots == null:
		return
	var launch := ShotArt.launch(creature.sprite, creature.position, (target as Node2D).position,
			rules()["shot_height"])
	creature.shots.fire(launch["from"], target as Hero, damage, creature.creature_id, creature.level, null,
			0.0, 0.0, launch["lift"], null, creature.attack)


# Back to its post: a flyer over the walls, landing there; one on foot straight
# across the courtyard, or through an opening from outside.
func _go_home(creature: Creature, delta: float) -> void:
	var flying := "flying" in creature.flags
	var velocity := Vector2.ZERO
	if at_post(creature):
		if flying and creature.airborne and _may_land(creature):
			creature.set_airborne(false)
	else:
		var way := creature.position.direction_to(post)
		var ground := creature.target.map.siege_ground if creature.target.map != null else null
		if flying:
			creature.set_airborne(true)
		elif ground != null and not ground.is_inside(creature.position):
			way = ground.steer(creature.position, garrison.door, way, true)
		velocity = way * _speed(creature) * _ground(creature)
	if flying:
		var height: float = rules()["fly_height"] if creature.airborne else 0.0
		creature.sprite.position.y = move_toward(creature.sprite.position.y, -height, rules()["fly_climb_speed"] * delta)
	# Nobody stands in its way home: no waiting behind those nearer the Hero.
	_detour = true
	_move(creature, velocity, delta)


# Whether a flyer may come down where it is (not on a wall).
func _may_land(creature: Creature) -> bool:
	var ground := creature.target.map.siege_ground if creature.target.map != null else null
	return ground == null or not ground.is_blocked(creature.position)
