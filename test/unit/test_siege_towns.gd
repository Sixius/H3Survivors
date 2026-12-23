extends GutTest
## Other towns' castles in siege.json ("towns"), laid over the base castle.


func after_each() -> void:
	SiegeRules.town_choice = ""


func test_the_base_town_is_the_file_as_it_is() -> void:
	var raw := JsonFile.load_dict(SiegeRules.PATH)
	var rules := SiegeRules.read()
	assert_eq(rules["town"], raw["town"])
	assert_eq(rules["pieces"], raw["pieces"])
	assert_false(rules.has("towns"), "the towns are not passed on")


func test_necropolis_lays_its_entry_over_the_base() -> void:
	var raw := JsonFile.load_dict(SiegeRules.PATH)
	var over: Dictionary = raw["towns"]["necropolis"]
	var rules := SiegeRules.read("necropolis")
	assert_eq(rules["town"], "necropolis")
	assert_eq(rules["pieces"], over["pieces"], "lists are replaced")
	assert_eq(rules["garrison"]["towers"]["shooter"], "lich")
	assert_eq(rules["garrison"]["towers"]["like"], raw["garrison"]["towers"]["like"],
			"dictionaries keep the keys the town leaves out")
	assert_eq(rules["garrison"]["trickle"], raw["garrison"]["trickle"])
	assert_eq(rules["courtyard"]["grow"], raw["courtyard"]["grow"])
	assert_eq(rules["catapult"], raw["catapult"])


func test_tower_has_mines_and_snow_instead_of_a_moat() -> void:
	var rules := SiegeRules.read("tower")
	assert_eq(rules["town"], "tower")
	assert_eq(rules["garrison"]["towers"]["shooter"], "mage")
	assert_true(rules.has("mines"), "land mines in front of the walls")
	assert_eq(rules["patch_terrain"], "snow")
	assert_false(rules["pieces"].any(func(piece: Dictionary) -> bool: return piece.get("moat", false)),
			"no moat")
	assert_eq(SiegeRules.read("castle")["patch_terrain"], "grass")


func test_rampart_has_a_bramble_moat_and_wood_elves() -> void:
	var rules := SiegeRules.read("rampart")
	assert_eq(rules["town"], "rampart")
	assert_eq(rules["garrison"]["towers"]["shooter"], "wood_elf")
	assert_false(rules.has("mines"), "no land mines")
	assert_true(rules["pieces"].any(func(piece: Dictionary) -> bool: return piece.get("moat", false)),
			"a moat")
	assert_eq(rules["patch_terrain"], "grass")


func test_the_other_towns_have_their_shooter_ground_and_moat() -> void:
	var expected := {
		"inferno": ["gog", "lava"], "dungeon": ["medusa", "subterranean"], "stronghold": ["orc", "rough"],
		"fortress": ["lizardman", "swamp"], "conflux": ["storm_elemental", "grass"]}
	for town: String in expected:
		var rules := SiegeRules.read(town)
		assert_eq(rules["town"], town)
		assert_eq(rules["garrison"]["towers"]["shooter"], expected[town][0])
		assert_eq(rules["patch_terrain"], expected[town][1])
		assert_false(rules.has("mines"), town + ": no land mines")
		assert_true(rules["pieces"].any(func(piece: Dictionary) -> bool: return piece.get("moat", false)),
				town + ": a moat")
		assert_eq(rules["garrison"]["towers"]["posts"].size(), 3, town + ": two towers and the keep")


func test_every_castle_stands_on_its_towns_native_terrain() -> void:
	var native := {}
	for town: Dictionary in JsonFile.load_dict("res://data/towns.json")["towns"]:
		native[town["id"]] = town["native_terrain"]
	for town in SiegeRules.towns():
		assert_eq(SiegeRules.read(town).get("patch_terrain", "grass"), native[town], town)


func test_every_town_piece_is_named_for_its_town() -> void:
	for town in SiegeRules.towns():
		for piece: Dictionary in SiegeRules.read(town)["pieces"]:
			assert_string_starts_with(piece["art"], "ui/siege/%s/" % town)


func test_the_choice_picks_the_town_for_the_next_map() -> void:
	SiegeRules.town_choice = "necropolis"
	assert_eq(SiegeRules.read()["town"], "necropolis")


func test_an_unknown_town_gives_nothing() -> void:
	assert_true(SiegeRules.read("nowhere").is_empty())


func test_necropolis_keep_shooters_keep_to_their_side() -> void:
	var posts: Array = SiegeRules.read("necropolis")["garrison"]["towers"]["posts"]
	var keep := posts.filter(func(post: Dictionary) -> bool: return post.get("own_side", false))
	assert_eq(keep.size(), 1, "the keep's pair, and no tower, keep to their side")
	var garrison: SiegeGarrison = autofree(SiegeGarrison.new())
	garrison._middle_x = 100.0
	assert_true(garrison._on_side(Vector2(40.0, 0.0), -1.0), "west shooter, target west")
	assert_false(garrison._on_side(Vector2(160.0, 0.0), -1.0), "west shooter, target east")
	assert_true(garrison._on_side(Vector2(160.0, 0.0), 1.0), "east shooter, target east")
	assert_true(garrison._on_side(Vector2(160.0, 0.0), 0.0), "a tower shoots either way")


