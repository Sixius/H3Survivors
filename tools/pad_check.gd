extends "res://tools/ui_shots.gd"
## Looks for what a gamepad can't reach: opens the screens tools/ui_shots.gd
## opens and, in each, walks from the control in focus up, down, left and right.
## Prints each window with nothing in focus (LOST), each button the walk never
## comes to though it could have the focus (FAR), each only for the mouse, or the
## gamepad's pointer (MOUSE), and how many right-click cards
## it never comes to (CARD). Run it with tools\pad-check.ps1. Not run by the checks.
##     godot --headless --path . --script tools/pad_check.gd -- [--walks] [set ...]
## --walks also lists all that is reached in each window.

## Pictures of the map or of cards only: nothing to press.
const NO_WINDOWS := ["skills", "spells", "creatures", "ground", "arrows", "siege_won", "siege_walls", "siege_gates", "shroud"]

var _found: Dictionary[String, String] = {}
var _windows_seen := 0


func _initialize() -> void:
	var wanted := Array(OS.get_cmdline_user_args()).filter(func(arg: String) -> bool: return not arg.begins_with("--"))
	var unknown := wanted.filter(func(name: String) -> bool: return not name in SETS)
	if not unknown.is_empty():
		print("pad_check: no set %s" % ", ".join(PackedStringArray(unknown)))
		quit(1)
		return
	for name: String in SETS:
		if name in NO_WINDOWS or (not wanted.is_empty() and not name in wanted):
			continue
		_set = name
		await _prepare()
		_console = root.get_node("DebugConsole")
		root.get_node("Rng").start_run()
		root.get_node("Settings").pause_on_focus_loss = false
		var began := Time.get_ticks_msec()
		await call("_set_" + name)
		print("pad_check: %s took %.1f s" % [name, (Time.get_ticks_msec() - began) / 1000.0])
	_remove_files()
	print("pad_check: %d findings in %d windows" % [_found.size(), _windows_seen])
	quit()


# In place of a picture: walks the window.
func _shot(name: String) -> void:
	await _frames(2)
	_walk(name)


# Without a window there is no picture to cut.
func _view() -> Image:
	return Image.create_empty(VIEW.size.x, VIEW.size.y, false, Image.FORMAT_RGB8)


# No pictures: these are cards and hovers of windows walked already.
func _save(_image: Image, _name: String) -> void:
	pass


func _card(_under: Node, _control: Control, _name: String) -> void:
	pass


func _made_card(_over: Control, _card_shown: Control, _name: String) -> void:
	pass


func _hover(_control: Control, _name: String, _right := 100) -> void:
	pass


func _hall_frames() -> void:
	pass


func _hud_shot(name: String) -> void:
	await _shot(name)


# Follows the focus from where it is to all it can come to, then points at every
# other button and card to see whether the mouse would get it.
func _walk(name: String) -> void:
	_windows_seen += 1
	var start := root.gui_get_focus_owner()
	var reached: Dictionary[Control, bool] = {}
	var waiting: Array[Control] = []
	if start == null:
		_tell("LOST", name, "")
	else:
		waiting.append(start)
		reached[start] = true
	while not waiting.is_empty():
		var control: Control = waiting.pop_back()
		for side: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			var next := control.find_valid_focus_neighbor(side)
			if next != null and not reached.has(next):
				reached[next] = true
				waiting.append(next)
	if OS.get_cmdline_user_args().has("--walks"):
		print("WALK %s_%s from %s: %s" % [_set, name, _what(start) if start != null else "nothing",
				", ".join(reached.keys().map(_what))])
	var cards := 0
	for node: Variant in root.find_children("*", "Control", true, false):
		if not is_instance_valid(node):
			continue
		var control := node as Control
		if reached.has(control) or not control.is_visible_in_tree():
			continue
		var button := control is BaseButton and not (control as BaseButton).disabled
		var card := control.has_meta(&"info_content")
		if not button and not card:
			continue
		_move_mouse(control.get_global_rect().get_center())
		if root.gui_get_hovered_control() != control:
			continue
		if button:
			_tell("MOUSE" if control.focus_mode == Control.FOCUS_NONE else "FAR", name, _what(control))
		else:
			cards += 1
	if cards > 0:
		_tell("CARD", name, "%d cards" % cards)
	if is_instance_valid(start):
		start.grab_focus()
	_move_mouse(Vector2(-10, -10))


# A control in words: its hint or text, else its place in the tree.
func _what(control: Control) -> String:
	for key: String in ["text", "hint", "tooltip_text"]:
		var words: Variant = control.get(key)
		if words is String and not words.is_empty():
			return words.replace("\n", " ").left(60)
	return "%s in %s at %s" % [control.get_class(), control.get_parent().name, control.global_position]


# Each finding once for a set, with the first window it was seen in.
func _tell(kind: String, name: String, what: String) -> void:
	var line := "%s %s: %s" % [kind, _set, what]
	if not _found.has(line):
		_found[line] = name
		print("PAD ", line, " | ", name)
