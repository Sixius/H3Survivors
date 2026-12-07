class_name CreatureDriver
extends Node
## Updates the run's creatures in one loop, in place of a _process call each:
## with hundreds on the field the calls themselves cost. Those well off screen
## (enemy_behavior.far_margin past its edge) are updated only every
## enemy_behavior.far_every_frames frames, with the time in between added up, so
## they still go as far; nobody sees them move less smoothly.
##
## A creature with a driver hands its updates over here (Creature.driver);
## one without, as in tests, updates itself.

## Creature -> the seconds owed to it since its last update.
var _driven: Dictionary[Creature, float] = {}
var _frame := 0


## Updates the creature from now on (on), or no longer.
func drive(creature: Creature, on: bool) -> void:
	if on:
		if not _driven.has(creature):
			_driven[creature] = 0.0
	else:
		_driven.erase(creature)


## How many creatures are driven.
func count() -> int:
	return _driven.size()


# One pass over every driven creature. A far one that isn't due this frame
# keeps its time owed; when its turn comes it is ticked with all of it at once.
func _process(delta: float) -> void:
	_frame += 1
	var rules := CreatureBehavior.rules()
	var every := maxi(int(rules.get("far_every_frames", 1)), 1)
	var near := _view().grow(float(rules.get("far_margin", 0.0)))
	# A copy: an update may end another creature's (a death) or start one's.
	for creature: Creature in _driven.keys():
		if not _driven.has(creature):
			continue
		var owed: float = _driven[creature] + delta
		# Staggered by serial, so the far ones don't all move on the same frame.
		if every > 1 and (_frame + creature.serial) % every != 0 and not near.has_point(creature.position):
			_driven[creature] = owed
			continue
		_driven[creature] = 0.0
		creature.tick(owed)


# The part of the world on screen.
func _view() -> Rect2:
	var viewport := get_viewport()
	return viewport.get_canvas_transform().affine_inverse() * viewport.get_visible_rect()
