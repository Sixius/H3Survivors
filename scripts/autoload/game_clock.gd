extends Node
## Pausable game time. Pausing also pauses the SceneTree, so anything that must
## keep working (menus, dialogs) sets PROCESS_MODE_ALWAYS.

var _elapsed: float = 0.0
var _pause_sources: Dictionary[String, bool] = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(delta: float) -> void:
	if not get_tree().paused:
		_elapsed += delta


## Seconds of unpaused game time.
func now() -> float:
	return _elapsed


## Back to zero and unpaused, for a new run.
func reset() -> void:
	_elapsed = 0.0
	_pause_sources.clear()
	get_tree().paused = false


## The game stays paused until every source that paused it has resumed.
func pause(source: String) -> void:
	_pause_sources[source] = true
	get_tree().paused = true


## Takes back one source's pause; the game runs again once no source is left.
func resume(source: String) -> void:
	_pause_sources.erase(source)
	get_tree().paused = not _pause_sources.is_empty()


## The sources pausing the game now, for Invariants.
func pause_sources() -> Array[String]:
	var result: Array[String] = []
	result.assign(_pause_sources.keys())
	return result


func is_paused() -> bool:
	return get_tree().paused
