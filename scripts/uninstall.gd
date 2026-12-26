class_name Uninstall
extends RefCounted
## Takes the installed game off this computer (Options' Uninstall, on the main
## menu of an installed game). Once the game has closed, a PowerShell script
## (SCRIPT_PS1) moves the game's own files and folders in its install folder to
## the Recycle Bin (OWN_NAMES: the game, the art imported from HoMM3, the importer,
## the licences, the logs, a playtest installed inside it, likewise), deletes the
## Desktop shortcuts that point into it, and then removes the install folder only
## if nothing else is left in it. Anything else found there (foreign()) stays, and
## the Uninstall question names it. The save and settings are kept in the user
## folder, where a new install finds them, unless the player asks to remove them
## too; then the user folder goes to the Recycle Bin as well (only its
## PLAYTEST_FOLDER for the playtest). Never a HoMM3 folder.

## Written to the system's temporary folder, since the user folder may go.
const SCRIPT_NAME := "h3survivors_uninstall.ps1"
## Beside SCRIPT_NAME: the paths to send to the Recycle Bin, one a line, then a
## line "--", then the folders to remove if empty, innermost first.
const LIST_NAME := "h3survivors_uninstall.txt"
const LIST_BREAK := "--"
const SCRIPT_PS1 := """param([int]$Wait, [string]$Folder, [string]$List, [string]$UserData = '')
# Out of the install folder, which can't be removed while this stands in it: both
# are needed, PowerShell's own folder and the process's.
Set-Location -LiteralPath ([IO.Path]::GetTempPath())
[Environment]::CurrentDirectory = [IO.Path]::GetTempPath()
Add-Type -AssemblyName Microsoft.VisualBasic
Wait-Process -Id $Wait -Timeout 120 -ErrorAction SilentlyContinue
function Send-ToBin([string]$Path) {
	for ($i = 0; $i -lt 20 -and (Test-Path -LiteralPath $Path); $i++) {
		try {
			if (Test-Path -LiteralPath $Path -PathType Container) {
				[Microsoft.VisualBasic.FileIO.FileSystem]::DeleteDirectory($Path, 'OnlyErrorDialogs', 'SendToRecycleBin')
			} else {
				[Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($Path, 'OnlyErrorDialogs', 'SendToRecycleBin')
			}
		}
		catch { Start-Sleep -Milliseconds 500 }
	}
}
$recycle = @()
$empty = @()
$past = $false
foreach ($line in @(Get-Content -LiteralPath $List -Encoding UTF8)) {
	if ($line -eq '""" + LIST_BREAK + """') { $past = $true }
	elseif (-not $line) { }
	elseif ($past) { $empty += $line }
	else { $recycle += $line }
}
$shell = New-Object -ComObject WScript.Shell
foreach ($place in @([Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('CommonDesktopDirectory'))) {
	Get-ChildItem -LiteralPath $place -Filter *.lnk -ErrorAction SilentlyContinue | ForEach-Object {
		$target = $shell.CreateShortcut($_.FullName).TargetPath
		if ($target -and $target.StartsWith($Folder + '\\', [StringComparison]::OrdinalIgnoreCase)) {
			Remove-Item -LiteralPath $_.FullName -ErrorAction SilentlyContinue
		}
	}
}
# Only paths inside the install folder; nothing when the list was cut short.
if ($past) {
	foreach ($path in $recycle) {
		if ($path.StartsWith($Folder + '\\', [StringComparison]::OrdinalIgnoreCase)) { Send-ToBin $path }
	}
	foreach ($path in $empty) {
		if ((Test-Path -LiteralPath $path -PathType Container) -and -not (Get-ChildItem -LiteralPath $path -Force)) {
			Remove-Item -LiteralPath $path -ErrorAction SilentlyContinue
		}
	}
}
Remove-Item -LiteralPath $List -ErrorAction SilentlyContinue
if ($UserData) { Send-ToBin $UserData }
"""
## The game's own files and folders in an install folder, as names to match
## (case ignored, * for any run of characters). A playtest installed inside
## (PLAYTEST_FOLDER) is gone through likewise.
const OWN_NAMES: Array[String] = [
	GameFolder.EXE_NAME, GameFolder.EXE_NAME + ".part", GameFolder.EXE_NAME + GameFolder.REPLACED_SUFFIX,
	GameFolder.MARKER, GameFolder.SHORTCUT_ICON,
	"LICENSE.txt", "THIRD-PARTY.txt", GameLogs.OVERRIDE, "logs", "save", "update", "exports",
	"importer", "python", "imported", "imported-*", "import_progress.*", "import_previous.json*",
	"import_report.json", "import_log.txt",
	# The save's files lay loose here up to game 0.5.7, before SAVE_FOLDER.
	"save-0.4.json*", "settings.json*", "game.lock", "backups",
]
## In the kept saves' SAVE_FOLDER: what was there before the install's saves were
## copied over it, replaced at each uninstall.
const BEFORE_FOLDER := "before-uninstall/"
## How many files that aren't the game's a question names; the rest are counted.
const FOREIGN_SHOWN := 5

