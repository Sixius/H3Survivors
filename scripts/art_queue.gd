class_name ArtQueue
extends Node
## Reads animations from disk before they are first used, so their first use
## doesn't hold up a frame (AssetDB.load_ahead). One at a time: a worker thread
## reads and unpacks the picture (nearly all of the time it takes), and the
## main thread then makes the texture and frames, at most one a frame. They wait
## here, not counted as used, until AssetDB.get_frames() first asks for them;
## asked for sooner, they are loaded at once as ever.

## The ids asked for that aren't used yet, the most wanted first.
var _wanted: Array[String] = []
## How many of them, from the first, are kept read.
var _most := 0
## Ids read and not used yet: {frames, folder}.
var _ready_art: Dictionary[String, Dictionary] = {}
## The id the worker thread is reading ("" for none), its task and what it
## fills in: {folder, image, meta}. Only the worker touches it until it is done.
var _reading := ""
var _task := -1
var _read: Dictionary = {}


func _init() -> void:
	# Windows that pause the game are a good time to read.
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)


## Reads the first most of these ids that aren't loaded, in this order, in
## place of what was asked for before. What was read and is no longer among them
## stays until its room is needed, as the Hero may ride back to that ground; no
## more than most are ever kept.
func want(ids: Array[String], most: int) -> void:
	_wanted = ids.filter(func(id: String) -> bool: return not AssetDB.has_frames(id))
	_most = most
	while _ready_art.size() > most:
		_let_go()
	set_process(true)


## The frames read for an id, now used, or null when there are none. One being
## read right now is waited for: that is sooner than starting again.
func take(id: String) -> SpriteFrames:
	if id == _reading:
		_finish()
	_wanted.erase(id)
	if not _ready_art.has(id):
		return null
	var art := _ready_art[id]
	_ready_art.erase(id)
	AssetDB.count_sheet(art["folder"])
	set_process(true)
	return art["frames"]


## Forgets everything asked for and read.
func drop() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	_reading = ""
	_read = {}
	_wanted.clear()
	_ready_art.clear()
	set_process(false)


## The ids read and not used yet.
func ready_ids() -> Array[String]:
	var ids: Array[String] = []
	ids.assign(_ready_art.keys())
	return ids


# Takes in what the worker has read, or else gives it the next.
func _process(_delta: float) -> void:
	if _task >= 0:
		if WorkerThreadPool.is_task_completed(_task):
			_finish()
		return
	for id: String in _wanted.slice(0, _most):
		if _ready_art.has(id):
			continue
		var folder := AssetDB.sheet_folder(id)
		if folder.is_empty():
			# No animation of its own on disk: left to its first use.
			_wanted.erase(id)
			return
		if _ready_art.size() >= _most:
			_let_go()
		_reading = id
		_read = {"folder": folder}
		_task = WorkerThreadPool.add_task(AssetDB.read_sheet.bind(_read), false, "ArtQueue")
		return
	set_process(false)


# Drops one that was read: the longest kept of those no longer wanted, or else
# the least wanted.
func _let_go() -> void:
	var kept := _wanted.slice(0, _most)
	var last := ""
	for id: String in _ready_art:
		if not id in kept:
			_ready_art.erase(id)
			return
		if last.is_empty() or kept.find(id) > kept.find(last):
			last = id
	_ready_art.erase(last)


# Waits for the worker if it isn't done, and makes the frames. Art that can't be
# read is left to its first use, which says what is wrong.
func _finish() -> void:
	WorkerThreadPool.wait_for_task_completion(_task)
	var id := _reading
	var read := _read
	_task = -1
	_reading = ""
	_read = {}
	if not id in _wanted:
		return
	var frames: SpriteFrames = null
	if read.has("image"):
		frames = AssetDB.frames_from(id, read["folder"], read["image"], read["meta"])
	if frames == null:
		_wanted.erase(id)
	else:
		_ready_art[id] = {"frames": frames, "folder": read["folder"]}
