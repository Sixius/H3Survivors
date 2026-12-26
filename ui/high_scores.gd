extends CenterContainer
## HoMM3's high score screen with the best runs from SaveData, shown over the
## main menu. Recent Runs lists the last runs, each with its stats and graphs.

signal closed

const ART := "ui/high_scores"
const SIZE := Vector2(800, 600)
## Left edge and width of each column on the art.
const COLUMNS := {
	"Rank": [88, 58], "Hero": [163, 122], "Result": [301, 211], "Days": [531, 52], "Slain": [601, 52],
}
const HEADINGS_TOP := 14.0
const ROWS_TOP := 52.0
const ROW_STEP := 50.0
const ROW_HEIGHT := 26.0
## The art's rows.
const ROWS := 11
## The letterings of a column too long for the high scores' own, the first that
## fits, and the room a smaller one keeps free at each side of its box (the
## high scores' own may fill it, as Crag Hack's name does).
const SMALLER: Array[StringName] = [&"", &"HommOutlinedLabel"]
const CELL_MARGIN := 1.0
const PORTRAIT := Vector2(670, 46)
const PORTRAIT_SIZE := Vector2(40, 40)
## The Hero's and the Secondary Hero's portraits, from PORTRAIT moved by PAIR_OFFSET.
const PAIR_SIZE := Vector2(29, 32)
const PAIR_OFFSET := Vector2(-13, 4)
const PAIR_GAP := 3.0
const EXIT := Rect2(726, 345, 42, 200)
const RECENT_RUNS := preload("res://ui/recent_runs.gd")
## Where a row can be clicked to see its run again: left edge, width, and above
## and below the row's top.
const ROW_SPOT := [80.0, 640.0, -8.0, 36.0]
## The empty black panel at the top left, a button standing on end there as
## HoMM3's are.
const RECENT := Rect2(30, 112, 42, 203)
## The black panel under it.
const EXPORT := Rect2(30, 345, 42, 200)
## The art's panel above EXIT, where HoMM3's Reset stood: a button's face with no
## text fills it, as no button of this game goes there.
const SPARE := Rect2(726, 112, 42, 203)

## What each row says, for tests.
var rows: Array = []
## For tests: row index -> its spot, for rows that kept their run (SaveData's
## "review", since save version 23).
var row_spots: Dictionary = {}
## A row's run screen while open, else null.
var review: Control
var back_button: HommButton
var recent_button: HommButton
## The Recent Runs list while open, else null.
var recent_runs: Control
var export_button: HommButton
## Says where the export went, while open, else null.
var export_notice: Control
## In the export notice when the file was written: opens its folder.
var open_folder_button: HommButton


