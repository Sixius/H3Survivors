extends Control
## Finishes an update (GameUpdates.FINISH_ARG): this newly downloaded build
## waits for the game that downloaded it to close, installs itself over that
## install as the install screen would (GameFolder.begin_install, copy_game on
## a thread, finish_install), then starts the updated game and closes once that
## has come up (GameUpdates.start_awaited). When it closes before, OK goes back to
## the version replaced (GameFolder.go_back). When something else goes wrong it
## says what, and OK starts the install's game as it is, or the game that asked
## for it (return_to: the playtest handing over).

## The install to update and the process id of the game to wait for (0: none).
var folder := ""
var wait_for := 0
## The .exe to start again when the update fails; "" starts the install's own.
var return_to := ""

var _label := Label.new()
var _waited := 0.0
var _thread: Thread
## Written by the copying thread, read here.
var _done := 0.0
var _result := ""
var _copying := false
var _failed := false
## The updated game's process id while its first start is awaited; -1 before,
## 0 when Windows didn't start it.
var _started := -1
## The install's marker as it was, put back when the copy fails, so it never
## names a version its .exe isn't.
var _marker := ""


func _ready() -> void:
	load("res://ui/hero_select.gd").add_backdrop(self)
	var center := UIKit.center_window(self)
	var window := HommWindow.new(UIText.t("Updating H3 Survivors"))
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.custom_minimum_size.x = UIKit.size("dialog_width")
	_label.text = UIText.t("Waiting for the old version to close...")
	window.add_content(_label)
	center.add_child(window)


# One step at a time: wait for the old game to close, copy, start the new one, and
# wait until that has come up.
func _process(delta: float) -> void:
	if _failed:
		return
	if _started >= 0:
		_await_start()
		return
	if _thread != null:
		_copy_progress()
		return
	# The old game first closes, so its .exe can be replaced and its save is left alone.
	if (wait_for > 0 and SaveData.process_running(wait_for)) or GameFolder.exe_in_use(folder):
		_waited += delta
		if _waited > float(JsonFile.cached_field(UpdateCheck.PATH, "finish_wait_sec")):
			_fail(UIText.t("The old version is still running. Close it, then start the game again."))
		return
	_marker = FileAccess.get_file_as_string(GameFolder.clean(folder).path_join(GameFolder.MARKER))
	var why := GameFolder.begin_install(folder)
	if not why.is_empty():
		_fail(why)
		return
	_label.text = UIText.t("Installing version %s...") % GameUpdates.this_version()
	_copying = true
	_thread = Thread.new()
	_thread.start(_copy)


# Runs on the thread.
func _copy() -> void:
	_result = GameFolder.copy_game(folder, func(done: float) -> void: _done = done)
	_copying = false


# While the copy runs, how far it is; once done, the updated game starts.
func _copy_progress() -> void:
	if _copying:
		_label.text = UIText.t("Installing version %s: %d%%") % [GameUpdates.this_version(), int(_done * 100.0)]
		return
	_thread.wait_to_finish()
	_thread = null
	if not _result.is_empty():
		_put_marker_back()
		_fail(_result)
		return
	GameFolder.finish_install(folder, false)
	_start_updated()


# After a failed copy.
func _put_marker_back() -> void:
	if _marker.is_empty():
		return
	var marker := FileAccess.open(GameFolder.clean(folder).path_join(GameFolder.MARKER), FileAccess.WRITE)
	if marker != null:
		marker.store_string(_marker)


# Starts the updated game and waits for it to come up; with no replaced version
# to go back to, closes at once.
func _start_updated() -> void:
	var exe := GameFolder.clean(folder).path_join(GameFolder.EXE_NAME)
	if not FileAccess.file_exists(exe + GameFolder.REPLACED_SUFFIX) or not GameUpdates.expect_start(folder):
		_start_installed()
		return
	_label.text = UIText.t("Starting version %s...") % GameUpdates.this_version()
	_started = maxi(OS.create_process(exe, PackedStringArray()), 0)


# Closes once the updated game has come up; offers to go back when it has closed
# before that. However long it takes, as it may be slow or show a message first.
func _await_start() -> void:
	# Asked first: a game that came up and was closed at once has worked.
	var running := _started > 0 and OS.is_process_running(_started)
	if not GameUpdates.start_awaited(folder):
		get_tree().quit()
	elif not running:
		_offer_way_back()


# The updated game closed too soon: asks whether to put the old version back.
func _offer_way_back() -> void:
	_failed = true
	var data: Variant = JSON.parse_string(_marker)
	var replaced := str(data.get("version", "")) if data is Dictionary else ""
	var dialog := HommDialog.new("", UIText.t("Version %s closed before its main menu came up.") % GameUpdates.this_version() \
			+ "\n\n" + (UIText.t("Go back to version %s?") % replaced if not replaced.is_empty() else UIText.t("Go back to the version you had?")) \
			+ "\n" + UIText.t("Your save goes back to how it was before the update."))
	dialog.name = "way_back"
	dialog.confirmed.connect(_go_back)
	dialog.cancelled.connect(get_tree().quit)
	add_child(dialog)


# Puts the old version and its save back and starts it.
func _go_back() -> void:
	var why := GameFolder.go_back(folder, _marker)
	if why.is_empty():
		GameFolder.set_last_value(GameUpdates.GONE_BACK_KEY, GameUpdates.this_version())
		if not return_to.is_empty() and FileAccess.file_exists(return_to):
			_start_return_to()
		else:
			_start_installed()
		return
	var dialog := HommDialog.new("", UIText.t("The old version could not be put back:\n%s") % why, false)
	dialog.confirmed.connect(get_tree().quit)
	add_child(dialog)


# Says what went wrong; OK starts the game that is there.
func _fail(why: String) -> void:
	_failed = true
	var again := UIText.t("OK starts the version you had.")
	var start := _start_installed
	if not return_to.is_empty() and FileAccess.file_exists(return_to):
		again = UIText.t("OK starts the playtest again.")
		start = _start_return_to
	var dialog := HommDialog.new("", UIText.t("The update could not be finished:\n%s") % why + "\n\n" + again, false)
	dialog.confirmed.connect(start)
	add_child(dialog)


# Starts the install's game as it is and closes this one.
func _start_installed() -> void:
	var exe := GameFolder.clean(folder).path_join(GameFolder.EXE_NAME)
	if FileAccess.file_exists(exe):
		OS.create_process(exe, PackedStringArray())
	get_tree().quit()


# Starts the game that asked for this update (return_to) and closes this one.
func _start_return_to() -> void:
	OS.create_process(return_to, PackedStringArray())
	get_tree().quit()


# Quitting waits for the copy, so the installed .exe is never left half written.
func _exit_tree() -> void:
	if _thread != null:
		_thread.wait_to_finish()
		if not _result.is_empty():
			_put_marker_back()
