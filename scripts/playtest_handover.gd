class_name PlaytestHandover
extends RefCounted
## When a playtest is over and the stable game takes over (docs/PLAYTEST-BUILDS.md).
## A playtest of version a.b.c.d previews the stable game a.b.c (STABLE_PARTS):
## once a stable a.b.c or later is installed or released, there is no playtest
## until a later one comes out (a playtest 0.7.0.1 previews 0.7.0, which no 0.6
## ends). Nothing here names a version.
##
## In the playtest (ui/main_menu.gd): the player is told there is no playtest at
## the moment, and may back up both saves and start the stable game, or download
## it and install it (over the stable install when there is one).
## In the stable game: a finished playtest's save may be taken in place of this
## game's (both are backed up first, in GameFolder.HANDOVER_FOLDER), and
## shortcuts that still start the finished playtest may be pointed at this game.
## Each is asked once: LAST_INSTALL remembers the answer.

## How many parts of a playtest's version name the stable game it previews.
const STABLE_PARTS := 3
## LAST_INSTALL's key: the playtest save last offered ("<file>|<modified time>"),
## so it is offered again only once the playtest has written it since.
const SAVE_ASKED_KEY := "playtest_save_asked"
## LAST_INSTALL's key: the finished playtest whose shortcuts were last looked
## for (asked_playtest: a later playtest in the same folder is asked anew).
const SHORTCUTS_ASKED_KEY := "playtest_shortcuts_asked"
## GameFolder.LAST_INSTALL's key for the finished playtest whose folder the
## player moved to the Recycle Bin or chose to keep (asked_playtest).
const REMOVE_ASKED_KEY := "playtest_remove_asked"
## Ends the name of the playtest's save while it is copied in.
const TAKING := ".taking"
const SHORTCUT_SCRIPT := "user://playtest_shortcuts.ps1"
const SHORTCUT_LIST := "user://playtest_shortcuts.txt"
## Finds the .lnk files (Desktop, Start menu, pinned to the taskbar) that start
## Target and writes their paths to Out. With Exe, points each at Exe instead,
## and a Desktop one named OldName takes the name Name (or goes, when one named
## Name is already there); Out then lists those changed.
const SHORTCUT_PS1 := """param([string]$Target, [string]$Out, [string]$Exe = '', [string]$Name = '', [string]$OldName = '', [string]$Icon = '')
$shell = New-Object -ComObject WScript.Shell
$desktops = @([Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('CommonDesktopDirectory'))
$places = $desktops + @([Environment]::GetFolderPath('Programs'), [Environment]::GetFolderPath('CommonPrograms'),
	(Join-Path $env:APPDATA 'Microsoft/Internet Explorer/Quick Launch/User Pinned/TaskBar'))
$want = [IO.Path]::GetFullPath($Target)
$found = @()
foreach ($place in $places) {
	if (-not $place -or -not (Test-Path -LiteralPath $place)) { continue }
	foreach ($file in @(Get-ChildItem -LiteralPath $place -Filter '*.lnk' -Recurse -ErrorAction SilentlyContinue)) {
		try {
			$link = $shell.CreateShortcut($file.FullName)
			if (-not $link.TargetPath -or [IO.Path]::GetFullPath($link.TargetPath) -ne $want) { continue }
			if (-not $Exe) { $found += $file.FullName; continue }
			$link.TargetPath = $Exe
			$link.WorkingDirectory = Split-Path -Parent $Exe
			if ($Icon) { $link.IconLocation = "$Icon,0" }
			$link.Save()
			if ($file.BaseName -eq $OldName -and $desktops -contains $file.DirectoryName) {
				if (Test-Path -LiteralPath (Join-Path $file.DirectoryName "$Name.lnk")) {
					Remove-Item -LiteralPath $file.FullName -ErrorAction Stop
				} else {
					Rename-Item -LiteralPath $file.FullName "$Name.lnk" -ErrorAction Stop
				}
			}
			$found += $file.FullName
		} catch { continue }
	}
}
[IO.File]::WriteAllLines($Out, [string[]]$found, (New-Object Text.UTF8Encoding $false))
"""

## Off in the editor and tests, so a run there never offers a real playtest's
## save or shortcuts; tests turn it on with folders of their own.
static var enabled: bool = OS.has_feature("template")


## The stable version a playtest of this version previews: "0.6.0" for "0.6.0.19".
static func previews(playtest_version: String) -> String:
	return ".".join(playtest_version.split(".", false).slice(0, STABLE_PARTS))


## Whether the stable version ends the playtest of playtest_version: it is the
## version that playtest previews, or later.
static func ends(stable_version: String, playtest_version: String) -> bool:
	if stable_version.is_empty() or playtest_version.is_empty():
		return false
	return not GameFolder.version_newer(previews(playtest_version), stable_version)


