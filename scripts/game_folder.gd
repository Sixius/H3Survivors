class_name GameFolder
extends RefCounted
## Where the game keeps what it writes: the save, the settings, the player's
## imported art, and the importer with its Python. An installed game keeps all of
## it in its own folder, beside its .exe and MARKER; otherwise it is Godot's user
## folder. The install screen (ui/install_place.gd) makes such a folder. A new
## install may keep its save and settings outside its folder instead (MARKER's
## SAVES_OUTSIDE_KEY), so deleting the install leaves them; an update keeps them
## where they are.
##
## The playtest (builds whose project.godot sets PLAYTEST_SETTING: the
## preview-0.6.0 branch's) installs apart from the stable game: into
## PLAYTEST_FOLDER inside an earlier stable install when there is one, else under
## PLAYTEST_NAME in the usual places. It keeps its saves in its own folder (a copy
## of the stable save is carried in when it has none, its imported art likewise,
## and any import is done there), remembers itself in PLAYTEST_LAST_INSTALL so the
## stable game never takes it for its own install, and before it is installed
## works in the user folder's PLAYTEST_FOLDER, never on the stable save.
##
## Installing only ever writes inside the chosen folder. It refuses a HoMM3 folder
## itself and any folder that already holds other files, so a HoMM3 install is
## never changed: inside one, only the new HOMM_FOLDER_NAME folder is added.

const MARKER := "h3survivors_install.json"
## The licence files a build carries and its install writes beside the .exe.
const LICENCE_FILES: Array[String] = ["LICENSE", "THIRD-PARTY.txt"]
## In the user folder: where the game was last installed.
const LAST_INSTALL := "user://install.json"
## The project setting that makes a build the playtest.
const PLAYTEST_SETTING := "application/config/playtest"
## The playtest's folder inside a stable install, and in the user folder before
## it is installed.
const PLAYTEST_FOLDER := "Playtest"
## The playtest's folder names where there is no stable install to go inside.
const PLAYTEST_NAME := "H3 Survivors Playtest"
const PLAYTEST_HOMM_NAME := "H3Survivors Playtest"
## In the user folder: where the playtest was last installed (LAST_INSTALL's keys).
const PLAYTEST_LAST_INSTALL := "user://install_playtest.json"
## The MARKER key, true in a playtest's install.
const PLAYTEST_KEY := "playtest"
## LAST_INSTALL's key for the path of the game that did the last install.
const INSTALLED_FROM_KEY := "from"
## A file name, not words for the player: never passed through UIText.t(), so a
## rewording in ui_texts.json can never rename the installed game.
const EXE_NAME := "H3 Survivors.exe"
## The default install is <LOCALAPPDATA>/Programs/FOLDER_NAME, which needs no
## administrator rights.
const FOLDER_NAME := "H3 Survivors"
## The folder made inside a HoMM3 install.
const HOMM_FOLDER_NAME := "H3Survivors"
## What makes a folder a HoMM3 install: its game and its Data folder. The build
## with art inside has no importer to ask, and only the importer may name the
## archives it needs, so a folder lacking them passes here and the importer says
## which are missing.
const HOMM_EXE := "Heroes3.exe"
const HOMM_DATA := "Data"
## Characters Windows allows in no file or folder name.
const BAD_CHARACTERS := "\"<>|?*"
## Where HoMM3 is often installed, from the asset map's install.candidates.
const HOMM_CANDIDATES: Array[String] = [
	"C:/GOG Games/Heroes of Might and Magic 3 Complete",
	"C:/GOG Games/HoMM 3 Complete",
	"C:/Program Files (x86)/GOG Galaxy/Games/Heroes of Might and Magic 3 Complete",
	"C:/Program Files (x86)/GOG.com/Heroes of Might and Magic III Complete",
]
## What an install carries over, when the new folder has none: the save of game
## 0.4.0 on (SaveData.SAVE_FILE; 0.3's save.json is never carried) and the settings. Taken from an earlier install first, else the user folder.
const CARRIED_FILES: Array[String] = ["save-0.4.json", "settings.json"]
## The folder in root() that holds the save and the settings with their copies.
## Up to game 0.5.7 they lay loose in root(); move_saves() takes them in.
const SAVE_FOLDER := "save/"
# A save or settings file's copies (SaveData.BACKUP, RESET_BACKUP), moved with it.
const _SAVE_COPIES: Array[String] = ["", ".bak", ".reset.bak"]
## Copied last of all, so imported art cut short (the game closed, the disk full)
## lacks it and is imported again instead of being taken as whole.
const IMPORT_REPORT := "import_report.json"
const COPY_CHUNK := 1 << 20
const SHORTCUT_SCRIPT := "user://make_shortcut.ps1"
const SHORTCUT_PS1 := """param([string]$Exe, [string]$Dir, [string]$Name, [string]$Icon = '')
$shell = New-Object -ComObject WScript.Shell
$link = $shell.CreateShortcut((Join-Path ([Environment]::GetFolderPath('Desktop')) "$Name.lnk"))
$link.TargetPath = $Exe
$link.WorkingDirectory = $Dir
if ($Icon) { $link.IconLocation = "$Icon,0" }
$link.Save()
"""
## HoMM3's icon as imported, beside the installed .exe, for the Desktop shortcut.
const SHORTCUT_ICON := "H3 Survivors.ico"
## The sizes in SHORTCUT_ICON. The imported icon is 64 pixels; larger is
## enlarged by whole pixels, smaller made smooth.
const _SHORTCUT_ICON_SIZES: Array[int] = [256, 64, 48, 32, 16]

