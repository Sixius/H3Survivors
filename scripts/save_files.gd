class_name SaveFiles
extends RefCounted
## Reads and writes the save's and the settings' files, so that neither a crash, a
## full disk nor another program holding a file leaves half a one behind. What is
## in them, and whether they may be written now, is SaveData's to know.

## Added to a file's path for the copy of what a write replaced.
const BACKUP := ".bak"
## Ends the name of a file being written, before it replaces the real one; the
## process id comes before it, so each process writes its own.
const TEMP := ".tmp"
## How many times a write or a swap is tried before the file is left as it was.
const WRITE_ATTEMPTS := 5
## How long to wait between those tries.
const WRITE_RETRY_MSEC := 20


## The parsed file, or null if it isn't JSON. One another program holds for a
## moment is tried again, so it isn't taken for a broken one.
static func read_json(file_path: String) -> Variant:
	var text := FileAccess.get_file_as_string(file_path)
	for attempt in WRITE_ATTEMPTS - 1:
		if FileAccess.get_open_error() == OK or not FileAccess.file_exists(file_path):
			break
		OS.delay_msec(WRITE_RETRY_MSEC)
		text = FileAccess.get_file_as_string(file_path)
	var json := JSON.new()
	if json.parse(text) != OK:
		return null
	return json.data


## Writes text to file_path, safely: to a temp file first, which is read back; the
## old file is kept as BACKUP, and only then does the temp file take the real one's
## place. It uses nothing of SaveData's, so it may run on a worker thread.
static func store_text(file_path: String, text: String) -> void:
	# Written beside the real file first, so a crash can't leave it half written.
	# The temp file is this process's own: a second copy of the game (or a test
	# run) writing the same folder can't change it between the write and the check.
	var temp := _temp_path(file_path)
	var whole := false
	for attempt in WRITE_ATTEMPTS:
		if _write_whole(temp, text):
			whole = true
			break
		OS.delay_msec(WRITE_RETRY_MSEC)
	# Cut short (the disk full, say): the file there now stays as it is.
	if not whole:
		push_error("SaveData: %s was not written whole; %s is kept as it was" % [temp, file_path])
		DirAccess.remove_absolute(temp)
		return
	# What is there now is kept, a copy one write back; the old one goes. Copied
	# whole first, then swapped in, so the copy is never half a file either.
	if FileAccess.file_exists(file_path):
		var copy_temp := _temp_path(file_path + BACKUP)
		var copied := DirAccess.copy_absolute(file_path, copy_temp)
		if copied != OK or not _replace(copy_temp, file_path + BACKUP):
			push_error("SaveData: cannot keep a copy of %s (%s)" % [file_path, error_string(copied)])
			DirAccess.remove_absolute(copy_temp)
	if not _replace(temp, file_path):
		# Godot's rename on Windows takes the old file away first: if the new one
		# didn't follow, it is copied in instead (the temp file was read back whole).
		if not FileAccess.file_exists(file_path) and DirAccess.copy_absolute(temp, file_path) == OK:
			push_warning("SaveData: %s was copied in, as it could not be moved" % file_path)
		else:
			push_error("SaveData: cannot replace %s; the next start falls back to %s%s if it is gone" % [
					file_path, file_path, BACKUP])
		DirAccess.remove_absolute(temp)


# Writes text to file_path and reads it back; true if what is there is whole.
static func _write_whole(file_path: String, text: String) -> bool:
	var file := FileAccess.open(file_path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(text)
	var written := file.get_error()
	file.close()
	return written == OK and FileAccess.get_file_as_string(file_path) == text


# Moves from over to, trying again a few times: on Windows a virus scanner or
# another process reading the file can hold it for a moment.
static func _replace(from: String, to: String) -> bool:
	for attempt in WRITE_ATTEMPTS:
		if DirAccess.rename_absolute(from, to) == OK:
			return true
		OS.delay_msec(WRITE_RETRY_MSEC)
	return false


# This process's temp file for file_path.
static func _temp_path(file_path: String) -> String:
	return "%s.%d%s" % [file_path, OS.get_process_id(), TEMP]


## Removes temp files beside file_path left by a process that is gone (a crash
## between the write and the swap); the real file was never touched by them.
## running: tells whether the process with an id still runs (SaveData.process_running).
static func remove_stale_temps(file_path: String, running: Callable) -> void:
	var folder := file_path.get_base_dir()
	if not DirAccess.dir_exists_absolute(folder):
		return
	var prefix := file_path.get_file() + "."
	for file in DirAccess.get_files_at(folder):
		if not (file.begins_with(prefix) and file.ends_with(TEMP)):
			continue
		var middle := file.trim_prefix(prefix).trim_suffix(TEMP)
		var pid := middle.get_slice(".", middle.get_slice_count(".") - 1)
		if not pid.is_valid_int() or not running.call(int(pid)):
			DirAccess.remove_absolute(folder.path_join(file))
