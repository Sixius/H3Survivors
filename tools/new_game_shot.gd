extends SceneTree
## Saves a picture of the New Game window (ui/hero_select.tscn) as the game
## draws it, for the New Game editor tab (tools/new_game_page.py):
##     godot --path . --script tools/new_game_shot.gd -- <out.png> [<layout.json> [<save.json>]]
## layout.json, when given (may be ""), stands in for feel.json new_game for
## this picture only (the editor's unsaved places). save.json is a save to show
## the screen of: a copy is read, the file itself is left alone. Needs a window
## (not --headless): pictures need the renderer. Uses its own save and settings
## files, removed at the end (a new save's screen without save.json).

const SAVE_PATH := "user://new_game_shot_save.json"
const SETTINGS_PATH := "user://new_game_shot_settings.json"
const SETTLE_FRAMES := 8


# Reads the command line, uses its own save and settings, takes the shots, cleans up and quits.
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("new_game_shot: give the picture's path")
		quit(1)
		return
	await process_frame
	var save := root.get_node("SaveData")
	save.path = SAVE_PATH
	save.settings_path = SETTINGS_PATH
	_remove_files()
	if args.size() > 2 and FileAccess.file_exists(args[2]):
		DirAccess.copy_absolute(args[2], ProjectSettings.globalize_path(SAVE_PATH))
	save.load_save()
	if args.size() > 1 and not args[1].is_empty():
		var layout: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[1]))
		if layout is Dictionary:
			# Loaded, not named: a script run this way can't name the game's classes.
			var block: Dictionary = load("res://scripts/json_file.gd").feel("new_game")
			block.merge(layout, true)
	var screen: Control = load("res://ui/hero_select.tscn").instantiate()
	root.add_child(screen)
	for i in SETTLE_FRAMES:
		await process_frame
	var window: Control = screen.get("_window")
	var whole := root.get_texture().get_image()
	var rect := Rect2i(window.get_global_rect()) if window != null else Rect2i(Vector2i.ZERO, whole.get_size())
	whole.get_region(rect.intersection(Rect2i(Vector2i.ZERO, whole.get_size()))).save_png(args[0])
	screen.queue_free()
	await process_frame
	_remove_files()
	quit()


# Deletes this script's own save and settings files and their copies.
func _remove_files() -> void:
	for path: String in [SAVE_PATH, SAVE_PATH + ".bak", SETTINGS_PATH, SETTINGS_PATH + ".bak"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
