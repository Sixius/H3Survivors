extends SceneTree
## Saves a picture of the Options window (ui/options.tscn) as the game draws
## it, for the Options editor tab (tools/options_page.py):
##     godot --path . --script tools/options_shot.gd -- <out.png> <tab> [<options.json> [<save.json> [run|menu [debug]]]]]
## options.json, when given (may be ""), stands in for data/options.json for
## this picture only (the editor's unsaved changes). save.json is a save to show
## the window with (which Ultimate parts are unlocked): a copy is read, the file
## itself is left alone. "run" draws the window as it is during a run,
## "debug" with the Debug switch on. Needs a
## window (not --headless): pictures need the renderer. Uses its own save and
## settings files, removed at the end.

const SAVE_PATH := "user://options_shot_save.json"
const SETTINGS_PATH := "user://options_shot_settings.json"
const SETTLE_FRAMES := 8


# Reads the command line, uses its own save and settings, takes the shots, cleans up and quits.
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		push_error("options_shot: give the picture's path and the tab")
		quit(1)
		return
	await process_frame
	# Loaded, not named: a script run this way can't name the game's classes.
	var options_data: GDScript = load("res://scripts/options_data.gd")
	if args.size() > 2 and not args[2].is_empty():
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[2]))
		if data is Dictionary:
			options_data.override = data
	var save := root.get_node("SaveData")
	save.path = SAVE_PATH
	save.settings_path = SETTINGS_PATH
	_remove_files()
	if args.size() > 3 and FileAccess.file_exists(args[3]):
		DirAccess.copy_absolute(args[3], ProjectSettings.globalize_path(SAVE_PATH))
	save.load_save()
	root.get_node("Settings").set("debug_options", args.size() > 5 and args[5] == "debug")
	var script: GDScript = load("res://ui/options.gd")
	script.set("last_tab", args[1])
	var window: Control = load("res://ui/options.tscn").instantiate()
	window.set("in_run", args.size() > 4 and args[4] == "run")
	root.add_child(window)
	for i in SETTLE_FRAMES:
		await process_frame
	var frame: Control = window.get("_window")
	var whole := root.get_texture().get_image()
	var rect := Rect2i(frame.get_global_rect()) if frame != null else Rect2i(Vector2i.ZERO, whole.get_size())
	whole.get_region(rect.intersection(Rect2i(Vector2i.ZERO, whole.get_size()))).save_png(args[0])
	window.queue_free()
	await process_frame
	_remove_files()
	quit()


# Deletes this script's own save and settings files and their copies.
func _remove_files() -> void:
	for path: String in [SAVE_PATH, SAVE_PATH + ".bak", SETTINGS_PATH, SETTINGS_PATH + ".bak"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
