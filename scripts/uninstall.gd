class_name Uninstall
extends RefCounted
## Takes the installed game off this computer (Options' Uninstall, on the main
## menu of an installed game). Once the game has closed, a PowerShell script
## (SCRIPT_PS1) moves its install folder to the Recycle Bin, with all it holds (the
## game, the art imported from HoMM3, the importer, the licences, a playtest
## installed inside it), and deletes the Desktop shortcuts that point into it.
## The save and settings are kept in the user folder, where a new install finds
## them, unless the player asks to remove them too; then the user folder goes to
## the Recycle Bin as well (only its PLAYTEST_FOLDER for the playtest).
## Nothing else is touched, and never a HoMM3 folder.

## Written to the system's temporary folder, since the user folder may go.
const SCRIPT_NAME := "h3survivors_uninstall.ps1"
const SCRIPT_PS1 := """param([int]$Wait, [string]$Folder, [string]$UserData = '')
Add-Type -AssemblyName Microsoft.VisualBasic
Wait-Process -Id $Wait -Timeout 120 -ErrorAction SilentlyContinue
function Send-ToBin([string]$Path) {
	for ($i = 0; $i -lt 20 -and (Test-Path -LiteralPath $Path); $i++) {
		try { [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteDirectory($Path, 'OnlyErrorDialogs', 'SendToRecycleBin') }
		catch { Start-Sleep -Milliseconds 500 }
	}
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
Send-ToBin $Folder
if ($UserData) { Send-ToBin $UserData }
"""
## In the kept saves' SAVE_FOLDER: what was there before the install's saves were
## copied over it, replaced at each uninstall.
const BEFORE_FOLDER := "before-uninstall/"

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
static func kept_saves() -> String:
	return GameFolder.outside + (GameFolder.PLAYTEST_FOLDER + "/" if GameFolder.playtest else "") + GameFolder.SAVE_FOLDER


## Copies the install's save folder, when it is inside the install, to
## kept_saves(), first keeping what was there in its BEFORE_FOLDER. False when a
## file couldn't be copied.
static func keep_saves(folder := install_folder()) -> bool:
	if GameFolder.keeps_saves_outside(folder):
		return true
	var saves := GameFolder.save_root_of(folder) + GameFolder.SAVE_FOLDER
	var kept := kept_saves()
	if saves.simplify_path() == kept.simplify_path() or not DirAccess.dir_exists_absolute(saves):
		return true
	var earlier := GameFolder.CARRIED_FILES.any(func(file: String) -> bool: return FileAccess.file_exists(kept + file))
	if earlier and not GameFolder.copy_saves(kept, kept + BEFORE_FOLDER):
		return false
	return _copy_folder(saves, kept)


## The folder to send to the Recycle Bin besides the install, when the saves
## aren't kept: the user folder, or its PLAYTEST_FOLDER for the playtest.
static func user_data() -> String:
	var data := GameFolder.clean(OS.get_user_data_dir())
	return data.path_join(GameFolder.PLAYTEST_FOLDER) if GameFolder.playtest else data


## The script's arguments for the install folder; -UserData only when the saves
## aren't kept (PowerShell refuses an empty one).
static func arguments(script: String, folder: String, keep: bool) -> PackedStringArray:
	var args := PackedStringArray(["-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-WindowStyle", "Hidden",
			"-File", script.replace("/", "\\"), "-Wait", str(OS.get_process_id()),
			"-Folder", GameFolder.clean(folder).replace("/", "\\")])
	if not keep:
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
	# Forgotten, so the kept user folder never names the removed install.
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
	var lines: Array[String] = ["Would send to the Recycle Bin: %s" % folder]
	if not playtest_inside(folder).is_empty():
		lines.append("  with the playtest inside it: %s" % playtest_inside(folder))
	lines.append("Saves %s; kept in %s, or with 'remove them' %s goes too" % [
			"outside the install" if GameFolder.keeps_saves_outside(folder) else "inside the install",
			ProjectSettings.globalize_path(kept_saves()), user_data()])
	return "\n".join(lines)


# Copies a folder and all below it, replacing files of the same name.
static func _copy_folder(from: String, to: String) -> bool:
	DirAccess.make_dir_recursive_absolute(to)
	var whole := true
	for file in DirAccess.get_files_at(from):
		whole = DirAccess.copy_absolute(from.path_join(file), to.path_join(file)) == OK and whole
	for sub in DirAccess.get_directories_at(from):
		whole = _copy_folder(from.path_join(sub), to.path_join(sub)) and whole
	return whole
