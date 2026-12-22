extends Control
## Finishes an update (GameUpdates.FINISH_ARG): this newly downloaded build
## waits for the game that downloaded it to close, installs itself over that
## install as the install screen would (GameFolder.begin_install, copy_game on
## a thread, finish_install), then starts the updated game and closes. When
## something goes wrong it says what, and OK starts the install's game as it is,
## or the game that asked for it (return_to: the playtest handing over).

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


func _process(delta: float) -> void:
	if _failed:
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
		if not _marker.is_empty():
			var marker := FileAccess.open(GameFolder.clean(folder).path_join(GameFolder.MARKER), FileAccess.WRITE)
			if marker != null:
				marker.store_string(_marker)
		_fail(_result)
		return
	GameFolder.finish_install(folder, false)
	_start_installed()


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


# Starts the install's game (updated or not) and closes this one.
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
