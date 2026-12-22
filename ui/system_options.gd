extends Control
## HoMM3's System Options, opened with Escape during a run. Left of it, in a
## box taller than wide, the run's Tavern's victory goal and how far along it is, when
## one was chosen. Over that, level
## with the window's top, the run's difficulty.

signal resumed
signal restart_requested
signal main_menu_requested

const OPTIONS := preload("res://ui/options.tscn")
const OPTIONS_SCRIPT := preload("res://ui/options.gd")
## Pixels between the quest's box and the window, and the box's size.
const QUEST_GAP := 12.0
const QUEST_SIZE := Vector2(210, 320)
## The difficulty's box, as wide as the quest's.
const DIFFICULTY_HEIGHT := 72.0

## The window itself.
var options: Control
## The run's Tavern goal; set before adding. Nothing shows without an active one.
var quest: VictoryGoal
## The quest's box left of the window, while there is one.
var quest_box: PanelContainer
## The run's difficulty ("Impossible+3"); set before adding. Nothing shows without it.
var difficulty := ""
## The difficulty's box, over the quest's place.
var difficulty_box: PanelContainer
## The message box asking to confirm, while it is up.
var _asking: HommDialog


# The Options window in run mode over a dim sheet, each way out asking first.
func _ready() -> void:
	theme = UIKit.theme()
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	UIKit.add_dim(self)
	options = OPTIONS.instantiate()
	options.in_run = true
	add_child(options)
	options.closed.connect(func() -> void: resumed.emit())
	options.restart_requested.connect(_ask.bind(UIText.t("Start this run again from the beginning?"),
			func() -> void: restart_requested.emit()))
	options.main_menu_requested.connect(_ask.bind(UIText.t("Leave this run and return to the main menu?"),
			func() -> void: main_menu_requested.emit()))
	options.quit_requested.connect(_ask.bind(GameText.line(GameText.GENERAL, "quit", "Leave the game?"),
			func() -> void: get_tree().quit()))
	_add_difficulty()
	_add_quest()


# The run's difficulty in a box left of the window, level with its top.
func _add_difficulty() -> void:
	if difficulty.is_empty():
		return
	difficulty_box = _side_box(-OPTIONS_SCRIPT.SIZE.y / 2.0, DIFFICULTY_HEIGHT)
	var lines := _side_lines(difficulty_box)
	_quest_line(lines, UIText.t("Difficulty"), &"HommHeading")
	_quest_line(lines, difficulty, &"")


# The Tavern's victory goal in a box left of the window, taller than wide: a heading,
# the goal's picture and name, how far along it is, what it asks, whether it
# wins instead of surviving or as well, and its reward.
func _add_quest() -> void:
	if quest == null or not quest.is_active():
		return
	quest_box = _side_box(-QUEST_SIZE.y / 2.0, QUEST_SIZE.y)
	var lines := _side_lines(quest_box)
	lines.add_theme_constant_override("separation", UIKit.size("separation") * 2)
	_quest_line(lines, UIText.t("Victory goal"), &"HommHeading")
	var icon_id: String = quest.goal.get("icon", "")
	if AssetDB.has_texture(icon_id):
		var icon := TextureRect.new()
		icon.texture = AssetDB.get_texture(icon_id)
		icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		lines.add_child(icon)
	_quest_line(lines, quest.goal["name"], &"HommHeading")
	_quest_line(lines, _progress(), &"")
	_quest_line(lines, TavernGoals.text(quest.goal), &"")
	_quest_line(lines, TavernGoals.mode_name(quest.goal["mode"]), &"")
	_quest_line(lines, TavernGoals.reward_text(quest.goal), &"HommHeading")


# A box left of the window, its top that far from the screen's middle.
func _side_box(top: float, height: float) -> PanelContainer:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", theme.get_stylebox("panel", "HommPanel"))
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.offset_right = -OPTIONS_SCRIPT.SIZE.x / 2.0 - QUEST_GAP
	box.offset_left = box.offset_right - QUEST_SIZE.x
	box.offset_top = top
	box.offset_bottom = top + height
	add_child(box)
	return box


# The column of lines in such a box.
func _side_lines(box: PanelContainer) -> VBoxContainer:
	var lines := VBoxContainer.new()
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(lines)
	return lines


# "640/2500", "Not yet" or "Met".
func _progress() -> String:
	if quest.is_met:
		return UIText.t("Met")
	if quest.count() <= 1:
		return UIText.t("Not yet")
	return "%d/%d" % [mini(quest.progress, quest.count()), quest.count()]


# One centred, wrapped line of a side box; nothing for no text.
func _quest_line(lines: VBoxContainer, text: String, variation: StringName) -> void:
	if text.is_empty():
		return
	var line := Label.new()
	line.text = text
	line.theme_type_variation = variation
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.custom_minimum_size.x = QUEST_SIZE.x - 24.0
	lines.add_child(line)


# Escape is also "ui_cancel", which the window handles itself.
func _unhandled_input(event: InputEvent) -> void:
	if is_instance_valid(_asking):
		return
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		resumed.emit()


# A run that is left is lost, so ask first.
func _ask(question: String, action: Callable) -> void:
	_asking = HommDialog.new("", question)
	_asking.confirmed.connect(action)
	add_child(_asking)