## In a game run from the editor: the folder in the checkout that holds
## SAVE_FOLDER in place of the user folder, so main and each worktree keep a save
## of their own. Git-ignored; its .gdignore keeps Godot from importing it.
const DEV_FOLDER := "user_data/"
## The MARKER key, true when the install keeps its save and settings in outside's
## SAVE_FOLDER. Installs without it (all up to game 0.5.8) keep them inside.
const SAVES_OUTSIDE_KEY := "saves_outside"
## In SAVE_FOLDER: the save and settings, with their copies, as each version left
## them when an update replaced it, one folder per version (save/versions/0.5.14/).
## Only the VERSIONS_KEPT newest are kept.
const VERSIONS_FOLDER := "versions/"
const VERSIONS_KEPT := 3
## In SAVE_FOLDER: the saves kept when a finished playtest hands over to the
## stable game (PlaytestHandover), one folder per save and time, never removed.
const HANDOVER_FOLDER := "handover/"
## Added to EXE_NAME for the game an update replaces, kept until the new one has
## come up (remove_replaced), so go_back can put it back.
const REPLACED_SUFFIX := ".old"
# How often a rename is tried in put_in_place, and how long between, as a virus
# scanner may hold a new .exe for a moment.
const _PLACE_ATTEMPTS := 10
const _PLACE_RETRY_MSEC := 100

## Where an install that keeps its saves outside keeps them, with a trailing "/":
## the user folder. Tests point it at a folder of their own.
static var outside := "user://"
## True in the playtest: an exported build whose project.godot sets
## PLAYTEST_SETTING. Never in the editor or tests, unless a test sets it.
static var playtest: bool = OS.has_feature("template") and ProjectSettings.get_setting(PLAYTEST_SETTING, false) == true
static var _root := ""


## "user://", or the install folder with a trailing "/" when this is an installed
## game, or once begin_install() has made one.
static func root() -> String:
	if _root.is_empty():
		_root = "user://"
		if OS.has_feature("template"):
			var dir := OS.get_executable_path().get_base_dir()
			if FileAccess.file_exists(dir.path_join(MARKER)):
				_root = dir + "/"
			elif playtest:
				# Not installed yet: apart from the stable game's saves in the user folder.
				_root = "user://" + PLAYTEST_FOLDER + "/"
	return _root


## A file or folder in root(), as "save.json" or "imported/".
static func path(relative: String) -> String:
	return root() + relative


## A file in SAVE_FOLDER, as save_path("settings.json"): in save_root().
static func save_path(file: String) -> String:
	return save_root() + SAVE_FOLDER + file


## The folder (with a trailing "/") holding SAVE_FOLDER: dev_folder() in a game
## run from the editor, else root(), or outside for an install that keeps its
## saves there.
static func save_root() -> String:
	if not is_installed() and not OS.has_feature("template"):
		return dev_folder()
	return save_root_of(root())


## DEV_FOLDER in this checkout, made with its .gdignore when missing.
static func dev_folder() -> String:
	var folder := ProjectSettings.globalize_path("res://").path_join(DEV_FOLDER)
	if not FileAccess.file_exists(folder + ".gdignore"):
		DirAccess.make_dir_recursive_absolute(folder)
		var ignore := FileAccess.open(folder + ".gdignore", FileAccess.WRITE)
		if ignore != null:
			ignore.close()
	return folder


## The folder (with a trailing "/") holding the install's SAVE_FOLDER: outside when
## its MARKER says so, else the folder itself.
static func save_root_of(folder: String) -> String:
	if keeps_saves_outside(folder):
		return outside
	return folder if folder.ends_with("/") else folder + "/"


## True when the folder is an install whose MARKER keeps its saves outside.
static func keeps_saves_outside(folder: String) -> bool:
	if folder.begins_with("user://") or clean(folder).is_empty():
		return false
	return _read_json(clean(folder).path_join(MARKER)).get(SAVES_OUTSIDE_KEY, false) == true


## True when version a ("0.5.10") is later than b ("0.5.8"); "" is the earliest.
static func version_newer(a: String, b: String) -> bool:
	var left := a.split(".", false)
	var right := b.split(".", false)
	for index in maxi(left.size(), right.size()):
		var x := int(left[index]) if index < left.size() else 0
		var y := int(right[index]) if index < right.size() else 0
		if x != y:
			return x > y
	return false


