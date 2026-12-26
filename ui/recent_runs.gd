extends Control
## The last runs, newest first (SaveData.recent_runs), opened from the High
## Scores: one button each, which shows that run's Defeat or Victory screen
## again, with its Statistics graphs. Frees itself when closed and returns the
## focus.

signal closed

const DEFEAT := preload("res://ui/defeat_screen.tscn")
const VICTORY := preload("res://ui/victory_screen.tscn")
## The runs shown at once; more scroll, so the window fits the screen.
const ROWS := 10
## The room a run's line keeps free at each side of its button.
const LINE_ROOM := 20.0

## For tests: one button per run, newest first.
var run_buttons: Array[HommButton] = []
var back_button := HommButton.new("Back", UIText.t("Return to the high scores"))
## The run's screen while open, else null.
var review: Control

var _runs: Array = []
var _previous_focus: Control


# The list of runs, newest first, each a button to its end screen.
func _init() -> void:
	_runs = SaveData.recent_runs()
	var center := UIKit.center_window(self)
	var window := HommWindow.new(UIText.t("Recent Runs"))
	center.add_child(window)
	if _runs.is_empty():
		var none := Label.new()
		none.text = UIText.t("No runs yet")
		none.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		window.add_content(none)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", UIKit.size("separation"))
	for i in _runs.size():
		var button := HommButton.new(line(_runs[i]), UIText.t("See how this run went"))
		button.custom_minimum_size.x = UIKit.size("dialog_width")
		button.pressed.connect(open_run.bind(i))
		list.add_child(button)
		run_buttons.append(button)
	if _runs.size() > ROWS:
		var scroll := ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
		scroll.follow_focus = true
		scroll.custom_minimum_size.y = ROWS * UIKit.size("button_height") + (ROWS - 1) * UIKit.size("separation")
		# The buttons stand clear of the scroll bar.
		var room := MarginContainer.new()
		room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		room.add_theme_constant_override("margin_right", UIKit.size("separation"))
		room.add_child(list)
		scroll.add_child(room)
		window.add_content(scroll)
	elif not _runs.is_empty():
		window.add_content(list)
	back_button.pressed.connect(close)
	window.add_content(back_button)


# Links the buttons top to bottom for keys and gamepads, and starts on the newest.
func _ready() -> void:
	_previous_focus = get_viewport().gui_get_focus_owner()
	var buttons: Array[HommButton] = run_buttons.duplicate()
	buttons.append(back_button)
	for i in buttons.size():
		var button := buttons[i]
		button.focus_neighbor_top = button.get_path_to(buttons[maxi(i - 1, 0)])
		button.focus_neighbor_bottom = button.get_path_to(buttons[mini(i + 1, buttons.size() - 1)])
	buttons[0].grab_focus()
	# The longest line sets every button's width, so none fills its button edge to edge.
	var widest := float(UIKit.size("dialog_width"))
	for button in run_buttons:
		var wide := button.get_theme_font(&"font").get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
				button.get_theme_font_size(&"font_size")).x
		widest = maxf(widest, wide + 2.0 * LINE_ROOM)
	for button in run_buttons:
		button.custom_minimum_size.x = ceilf(widest)


## "Sandro: Defeat on Day 24, level 10, Normal", or with a Secondary Hero
## "Sandro with Gunnar: ...". A run left from System Options reads "Quit" or "Restarted".
## A run from before records_from ends with its game version: " (0.5.17)", or
## " (an older game)" when its log is too old to say.
static func line(run: Dictionary) -> String:
	var hero: Dictionary = HeroData.find(str(run.get("hero", "")))
	var ending := "Victory" if run.get("victory", false) else ("Retreat" if run.get("retreat", false) else "Defeat")
	if run.has("left"):
		ending = "Restarted" if run["left"] == "restart" else "Quit"
	var who := str(hero.get("name", str(run.get("hero", "")).capitalize()))
	var secondary := str(run.get("secondary_hero", ""))
	if not secondary.is_empty():
		who = UIText.t("%s with %s") % [who, HeroData.find(secondary).get("name", secondary.capitalize())]
	var text := UIText.t("%s: %s on Day %d, level %d") % [who, ending,
			int(run.get("days", 0)), int(run.get("level", 0))]
	if not str(run.get("difficulty", "")).is_empty():
		text += ", " + str(run["difficulty"])
	var log: Variant = run.get("log")
	var version := str(log.get("game_version", "")) if log is Dictionary else ""
	if not SaveData.is_record(version):
		text += " (%s)" % (version if not version.is_empty() else UIText.t("an older game"))
	return text


## The run's Defeat or Victory screen, over this list.
func open_run(index: int) -> Control:
	if review != null or index < 0 or index >= _runs.size():
		return review
	var run: Dictionary = _runs[index]
	review = (VICTORY if run.get("victory", false) else DEFEAT).instantiate()
	review.stats = run
	review.review = true
	review.closed.connect(func() -> void:
		review.queue_free()
		review = null
		run_buttons[index].grab_focus())
	add_child(review)
	return review


# Escape closes the list (not while a run's screen is open over it).
func _unhandled_input(event: InputEvent) -> void:
	if review == null and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


## Closes the list and gives the focus back.
func close() -> void:
	if is_queued_for_deletion():
		return
	closed.emit()
	queue_free()
	if is_instance_valid(_previous_focus) and _previous_focus.is_inside_tree():
		_previous_focus.grab_focus()
