extends Node2D
## Debug scene for Task 1f: move a stand-in with the movement actions.

const SPEED := 160.0

var _unit := UnitSprite.new()


func _ready() -> void:
	add_child(_unit)
	_unit.setup("hero/test")
	_unit.position = get_viewport_rect().size / 2.0


func _process(delta: float) -> void:
	var velocity := Input.get_vector("move_left", "move_right", "move_up", "move_down") * SPEED
	_unit.position += velocity * delta
	_unit.update_motion(velocity)