## Moves the save and settings files of game 0.5.7 and before, with their copies,
## from the folder (with a trailing "/") into its SAVE_FOLDER. Each file is moved
## only when SAVE_FOLDER has no such file yet, so a newer one is never replaced.
static func move_saves(folder := root()) -> void:
	for file in CARRIED_FILES:
		var into := folder + SAVE_FOLDER
		if not FileAccess.file_exists(folder + file) or FileAccess.file_exists(into + file):
			continue
		DirAccess.make_dir_recursive_absolute(into)
		for copy in _SAVE_COPIES:
			if not FileAccess.file_exists(folder + file + copy) or FileAccess.file_exists(into + file + copy):
				continue
			if DirAccess.rename_absolute(folder + file + copy, into + file + copy) != OK:
				# Left where it was when it can't be moved; a copy is read instead.
				DirAccess.copy_absolute(folder + file + copy, into + file + copy)


## True when this game runs from an install (or has just made one).
static func is_installed() -> bool:
	return not root().begins_with("user://")


## True when the install screen should come up: an exported game not run from an install.
static func should_offer() -> bool:
	return OS.has_feature("template") and not is_installed()


## Where the install screen suggests: <LOCALAPPDATA>/Programs/H3 Survivors
## (PLAYTEST_NAME for the playtest).
static func default_folder() -> String:
	return _programs().path_join(PLAYTEST_NAME if playtest else FOLDER_NAME)


# <LOCALAPPDATA>/Programs, where no administrator rights are needed.
static func _programs() -> String:
	var base := OS.get_environment("LOCALAPPDATA").replace("\\", "/")
	if base.is_empty():
		base = OS.get_data_dir()
	return base.path_join("Programs")


## The name of the folder made inside a HoMM3 folder.
static func homm_folder_name() -> String:
	return PLAYTEST_HOMM_NAME if playtest else HOMM_FOLDER_NAME


## The install folder inside a HoMM3 folder.
static func in_homm(homm: String) -> String:
	return clean(homm).path_join(homm_folder_name())


## The playtest's folder inside a stable install, or "" for none.
static func playtest_in(stable: String) -> String:
	stable = clean(stable)
	return "" if stable.is_empty() else stable.path_join(PLAYTEST_FOLDER)


## Whether the folder is the playtest's place inside a stable install.
static func is_playtest_place(folder: String) -> bool:
	folder = clean(folder)
	return playtest and folder.get_file() == PLAYTEST_FOLDER and is_install(folder.get_base_dir()) \
			and not is_playtest_install(folder.get_base_dir())


## Whether the folder holds a playtest's install (its MARKER says so).
static func is_playtest_install(folder: String) -> bool:
	return is_install(folder) and _read_json(clean(folder).path_join(MARKER)).get(PLAYTEST_KEY, false) == true


## The playtest's install found on this computer, or "": where the playtest was
## last installed (PLAYTEST_LAST_INSTALL), else the Playtest folder inside this
## install. Read by the stable game too: both share the user folder.
static func playtest_install() -> String:
	var places: Array[String] = [str(_read_json(PLAYTEST_LAST_INSTALL).get("folder", ""))]
	if is_installed():
		places.append(playtest_in(root()))
	for folder in places:
		if is_playtest_install(folder):
			return clean(folder)
	return ""


## The stable game's install found on this computer, or "": where it was last
## installed, its default folder, then its folder inside HoMM3. Never a playtest's.
static func find_stable(imported_from := "") -> String:
	var places: Array[String] = [str(_read_json(LAST_INSTALL).get("folder", "")), _programs().path_join(FOLDER_NAME)]
	var homm := find_homm(imported_from)
	if not homm.is_empty():
		places.append(clean(homm).path_join(HOMM_FOLDER_NAME))
	for folder in places:
		if is_install(folder) and not is_playtest_install(folder):
			return clean(folder)
	return ""


## Whether the folder is a HoMM3 install (its game and Data folder are there).
static func is_homm(folder: String) -> bool:
	folder = clean(folder)
	if folder.is_empty():
		return false
	return FileAccess.file_exists(folder.path_join(HOMM_EXE)) and DirAccess.dir_exists_absolute(folder.path_join(HOMM_DATA))


## The HoMM3 folder that is this folder or holds it, however deep, or "".
static func homm_above(folder: String) -> String:
	folder = clean(folder)
	while not folder.is_empty():
		if is_homm(folder):
			return folder
		var up := folder.get_base_dir()
		if up == folder:
			break
		folder = up
	return ""


## A HoMM3 folder found on this computer, or "": the one around this install
## first, then the last import's (imported_from), then the usual places. Names no
## autoload, since SaveData uses this class while autoloads are still being made.
static func find_homm(imported_from := "") -> String:
	var around := homm_around()
	if not around.is_empty():
		return around
	if is_homm(imported_from):
		return imported_from
	for candidate in HOMM_CANDIDATES:
		if is_homm(candidate):
			return candidate
	return ""