## Whether start() runs the script: only in an exported game, so editor runs and
## tests never remove a real install.
static var launch: bool = OS.has_feature("template")


## "" when the running game can be uninstalled, else why not.
static func problem() -> String:
	if not GameFolder.is_installed():
		return UIText.t("This game isn't installed, so there is nothing to uninstall.")
	var folder := install_folder()
	if not GameFolder.is_install(folder) or GameFolder.is_homm(folder) or folder.ends_with(":/") \
			or folder.get_base_dir() == folder:
		return UIText.t("The game's folder doesn't look like an install, so it is left alone.")
	var inside := playtest_inside(folder)
	if not inside.is_empty() and GameFolder.exe_in_use(inside):
		return UIText.t("The playtest installed inside this game's folder is running. Close it first.")
	return ""


## The running game's install folder, as GameFolder.clean() gives it.
static func install_folder() -> String:
	return GameFolder.clean(GameFolder.root())


## The playtest installed inside the folder, or "".
static func playtest_inside(folder: String) -> String:
	var inside := GameFolder.clean(folder).path_join(GameFolder.PLAYTEST_FOLDER)
	return inside if GameFolder.is_playtest_install(inside) else ""


## Where the kept save and settings go (with a trailing "/"): the SAVE_FOLDER a new
## install carries them from (the playtest's own place in the user folder).
static func kept_saves(of_playtest: bool = GameFolder.playtest) -> String:
	return GameFolder.outside + (GameFolder.PLAYTEST_FOLDER + "/" if of_playtest else "") + GameFolder.SAVE_FOLDER


## Copies the install's save folder, when it is inside the install, to
## kept_saves(), first keeping what was there in its BEFORE_FOLDER, and likewise
## that of a playtest inside the install, to the playtest's kept_saves(). False
## when a file couldn't be copied.
static func keep_saves(folder := install_folder()) -> bool:
	var inside := playtest_inside(folder)
	if not inside.is_empty() and not _keep(inside, kept_saves(true)):
		return false
	return _keep(folder, kept_saves())


## Whether keep_saves() would put a save over one that is there already, which
## another copy of the game may use: asked about first.
static func replaces_saves(folder := install_folder()) -> bool:
	var inside := playtest_inside(folder)
	return _replaces(folder, kept_saves()) or (not inside.is_empty() and _replaces(inside, kept_saves(true)))


# The same for one install and where its save goes.
static func _replaces(folder: String, kept: String) -> bool:
	return not _saves_to_copy(folder, kept).is_empty() and _holds_save(kept)


# Whether a save folder (with a trailing "/") holds a save or settings.
static func _holds_save(folder: String) -> bool:
	return GameFolder.CARRIED_FILES.any(func(file: String) -> bool: return FileAccess.file_exists(folder + file))


