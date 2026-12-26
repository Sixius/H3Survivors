class_name ArtPack
extends RefCounted
## The player's imported art and sound kept as two files in GameFolder, instead
## of the thousands the importer writes, so the game's folder copies quickly (as
## to a USB drive). The importer still writes loose files into
## AssetDB.USER_IMPORTED; once an import has finished (its report written),
## pack() stores every file its report lists byte for byte, not compressed, in a
## set of two packs numbered on from the last: FILE_PREFIX + "sound-<number>.pck"
## for SOUND_FOLDERS, FILE_PREFIX + "art-<number>.pck" for the rest and the
## report. A set counts only when both are whole, so new sounds never go with old
## art. root() mounts both at one res:// folder with Godot's own pack loading,
## after which the files are read from them directly, as from disk. tidy() then
## deletes the loose files, older packs and the unpacked Python and importer,
## which are unpacked again if an import is ever needed.
##
## A later import (after the asset map changed) redoes only the jobs that
## changed: write_previous() gives the importer the pack's report (its
## --previous), so it writes only what changed, and pack() takes the rest from
## the pack in use. Until then the loose files are not whole on their own.
##
## Each set is mounted under its own res:// folder (MOUNT_PREFIX<number>/), since
## Godot can't take a pack out again: an older set's files stay listed under its
## own folder, which nothing reads any more once a newer one is in use.
## Only an exported build packs; the project's assets/imported/ stays loose.

const FILE_PREFIX := "imported-"
const FILE_EXTENSION := "pck"
## The two packs of a set, by what they hold.
const ART_KIND := "art"
const SOUND_KIND := "sound"
## The folders that go into the sound pack; everything else is art.
const SOUND_FOLDERS: Array[String] = ["sfx/", "music/"]
const MOUNT_PREFIX := "res://imported_pack_"
## Written under this suffix until whole, so a pack cut short is never used.
const PART_SUFFIX := ".part"
## In GameFolder while an import works on top of the pack: the pack's report,
## for the importer's --previous. While it is there the loose files hold only
## what changed, so they need the pack to be whole.
const PREVIOUS_REPORT := "import_previous.json"

## The set mounted (its art pack), and the root it is mounted at.
static var _file := ""
static var _root := ""


## True when this build keeps the player's art in GameFolder (an exported build without art inside).
static func is_used() -> bool:
	return OS.has_feature("template") and not FileAccess.file_exists(AssetDB.PROJECT_IMPORTED + GameFolder.IMPORT_REPORT)


## The folder the importer writes into, with a trailing "/".
static func loose_folder(folder := "") -> String:
	return _folder(folder) + AssetDB.USER_IMPORTED


## True when the loose folder holds a whole import on its own, which is then
## newer than any pack.
static func has_whole_import(folder := "") -> bool:
	return needs_packing(folder) and not FileAccess.file_exists(_folder(folder) + PREVIOUS_REPORT)


## True when an import has finished into the loose folder, whole on its own or
## on top of the pack, and is waiting to be packed.
static func needs_packing(folder := "") -> bool:
	return FileAccess.file_exists(loose_folder(folder) + GameFolder.IMPORT_REPORT)


## Before an import: writes the pack's report to PREVIOUS_REPORT in GameFolder
## and returns its path, for the importer's --previous; "" (and none written)
## when there is no pack to build on, or loose files whole on their own.
static func write_previous() -> String:
	var path := _folder("") + PREVIOUS_REPORT
	# Asked before the old report goes: with it, loose files a failed packing left
	# are only changes, and must not pass for a whole import.
	var whole := has_whole_import()
	var packed := root()
	if packed.is_empty() or whole:
		DirAccess.remove_absolute(path)
		return ""
	var report := FileAccess.get_file_as_bytes(packed + GameFolder.IMPORT_REPORT)
	if report.is_empty():
		return ""
	# Beside the old one first, which stays if the disk is full.
	var out := FileAccess.open(path + ".part", FileAccess.WRITE)
	if out == null:
		return ""
	var written := out.store_buffer(report)
	out.close()
	if not written or DirAccess.rename_absolute(path + ".part", path) != OK:
		DirAccess.remove_absolute(path + ".part")
		return ""
	return path


## The newest whole set's art pack in the folder (GameFolder.root() when not
## given), or "". set_files() gives both its packs.
static func newest(folder := "") -> String:
	var packs := _packs(folder)
	return packs[-1] if not packs.is_empty() else ""


## Where another folder's imported art can be read (an earlier install's, for the
## install screen's look while updating it): its whole loose import, else its
## newest art pack, mounted without its sounds. "" when it has neither.
static func art_of(folder: String) -> String:
	if not DirAccess.dir_exists_absolute(folder):
		return ""
	if has_whole_import(folder):
		return loose_folder(folder)
	var file := newest(folder)
	if file.is_empty() or not ProjectSettings.load_resource_pack(file, false):
		return ""
	return mount_root(file)