# --- In the playtest ---------------------------------------------------------


## The stable install that ends this playtest, or "": the one find_stable()
## finds, when its version ends this playtest.
static func stable_install_after(stable := GameFolder.find_stable()) -> String:
	if stable.is_empty() or not ends(GameFolder.install_version(stable), GameUpdates.this_version()):
		return ""
	return stable


## The stable game's save folder (with a trailing "/"): the install's, or with
## none the user folder's, where a stable game not installed keeps it.
static func stable_save_folder(stable: String) -> String:
	if stable.is_empty():
		return GameFolder.outside + GameFolder.SAVE_FOLDER
	return GameFolder.save_root_of(stable) + GameFolder.SAVE_FOLDER


## Backs up the playtest's save and the stable game's (playtest_saves and
## stable_saves, save folders with a trailing "/"; one with no save is passed
## over) into into's HANDOVER_FOLDER, each in a folder named by the time, the
## game and its version. Returns the backups' folder, or "" when a file couldn't
## be copied.
static func back_up(playtest_saves: String, playtest_version: String, stable_saves: String,
		stable_version: String, into: String) -> String:
	var folder := into + GameFolder.HANDOVER_FOLDER
	var stamp := Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	var whole := true
	for saves: Array in [[playtest_saves, "playtest", playtest_version], [stable_saves, "stable", stable_version]]:
		if FileAccess.file_exists(saves[0] + SaveData.SAVE_FILE):
			var name := "%s %s %s" % [stamp, saves[1], saves[2] if not str(saves[2]).is_empty() else "?"]
			# A second hand-over within the same second never replaces the first one's copies.
			var unique := name
			var count := 2
			while DirAccess.dir_exists_absolute(folder + unique):
				unique = "%s (%d)" % [name, count]
				count += 1
			whole = GameFolder.copy_saves(saves[0], folder + unique + "/") and whole
	return folder if whole else ""


## In the playtest, before it hands over: backs up its save and the stable
## game's into the stable game's save folder. Returns the backups' folder, or "".
static func back_up_for_stable(stable: String) -> String:
	var stable_saves := stable_save_folder(stable)
	return back_up(GameFolder.save_path(""), GameUpdates.this_version(), stable_saves,
			GameFolder.install_version(stable) if not stable.is_empty() else "", stable_saves)


## The save an uninstalled playtest left (Uninstall.kept_saves), when a playtest
## being installed takes it over other_file, the save it would else copy ("" for
## none): this game can read it and suggests_playtest() prefers it. Else "".
static func kept_save_over(other_file: String) -> String:
	var kept := Uninstall.kept_saves(true) + SaveData.SAVE_FILE
	return kept if GameFolder.playtest and can_take(kept) and suggests_playtest(kept, other_file) else ""


## A playtest is installed with another save than the kept one: backs the kept
## one up into HANDOVER_FOLDER beside it, as later uninstalls put theirs in its place.
static func back_up_kept_save() -> void:
	var saves := Uninstall.kept_saves(true)
	back_up(saves, "kept", "", "", saves)


# --- In the stable game ------------------------------------------------------


## The playtest install this stable game ends (GameFolder.playtest_install, or
## the first of places that is one), or "".
static func finished_playtest(places: Array[String] = []) -> String:
	if GameFolder.playtest:
		return ""
	if places.is_empty():
		places = [GameFolder.playtest_install()]
	for folder in places:
		if GameFolder.is_playtest_install(folder) and ends(GameUpdates.this_version(), GameFolder.install_version(folder)):
			return GameFolder.clean(folder)
	return ""


## The playtest install's save file (a playtest keeps its saves in its own folder).
static func save_of(playtest: String) -> String:
	return GameFolder.save_root_of(playtest) + GameFolder.SAVE_FOLDER + SaveData.SAVE_FILE


## How SHORTCUTS_ASKED_KEY and REMOVE_ASKED_KEY name a playtest: its folder
## and version ("C:/Games/H3 Survivors/Playtest|0.6.0.19"), so a later playtest
## installed in the same folder is asked again.
static func asked_playtest(playtest: String) -> String:
	return GameFolder.clean(playtest) + "|" + GameFolder.install_version(playtest)


## The finished playtest whose save Options may still take after the first
## offer was declined (its "Take playtest progress" button), or "".
static func progress_to_take(places: Array[String] = []) -> String:
	if not enabled:
		return ""
	var playtest := finished_playtest(places)
	return playtest if not playtest.is_empty() and can_take(save_of(playtest)) else ""


