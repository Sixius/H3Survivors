extends CanvasLayer
## Developer console, debug builds only. Opening it pauses the game.
## A command's Callable takes only String arguments and may return text to print.

const PAUSE_SOURCE := "debug_console"
## Art that takes longer than this to load is kept for slow_loads: a quarter
## of a frame at 60 a second.
const SLOW_LOAD_MSEC := 4.0
const SLOW_LOADS_KEPT := 40
## The console's own commands: they change nothing in a run, so typing one
## doesn't count as using the console (Events.console_used).
const HARMLESS: Array[String] = ["help", "echo", "pause", "resume", "slow_loads"]

var _commands: Dictionary[String, Callable] = {}
## How many of a command's last arguments may be left out, by name (absent: none).
var _optional: Dictionary[String, int] = {}
var _panel := PanelContainer.new()
var _output := RichTextLabel.new()
var _input_line := LineEdit.new()
var _previous_focus: Control
## The last slow loads, oldest first: {id, msec, at (GameClock's seconds)}.
var _slow_loads: Array[Dictionary] = []
var _slow_load_count := 0
## When the loads under way started, the innermost last.
var _loads_started: Array[int] = []
## Told of every load, slow or not, as (id, msec); for ArtLoads.
var load_listener := Callable()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 101
	_build()
	_register_builtins()
	AssetDB.load_watcher = _watch_load
	set_process_input(OS.is_debug_build() or OS.has_feature("beta"))


## Adds a console command, replacing any of that name. optional: how many of its
## last arguments have defaults and may be left out when it is typed. Godot
## counts those in get_argument_count(); for a named method the console reads
## them from the method itself (optional -1), but a lambda's must be given.
func register_command(name: String, callable: Callable, optional := -1) -> void:
	_commands[name] = callable
	_optional[name] = optional if optional >= 0 else _default_count(callable)


# How many default arguments a named method has; 0 for a lambda, which can't tell.
static func _default_count(callable: Callable) -> int:
	var owner := callable.get_object()
	if not callable.is_standard() or owner == null:
		return 0
	for method: Dictionary in owner.get_method_list():
		if method["name"] == callable.get_method():
			return (method["default_args"] as Array).size()
	return 0


## Runs one line and returns what it printed.
func execute(line: String) -> String:
	var parts := line.split(" ", false)
	if parts.is_empty():
		return ""
	var name := parts[0]
	if not _commands.has(name) or not _commands[name].is_valid():
		return "Unknown command '%s'. Type help." % name
	var command := _commands[name]
	var args := Array(parts.slice(1))
	var most := command.get_argument_count()
	var least := most - int(_optional.get(name, 0))
	if args.size() < least or args.size() > most:
		if least == most:
			return "%s takes %d argument(s)" % [name, most]
		return "%s takes %d to %d argument(s)" % [name, least, most]
	var result: Variant = command.callv(args)
	return "" if result == null else str(result)


## True while the console is showing.
func is_open() -> bool:
	return _panel.visible


## Shows the console and pauses the game, remembering what had the keyboard.
func open() -> void:
	_previous_focus = get_viewport().gui_get_focus_owner()
	_panel.show()
	_input_line.clear()
	_input_line.grab_focus()
	GameClock.pause(PAUSE_SOURCE)


## Hides the console, resumes the game and hands the keyboard back.
func close() -> void:
	_panel.hide()
	_input_line.release_focus()
	GameClock.resume(PAUSE_SOURCE)
	if is_instance_valid(_previous_focus) and _previous_focus.is_inside_tree():
		_previous_focus.grab_focus()


# The console key opens and closes it; Escape closes it too (not a mouse button
# that happens to share the cancel action).
func _input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_console"):
		if is_open():
			close()
		else:
			open()
		get_viewport().set_input_as_handled()
	elif is_open() and event is not InputEventMouse and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


# The panel along the top: what was printed, and the line to type in.
func _build() -> void:
	_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	var box := VBoxContainer.new()
	_output.custom_minimum_size.y = 180
	_output.scroll_following = true
	_output.focus_mode = Control.FOCUS_NONE
	_input_line.keep_editing_on_text_submit = true
	_input_line.placeholder_text = "help"
	_input_line.text_submitted.connect(_on_submitted)
	box.add_child(_output)
	box.add_child(_input_line)
	_panel.add_child(box)
	_panel.hide()
	add_child(_panel)


# Echoes the typed line, runs it and prints what it answered. Only here is a
# command known to be the player's: tests, tools and shot scripts call execute().
func _on_submitted(line: String) -> void:
	_input_line.clear()
	_output.add_text("> %s\n" % line)
	var command := line.strip_edges().get_slice(" ", 0)
	if _commands.has(command) and _commands[command].is_valid() and command not in HARMLESS:
		Events.console_used.emit(command)
	var result := execute(line)
	if not result.is_empty():
		_output.add_text(result + "\n")


# AssetDB reads art from disk the first time it is asked for, in the middle of
# a frame. This times each read, so a stutter can be laid at its door or not.
func _watch_load(id: String, starting: bool) -> void:
	if starting:
		_loads_started.append(Time.get_ticks_usec())
	else:
		var msec: float = (Time.get_ticks_usec() - _loads_started.pop_back()) / 1000.0
		note_load(id, msec)
		# One inside another is part of that one's time.
		if load_listener.is_valid() and _loads_started.is_empty():
			load_listener.call(id, msec)


## Keeps a load of msec milliseconds for slow_loads, if it was slow.
func note_load(id: String, msec: float) -> void:
	if msec < SLOW_LOAD_MSEC:
		return
	_slow_load_count += 1
	_slow_loads.append({"id": id, "msec": msec, "at": GameClock.now()})
	if _slow_loads.size() > SLOW_LOADS_KEPT:
		_slow_loads.pop_front()


# The slow_loads command's answer: one line per slow load, then a total.
func _slow_loads_text() -> String:
	if _slow_loads.is_empty():
		return "no art took %d ms or more to load" % roundi(SLOW_LOAD_MSEC)
	var lines: PackedStringArray = []
	for entry: Dictionary in _slow_loads:
		lines.append("%5d s  %4d ms  %s" % [int(entry["at"]), roundi(entry["msec"]), entry["id"]])
	lines.append("%d slow loads (%d ms or more) since the game started; the last %d, by the game clock's seconds" % [
		_slow_load_count, roundi(SLOW_LOAD_MSEC), _slow_loads.size()])
	return "\n".join(lines)


# The console's own commands. The game's are GameCommands'; a run's are RunDebug's;
# others are registered by the systems they test (see register_command).
func _register_builtins() -> void:
	register_command("help", func() -> String:
		var names := _commands.keys().filter(func(n: String) -> bool: return _commands[n].is_valid())
		names.sort()
		return ", ".join(names))
	register_command("echo", func(text: String) -> String: return text)
	register_command("pause", func() -> String:
		GameClock.pause("debug_command")
		return "paused")
	register_command("resume", func() -> String:
		GameClock.resume("debug_command")
		return "paused" if GameClock.is_paused() and not is_open() else "resumed")
	register_command("slow_loads", _slow_loads_text)
	GameCommands.register()
