extends SceneTree
## Saves a picture of one of the game's windows as the game draws it, and what
## it says, for the main editor's Windows tab (tools/windows_page.py):
##     godot --path . --position -20000,-20000 --script tools/window_shot.gd -- <window> <out.png> [<changes.json>] [--seed=<n>]
## <window> is one of WINDOWS. changes.json, when given (may be ""), holds the
## editor's unsaved changes, for this picture only:
##   places: {window: {place: value}}  stands in for data/window_layouts.json (WindowLayout)
##   texts:  {the code's words: new words}  stands in for data/ui_texts.json (UIText)
##   data:   [{file, path, value}]  a value in a data file (JsonFile's copy), e.g. a place's name
##   show:   a window's own choice (map_place: the place's id; seer_map: "again")
##   settings: {Settings property: value}, such as player_color
## Beside the picture it writes <out>.json: the window's size, its words as
## shown ({text, x, y, w, h} from the window's top left) and the code's words
## it asked UIText for. Runs and Towns start from a save of its own with every
## Town open; the same seed gives the same land. Needs a window (not --headless).
## Uses its own save and settings files, removed at the end.

const SAVE_PATH := "user://window_shot_save.json"
const SETTINGS_PATH := "user://window_shot_settings.json"
const TEXTS_PATH := "user://window_shot_texts.json"
const ART_WINDOW := "res://ui/components/art_window.gd"
const SETTLE_FRAMES := 10
## Each window: how it is opened ("run" with a place put by the Hero or a call,
## "town" with a call on the Town screen, "new" for one made on its own) and the
## script of the window to find and draw.
const WINDOWS := {
	"seer_map": {"script": "res://ui/seer_map_window.gd", "place": "seers_hut"},
	"map_place": {"script": "res://ui/map_object_window.gd", "place": "witch_hut"},
	"university": {"script": "res://ui/university_window.gd", "place": "university"},
	"recruit": {"script": "res://ui/recruit_window.gd", "place": "freelancers_guild"},
	"prison": {"script": "res://ui/prison_show.gd", "place": "prison", "whole": true},
	"puzzle": {"script": "res://ui/puzzle_window.gd", "run_call": "open_puzzle"},
	"level_up": {"script": "res://ui/level_up_screen.gd", "level_up": true},
	"hero_screen": {"script": "res://ui/hero_screen.gd", "run_call": "open_hero_screen"},
	"town_portal": {"script": "res://ui/town_portal_window.gd", "new": true},
	"town_hall": {"script": "res://ui/town_hall_window.gd", "town_call": "open_hall"},
	"build": {"script": "res://ui/build_window.gd", "town_call": "show_building", "arg": "dwelling_5"},
	"fort": {"script": "res://ui/fort_window.gd", "town_call": "open_fort"},
	"market": {"script": "res://ui/market_window.gd", "town_call": "open_market"},
	"blacksmith": {"script": "res://ui/blacksmith_window.gd", "town_call": "open_blacksmith"},
	"mage_guild": {"script": "res://ui/mage_guild_window.gd", "town_call": "open_mage_guild"},
	"forge": {"script": "res://ui/forge_window.gd", "town_call": "open_forge"},
	"artifacts_screen": {"script": "res://ui/artifacts_screen.gd", "new": true},
}

var _changes: Dictionary = {}


# Reads the command line, uses its own save and settings, takes the shots, cleans up and quits.
func _initialize() -> void:
	var args: Array = Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return not a.begins_with("--"))
	if args.size() < 2 or not WINDOWS.has(args[0]):
		push_error("window_shot: give one of %s and the picture's path" % ", ".join(WINDOWS.keys()))
		quit(1)
		return
	var id: String = args[0]
	var out: String = args[1]
	if args.size() > 2 and not String(args[2]).is_empty():
		var read: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[2]))
		_changes = read if read is Dictionary else {}
	await process_frame
	var save := root.get_node("SaveData")
	save.path = SAVE_PATH
	save.settings_path = SETTINGS_PATH
	_remove_files()
	save.load_save()
	# Off the screen the window never has the focus: "Pause when away" would open the pause menu.
	root.get_node("Settings").pause_on_focus_loss = false
	var settings: Dictionary = _changes.get("settings", {})
	for setting: String in settings:
		root.get_node("Settings").set(setting, settings[setting])
	# Loaded, not named: a script run this way can't name the game's classes.
	var rules: Script = load("res://scripts/town_rules.gd")
	for resource: String in rules.RESOURCES:
		save.add_resource(resource, 100000)
	for town: String in rules.town_ids():
		save.unlock_town(town)
	var town: String = rules.town_ids()[0]
	for building: String in ["dwelling_2", "dwelling_3", "citadel", "marketplace", "blacksmith", "mage_guild"]:
		rules.build(town, building)
	save.set_last_town(town)
	save.free_hero("orrin")
	load("res://scripts/window_layout.gd").override(_changes.get("places", {}))
	_use_texts()

	var spec: Dictionary = WINDOWS[id]
	var holder: Node = await _open(id, spec, town, save)
	await _frames(SETTLE_FRAMES)
	var window := _find(root, spec["script"])
	var frame: Node = _find_under(window, ART_WINDOW) if window != null else null
	var shown: Control = (frame if frame != null else window) as Control
	if shown == null:
		push_error("window_shot: the %s window didn't open" % id)
	else:
		var whole := root.get_texture().get_image()
		var screen := Rect2i(Vector2i.ZERO, whole.get_size())
		var own := shown.get_global_rect()
		var whole_screen := own.size.x >= screen.size.x * 0.95 and own.size.y >= screen.size.y * 0.95
		var rect := Rect2i(own if frame != null or spec.get("whole", false) or not whole_screen else _drawn(shown, Rect2(screen)))
		rect = rect.intersection(screen)
		whole.get_region(rect).save_png(out)
		_write_words(out.get_basename() + ".json", shown, rect)
	if holder != null:
		holder.queue_free()
	await _frames(2)
	_remove_files()
	quit(0 if shown != null else 1)


