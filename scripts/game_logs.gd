class_name GameLogs
extends RefCounted
## Where Godot writes the game's logs, crashes included. Godot's own place is
## the user folder (%APPDATA%\Godot\app_userdata\H3 Survivors\logs), where
## players don't look. An installed game points them at FOLDER in its own folder
## instead, by writing OVERRIDE beside its .exe: Godot reads that file before
## anything else at the next start, so a crash's log is there at once, not after
## a later start. The first start of an install still logs in the user folder.

## Beside the .exe; Godot reads it on start, before the game's own code runs.
const OVERRIDE := "override.cfg"
## In the install folder.
const FOLDER := "logs/"
const FILE := "godot.log"
## How many logs Godot keeps there, the session's own included.
const KEPT := 10


## The folder an install's logs go to, with a trailing "/"; "" when the game
## isn't run from its install (the editor, tests, an update finishing elsewhere),
## where Godot's own place is kept.
static func folder() -> String:
	var root := GameFolder.root()
	if root.begins_with("user://") or not OS.has_feature("template"):
		return ""
	if GameFolder.clean(OS.get_executable_path().get_base_dir()) != GameFolder.clean(root):
		return ""
	return root + FOLDER


## Writes OVERRIDE beside the .exe when the install has none or an outdated one
## (the folder moved). True when it is in place afterwards.
static func point_here() -> bool:
	var into := folder()
	if into.is_empty():
		return false
	return write_override(OS.get_executable_path().get_base_dir(), into)


## Writes OVERRIDE into exe_folder, sending the logs to logs_folder. Leaves an
## OVERRIDE that already says so alone. True when it is in place afterwards.
static func write_override(exe_folder: String, logs_folder: String) -> bool:
	var target := exe_folder.path_join(OVERRIDE)
	var text := override_text(logs_folder)
	if FileAccess.file_exists(target) and FileAccess.get_file_as_string(target) == text:
		return true
	DirAccess.make_dir_recursive_absolute(logs_folder)
	var file := FileAccess.open(target, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(text)
	file.close()
	return true


## What OVERRIDE holds: Godot's log path and how many it keeps.
static func override_text(logs_folder: String) -> String:
	var path := GameFolder.clean(logs_folder).path_join(FILE)
	return "[debug]\n\nfile_logging/enable_file_logging.pc=true\nfile_logging/log_path=%s\nfile_logging/max_log_files=%d\n" \
			% [JSON.stringify(path), KEPT]


## Where this session's log is being written, as a folder for the player.
static func current_folder() -> String:
	var path := String(ProjectSettings.get_setting("debug/file_logging/log_path", "user://logs/godot.log"))
	return ProjectSettings.globalize_path(path).get_base_dir()
