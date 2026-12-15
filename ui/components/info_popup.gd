class_name InfoPopup
extends CanvasLayer
## HoMM3's right-click information: up while the "info" action is held, gone on
## release. The action is the right mouse button, and a key and a gamepad button
## for whatever has the focus.

const GROUP := &"homm_info_popup"
const PAUSE_SOURCE := "info_popup"
## Above every screen, the run's own layer included.
const LAYER := 50
## Kept free between a card and the screen's edges.
const MARGIN := 8.0
## On a control with a card: what makes it, and whether it pauses the game.
const CONTENT_META := &"info_content"
const PAUSES_META := &"info_pauses"

var _source: Node
var _pauses := false


## content() makes what is shown, or returns null for nothing to say. What is
## inside control stops taking the mouse, so all of it can be clicked.
static func attach(control: Control, content: Callable, pause_game := false) -> void:
	if control.mouse_filter == Control.MOUSE_FILTER_IGNORE:
		control.mouse_filter = Control.MOUSE_FILTER_STOP
	_let_through(control)
	control.set_meta(CONTENT_META, content)
	control.set_meta(PAUSES_META, pause_game)
	control.gui_input.connect(func(event: InputEvent) -> void:
		if not event.is_action_pressed("info"):
			return
		var shown: Control = content.call()
		if shown != null:
			control.accept_event()
			InfoPopup.open(control, shown, pause_game))


## Shows content until "info" is released or source leaves the screen.
## pause_game stops the game meanwhile, for use during a run.
static func open(source: Node, content: Control, pause_game := false) -> InfoPopup:
	var tree := source.get_tree()
	tree.call_group(GROUP, "close")
	var popup := InfoPopup.new()
	popup._source = source
	popup._pauses = pause_game
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(content)
	content.resized.connect(popup._fit.bind(center, content))
	center.resized.connect(popup._fit.bind(center, content))
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_let_through(content)
	popup.add_child(center)
	tree.root.add_child(popup)
	if pause_game:
		GameClock.pause(PAUSE_SOURCE)
	return popup


## Shows the card of whatever under root lies at a point on the screen and has
## one (attach), the topmost first; null with none there. For what a window in
## front keeps the mouse from: the HUD under a level-up or a chest.
static func open_under(root: Node, at: Vector2) -> InfoPopup:
	var controls := root.find_children("*", "Control", true, false)
	controls.reverse()
	for control: Control in controls:
		if not control.has_meta(CONTENT_META) or not control.is_visible_in_tree() \
				or not control.get_global_rect().has_point(at):
			continue
		var shown: Control = (control.get_meta(CONTENT_META) as Callable).call()
		if shown != null:
			return open(control, shown, control.get_meta(PAUSES_META, false))
	return null


# Keeps all of what is shown on the screen: a card, or cards side by side, too
# large for it are drawn smaller, in the middle.
func _fit(center: Control, content: Control) -> void:
	if not content.is_inside_tree():
		return
	var view := content.get_viewport_rect().size
	var room := view - Vector2.ONE * MARGIN * 2.0
	var shrunk := minf(1.0, minf(room.x / maxf(content.size.x, 1.0), room.y / maxf(content.size.y, 1.0)))
	center.scale = Vector2.ONE * shrunk
	center.position = ((view - center.size * shrunk) / 2.0).round()


# Lets the mouse pass through every control under parent.
static func _let_through(parent: Node) -> void:
	for child in parent.get_children():
		if child is Control:
			child.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_let_through(child)


func _init() -> void:
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(GROUP)


## Takes the card down, letting the game run again if it paused it.
func close() -> void:
	if is_queued_for_deletion():
		return
	if _pauses:
		GameClock.resume(PAUSE_SOURCE)
	queue_free()


# Closes once what it is about has left the screen.
func _process(_delta: float) -> void:
	if not is_instance_valid(_source) or not _source.is_inside_tree():
		close()


# Closes on the info release (or any other press), and keeps presses from
# reaching what lies under it.
func _input(event: InputEvent) -> void:
	if is_queued_for_deletion() or event is InputEventMouseMotion or event is InputEventJoypadMotion:
		return
	if event.is_action_released("info"):
		close()
	elif event.is_pressed() and not event.is_echo() and not event.is_action("info"):
		# Anything else also closes, in case the release was missed.
		close()
	# The release of a mouse button must still reach what was clicked.
	if event is not InputEventMouseButton or event.is_pressed():
		get_viewport().set_input_as_handled()


# Closes when the window loses focus, as the release would be missed.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		close()
