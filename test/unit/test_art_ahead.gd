extends GutTest
## Art read before its first use (ArtQueue, AssetDB.load_ahead) and which
## creatures' is (ArtAhead). The queue is tested on sheets drawn here, so no
## import is needed.

const HERO := preload("res://scenes/hero.tscn")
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
	_remove(folder.trim_suffix("/"))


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


func test_the_escort_of_the_next_weeks_boss_is_known_and_never_rolls() -> void:
	var spawner: Spawner = autofree(Spawner.new())
	spawner.setup(null, func(_stats: Dictionary, _at: Vector2) -> void: pass)
	var events: WeekMonthEvents = autofree(WeekMonthEvents.new())
	events.setup(spawner, func(_stats: Dictionary, _at: Vector2) -> void: pass)
	var difficulty: String = Settings.difficulty
	Settings.difficulty = "impossible"
	Calendar.month = 2
	Calendar.week = 7
	spawner.week_creature = _creature("swordsman")
	var before := Rng.state()
	var next := events.next_week()
	var escort := _ids(events.next_escort(next))
	assert_eq(Rng.state(), before)
	var bosses := next.filter(func(creature: Dictionary) -> bool:
		return int(creature["level"]) == WeekMonthEvents.BOSS_LEVEL)
	assert_false(bosses.is_empty(), "Week 8 opens with a boss")
	for boss: Dictionary in bosses:
		for creature: Dictionary in WeekMonthEvents.escort_creatures(boss):
			assert_has(escort, creature["id"])
	Calendar.week = 6
	assert_eq(events.next_escort(next), [], "no boss opens Week 7")
	Calendar.month = 1
	Calendar.week = 3
	assert_eq(events.next_escort(next), [], "no escort in the first Month")
	Settings.difficulty = difficulty
	Calendar.week = 1


func test_the_animations_in_a_folder_are_found() -> void:
	_draw_sheet("spell/zz_spell/hit")
	assert_eq(AssetDB.folders_in("spell/zz_spell"), ["spell/zz_spell/hit"] as Array[String])
	assert_eq(AssetDB.folders_in(IDS[0]), [] as Array[String], "an animation's own folder holds none")
	assert_eq(AssetDB.folders_in("spell/zz_none"), [] as Array[String])


func test_effects_are_those_of_the_spells_known_and_of_morale_and_luck() -> void:
	_draw_sheet("spell/magic_arrow/zz_hit")
	_draw_sheet("spell/fireball/zz_hit")
	var hero := _hero()
	var ahead: ArtAhead = autofree(ArtAhead.new(null, null, null))
	hero.spellbook.acquire("magic_arrow")
	var ids := ahead.effects(hero.spellbook)
	assert_has(ids, "spell/magic_arrow/zz_hit")
	assert_does_not_have(ids, "spell/fireball/zz_hit")
	assert_has(ids, "ui/effect/good_morale")
	hero.spellbook.acquire("fireball")
	assert_has(ahead.effects(hero.spellbook), "spell/fireball/zz_hit", "learned since")


func test_what_the_heros_spells_and_necromancy_bring_is_named() -> void:
	var hero := _hero()
	var allies: AllyManager = add_child_autofree(AllyManager.new())
	allies.setup(hero, add_child_autofree(Node2D.new()))
	var necromancy: Necromancy = add_child_autofree(Necromancy.new())
	necromancy.setup(hero, allies)
	assert_eq(_ids(ArtAhead.brought(hero.spellbook, necromancy)), ["skeleton"], "Sandro's Necromancy")
	hero.spellbook.acquire("fire_elemental")
	hero.spellbook.acquire("magic_arrow")
	assert_has(_ids(ArtAhead.brought(hero.spellbook, necromancy)), "fire_elemental")


func test_pit_lords_on_either_side_bring_demons() -> void:
	var pikeman := _creature("pikeman")
	var pit_lord := _creature("pit_lord")
	assert_eq(ArtAhead.demons([pikeman], [pikeman]), [])
	assert_eq(_ids(ArtAhead.demons([pikeman, pit_lord], [])), ["demon"])
	assert_eq(_ids(ArtAhead.demons([], [pit_lord])), ["demon"])


func test_a_place_names_the_creatures_it_may_set_out() -> void:
	var site: MapSite = autofree(MapSite.new())
	site.entry = {"effect": {"guard": "imp", "upgraded_guard": "familiar", "levels": [{"guards": 1}]}}
	assert_eq(ArtAhead.place_creatures(site), ["imp", "familiar"] as Array[String])
	site.entry = {"effect": {"levels": [{"stacks": {"skeleton": 3}}, {"stacks": {"skeleton": 3, "wight": 1}}]}}
	assert_eq(ArtAhead.place_creatures(site), ["skeleton", "wight"] as Array[String])
	site.state["beaten"] = true
	assert_eq(ArtAhead.place_creatures(site), [] as Array[String])


# Sandro, who starts with Basic Necromancy.
func _hero() -> Hero:
	var hero: Hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("sandro"))
	hero.set_process(false)
	hero.spellbook.set_process(false)
	return hero


func _ids(creatures: Array) -> Array:
	return creatures.filter(func(creature: Dictionary) -> bool: return not creature.is_empty()).map(
			func(creature: Dictionary) -> String: return creature["id"])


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


# A folder of this test's with all in it.
func _remove(path: String) -> void:
	for name in DirAccess.get_directories_at(path):
		_remove(path + "/" + name)
	for name in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path + "/" + name)
	DirAccess.remove_absolute(path)
