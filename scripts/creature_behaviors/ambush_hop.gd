class_name AmbushHopBehavior
extends CreatureBehavior
## A creature jumping out of a captured place's door (the Gold Mine's
## Troglodytes, map_objects/behaviors/capture.gd): it flies in an arc from the
## door to where it lands, then fights as its flags make it.

var _from := Vector2.ZERO
var _to := Vector2.ZERO
var _height := 0.0
var _seconds := 0.0
## How far along the jump, 0 to 1.
var _done := 0.0
var _out: CreatureBehavior


func _init(creature: Creature, landing: Vector2, height: float, seconds: float) -> void:
	_from = creature.position
	_to = landing
	_height = height
	_seconds = maxf(seconds, 0.01)
	_out = CreatureBehavior.for_flags(creature.flags)


func is_hopping() -> bool:
	return _done < 1.0


# Moves along the jump's arc; on landing, hands over to the creature's usual behavior.
func update(creature: Creature, delta: float) -> void:
	_done = minf(_done + delta / _seconds, 1.0)
	creature.move_to(_from.lerp(_to, _done))
	creature.sprite.position.y = -sin(PI * _done) * _height
	creature.sprite.update_motion(_to - _from)
	creature.z_index = 1
	if _done >= 1.0:
		creature.sprite.position.y = 0.0
		creature.set_airborne(creature.airborne)
		creature.behavior = _out
