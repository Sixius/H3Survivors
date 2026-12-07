class_name GameUpdates
extends RefCounted
## After an update, an installed game offers once to move the downloaded game
## that installed it to the Recycle Bin, when it is still in Downloads
## (leftover_download(); asked by ui/main_menu.gd).

## How tools/build/build_beta.sh begins a build's name: H3Survivors-beta-0.5.15.exe.
const BUILD_PREFIX := "H3Survivors-beta-"
## GameFolder.LAST_INSTALL's key for the downloaded game already asked about.
const ASKED_DELETE_KEY := "asked_delete"


## This game's version, as project.godot gives it ("0.5.15").
static func this_version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", ""))


## The version a build's file name gives, or "" when it isn't a build:
## "H3Survivors-beta-0.5.15 (1).exe", as a browser names a second download, is 0.5.15.
static func build_version(file: String) -> String:
	var name := file.get_file()
	if not name.begins_with(BUILD_PREFIX) or name.get_extension().to_lower() != "exe":
		return ""
	var version := name.get_basename().trim_prefix(BUILD_PREFIX).get_slice(" ", 0)
	for part in version.split("."):
		if not part.is_valid_int():
			return ""
	return version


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
		"Saves kept from earlier versions: %s" % (", ".join(saves) if not saves.is_empty() else "none"),
	])
