extends CanvasLayer
## On-screen debug figures, toggled with the debug_overlay action.
## Later systems fill their line by calling register_stat with the same label.

var _stats: Dictionary[String, Callable] = {}
var _label := Label.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 100
	_label.position = Vector2(4, 56)
	# Not under any window: the default theme's Label font is the game's tiniest.
	_label.theme = UIKit.theme()
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 4)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)
	register_stat("FPS", func() -> int: return roundi(Engine.get_frames_per_second()))
	register_stat("Seed", func() -> int: return Rng.current_seed)
	register_stat("Game time", func() -> String: return "%.1f s" % GameClock.now())
	for pending: String in ["Creatures", "Pools", "Day / Week / Month", "Hero stats"]:
		register_stat(pending, func() -> String: return "-")
	hide()
	set_process(false)
	set_process_unhandled_input(OS.is_debug_build() or OS.has_feature("beta"))


## Shows a line "label: value", the value asked of callable each frame while
## the overlay is open. A label already shown keeps its place and gets the new callable.
func register_stat(label: String, callable: Callable) -> void:
	_stats[label] = callable


## The overlay's text, one line per registered figure.
func get_text() -> String:
	var lines: PackedStringArray = []
	for label in _stats:
		var value: Variant = _stats[label].call() if _stats[label].is_valid() else "-"
		lines.append("%s: %s" % [label, value])
	return "\n".join(lines)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_overlay"):
		visible = not visible
		set_process(visible)
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	_label.text = get_text()
