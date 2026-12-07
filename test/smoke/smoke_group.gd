extends RefCounted
## What every group of smoke checks shares: the counts, the run's own files and
## the helpers. test/smoke.gd makes one of each group and calls its tests.
##
## Like smoke.gd, a group must not name MapObjectManager (or any class that uses
## Rng, GameClock and so on) directly: reach the autoloads with _node().

var tree: SceneTree
## As in a SceneTree script, which the checks were written for.
var root: Window:
	get:
		return tree.root
var process_frame: Signal:
	get:
		return tree.process_frame
var paused: bool:
	get:
		return tree.paused
	set(value):
		tree.paused = value

## Each run gets its own files (by folder and process), so smoke tests run at
## the same time, by parallel sessions in one folder too, don't overwrite each
## other's save or test art.
var _folder := "user://smoke/%s-%d/" % [ProjectSettings.globalize_path("res://").md5_text().left(8), OS.get_process_id()]
var _art_id := "creature/zz_smoke_%d" % OS.get_process_id()
var _art_path := "res://assets/placeholder/" + _art_id
var _save_path := _folder + "save.json"
var _settings_path := _folder + "settings.json"
var _failures := 0
var _checks := 0
## Checks left out because HoMM3's art, sound and music aren't imported.
var _skipped := 0
## What the last check said, so a run that never finishes tells where it stood.
var last_check := ""


func _init(scene_tree: SceneTree) -> void:
	tree = scene_tree


## As SceneTree.create_timer, for checks written as a SceneTree script.
func create_timer(seconds: float, process_always := true) -> SceneTreeTimer:
	return tree.create_timer(seconds, process_always)


## As SceneTree.get_nodes_in_group.
func get_nodes_in_group(group: StringName) -> Array[Node]:
	return tree.get_nodes_in_group(group)


# Counts a check; a failed one is counted and printed with what it checked.
func _check(passed: bool, what: String) -> void:
	_checks += 1
	last_check = what
	if not passed:
		_failures += 1
		printerr("FAIL: " + what)


## Without the imported art, sound and music (a fresh clone has none), says what
## goes untested and returns true, for the caller to leave it out.
func _skip_without_art(what: String) -> bool:
	if not _node("AssetDB").import_report().is_empty():
		return false
	_skipped += 1
	print("SKIP (needs the imported art): " + what)
	return true


# An autoload (or other node under the root) by name.
func _node(name: String) -> Node:
	return root.get_node(name)


# Waits that many frames.
func _frames(count: int) -> void:
	for i in count:
		await process_frame


# Writes text to a file and closes it at once, so what reads it next sees it all.
func _write_text(file_path: String, text: String) -> void:
	var file := FileAccess.open(file_path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


# Starts afresh: no settings, and a save with nothing in it but the Towns that
# have buildings unlocked, so the Towns screen shows them all.
func _remove_save() -> void:
	for path: String in [_save_path, _settings_path, _settings_path + ".bak", _settings_path + ".reset.bak"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	_remove_save_copies()
	_write_text(_save_path, JSON.stringify({
			"version": _node("SaveData").VERSION, "high_scores": [], "resources": {}, "towns": {},
			"towns_unlocked": ["castle", "necropolis", "tower"], "heroes_freed": [], "grails": [],
			"artifacts": {}, "artifact_presets": {}, "artifact_preset": {}, "war_machines": []}))


# Removes the save's copies (.bak, .reset.bak and dated ones, BACKUP_FOLDER), so a
# save that can't be used has none to fall back on.
func _remove_save_copies() -> void:
	for file in DirAccess.get_files_at(_folder):
		if file.begins_with(_save_path.get_file() + "."):
			DirAccess.remove_absolute(_folder.path_join(file))
	for path: String in _node("SaveData").backups():
		DirAccess.remove_absolute(path)


# Presses or lets go of the "info" action, then lets two frames pass.
func _info(pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = "info"
	event.pressed = pressed
	Input.parse_input_event(event)
	await _frames(2)


# The right-click cards open now.
func _popups() -> Array:
	return get_nodes_in_group("homm_info_popup")


# A right-click on a control, then two frames.
func _right_click(control: Control) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_RIGHT
	click.pressed = true
	control.gui_input.emit(click)
	await _frames(2)


# Presses and lets go of an action, two frames each.
func _action(action: String) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		Input.parse_input_event(event)
		await _frames(2)