## A set's two packs, [art, sound], from either of them.
static func set_files(file: String) -> Array[String]:
	# get_base_dir() leaves the user folder's own "user://" whole: one more "/" would
	# name the same files otherwise, and tidy() would delete them as an older set.
	var dir := _folder(file.get_base_dir())
	var number := _number(file)
	return [dir + file_name(ART_KIND, number), dir + file_name(SOUND_KIND, number)]


## A pack's file name, such as "imported-art-3.pck".
static func file_name(kind: String, number: Variant) -> String:
	return "%s%s-%s.%s" % [FILE_PREFIX, kind, str(number), FILE_EXTENSION]


## Where the newest set in GameFolder is mounted ("res://imported_pack_<number>/"),
## mounting it the first time. "" when there is none or it can't be opened.
static func root() -> String:
	var file := newest()
	if file != _file:
		_file = file
		_root = ""
		if not file.is_empty() and _mount(file):
			_root = mount_root(file)
	return _root


## The res:// folder a set is mounted at, from either of its packs.
static func mount_root(file: String) -> String:
	return MOUNT_PREFIX + _number(file) + "/"


## True when a file of the import goes into the sound pack.
static func is_sound(relative: String) -> bool:
	return SOUND_FOLDERS.any(func(sound: String) -> bool: return relative.begins_with(sound))


## Packs the finished import into a new set beside the loose folder: its report
## and every file the report lists, from the loose folder, else from the set
## mounted at previous_root (files an import on top of it kept). Safe to run on
## a thread. Returns the new set's art pack, or "" when no import has finished
## or a pack couldn't be written (then nothing changes).
static func pack(folder := "", previous_root := "") -> String:
	var loose := loose_folder(folder)
	if not needs_packing(folder):
		return ""
	var report: Variant = JSON.parse_string(FileAccess.get_file_as_string(loose + GameFolder.IMPORT_REPORT))
	if not report is Dictionary or not report.get("files") is Array:
		return ""
	var files := set_files(_folder(folder) + file_name(ART_KIND, _next_number(folder)))
	var art := PCKPacker.new()
	var sound := PCKPacker.new()
	var whole := (art.pck_start(files[0] + PART_SUFFIX) == OK
			and sound.pck_start(files[1] + PART_SUFFIX) == OK)
	var target := mount_root(files[0])
	# What went into each, [art, sound]: a pack shorter than that was cut short.
	var sizes: Array[int] = [FileAccess.get_size(loose + GameFolder.IMPORT_REPORT), 0]
	whole = whole and art.add_file(target + GameFolder.IMPORT_REPORT, loose + GameFolder.IMPORT_REPORT) == OK
	for item: Variant in report["files"]:
		if not whole:
			break
		var relative := str(item)
		var source := loose + relative
		if not FileAccess.file_exists(source) and not previous_root.is_empty():
			source = previous_root + relative
		# A file in neither place is missing art, as a missing loose file always was.
		if FileAccess.file_exists(source):
			whole = (sound if is_sound(relative) else art).add_file(target + relative, source) == OK
			sizes[1 if is_sound(relative) else 0] += FileAccess.get_size(source)
	whole = whole and art.flush() == OK and sound.flush() == OK
	# A full disk may not fail the flush, and the loose files are deleted after this.
	for i in files.size():
		whole = whole and FileAccess.get_size(files[i] + PART_SUFFIX) >= sizes[i]
	# The sound pack first: the art pack's name makes the set whole.
	whole = whole and DirAccess.rename_absolute(files[1] + PART_SUFFIX, files[1]) == OK
	whole = whole and DirAccess.rename_absolute(files[0] + PART_SUFFIX, files[0]) == OK
	if not whole:
		for file in files:
			DirAccess.remove_absolute(file + PART_SUFFIX)
		DirAccess.remove_absolute(files[1])
		return ""
	return files[0]


## Copies another folder's newest set (a finished playtest's) into this one
## (GameFolder.root() when not given), under its own number, so its art is used
## here without importing it again. Only a set numbered past every pack here can
## come: a set's files are listed under its number's res:// folder, so a lower
## number would be taken for an older set, and a loose import whole on its own
## is newer than any set. Returns the copied art pack, or "" when nothing was
## copied (then nothing changes).
static func take_set(from_folder: String, folder := "") -> String:
	if not DirAccess.dir_exists_absolute(_folder(from_folder)):
		return ""
	var from_art := newest(from_folder)
	if from_art.is_empty() or has_whole_import(folder) or _number(from_art).to_int() < _next_number(folder):
		return ""
	var from := set_files(from_art)
	var files := set_files(_folder(folder) + from_art.get_file())
	var whole := true
	# The sound pack first: the art pack's name makes the set whole.
	for i: int in [1, 0]:
		whole = whole and DirAccess.copy_absolute(from[i], files[i] + PART_SUFFIX) == OK \
				and DirAccess.rename_absolute(files[i] + PART_SUFFIX, files[i]) == OK
	if not whole:
		for file in files:
			DirAccess.remove_absolute(file + PART_SUFFIX)
		DirAccess.remove_absolute(files[1])
		return ""
	return files[0]


