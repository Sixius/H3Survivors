extends SceneTree
## Smoke tests: quick checks that the game's features still work, in groups.
##
##     godot --headless --fixed-fps 60 --path . --script test/smoke.gd
##     godot --headless --fixed-fps 60 --path . --script test/smoke.gd -- --group=run,towns --times
##
## --fixed-fps 60 makes every frame a sixtieth of a second of game time however
## long it really took, so waits in game time pass as quickly as Godot can run.
## Without it the tests pass too, only several times slower.
##
## Exits with 1 on any failure. Your save file is not touched.
##
## The checks are in test/smoke/, one file per group; this runs them in order.
## A new test goes in its group's file and in TESTS below.
##
## --group= runs only the named groups, and --times prints how long each test
## took. tools/smoke.ps1 runs every group at the same time, one Godot each,
## which is much quicker: so a group must pass on its own, and its tests may
## build only on what the same group's earlier tests left.

## In real seconds, for one Godot.
const TIME_LIMIT := 120.0
## Tiles along the side of the map most tests play on (balance.json's is 192).
const SMALL_MAP := 64
## Where the groups of checks are (test/smoke/<group>.gd).
const GROUPS := "res://test/smoke/%s.gd"
## Every test in the order it runs, as [group, method]. Later tests of a group
## build on what its earlier ones left in the save, so keep the order.
const TESTS := [
	["core", "_test_assets"],
	["core", "_test_unit_sprite"],
	["core", "_test_directions"],
	["core", "_test_audio"],
	["core", "_test_voice_limits"],
	["core", "_test_clock_and_rng"],
	["core", "_test_input"],
	["core", "_test_save_data"],
	["core", "_test_settings"],
	["core", "_test_console"],
	["core", "_test_data"],
	["menus", "_test_menu"],
	["menus", "_test_menu_before_import"],
	["menus", "_test_menu_while_importing"],
	["menus", "_test_options"],
	["core", "_test_stat_block"],
	["core", "_test_spatial_grid"],
	["run", "_test_run"],
	["menus", "_test_hero_select"],
	["spells", "_test_spells"],
	["spells", "_test_mana"],
	["spells", "_test_more_spells"],
	["spells", "_test_more_spells_2"],
	["spells", "_test_more_spells_3"],
	["spells", "_test_ultimate_spells"],
	["run", "_test_enemies"],
	["towns", "_test_towns"],
	["towns", "_test_market"],
	["towns", "_test_tavern"],
	["towns", "_test_mage_guild"],
	["towns", "_test_town_list"],
	["towns", "_test_more_towns"],
	["run", "_test_adelaide"],
	["run", "_test_resources"],
	["run", "_test_chests"],
	["map_objects", "_test_map_objects"],
	["allies", "_test_allies"],
	["allies", "_test_flying_allies"],
	["allies", "_test_abilities"],
	["allies", "_test_enemy_abilities"],
	["allies", "_test_specialty"],
	["allies", "_test_creature_specialty"],
	["artifacts", "_test_artifacts"],
	["run", "_test_levels"],
	["run", "_test_hud_and_endings"],
	["run", "_test_effects"],
	["run", "_test_bot_gives_up"],
	["run", "_test_bot_prices_goals"],
	["rewards", "_test_income"],
	["rewards", "_test_boss_artifact"],
	["rewards", "_test_late_boss_artifact"],
	["rewards", "_test_no_victory"],
	["rewards", "_test_victory"],
	["rewards", "_test_impossible_plus"],
	["rewards", "_test_goal_instead"],
	["rewards", "_test_goal_bank"],
	["rewards", "_test_main"],
	["info", "_test_info"],
	["menus", "_test_messages"],
	["menus", "_test_high_scores"],
	["menus", "_test_loading_and_credits"],
]

## The helpers and the run's own files (test/smoke/smoke_group.gd).
var _shared: RefCounted
## By name, made when its first test runs.
var _groups: Dictionary[String, RefCounted] = {}
var _failures := 0
## The test being run, as group.method.
var _running := ""
var _checks := 0
var _skipped := 0