## Whether a finished playtest's folder may go to the Recycle Bin: a playtest
## install that isn't this game's own folder or holds it, whose game isn't running.
## Nor while this game's .exe runs from it, as one downloaded by the playtest does
## until its next start.
static func can_remove(playtest: String) -> bool:
	var folder := GameFolder.clean(playtest)
	var own := GameFolder.clean(GameFolder.root())
	if GameFolder.clean(OS.get_executable_path()).begins_with(folder + "/"):
		return false
	return GameFolder.is_playtest_install(folder) and folder != own and not own.begins_with(folder + "/") \
			and not GameFolder.exe_in_use(folder)


## Backs up the finished playtest's save into save_folder's HANDOVER_FOLDER (as
## back_up), then moves its folder to the Recycle Bin. Returns "" or why not; a
## save that couldn't be backed up keeps the folder.
static func remove(playtest: String, save_folder: String) -> String:
	if not can_remove(playtest):
		return UIText.t("The playtest is still running, or its folder isn't one.")
	var saves := GameFolder.save_root_of(playtest) + GameFolder.SAVE_FOLDER
	if back_up(saves, GameFolder.install_version(playtest), "", "", save_folder).is_empty():
		return UIText.t("Its save could not be backed up, so the folder stays.")
	if OS.move_to_trash(ProjectSettings.globalize_path(GameFolder.clean(playtest))) != OK:
		return UIText.t("Windows didn't let the game move it.")
	return ""


## Whether this game can read the save file: a save from SaveData.MIGRATES_FROM
## up to this game's SaveData.VERSION.
static func can_take(file: String) -> bool:
	var data: Variant = _read_json(file)
	if not data is Dictionary or not data.get("version") is float:
		return false
	return int(data["version"]) >= SaveData.MIGRATES_FROM and int(data["version"]) <= SaveData.VERSION


## What SAVE_ASKED_KEY holds once the save file has been offered.
static func asked_value(file: String) -> String:
	return "%s|%d" % [file, FileAccess.get_modified_time(file)]


## Whether to offer the finished playtest's save: it can be read and hasn't
## been offered as it is now.
static func should_offer_save(playtest: String) -> bool:
	if not enabled or playtest.is_empty():
		return false
	var file := save_of(playtest)
	return can_take(file) and str(GameFolder.last_value(SAVE_ASKED_KEY, "")) != asked_value(file)


## A save file's progress on two lines: Heroes, Towns and difficulties won, then
## when it was last played; "No progress yet" when there is no save.
static func summary(file: String) -> String:
	var data: Variant = _read_json(file)
	if not data is Dictionary:
		return UIText.t("No progress yet")
	var heroes := _count(data, "heroes_freed")
	var towns := _count(data, "towns_unlocked")
	var won := _count(data, "difficulties_won")
	return ", ".join([
			UIText.t("1 Hero") if heroes == 1 else UIText.t("%d Heroes") % heroes,
			UIText.t("1 Town") if towns == 1 else UIText.t("%d Towns") % towns,
			UIText.t("1 difficulty won") if won == 1 else UIText.t("%d difficulties won") % won]) \
			+ "\n" + UIText.t("Last played %s") % Time.get_date_string_from_unix_time(FileAccess.get_modified_time(file))


## How far a save has come, to suggest the most played one: Heroes freed, Towns
## unlocked, difficulties won and high scores, each counting one. 0 without a save.
static func progress(file: String) -> int:
	var data: Variant = _read_json(file)
	if not data is Dictionary:
		return 0
	return _count(data, "heroes_freed") + _count(data, "towns_unlocked") + _count(data, "difficulties_won") \
			+ _count(data, "high_scores")


## Whether the playtest's save is the one to suggest over this game's: the one
## with more progress, else the one played last.
static func suggests_playtest(playtest_file: String, stable_file: String) -> bool:
	var ahead := progress(playtest_file) - progress(stable_file)
	if ahead != 0:
		return ahead > 0
	return FileAccess.get_modified_time(playtest_file) >= FileAccess.get_modified_time(stable_file)


static func _count(data: Dictionary, key: String) -> int:
	var list: Variant = data.get(key)
	return list.size() if list is Array else 0