## The HoMM3 folder this game is installed in, or "".
static func homm_around() -> String:
	if not is_installed():
		return ""
	var parent := root().trim_suffix("/").get_base_dir()
	return parent if is_homm(parent) else ""


## Why the game can't be installed in this folder, or "" when it can.
static func problem(folder: String) -> String:
	folder = clean(folder)
	if folder.is_empty():
		return UIText.t("Choose a folder.")
	if not folder.is_absolute_path() or folder.begins_with("res://") or folder.begins_with("user://"):
		return UIText.t("Give the whole path, starting with the drive, such as C:/Games/%s.") % FOLDER_NAME
	for character in BAD_CHARACTERS:
		if folder.contains(character):
			return UIText.t("Windows allows no %s in a folder's name.") % character
	if is_homm(folder):
		return UIText.t("That is the Heroes III folder itself. The game goes into a new folder inside it, %s.") % HOMM_FOLDER_NAME
	# Anywhere else inside HoMM3 would add more than the one folder, or mix with
	# its own folders. An install already there (MARKER) can be updated.
	var homm := homm_above(folder.get_base_dir())
	if (not homm.is_empty() and folder != in_homm(homm) and not is_playtest_place(folder)
			and not (folder.get_base_dir() == homm and FileAccess.file_exists(folder.path_join(MARKER)))):
		return UIText.t("Inside Heroes III, the game goes straight into %s.") % in_homm(homm)
	# The marker alone, as an install cut short has no .exe yet. The stable game may
	# go over a playtest: it mends a folder an earlier playtest took.
	if playtest and FileAccess.file_exists(folder.path_join(MARKER)) \
			and _read_json(folder.path_join(MARKER)).get(PLAYTEST_KEY, false) != true:
		return UIText.t("The stable game is installed there. The playtest goes into a folder of its own, such as %s.") % playtest_in(folder)
	# Only the newer game goes over a newer install: an older one couldn't read its save.
	var this: String = ProjectSettings.get_setting("application/config/version", "")
	# A playtest of this version or an earlier one isn't newer (0.7.0.5 before 0.7.0).
	var ended := not playtest and is_playtest_install(folder) and PlaytestHandover.ends(this, install_version(folder))
	if not ended and version_newer(install_version(folder), this):
		return UIText.t("H3 Survivors %s is installed there, newer than this version (%s). Start that one instead.") % [
				install_version(folder), this]
	if DirAccess.dir_exists_absolute(folder) and not FileAccess.file_exists(folder.path_join(MARKER)):
		if not DirAccess.get_files_at(folder).is_empty() or not DirAccess.get_directories_at(folder).is_empty():
			return UIText.t("That folder already holds other files. Choose a new or empty folder.")
	return ""