# The headings, a row per best run with its portraits, and the buttons standing
# on end.
func _ready() -> void:
	theme = UIKit.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var window := ArtWindow.new(ART, SIZE)
	add_child(window)
	for heading: String in COLUMNS:
		window.label(Rect2(COLUMNS[heading][0], HEADINGS_TOP, COLUMNS[heading][1], ROW_HEIGHT), heading,
				&"HommHeading")

	var scores := SaveData.high_scores()
	if scores.is_empty():
		window.label(Rect2(COLUMNS["Result"][0], ROWS_TOP, COLUMNS["Result"][1], ROW_HEIGHT), UIText.t("No runs yet"),
				&"HommHighScore")
	var columns := {}
	for i in mini(scores.size(), ROWS):
		var entry: Dictionary = scores[i]
		# Entries from before Victory existed have no such field.
		var cells := {"Rank": rank(entry, i), "Hero": str(entry["hero"]).capitalize(),
				"Result": _result(entry),
				"Days": str(int(entry["days"])), "Slain": str(int(entry["creatures_defeated"]))}
		var top := ROWS_TOP + i * ROW_STEP
		for heading: String in COLUMNS:
			var cell := window.label(Rect2(COLUMNS[heading][0], top, COLUMNS[heading][1], ROW_HEIGHT),
					cells[heading], &"HommHighScore")
			if not columns.has(heading):
				columns[heading] = []
			columns[heading].append(cell)
		# With a Secondary Hero, both portraits side by side, narrower.
		var secondary := str(entry.get("secondary_hero", ""))
		cells["Secondary"] = hero_name(secondary)
		var at := Vector2(PORTRAIT.x, PORTRAIT.y + i * ROW_STEP)
		if secondary.is_empty():
			_portrait(window, str(entry["hero"]), Rect2(at, PORTRAIT_SIZE))
		else:
			_portrait(window, str(entry["hero"]), Rect2(at + PAIR_OFFSET, PAIR_SIZE))
			_portrait(window, secondary, Rect2(at + PAIR_OFFSET + Vector2(PAIR_SIZE.x + PAIR_GAP, 0), PAIR_SIZE))
		rows.append(cells)
		var kept: Variant = entry.get("review")
		if kept is Dictionary and not (kept as Dictionary).is_empty():
			row_spots[i] = window.hotspot(Rect2(ROW_SPOT[0], top + ROW_SPOT[2], ROW_SPOT[1], ROW_SPOT[3]),
					UIText.t("See how this run went"), open_review.bind(kept, i))

	for heading: String in columns:
		_fit_column(columns[heading])

	back_button = window.image_button(ART + "/exit", "Back", EXIT, UIText.t("Return to the main menu"))
	back_button.pressed.connect(func() -> void: closed.emit())
	recent_button = HommButton.new(UIText.t("Recent Runs"), UIText.t("The last runs, with their stats and graphs"))
	recent_button.size = Vector2(RECENT.size.y, RECENT.size.x)
	recent_button.position = Vector2(RECENT.position.x, RECENT.end.y)
	recent_button.rotation = -PI / 2.0
	recent_button.pressed.connect(open_recent_runs)
	window.add_child(recent_button)
	export_button = HommButton.new(UIText.t("Export Runs"), UIText.t("Save these runs' data to a file"))
	export_button.size = Vector2(EXPORT.size.y, EXPORT.size.x)
	export_button.position = Vector2(EXPORT.position.x, EXPORT.end.y)
	export_button.rotation = -PI / 2.0
	export_button.pressed.connect(func() -> void:
		var file_path := export_runs()
		if not file_path.is_empty() and DisplayServer.get_name() != "headless":
			OS.shell_show_in_file_manager(ProjectSettings.globalize_path(file_path)))
	window.add_child(export_button)
	var spare := HommButton.new()
	spare.size = Vector2(SPARE.size.y, SPARE.size.x)
	spare.position = Vector2(SPARE.position.x, SPARE.end.y)
	spare.rotation = -PI / 2.0
	spare.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spare.focus_mode = Control.FOCUS_NONE
	window.add_child(spare)
	back_button.grab_focus()


## A row's run's Defeat or Victory screen (its review), over this screen.
func open_review(kept: Dictionary, index := -1) -> Control:
	if review != null:
		return review
	review = (RECENT_RUNS.VICTORY if kept.get("victory", false) else RECENT_RUNS.DEFEAT).instantiate()
	review.stats = SaveData.whole_numbers(kept)
	review.review = true
	review.top_level = true
	review.closed.connect(func() -> void:
		review.queue_free()
		review = null
		if row_spots.has(index):
			row_spots[index].grab_focus())
	add_child(review)
	review.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return review


## The last runs, over this screen.
func open_recent_runs() -> Control:
	if recent_runs == null:
		recent_runs = RECENT_RUNS.new()
		# Over the whole screen, not laid out by this container.
		recent_runs.top_level = true
		recent_runs.closed.connect(func() -> void: recent_runs = null)
		add_child(recent_runs)
		recent_runs.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return recent_runs


## Writes the runs to a file (RunExport) and says where it went. Returns the
## file's path, or "" when it couldn't be written.
func export_runs() -> String:
	var file_path := RunExport.write()
	if export_notice != null:
		export_notice.queue_free()
	export_notice = Control.new()
	export_notice.top_level = true
	add_child(export_notice)
	export_notice.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var window := HommWindow.new(UIText.t("Export Runs"))
	UIKit.center_window(export_notice).add_child(window)
	var text := Label.new()
	text.text = UIText.t("The runs could not be written.") if file_path.is_empty() \
			else _written(RunExport.written_runs) + "\n" + path_lines(ProjectSettings.globalize_path(file_path),
			UIKit.size("dialog_width"))
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	text.custom_minimum_size.x = UIKit.size("dialog_width")
	window.add_content(text)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", UIKit.size("separation") * 4)
	window.add_content(buttons)
	# Opens the folder with the file picked out.
	if not file_path.is_empty():
		open_folder_button = HommButton.new(UIText.t("Open folder"), UIText.t("Show the file in its folder"))
		open_folder_button.pressed.connect(func() -> void:
			OS.shell_show_in_file_manager(ProjectSettings.globalize_path(file_path)))
		buttons.add_child(open_folder_button)
	var ok := HommButton.new("OK", UIText.t("Return to the high scores"))
	ok.pressed.connect(_close_export_notice)
	buttons.add_child(ok)
	ok.grab_focus.call_deferred()
	return file_path


