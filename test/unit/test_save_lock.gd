extends GutTest
## The save folder's lock: while another running copy of the game holds it,
## nothing is written there; a lock left by a gone copy is taken over.

var _path := ""
var _other := ""
var _helper := 0


func before_each() -> void:
	_path = SaveData.path
	_other = SaveData.path.get_base_dir().path_join("other_copy")
	DirAccess.make_dir_recursive_absolute(_other)


func after_each() -> void:
	SaveData.path = _path
	if _helper != 0:
		OS.kill(_helper)
		_helper = 0
	for file in DirAccess.get_files_at(_other):
		DirAccess.remove_absolute(_other.path_join(file))
	DirAccess.remove_absolute(_other)


func test_a_live_copys_lock_keeps_the_save_unwritten() -> void:
	# A process that runs for a few seconds stands in for the other copy.
	_helper = OS.create_process("ping", ["-n", "6", "127.0.0.1"] if OS.get_name() == "Windows" else ["-c", "6", "127.0.0.1"])
	assert_gt(_helper, 0, "the stand-in process started")
	_lock(_helper, int(Time.get_unix_time_from_system()))
	SaveData.path = _other.path_join("save.json")
	assert_true(SaveData.held_elsewhere())
	SaveData.save()
	assert_false(FileAccess.file_exists(SaveData.path), "nothing is written")
	assert_eq(_owner(), _helper, "the lock stays the other copy's")


func test_a_gone_copys_lock_is_taken_over() -> void:
	_lock(2147483646, int(Time.get_unix_time_from_system()))
	SaveData.path = _other.path_join("save.json")
	assert_false(SaveData.held_elsewhere())
	SaveData.save()
	assert_true(FileAccess.file_exists(SaveData.path))
	assert_eq(_owner(), OS.get_process_id())


func test_a_lock_not_renewed_is_taken_over() -> void:
	_helper = OS.create_process("ping", ["-n", "6", "127.0.0.1"] if OS.get_name() == "Windows" else ["-c", "6", "127.0.0.1"])
	_lock(_helper, int(Time.get_unix_time_from_system() - SaveData.LOCK_STALE_SEC - 5))
	SaveData.path = _other.path_join("save.json")
	assert_false(SaveData.held_elsewhere(), "its process id may belong to another program by now")


func test_leaving_a_folder_lets_its_lock_go() -> void:
	SaveData.path = _other.path_join("save.json")
	SaveData.save()
	assert_eq(_owner(), OS.get_process_id())
	SaveData.path = _path
	assert_false(FileAccess.file_exists(_other.path_join(SaveData.LOCK_FILE)))


# Another copy's lock file: its process and heartbeat.
func _lock(pid: int, beat: int) -> void:
	var file := FileAccess.open(_other.path_join(SaveData.LOCK_FILE), FileAccess.WRITE)
	file.store_string("%d %d" % [pid, beat])
	file.close()


# The process the lock file names.
func _owner() -> int:
	return int(FileAccess.get_file_as_string(_other.path_join(SaveData.LOCK_FILE)).get_slice(" ", 0))


func test_tests_never_hold_the_players_lock() -> void:
	# Only the game takes it (SaveData.claim_save from scripts/main.gd).
	var lock := GameFolder.save_path(SaveData.LOCK_FILE)
	var owner := FileAccess.get_file_as_string(lock).get_slice(" ", 0) if FileAccess.file_exists(lock) else ""
	assert_ne(owner, str(OS.get_process_id()))


func test_the_lock_names_this_process_and_the_time() -> void:
	SaveData.path = _other.path_join("save.json")
	SaveData.save()
	var parts := FileAccess.get_file_as_string(_other.path_join(SaveData.LOCK_FILE)).split(" ")
	assert_eq(parts.size(), 2)
	assert_eq(int(parts[0]), OS.get_process_id())
	assert_almost_eq(float(parts[1]), Time.get_unix_time_from_system(), 5.0)
	assert_false(SaveData.held_elsewhere(), "its own lock is not another copy's")
	assert_false(SaveData.held_by_other(SaveData.path))


