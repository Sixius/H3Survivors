class_name EnemyShots
extends Node
## The projectiles of shooting creatures. They fly straight at where the Hero was
## and can be dodged. Add it to the run, with the node the shots appear in.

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
## it was aimed; below 0 for the usual height all the way.
func fire(from: Vector2, target: Hero, damage: float, creature_id := "", level := 1,
		aim: Node2D = null, speed := 0.0, lifetime := 0.0, lift := -1.0, shooter: Creature = null) -> void:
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
		shot["at"] += shot["velocity"] * delta
		var at: Vector2 = shot["at"]
		var travelled := at.distance_to(shot["from"])
		node.position = at + ShotArt.zigzag(shot["creature"], travelled, shot["velocity"])
		var part: float = travelled / shot["reach"]
		node.lift(ShotArt.lift_along(shot["lift"], shot["end_lift"], part)
				+ ShotArt.arc(shot["creature"], part, shot["velocity"]))
		ShotArt.aim(node, shot["creature"], ShotArt.arc_heading(shot["creature"], part, shot["velocity"], shot["reach"]))
		var target: Hero = shot["target"]
		var hit: bool = at.distance_to(target.position) <= rules["hero_radius"]
		if hit:
			# The shooter may have fallen, or gone back to its pool, since it shot.
			var shooter: Variant = shot["shooter"]
			if not is_instance_valid(shooter) or not (shooter as Creature).is_alive():
				shooter = null
			target.take_damage(shot["damage"], false, true, shot["source"], shooter)
		var aim: Variant = shot["aim"]
		var spent: bool = aim != null and (not is_instance_valid(aim)
				or at.distance_to((aim as Node2D).position) <= rules["hero_radius"])
		if hit or spent:
			ShotArt.land(target.spellbook, shot["creature"], at)
		if hit or spent or GameClock.now() >= shot["until"]:
			_pool.release(node)
			_shots.remove_at(i)


# The pool's waiting shots are not in the tree, so they are freed here.
func _exit_tree() -> void:
	_pool.clear()