## Starts installing into the folder: makes it with MARKER, carries over the
## save and settings (into SAVE_FOLDER) and imported art when the folder has none, from carry_from (an
## earlier install elsewhere) first, else from the user folder (a playtest: from
## an uninstalled one's kept save when that has more progress), and from then on
## keeps this session's files there too (root()). Updating an install keeps its
## own. A new install keeps its saves outside when saves_outside is true (then
## they are carried into outside's SAVE_FOLDER when it has none); an update keeps
## them where they were. The .exe is copied next, by copy_game(). Returns "" or
## what went wrong.
static func begin_install(folder: String, carry_from := "", saves_outside := false) -> String:
	folder = clean(folder)
	var why := problem(folder)
	if not why.is_empty():
		return why
	DirAccess.make_dir_recursive_absolute(folder)
	var now := Time.get_datetime_string_from_system()
	var marker := {"version": ProjectSettings.get_setting("application/config/version", ""), "installed": now}
	# Updating an install keeps when it was first installed.
	var before := _read_json(folder.path_join(MARKER))
	var replaced := str(before.get("version", ""))
	if before.has("installed"):
		marker["installed"] = before["installed"]
		marker["updated"] = now
		saves_outside = before.get(SAVES_OUTSIDE_KEY, false) == true
	if playtest:
		# Its own saves, in its own folder: the stable game's are only copied.
		saves_outside = false
		marker[PLAYTEST_KEY] = true
	marker[SAVES_OUTSIDE_KEY] = saves_outside
	if not _write_json(folder.path_join(MARKER), marker):
		return UIText.t("Windows didn't let the game write there (it may need administrator rights). Choose another folder.")
	# Updating an install of game 0.5.7 or before: its own save goes into SAVE_FOLDER.
	move_saves(folder + "/")
	# The save as the replaced version left it, kept apart from the save's other copies.
	if before.has("installed") and not replaced.is_empty() and replaced != marker["version"]:
		var saves := save_root_of(folder) + SAVE_FOLDER
		# Installing again after a failed try: this game may have written the save
		# since, and the copy kept then is the only one the replaced game can read.
		var kept := _save_version(saves + VERSIONS_FOLDER + replaced + "/")
		if kept < 0 or _save_version(saves) <= kept:
			keep_version_save(saves, replaced)
	# Each with a trailing "/"; SAVE_FOLDER first, then loose as up to game 0.5.7.
	var sources: Array[String] = [outside + SAVE_FOLDER, outside]
	carry_from = clean(carry_from)
	if is_install(carry_from) and carry_from.simplify_path() != folder.simplify_path():
		sources.push_front(carry_from + "/")
		sources.push_front(save_root_of(carry_from) + SAVE_FOLDER)
	var save_folder := save_root_of(folder) + SAVE_FOLDER
	if playtest and not FileAccess.file_exists(save_folder + SaveData.SAVE_FILE):
		var at := sources.find_custom(func(source: String) -> bool: return FileAccess.file_exists(source + SaveData.SAVE_FILE))
		var kept := PlaytestHandover.kept_save_over(sources[at] + SaveData.SAVE_FILE if at >= 0 else "")
		if kept.is_empty():
			PlaytestHandover.back_up_kept_save()
		else:
			sources.push_front(kept.get_base_dir() + "/")
	for file in CARRIED_FILES:
		for source in sources:
			if source == save_folder:
				continue
			if not FileAccess.file_exists(save_folder + file) and FileAccess.file_exists(source + file):
				DirAccess.make_dir_recursive_absolute(save_folder)
				DirAccess.copy_absolute(source + file, save_folder + file)
	sources = [outside]
	if is_install(carry_from) and carry_from.simplify_path() != folder.simplify_path():
		sources.push_front(carry_from + "/")
	# The imported art, when the folder has none: the first source's whole loose
	# import (newer than its packs) or else its art and sound packs (ArtPack).
	if ArtPack.newest(folder).is_empty() and not ArtPack.has_whole_import(folder):
		for source in sources:
			if ArtPack.has_whole_import(source):
				# Imported art counts only when whole: its report is copied last.
				_copy_folder(ArtPack.loose_folder(source), ArtPack.loose_folder(folder), IMPORT_REPORT)
				break
			var pack := ArtPack.newest(source)
			if not pack.is_empty():
				# The sound pack first: the art pack's name makes the set whole.
				var files := ArtPack.set_files(pack)
				if _copy_whole(files[1], folder.path_join(files[1].get_file())):
					_copy_whole(files[0], folder.path_join(files[0].get_file()))
				break
	_root = folder + "/"
	return ""


## Copies the running .exe into the folder as EXE_NAME, under a .part name until
## it is whole and the same as the game copied. Safe to run on a
## thread; progress is called with 0.0 to 1.0. Returns "" or what went wrong.
static func copy_game(folder: String, progress: Callable) -> String:
	var exe := OS.get_executable_path()
	folder = clean(folder)
	var target := folder.path_join(EXE_NAME)
	if exe.simplify_path() == target.simplify_path():
		return ""
	if exe_in_use(folder):
		return UIText.t("The installed game is running. Close it and install again.")
	var part := target + ".part"
	var why := copy_checked(exe, part, progress)
	if not why.is_empty():
		return why
	# Looked at again: Windows lets a running game be renamed, so put_in_place wouldn't notice.
	if exe_in_use(folder):
		DirAccess.remove_absolute(part)
		return UIText.t("The installed game is running. Close it and install again.")
	if not put_in_place(part, target):
		return UIText.t("The game could not be copied there.")
	_write_licences(folder)
	return ""


## Copies the file source to part, then reads part back: it must have source's
## SHA-256, else it is removed. progress is called with 0.0 to 1.0. Returns "" or
## what went wrong.
static func copy_checked(source: String, part: String, progress: Callable) -> String:
	var from := FileAccess.open(source, FileAccess.READ)
	var to := FileAccess.open(part, FileAccess.WRITE)
	if from == null or to == null:
		return UIText.t("The game could not be copied there.")
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	var total := maxi(from.get_length(), 1)
	while from.get_position() < from.get_length():
		var chunk := from.get_buffer(COPY_CHUNK)
		hashing.update(chunk)
		to.store_buffer(chunk)
		if to.get_error() != OK:
			to.close()
			DirAccess.remove_absolute(part)
			return UIText.t("The game could not be copied there. Is the disk full?")
		progress.call(float(from.get_position()) / total)
	to.close()
	from.close()
	if GameUpdates.file_sha256(part) != hashing.finish().hex_encode():
		DirAccess.remove_absolute(part)
		return UIText.t("The game copied there came out different. Install again.")
	return ""


## Moves the whole file part to target. A file already there stays beside it
## (REPLACED_SUFFIX) for go_back, until remove_replaced, and is put back when part
## can't take its place; then part is removed and this is false. An older kept
## file is only ever deleted while target is there, as it may be the only game left.
static func put_in_place(part: String, target: String) -> bool:
	var old := target + REPLACED_SUFFIX
	if FileAccess.file_exists(target):
		if (FileAccess.file_exists(old) and DirAccess.remove_absolute(old) != OK) or not _rename(target, old):
			DirAccess.remove_absolute(part)
			return false
	if not _rename(part, target):
		if FileAccess.file_exists(old) and not FileAccess.file_exists(target):
			_rename(old, target)
		DirAccess.remove_absolute(part)
		return false
	return true


