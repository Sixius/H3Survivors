extends CreatureBehavior
## Comes up to shooting distance, farther for higher levels, stops and fires at
## the Hero. It stands still until the shot's animation is over. As the garrison
## and the Hero's shooters do, it aims its art up, straight or down and lets the
## shot go at the animation's climax frame.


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
	_second_shot(creature)
	if creature.sprite.current_group() == "shoot":
		pass
	# Run into by the Hero, it strikes as the others do.
	elif bump(creature):
		pass
	elif to_hero.length() > by_level("shoot_distance", creature.level):
		velocity = _heading(creature, to_hero.normalized()) * creature.speed * creature.speed_mult() * _ground(creature)
	elif creature.shots != null and not holds_first_shot(creature) and GameClock.now() >= _next_attack:
		_attack_by_shot(creature)
	_move(creature, velocity, delta)
