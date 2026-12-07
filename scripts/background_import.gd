class_name BackgroundImport
extends CanvasLayer
## Runs the asset importer while the player goes on using the menus, and shows
## how far it is in a small line at the top right, or just above the top right
## of a screen's art (ART_GROUP), as the main menu's. When it is done the loaded
## art is dropped, so what is shown next uses the new files. The importer only
## swaps in whole files and keeps its report until the end, so the old art
## stays usable meanwhile. In a build that keeps the player's art, the import
## redoes only what changed since the art pack's, then a new pack is made on a
## thread (ArtPack) from the new files and the old pack's, and only then is the
## new art used and finished emitted; the loose files are deleted after. An
## import left loose by an older build is packed at the next start.

## {done, total, current} while working.
signal progressed(state: Dictionary)
signal finished
signal failed(error: String)

## False while a screen shows the progress itself, as the import window does.
var show_progress := true:
	set(value):
		show_progress = value
		_label.visible = value and is_running() and not _label.text.is_empty()

## A Control in this group (the main menu's art) has the progress lines just above
## its top right corner, right-aligned to its edge, when there is room above it.
const ART_GROUP := &"progress_line_art"
## The gap between the art and the lines, in pixels.
const ART_GAP := 2.0

var _runner := ImporterRunner.new()
var _label := Label.new()
## Packs the art, then deletes what that made spare (ArtPack.tidy()).
var _packer: Thread
var _tidier: Thread
## The GameFolder root being packed, and the pack the thread wrote ("" until done or when it failed).
var _pack_folder := ""
var _packed := ""
## True when the art being packed is the art already in use (a whole loose
## import found at the start), so nothing loaded needs loading again.
var _same_art := false


func _ready() -> void:
	layer = 50
	_label.theme = UIKit.theme()
	_label.theme_type_variation = &"HommOutlinedLabel"
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.hide()
	add_child(_label)
	if not ArtPack.is_used():
		return
	if ArtPack.needs_packing():
		# A whole loose import is the art in use already. An import on top of the
		# pack, cut short while packing, is finished first instead, so the new art
		# and its report are in use before the game asks for them.
		_start_packing(ArtPack.has_whole_import())
		if not _same_art:
			_finish_packing()
	elif not ImporterRunner.is_needed():
		_start_tidying(GameFolder.root(), false)


## Starts an import (see ImporterRunner.start), after any packing under way has
## finished. False when one runs already or it couldn't start.
func start(python: Array, game_dir: String) -> bool:
	if is_running():
		return false
	# The importer writes into the folder being packed or deleted.
	_wait_for_packing()
	_label.text = ""
	return _runner.start(python, game_dir)


## True while the importer runs (not while packing afterwards).
func is_running() -> bool:
	return _runner.is_running()


# Follows the importer and shows its progress; on success, packs the art (in a
# build that packs it) or uses the new art at once. Also collects the packing
# and tidying threads once they are done.
func _process(_delta: float) -> void:
	if _label.visible:
		place_line(_label, 0)
	var state := _runner.poll()
	if state.has("error"):
		_label.hide()
		failed.emit(str(state["error"]))
	elif state.has("finished"):
		_label.hide()
		if ArtPack.is_used():
			_start_packing(false)
		else:
			_use_new_art()
	elif state.has("total"):
		_label.text = UIText.t("Importing art: %d of %d") % [state["done"], state["total"]]
		_label.visible = show_progress
		progressed.emit(state)
	if _packer != null and not _packer.is_alive():
		_finish_packing()
	if _tidier != null and not _tidier.is_alive():
		_tidier.wait_to_finish()
		_tidier = null


# Drops the loaded art, so what is shown next uses the new files. The music
# goes on: the next track comes from the new files.
func _use_new_art() -> void:
	AssetDB.refresh_roots()
	AudioDB.refresh_roots(true)
	AssetDB.clear_cache()
	AudioDB.clear_cache(true)
	UIKit.reload()
	UIKit.apply_cursor()
	finished.emit()


# Packs the loose art on a thread. same_art: it is the art already in use.
func _start_packing(same_art: bool) -> void:
	_wait_for_packing()
	_pack_folder = GameFolder.root()
	_packed = ""
	_same_art = same_art
	# Mounted here: a pack is only ever mounted on the main thread.
	var previous_root := ArtPack.root()
	_packer = Thread.new()
	_packer.start(func() -> void: _packed = ArtPack.pack(_pack_folder, previous_root))


## Once the pack holds the import: its report and PREVIOUS_REPORT go first, so
## the loose files count as a cut-short import from then on, the art is read from
## the pack, and the loose files and the unpacked Python and importer are deleted
## on a thread. New art is then used at once (finished), unless quitting. When
## packing failed, a whole loose import stays in use and is packed next start;
## changes on top of the pack can't be used without it, so the import failed.
func _finish_packing(quitting := false) -> void:
	_packer.wait_to_finish()
	_packer = null
	if _packed.is_empty() or not ArtPack.matches_loose(_packed, _pack_folder):
		if quitting:
			return
		if ArtPack.has_whole_import(_pack_folder):
			if not _same_art:
				_use_new_art()
		else:
			failed.emit(UIText.t("The art could not be packed. Is the disk full?"))
		return
	DirAccess.remove_absolute(ArtPack.loose_folder(_pack_folder) + GameFolder.IMPORT_REPORT)
	DirAccess.remove_absolute(_pack_folder + ArtPack.PREVIOUS_REPORT)
	if _same_art or quitting:
		AssetDB.refresh_roots(true)
		AudioDB.refresh_roots(true)
	else:
		_use_new_art()
	_start_tidying(_pack_folder, true)


# Deletes, on a thread, what packing made spare (old packs, and with loose_too
# the loose files), once there is a pack to keep.
func _start_tidying(folder: String, loose_too: bool) -> void:
	if ArtPack.newest(folder).is_empty():
		return
	# Python and the importer stay while an import is still to come.
	_tidier = Thread.new()
	_tidier.start(ArtPack.tidy.bind(folder, loose_too, not ImporterRunner.is_needed()))


# Waits for any packing and tidying threads to end, finishing the packing.
func _wait_for_packing(quitting := false) -> void:
	if _packer != null:
		_finish_packing(quitting)
	if _tidier != null:
		_tidier.wait_to_finish()
		_tidier = null


## Puts a progress line at the top right: row 0 is the import's, row 1 the
## install's under it. Over a screen's art (ART_GROUP) both sit just above it,
## right-aligned to its edge; with no art, or no room above it, at the window's
## top right.
static func place_line(label: Label, row: int) -> void:
	if not label.is_inside_tree():
		return
	label.size = label.get_combined_minimum_size()
	var window := label.get_viewport_rect().size
	var line := label.size.y
	for art: Control in label.get_tree().get_nodes_in_group(ART_GROUP):
		var rect := art.get_global_rect()
		if art.is_visible_in_tree() and rect.position.y >= 2.0 * line + ART_GAP:
			label.position = Vector2(rect.end.x - label.size.x,
					rect.position.y - ART_GAP - (2 - row) * line).floor()
			return
	var button := UIKit.size("button_height")
	label.position = Vector2(window.x - button / 2.0 - label.size.x,
			button / 4.0 if row == 0 else button).floor()


# Quitting the game stops the import; the next start finishes what is left.
# Packing is waited for, so it isn't left half-done for nothing.
func _exit_tree() -> void:
	_runner.cancel()
	_wait_for_packing(true)