## True when the set holds the loose folder's report, byte for byte: checked
## after mounting, before the loose files are let go.
static func matches_loose(file: String, folder := "") -> bool:
	if not _mount(file):
		return false
	var packed := FileAccess.get_file_as_bytes(mount_root(file) + GameFolder.IMPORT_REPORT)
	return not packed.is_empty() and packed == FileAccess.get_file_as_bytes(loose_folder(folder) + GameFolder.IMPORT_REPORT)


## Deletes what the newest set makes spare: older and cut-short packs, the loose
## folder when told (only right after packing it), and the unpacked Python and
## importer when no import is needed. Safe to run on a thread, once nothing
## reads the loose files any more. A file that can't go yet goes next time.
static func tidy(folder := "", loose_too := false, importer_too := true) -> void:
	var newest_art := newest(folder)
	if newest_art.is_empty():
		return
	var keep := set_files(newest_art)
	var dir := _folder(folder)
	for file in DirAccess.get_files_at(dir):
		if file.begins_with(FILE_PREFIX) and not dir + file in keep:
			DirAccess.remove_absolute(dir + file)
	if loose_too:
		DirAccess.remove_absolute(dir + PREVIOUS_REPORT)
		remove_folder(loose_folder(folder))
	if importer_too:
		# The marker first, so Python left half-deleted is unpacked again whole.
		DirAccess.remove_absolute(dir + ImporterRunner.USER_PYTHON + ImporterRunner.BUNDLE_MARKER)
		remove_folder(dir + ImporterRunner.USER_PYTHON)
		remove_folder(dir + ImporterRunner.USER_IMPORTER)


## Deletes a folder and all below it. Never follows a link (a junction): the link
## itself is removed, what it points to stays.
static func remove_folder(path: String) -> void:
	path = path.trim_suffix("/")
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.include_hidden = true
	for file in dir.get_files():
		DirAccess.remove_absolute(path.path_join(file))
	for sub in dir.get_directories():
		if dir.is_link(sub):
			DirAccess.remove_absolute(path.path_join(sub))
		else:
			remove_folder(path.path_join(sub))
	DirAccess.remove_absolute(path)


## What the debug console shows.
static func describe() -> String:
	var file := newest()
	var lines: Array[String] = []
	if file.is_empty():
		lines.append("packs: none")
	else:
		lines.append("packs, mounted at %s:" % root())
		for pack_file in set_files(file):
			lines.append("  %s (%.1f MB)" % [ProjectSettings.globalize_path(pack_file),
					FileAccess.open(pack_file, FileAccess.READ).get_length() / 1048576.0])
	var loose := "none"
	if has_whole_import():
		loose = "whole, waiting to be packed"
	elif needs_packing():
		loose = "the changes of an import on top of the pack, waiting to be packed"
	elif DirAccess.dir_exists_absolute(loose_folder()):
		loose = "an import working or cut short"
	lines.append("loose import: %s" % loose)
	lines.append("art read from: %s" % AssetDB.imported_root())
	return "\n".join(lines)


# The folder with a trailing "/"; GameFolder.root() when none is given.
static func _folder(folder: String) -> String:
	if folder.is_empty():
		return GameFolder.root()
	return folder if folder.ends_with("/") else folder + "/"


# The art packs of whole sets (both packs there), oldest first.
static func _packs(folder: String) -> Array[String]:
	var dir := _folder(folder)
	var found: Array[String] = []
	for file in DirAccess.get_files_at(dir):
		if file.begins_with(FILE_PREFIX + ART_KIND + "-") and file.get_extension() == FILE_EXTENSION:
			if FileAccess.file_exists(set_files(dir + file)[1]):
				found.append(dir + file)
	found.sort_custom(func(a: String, b: String) -> bool: return _number(a).to_int() < _number(b).to_int())
	return found


# "3" from "imported-art-3.pck", or from "imported-sound-3.pck.part".
static func _number(file: String) -> String:
	var name := file.get_file().get_slice(".", 0)
	return name.substr(name.rfind("-") + 1)


# Mounts both packs of a set.
static func _mount(file: String) -> bool:
	var files := set_files(file)
	return ProjectSettings.load_resource_pack(files[0], false) and ProjectSettings.load_resource_pack(files[1], false)


# One past any pack's number in the folder, cut-short ones too, so a new set
# never takes an older one's files or res:// folder.
static func _next_number(folder: String) -> int:
	var highest := 0
	for file in DirAccess.get_files_at(_folder(folder)):
		if file.begins_with(FILE_PREFIX):
			highest = maxi(highest, _number(file).to_int())
	return highest + 1
