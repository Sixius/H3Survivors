class_name ImporterRunner
extends RefCounted
## Runs the Python asset importer as its own process. It reports through a file,
## which poll() reads.

const SCRIPT_PATH := "res://tools/importer/import_assets.py"
const MAP_PATH := "res://tools/importer/asset_map.json"
const PYTHON_COMMANDS: Array = [["py", "-3"], ["python3"], ["python"]]
## A build without art carries the importer and an embeddable Python packed
## inside. Python can't run from the pack, so both are unpacked to these folders
## in GameFolder, beside the progress file. Once the art is packed, ArtPack.tidy()
## deletes them again.
const BUNDLED_PYTHON := "res://python/python-embed.zip"
const USER_PYTHON := "python/"
const USER_IMPORTER := "importer/"
## In USER_PYTHON: the bundle's size, so a different bundle is unpacked again.
const BUNDLE_MARKER := "bundle_size.txt"
const PROGRESS_FILE := "import_progress.json"

## Bundled Python's first runs, right after unpacking, can be held up by
## antivirus scans: tried this often, this far apart, before giving up.
const PYTHON_TRIES := 4
const PYTHON_RETRY_MSEC := 750

var _pid := -1
## Where this import reports: fixed when it starts, though installing may move
## GameFolder while it runs.
var _progress := ""


## True when nothing has been imported yet, or the asset map has changed since.
## Always false where the importer isn't available, as in a build with the art inside.
static func is_needed() -> bool:
	if not FileAccess.file_exists(SCRIPT_PATH):
		return false
	var report := AssetDB.import_report()
	return report.get("map_version") != JsonFile.load_field(MAP_PATH, "version")


## True when nothing has been imported, as after a skipped or failed first import.
## The menu then only offers to import. False where the importer isn't available.
static func is_missing() -> bool:
	return FileAccess.file_exists(SCRIPT_PATH) and AssetDB.import_report().is_empty()


## The command that starts a usable Python, or [] if there is none.
static func find_python() -> Array:
	if FileAccess.file_exists(BUNDLED_PYTHON):
		var bundled := _unpack_python()
		return [] if bundled.is_empty() else [bundled]
	for command: Array in PYTHON_COMMANDS:
		var args := command.slice(1) + ["-c", "import sys; sys.exit(sys.version_info < (3, 8))"]
		# Windows has a placeholder "python" that exists but fails, so run it.
		if OS.execute(command[0], args) == 0:
			return command
	return []


## The install folder the importer finds by itself, or "".
static func detect(python: Array) -> String:
	var output: Array = []
	if OS.execute(python[0], _arguments(python, ["detect"]), output) != 0:
		return ""
	return str(output[0]).strip_edges()


## Starts the importer on the HoMM3 install at game_dir with the Python command
## from find_python(). False when the process couldn't be started.
func start(python: Array, game_dir: String) -> bool:
	_progress = _progress_path()
	DirAccess.remove_absolute(_progress)
	var progress := ProjectSettings.globalize_path(_progress)
	var command := ["import", "--game", game_dir, "--progress", progress]
	if ArtPack.is_used():
		command += ["--out", ProjectSettings.globalize_path(ArtPack.loose_folder())]
		# Only what changed since the pack's import is redone and written.
		var previous := ArtPack.write_previous()
		if not previous.is_empty():
			command += ["--previous", ProjectSettings.globalize_path(previous)]
	_pid = OS.create_process(python[0], _arguments(python, command))
	return _pid > 0


## True from start() until poll() has reported the end.
func is_running() -> bool:
	return _pid > 0


## {done, total, current} while working, then {finished} or {error} once.
## {} when there is nothing to report yet.
func poll() -> Dictionary:
	if _pid <= 0:
		return {}
	# Checked before reading, so a result written just before exit isn't missed.
	var alive := OS.is_process_running(_pid)
	var state := _read_progress()
	if state.has("finished") or state.has("error"):
		_pid = -1
	elif not alive:
		state = {"error": "the importer stopped unexpectedly (exit code %d)" % OS.get_process_exit_code(_pid)}
		_pid = -1
	return state


