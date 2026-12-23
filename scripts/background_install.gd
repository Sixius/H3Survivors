class_name BackgroundInstall
extends CanvasLayer
## Installs the game while the player goes on: GameFolder.begin_install() at
## once, then the .exe is copied on a thread. A small line under the import's at
## the top right says how far it is, then that it is done, until the next screen.
## Quitting waits for the copy, so the installed .exe is never left half-written.

## 0.0 to 1.0 while copying.
signal progressed(done: float)
signal finished
signal failed(error: String)

## False while a screen shows the progress itself, as the install window does.
var show_progress := true:
	set(value):
		show_progress = value
		_label.visible = value and not _label.text.is_empty()

var folder := ""
var _desktop_shortcut := false
var _thread: Thread
## Written by the copying thread, read here.
var _done := 0.0
var _result := ""
var _copying := false
## The install's marker as it was, put back when the copy fails, so it never
## names a version its .exe isn't.
var _marker := ""
var _label := Label.new()


func _ready() -> void:
	layer = 50
	_label.theme = UIKit.theme()
	_label.theme_type_variation = &"HommOutlinedLabel"
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.hide()
	add_child(_label)


## Starts installing into the folder, carrying the save, settings and imported
## art over from carry_from (an earlier install) when given; a new install keeps
## its saves outside its folder when saves_outside is true. Returns "" or what
## went wrong; then nothing has started.
func start(into: String, desktop_shortcut: bool, carry_from := "", saves_outside := false) -> String:
	if is_running():
		return UIText.t("Already installing.")
	var marker_path := GameFolder.clean(into).path_join(GameFolder.MARKER)
	_marker = FileAccess.get_file_as_string(marker_path) if FileAccess.file_exists(marker_path) else ""
	var why := GameFolder.begin_install(into, carry_from, saves_outside)
	if not why.is_empty():
		return why
	folder = GameFolder.clean(into)
	_desktop_shortcut = desktop_shortcut
	# From here on this session's save, settings and imported art are in the new folder.
	SaveData.path = GameFolder.save_path(SaveData.SAVE_FILE)
	SaveData.settings_path = GameFolder.save_path("settings.json")
	# The install's own save and settings (an update's, or those carried over).
	SaveData.load_save()
	AssetDB.refresh_roots()
	AudioDB.refresh_roots()
	_done = 0.0
	_result = ""
	_label.text = ""
	_copying = true
	_thread = Thread.new()
	_thread.start(_copy)
	return ""


## True from start() until the copy has finished (or failed) and been seen to.
func is_running() -> bool:
	return _thread != null


## Called by each new screen: the "Installed" line goes once it has been seen.
func screen_changed() -> void:
	if not is_running():
		_label.text = ""
		_label.hide()


# Runs on the thread: copies the game's .exe, reporting progress into _done.
func _copy() -> void:
	_result = GameFolder.copy_game(folder, func(done: float) -> void: _done = done)
	_copying = false


# Shows the copy's progress; once the thread is done, waits for it, finishes
# the install (or reports why it failed) and says so.
func _process(_delta: float) -> void:
	if _label.visible:
		BackgroundImport.place_line(_label, 1)
	if _thread == null:
		return
	if _copying:
		_label.text = "Installing: %d%%" % int(_done * 100.0)
		_label.visible = show_progress
		progressed.emit(_done)
		return
	_wrap_up()
	if not _result.is_empty():
		_label.text = UIText.t("Install failed: %s") % _result
		_label.visible = show_progress
		failed.emit(_result)
		return
	_label.text = UIText.t("Installed in %s") % folder.replace("/", "\\")
	_label.visible = show_progress
	finished.emit()


# Waits for the copy, then finishes the install, or puts the marker back when the
# copy failed.
func _wrap_up() -> void:
	_thread.wait_to_finish()
	_thread = null
	if _result.is_empty():
		GameFolder.finish_install(folder, _desktop_shortcut)
		# This same build is up and running, so there is no need to go back.
		GameFolder.remove_replaced(folder)
	elif not _marker.is_empty():
		var marker := FileAccess.open(folder.path_join(GameFolder.MARKER), FileAccess.WRITE)
		if marker != null:
			marker.store_string(_marker)
			marker.close()


# Quitting waits for the copy, so the installed .exe is never left half written,
# nor the install without its shortcut and its place in the records.
func _exit_tree() -> void:
	if _thread != null:
		_wrap_up()