func test_a_held_lock_is_renewed_as_time_passes() -> void:
	SaveData.path = _other.path_join("save.json")
	SaveData.save()
	_lock(OS.get_process_id(), int(Time.get_unix_time_from_system() - 30))
	SaveData._lock_beat = 0.0
	SaveData._process(SaveData.LOCK_BEAT_SEC / 2.0)
	assert_almost_eq(_beat(), Time.get_unix_time_from_system() - 30, 5.0, "not before its time")
	SaveData._process(SaveData.LOCK_BEAT_SEC / 2.0)
	assert_almost_eq(_beat(), Time.get_unix_time_from_system(), 5.0)


func test_a_lock_file_that_names_no_process_counts_as_free() -> void:
	for text: String in ["", "not a lock", "2147483646 never"]:
		var file := FileAccess.open(_other.path_join(SaveData.LOCK_FILE), FileAccess.WRITE)
		file.store_string(text)
		file.close()
		SaveData.path = _other.path_join("save.json")
		assert_false(SaveData.held_elsewhere(), text)
		assert_false(SaveData.held_by_other(SaveData.path), text)
		SaveData.save()
		assert_eq(_owner(), OS.get_process_id(), text)
		SaveData.path = _path


func test_a_live_copys_save_is_read_but_nothing_beside_it_is_made_or_moved() -> void:
	_helper = OS.create_process("ping", ["-n", "6", "127.0.0.1"] if OS.get_name() == "Windows" else ["-c", "6", "127.0.0.1"])
	_lock(_helper, int(Time.get_unix_time_from_system()))
	var save := _other.path_join("save.json")
	var data: Dictionary = JSON.parse_string(JSON.stringify(SaveData._save_data()))
	data["resources"] = {"gold": 4242.0}
	_store(save, JSON.stringify(data))
	SaveData.path = save
	assert_true(SaveData.held_by_other(save))
	SaveData.load_save()
	assert_eq(int(SaveData.resources().get("gold", 0)), 4242, "the save is read")
	assert_false(DirAccess.dir_exists_absolute(_other.path_join(SaveData.BACKUP_FOLDER)), "but no copy of it is kept")
	# A save that can't be used stays where it is: the other copy's to mend.
	_store(save, "{half a sa")
	SaveData.load_save()
	assert_eq(FileAccess.get_file_as_string(save), "{half a sa")
	assert_false(FileAccess.file_exists(save + SaveData.RESET_BACKUP))
	assert_eq(int(SaveData.resources().get("gold", 0)), 0, "and nothing of it is read")
	assert_eq(_owner(), _helper, "the lock stays the other copy's")
	assert_eq(Array(DirAccess.get_files_at(_other)), ["game.lock", "save.json"])
	SaveData.path = _path
	SaveData.load_save()


func test_nothing_is_written_before_the_game_has_taken_the_save() -> void:
	# As at the game's start, before SaveData.claim_save: the folder's lock is known but not taken.
	var startup: String = SaveData._startup_lock
	SaveData.path = _other.path_join("save.json")
	SaveData._startup_lock = _other.path_join(SaveData.LOCK_FILE)
	SaveData.save()
	SaveData._startup_lock = startup
	assert_eq(Array(DirAccess.get_files_at(_other)), [], "neither the save nor a lock")
	SaveData.save()
	assert_true(FileAccess.file_exists(SaveData.path), "once it may, it writes")


# When the lock file says its copy was last alive.
func _beat() -> float:
	return float(FileAccess.get_file_as_string(_other.path_join(SaveData.LOCK_FILE)).get_slice(" ", 1))


func _store(file_path: String, text: String) -> void:
	var file := FileAccess.open(file_path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func test_a_lock_another_copy_took_meanwhile_is_left_alone() -> void:
	var lock := _other.path_join(SaveData.LOCK_FILE)
	assert_true(SaveData._still_owned_by(lock, 0), "still free")
	_lock(2147483646, 0)
	assert_true(SaveData._still_owned_by(lock, 2147483646), "still the gone copy's")
	_lock(2147483645, 0)
	assert_false(SaveData._still_owned_by(lock, 2147483646), "another copy's by now")
	assert_false(SaveData._still_owned_by(lock, 0))
