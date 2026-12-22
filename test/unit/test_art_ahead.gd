extends GutTest
## Art read before its first use (ArtQueue, AssetDB.load_ahead) and which
## creatures' is (ArtAhead). The queue is tested on sheets drawn here, so no
## import is needed.

const IDS: Array[String] = ["creature/zz_one", "creature/zz_two", "creature/zz_three"]

## One for each Godot, as runs at the same time share user://.
var folder := "user://test_art_ahead_%d/" % OS.get_process_id()

var queue: ArtQueue


func before_each() -> void:
	for id in IDS:
		_draw_sheet(id)
	AssetDB.add_stand_in_root(folder)
	AssetDB.clear_cache()
	queue = AssetDB._queue


func after_each() -> void:
	AssetDB._roots.erase(folder)
	AssetDB.clear_cache()
	for id in IDS:
		for file: String in ["/sheet.png", "/meta.json"]:
			DirAccess.remove_absolute(folder + id + file)
		DirAccess.remove_absolute(folder + id)
	DirAccess.remove_absolute(folder + "creature")
	DirAccess.remove_absolute(folder)


func test_art_read_ahead_is_the_same_as_art_read_at_first_use() -> void:
	var plain := AssetDB.get_frames(IDS[0])
	var size := [AssetDB.body_width(IDS[0]), AssetDB.body_height(IDS[0])]
	assert_eq(size, [5.0, 9.0])
	AssetDB.clear_cache()
	AssetDB.load_ahead([IDS[0]], 1)
	await _read(1)
	assert_false(AssetDB.has_frames(IDS[0]), "not in use before it is asked for")
	var frames := AssetDB.get_frames(IDS[0])
	assert_eq(queue.ready_ids(), [] as Array[String])
	assert_eq(frames.get_animation_names(), plain.get_animation_names())
	assert_eq(frames.get_frame_count("idle"), plain.get_frame_count("idle"))
	assert_eq(frames.get_meta("anchors"), plain.get_meta("anchors"))
	var image := frames.get_frame_texture("idle", 0).get_image()
	assert_eq(image.get_data(), plain.get_frame_texture("idle", 0).get_image().get_data())
	assert_eq([AssetDB.body_width(IDS[0]), AssetDB.body_height(IDS[0])], size)


func test_the_picture_at_hand_measures_as_the_texture_does() -> void:
	var frames := AssetDB.get_frames(IDS[0])
	AssetDB._measure_size(IDS[0], frames)
	var read_back := [AssetDB.body_width(IDS[0]), AssetDB.body_height(IDS[0])]
	var sheet := Image.load_from_file(folder + IDS[0] + "/sheet.png")
	AssetDB._measure_size(IDS[0], frames, sheet)
	assert_eq([AssetDB.body_width(IDS[0]), AssetDB.body_height(IDS[0])], read_back)


func test_art_asked_for_before_it_is_read_comes_at_once() -> void:
	AssetDB.load_ahead(IDS, 3)
	assert_eq(AssetDB.get_frames(IDS[2]).get_frame_count("idle"), 2, "still waiting")
	await wait_process_frames(1)
	assert_eq(AssetDB.get_frames(IDS[0]).get_frame_count("idle"), 2, "perhaps being read")
	await _read(1)
	assert_eq(queue.ready_ids(), [IDS[1]] as Array[String], "those used aren't read again")


func test_no_more_than_asked_are_kept_and_the_next_follows_a_used_one() -> void:
	AssetDB.load_ahead(IDS, 2)
	await _read(2)
	await wait_process_frames(5)
	assert_eq(queue.ready_ids(), [IDS[0], IDS[1]] as Array[String])
	AssetDB.get_frames(IDS[0])
	await _read(2)
	assert_eq(queue.ready_ids(), [IDS[1], IDS[2]] as Array[String])


func test_what_is_no_longer_wanted_stays_until_its_room_is_needed() -> void:
	AssetDB.load_ahead([IDS[0], IDS[1]], 2)
	await _read(2)
	AssetDB.load_ahead([IDS[1]], 2)
	await wait_process_frames(3)
	assert_eq(queue.ready_ids(), [IDS[0], IDS[1]] as Array[String])
	AssetDB.load_ahead([IDS[1], IDS[2]], 2)
	await _until(func() -> bool: return IDS[2] in queue.ready_ids())
	assert_eq(queue.ready_ids(), [IDS[1], IDS[2]] as Array[String])
	AssetDB.load_ahead([IDS[2], IDS[1]], 1)
	assert_eq(queue.ready_ids(), [IDS[2]] as Array[String], "the least wanted goes first")
	AssetDB.load_ahead([], 0)
	assert_eq(queue.ready_ids(), [] as Array[String])


