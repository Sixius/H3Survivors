extends CreatureBehavior
## Flies over creatures on the ground and comes down to attack, where there is
## room for it. On the ground it takes up space like anyone else and shoves the
## others out of its way. It takes off again when the Hero gets away. In the air
## flyers keep apart from each other.

## Set while it circles, waiting for a place to land.
var _waiting := false


# Lands near the Hero where there is room (else circles), takes off when the
# Hero gets away, rises or sinks to its height, then moves as any creature.
func update(creature: Creature, delta: float) -> void:
	# Nothing below moves the Hero or changes this creature's body, so the spot
	# holds for the chase too.
	var spot := creature.contact_spot(creature.target)
	var distance := creature.position.distance_to(spot)
	var tuning := rules()
	var near: float = _reach(creature) + tuning["landing_distance"]
	if GameClock.now() < creature.grounded_until:
		_waiting = false
	elif creature.airborne:
		_waiting = false
		if distance <= near:
			if _has_room(creature):
				creature.set_airborne(false)
			else:
				_waiting = true
	elif distance > _reach(creature) + tuning["takeoff_distance"]:
		creature.set_airborne(true)

	var height: float = tuning["fly_height"] if creature.airborne else 0.0
	# Only while it climbs or comes down: moving the sprite costs, and most fly level.
	if creature.sprite.position.y != -height:
		creature.sprite.position.y = move_toward(creature.sprite.position.y, -height, tuning["fly_climb_speed"] * delta)
	_chase(creature, delta, spot)


# Hovers instead of flying on over the ones already attacking.
func _speed(creature: Creature) -> float:
	return 0.0 if _waiting else super(creature)


# Fleeing and berserk it waits for no room to land.
func flee(creature: Creature, delta: float) -> void:
	_waiting = false
	super(creature, delta)


# As when fleeing: it goes for its victim at once.
func rampage(creature: Creature, delta: float) -> void:
	_waiting = false
	super(creature, delta)


# It can't bite until it is down.
func _attack_by_contact(creature: Creature) -> void:
	if not creature.airborne:
		super(creature)


# Another landed flyer can't be shoved aside, so its place is taken. Nor can it
# land on the castle's walls.
func _has_room(creature: Creature) -> bool:
	var map := creature.target.map
	if map != null and map.siege_ground != null and map.siege_ground.is_blocked(creature.position):
		return false
	var reach := (creature.radius + SpatialGrid.max_radius()) * float(rules()["separation_spacing"])
	for other in SpatialGrid.in_radius(creature.position, reach):
		if other != creature and not other.airborne and "flying" in other.flags \
				and creature.position.distance_to(other.position) < creature.radius + other.radius:
			return false
	return true
