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