# The install's save folder that is to be copied to kept; "" when there is
# nothing to copy: the saves are outside, or there already, or there are none.
static func _saves_to_copy(folder: String, kept: String) -> String:
	if GameFolder.keeps_saves_outside(folder):
		return ""
	var saves := GameFolder.save_root_of(folder) + GameFolder.SAVE_FOLDER
	return "" if saves.simplify_path() == kept.simplify_path() or not DirAccess.dir_exists_absolute(saves) else saves


# Copies one install's save folder to kept, as keep_saves says.
static func _keep(folder: String, kept: String) -> bool:
	var saves := _saves_to_copy(folder, kept)
	if saves.is_empty():
		return true
	if _holds_save(kept) and not GameFolder.copy_saves(kept, kept + BEFORE_FOLDER):
		return false
	return _copy_folder(saves, kept)


## The folder to send to the Recycle Bin besides the install, when the saves
## aren't kept: the user folder, or its PLAYTEST_FOLDER for the playtest.
static func user_data() -> String:
	var data := GameFolder.clean(OS.get_user_data_dir())
	return data.path_join(GameFolder.PLAYTEST_FOLDER) if GameFolder.playtest else data


## Whether another install on this computer keeps its saves in the user folder:
## then that folder stays, also when this game's saves aren't kept. places: where
## to look; none given, the last install and the folders an install offers.
static func user_data_shared(folder: String, places: Array[String] = []) -> bool:
	if places.is_empty():
		places = [GameFolder.last_install(), GameFolder.default_folder()]
		var homm := GameFolder.find_homm()
		if not homm.is_empty():
			places.append(GameFolder.in_homm(homm))
	return places.any(func(place: String) -> bool:
		return GameFolder.is_install(place) and GameFolder.clean(place).to_lower() != GameFolder.clean(folder).to_lower() \
				and GameFolder.keeps_saves_outside(place))


## Whether a name in an install folder is one of the game's own (OWN_NAMES).
static func is_own(file_name: String) -> bool:
	return OWN_NAMES.any(func(own: String) -> bool: return file_name.matchn(own))


## The game's own files and folders in the install folder, as whole paths: those
## the script sends to the Recycle Bin. A playtest inside counts by its own.
static func own_paths(folder: String) -> Array[String]:
	return _paths(folder, true)


## What else lies in the install folder (and in a playtest inside it), as whole
## paths: kept by Uninstall, and named before it starts.
static func foreign(folder: String) -> Array[String]:
	return _paths(folder, false)


## The files and folders in folder that aren't the game's (foreign), as a question
## names them: the first FOREIGN_SHOWN, then how many more; "" for none.
static func foreign_text(folder: String) -> String:
	var others := foreign(folder)
	var shown: Array = others.slice(0, FOREIGN_SHOWN).map(func(path: String) -> String:
		return path.trim_prefix(GameFolder.clean(folder) + "/").replace("/", "\\"))
	if others.size() > FOREIGN_SHOWN:
		shown.append(UIText.t("%d more") % (others.size() - FOREIGN_SHOWN))
	return ", ".join(shown)


## The folders the script removes once emptied, innermost first: a playtest's
## inside, then the install folder.
static func folders_to_empty(folder: String) -> Array[String]:
	var result: Array[String] = []
	var inside := playtest_inside(folder)
	if not inside.is_empty():
		result.append(inside)
	result.append(GameFolder.clean(folder))
	return result


## The script's list file: own_paths(), LIST_BREAK, folders_to_empty(), with
## Windows' backslashes.
static func list_text(folder: String) -> String:
	var lines: Array[String] = []
	for path in own_paths(folder):
		lines.append(path.replace("/", "\\"))
	lines.append(LIST_BREAK)
	for path in folders_to_empty(folder):
		lines.append(path.replace("/", "\\"))
	return "\n".join(lines) + "\n"