func test_missing_art_is_left_to_its_first_use() -> void:
	AssetDB.load_ahead(["creature/zz_none", IDS[0]], 2)
	await _read(1)
	assert_eq(queue.ready_ids(), [IDS[0]] as Array[String])
	assert_not_null(AssetDB.get_frames("creature/zz_none"))


func test_clearing_while_one_is_being_read_is_safe() -> void:
	AssetDB.load_ahead(IDS, 3)
	await wait_process_frames(1)
	AssetDB.clear_cache()
	await wait_process_frames(3)
	assert_eq(queue.ready_ids(), [] as Array[String])


func test_what_may_come_is_what_comes_and_never_rolls() -> void:
	var spawner: Spawner = autofree(Spawner.new())
	spawner.setup(null, func(_stats: Dictionary, _at: Vector2) -> void: pass)
	var difficulty: String = Settings.difficulty
	Settings.difficulty = "impossible"
	Calendar.week = 5
	spawner.week_creature = _creature("swordsman")
	spawner.week_value = 600.0
	var before := Rng.state()
	var ids := spawner.may_come("grass").map(func(creature: Dictionary) -> String: return creature["id"])
	assert_eq(Rng.state(), before)
	assert_eq(ids[0], "swordsman")
	for i in 100:
		assert_has(ids, spawner.pick("grass")["id"])
		for tier: String in ["blue", "red"]:
			assert_has(ids, spawner._stack_of(tier)["stats"]["id"])
	Settings.difficulty = difficulty
	Calendar.week = 1


func test_the_next_week_is_drawn_from_those_read_ahead_and_never_rolls() -> void:
	var spawner: Spawner = autofree(Spawner.new())
	spawner.setup(null, func(_stats: Dictionary, _at: Vector2) -> void: pass)
	var events: WeekMonthEvents = autofree(WeekMonthEvents.new())
	events.setup(spawner, func(_stats: Dictionary, _at: Vector2) -> void: pass)
	Calendar.week = 3
	spawner.week_creature = _creature("swordsman")
	var before := Rng.state()
	var ids := events.next_week().map(func(creature: Dictionary) -> String: return creature["id"])
	assert_eq(Rng.state(), before)
	assert_has(ids, "hydra", "Week 4 opens with a boss")
	for i in 50:
		assert_has(ids, events._draw(Calendar.curve_week(4))["id"])
	Calendar.week = 1


func test_a_place_names_the_creatures_it_may_set_out() -> void:
	var site: MapSite = autofree(MapSite.new())
	site.entry = {"effect": {"guard": "imp", "upgraded_guard": "familiar", "levels": [{"guards": 1}]}}
	assert_eq(ArtAhead.place_creatures(site), ["imp", "familiar"] as Array[String])
	site.entry = {"effect": {"levels": [{"stacks": {"skeleton": 3}}, {"stacks": {"skeleton": 3, "wight": 1}}]}}
	assert_eq(ArtAhead.place_creatures(site), ["skeleton", "wight"] as Array[String])
	site.state["beaten"] = true
	assert_eq(ArtAhead.place_creatures(site), [] as Array[String])


# Waits until that many are read.
func _read(count: int) -> void:
	await _until(func() -> bool: return queue.ready_ids().size() >= count)


# Waits at most ten seconds by the PC's clock: the worker thread needs real time,
# and the tests' game time runs far ahead of it (--fixed-fps).
func _until(done: Callable) -> void:
	var end := Time.get_ticks_msec() + 10000
	while not done.call() and Time.get_ticks_msec() < end:
		OS.delay_msec(1)
		await wait_process_frames(1)


func _creature(id: String) -> Dictionary:
	for creature: Dictionary in ContentFilter.all_creatures():
		if creature["id"] == id:
			return creature
	return {}


# Two frames of 10 x 12 with a 5 x 9 body, standing 2 pixels above the bottom.
func _draw_sheet(id: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder + id)
	var image := Image.create_empty(24, 14, false, Image.FORMAT_RGBA8)
	image.fill_rect(Rect2i(3, 2, 5, 9), Color.RED)
	image.fill_rect(Rect2i(14, 2, 5, 9), Color.BLUE)
	image.save_png(folder + id + "/sheet.png")
	var meta := {"idle": {"fps": 8, "anchor": [7, 16], "size": [16, 20],
			"frames": [[1, 1, 10, 12, 2, 6], [12, 1, 10, 12, 2, 6]]}}
	var file := FileAccess.open(folder + id + "/meta.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(meta))
