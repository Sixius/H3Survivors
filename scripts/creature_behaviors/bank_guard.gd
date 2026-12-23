class_name BankGuardBehavior
extends CreatureBehavior
## A creature bank's guard (map_objects/behaviors/creature_bank.gd): one stack,
## drawn as one large creature with its count, leashed to its bank.
##
## It waits at its post beside the bank, out of reach: while it sleeps there it
## is not in SpatialGrid, so spells, allies and the Ballista pass it by and it
## takes no room under the creature cap. It wakes when the Hero rides within wake
## of the bank, or hurts it on its way home from within the leash, and then
## fights as its flags make it (a flyer flies). Once the Hero is further than leash from the
## bank it goes back to its post, and there its top creature heals: the dead stay
## dead, as between HoMM3's battles. Its blows grow with the creatures left, by
## less and less, never past rules.bank.damage_max_mult times one creature's.
## A bank with a tight_leash (the Dragon Utopia) holds it to that shorter leash,
## but for tight_leash_hold seconds after each hurt the full leash counts, or
## its hurt_leash where it has one: a longer leash still, so guards being hurt
## keep after the Hero instead of turning home under fire.

## Where it waits, in front of the bank.
var post := Vector2.ZERO
## The bank's foot, which the leash is measured from.
var bank := Vector2.ZERO
## Going after the Hero.
var awake := false

## "bank" under rules in map_objects.json.
var _bank: Dictionary = {}
## How it fights once awake: the plain behavior for its flags, never climbing.
var _out: CreatureBehavior
## One creature's blow; the stack's grows from it.
var _damage := 0.0
var _min_damage := 0.0
var _last_hp := 0.0
var _healed := true
## GameClock's time when it was last hurt.
var _hurt_at := -INF


func _init(creature: Creature, at: Vector2, bank_at: Vector2, rules: Dictionary) -> void:
	post = at
	bank = bank_at
	_bank = rules
	may_climb = false
	_out = CreatureBehavior.for_flags(creature.flags)
	_out.may_climb = false
	_damage = creature.damage
	_min_damage = creature.min_damage
	_last_hp = creature.hp
	_set_damage(creature)


## What the stack's blows are multiplied by with count creatures left: each
## creature past the first adds per_guard at first, then less and less, so a big
## stack nears max_mult but never reaches it.
static func damage_mult(count: int, per_guard: float, max_mult: float) -> float:
	var room := max_mult - 1.0
	if room <= 0.0 or per_guard <= 0.0:
		return 1.0
	return 1.0 + room * (1.0 - exp(-per_guard * maxi(count - 1, 0) / room))


# Wakes, fights or goes home by where the Hero is and whether it was just hurt;
# asleep at its post it leaves SpatialGrid, awake it joins it again.
func update(creature: Creature, delta: float) -> void:
	var hero := creature.target
	var from_bank := hero.position.distance_to(bank) if hero.is_alive() else INF
	var hurt := creature.hp < _last_hp
	_last_hp = creature.hp
	if hurt:
		_hurt_at = GameClock.now()
		_set_damage(creature)
	if awake and from_bank > leash():
		awake = false
	elif not awake and (from_bank <= float(_bank["wake"]) or (hurt and from_bank <= leash())):
		awake = true
		_healed = false
	if awake:
		SpatialGrid.register(creature)
		_show_again(creature)
		_out.update(creature, delta)
	else:
		_out.drop_begun(creature)
		_go_home(creature, delta)
		if at_post(creature):
			SpatialGrid.unregister(creature)


## Out there or at home.
func drop_begun(creature: Creature) -> void:
	super(creature)
	_out.drop_begun(creature)


## Out there or at home.
func is_teleporting() -> bool:
	return super() or _out.is_teleporting()


## How far from the bank the Hero may be before it turns home, now.
func leash() -> float:
	var hurt_lately := GameClock.now() - _hurt_at <= float(_bank.get("tight_leash_hold", 0.0))
	if hurt_lately and _bank.has("hurt_leash"):
		return maxf(float(_bank["hurt_leash"]), float(_bank["leash"]))
	if _bank.has("tight_leash") and not hurt_lately:
		return minf(float(_bank["tight_leash"]), float(_bank["leash"]))
	return float(_bank["leash"])


## Whether it stands at its post.
func at_post(creature: Creature) -> bool:
	return creature.position.distance_to(post) <= creature.radius + float(_bank["home_slack"])


## Adds creatures to the stack, up to size in all; its blow grows with them now,
## not at the first hurt after.
func grow(creature: Creature, size: int) -> void:
	creature.grow_stack(size)
	_last_hp = creature.hp
	_set_damage(creature)


# Sets its blow for the creatures left in the stack.
func _set_damage(creature: Creature) -> void:
	var mult := damage_mult(creature.stack_count(), float(_bank["damage_per_guard"]), float(_bank["damage_max_mult"]))
	creature.damage = _damage * mult
	creature.min_damage = _min_damage * mult


# Back to its post, a flyer through the air, landing there; at its post the top
# creature heals once.
func _go_home(creature: Creature, delta: float) -> void:
	var flying := "flying" in creature.flags
	var velocity := Vector2.ZERO
	if at_post(creature):
		if flying and creature.airborne:
			creature.set_airborne(false)
		if not _healed:
			_healed = true
			creature.heal_top()
			_last_hp = creature.hp
			_set_damage(creature)
	else:
		if flying:
			creature.set_airborne(true)
		velocity = creature.position.direction_to(post) * _speed(creature) * _ground(creature)
	if flying:
		var height: float = rules()["fly_height"] if creature.airborne else 0.0
		creature.sprite.position.y = move_toward(creature.sprite.position.y, -height, rules()["fly_climb_speed"] * delta)
	# Nobody stands in its way home: no waiting behind those nearer the Hero.
	_detour = true
	_move(creature, velocity, delta, creature.position.distance_to(post))