func test_every_shooter_is_cut_at_its_battlement() -> void:
	for town in SiegeRules.towns():
		for post: Dictionary in SiegeRules.read(town)["garrison"]["towers"]["posts"]:
			assert_lt(float(post["cut"]), float(post["stand"][1]), "%s: cut above the feet" % town)


func test_what_is_in_front_stays_in_front_at_the_maps_edge() -> void:
	# Godot sorts by y with is_equal_approx, which allows more the further out.
	var map: Dictionary = JsonFile.load_field("res://data/balance.json", "map")
	var edge := float(map["size"]) * float(map["tile"]) / 2.0
	var least := SiegeCastle.IN_FRONT / 2.0 * float(SiegeRules.read()["scale"])
	assert_false(is_equal_approx(edge, edge - least), "the flagpole, half a step behind the keep's shooter")
	assert_false(is_equal_approx(-edge, -edge + least), "and at the north edge")


func test_a_short_shooter_stands_higher_in_a_tower() -> void:
	assert_eq(SiegeGarrison.own_raise(40.0, 80.0, 80.0), 0.0, "as tall as the garrison's")
	assert_almost_eq(SiegeGarrison.own_raise(40.0, 60.0, 80.0), 10.0, 0.0001, "half of either body is hidden")
	assert_almost_eq(SiegeGarrison.own_raise(40.0, 100.0, 80.0), -10.0, 0.0001, "a taller one stands lower")
	assert_eq(SiegeGarrison.own_raise(40.0, 60.0, 0.0), 0.0, "no art to measure")


func test_the_garrison_follows_the_difficultys_week_pace_and_heads() -> void:
	var week := Calendar.week
	var difficulty := Settings.difficulty
	var garrison: SiegeGarrison = autofree(SiegeGarrison.new())
	garrison.rules = SiegeRules.read(SiegeRules.towns()[0])["garrison"]
	garrison.towns_share = 0.0
	Calendar.week = 4
	Settings.difficulty = "normal"
	var normal := [garrison.full_size(), garrison.top_level(), garrison.paced_week()]
	assert_eq(normal[2], Calendar.week, "Normal's pace is the Week itself")
	Settings.difficulty = "impossible"
	assert_gt(garrison.paced_week(), Calendar.week, "Impossible runs ahead")
	assert_gt(garrison.top_level(), normal[1], "with higher creatures")
	assert_gt(garrison.full_size(), normal[0], "and more of them, by its heads")
	assert_lte(garrison.full_size(), int(garrison.rules["size_cap"]))
	Settings.difficulty = "easy"
	assert_eq(garrison.full_size(), normal[0], "never fewer than Normal's")
	Calendar.week = week
	Settings.difficulty = difficulty


func test_harder_difficulties_hold_the_keep_with_higher_creatures_from_the_start() -> void:
	var week := Calendar.week
	var difficulty := Settings.difficulty
	Calendar.week = 1
	for town in SiegeRules.towns():
		var garrison: SiegeGarrison = autofree(SiegeGarrison.new())
		garrison.rules = SiegeRules.read(town)["garrison"]
		garrison.towns_share = 0.0
		garrison._town = town
		garrison._posts = [Vector2.ZERO]
		var levels: Array[int] = []
		garrison.spawn = func(creature: Dictionary, _at: Vector2) -> Creature:
			levels.append(int(creature["level"]))
			return null
		var before := 0
		for id: String in ["normal", "hard", "expert", "impossible"]:
			Settings.difficulty = id
			var top := garrison.top_level()
			assert_gt(top, before, "%s: %s fields higher creatures" % [town, id])
			before = top
			levels.clear()
			garrison.wake()
			for level in range(1, top + 1):
				assert_has(levels, level, "%s on %s: level %d stands in the keep" % [town, id, level])
			assert_eq(levels.max(), top, "%s on %s: none above" % [town, id])
	Calendar.week = week
	Settings.difficulty = difficulty


func test_medium_creatures_come_sooner_on_harder_difficulties() -> void:
	var difficulty := Settings.difficulty
	var garrison: SiegeGarrison = autofree(SiegeGarrison.new())
	garrison.rules = {"medium": {"levels": [3, 5], "by_difficulty": {"impossible": 2.0}}}
	Settings.difficulty = "impossible"
	assert_eq(garrison._weight({"level": 2, "growth": 8}), 8.0, "low levels by growth alone")
	assert_eq(garrison._weight({"level": 3, "growth": 8}), 16.0)
	assert_eq(garrison._weight({"level": 5, "growth": 4}), 8.0)
	assert_eq(garrison._weight({"level": 6, "growth": 2}), 2.0)
	Settings.difficulty = "normal"
	assert_eq(garrison._weight({"level": 3, "growth": 8}), 8.0, "as before where none is named")
	Settings.difficulty = difficulty


