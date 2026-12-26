class_name EnemyShots
extends Node
## The projectiles of shooting creatures. They fly straight at where the Hero was
## and can be dodged. Add it to the run, with the node the shots appear in.
## A shot that bursts (a Magog's Fireball, a Lich's cloud: Creature.ability_burst)
## ends where it was aimed and hits the Hero that near it, for burst_share of
## its damage; one that reaches the Hero itself deals the whole.

const EFFECT := preload("res://scenes/spell_effect.tscn")
const ART := "ui/enemy_shot"

var _world: Node
var _pool := NodePool.new(EFFECT)
var _shots: Array[Dictionary] = []


## The node the shots are drawn in (the run's units, so they sort with them).
func setup(world: Node) -> void:
	_world = world


## aim: something else to shoot at, such as an ally (the castle's towers). The
## shot ends there, doing no harm, but still hurts the Hero on the way. speed and
## lifetime above 0 replace the creature level's. lift: how high over from it
## sets off (see ShotArt.launch), sinking to the usual height as it nears where
## it was aimed; below 0 for the usual height all the way. attack: what the
## Hero's Defense is set against (Hero.NO_ATTACK for none, as the castle's
## towers); NAN for the shooter's own Attack.
func fire(from: Vector2, target: Hero, damage: float, creature_id := "", level := 1,
		aim: Node2D = null, speed := 0.0, lifetime := 0.0, lift := -1.0, shooter: Creature = null,
		attack := NAN) -> void:
	var rules := CreatureBehavior.rules()
	var node: SpellEffect = _pool.take(_world)
	node.position = from
	var aimed_at := aim.position if aim != null else target.position
	var direction := from.direction_to(aimed_at)
	var height: float = rules["shot_height"]
	ShotArt.show(node, creature_id, direction, ART, lift if lift >= 0.0 else height)
	if speed <= 0.0:
		speed = CreatureBehavior.by_level("shot_speed", level)
	_shots.append({"node": node, "velocity": direction * speed, "target": target, "aim": aim,
			"from": from, "at": from, "reach": maxf(from.distance_to(aimed_at), 1.0),
			"lift": lift if lift >= 0.0 else height,
			"end_lift": ShotArt.middle_height(aim if aim != null else target, height),
			"damage": damage, "creature": creature_id, "shooter": shooter,
			"serial": shooter.serial if shooter != null else -1,
			# The Hero's Defense answers it even if the shooter falls before it lands.
			"attack": (shooter.attack if shooter != null else Hero.NO_ATTACK) if is_nan(attack) else attack,
			"burst": shooter.ability_burst if shooter != null else 0.0,
			"burst_share": shooter.ability_burst_share if shooter != null else 1.0,
			"source": "shot/" + (shooter.log_name() if shooter != null else creature_id),
			"until": GameClock.now() + (lifetime if lifetime > 0.0 else float(rules["shot_lifetime"]))})


## How many shots are flying.
func in_flight() -> int:
	return _shots.size()


## Each shot in flight as two entries, where it is and its velocity: what a
## player sees coming (the autoplay bot dodges by it).
func flying() -> PackedVector2Array:
	var result := PackedVector2Array()
	for shot in _shots:
		result.append(shot["at"])
		result.append(shot["velocity"])
	return result


# Moves every shot; one that reaches the Hero hurts them, one aimed at
# something else ends there, and one that flies too long just goes.
func _process(delta: float) -> void:
	var rules := CreatureBehavior.rules()
	# Held in the air by Tactics, and no older for it.
	if Tactics.frozen():
		for shot in _shots:
			shot["until"] += delta
		return
	for i in range(_shots.size() - 1, -1, -1):
		var shot := _shots[i]
		var node: SpellEffect = shot["node"]
		# "at" is on the straight path; a zigzagging shot is only drawn to its side.
		var was: Vector2 = shot["at"]
		shot["at"] += shot["velocity"] * delta
		var at: Vector2 = shot["at"]
		var travelled := at.distance_to(shot["from"])
		node.position = at + ShotArt.zigzag(shot["creature"], travelled, shot["velocity"])
		var part: float = travelled / shot["reach"]
		node.lift(ShotArt.lift_along(shot["lift"], shot["end_lift"], part)
				+ ShotArt.arc(shot["creature"], part, shot["velocity"]))
		ShotArt.aim(node, shot["creature"], ShotArt.arc_heading(shot["creature"], part, shot["velocity"], shot["reach"]))
		var target: Hero = shot["target"]
		# Anywhere on this step, so a long frame carries none through its target.
		var hit := _passes(was, at, target.position, rules["hero_radius"])
		# A shot that bursts does so where it was aimed.
		var burst: bool = shot["burst"] > 0.0 and travelled >= shot["reach"]
		var damage: float = shot["damage"]
		if burst and not hit:
			hit = at.distance_to(target.position) <= shot["burst"]
			damage *= shot["burst_share"]
		if hit:
			# The shooter may have fallen since it shot, or be another creature by
			# now, taken again from the pool.
			var shooter: Variant = shot["shooter"]
			if not is_instance_valid(shooter) or not (shooter as Creature).is_alive() \
					or (shooter as Creature).serial != shot["serial"]:
				shooter = null
			var taken := target.take_damage(damage, false, true, shot["source"], shooter, false, shot["attack"])
			if shooter != null:
				EnemyAbilities.on_hit(shooter as Creature, target, taken, false, at)
		var aim: Variant = shot["aim"]
		var spent: bool = aim != null and (not is_instance_valid(aim)
				or _passes(was, at, (aim as Node2D).position, rules["hero_radius"]))
		if hit or spent or burst:
			ShotArt.land(target.spellbook, shot["creature"], at)
		if hit or spent or burst or GameClock.now() >= shot["until"]:
			_pool.release(node)
			_shots.remove_at(i)


# Whether the way from one point to another comes within radius of a spot.
static func _passes(from: Vector2, to: Vector2, spot: Vector2, radius: float) -> bool:
	return Geometry2D.get_closest_point_to_segment(spot, from, to).distance_to(spot) <= radius


# The pool's waiting shots are not in the tree, so they are freed here.
func _exit_tree() -> void:
	_pool.clear()
