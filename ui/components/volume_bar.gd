class_name VolumeBar
extends HommButton
## HoMM3's volume control: ten places, the first silent and the others rising
## bars. Click one, or use left and right while it has the focus. With the game's art the bars are painted on the window
## and only the knob is drawn, at the chosen one.

signal picked(percent: float)

const BARS := 10
const STEP := 100.0 / (BARS - 1)

var percent := 0.0:
	set(value):
		percent = clampf(value, 0.0, 100.0)
		queue_redraw()


func _init(box: Vector2, hint_line := "") -> void:
	super("", hint_line)
	custom_minimum_size = box
	size = box
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)


## Asks for the volume one place up (1) or down (-1).
func step(direction: int) -> void:
	picked.emit(stepped(percent, direction))


## The volume one place up (1) or down (-1).
static func stepped(from: float, direction: int) -> float:
	return clampf((roundi(from / STEP) + direction) * STEP, 0.0, 100.0)


# Left and right step the volume; a click picks the place under the mouse.
func _gui_input(event: InputEvent) -> void:
	if UIKit.steps(event, "ui_left"):
		accept_event()
		step(-1)
	elif UIKit.steps(event, "ui_right"):
		accept_event()
		step(1)
	elif UIKit.rests(event):
		accept_event()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		picked.emit(clampf(int(event.position.x / (size.x / BARS)) * STEP, 0.0, 100.0))


# The knob on the painted bars, or plain bars without the art, and the focus frame.
func _draw() -> void:
	var width := size.x / BARS
	var chosen := roundi(percent / STEP)
	var painted := AssetDB.has_texture("ui/volume/knob_0")
	if painted and chosen >= 0:
		draw_texture(AssetDB.get_texture("ui/volume/knob_%d" % chosen), Vector2(chosen * width, 0.0))
	for i in 0 if painted else BARS:
		var height := roundf(size.y * (0.25 + 0.75 * (i + 1) / BARS))
		var lit := chosen > 0 and i <= chosen
		draw_rect(Rect2(i * width + 1.0, size.y - height, width - 3.0, height),
				theme.get_color("volume_lit" if lit else "volume_unlit", "UIKit"))
	if has_focus():
		draw_rect(Rect2(Vector2.ZERO, size), theme.get_color("town_focus", "UIKit"), false, 2.0)
