extends Control
## Asks for the HoMM3 install and runs the importer. Skipping a first import
## leads to a menu that only offers to import; skipping an update keeps the old art.
## Once the import runs, Continue leaves it running and goes to the menu.

signal closed

const HERO_SELECT := preload("res://ui/hero_select.gd")
const WINDOW_TITLE := "Locate your Heroes of Might and Magic III installation"

## Set before the screen enters the tree. It outlives the screen.
var importer: BackgroundImport
## Shown in place of the usual first line, as after a failed import.
var message := ""
var _python: Array = []
var _path := LineEdit.new()
var _status := Label.new()
var _browse := HommButton.new("Browse", UIText.t("Pick the folder"))
var _import := HommButton.new("Import", UIText.t("Convert the game's art, sound and music"))
var _skip := HommButton.new("Skip", UIText.t("Go to the main menu"))


# Builds the window, finds Python and a HoMM3 install, and says what to do next.
func _ready() -> void:
	theme = UIKit.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()
	if GameFolder.is_installed():
		GameUpdates.start_worked()
	importer.progressed.connect(_show_progress)
	importer.finished.connect(_show_result)
	importer.failed.connect(_show_error)
	_python = ImporterRunner.find_python()
	if _python.is_empty():
		_status.text = _no_python_text()
		_skip.grab_focus()
		return
	_path.text = _suggested()
	if not message.is_empty():
		_status.text = message
		_import.grab_focus()
	elif _path.text.is_empty():
		_status.text = UIText.t("Choose the folder of your Heroes III Complete install.")
		_path.grab_focus()
	else:
		_status.text = UIText.t("Found an install. Your game files are only read, never changed.")
		_import.grab_focus()


# The importer's progress, in the status line.
func _show_progress(state: Dictionary) -> void:
	_status.text = UIText.t("Importing %d of %d: %s") % [state["done"], state["total"], state["current"]]


# Why the import failed; the buttons work again.
func _show_error(error: String) -> void:
	_set_busy(false)
	_status.text = UIText.t("Import failed: %s") % error


# The window: the folder line with Browse, the status line, Import and Skip.
func _build() -> void:
	HERO_SELECT.add_border(self)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var window := HommWindow.new(UIText.t(WINDOW_TITLE))
	center.add_child(window)

	var row := HBoxContainer.new()
	_path.placeholder_text = UIText.t("Folder containing Heroes3.exe")
	_path.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_browse.custom_minimum_size.x /= 2.0
	row.add_child(_path)
	row.add_child(_browse)
	window.add_content(row)

	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.custom_minimum_size = Vector2(UIKit.size("dialog_width"), UIKit.size("button_height") * 2)
	window.add_content(_status)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_child(_import)
	buttons.add_child(_skip)
	window.add_content(buttons)
	add_child(StatusBar.new())

	_browse.visible = DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE)
	_browse.pressed.connect(_choose_folder)
	_import.pressed.connect(_start)
	# Enter in the folder line imports, as the Import button does.
	_path.text_submitted.connect(func(_text: String) -> void: _start())
	_skip.pressed.connect(func() -> void: closed.emit())


# The system's folder picker; the HoMM3 folder round the one picked is taken.
func _choose_folder() -> void:
	DisplayServer.file_dialog_show(UIText.t(WINDOW_TITLE), _path.text, "", false,
			DisplayServer.FILE_DIALOG_MODE_OPEN_DIR, PackedStringArray(),
			func(picked: bool, paths: PackedStringArray, _filter: int) -> void:
				if picked and not paths.is_empty() and is_inside_tree():
					_path.text = _shown(_homm_for(paths[0]))
					_import.grab_focus())


# The HoMM3 folder that is this folder or holds it (as its Data folder, or this
# game's install inside it), else the folder as given.
func _homm_for(folder: String) -> String:
	var homm := GameFolder.homm_above(folder)
	return homm if not homm.is_empty() else GameFolder.clean(folder)


# Folders are shown the Windows way.
func _shown(folder: String) -> String:
	return folder.replace("/", "\\") if OS.get_name() == "Windows" else folder


# What to say when no Python could be started. Import tries again.
func _no_python_text() -> String:
	if FileAccess.file_exists(ImporterRunner.BUNDLED_PYTHON):
		var folder := ProjectSettings.globalize_path(GameFolder.path(ImporterRunner.USER_PYTHON)).replace("/", "\\")
		return UIText.t("The game's own Python could not be started (in %s). Antivirus may be holding it back: press Import to try again.") % folder
	return UIText.t("Python 3.8 or newer was not found. Install it, then press Import, or skip.")


# The folder to import from: the last import's while it is still there, else the
# one around a game installed inside HoMM3, else one the importer finds.
func _suggested() -> String:
	var previous: String = AssetDB.import_report().get("game_dir", "")
	if not previous.is_empty() and DirAccess.dir_exists_absolute(previous):
		return previous
	var around := GameFolder.homm_around()
	return around if not around.is_empty() else ImporterRunner.detect(_python)


# Checks for Python and the folder, then starts the import.
func _start() -> void:
	if _python.is_empty():
		_python = ImporterRunner.find_python()
		if _python.is_empty():
			_status.text = _no_python_text()
			return
		if _path.text.strip_edges().is_empty():
			_path.text = _suggested()
	var folder := _homm_for(_path.text)
	if folder.is_empty() or not DirAccess.dir_exists_absolute(folder):
		_status.text = UIText.t("That folder does not exist.")
		return
	_path.text = _shown(folder)
	if not importer.start(_python, folder):
		_status.text = UIText.t("The importer could not be started.")
		return
	_set_busy(true)
	_status.text = UIText.t("Starting the importer...")


# While importing: nothing to change, and Skip becomes Continue.
func _set_busy(busy: bool) -> void:
	_path.editable = not busy
	_browse.set_enabled(not busy)
	_import.set_enabled(not busy)
	_skip.text = "Continue" if busy else "Skip"
	_skip.hint = UIText.t("Go to the main menu while the import goes on") if busy else UIText.t("Go to the main menu")
	if busy:
		_skip.grab_focus()
	else:
		_import.grab_focus()


# The importer has already dropped the old art (BackgroundImport).
func _show_result() -> void:
	var report := AssetDB.import_report()
	var lines: PackedStringArray = [UIText.t("Imported %d assets.") % report.get("imported", 0)]
	var missing: Array = report.get("missing", [])
	if not missing.is_empty():
		lines.append(UIText.t("%d could not be imported; see import_report.json.") % missing.size())
	lines.append_array(PackedStringArray(report.get("notes", [])))
	_status.text = "\n".join(lines)
	_path.editable = false
	_browse.set_enabled(false)
	_import.set_enabled(false)
	_skip.text = "Continue"
	_skip.hint = UIText.t("Go to the main menu")
	_skip.grab_focus()
	# The button already had focus, so the bar wouldn't pick up the new hint.
	get_tree().call_group(StatusBar.GROUP, "show_hint", _skip.hint, _skip)
