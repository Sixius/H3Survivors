extends GutTest
## An installed game sends Godot's logs to its own folder through override.cfg
## beside its .exe; the editor and tests keep Godot's own place. Everything
## happens in a test folder.

var _base := GameFolder.clean(ProjectSettings.globalize_path("user://unit_test/%s/game_logs/" % \
		ProjectSettings.globalize_path("res://").md5_text().left(8)))


func before_each() -> void:
	_clear()
	DirAccess.make_dir_recursive_absolute(_base)


func after_all() -> void:
	_clear()


func test_the_override_sends_the_logs_to_the_install() -> void:
	var logs := _base.path_join("Install with spaces/logs/")
	assert_true(GameLogs.write_override(_base, logs))
	assert_true(DirAccess.dir_exists_absolute(logs), "the logs folder is made")
	var config := ConfigFile.new()
	assert_eq(config.load(_base.path_join(GameLogs.OVERRIDE)), OK, "Godot can read it")
	assert_eq(config.get_value("debug", "file_logging/log_path"), GameFolder.clean(logs).path_join(GameLogs.FILE))
	assert_eq(config.get_value("debug", "file_logging/max_log_files"), GameLogs.KEPT)
	assert_true(config.get_value("debug", "file_logging/enable_file_logging.pc"))


func test_an_override_that_says_so_already_is_left_alone() -> void:
	var logs := _base.path_join("logs/")
	GameLogs.write_override(_base, logs)
	var target := _base.path_join(GameLogs.OVERRIDE)
	var written := FileAccess.get_modified_time(target)
	assert_true(GameLogs.write_override(_base, logs))
	assert_eq(FileAccess.get_modified_time(target), written)
	assert_true(GameLogs.write_override(_base, _base.path_join("moved/logs/")))
	assert_string_contains(FileAccess.get_file_as_string(target), "moved/logs", "a moved install points them anew")


func test_the_editor_and_tests_keep_godots_own_place() -> void:
	assert_eq(GameLogs.folder(), "")
	assert_false(GameLogs.point_here())


func _clear() -> void:
	if not DirAccess.dir_exists_absolute(_base):
		return
	for folder in [_base.path_join("Install with spaces/logs"), _base.path_join("Install with spaces"),
			_base.path_join("logs"), _base.path_join("moved/logs"), _base.path_join("moved")]:
		if DirAccess.dir_exists_absolute(folder):
			DirAccess.remove_absolute(folder)
	for file in DirAccess.get_files_at(_base):
		DirAccess.remove_absolute(_base.path_join(file))
	DirAccess.remove_absolute(_base)
