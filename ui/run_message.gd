class_name RunMessage
extends EdgedLabel
## A line or more at the top of the map in a run: its messages ("Week of the
## Skeleton") and the Tactics count over them. While a window is open its owner
## doesn't want it seen: half a line would stick out from behind the window.

## Whether it is to be seen now, asked every frame, also while the game is paused.
var wanted: Callable = func() -> bool: return false
## What it says, before long lines were broken.
var said := ""


func _init() -> void:
	super()
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UIKit.theme()
	theme_type_variation = &"HommTitle"
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)


## Says it, each line wider than width broken into even ones.
func say(words: String, width: float) -> void:
	said = words
	text = UIKit.balanced(words, width, theme_type_variation)


## Centred on the map, not under the HUD's panel, which covers that much at the right.
func keep_clear(right: float) -> void:
	offset_right = -right


func _process(_delta: float) -> void:
	visible = wanted.call()