# Renames a file, trying again a few times while another program holds it.
static func _rename(from: String, to: String) -> bool:
	for attempt in _PLACE_ATTEMPTS:
		if DirAccess.rename_absolute(from, to) == OK:
			return true
		if not FileAccess.file_exists(from):
			return false
		OS.delay_msec(_PLACE_RETRY_MSEC)
	return false


# The licence files the build carries (tools/build/export_exe.sh), beside the
# installed .exe. A file that can't be written is left out: the Credits show
# the same notices.
static func _write_licences(folder: String) -> void:
	for file: String in LICENCE_FILES:
		var text := FileAccess.get_file_as_string("res://" + file)
		if text.is_empty():
			continue
		var out := FileAccess.open(folder.path_join(file + (".txt" if file.get_extension().is_empty() else "")), FileAccess.WRITE)
		if out != null:
			out.store_string(text)


## True when the install's game can't be written to, as while it runs. False
## when it isn't there or is this game itself.
static func exe_in_use(folder: String) -> bool:
	var target := clean(folder).path_join(EXE_NAME)
	if not FileAccess.file_exists(target) or target.simplify_path() == OS.get_executable_path().simplify_path():
		return false
	# Opening for writing changes nothing, and Windows refuses it for a running game.
	var file := FileAccess.open(target, FileAccess.READ_WRITE)
	if file == null:
		return true
	file.close()
	return false


## Takes an update back that never came up (GameUpdates.start_awaited): the game
## it replaced (REPLACED_SUFFIX) gets its place again, with its marker (as text)
## and the save it left, kept by begin_install(). The save as the update left it
## goes into VERSIONS_FOLDER under the update's version. Returns "" or what went wrong.
static func go_back(folder: String, marker: String) -> String:
	folder = clean(folder)
	var target := folder.path_join(EXE_NAME)
	var old := target + REPLACED_SUFFIX
	if not FileAccess.file_exists(old):
		return UIText.t("The old version is no longer there.")
	if exe_in_use(folder):
		return UIText.t("The installed game is running. Close it first.")
	var aside := target + ".part"
	DirAccess.remove_absolute(aside)
	if FileAccess.file_exists(target) and not _rename(target, aside):
		return UIText.t("Windows didn't let the game write there.")
	if not _rename(old, target):
		_rename(aside, target)
		return UIText.t("Windows didn't let the game write there.")
	DirAccess.remove_absolute(aside)
	var version := install_version(folder)
	var data: Variant = JSON.parse_string(marker)
	var replaced := str(data.get("version", "")) if data is Dictionary else ""
	var saves := save_root_of(folder) + SAVE_FOLDER
	var kept := saves + VERSIONS_FOLDER + replaced + "/"
	# With no save in kept, there was none or it couldn't be copied: the present one stays.
	if not replaced.is_empty() and replaced != version and FileAccess.file_exists(kept + CARRIED_FILES[0]) \
			and copy_saves(saves, saves + VERSIONS_FOLDER + version + "/"):
		copy_saves(kept, saves)
	var file := FileAccess.open(folder.path_join(MARKER), FileAccess.WRITE)
	if file != null:
		file.store_string(marker)
	return ""


## Deletes the game an update replaced, once the new one is known to work; never
## while it is the only game there.
static func remove_replaced(folder: String) -> void:
	var target := clean(folder).path_join(EXE_NAME)
	if FileAccess.file_exists(target) and FileAccess.file_exists(target + REPLACED_SUFFIX):
		DirAccess.remove_absolute(target + REPLACED_SUFFIX)


## Copies the save and settings files in save_folder (with a trailing "/"), with
## their copies, into VERSIONS_FOLDER's folder for the version, replacing what it
## held, then keeps only the VERSIONS_KEPT newest versions.
## The folder is made even with no save, which then counts as "no save yet".
## False when a file couldn't be copied.
static func keep_version_save(save_folder: String, version: String) -> bool:
	var whole := copy_saves(save_folder, save_folder + VERSIONS_FOLDER + version + "/")
	var versions := version_saves(save_folder)
	for old: String in versions.slice(VERSIONS_KEPT):
		if old != version:
			var dir := save_folder + VERSIONS_FOLDER + old + "/"
			for file in DirAccess.get_files_at(dir):
				DirAccess.remove_absolute(dir + file)
			DirAccess.remove_absolute(dir)
	return whole


## Copies the save and settings files in save_folder (with a trailing "/"), with
## their copies, into the folder into (with a trailing "/"; made, even with no
## save), replacing what it held of them. False when a file couldn't be copied.
static func copy_saves(save_folder: String, into: String) -> bool:
	DirAccess.make_dir_recursive_absolute(into)
	var whole := true
	for file in CARRIED_FILES:
		for copy in _SAVE_COPIES:
			DirAccess.remove_absolute(into + file + copy)
			if FileAccess.file_exists(save_folder + file + copy):
				whole = DirAccess.copy_absolute(save_folder + file + copy, into + file + copy) == OK and whole
	return whole


