class_name RareShine
extends Control
## The glints on a rare artifact for sale (the Black Market's Relics): those that
## twinkle on a castle's treasure (Sparkle, data/feel.json's reward_shine). Which
## artifact classes have them is feel.json's rare_shine. They go on while the game
## is paused, as a place's window pauses it.

# Seconds shown so far: GameClock stands still while paused.
var _time := 0.0


## Over a picture at that rect; add it after the picture, so it lies above.
func _init(picture: Rect2) -> void:
	position = picture.position
	size = picture.size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS


## Whether an artifact is of a class that shines.
static func is_rare(artifact_id: String) -> bool:
	return ArtifactManager.find(artifact_id).get("class", "") in JsonFile.feel("rare_shine").get("classes", [])


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


# Told apart by where they stand, so two never twinkle together.
func _draw() -> void:
	draw_set_transform(-position)
	Sparkle.draw(self, position + size / 2.0, size / 2.0, JsonFile.feel("reward_shine"), _time)