## Takes the finished playtest's save and settings in place of those in
## save_folder (with a trailing "/"), after backing up both games' there. The
## caller then reads them (SaveData.load_save). Returns the backups' folder, or
## "" when the save wasn't taken (a backup or its copy failed); settings that
## can't be copied stay this game's.
static func take_save(playtest: String, save_folder: String) -> String:
	var playtest_saves := save_of(playtest).get_base_dir() + "/"
	var backups := back_up(playtest_saves, GameFolder.install_version(playtest), save_folder,
			GameUpdates.this_version(), save_folder)
	if backups.is_empty():
		return ""
	# The save first, each file through a temp file, so a failed copy leaves it as it was.
	for file: String in GameFolder.CARRIED_FILES:
		for copy: String in ["", SaveData.BACKUP]:
			var to := save_folder + file + copy
			var from := playtest_saves + file + copy
			if not FileAccess.file_exists(from):
				# A settings file the playtest never wrote leaves this game's.
				if file == SaveData.SAVE_FILE:
					DirAccess.remove_absolute(to)
				continue
			var temp := to + TAKING
			var taken := DirAccess.copy_absolute(from, temp) == OK
			if taken:
				DirAccess.remove_absolute(to)
				taken = DirAccess.rename_absolute(temp, to) == OK
			DirAccess.remove_absolute(temp)
			if not taken and file == SaveData.SAVE_FILE and copy.is_empty():
				return ""
	return backups


## The shortcuts that start the playtest install's game (none outside Windows).
static func find_shortcuts(playtest: String) -> Array[String]:
	return _run_shortcuts(playtest, PackedStringArray())


## Points the shortcuts that start the playtest install's game at this
## install's game, with its icon; the Desktop one named for the playtest is named
## for the stable game. Returns those changed.
static func fix_shortcuts(playtest: String) -> Array[String]:
	var exe := ProjectSettings.globalize_path(GameFolder.path(GameFolder.EXE_NAME)).replace("/", "\\")
	var args := PackedStringArray(["-Exe", exe, "-Name", GameFolder.FOLDER_NAME, "-OldName", GameFolder.PLAYTEST_NAME])
	var icon := GameFolder.path(GameFolder.SHORTCUT_ICON)
	if FileAccess.file_exists(icon):
		args.append_array(["-Icon", ProjectSettings.globalize_path(icon).replace("/", "\\")])
	return _run_shortcuts(playtest, args)


# Runs SHORTCUT_PS1 on the playtest's game with the extra arguments; the paths it wrote.
static func _run_shortcuts(playtest: String, extra: PackedStringArray) -> Array[String]:
	var found: Array[String] = []
	if OS.get_name() != "Windows" or playtest.is_empty():
		return found
	var script := FileAccess.open(SHORTCUT_SCRIPT, FileAccess.WRITE)
	if script == null:
		return found
	script.store_string(SHORTCUT_PS1)
	script.close()
	DirAccess.remove_absolute(SHORTCUT_LIST)
	var args := PackedStringArray(["-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass",
			"-File", ProjectSettings.globalize_path(SHORTCUT_SCRIPT),
			"-Target", GameFolder.clean(playtest).path_join(GameFolder.EXE_NAME).replace("/", "\\"),
			"-Out", ProjectSettings.globalize_path(SHORTCUT_LIST)])
	args.append_array(extra)
	OS.execute("powershell", args)
	for line in FileAccess.get_file_as_string(SHORTCUT_LIST).split("\n", false):
		if not line.strip_edges().is_empty():
			found.append(line.strip_edges())
	return found


## Where things stand, for the debug console's playtest_handover.
static func describe() -> String:
	if GameFolder.playtest:
		var stable := GameFolder.find_stable()
		return "Playtest %s previews %s. Stable install: %s (%s); it %s this playtest." % [GameUpdates.this_version(),
				previews(GameUpdates.this_version()), stable if not stable.is_empty() else "none",
				GameFolder.install_version(stable) if not stable.is_empty() else "-",
				"ends" if not stable_install_after(stable).is_empty() else "doesn't end"]
	var found := GameFolder.playtest_install()
	var finished := finished_playtest()
	return "Playtest install: %s (%s); %s. Save offer: %s (asked: %s). Shortcuts asked for: %s. Removal asked for: %s (%s)." % [
			found if not found.is_empty() else "none", GameFolder.install_version(found) if not found.is_empty() else "-",
			"finished: this game ends it" if not finished.is_empty() else "not finished",
			"would be made" if should_offer_save(finished) else "none", GameFolder.last_value(SAVE_ASKED_KEY, "never"),
			GameFolder.last_value(SHORTCUTS_ASKED_KEY, "never"), GameFolder.last_value(REMOVE_ASKED_KEY, "never"),
			"could go now" if not finished.is_empty() and can_remove(finished) else "can't go now"]


# A JSON file, or null when it is missing or not JSON.
static func _read_json(file: String) -> Variant:
	if not FileAccess.file_exists(file):
		return null
	var json := JSON.new()
	return json.data if json.parse(FileAccess.get_file_as_string(file)) == OK else null
