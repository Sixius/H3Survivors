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
