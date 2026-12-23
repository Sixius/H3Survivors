class_name GameUpdates
extends RefCounted
## After an update, an installed game offers once to move the downloaded game
## that installed it to the Recycle Bin, when it is still in Downloads
## (leftover_download(); asked by ui/main_menu.gd).
##
## An installed game can also update itself: UpdateCheck downloads the newer
## build into UPDATE_FOLDER, start_finishing() starts it with FINISH_ARG and
## this game quits; the new build (ui/update_finish.gd) waits for it to close,
## installs over it as the install screen would, and starts the updated game,
## which removes the download (remove_download). The new build stays until the
## updated game has come up (expect_start, start_worked); when that closes before,
## it offers to go back to the version replaced (GameFolder.go_back).

## How tools/build/build_beta.sh begins a build's name: H3Survivors-beta-0.5.15.exe.
const BUILD_PREFIX := "H3Survivors-beta-"
## GameFolder.LAST_INSTALL's key for the downloaded game already asked about.
const ASKED_DELETE_KEY := "asked_delete"
## How tools/build/build_beta.sh begins a playtest build's name: H3Survivors-playtest-0.6.0.16.exe.
const PLAYTEST_PREFIX := "H3Survivors-playtest-"
## In an install: where a downloaded update waits until it has installed itself.
const UPDATE_FOLDER := "update/"
## GameFolder.LAST_INSTALL's key for the version last gone back from.
const GONE_BACK_KEY := "gone_back_from"
## In UPDATE_FOLDER while an updated game's first start is awaited.
const STARTING_FILE := "starting"
## The argument that makes a build finish an update: FINISH_ARG <install folder>
## WAIT_ARG <process id of the game to wait for>, after "--".
const FINISH_ARG := "--finish-update"
const WAIT_ARG := "--wait-for"
## Optional, after "--": RETURN_ARG <.exe> names the game to start again when
## the update can't be finished (the playtest that installs the stable game),
## instead of the install's own game.
const RETURN_ARG := "--return-to"


## This game's version, as project.godot gives it ("0.5.15").
static func this_version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", ""))


## The version a build's file name gives, or "" when it isn't a build:
## "H3Survivors-beta-0.5.15 (1).exe", or without the space, as a browser names a
## second download, is 0.5.15.
static func build_version(file: String) -> String:
	var name := file.get_file()
	if not name.begins_with(BUILD_PREFIX) or name.get_extension().to_lower() != "exe":
		return ""
	var version := name.get_basename().trim_prefix(BUILD_PREFIX).get_slice(" ", 0).get_slice("(", 0)
	for part in version.split("."):
		if not part.is_valid_int():
			return ""
	return version


## The file name tools/build/build_beta.sh gives a build of the version, of this
## game's kind (stable or playtest) unless playtest_build says which: the
## release's asset to download.
static func build_name(version: String, playtest_build: bool = GameFolder.playtest) -> String:
	return (PLAYTEST_PREFIX if playtest_build else BUILD_PREFIX) + version + ".exe"


## The file's SHA-256 in lowercase hex, or "" when it can't be read. Safe on a thread.
static func file_sha256(file_path: String) -> String:
	var file := FileAccess.open(file_path, FileAccess.READ)
	if file == null:
		return ""
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	while file.get_position() < file.get_length():
		hashing.update(file.get_buffer(1 << 20))
	return hashing.finish().hex_encode()


## Whether this game can update itself: an exported game run from its install.
static func can_update_itself() -> bool:
	return OS.has_feature("template") and GameFolder.is_installed()


## Where a downloaded build named name waits in this install.
static func download_path(name: String) -> String:
	return GameFolder.root() + UPDATE_FOLDER + name


## Starts the downloaded build to install itself over this game's install (or
## the install folder given: a finished playtest updates the stable game's),
## once this game (which should quit at once) has closed. Returns "" or why not.
static func start_finishing(file: String, folder := "", return_to := "") -> String:
	if folder.is_empty():
		folder = GameFolder.root()
	var args := PackedStringArray(["--", FINISH_ARG, ProjectSettings.globalize_path(folder).trim_suffix("/"),
			WAIT_ARG, str(OS.get_process_id())])
	if not return_to.is_empty():
		args.append_array([RETURN_ARG, return_to])
	if OS.create_process(ProjectSettings.globalize_path(file), args) <= 0:
		return UIText.t("The downloaded version could not be started.")
	return ""


## Starts a downloaded build as if the player had opened it (its install
## screen comes up). Returns "" or why not.
static func start_build(file: String) -> String:
	if OS.create_process(ProjectSettings.globalize_path(file), PackedStringArray()) <= 0:
		return UIText.t("The downloaded version could not be started.")
	return ""


