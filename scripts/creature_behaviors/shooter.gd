extends CreatureBehavior
## Comes up to shooting distance, farther for higher levels, stops and fires at
## the Hero. It stands still until the shot's animation is over. As the garrison
## and the Hero's shooters do, it aims its art up, straight or down and lets the
## shot go at the animation's climax frame.

## The shot begun and not let go yet: {target, damage}; empty for none.
var _pending: Dictionary = {}


# Walks to shooting distance, then shoots when its next shot is due. A shooter
# that has forgotten its shots fights hand to hand instead.
func update(creature: Creature, delta: float) -> void:
	if not _pending.is_empty() and creature.sprite.climax_reached():
		_release(creature)
	# Made to forget its shots (Forgetfulness), it comes to fight hand to hand.
	if creature.shot_mult() <= 0.0 and creature.sprite.current_group() != "shoot":
		super.update(creature, delta)
		return
	var to_hero := creature.target.position - creature.position
	var velocity := Vector2.ZERO
	# The second shot of one that shoots twice (a Marksman).
	if _second_at >= 0.0 and GameClock.now() >= _second_at:
		_second_at = -1.0
		if creature.shots != null:
			_shoot(creature)
			EnemyAbilities.count("double_shot")
	if creature.sprite.current_group() == "shoot":
		pass
	# Run into by the Hero, it strikes as the others do.
	elif bump(creature):
		pass
	elif to_hero.length() > by_level("shoot_distance", creature.level):
		velocity = _heading(creature, to_hero.normalized()) * creature.speed * creature.speed_mult() * _ground(creature)
	elif creature.shots != null and not holds_first_shot(creature) and GameClock.now() >= _next_attack:
		_next_attack = GameClock.now() + shoot_wait(creature) * creature.blow_gap_mult()
		# Bad morale may let the shot go by; good morale wins a quick extra one.
		var morale := creature.morale_roll()
		if morale < 0:
			_move(creature, velocity, delta)
			return
		if morale > 0:
			_next_attack = GameClock.now() + extra_blow_gap()
		_shoot(creature)
		var gap := EnemyAbilities.second_attack_gap(creature, "double_shot")
		if gap >= 0.0:
			_second_at = GameClock.now() + gap
	_move(creature, velocity, delta)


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