# The save version of the save in a folder (with a trailing "/") or of its copy,
# the higher one; -1 when neither can be read.
static func _save_version(save_folder: String) -> int:
	var highest := -1
	for copy: String in ["", _SAVE_COPIES[1]]:
		var version: Variant = _read_json(save_folder + CARRIED_FILES[0] + copy).get("version")
		if version is float:
			highest = maxi(highest, int(version))
	return highest


## The versions with a folder in save_folder's VERSIONS_FOLDER, newest first.
static func version_saves(save_folder: String) -> Array[String]:
	var found: Array[String] = []
	if DirAccess.dir_exists_absolute(save_folder + VERSIONS_FOLDER):
		found.assign(DirAccess.get_directories_at(save_folder + VERSIONS_FOLDER))
	found.sort_custom(func(a: String, b: String) -> bool: return version_newer(a, b))
	return found


## After copy_game(): remembers the install, and adds the Desktop shortcut when asked.
static func finish_install(folder: String, desktop_shortcut: bool) -> void:
	folder = clean(folder)
	var last := _last()
	last["folder"] = folder
	# The game that installed it, so GameUpdates can look beside it for the next one.
	last[INSTALLED_FROM_KEY] = OS.get_executable_path()
	_write_json(last_install_file(), last)
	if desktop_shortcut:
		# With HoMM3's icon when the art is already imported (an update);
		# otherwise AssetDB gives it to the shortcut once it is.
		var icon := AssetDB.window_icon()
		if icon != null:
			refresh_shortcut_icon(icon)
		make_shortcut(folder.path_join(EXE_NAME))


## An installed game whose folder was moved by hand, as it starts: remembers where
## it is now, so the next build offers to update it. While the folder remembered
## still holds an install, that one stays.
static func note_moved() -> void:
	var here := clean(root())
	if is_installed() and is_install(here) and last_install().is_empty():
		set_last_value("folder", here)


## A key of LAST_INSTALL, or default.
static func last_value(key: String, default: Variant = null) -> Variant:
	return _last().get(key, default)


## Sets a key of LAST_INSTALL.
static func set_last_value(key: String, value: Variant) -> void:
	var last := _last()
	last[key] = value
	_write_json(last_install_file(), last)


## Where this game remembers its last install: LAST_INSTALL, or
## PLAYTEST_LAST_INSTALL for the playtest.
static func last_install_file() -> String:
	return PLAYTEST_LAST_INSTALL if playtest else LAST_INSTALL


## The folder of the last install when its game is still there, or "".
static func last_install() -> String:
	var folder: String = _last().get("folder", "")
	if folder.is_empty() or not FileAccess.file_exists(folder.path_join(EXE_NAME)):
		return ""
	return folder if FileAccess.file_exists(folder.path_join(MARKER)) else ""


## True when the folder holds a whole install: MARKER and the game.
static func is_install(folder: String) -> bool:
	folder = clean(folder)
	return (not folder.is_empty() and FileAccess.file_exists(folder.path_join(MARKER))
			and FileAccess.file_exists(folder.path_join(EXE_NAME)))


## The game version an install's MARKER names, or "" when it names none.
static func install_version(folder: String) -> String:
	return str(_read_json(clean(folder).path_join(MARKER)).get("version", ""))


## An earlier install found on this computer, or "": the first of the places that
## holds one. With no places given: the last install, the default folder, then
## the folder inside the HoMM3 folder find_homm(imported_from) finds.
static func find_install(places: Array[String] = [], imported_from := "") -> String:
	if places.is_empty():
		places = [last_install(), playtest_in(find_stable(imported_from)) if playtest else "", default_folder()]
		var homm := find_homm(imported_from)
		if not homm.is_empty():
			places.append(in_homm(homm))
	for folder in places:
		if is_install(folder):
			return clean(folder)
	return ""


## A Desktop shortcut to the .exe, made by PowerShell. False when that failed or
## this isn't Windows.
static func make_shortcut(exe: String) -> bool:
	if OS.get_name() != "Windows":
		return false
	var script := FileAccess.open(SHORTCUT_SCRIPT, FileAccess.WRITE)
	if script == null:
		return false
	script.store_string(SHORTCUT_PS1)
	script.close()
	var args := ["-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass",
			"-File", ProjectSettings.globalize_path(SHORTCUT_SCRIPT),
			"-Exe", exe.replace("/", "\\"), "-Dir", exe.get_base_dir().replace("/", "\\"),
			"-Name", _shortcut_name()]
	var icon := exe.get_base_dir().path_join(SHORTCUT_ICON)
	if FileAccess.file_exists(icon):
		args.append_array(["-Icon", icon.replace("/", "\\")])
	return OS.execute("powershell", args) == 0