## Stops the importer, if it runs. What it wrote so far is left; a later import finishes it.
func cancel() -> void:
	if _pid > 0:
		OS.kill(_pid)
		_pid = -1


# The full argument list: Python's own flags (UTF-8 mode, no .pyc files), the
# importer script, then its command.
static func _arguments(python: Array, command: Array) -> Array:
	return python.slice(1) + ["-X", "utf8", "-B", _script_path()] + command


## In the editor the importer runs where it is. A build unpacks it first, keeping
## its tools/importer/ place so that the project root it works out is USER_IMPORTER.
static func _script_path() -> String:
	if not OS.has_feature("template"):
		return ProjectSettings.globalize_path(SCRIPT_PATH)
	var folder := GameFolder.path(USER_IMPORTER) + SCRIPT_PATH.get_base_dir().trim_prefix("res://")
	DirAccess.make_dir_recursive_absolute(folder)
	for file in DirAccess.get_files_at(SCRIPT_PATH.get_base_dir()):
		var out := FileAccess.open(folder.path_join(file), FileAccess.WRITE)
		if out != null:
			out.store_buffer(FileAccess.get_file_as_bytes(SCRIPT_PATH.get_base_dir().path_join(file)))
	return ProjectSettings.globalize_path(folder.path_join(SCRIPT_PATH.get_file()))


## Unpacks the bundled Python, again when a build brings a different one.
## Returns its python.exe, or "" when it doesn't run.
static func _unpack_python() -> String:
	var python_dir := GameFolder.path(USER_PYTHON)
	var exe := ProjectSettings.globalize_path(python_dir + "python.exe")
	var marker := python_dir + BUNDLE_MARKER
	var size := str(FileAccess.open(BUNDLED_PYTHON, FileAccess.READ).get_length())
	if not FileAccess.file_exists(exe) or FileAccess.get_file_as_string(marker) != size:
		if not _unzip(BUNDLED_PYTHON, python_dir):
			return ""
		var marker_file := FileAccess.open(marker, FileAccess.WRITE)
		marker_file.store_string(size)
		marker_file.close()
	# The embeddable Python only searches the folders its ._pth file names.
	var importer := ProjectSettings.globalize_path(GameFolder.path(USER_IMPORTER) + SCRIPT_PATH.get_base_dir().trim_prefix("res://"))
	for file in DirAccess.get_files_at(python_dir):
		if file.get_extension() == "_pth":
			var pth := FileAccess.get_file_as_string(python_dir + file)
			if not pth.contains(importer):
				var lines := pth.strip_edges() + "\n" + importer + "\n"
				# Closed at once: Python reads it when it starts, just below.
				var pth_file := FileAccess.open(python_dir + file, FileAccess.WRITE)
				pth_file.store_string(lines)
				pth_file.close()
	for attempt in PYTHON_TRIES:
		if OS.execute(exe, ["-c", "import sys"]) == 0:
			return exe
		OS.delay_msec(PYTHON_RETRY_MSEC)
	# Unpacked anew at the next try, should a file of it be broken.
	DirAccess.remove_absolute(marker)
	return ""


# Unpacks every file of the zip into target, keeping its folders. False when
# the zip can't be read or a file can't be written.
static func _unzip(zip_path: String, target: String) -> bool:
	var zip := ZIPReader.new()
	if zip.open(zip_path) != OK:
		return false
	for file in zip.get_files():
		var path := target.path_join(file)
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
		if file.ends_with("/"):
			continue
		var out := FileAccess.open(path, FileAccess.WRITE)
		if out == null:
			zip.close()
			return false
		# False on a full disk: a half file must not count as unpacked.
		if not out.store_buffer(zip.read_file(file)):
			zip.close()
			return false
	zip.close()
	return true


# The importer's progress file, or {} while it is missing or half written.
func _read_progress() -> Dictionary:
	if not FileAccess.file_exists(_progress):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(_progress)) != OK or not json.data is Dictionary:
		return {}
	return json.data


# Where the importer writes its progress, in GameFolder.
static func _progress_path() -> String:
	return GameFolder.path(PROGRESS_FILE)