func _open(id: String, spec: Dictionary, town: String, save: Node) -> Node:
	var texts: Script = load("res://scripts/ui_text.gd")
	if spec.has("town_call"):
		_use_data()
		var screen: Node = load("res://ui/towns.tscn").instantiate()
		root.add_child(screen)
		await _frames(SETTLE_FRAMES)
		var question: Variant = screen.get("grail_question")
		if question != null:
			question.cancel_button.pressed.emit()
		texts.listening = true
		if spec.has("arg"):
			screen.call(spec["town_call"], spec["arg"])
		else:
			screen.call(spec["town_call"])
		return screen
	if spec.has("new"):
		_use_data()
		texts.listening = true
		var made: Node
		if id == "town_portal":
			made = load(spec["script"]).new(save.towns_unlocked(), town)
		else:
			made = load(spec["script"]).new()
			made.town_id = town
		root.add_child(made)
		return made
	var run: Node = load("res://scenes/run.tscn").instantiate()
	root.add_child(run)
	run.start("orrin")
	run.set_spawning(false)
	run.hero.invulnerable = true
	await _frames(SETTLE_FRAMES)
	# After the run starts, which reads the data files again.
	_use_data()
	texts.listening = true
	if spec.has("place"):
		var place: String = String(_changes.get("show", "")) if id == "map_place" and String(_changes.get("show", "")) != "" else spec["place"]
		run.map_objects.place(run.map_objects.find(place), run.hero.position)
		if id == "seer_map" and String(_changes.get("show", "")) == "again":
			await _frames(SETTLE_FRAMES)
			run.answer_place("")
			await _frames(SETTLE_FRAMES)
			run.open_seer_map()
	elif spec.has("run_call"):
		run.call(spec["run_call"])
	elif spec.get("level_up", false):
		run.experience.gain(run.experience.threshold(2))
	return run


# The code's words as rewritten, with the editor's unsaved ones over them.
func _use_texts() -> void:
	var texts: Script = load("res://scripts/ui_text.gd")
	var file: Dictionary = load("res://scripts/json_file.gd").load_dict(texts.PATH)
	var words: Dictionary = (file.get("texts", {}) as Dictionary).duplicate()
	words.merge(_changes.get("texts", {}), true)
	var out := FileAccess.open(TEXTS_PATH, FileAccess.WRITE)
	out.store_string(JSON.stringify({"texts": words}))
	out.close()
	texts.path = TEXTS_PATH
	texts.install()


# The editor's unsaved values in the data files' copies the game reads.
func _use_data() -> void:
	var json_file: Script = load("res://scripts/json_file.gd")
	for change: Dictionary in _changes.get("data", []):
		var at: Variant = json_file.cached("res://data/" + String(change["file"]))
		var path: Array = change["path"]
		for i in path.size() - 1:
			at = at[int(path[i])] if at is Array else at[path[i]]
		var last: Variant = path[-1]
		if at is Array:
			at[int(last)] = change["value"]
		else:
			at[last] = change["value"]


func _write_words(path: String, shown: Control, rect: Rect2i) -> void:
	var words: Array = []
	for node: Node in shown.find_children("*", "", true, false):
		var text := ""
		if node is Label or node is Button or node is RichTextLabel:
			text = String(node.get("text"))
		if text.strip_edges().is_empty() or not (node as CanvasItem).is_visible_in_tree():
			continue
		var box := (node as Control).get_global_rect()
		words.append({"text": text, "x": int(box.position.x) - rect.position.x, "y": int(box.position.y) - rect.position.y,
				"w": int(box.size.x), "h": int(box.size.y)})
	var heard: Array = (load("res://scripts/ui_text.gd").heard as Dictionary).keys()
	var out := FileAccess.open(path, FileAccess.WRITE)
	out.store_string(JSON.stringify({"size": [rect.size.x, rect.size.y], "words": words, "heard": heard}))
	out.close()


# A window that covers the whole screen without an art frame (a shade under a
# dialog): the room its parts take, leaving out what covers the whole screen.
func _drawn(window: Control, screen: Rect2) -> Rect2:
	var room := Rect2()
	for node: Node in window.find_children("*", "Control", true, false):
		var part := node as Control
		var box := part.get_global_rect()
		if not part.is_visible_in_tree() or box.size.x >= screen.size.x * 0.95 or box.size.y >= screen.size.y * 0.95 \
				or box.size.x < 1.0 or box.size.y < 1.0:
			continue
		room = box if room.size == Vector2.ZERO else room.merge(box)
	return room if room.size != Vector2.ZERO else window.get_global_rect()


# The first node in the tree running that script.
func _find(node: Node, script: String) -> Node:
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var each: Node = stack.pop_back()
		var own: Script = each.get_script()
		if own != null and own.resource_path == script:
			return each
		stack.append_array(each.get_children())
	return null


# The first node under a node that runs that script, or null.
func _find_under(node: Node, script: String) -> Node:
	for child in node.get_children():
		var found := _find(child, script)
		if found != null:
			return found
	return null


# Waits that many frames.
func _frames(count: int) -> void:
	for i in count:
		await process_frame


# Deletes this script's own save and settings files and their copies.
func _remove_files() -> void:
	for path: String in [SAVE_PATH, SETTINGS_PATH, TEXTS_PATH]:
		for suffix: String in ["", ".bak", ".reset.bak"]:
			if FileAccess.file_exists(path + suffix):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