func test_a_bodys_middle_is_measured_without_its_staff() -> void:
	var image := Image.create_empty(60, 60, false, Image.FORMAT_RGBA8)
	image.fill_rect(Rect2i(30, 10, 10, 50), Color.WHITE)
	image.fill_rect(Rect2i(40, 30, 20, 1), Color.WHITE)
	var frames := SpriteFrames.new()
	frames.add_animation("idle")
	frames.add_frame("idle", ImageTexture.create_from_image(image))
	frames.set_meta("anchors", {"idle": Vector2(20, 60)})
	assert_almost_eq(AssetDB._measure_middle(frames, 0.0, 50.0), 15.0, 1.0, "the body, 15 px before the feet")
	assert_eq(AssetDB._measure_middle(frames, 100.0, 200.0), 0.0, "nothing up there")


func test_a_broken_section_keeps_its_outer_edge_on_both_sides() -> void:
	if not AssetDB.has_texture("ui/siege/castle/keep"):
		pending("needs the castle's art imported")
		return
	SiegeRules.town_choice = "castle"
	var map := WorldMap.new()
	map.generate(5, "dirt")
	var units: Node2D = autofree(Node2D.new())
	var castle: SiegeCastle = autofree(SiegeCastle.new())
	castle.setup(map, units)
	var strips := func(side: String) -> Array: return castle._group_laid[castle._section_group["bottom_" + side]]
	var west: float = strips.call("west")[0]["x"].x
	var east: float = strips.call("east")[-1]["x"].y
	for side: String in ["west", "east"]:
		castle.set_state("bottom_" + side, SiegeCastle.DESTROYED)
	assert_eq(strips.call("west")[0]["x"].x, west)
	# Strips are cut from the picture's left, so the mirrored edge may differ by one.
	assert_almost_eq(strips.call("east")[-1]["x"].y, east, float(castle._strip_width))


func test_a_castles_treasure_waits_for_the_fireworks_and_then_shines() -> void:
	var elapsed := GameClock._elapsed
	GameClock._elapsed = 100.0
	var drops: ArtifactDrops = add_child_autofree(ArtifactDrops.new())
	drops.set_process(false)
	drops.setup(null, add_child_autofree(Node2D.new()), 32.0)
	drops.spawn_piles(Vector2.ZERO, [{"resource": "gold", "amount": 5}, {"resource": "ore", "amount": 5}], 1, "siege",
			Vector2.DOWN, true)
	drops.spawn_piles(Vector2.ZERO, [{"resource": "gold", "amount": 5}], 1, "plain")
	var light := JsonFile.feel("reward_shine")
	GameClock._elapsed += 5.0
	assert_false(drops._sparkles(drops._drops[0]), "no glints before its first frame has placed it")
	GameClock._elapsed -= 5.0
	GameClock._elapsed += float(light["wait"]) * 0.5
	drops._process(0.0)
	assert_false(drops._drops[0]["sprite"].visible, "not out yet")
	assert_true(drops._drops[2]["sprite"].visible, "other finds come at once")
	assert_almost_eq(float(drops._drops[1]["start"]) - float(drops._drops[0]["start"]), float(light["spread"]), 0.001,
			"one after the other")
	GameClock._elapsed += 10.0
	drops._process(0.0)
	assert_true(drops._sparkles(drops._drops[0]), "glints twinkle on it")
	assert_almost_eq(drops._pickable_after(drops._drops[0]), drops.hop_time() + float(light["rest"]), 0.001,
			"it lies there a while before it is picked up")
	assert_false(drops._sparkles(drops._drops[2]), "not on other finds")
	GameClock._elapsed = elapsed


func test_the_glints_go_with_the_last_of_a_castles_treasure() -> void:
	var elapsed := GameClock._elapsed
	GameClock._elapsed = 100.0
	for way: String in ["clicked", "swept"]:
		var drops: ArtifactDrops = add_child_autofree(ArtifactDrops.new())
		drops.setup(null, add_child_autofree(Node2D.new()), 32.0)
		drops.spawn_piles(Vector2.ZERO, [{"resource": "gold", "amount": 5}], 1, "siege", Vector2.DOWN, true)
		GameClock._elapsed += 20.0
		await wait_process_frames(2)
		var drawn := [0]
		drops._glints.draw.connect(func() -> void: drawn[0] += 1)
		if way == "clicked":
			assert_true(drops.take_at(drops._drops[0]["sprite"].position, 8.0), "the pile is taken by a click")
		else:
			assert_eq(drops.sweep(Rect2(-500, -500, 1000, 1000), 0.0), 1)
		await wait_process_frames(2)
		assert_gt(drawn[0], 0, "the glints are drawn again, now without it: " + way)
	GameClock._elapsed = elapsed