## The script's arguments for the install folder; -UserData only when the saves
## aren't kept (PowerShell refuses an empty one) and no other install (looked for
## in places, as user_data_shared does) uses them.
static func arguments(script: String, folder: String, keep: bool, places: Array[String] = []) -> PackedStringArray:
	var args := PackedStringArray(["-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-WindowStyle", "Hidden",
			"-File", script.replace("/", "\\"), "-Wait", str(OS.get_process_id()),
			"-Folder", GameFolder.clean(folder).replace("/", "\\"),
			"-List", script.get_base_dir().path_join(LIST_NAME).replace("/", "\\")])
	if not keep and not user_data_shared(folder, places):
		args.append_array(["-UserData", user_data().replace("/", "\\")])
	return args


## Keeps the saves when asked, then starts the script that removes the game once
## it has closed. The caller quits the game right after. Returns "" or why not;
## then nothing was removed.
static func start(keep: bool) -> String:
	var why := problem()
	if not why.is_empty():
		return why
	var folder := install_folder()
	if keep and not keep_saves(folder):
		return UIText.t("Your save could not be copied out of the game's folder, so nothing was removed.")
	if not launch:
		return ""
	var temp := OS.get_environment("TEMP").replace("\\", "/")
	if temp.is_empty():
		temp = OS.get_cache_dir()
	var script_path := temp.path_join(SCRIPT_NAME)
	var file := FileAccess.open(script_path, FileAccess.WRITE)
	if file == null:
		return UIText.t("Windows didn't let the game write its uninstall step.")
	file.store_string(SCRIPT_PS1)
	file.close()
	var list := FileAccess.open(temp.path_join(LIST_NAME), FileAccess.WRITE)
	if list == null:
		return UIText.t("Windows didn't let the game write its uninstall step.")
	list.store_string(list_text(folder))
	list.close()
	# Forgotten, so the kept user folder never names the removed install. Another
	# install, made last, stays known.
	if GameFolder.clean(str(GameFolder.last_value("folder", ""))) == folder:
		GameFolder.set_last_value("folder", "")
	if OS.create_process("powershell", arguments(script_path, folder, keep)) <= 0:
		return UIText.t("Windows didn't let the game start its uninstall step.")
	return ""


## For the debug console: what Uninstall would remove, or why it can't.
static func describe() -> String:
	var why := problem()
	if not why.is_empty():
		return why
	var folder := install_folder()
	var lines: Array[String] = ["Would send to the Recycle Bin, from %s:" % folder]
	for path in own_paths(folder):
		lines.append("  " + path.trim_prefix(folder + "/"))
	var others := foreign(folder)
	lines.append("Would keep (not the game's): %s" % (", ".join(others.map(func(path: String) -> String:
			return path.trim_prefix(folder + "/"))) if not others.is_empty() else "nothing; the folder goes too"))
	lines.append("Saves %s; kept in %s, or with 'remove them' %s goes too" % [
			"outside the install" if GameFolder.keeps_saves_outside(folder) else "inside the install",
			ProjectSettings.globalize_path(kept_saves()), user_data()])
	return "\n".join(lines)


# The own (or else the foreign) entries of the folder and of a playtest inside it.
static func _paths(folder: String, own: bool) -> Array[String]:
	folder = GameFolder.clean(folder)
	var inside := playtest_inside(folder)
	var result: Array[String] = []
	var names := Array(DirAccess.get_files_at(folder)) + Array(DirAccess.get_directories_at(folder))
	names.sort()
	for file_name: String in names:
		var path := folder.path_join(file_name)
		if path == inside:
			result.append_array(_paths(inside, own))
		elif is_own(file_name) == own:
			result.append(path)
	return result


# Copies a folder and all below it, replacing files of the same name.
static func _copy_folder(from: String, to: String) -> bool:
	DirAccess.make_dir_recursive_absolute(to)
	var whole := true
	for file in DirAccess.get_files_at(from):
		whole = DirAccess.copy_absolute(from.path_join(file), to.path_join(file)) == OK and whole
	for sub in DirAccess.get_directories_at(from):
		whole = _copy_folder(from.path_join(sub), to.path_join(sub)) and whole
	return whole