# The export notice's first line. The high scores go into every file.
static func _written(runs: int) -> String:
	if runs == 0:
		return UIText.t("No new runs. The high scores were written to")
	return UIText.t("1 run written to") if runs == 1 else UIText.t("%d runs written to") % runs


## A file's path in lines no wider than width, broken only between folders, the
## file's name on a line of its own.
static func path_lines(path: String, width: float) -> String:
	var font := UIKit.theme().get_font("font", "Label")
	var font_size := UIKit.theme().get_font_size("font_size", "Label")
	var lines: Array[String] = [""]
	var parts := path.replace("\\", "/").split("/")
	for i in parts.size() - 1:
		var part := parts[i] + "/"
		if not lines[-1].is_empty() \
				and font.get_string_size(lines[-1] + part, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > width:
			lines.append("")
		lines[-1] += part
	lines.append(parts[-1])
	return "\n".join(lines)


# Closes the export notice; the Export button takes the keyboard again.
func _close_export_notice() -> void:
	if export_notice != null:
		export_notice.queue_free()
		export_notice = null
		export_button.grab_focus()


## A Hero's name from heroes.json, "" for none.
static func hero_name(hero_id: String) -> String:
	if hero_id.is_empty():
		return ""
	return str(HeroData.find(hero_id).get("name", hero_id.capitalize()))


# A Hero's portrait in that rect, named on hover.
func _portrait(window: Control, hero_id: String, rect: Rect2) -> void:
	var portrait := "hero/%s/portrait" % hero_id
	if not AssetDB.has_texture(portrait):
		return
	var picture := TextureRect.new()
	picture.texture = AssetDB.get_texture(portrait)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.position = rect.position
	picture.size = rect.size
	picture.tooltip_text = hero_name(hero_id)
	window.add_child(picture)


# A column whose longest text is wider than its box is written smaller, all of it,
# so no cell is cut and the column stays even.
static func _fit_column(cells: Array) -> void:
	var margin := 0.0
	for smaller in SMALLER:
		if cells.all(_fits.bind(margin)):
			return
		margin = CELL_MARGIN
		for cell: Label in cells:
			cell.theme_type_variation = smaller


# Whether a cell's text fits its box with margin free at each side.
static func _fits(cell: Label, margin: float) -> bool:
	var wide := cell.get_theme_font(&"font").get_string_size(cell.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			cell.get_theme_font_size(&"font_size")).x
	return wide <= cell.size.x - 2.0 * margin


# Its place for a record; an older game's run shows that game's version in its
# place (or "Old" with none), as records count from balance.json's records_from.
static func rank(entry: Dictionary, index: int) -> String:
	var version := str(entry.get("game_version", ""))
	if SaveData.is_record(version):
		return str(index + 1)
	return version if not version.is_empty() else UIText.t("Old")


# "Victory", with the Tavern's goal: "Victory: Slayer", and on an Impossible+
# tier the tier after it: "Victory +3".
static func _result(entry: Dictionary) -> String:
	var result := "Victory" if entry.get("victory", false) else "Defeat"
	if entry.get("retreat", false):
		result = "Retreat"
	# A goal not met is named on a Defeat only: "Victory: Slayer" says it was.
	var review: Variant = entry.get("review")
	var goal: Variant = review.get("goal") if review is Dictionary else null
	var missed: bool = goal is Dictionary and not goal.get("met", true) and result != "Defeat"
	if not missed and not str(entry.get("goal", "")).is_empty():
		result = "%s: %s" % [result, entry["goal"]]
	var difficulty := str(entry.get("difficulty", ""))
	var plus := difficulty.find("+")
	return result if plus < 0 else "%s %s" % [result, difficulty.substr(plus)]


# Escape closes the export notice first, then the screen; Recent Runs handles
# its own.
func _unhandled_input(event: InputEvent) -> void:
	if recent_runs != null or review != null:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if export_notice != null:
			_close_export_notice()
			return
		closed.emit()