func _initialize() -> void:
	# A script error stops the run without quitting, so give up after a while.
	# By the real clock: a timer counts game time, which long frames fall behind.
	process_frame.connect(func() -> void:
		if Time.get_ticks_msec() > TIME_LIMIT * 1000.0:
			var group: RefCounted = _groups.get(_running.get_slice(".", 0))
			printerr("FAIL: the tests did not finish: stopped in %s (seed %d), after the check \"%s\"; paused by %s"
					% [_running, root.get_node("Rng").current_seed, group.last_check if group != null else "",
					root.get_node("GameClock").pause_sources()])
			# A place's window holding the game: which, and where the Hero stood.
			for node in root.get_children():
				var places: Variant = node.get("places")
				if places is Node and places.get("_pending_places") is Array:
					for waiting: Array in places.get("_pending_places"):
						printerr("  waiting: %s at %s, the Hero at %s" % [waiting[0].entry["id"], waiting[0].position,
								node.hero.position if node.get("hero") != null else "?"])
			quit(1))
	var only: PackedStringArray = []
	var times := false
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--group="):
			only = argument.trim_prefix("--group=").split(",", false)
		elif argument == "--times":
			times = true
	for group in only:
		if not TESTS.any(func(test: Array) -> bool: return test[0] == group):
			printerr("FAIL: no smoke group '%s'" % group)
			quit(1)
			return
	for forgotten in _uncalled_tests():
		printerr("FAIL: %s is never run: list it in TESTS or call it from a listed test" % forgotten)
		_failures += 1
	await process_frame
	_shared = load(GROUPS % "smoke_group").new(self)
	DirAccess.make_dir_recursive_absolute(_shared._folder)
	# Before anything changes a setting, which would write the real save.
	_shared._node("SaveData").path = _shared._save_path
	_shared._node("SaveData").settings_path = _shared._settings_path
	_shared._remove_save()
	# Scores and resources from the real save were read at startup; start empty.
	_shared._node("SaveData").load_save()
	# Every run lays Castle's castle, whichever Towns are locked.
	load("res://scripts/siege/siege_rules.gd").set("town_choice", "castle")
	# A small map, made much quicker; a test that needs the real one asks for it.
	load("res://scripts/world_map.gd").set("size_for_tests", SMALL_MAP)
	# A run's ground isn't drawn (nothing shows here, and painting every tile is
	# most of a run's first frame); a test that needs it drawn shows it.
	root.child_entered_tree.connect(func(node: Node) -> void:
		if node.get("_ground") is CanvasItem:
			node.get("_ground").hide())

	for test: Array in TESTS:
		if not only.is_empty() and not test[0] in only:
			continue
		if not _groups.has(test[0]):
			_groups[test[0]] = load(GROUPS % test[0]).new(self)
		var began := Time.get_ticks_msec()
		var failed_before: int = _groups[test[0]]._failures
		_running = "%s.%s" % [test[0], test[1]]
		await _groups[test[0]].call(test[1])
		if _groups[test[0]]._failures > failed_before:
			# Runs take a fresh seed each; --seed=<this> plays the same map again.
			printerr("FAIL: in %s, whose last run had seed %d" % [_running, root.get_node("Rng").current_seed])
		if times:
			print("%6.1f s  %s.%s" % [(Time.get_ticks_msec() - began) / 1000.0, test[0], test[1]])

	_shared._remove_save()
	DirAccess.remove_absolute(_shared._save_path)
	DirAccess.remove_absolute(_shared._folder)
	for group: RefCounted in _groups.values():
		_checks += group._checks
		_failures += group._failures
		_skipped += group._skipped
	print("smoke%s: %d checks, %d failed, %s%.0f s" % ["" if only.is_empty() else " " + ",".join(only),
			_checks, _failures, "%d skipped without the art, " % _skipped if _skipped > 0 else "",
			Time.get_ticks_msec() / 1000.0])
	quit(1 if _failures > 0 else 0)


# The _test_* functions, as group.method, that are neither in TESTS nor called in
# their group's own file: they would look like tests and never run.
func _uncalled_tests() -> Array[String]:
	var result: Array[String] = []
	var definition := RegEx.create_from_string("(?m)^func (_test_\\w+)\\(")
	for file in DirAccess.get_files_at(GROUPS.get_base_dir()):
		if file.get_extension() != "gd":
			continue
		var group := file.get_basename()
		var text := FileAccess.get_file_as_string(GROUPS % group)
		for found in definition.search_all(text):
			var method := found.get_string(1)
			if not [group, method] in TESTS and text.count(method + "(") < 2:
				result.append("%s.%s" % [group, method])
	return result
