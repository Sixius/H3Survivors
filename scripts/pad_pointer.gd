class_name PadPointer
extends Node
## The mouse pointer on a gamepad: the right stick moves it, one trigger clicks
## and the other shows what is pointed at, as the right mouse button does. So all
## that only the mouse reaches (the panel's cards, the minimap, Dimension Door)
## works on a gamepad too. Its speed is in feel.json, "pad_pointer".

## The device its clicks come from, told apart from the real mouse's.
const DEVICE := -1
const BUTTONS := {"pointer_click": MOUSE_BUTTON_LEFT, "pointer_info": MOUSE_BUTTON_RIGHT}
const MASKS := {MOUSE_BUTTON_LEFT: MOUSE_BUTTON_MASK_LEFT, MOUSE_BUTTON_RIGHT: MOUSE_BUTTON_MASK_RIGHT}

var _held: MouseButtonMask = 0 as MouseButtonMask
## Where it is, kept between pixels; INF until the mouse or the stick moves.
var _at := Vector2.INF


func _ready() -> void:
	# In menus and while the game is paused too.
	process_mode = Node.PROCESS_MODE_ALWAYS


# Moves by the stick, in real time, and clicks as a trigger goes down or up.
func _process(delta: float) -> void:
	if not _has_focus():
		return
	var stick := Input.get_vector("pointer_left", "pointer_right", "pointer_up", "pointer_down")
	if not stick.is_zero_approx():
		var speed := float(JsonFile.feel("pad_pointer")["speed"])
		# Squared: a small push is slow and exact.
		_move(stick * stick.length() * speed * delta / maxf(Engine.time_scale, 0.01))
	for action: String in BUTTONS:
		if Input.is_action_just_pressed(action):
			_click(BUTTONS[action], true)
		elif Input.is_action_just_released(action):
			_click(BUTTONS[action], false)


# A click still held is let go when the game loses the focus.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		for button: MouseButton in MASKS:
			if _held & MASKS[button]:
				_click(button, false)


# Never moves the mouse while another program is in front.
func _has_focus() -> bool:
	return DisplayServer.get_name() == "headless" or get_window().has_focus()


# Follows the real mouse, unless it is only where this one put it, rounded.
func _input(event: InputEvent) -> void:
	if event is InputEventMouse and event.device != DEVICE:
		var mouse := (event as InputEventMouse).position
		if _at.distance_to(mouse) > 2.0:
			_at = mouse


# Where the pointer is, in the game's own pixels.
func _place() -> Vector2:
	if not _at.is_finite():
		_at = get_tree().root.get_mouse_position()
	return _at


# Moves the pointer, never off the window.
func _move(by: Vector2) -> void:
	var root := get_tree().root
	var from := _place()
	_at = (from + by).clamp(Vector2.ZERO, root.get_visible_rect().size - Vector2.ONE)
	if DisplayServer.get_name() != "headless":
		root.warp_mouse(_at)
	# Sent too, as what is dragged needs to know the button is held.
	var motion := InputEventMouseMotion.new()
	motion.relative = _at - from
	_send(motion)


# Presses or lets go a mouse button where the pointer is, and keeps which are held.
func _click(button: MouseButton, pressed: bool) -> void:
	var mask: int = MASKS[button]
	_held = ((_held | mask) if pressed else (_held & ~mask)) as MouseButtonMask
	var click := InputEventMouseButton.new()
	click.button_index = button
	click.pressed = pressed
	_send(click)


# Sends an event at the pointer as the mouse would, in the window's pixels.
func _send(event: InputEventMouse) -> void:
	event.device = DEVICE
	event.button_mask = _held
	event.position = get_tree().root.get_final_transform() * _place()
	event.global_position = event.position
	Input.parse_input_event(event)