## Gives the Desktop shortcut HoMM3's icon (image, as imported): writes
## SHORTCUT_ICON beside the last install's .exe and, when that file is new or
## changed and the shortcut is there, makes the shortcut again with it. Only in
## an exported game, so editor runs and tests leave a real install alone.
static func refresh_shortcut_icon(image: Image) -> void:
	if not OS.has_feature("template") or OS.get_name() != "Windows":
		return
	var folder := last_install()
	if folder.is_empty():
		return
	var icon := folder.path_join(SHORTCUT_ICON)
	var bytes := _ico_bytes(image)
	if FileAccess.get_file_as_bytes(icon) == bytes:
		return
	var file := FileAccess.open(icon, FileAccess.WRITE)
	if file == null:
		return
	file.store_buffer(bytes)
	file.close()
	if FileAccess.file_exists(OS.get_system_dir(OS.SYSTEM_DIR_DESKTOP).path_join(_shortcut_name() + ".lnk")):
		make_shortcut(folder.path_join(EXE_NAME))


# The Desktop shortcut's name: the playtest's own, so it never replaces the stable game's.
static func _shortcut_name() -> String:
	return PLAYTEST_NAME if playtest else FOLDER_NAME


# An .ico of PNG pictures (as Windows reads since Vista), in _SHORTCUT_ICON_SIZES.
static func _ico_bytes(image: Image) -> PackedByteArray:
	var pictures: Array[PackedByteArray] = []
	for size in _SHORTCUT_ICON_SIZES:
		var copy := image.duplicate() as Image
		copy.convert(Image.FORMAT_RGBA8)
		copy.resize(size, size, Image.INTERPOLATE_NEAREST if size >= copy.get_width() else Image.INTERPOLATE_LANCZOS)
		pictures.append(copy.save_png_to_buffer())
	var out := StreamPeerBuffer.new()
	out.put_u16(0)
	out.put_u16(1)
	out.put_u16(pictures.size())
	var offset := 6 + 16 * pictures.size()
	for i in pictures.size():
		var size: int = _SHORTCUT_ICON_SIZES[i]
		out.put_u8(size % 256)
		out.put_u8(size % 256)
		out.put_u16(0)
		out.put_u16(1)
		out.put_u16(32)
		out.put_u32(pictures[i].size())
		out.put_u32(offset)
		offset += pictures[i].size()
	for picture in pictures:
		out.put_data(picture)
	return out.data_array


## The folder as the game keeps it: trimmed, without the quotes Windows' "Copy as
## path" puts round it, forward slashes, no trailing slash but on a drive (C:/).
static func clean(folder: String) -> String:
	folder = folder.strip_edges()
	if folder.length() >= 2 and folder[0] == folder[-1] and (folder[0] == "\"" or folder[0] == "'"):
		folder = folder.substr(1, folder.length() - 2).strip_edges()
	folder = folder.replace("\\", "/")
	while folder.length() > 1 and folder.ends_with("/") and not folder.ends_with(":/"):
		folder = folder.left(-1)
	# A bare drive, as C:, is C:/.
	if folder.length() == 2 and folder[1] == ":":
		folder += "/"
	return folder


# Copies a folder and all below it; the top folder's file named last, if any,
# goes after everything else, and only when everything else was copied.
static func _copy_folder(from: String, to: String, last := "") -> bool:
	DirAccess.make_dir_recursive_absolute(to)
	var whole := true
	for file in DirAccess.get_files_at(from):
		if file != last:
			whole = DirAccess.copy_absolute(from.path_join(file), to.path_join(file)) == OK and whole
	for sub in DirAccess.get_directories_at(from):
		whole = _copy_folder(from.path_join(sub), to.path_join(sub)) and whole
	if whole and not last.is_empty() and FileAccess.file_exists(from.path_join(last)):
		whole = DirAccess.copy_absolute(from.path_join(last), to.path_join(last)) == OK
	return whole


# Copies a file under its ArtPack.PART_SUFFIX name until it is whole.
static func _copy_whole(from: String, to: String) -> bool:
	var part := to + ArtPack.PART_SUFFIX
	if DirAccess.copy_absolute(from, part) != OK or DirAccess.rename_absolute(part, to) != OK:
		DirAccess.remove_absolute(part)
		return false
	return true


# LAST_INSTALL's contents, {} when there is none.
static func _last() -> Dictionary:
	return _read_json(last_install_file())


# A JSON object from a file, {} when it is missing or not an object.
static func _read_json(file_path: String) -> Dictionary:
	if not FileAccess.file_exists(file_path):
		return {}
	# JSON.parse_string would print an engine error for a file that isn't JSON.
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(file_path)) != OK:
		return {}
	return json.data if json.data is Dictionary else {}


# Writes a JSON object to a file; false when the file couldn't be opened.
static func _write_json(file_path: String, data: Dictionary) -> bool:
	var file := FileAccess.open(file_path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data, "\t"))
	return true
