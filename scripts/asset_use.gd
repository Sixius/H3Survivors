class_name AssetUse
## Which imported files the game has loaded while played, for the asset browser
## (tools/assets_page.py): kept in user://asset_use.json and added to every
## session, so files never seen there are likely unused. Runs without a window
## (tests, autoplay) aren't counted, since they load what no player sees, unless
## the environment variable H3_ASSET_USE names a file for them: then the run counts
## into that file instead, window or not (tools/asset-sweep.ps1, the bot and the
## window tools playing the game through).

const PATH := "user://asset_use.json"
## The environment variable naming a file of a tool's own run to count into.
const ENV := "H3_ASSET_USE"

## Tests point this at a file of their own.
static var path := PATH
static var _on := false
static var _root := ""
static var _seen: Dictionary[String, bool] = {}


## Starts counting, below the imported art's folder; on is false without a window.
static func start(root: String, on := DisplayServer.get_name() != "headless") -> void:
	_root = root
	_on = on
	_seen.clear()
	var own := OS.get_environment(ENV)
	if not own.is_empty():
		path = own
		_on = true


## The imported art is read from elsewhere from now on (a new art pack, an
## install): files are counted below it, and what was seen stays.
static func follow(root: String) -> void:
	_root = root


## A file was loaded: counted by its path below the imported folder.
static func seen(file: String) -> void:
	if _on and file.begins_with(_root):
		_seen[file.trim_prefix(_root)] = true


## How many files this session has loaded.
static func count() -> int:
	return _seen.size()


## Adds this session's files to the file, each with the date it was first seen.
static func save() -> void:
	if not _on or _seen.is_empty():
		return
	var kept := JsonFile.load_dict(path) if FileAccess.file_exists(path) else {}
	var files: Dictionary = kept.get("files", {})
	var today := Time.get_date_string_from_system()
	for file: String in _seen:
		if not files.has(file):
			files[file] = today
	kept["files"] = files
	if not kept.has("since"):
		kept["since"] = today
	var out := FileAccess.open(path, FileAccess.WRITE)
	if out != null:
		out.store_string(JSON.stringify(kept, "", false))
