extends GutTest
## Runs saved by every earlier game version (test/fixtures/runs/old-runs.json:
## each RunLog format, a run given up, a run from before the log existed, and
## older High Scores) all go into Export Runs, each log as it was saved: a run
## without the later keys, such as Pandora's Box, is still exported whole. A run
## with a log goes without its history; a second export holds only the runs
## begun since the first.

const PreRun := preload("res://test/support/pre_run.gd")
const OLD_RUNS := "res://test/fixtures/runs/old-runs.json"
const SAVES := "res://test/fixtures/saves/"

var _path := ""
var _folder := ProjectSettings.globalize_path(PreRun.folder + "old_runs/")
var _written := ""


func before_each() -> void:
	_path = SaveData.path
	DirAccess.make_dir_recursive_absolute(_folder)


func after_each() -> void:
	SaveData.path = _path
	SaveData.load_save()
	if not _written.is_empty():
		DirAccess.remove_absolute(_written)
		_written = ""
	RunExport.folder_override = ""
	PreRun.remove_folder(_folder)


func test_every_old_run_is_exported_as_saved() -> void:
	var old: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OLD_RUNS))
	# In every real save version, carried over to this one.
	for save in DirAccess.get_files_at(SAVES):
		if not (save.begins_with("save-v") and save.get_extension() == "json"):
			continue
		_load_with(old, SAVES + save)
		# With a Grail building: before one the file leaves Ultimate out.
		SaveData.add_building("castle", TownRules.GRAIL, {})
		var exported: Dictionary = _same(RunExport.data())
		assert_eq(exported["runs"].size(), old["runs"].size(), "%s: every saved run is exported" % save)
		assert_eq(exported["high_scores"].size(), old["high_scores"].size(), "%s: every High Score is exported" % save)
		if exported["runs"].size() != old["runs"].size():
			continue
		for i: int in old["runs"].size():
			var saved: Dictionary = _same(old["runs"][i])
			if saved.has("log"):
				saved.erase("history")
			assert_eq(exported["runs"][i], saved, "%s: %s's run (log format %s) is exported as it was saved" % [
					save, saved["hero"], saved.get("log", {}).get("format", "none")])
		var with_pandora: Array = exported["runs"].filter(func(run: Dictionary) -> bool:
			return run.get("log", {}).has("pandora"))
		assert_eq(with_pandora.size(), 2, "%s: only the runs of format 6 and later tell of Pandora's Box" % save)


func test_nothing_tells_of_ultimate_before_it_is_unlocked() -> void:
	var old: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OLD_RUNS))
	_load_with(old, SAVES + "save-v%d.json" % SaveData.VERSION)
	assert_true(RunExport.hides_ultimate())
	var exported := RunExport.data()
	assert_eq(exported["runs"].size(), old["runs"].size())
	for word: String in ["ltimate", "Grail", "Prestige", "Wishes", "andora"]:
		assert_false(word in exported["note"], "the note: " + word)
	assert_false(exported["progress"].has("ultimate"))
	for run: Dictionary in exported["runs"]:
		for part: String in ["ultimate", "pandora"]:
			assert_false(run.get("log", {}).has(part), part)
	SaveData.add_building("castle", TownRules.GRAIL, {})
	assert_true(RunExport.data()["progress"].has("ultimate"))


func test_export_runs_writes_the_old_runs() -> void:
	var old: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OLD_RUNS))
	_load_with(old, SAVES + "save-v%d.json" % SaveData.VERSION)
	var board: Control = autofree(load("res://ui/high_scores.tscn").instantiate())
	add_child(board)
	RunExport.folder_override = _folder.path_join("exports")
	_written = board.export_runs()
	assert_false(_written.is_empty(), "the file is written")
	var file: Variant = JSON.parse_string(FileAccess.get_file_as_string(_written))
	assert_true(file is Dictionary, "and reads back as JSON")
	if file is Dictionary:
		assert_eq(file["runs"].size(), old["runs"].size(), "with every run")
		assert_eq(file["since"], "", "the first export from a folder holds every run")
		assert_false(file["runs"].any(func(run: Dictionary) -> bool:
			return run.has("log") and run.has("history")), "a run with a log goes without its history")
	DirAccess.remove_absolute(_written)
	# A new run after the first export: the next file holds only it.
	var newest := ""
	for run: Dictionary in old["runs"]:
		var started := str(run.get("log", {}).get("started", ""))
		newest = started if started > newest else newest
	SaveData.add_recent_run({"hero": "sandro", "days": 5, "level": 2, "victory": false,
			"log": {"format": RunLog.FORMAT, "started": newest + "x"}})
	_written = RunExport.write()
	file = JSON.parse_string(FileAccess.get_file_as_string(_written))
	assert_eq(file["since"], newest, "the next export starts after the newest run exported")
	assert_eq(file["runs"].size(), 1, "and holds only the run since")
	DirAccess.remove_absolute(_written)
	_written = RunExport.write(true)
	file = JSON.parse_string(FileAccess.get_file_as_string(_written))
	assert_eq(file["runs"].size(), SaveData.recent_runs().size(),
			"export_runs all holds every run again")
	RunExport.folder_override = ""


# A real save, with the old runs and High Scores in it, read by SaveData.
func _load_with(old: Dictionary, save: String) -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(save))
	data["recent_runs"] = old["runs"]
	data["high_scores"] = old["high_scores"]
	var copy := _folder.path_join(SaveData.SAVE_FILE)
	var file := FileAccess.open(copy, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	DirAccess.remove_absolute(copy + SaveData.RESET_BACKUP)
	SaveData.path = copy
	SaveData.load_save()
	assert_false(FileAccess.file_exists(copy + SaveData.RESET_BACKUP), "%s with old runs is not reset" % save.get_file())


# Through JSON, as the export file holds it: whole numbers and floats alike.
func _same(value: Variant) -> Variant:
	return JSON.parse_string(JSON.stringify(value))