## The update to finish, from the command line's arguments after "--":
## {"folder": <install>, "wait_for": <process id>, "return_to": <.exe or "">},
## or {} when this start isn't one.
static func finish_args(args: PackedStringArray = OS.get_cmdline_user_args()) -> Dictionary:
	var at := args.find(FINISH_ARG)
	if at < 0 or at + 1 >= args.size() or args[at + 1].is_empty():
		return {}
	var wait_at := args.find(WAIT_ARG)
	var pid := args[wait_at + 1] if wait_at >= 0 and wait_at + 1 < args.size() else ""
	var return_at := args.find(RETURN_ARG)
	var return_to := args[return_at + 1].replace("\\", "/") if return_at >= 0 and return_at + 1 < args.size() else ""
	return {"folder": args[at + 1].replace("\\", "/"), "wait_for": int(pid) if pid.is_valid_int() else 0,
			"return_to": return_to}


## Notes in the install that its updated game is about to start for the first
## time. False when that can't be written.
static func expect_start(folder: String) -> bool:
	var update := folder.path_join(UPDATE_FOLDER)
	DirAccess.make_dir_recursive_absolute(update)
	return FileAccess.open(update.path_join(STARTING_FILE), FileAccess.WRITE) != null


## Whether the updated game in the install hasn't come up yet (start_worked).
static func start_awaited(folder: String) -> bool:
	return FileAccess.file_exists(folder.path_join(UPDATE_FOLDER).path_join(STARTING_FILE))


## This installed game has come up as far as its first screen: an update that
## waits for that is done, and the version it replaced goes.
static func start_worked(folder := GameFolder.root()) -> void:
	DirAccess.remove_absolute(folder.path_join(UPDATE_FOLDER).path_join(STARTING_FILE))
	GameFolder.remove_replaced(folder)


## The version that closed before its main menu here, so the player went back
## from it (ui/update_finish.gd), or "". It is offered again only by Check Now.
static func gone_back_from() -> String:
	return str(GameFolder.last_value(GONE_BACK_KEY, ""))


## Removes what is left of an update in this install (UPDATE_FOLDER), quietly
## leaving a file still in use (the build that installed this one may be closing).
static func remove_download(folder := GameFolder.root()) -> void:
	var update := folder.path_join(UPDATE_FOLDER)
	if not DirAccess.dir_exists_absolute(update):
		return
	for file in DirAccess.get_files_at(update):
		DirAccess.remove_absolute(update.path_join(file))
	DirAccess.remove_absolute(update)


## The Downloads folder, with forward slashes.
static func downloads() -> String:
	return OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS).replace("\\", "/")


## The game that did the last install, with forward slashes, or "".
static func installed_from() -> String:
	return str(GameFolder.last_value(GameFolder.INSTALLED_FROM_KEY, "")).replace("\\", "/")


## The downloaded game that installed this one (from), when it is still in
## Downloads, is no newer than this game and hasn't been asked about; else "".
## Only Downloads: a build in any other folder (as builds/) is never offered.
static func leftover_download(from := installed_from(), downloads_folder := downloads(),
		than := this_version()) -> String:
	if from.is_empty() or not FileAccess.file_exists(from) or from.get_base_dir() != downloads_folder:
		return ""
	if from.simplify_path() == OS.get_executable_path().replace("\\", "/").simplify_path():
		return ""
	var version := build_version(from)
	if version.is_empty() or GameFolder.version_newer(version, than):
		return ""
	return "" if str(GameFolder.last_value(ASKED_DELETE_KEY, "")) == from else from


## For the debug console.
static func describe() -> String:
	var left := leftover_download()
	var saves := GameFolder.version_saves(GameFolder.save_root() + GameFolder.SAVE_FOLDER)
	return "\n".join([
		"This game: %s (%s)" % [this_version(), "installed" if GameFolder.is_installed() else "not installed"],
		"Installed from: %s" % (installed_from() if not installed_from().is_empty() else "unknown"),
		"Downloaded game to offer for deleting: %s" % (left if not left.is_empty() else "none"),
		"Replaced version still kept: %s" % ("yes" if FileAccess.file_exists(
				GameFolder.root() + GameFolder.EXE_NAME + GameFolder.REPLACED_SUFFIX) else "no"),
		"Went back from: %s" % (gone_back_from() if not gone_back_from().is_empty() else "none"),
		"Can update itself: %s" % ("yes" if can_update_itself() else "no (only an exported game run from its install)"),
		"Saves kept from earlier versions: %s" % (", ".join(saves) if not saves.is_empty() else "none"),
	])
