extends GutTest
## The debug console's slow_loads: art that took long to read from disk.


func before_each() -> void:
	DebugConsole._slow_loads.clear()
	DebugConsole._slow_load_count = 0


func test_only_slow_loads_are_kept() -> void:
	DebugConsole.note_load("creature/imp", DebugConsole.SLOW_LOAD_MSEC - 1.0)
	assert_string_contains(DebugConsole.execute("slow_loads"), "no art took")
	DebugConsole.note_load("creature/azure_dragon", 23.4)
	var text := DebugConsole.execute("slow_loads")
	assert_string_contains(text, "23 ms  creature/azure_dragon")
	assert_false(text.contains("creature/imp"))


func test_the_oldest_go_when_there_are_too_many() -> void:
	for number in DebugConsole.SLOW_LOADS_KEPT + 2:
		DebugConsole.note_load("creature/%d" % number, 10.0)
	var text := DebugConsole.execute("slow_loads")
	assert_false(text.contains("creature/1\n"))
	assert_string_contains(text, "creature/2\n")
	assert_string_contains(text, "%d slow loads" % (DebugConsole.SLOW_LOADS_KEPT + 2))


func test_asset_db_reports_each_first_load() -> void:
	var seen: Array = []
	var real := AssetDB.load_watcher
	AssetDB.load_watcher = func(id: String, starting: bool) -> void: seen.append([id, starting])
	AssetDB.clear_cache()
	AssetDB.get_texture("ui/no_such_picture")
	AssetDB.get_texture("ui/no_such_picture")
	AssetDB.load_watcher = real
	assert_eq(seen, [["ui/no_such_picture", true], ["ui/no_such_picture", false]])
