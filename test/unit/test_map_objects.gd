# gdlint: disable=max-public-methods
extends GutTest
## Places on the map: where they are laid, mines' flags, and shrines' offers.

const HERO := preload("res://scenes/hero.tscn")

var map: WorldMap
var rules: Dictionary


func before_all() -> void:
	map = WorldMap.new()
	map.generate(5, "dirt")
	rules = JsonFile.load_field(MapObjectManager.PATH, "rules")


func test_the_same_seed_lays_the_same_places() -> void:
	var first := MapObjectManager.layout(map, 5, MapObjectManager.entries(), rules)
	var again := MapObjectManager.layout(map, 5, MapObjectManager.entries(), rules)
	assert_gt(first.size(), 0)
	assert_eq(first.map(_spot), again.map(_spot))
	var other := MapObjectManager.layout(map, 6, MapObjectManager.entries(), rules)
	assert_ne(first.map(_spot), other.map(_spot))


func test_places_stand_on_open_ground_apart_and_away_from_the_start() -> void:
	var spots := MapObjectManager.layout(map, 5, MapObjectManager.entries(), rules)
	var start := map.cell_at(Vector2.ZERO)
	var cells: Array[Vector2i] = []
	for spot: Dictionary in spots:
		var cell := map.cell_at(spot["position"])
		assert_eq(map.cover_of(cell), "", "%s on scenery" % spot["entry"]["id"])
		assert_eq(map.road_of(cell), "", "%s on a road" % spot["entry"]["id"])
		assert_false(map.in_siege(cell), "%s in the castle's patch" % spot["entry"]["id"])
		var from_start := Vector2(cell - start).length()
		assert_gte(from_start, float(rules["start_clear"]))
		var distance: Array = spot["entry"]["distance"]
		# A bank finding no spot in its corner at its distance may stand further out.
		if spot["entry"]["effect"]["type"] == "creature_bank":
			distance = [minf(distance[0], rules["bank_corners"]["fallback_distance"][0]),
					maxf(distance[1], rules["bank_corners"]["fallback_distance"][1])]
		assert_between(from_start / (map.size / 2.0), distance[0] - 0.02, distance[1] + 0.02)
		# On a crowded map one may stand nearer than the spacing, never on another.
		for other in cells:
			assert_gte(Vector2(other - cell).length(), 1.0)
		cells.append(cell)


func test_the_rarest_places_are_always_laid() -> void:
	for run_seed: int in [1, 2, 3, 4]:
		var spots := MapObjectManager.layout(map, run_seed, MapObjectManager.entries(), rules)
		var ids := spots.map(func(spot: Dictionary) -> String: return spot["entry"]["id"])
		assert_eq(ids.count("hill_fort"), 1, "seed %d" % run_seed)
		assert_eq(ids.count("shrine_of_magic_mastery"), 2, "seed %d" % run_seed)


func test_no_place_is_left_out_on_any_map() -> void:
	# About 1 map in 4 lacked an Obelisk, and every map a few other places,
	# before places could stand nearer than the spacing.
	var wanted := 0
	for entry: Dictionary in MapObjectManager.entries():
		if entry["placement"] == "map" and entry["effect"]["type"] != "creature_bank":
			wanted += int(entry.get("count", 0))
	for run_seed in range(1, 13):
		var crowded := WorldMap.new()
		crowded.generate(run_seed, "dirt")
		var spots := MapObjectManager.layout(crowded, run_seed, MapObjectManager.entries(), rules)
		var ids := spots.map(func(spot: Dictionary) -> String: return spot["entry"]["id"])
		assert_eq(ids.count("obelisk"), 8, "seed %d" % run_seed)
		var banks := spots.filter(func(spot: Dictionary) -> bool:
			return spot["entry"]["effect"]["type"] == "creature_bank").size()
		assert_eq(banks, _bank_kinds("impossible").size(), "seed %d: one bank of every kind" % run_seed)
		assert_eq(spots.size() - banks, wanted, "seed %d" % run_seed)
		# However near they stand, none is laid over another's ground.
		var grounds: Array[Rect2i] = []
		for spot: Dictionary in spots:
			var ground := MapObjectManager.footprint(crowded.cell_at(spot["position"]), spot["entry"].get("size", [1, 1]))
			assert_false(grounds.any(func(other: Rect2i) -> bool: return other.intersects(ground)),
					"seed %d: %s on another place" % [run_seed, spot["entry"]["id"]])
			grounds.append(ground)


func test_a_place_with_no_room_stands_nearer_or_elsewhere() -> void:
	# No try can land at this spacing, so each takes the open tile farthest from the rest.
	var tight := rules.duplicate()
	tight["spacing"] = 10000
	tight["closer"] = []
	var stone := MapObjectManager.find("obelisk")
	assert_eq(MapObjectManager.layout(map, 5, [stone], tight).size(), int(stone["count"]))
	# A ring with no ground at all: laid elsewhere on the map.
	var nowhere := stone.duplicate()
	nowhere["distance"] = [5.0, 6.0]
	assert_eq(MapObjectManager.layout(map, 5, [nowhere], rules).size(), int(stone["count"]))


func test_drifting_places_are_not_laid_with_the_map() -> void:
	var spots := MapObjectManager.layout(map, 5, MapObjectManager.entries(), rules)
	for spot: Dictionary in spots:
		assert_ne(spot["entry"]["id"], "windmill")


func test_a_drifting_place_never_stands_on_another_place() -> void:
	var windmill := MapObjectManager.find("windmill")
	var fort: MapSite = autofree(MapSite.new())
	fort.setup(MapObjectManager.find("hill_fort"), "ui/map_object/hill_fort", rules, 0)
	var spot: Dictionary = MapObjectManager.layout(map, 5, MapObjectManager.entries(), rules).filter(
			func(laid: Dictionary) -> bool: return laid["entry"]["id"] == "hill_fort")[0]
	fort.position = spot["position"]
	var others: Array = [fort]
	assert_false(MapObjectManager.clear_spot(map, fort.position, windmill, others, rules), "on the Hill Fort")
	var near := fort.position + Vector2(float(rules["spacing"]) - 1.0, 0.0) * map.tile
	assert_false(MapObjectManager.clear_spot(null, near, windmill, others, rules), "inside its spacing")
	var far := fort.position + Vector2(float(rules["spacing"]) + 1.0, 0.0) * map.tile
	assert_true(MapObjectManager.clear_spot(null, far, windmill, others, rules), "clear of it")
	assert_true(MapObjectManager.clear_spot(null, fort.position, windmill, [], rules), "nothing else about")


func test_a_flag_rises_while_the_hero_stays_and_sinks_slowly_when_they_leave() -> void:
	var setup := _site("ore_pit")
	var behavior: MapObjectBehavior = setup[0]
	var site: MapSite = setup[1]
	var seconds: float = site.entry["effect"]["seconds"]
	behavior.update(site, true, seconds / 2.0)
	assert_almost_eq(site.progress, 0.5, 0.001)
	behavior.update(site, false, seconds / 2.0)
	assert_almost_eq(site.progress, 0.5 - 0.5 * site.entry["effect"]["drain"], 0.001)
	assert_false(site.owned)
	behavior.update(site, true, seconds)
	assert_true(site.owned)
	assert_true(site.used)


func test_intelligence_raises_a_flag_faster() -> void:
	var setup := _site("ore_pit")
	var behavior: MapObjectBehavior = setup[0]
	var site: MapSite = setup[1]
	var hero: Hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("sandro"))
	hero.set_process(false)
	hero.spellbook.set_process(false)
	behavior.manager.hero = hero
	hero.skills.acquire("intelligence")
	var seconds: float = site.entry["effect"]["seconds"]
	behavior.update(site, true, seconds / 4.0)
	assert_almost_eq(site.progress, 0.25 * 1.25, 0.001, "Basic: 25% faster")


func test_each_mine_held_adds_its_share_of_the_runs_ore() -> void:
	var behavior: MapObjectBehavior = MapObjectManager.BEHAVIORS["capture"].new()
	var held: Array[MapSite] = []
	for i in 3:
		held.append(_site("ore_pit")[1])
	held[0].set_owned()
	held[1].set_owned()
	var share: float = held[0].entry["effect"]["run_bonus"]
	assert_eq(behavior.run_bonus(held, {"ore": 100, "gold": 5000}), {"ore": roundi(100 * share * 2)})
	assert_eq(behavior.run_bonus(held, {}), {"ore": 0})


func test_shrines_offer_spells_of_their_level_within_the_level_up_rules() -> void:
	Rng.seed_run(5)
	var hero: Hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("sandro"))
	hero.set_process(false)
	hero.spellbook.set_process(false)
	for level: int in [1, 2]:
		var offers := LevelUpPool.spell_offers(hero, level, 3, "test")
		assert_gt(offers.size(), 0, "level %d" % level)
		assert_lte(offers.size(), 3)
		for offer: Dictionary in offers:
			assert_eq(int(SpellData.find(offer["id"])["spell_level"]), level)
	# Third level spells need Wisdom.
	assert_eq(LevelUpPool.spell_offers(hero, 3, 3, "test"), [])
	hero.skills.acquire("wisdom")
	assert_gt(LevelUpPool.spell_offers(hero, 3, 3, "test").size(), 0)
	assert_eq(LevelUpPool.spell_offers(hero, 3, 3, "test"), LevelUpPool.spell_offers(hero, 3, 3, "test"),
			"the same shrine offers the same")


func test_a_learning_stone_with_no_experience_lying_is_left_for_later() -> void:
	var setup := _site("learning_stone")
	var behavior: MapObjectBehavior = setup[0]
	var site: MapSite = setup[1]
	behavior.manager.experience = autofree(ExperienceManager.new())
	assert_eq(behavior.visit(site), {}, "no window")
	assert_false(site.used)


func test_every_behavior_names_what_it_misses() -> void:
	for type: String in MapObjectManager.BEHAVIORS:
		if type == "upgrade_allies":
			assert_eq(MapObjectManager.BEHAVIORS[type].problems({"type": type}).size(), 2)
		else:
			assert_gt(MapObjectManager.BEHAVIORS[type].problems({"type": type}).size(), 0, type)
	for entry: Dictionary in MapObjectManager.entries():
		var behavior: GDScript = MapObjectManager.BEHAVIORS[entry["effect"]["type"]]
		assert_eq(behavior.problems(entry["effect"]).size(), 0, entry["id"])


# [behavior, site] for an entry, with a manager that is not in a run.
func _site(id: String) -> Array:
	var manager: MapObjectManager = autofree(MapObjectManager.new())
	var behavior: MapObjectBehavior = MapObjectManager.BEHAVIORS[MapObjectManager.find(id)["effect"]["type"]].new()
	behavior.manager = manager
	var site: MapSite = autofree(MapSite.new())
	var entry := MapObjectManager.find(id)
	site.setup(entry, entry["art"], rules, 0)
	return [behavior, site]


func test_any_part_of_the_heros_body_touching_a_places_body_visits_it() -> void:
	var site: MapSite = autofree(MapSite.new())
	var entry := MapObjectManager.find("university")
	site.setup(entry, entry["art"], rules, 0)
	site.position = Vector2(200, 200)
	var reach := float(rules["reach"])
	var body := Rect2(site.body().position + site.position, site.body().size)
	assert_true(body.has_area(), "a body to touch")
	assert_eq(site.touch_area(), body.grow(reach), "its body grown by the shared reach")
	var hero := Vector2(20, 40)
	assert_true(site.touches(Rect2(body.get_center(), hero)), "a Hero standing on it")
	assert_true(site.touches(Rect2(body.position - hero - Vector2.ONE * (reach - 1), hero)), "a corner just within reach")
	assert_false(site.touches(Rect2(body.position - hero - Vector2.ONE * (reach + 1), hero)), "a corner just past reach")
	assert_true(site.touches(Rect2(Vector2(body.end.x + reach - 1, body.position.y - hero.y + 5), hero)),
			"only the Hero's feet by its back corner")
	assert_false(site.touches(Rect2(Vector2(body.position.x - hero.x - reach - 1, body.get_center().y), hero)),
			"beside it, apart")


func test_a_pictures_body_leaves_out_its_shadow() -> void:
	# 40 by 20: a solid house at x 20-39 and a half see-through shadow at x 0-19.
	var image := Image.create(40, 20, false, Image.FORMAT_RGBA8)
	image.fill_rect(Rect2i(0, 10, 20, 10), Color(0, 0, 0, 0.5))
	image.fill_rect(Rect2i(20, 0, 20, 20), Color(0.6, 0.4, 0.2, 1.0))
	var body := AssetDB.solid_rect_of(ImageTexture.create_from_image(image))
	assert_eq(body, Rect2(20, 0, 20, 20), "only the solid pixels")


func test_ambient_loops_are_counted_in_tiles_from_a_places_ground() -> void:
	var site: MapSite = autofree(MapSite.new())
	site.entry = {"size": [3, 2]}
	site.position = Vector2(100, 100)
	assert_eq(MapObjectManager.tiles_off(site, Vector2(100, 90), 32.0), 0, "on its ground")
	assert_eq(MapObjectManager.tiles_off(site, Vector2(140, 80), 32.0), 0, "anywhere on its 3 by 2 tiles")
	assert_eq(MapObjectManager.tiles_off(site, Vector2(160, 110), 32.0), 1, "a tile off its corner, as a king moves")
	assert_eq(MapObjectManager.tiles_off(site, Vector2(100, 20), 32.0), 1, "a tile above its back")
	assert_eq(MapObjectManager.tiles_off(site, Vector2(100, 200), 32.0), 4, "four tiles before its foot")
	var steps: Array = rules["ambient"]["distances"]
	assert_eq(steps.size(), 4, "heard up to 3 tiles off, as VCMI")


func test_a_place_sorts_by_the_back_of_its_ground_so_a_unit_on_it_is_drawn_over_it() -> void:
	var site: MapSite = autofree(MapSite.new())
	var entry := MapObjectManager.find("gold_mine")
	site.setup(entry, entry["art"], rules, 0, 32.0)
	var sprite: AnimatedSprite2D = site.get_child(0)
	assert_true(site.y_sort_enabled, "the picture sorts among the units")
	assert_eq(sprite.position.y, -float(entry["size"][1]) * 32.0, "sorted at the ground's back edge")
	var first := sprite.sprite_frames.get_frame_texture("idle", 0)
	var size := first.get_size() if first != null else Vector2.ZERO
	var anchors: Dictionary = sprite.sprite_frames.get_meta("anchors", {})
	var anchor: Vector2 = anchors.get("idle", Vector2(size.x / 2.0, size.y))
	assert_eq(sprite.position + sprite.offset, -anchor, "the picture stays where it stood")


func test_the_capture_ring_centres_on_the_solid_art_not_the_frame() -> void:
	# A 20x10 frame, its art in columns 10 to 17 with a one-pixel flagpole at 19,
	# and a half see-through shadow in columns 0 to 9 that doesn't count.
	var image := Image.create(20, 10, false, Image.FORMAT_RGBA8)
	for y in 10:
		for x in 10:
			image.set_pixel(x, y, Color(0, 0, 0, 0.5))
		for x in range(10, 18):
			image.set_pixel(x, y, Color.WHITE)
	image.set_pixel(19, 0, Color.WHITE)
	var frame := AtlasTexture.new()
	frame.atlas = ImageTexture.create_from_image(image)
	frame.region = Rect2(2, 0, 18, 10)
	frame.margin = Rect2(2, 0, 2, 0)
	# MapSite.setup centres the ring on AssetDB.solid_rect(), which measures a frame so.
	var middle := AssetDB.solid_rect_of(frame, 0.03).get_center()
	assert_almost_eq(middle.x, 14.0, 0.01, "the middle of the solid columns, the flagpole trimmed off")
	assert_almost_eq(middle.y, 5.0, 0.01, "the middle of the solid rows")
	assert_eq(AssetDB.solid_rect_of(frame, 0.0).get_center().x, 15.0,
			"untrimmed, the flagpole widens the box")


# A laid place as "id@position", to compare maps.
func _spot(spot: Dictionary) -> String:
	return "%s@%s" % [spot["entry"]["id"], spot["position"]]


func test_a_prison_frees_a_locked_hero_of_the_heros_town_and_saves_them() -> void:
	SaveData.reset_heroes_freed()
	var setup := _site("prison")
	var behavior: MapObjectBehavior = setup[0]
	var site: MapSite = setup[1]
	behavior.manager.hero = _hero("adelaide")
	assert_true(behavior.can_appear(site.entry))
	var request := behavior.visit(site)
	assert_eq(request.get("show"), "prison")
	var heroes: Array = request.get("heroes", [])
	var jingles: Array = site.entry["effect"]["jingles"]
	var wanted: int = jingles.filter(func(jingle: Dictionary) -> bool: return jingle["show"] == request.get("flash"))[0]["heroes"]
	assert_eq(heroes.size(), wanted, "as many Heroes as the jingle says")
	var ids := {}
	for hero: Dictionary in heroes:
		ids[hero["id"]] = true
		assert_has(["orrin", "rion", "lord_haart", "adela", "cuthbert", "loynis", "caitlin", "christian"], hero["id"],
				"a locked Castle Hero")
		assert_has(SaveData.heroes_freed(), hero["id"], "saved at once")
		assert_true(HeroData.is_unlocked(HeroData.find(hero["id"])))
	assert_eq(ids.size(), heroes.size(), "no Hero twice")
	assert_true(site.used)
	assert_has(["base", "rare", "jackpot"], request.get("flash"))
	SaveData.reset_heroes_freed()


func test_no_prison_is_laid_once_the_towns_heroes_are_all_free() -> void:
	SaveData.reset_heroes_freed()
	var hero := _hero("sandro")
	hero.map = map
	assert_eq(_prisons_laid(hero), 1, "a locked Necropolis Hero: one Prison")
	SaveData.free_hero("septienna")
	assert_eq(_prisons_laid(hero), 1, "one still locked")
	for other: Dictionary in HeroData.all():
		if other["town"] == "necropolis":
			SaveData.free_hero(other["id"])
	assert_eq(_prisons_laid(hero), 0, "every Necropolis Hero free: no Prison")
	hero.map = null
	SaveData.reset_heroes_freed()


func test_at_most_one_prison_in_a_run() -> void:
	for run_seed: int in [1, 2, 3, 4, 5, 6]:
		var spots := MapObjectManager.layout(map, run_seed, MapObjectManager.entries(), rules)
		var ids := spots.map(func(spot: Dictionary) -> String: return spot["entry"]["id"])
		assert_eq(ids.count("prison"), 1, "seed %d" % run_seed)


func test_the_dragon_utopia_takes_a_corner_on_impossible() -> void:
	for run_seed in range(1, 31):
		var ids := MapObjectManager.layout(map, run_seed, _entries_on("impossible"), rules).map(
				func(spot: Dictionary) -> String: return spot["entry"]["id"])
		assert_eq(ids.count("dragon_utopia"), 1, "seed %d" % run_seed)


func test_a_creature_bank_stands_towards_each_corner() -> void:
	var start := map.cell_at(Vector2.ZERO)
	for difficulty: String in ["normal", "impossible"]:
		var strongest := _bank_kinds(difficulty)
		strongest.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return a["effect"]["least_waves"] > b["effect"]["least_waves"])
		strongest = strongest.slice(0, 4)
		for run_seed: int in [1, 2, 3, 4, 5, 6]:
			var corners := {}
			for spot: Dictionary in MapObjectManager.layout(map, run_seed, _entries_on(difficulty), rules):
				if not spot["entry"] in strongest:
					continue
				var offset := Vector2(map.cell_at(spot["position"]) - start)
				corners[Vector2i(signi(roundi(offset.x)), signi(roundi(offset.y)))] = true
			assert_eq(corners.size(), 4, "%s, seed %d: a strong one in each corner" % [difficulty, run_seed])


func test_every_kind_of_bank_is_on_every_map_the_easy_ones_nearer() -> void:
	var start := map.cell_at(Vector2.ZERO)
	for difficulty: String in ["normal", "impossible"]:
		var far := {}
		for run_seed in range(1, 31):
			var spots := MapObjectManager.layout(map, run_seed, _entries_on(difficulty), rules).filter(
					func(spot: Dictionary) -> bool: return spot["entry"]["effect"]["type"] == "creature_bank")
			var ids := spots.map(func(spot: Dictionary) -> String: return spot["entry"]["id"])
			for kind: Dictionary in _bank_kinds(difficulty):
				assert_eq(ids.count(kind["id"]), 1, "%s, seed %d: %s" % [difficulty, run_seed, kind["id"]])
			for spot: Dictionary in spots:
				var id: String = spot["entry"]["id"]
				far[id] = far.get(id, 0.0) + Vector2(map.cell_at(spot["position"]) - start).length() / 30.0
		assert_eq(far.has("dragon_utopia"), difficulty == "impossible", "%s: a Dragon Utopia" % difficulty)
		var strongest := ["cyclops_stockpile", "naga_bank", "griffin_conservatory"]
		if difficulty == "impossible":
			strongest.append("dragon_utopia")
		for easy: String in ["crypt", "imp_cache", "dwarven_treasury", "dragon_fly_hive"]:
			for strong: String in strongest:
				assert_lt(far[easy], far[strong], "%s: %s nearer the middle than %s" % [difficulty, easy, strong])


# The places a run on that difficulty may lay: some are kept to a few (difficulties).
func _entries_on(difficulty: String) -> Array:
	return MapObjectManager.entries().filter(func(entry: Dictionary) -> bool:
		return difficulty in entry.get("difficulties", [difficulty]))


# The kinds of creature bank that are laid on that difficulty.
func _bank_kinds(difficulty: String) -> Array:
	return _entries_on(difficulty).filter(func(entry: Dictionary) -> bool:
		return entry["effect"]["type"] == "creature_bank" and entry["placement"] == "map" and int(entry.get("count", 0)) > 0)


func test_the_prison_jingles_come_sixty_thirty_ten() -> void:
	var behavior: GDScript = MapObjectManager.BEHAVIORS["free_hero"]
	var jingles: Array = MapObjectManager.find("prison")["effect"]["jingles"]
	var shows := {}
	for i in 1000:
		var show: String = behavior.pick_jingle(jingles, i / 1000.0)["show"]
		shows[show] = shows.get(show, 0) + 1
	assert_eq(shows, {"base": 600, "rare": 300, "jackpot": 100})
	assert_eq(jingles.map(func(jingle: Dictionary) -> int: return jingle["heroes"]), [1, 2, 3], "one, two and three Heroes")


func test_a_lucky_prison_frees_only_the_heroes_still_locked() -> void:
	SaveData.reset_heroes_freed()
	var setup := _site("prison")
	var behavior: MapObjectBehavior = setup[0]
	var site: MapSite = setup[1]
	behavior.manager.hero = _hero("adelaide")
	var locked: Array = HeroData.locked_of_town("castle").filter(func(hero: Dictionary) -> bool: return hero["id"] != "adelaide")
	for hero: Dictionary in locked.slice(1):
		SaveData.free_hero(hero["id"])
	site.entry = site.entry.duplicate(true)
	for jingle: Dictionary in site.entry["effect"]["jingles"]:
		jingle["heroes"] = 3
	var request := behavior.visit(site)
	assert_eq(request["heroes"].map(func(hero: Dictionary) -> String: return hero["id"]), [locked[0]["id"]])
	assert_eq(PrisonShow.title_of([{"name": "Orrin"}]), "Orrin is free!")
	assert_eq(PrisonShow.title_of([{"name": "Orrin"}, {"name": "Rion"}, {"name": "Adela"}]), "Orrin, Rion and Adela are free!")
	SaveData.reset_heroes_freed()


func test_the_new_heroes_start_as_the_game_files_and_the_owner_say() -> void:
	var orrin := _hero("orrin")
	assert_eq(orrin.spellbook.ids(), [], "Orrin starts with no spell")
	assert_eq(orrin.skills.level("archery"), 1)
	var rion := _hero("rion")
	assert_eq(rion.skills.level("first_aid"), 1)
	assert_eq(rion.spellbook.ids(), ["stone_skin"])
	var before := rion.stats.get_stat("damage_reduction")
	assert_true(rion.spellbook.get_spell("stone_skin").fire(), "Stone Skin casts on the Hero")
	assert_almost_eq(rion.stats.get_stat("damage_reduction") - before, 0.09, 0.0001, "+3 Defense: 9% less damage")
	rion.spellbook.get_spell("stone_skin").clear()
	assert_almost_eq(rion.stats.get_stat("damage_reduction"), before, 0.0001, "and it wears off")
	var clavius := _hero("clavius")
	assert_almost_eq(clavius.stats.get_stat("gold_per_day"), 15.0, 0.0001, "level 1: +15 gold each Day")
	clavius.skills.set_hero_level(10)
	assert_almost_eq(clavius.stats.get_stat("gold_per_day"), 15.0, 0.0001, "level 10: still +15")
	for id: String in ["orrin", "rion", "septienna", "clavius"]:
		assert_true(HeroData.find(id).get("locked", false), "%s starts locked" % id)


func test_the_tower_heroes_start_as_the_game_files_say() -> void:
	for id: String in ["neela", "halon", "cyra", "aine"]:
		var data := HeroData.find(id)
		assert_eq(data["town"], "tower")
		assert_true(data.get("locked", false), "%s starts locked" % id)
	var neela := _hero("neela")
	assert_eq(neela.spellbook.ids(), ["shield"])
	assert_eq(neela.skills.level("armorer"), 1)
	assert_eq(neela.skills.specialty_skill(), "armorer")
	assert_eq(_hero("halon").skills.specialty_skill(), "mysticism")
	var aine := _hero("aine")
	assert_eq(aine.spellbook.ids(), ["curse"])
	assert_almost_eq(aine.stats.get_stat("gold_per_day"), 15.0, 0.0001, "Aine: +15 gold each Day, as Clavius")


func test_cyras_haste_is_stronger_on_low_level_creatures() -> void:
	var cyra := _hero("cyra")
	assert_eq(cyra.spellbook.ids(), ["haste"])
	var haste: SpellBase = cyra.spellbook.get_spell("haste")
	cyra.skills.set_hero_level(10)
	var low := Ally.new()
	low.raw = {"level": 1}
	var high := Ally.new()
	high.raw = {"level": 5}
	assert_almost_eq(haste._for_stack({"speed": 0.3}, low)["speed"], 0.39, 0.0001, "level 10 on tier 1: +30%")
	assert_almost_eq(haste._for_stack({"speed": 0.3}, high)["speed"], 0.318, 0.0001, "on tier 5: +6%")
	var neela := _hero("neela")
	neela.spellbook.acquire("haste")
	assert_eq(neela.spellbook.get_spell("haste")._for_stack({"speed": 0.3}, low)["speed"], 0.3, "no specialty: as cast")
	low.free()
	high.free()


func test_the_easy_castle_and_necropolis_heroes_start_as_the_game_files_say() -> void:
	var towns := {"lord_haart": "castle", "adela": "castle", "cuthbert": "castle", "loynis": "castle",
			"caitlin": "castle", "isra": "necropolis", "nimbus": "necropolis", "xsi": "necropolis",
			"vidomina": "necropolis"}
	for id: String in towns:
		var data := HeroData.find(id)
		assert_eq(data["town"], towns[id])
		assert_eq(data["status"], "enabled")
		assert_true(data.get("locked", false), "%s starts locked" % id)
	assert_eq(_hero("adela").spellbook.ids(), ["bless"])
	assert_eq(_hero("lord_haart").skills.specialty_skill(), "estates")
	assert_almost_eq(_hero("caitlin").stats.get_stat("gold_per_day"), 15.0, 0.0001, "Caitlin: +15 gold each Day, as Clavius")
	var isra := _hero("isra")
	var raise := isra.stats.get_stat("raise_percent")
	isra.skills.set_hero_level(10)
	assert_gt(isra.stats.get_stat("raise_percent"), raise, "Necromancy specialty grows with level")


func test_nimbus_eagle_eye_raises_the_chance_not_the_spell_level() -> void:
	var nimbus := _hero("nimbus")
	var chance := nimbus.stats.get_stat("scroll_chance")
	var limit := nimbus.stats.get_stat("scroll_spell_level")
	nimbus.skills.set_hero_level(20)
	assert_gt(nimbus.stats.get_stat("scroll_chance"), chance)
	assert_eq(nimbus.stats.get_stat("scroll_spell_level"), limit)


func test_xsi_stone_skin_and_cuthbert_weakness_grow_with_level() -> void:
	var xsi := _hero("xsi")
	xsi.skills.set_hero_level(10)
	var before := xsi.stats.get_stat("damage_reduction")
	assert_true(xsi.spellbook.get_spell("stone_skin").fire())
	assert_almost_eq(xsi.stats.get_stat("damage_reduction") - before, 0.117, 0.0001, "level 10: +30%")
	xsi.spellbook.get_spell("stone_skin").clear()
	var cuthbert := _hero("cuthbert")
	cuthbert.skills.set_hero_level(10)
	var weakness: SpellBase = cuthbert.spellbook.get_spell("weakness")
	var creature: Creature = autofree(Creature.new())
	creature.level = 1
	creature.damage = 1.0
	weakness._affect(creature)
	var per := float(HeroData.find("cuthbert")["specialty"]["per_level"])
	assert_almost_eq(1.0 - creature.damage_dealt(), weakness.stat("effect") * (1.0 + 10.0 * per), 0.0001,
			"level 10 on level 1: ten times the specialty's share for a level")


func test_a_war_machine_specialty_starts_with_the_machine_and_its_skill() -> void:
	var torosar := _hero("torosar")
	assert_eq(torosar.skills.specialty_war_machine(), "ballista")
	assert_eq(torosar.skills.level("artillery"), 1, "Torosar learns Artillery with his Ballista")
	assert_eq(torosar.skills.level("mysticism"), 1, "and keeps his own skills")
	WarMachines.equip(torosar, [])
	assert_eq(torosar.war_machines, ["ballista"] as Array[String])
	WarMachines.equip(torosar, ["ballista", "ammo_cart"])
	assert_eq(torosar.war_machines, ["ballista", "ammo_cart"] as Array[String], "a bought one is not doubled")
	var christian := _hero("christian")
	assert_eq(christian.skills.level("artillery"), 1, "already had it: still Basic")
	var neela := _hero("neela")
	WarMachines.equip(neela, [])
	assert_eq(neela.war_machines, [] as Array[String], "no specialty: none")


func test_a_resource_specialty_gives_it_every_two_weeks() -> void:
	var rissa := _hero("rissa")
	assert_eq(rissa.skills.specialty_resource(), "mercury")
	var resources: KeptBonus = autofree(KeptBonus.new())
	resources._hero = rissa
	resources._rules = {"specialty_weeks": 2}
	for week in range(2, 8):
		resources._give_specialty(week)
	assert_eq(resources.gained, {"mercury": 3}, "Weeks 3, 5 and 7")
	var neela_resources: KeptBonus = autofree(KeptBonus.new())
	neela_resources._hero = _hero("neela")
	neela_resources._rules = {"specialty_weeks": 2}
	neela_resources._give_specialty(3)
	assert_eq(neela_resources.gained, {}, "no specialty: nothing")


func test_the_heroes_of_every_town_can_start_a_game() -> void:
	for id: String in ["xarfax", "crag_hack", "jenova", "pyre", "saurug", "ciele"]:
		assert_eq(HeroData.find(id)["status"], "enabled")
	# Every Town with buildings, Heroes and a castle is unlockable since 2026-12-01.
	for town: String in ["rampart", "inferno", "dungeon", "stronghold", "fortress", "conflux"]:
		assert_true(town in HeroData.starting_towns(), town + " is offered")
	assert_almost_eq(_hero("jenova").stats.get_stat("gold_per_day"), 15.0, 0.0001, "Jenova: +15 gold each Day, as Clavius")


func test_specialties_count_late_levels_for_less() -> void:
	var rules: Dictionary = JsonFile.cached_field("res://data/balance.json", "specialties")
	var full := int(rules["full_levels"])
	var share := float(rules["past_share"])
	assert_gt(full, 0, "the data sets a level")
	assert_eq(SkillManager.counted(full), float(full), "every level in full up to it")
	assert_almost_eq(SkillManager.counted(full + 10), full + 10.0 * share, 0.0001, "each one past it for a share")
	var sandro := _hero("sandro")
	sandro.skills.set_hero_level(full + 10)
	assert_almost_eq(sandro.skills.specialty_mult(), 1.0 + 0.05 * (full + 10.0 * share), 0.0001, "a skill specialty")
	assert_almost_eq(_hero("xsi").skills.spell_mult("stone_skin", 1), 1.0 + 0.03, 0.0001, "level 1 as ever")
	var xsi := _hero("xsi")
	xsi.skills.set_hero_level(full + 10)
	assert_almost_eq(xsi.skills.spell_mult("stone_skin", 1), 1.0 + 0.03 * (full + 10.0 * share), 0.0001, "a spell specialty")


func test_a_creature_specialty_of_some_levels_brings_more_growth() -> void:
	var listed: Array = AllyManager.rules()["specialty"]["growth_by_level"]
	var straker := _hero("straker")
	assert_gt(float(listed[1]), 0.0, "level 2 has a share in the data")
	assert_almost_eq(straker.skills.creature_growth_share({"town": "necropolis", "level": 2}), float(listed[1]), 0.0001,
			"Straker's Walking Dead and Zombies")
	assert_eq(straker.skills.creature_growth_share({"town": "necropolis", "level": 3}), 0.0, "no other tier")
	assert_eq(straker.skills.creature_growth_share({"town": "castle", "level": 2}), 0.0, "no other Town's")
	assert_eq(_hero("galthran").skills.creature_growth_share({"town": "necropolis", "level": 1}), float(listed[0]),
			"Galthran's Skeletons by their level's share")


func test_a_mine_specialty_gets_more_from_captured_mines() -> void:
	var rules: Dictionary = JsonFile.cached_field("res://data/balance.json", "specialties")["mines"]
	assert_eq(HeroData.find("elleshar")["specialty"]["skill"], rules["skill"], "Elleshar has the mines' skill as specialty")
	var elleshar := _hero("elleshar")
	elleshar.skills.set_hero_level(10)
	assert_almost_eq(elleshar.skills.mine_mult(), 1.0 + (elleshar.skills.specialty_mult() - 1.0) * float(rules["share"]), 0.0001,
			"a share of what the specialty adds to the skill")
	assert_gt(elleshar.skills.mine_mult(), 1.0)
	assert_eq(_hero("kyrre").skills.mine_mult(), 1.0, "another specialty: mines as they are")


func test_a_spell_scroll_near_the_hero_flies_to_them() -> void:
	var nimbus := _hero("nimbus")
	var scrolls: SpellScrolls = add_child_autofree(SpellScrolls.new())
	scrolls.setup(nimbus, null)
	var pull := float(scrolls._rules["pull_radius"])
	assert_gt(pull, 0.0, "the data sets a radius")
	scrolls.drop(nimbus.position + Vector2(pull * 0.9, 0.0))
	scrolls.drop(nimbus.position + Vector2(pull * 3.0, 0.0))
	var near: Sprite2D = scrolls._scrolls[0]
	var far: Sprite2D = scrolls._scrolls[1]
	var near_at := near.position
	var far_at := far.position
	scrolls._process(0.1)
	assert_lt(near.position.distance_to(nimbus.position), near_at.distance_to(nimbus.position), "the near one comes closer")
	assert_eq(far.position, far_at, "the far one lies where it fell")


func test_ulands_cure_and_coronius_slayer_grow_with_level() -> void:
	var uland := _hero("uland")
	var cure: SpellBase = uland.spellbook.get_spell("cure")
	var base: float = cure._heal_amount()
	uland.skills.set_hero_level(10)
	assert_almost_eq(cure._heal_amount(), base / 1.03 * 1.3, 0.0001, "level 1: +3%, level 10: +30%")
	var coronius := _hero("coronius")
	coronius.skills.set_hero_level(10)
	var low := Ally.new()
	low.raw = {"level": 1}
	var slayer: SpellBase = coronius.spellbook.get_spell("slayer")
	var scaled: Dictionary = slayer._for_stack({"attack_vs": {"ids": ["behemoth"], "attack": 8.0}}, low)
	var per := float(HeroData.find("coronius")["specialty"]["per_level"])
	assert_almost_eq(float(scaled["attack_vs"]["attack"]), 8.0 * (1.0 + 10.0 * per), 0.0001,
			"level 10 on tier 1: ten times the specialty's share for a level")
	low.free()


# A still Hero of that id.
func _hero(id: String) -> Hero:
	var hero: Hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find(id))
	hero.set_process(false)
	hero.spellbook.set_process(false)
	return hero


# How many Prisons a new map lays for the Hero.
func _prisons_laid(hero: Hero) -> int:
	return _laid(hero, "prison")


func test_the_grail_lies_on_open_ground_well_inside_the_map_and_off_roads() -> void:
	for run_seed: int in [1, 2, 3, 4, 5, 6]:
		var other := WorldMap.new()
		other.generate(run_seed, "grass")
		var spot := other.grail_spot
		assert_ne(spot, WorldMap.NO_SPOT, "seed %d has a Grail" % run_seed)
		assert_true(other.is_grail_ground(spot), "seed %d" % run_seed)
		assert_between(spot.x, 9, other.size - 10, "9 tiles from the edge")
		assert_between(spot.y, 9, other.size - 10, "9 tiles from the edge")
		assert_eq(other.cover_of(spot), "")
		assert_eq(other.road_of(spot), "")
		assert_false(other.in_siege(spot))
		var again := WorldMap.new()
		again.generate(run_seed, "grass")
		assert_eq(again.grail_spot, spot, "the same seed buries it in the same place")


func test_no_place_stands_on_the_grail() -> void:
	for run_seed: int in [1, 2, 3, 4]:
		var other := WorldMap.new()
		other.generate(run_seed, "dirt")
		other.grail_spot = other.cell_at(Vector2.ZERO) + Vector2i(30, 0)
		assert_false(MapObjectManager._fits(other, other.grail_spot, [1, 1]))
		for spot: Dictionary in MapObjectManager.layout(other, run_seed, MapObjectManager.entries(), rules):
			assert_ne(other.cell_at(spot["position"]), other.grail_spot)


func test_a_run_lays_eight_obelisks_spread_over_the_map() -> void:
	var nearest := float(rules["spacing"]) * float(rules["closer"].min())
	for run_seed: int in [1, 2, 3, 4, 5]:
		var cells: Array[Vector2i] = []
		for spot in MapObjectManager.layout(map, run_seed, MapObjectManager.entries(), rules):
			if spot["entry"]["id"] == "obelisk":
				cells.append(map.cell_at(spot["position"]))
		assert_eq(cells.size(), 8, "seed %d" % run_seed)
		for i in cells.size():
			for j in i:
				assert_gte(Vector2(cells[i] - cells[j]).length(), nearest, "seed %d: two Obelisks apart" % run_seed)


func test_grail_buildings_start_their_towns_artifact_hunt_and_never_add_obelisks() -> void:
	var behavior: GDScript = MapObjectManager.BEHAVIORS["reveal_puzzle"]
	var hero := _hero("sandro")
	hero.map = map
	var towns_before: Dictionary = SaveData._towns.duplicate(true)
	SaveData.reset_town("castle")
	SaveData.reset_town("necropolis")
	assert_eq(_laid(hero, "obelisk"), 8)
	_build_grail("castle")
	assert_eq(_laid(hero, "obelisk"), 8, "still 8 with Castle's Grail building")
	assert_eq(behavior.hunt_kind("necropolis"), "grail")
	SaveData.add_grail("necropolis")
	assert_eq(behavior.hunt_kind("necropolis"), "", "a Grail held, not built: no hunt")
	assert_eq(_laid(hero, "obelisk"), 0)
	SaveData.remove_grail("necropolis")
	_build_grail("necropolis")
	assert_eq(behavior.hunt_kind("necropolis"), "artifacts", "built: the Artifact hunt")
	assert_eq(_laid(hero, "obelisk"), 8, "Sandro's Town hunts for artifacts with 8, two Grail buildings built")
	Settings.grail_hunt = false
	assert_eq(behavior.hunt_kind("necropolis"), "", "no hunt with the Grail hunt off")
	assert_eq(_laid(hero, "obelisk"), 0, "and no Obelisks")
	Settings.grail_hunt = true
	SaveData._towns = towns_before
	SaveData.save()
	hero.map = null


func test_the_artifact_hunt_finds_two_to_five_artifacts_one_rare_at_least() -> void:
	var rules: Dictionary = JsonFile.load_field(ArtifactManager.PATH, "hunt_find")
	var counts := {}
	for run_seed in 200:
		var classes := ArtifactManager.hunt_classes(run_seed)
		counts[classes.size()] = true
		assert_between(classes.size(), int(rules["min"]), int(rules["max"]))
		assert_has(rules["rare"], classes[0], "the first is rare")
		assert_eq(classes, ArtifactManager.hunt_classes(run_seed), "the same seed finds the same")
	assert_eq(counts.size(), int(rules["max"]) - int(rules["min"]) + 1, "every count turns up")


func test_an_obelisk_counts_once_and_says_how_many_are_found() -> void:
	var setup := _site("obelisk")
	var behavior: MapObjectBehavior = setup[0]
	var site: MapSite = setup[1]
	var other: MapSite = autofree(MapSite.new())
	other.setup(site.entry, site.entry["art"], rules, 1)
	behavior.manager.sites.assign([site, other])
	var request := behavior.visit(site)
	assert_true(site.used, "drawn as used")
	assert_eq(request.get("caption"), "1 of 2 Obelisks")
	assert_false(other.used)


# Puts the Grail building in a Town's save as if built, whether or not
# buildings.json lists it yet.
func _build_grail(town_id: String) -> void:
	SaveData.add_building(town_id, "grail", {})


# How many of a place a new map lays for the Hero.
func _laid(hero: Hero, id: String) -> int:
	var world: Node2D = add_child_autofree(Node2D.new())
	var manager: MapObjectManager = add_child_autofree(MapObjectManager.new())
	manager.setup(hero, world, null, null, null)
	manager.set_process(false)
	return manager.sites.filter(func(site: MapSite) -> bool: return site.entry["id"] == id).size()


func test_each_obelisk_uncovers_its_share_of_the_48_pieces() -> void:
	assert_eq(PuzzleWindow.uncovered(0, 8), 0)
	assert_eq(PuzzleWindow.uncovered(1, 8), 6)
	assert_eq(PuzzleWindow.uncovered(1, 9), 5, "48 x 1 / 9, rounded down")
	assert_eq(PuzzleWindow.uncovered(8, 9), 42)
	assert_eq(PuzzleWindow.uncovered(9, 9), 48, "every Obelisk: the whole picture")
	assert_eq(PuzzleWindow.uncovered(0, 0), 0, "no hunt")


func test_the_pieces_come_from_the_game_in_its_order() -> void:
	var pieces := PuzzleWindow.pieces_of("castle")
	if pieces.is_empty():
		pending("the game's puzzle table is not imported")
		return
	var ranks := pieces.map(func(piece: Array) -> int: return int(piece[2]))
	ranks.sort()
	assert_eq(ranks, range(48), "each piece has its own place in the order")
	for town: String in ["castle", "rampart", "tower", "inferno", "necropolis", "dungeon", "stronghold",
			"fortress", "conflux"]:
		assert_eq(PuzzleWindow.pieces_of(town).size(), 48, town)
		assert_true(AssetDB.has_texture("ui/puzzle/%s/47" % town), town)


const PRIMARY_PLACES := ["mercenary_camp", "marletto_tower", "star_axis", "garden_of_revelation",
		"school_of_war", "school_of_magic", "arena", "library_of_enlightenment"]


func test_one_of_each_primary_place_is_laid_the_biggest_gains_furthest_out() -> void:
	for run_seed: int in [1, 2, 3, 4]:
		var spots := MapObjectManager.layout(map, run_seed, MapObjectManager.entries(), rules)
		var far := {}
		for spot: Dictionary in spots:
			far[spot["entry"]["id"]] = Vector2(spot["position"]).length()
		for id: String in PRIMARY_PLACES:
			assert_true(far.has(id), "seed %d lays %s" % [run_seed, id])
		for id: String in ["mercenary_camp", "marletto_tower", "star_axis", "garden_of_revelation"]:
			assert_lt(far.get(id, 0.0), far.get("arena", 0.0), "seed %d: %s nearer than the Arena" % [run_seed, id])
		assert_lt(far.get("arena", 0.0), far.get("library_of_enlightenment", 0.0), "seed %d" % run_seed)


func test_primary_places_raise_primary_skills_once() -> void:
	var hero: Hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("sandro"))
	hero.set_process(false)
	hero.spellbook.set_process(false)
	var experience: ExperienceManager = autofree(ExperienceManager.new())
	# The +1 place gives its point at once and is used up.
	var camp := _site("mercenary_camp")
	camp[0].manager.hero = hero
	camp[0].manager.experience = experience
	var attack := int(hero.stats.base_primary_skills()["attack"])
	var shown: Dictionary = camp[0].visit(camp[1])
	assert_eq(int(hero.stats.base_primary_skills()["attack"]), attack + 1)
	assert_eq(shown["caption"], "+1 Attack")
	assert_eq(shown.get("skip_setting", ""), "skill_place_windows", "its window can be ticked away")
	assert_true(camp[1].used)
	# The Arena offers two cards; declining leaves it, a card takes +2.
	var arena := _site("arena")
	arena[0].manager.hero = hero
	arena[0].manager.experience = experience
	var request: Dictionary = arena[0].visit(arena[1])
	assert_eq(request["choices"].size(), 2)
	assert_false(request.has("skip_setting"), "a place with a choice always shows its window")
	arena[0].answered(arena[1], "")
	assert_false(arena[1].used, "declined")
	var defense := int(hero.stats.base_primary_skills()["defense"])
	arena[0].answered(arena[1], "1")
	assert_eq(int(hero.stats.base_primary_skills()["defense"]), defense + 2)
	assert_true(arena[1].used)
	# The Library waits for Hero level 10, or 8 with Basic Diplomacy.
	var library := _site("library_of_enlightenment")
	library[0].manager.hero = hero
	library[0].manager.experience = experience
	var before := hero.stats.base_primary_skills()
	library[0].visit(library[1])
	assert_false(library[1].used, "level 1 is too low")
	assert_eq(library[0].required_level(library[1].entry["effect"]), 10)
	hero.skills.acquire("diplomacy")
	assert_eq(library[0].required_level(library[1].entry["effect"]), 8)
	experience.level = 8
	shown = library[0].visit(library[1])
	assert_true(library[1].used)
	assert_eq(shown["caption"], "+2 to every primary skill")
	for skill: String in before:
		assert_eq(int(hero.stats.base_primary_skills()[skill]), int(before[skill]) + 2, skill)


func test_a_school_too_dear_names_its_price_once() -> void:
	var gold := int(SaveData.resources().get("gold", 0))
	SaveData.add_resource("gold", -gold)
	var school := _site("school_of_war")
	var poor: Dictionary = school[0].visit(school[1])
	assert_eq(poor["speech"].count("1000"), 1)
	assert_eq(poor["caption"], "")
	assert_eq(poor["status"].call("0"), "poor", "on red bars")
	assert_false(poor["buy"].call("0"))
	assert_false(school[1].used, "left for later")
	SaveData.add_resource("gold", gold)


func test_a_school_trains_one_choice_at_a_click_in_the_universitys_window() -> void:
	var hero := _hero("sandro")
	var school := _site("school_of_war")
	school[0].manager.hero = hero
	var cost: int = school[1].entry["effect"]["cost"]["gold"]
	SaveData.add_resource("gold", -SaveData.resource_cap())
	SaveData.add_resource("gold", cost * 2)
	var before := hero.stats.base_primary_skills()
	var request: Dictionary = school[0].visit(school[1])
	assert_eq(request["show"], "university")
	var window: Control = load("res://ui/university_window.gd").new()
	window.setup(request)
	add_child_autofree(window)
	assert_eq(window.price_labels["0"].text, "%d Gold" % cost)
	assert_eq(window.cards["1"].hint, "+1 Defense for %d Gold" % cost)
	assert_almost_eq(window.cards["0"].position.x + window.cards["1"].position.x + window.ICON.x, window.SIZE.x, 2.0,
			"the two stand in the middle")
	assert_gt(window.price_bars["1"].position.x - window.price_bars["0"].position.x, window.BAR.x * 1.3,
			"room between them")
	assert_true(window.find_children("*", "Label", true, false).any(
			func(label: Label) -> bool: return label.text == "or"), "a choice between the two")
	assert_true(window.buy("1"))
	assert_eq(int(hero.stats.base_primary_skills()["defense"]), int(before["defense"]) + 1)
	assert_eq(int(SaveData.resources()["gold"]), cost, "paid once")
	assert_eq(window.price_labels["1"].text, "Trained")
	assert_false(window.price_icons["1"].visible, "no gold beside it")
	assert_false(window.buy("0"), "one choice a School")
	assert_eq(window.cards["0"].hint, "You can train here only once.")
	assert_eq(window.first_affordable(), "")
	assert_true(school[1].used)
	assert_eq(int(hero.stats.base_primary_skills()["attack"]), int(before["attack"]))
	SaveData.add_resource("gold", -SaveData.resource_cap())


func test_a_school_that_cant_be_paid_is_left_for_later() -> void:
	var behavior: GDScript = MapObjectManager.BEHAVIORS["raise_primary"]
	assert_false(behavior.can_pay({"gold": 1 << 40}))
	assert_true(behavior.can_pay({}))
	assert_eq(behavior.cost_line({"gold": 1000}), "Costs 1000 Gold")


func test_the_sanctuary_well_and_stables_boost_the_hero_for_three_days() -> void:
	var hero: Hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("sandro"))
	hero.set_process(false)
	hero.spellbook.set_process(false)
	var announced: Array[String] = []
	var days := 3.0 * Calendar.day_seconds()
	# The Sanctuary: nothing gets through.
	var sanctuary := _site("sanctuary")
	sanctuary[0].manager.hero = hero
	sanctuary[0].manager.announce = func(text: String) -> void: announced.append(text)
	assert_eq(sanctuary[0].visit(sanctuary[1]), {}, "no window")
	assert_true(sanctuary[1].used)
	assert_true(announced[0].contains("3 Days"), announced[0])
	var hp := hero.hp
	hero.take_damage(5.0)
	assert_eq(hero.hp, hp, "no damage while sheltered")
	assert_almost_eq(sanctuary[0].manager.boost_left("map_object/sanctuary"), days, 0.1)
	# The Magic Well and the Stables: a share more of a stat, gone when the time is.
	var regen := hero.stats.get_stat("mana_regen")
	var well := _site("magic_well")
	well[0].manager.hero = hero
	well[0].visit(well[1])
	assert_almost_eq(hero.stats.get_stat("mana_regen"), regen * 1.25, 0.001)
	var speed := hero.stats.get_stat("move_speed")
	var stables := _site("stables")
	stables[0].manager.hero = hero
	stables[0].visit(stables[1])
	assert_almost_eq(hero.stats.get_stat("move_speed"), speed * 1.1, 0.001)
	stables[0].manager.boost("map_object/stables", "move_speed", 0.1, 0.0, "Tired")
	stables[0].manager.announce = func(text: String) -> void: announced.append(text)
	stables[0].manager._end_boosts()
	assert_almost_eq(hero.stats.get_stat("move_speed"), speed, 0.001, "worn off")
	assert_eq(announced[-1], "Tired")
	# A warning shortly before it runs out (the Sanctuary's).
	stables[0].manager.boost("map_object/stables", "move_speed", 0.1, 10.0, "Tired", "Tired in %d", 4.0)
	stables[0].manager._end_boosts()
	assert_eq(announced[-1], "Tired", "no warning yet")
	GameClock._elapsed += 6.5
	stables[0].manager._end_boosts()
	stables[0].manager._end_boosts()
	assert_eq(announced[-1], "Tired in 4")
	assert_eq(announced.count("Tired in 4"), 1, "said once")
	assert_true((MapObjectManager.find("sanctuary")["effect"] as Dictionary).has("warn_text"), "the Sanctuary warns")


func test_one_to_three_of_the_boost_places_and_one_to_four_wagons_a_run() -> void:
	var counts := {}
	for run_seed in range(1, 41):
		Rng.seed_run(run_seed)
		var setup := _site("sanctuary")
		for id: String in ["sanctuary", "magic_well", "stables", "wagon"]:
			var count: int = setup[0].run_count(MapObjectManager.find(id))
			var bounds := [1, 4] if id == "wagon" else [1, 3]
			assert_between(count, bounds[0], bounds[1], id)
			counts.get_or_add(id, {})[count] = true
	for id: String in counts:
		assert_eq(counts[id].size(), 4 if id == "wagon" else 3, "%s comes in every number" % id)


func test_a_wagon_holds_an_artifact_resources_or_nothing() -> void:
	var found := {"artifact": 0, "resource": 0, "empty": 0}
	for number in 200:
		var resources: ResourceManager = autofree(ResourceManager.new())
		var setup := _site("wagon")
		var site: MapSite = setup[1]
		site.number = number
		var manager: MapObjectManager = setup[0].manager
		manager.resources = resources
		manager.give_artifact = func(_class: String, _at: Vector2, _place: String) -> bool:
			found["artifact"] += 1
			return true
		manager.announce = func(_text: String) -> void: found["empty"] += 1
		var picked := []
		resources.picked_up.connect(func(resource: String, amount: int) -> void: picked.append([resource, amount]))
		setup[0].visit(site)
		assert_true(site.used)
		if not picked.is_empty():
			found["resource"] += 1
			assert_ne(picked[0][0], "gold")
			assert_between(int(picked[0][1]), 2, 5)
	assert_between(found["artifact"], 50, 110, "about 40%")
	assert_between(found["resource"], 75, 125, "about half")
	assert_between(found["empty"], 5, 40, "about a tenth")


func test_the_water_wheel_comes_once_and_less_as_gold_is_owned() -> void:
	var wheel := MapObjectManager.find("water_wheel")
	assert_eq(MapObjectManager.gold_share(1000, wheel["gold_weight"]), 1.0)
	assert_almost_eq(MapObjectManager.gold_share(3250, wheel["gold_weight"]), 0.5, 0.001)
	assert_eq(MapObjectManager.gold_share(5000, wheel["gold_weight"]), 0.0)
	var manager: MapObjectManager = autofree(MapObjectManager.new())
	var owned := int(SaveData.resources().get("gold", 0))
	var weight := float(wheel["weight"]) * MapObjectManager.gold_share(owned, wheel["gold_weight"])
	assert_almost_eq(manager.drift_weight(wheel), weight if weight >= 0.0001 else 0.0, 0.001)
	manager._drifted_ids["water_wheel"] = 1
	assert_eq(manager.drift_weight(wheel), 0.0, "never a second")
	assert_gt(manager.drift_weight(MapObjectManager.find("windmill")), 0.0, "the Windmill keeps coming")


func test_a_scholar_comes_each_time_two_weeks_have_passed() -> void:
	var scholar := MapObjectManager.find("scholar")
	var weeks := range(1, 9).filter(func(week: int) -> bool: return MapObjectManager.arrives_in_week(scholar, week))
	assert_eq(weeks, [3, 5, 7])
	assert_false(MapObjectManager.arrives_in_week(MapObjectManager.find("windmill"), 3), "only with every_weeks")
	var manager: MapObjectManager = autofree(MapObjectManager.new())
	assert_eq(manager.drift_weight(scholar), 0.0, "never among the weighted drift")
	for spot: Dictionary in MapObjectManager.layout(map, 5, MapObjectManager.entries(), rules):
		assert_ne(spot["entry"]["id"], "scholar", "not laid with the map")


func test_a_scholar_raises_one_spell_and_is_left_when_none_can_rise() -> void:
	var hero: Hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("sandro"))
	hero.set_process(false)
	hero.spellbook.set_process(false)
	hero.spellbook.acquire("magic_arrow")
	hero.spellbook.acquire("haste")
	var shown: Array[String] = []
	var announced: Array[String] = []
	var scholar := _site("scholar")
	scholar[0].manager.hero = hero
	scholar[0].manager.spell_upgraded = func(id: String) -> void: shown.append(id)
	scholar[0].manager.announce = func(text: String) -> void: announced.append(text)
	var levels := _spell_levels(hero)
	assert_eq(scholar[0].visit(scholar[1]), {}, "no window")
	assert_true(scholar[1].used, "used up, so it goes")
	assert_eq(_spell_levels(hero), levels + 1, "one spell, one level")
	assert_eq(shown.size(), 1, "the spell is shown")
	assert_true(shown[0] in hero.spellbook.ids())
	assert_eq(announced, [] as Array[String])
	# Every spell at its top level: nothing happens and the Scholar stays.
	for id: String in hero.spellbook.ids():
		var spell := hero.spellbook.get_spell(id)
		while spell.level < SpellBase.top_level(spell.data):
			hero.spellbook.level_up(id)
	levels = _spell_levels(hero)
	var second := _site("scholar")
	second[0].manager.hero = hero
	second[0].manager.spell_upgraded = func(id: String) -> void: shown.append(id)
	second[0].manager.announce = func(text: String) -> void: announced.append(text)
	assert_eq(second[0].visit(second[1]), {}, "no window")
	assert_false(second[1].used, "left for later")
	assert_eq(_spell_levels(hero), levels)
	assert_eq(shown.size(), 1)
	assert_eq(announced.size(), 1)


# The Hero's spell levels added up.
func _spell_levels(hero: Hero) -> int:
	var total := 0
	for id: String in hero.spellbook.ids():
		total += hero.spellbook.get_spell(id).level
	return total


func test_a_gain_shows_a_small_icon_before_its_words() -> void:
	var number: DamageNumber = add_child_autofree(DamageNumber.new())
	var icon := AssetDB.get_texture("spell/magic_arrow")
	number.show_icon_text("Upgraded", Vector2.ZERO, Color.WHITE, 30.0, 1.0, icon, 0.5)
	var picture: Sprite2D = number.get_child(1)
	var label: Label = number.get_child(0)
	assert_true(picture.visible)
	assert_eq(picture.scale, Vector2.ONE * 0.5)
	assert_lt(picture.position.x, label.position.x, "the icon comes first")
	assert_almost_eq(number.height(), maxf(label.size.y, icon.get_height() * 0.5), 0.01)
	number.show_number(3.0, Vector2.ZERO, Color.WHITE, 30.0, 1.0, icon)
	assert_eq(picture.scale, Vector2.ONE, "full size again for a resource")
	assert_gt(picture.position.x, label.position.x, "and after the number")


# What a resource specialty gives, kept here and not in the save.
class KeptBonus extends ResourceManager:
	var gained: Dictionary = {}

	func add_bonus(resource: String, amount: int) -> void:
		gained[resource] = int(gained.get(resource, 0)) + amount


func test_artifacts_found_in_a_run_dont_repeat_while_the_class_has_others() -> void:
	var artifacts := ArtifactManager.new()
	artifacts.setup(StatBlock.new())
	var working := ArtifactManager.all().filter(func(a: Dictionary) -> bool:
		return a["class"] == "treasure" and a.get("status", "") == ArtifactManager.WORKING \
				and ArtifactManager.is_offered(a) and a.get("parts", []).is_empty())
	var seen: Dictionary = {}
	for i in working.size():
		var id := artifacts.pick("treasure")
		assert_false(seen.has(id), "no repeat before every Treasure artifact came once")
		seen[id] = true
	assert_ne(artifacts.pick("treasure"), "", "then repeats are allowed")


func test_parts_inside_a_combination_artifact_count_as_carried() -> void:
	var artifacts := ArtifactManager.new()
	artifacts.setup(StatBlock.new())
	assert_true(artifacts.equip("ironfist_of_the_ogre"))
	artifacts.take("diplomats_suit")
	artifacts.take("diplomats_suit")
	var parts: Array = ArtifactManager.find("ironfist_of_the_ogre")["parts"] + ArtifactManager.find("diplomats_suit")["parts"]
	for part: String in parts:
		assert_has(artifacts.held(), part)
	for artifact_class: String in ["treasure", "minor", "major", "relic"]:
		var fresh := ArtifactManager.all().filter(func(a: Dictionary) -> bool:
			return a["class"] == artifact_class and a.get("status", "") == ArtifactManager.WORKING \
					and ArtifactManager.is_offered(a) and a.get("parts", []).is_empty() \
					and not a.has("found_in") and not a["id"] in parts)
		for i in fresh.size():
			assert_does_not_have(parts, artifacts.pick(artifact_class), "%s %d" % [artifact_class, i])


func test_artifacts_found_in_one_place_come_only_from_it() -> void:
	var only := ["armageddons_blade", "vial_of_dragon_blood"]
	for id: String in only:
		var place: String = ArtifactManager.find(id)["found_in"]
		assert_eq(place, "dragon_utopia")
		assert_false(MapObjectManager.find(place).is_empty(), "a place there is")
	# Each relic comes once before any repeats, so this many picks go through them all.
	for place: String in ["", "crypt", "dragon_utopia"]:
		var artifacts := ArtifactManager.new()
		artifacts.setup(StatBlock.new())
		var found: Array = range(ArtifactManager.all().size()).map(func(_i: int) -> String:
			return artifacts.pick("relic", [], place))
		for id: String in only:
			assert_eq(id in found, place == "dragon_utopia", "%s from '%s'" % [id, place])


# A tile a place could stand on, near the map's middle.
func _open_cell() -> Vector2i:
	var middle := Vector2i(map.size / 2, map.size / 2)
	for ring in map.size / 2:
		for x in range(-ring, ring + 1):
			for y in range(-ring, ring + 1):
				if MapObjectManager._fits(map, middle + Vector2i(x, y), [2, 1]):
					return middle + Vector2i(x, y)
	return MapObjectManager.NO_CELL


func test_a_seers_hut_marks_a_spot_and_its_treasure_is_dug_up_once() -> void:
	var setup := _site("seers_hut")
	var behavior: MapObjectBehavior = setup[0]
	var site: MapSite = setup[1]
	var manager: MapObjectManager = behavior.manager
	manager.hero = _hero("sandro")
	manager.hero.map = map
	manager.resources = autofree(ResourceManager.new())
	manager.resources._hero = manager.hero
	var said := []
	manager.announce = func(text: String) -> void: said.append(text)
	var home := _open_cell()
	site.position = map.middle_of(home)
	manager.sites.assign([site])
	var effect: Dictionary = site.entry["effect"]
	var request := behavior.visit(site)
	var spot: Vector2i = request.get("spot", MapObjectManager.NO_CELL)
	assert_eq(request.get("show"), "seer_map")
	assert_true(MapObjectManager._fits(map, spot, [1, 1]), "the X is on open ground")
	assert_lte(Vector2(spot - home).length(), float(effect["dig_distance"][1]) + 1.0, "within its distance")
	assert_eq((request["rewards"] as Array).size(), 1 + int(effect["kinds"]), "gold and its resources")
	assert_false(site.used, "the Hut waits for the dig")
	var again := behavior.visit(site)
	assert_eq(again.get("spot"), spot, "a second touch shows the same spot")
	assert_string_contains(again["text"], "not found")
	var dropped := []
	manager.drop_piles = func(piles: Array[Dictionary], at: Vector2, _number: int) -> void:
		dropped.append([piles, at])
	var reach := int(effect["dig_reach"])
	assert_false(behavior.dig_up(spot + Vector2i(reach + 2, 0)), "a dig too far off finds nothing")
	assert_true(behavior.dig_up(spot + Vector2i(reach, 0)), "a dig within reach finds it")
	assert_true(site.used)
	assert_eq(dropped.size(), 1, "the treasure springs out once")
	assert_eq(dropped[0][1], map.middle_of(spot + Vector2i(reach, 0)), "out of the hole")
	var quest: Dictionary = site.state["quest"]
	var totals := {}
	var piles_of_gold := 0
	for pile: Dictionary in dropped[0][0]:
		totals[pile["resource"]] = int(totals.get(pile["resource"], 0)) + int(pile["amount"])
		if pile["resource"] == "gold":
			piles_of_gold += 1
		else:
			assert_lte(pile["amount"], effect["pile_size"], "each resource pile is small, the last what is left")
	var treasure := {"gold": quest["gold"]}
	for part: Dictionary in quest["resources"]:
		treasure[part["resource"]] = part["amount"]
	assert_eq(treasure.size(), 1 + int(effect["kinds"]), "its resources differ")
	assert_eq(totals, treasure, "the piles add up to the treasure")
	assert_between(piles_of_gold, int(effect["piles_of_gold"][0]), int(effect["piles_of_gold"][1]), "gold in many piles")
	assert_eq(said, [effect["found_text"]])
	assert_false(behavior.dig_up(spot), "only once")


func test_the_cartographer_buries_the_treasure_of_huts_not_visited() -> void:
	var setup := _site("seers_hut")
	var behavior: MapObjectBehavior = setup[0]
	var site: MapSite = setup[1]
	var manager: MapObjectManager = behavior.manager
	manager.hero = _hero("sandro")
	manager.hero.map = map
	manager._behaviors["dig_quest"] = behavior
	site.position = map.middle_of(_open_cell())
	manager.sites.assign([site])
	assert_eq(manager.dig_quests().size(), 0)
	manager.bury_treasures()
	assert_eq(manager.dig_quests().size(), 1, "buried with no visit")
	var spot: Vector2i = site.state["quest"]["cell"]
	manager.bury_treasures()
	assert_eq(site.state["quest"]["cell"], spot, "once only")
	var request := behavior.visit(site)
	assert_eq(request["spot"], spot, "the Hut shows the spot already marked")
	assert_string_contains(request["text"], "Treasure lies buried", "the first visit still tells of it")
	assert_string_contains(behavior.visit(site)["text"], "not found")
	manager.resources = autofree(ResourceManager.new())
	manager.resources._hero = manager.hero
	assert_true(behavior.dig_up(spot))
	manager.bury_treasures()
	assert_eq(manager.dig_quests().size(), 0, "a treasure dug up stays dug up")


func test_a_seers_treasure_spot_is_the_same_for_the_same_seed_and_further_pays_more() -> void:
	var behavior: GDScript = MapObjectManager.BEHAVIORS["dig_quest"]
	assert_eq(behavior.way(Vector2(5, 0)), "east")
	assert_eq(behavior.way(Vector2(0, -5)), "north")
	assert_eq(behavior.way(Vector2(-4, 4)), "south-west")
	assert_lt(behavior._between([100, 300], 0.0, 0.0), behavior._between([100, 300], 1.0, 0.0))
	var quests := []
	for turn in 2:
		var setup := _site("seers_hut")
		var site: MapSite = setup[1]
		setup[0].manager.hero = _hero("sandro")
		setup[0].manager.hero.map = map
		site.position = map.middle_of(_open_cell())
		quests.append(setup[0].make_quest(site))
	assert_false(quests[0].is_empty())
	assert_eq(quests[0], quests[1])


func test_a_seers_trail_lays_part_of_the_gold_along_the_way_and_stops_short() -> void:
	var setup := _site("seers_hut")
	var behavior: MapObjectBehavior = setup[0]
	var site: MapSite = setup[1]
	behavior.manager.hero = _hero("sandro")
	behavior.manager.hero.map = map
	site.position = map.middle_of(_open_cell())
	behavior.manager.sites.assign([site])
	var whole: int = behavior.make_quest(site)["gold"]
	for pile: Dictionary in behavior.make_quest(site)["trail"]:
		whole += int(pile["amount"])
	var laid := []
	behavior.manager.lay_pile = func(resource: String, amount: int, at: Vector2) -> void:
		laid.append([resource, amount, at])
	behavior.visit(site)
	var quest: Dictionary = site.state["quest"]
	var rules: Dictionary = site.entry["effect"]["trail"]
	var spot := map.middle_of(quest["cell"])
	var length := site.position.distance_to(spot) / map.tile
	if length < float(rules["start"]) + float(rules["stop"]):
		assert_eq(laid.size(), 0, "no room for a trail")
		return
	assert_gt(laid.size(), 0, "piles lie along the way")
	var trail_gold := 0
	for pile: Array in laid:
		assert_eq(pile[0], "gold")
		trail_gold += int(pile[1])
		var at: Vector2 = pile[2]
		assert_gte(at.distance_to(spot) / map.tile, float(rules["stop"]) - float(rules["sway"]) - 0.01, "stops short of the X")
		assert_lt(at.distance_to(spot), site.position.distance_to(spot), "each nearer the X than the Hut is")
	assert_eq(trail_gold + int(quest["gold"]), whole, "the trail's gold comes out of the treasure")
	assert_lte(trail_gold, int(whole * float(rules["share"])) + 1, "no more than its share")
	behavior.visit(site)
	assert_eq(laid.size(), (quest["trail"] as Array).size(), "a second touch lays nothing more")


func test_the_minimap_outlines_a_seers_land_only_with_the_option_on() -> void:
	var manager: MapObjectManager = add_child_autofree(MapObjectManager.new())
	var world: Node2D = add_child_autofree(Node2D.new())
	var hero := _hero("sandro")
	hero.map = map
	manager.setup(hero, world, null, null, null)
	manager.set_process(false)
	var hut := manager.place(MapObjectManager.find("seers_hut"), map.middle_of(_open_cell()))
	manager.behavior_of(hut).visit(hut)
	assert_true(hut.state.has("quest"))
	assert_false(Settings.minimap_seer_area, "off by default")
	assert_eq(manager.seer_areas(Vector2(400, 304)).size(), 0)
	Settings.minimap_seer_area = true
	var areas := manager.seer_areas(Vector2(400, 304))
	Settings.minimap_seer_area = false
	assert_eq(areas.size(), 1)
	if areas.size() == 1:
		assert_eq(areas[0].get_center(), map.middle_of(hut.state["quest"]["cell"]))


func test_a_seers_dig_needs_no_hunt_and_never_uses_the_days_dig() -> void:
	var hunt: GrailHunt = add_child_autofree(GrailHunt.new())
	var hero := _hero("sandro")
	hero.map = map
	hunt.setup(hero, map, false)
	var target := _open_cell()
	var state := {"buried": true}
	hunt.has_quest = func() -> bool: return state["buried"]
	hunt.dig_up = func(cell: Vector2i) -> bool:
		if state["buried"] and cell == target:
			state["buried"] = false
			return true
		return false
	hero.position = map.middle_of(target + Vector2i(3, 0))
	assert_eq(hunt.dig(), "nothing", "a miss while a treasure is buried")
	assert_eq(hunt.dug_on_day, 0, "uses no Day's dig")
	hero.position = map.middle_of(target)
	assert_eq(hunt.dig(), "treasure")
	assert_eq(hunt.dug_on_day, 0)
	hero.position = map.middle_of(target + Vector2i(0, 3))
	assert_eq(hunt.dig(), GrailHunt.NO_HUNT, "with nothing buried and no hunt there is no dig")


func test_one_each_of_the_seven_places_of_2026_12_03_is_laid() -> void:
	var spots := MapObjectManager.layout(map, 3, MapObjectManager.entries(), rules)
	var ids := spots.map(func(spot: Dictionary) -> String: return spot["entry"]["id"])
	for id: String in ["witch_hut", "university", "idol_of_fortune", "mystical_garden", "campfire", "skeleton",
			"warriors_tomb"]:
		assert_eq(ids.count(id), 1, id)


func test_the_market_of_wishes_becomes_the_shop_wished_for() -> void:
	var hero := _hero("sandro")
	var setup := _site("market_of_wishes")
	var manager: MapObjectManager = setup[0].manager
	manager.hero = hero
	manager._rules = rules
	var site: MapSite = setup[1]
	var window: Dictionary = setup[0].visit(site)
	assert_eq(window["choices"].map(func(choice: Dictionary) -> String: return choice["id"]).slice(0, 3),
			["weaponsmith", "shrine", "university"], "the Weaponsmith, the Shrines of Magic or a University")
	var wished: Array[String] = []
	manager.wished.connect(wished.append)
	setup[0].answered(site, "")
	assert_eq(site.entry["id"], "market_of_wishes", "declining leaves it as it is")
	setup[0].answered(site, "university")
	assert_eq(site.entry["id"], "university", "it becomes the shop wished for")
	assert_eq(wished, ["university"] as Array[String], "and says so, for the run log")
	assert_eq(site.entry["size"], MapObjectManager.find("market_of_wishes")["size"], "on its own ground")
	var other := _site("market_of_wishes")
	other[0].manager.hero = hero
	other[0].manager._rules = rules
	other[0].answered(other[1], "weaponsmith")
	assert_eq(other[1].entry["effect"]["type"], "open_shop")
	assert_eq(other[1].entry["name"], "Weaponsmith")


func test_a_campfire_gives_a_resource_and_ten_gold_for_each() -> void:
	var hero := _hero("sandro")
	for number in 30:
		var resources: ResourceManager = autofree(ResourceManager.new())
		resources._hero = hero
		var setup := _site("campfire")
		setup[1].number = number
		setup[0].manager.resources = resources
		var picked := {}
		resources.picked_up.connect(func(resource: String, amount: int) -> void: picked[resource] = amount)
		assert_eq(setup[0].visit(setup[1]), {}, "no window")
		assert_true(setup[1].used)
		assert_eq(picked.size(), 2)
		var other: String = picked.keys().filter(func(resource: String) -> bool: return resource != "gold")[0]
		assert_between(int(picked[other]), 4, 6)
		assert_eq(int(picked["gold"]), resources.worth("gold", int(picked[other]) * 10),
				"HoMM3's 100 Gold each, a tenth as all gold found")


func test_the_mystical_garden_gives_gems_or_gold_and_fills_again() -> void:
	var seen := {}
	var setup := _site("mystical_garden")
	var resources: ResourceManager = autofree(ResourceManager.new())
	resources._hero = _hero("sandro")
	setup[0].manager.resources = resources
	resources.picked_up.connect(func(resource: String, amount: int) -> void: seen[resource] = amount)
	for week in 12:
		setup[0].visit(setup[1])
		assert_true(setup[1].used)
		setup[1].refill()
		assert_false(setup[1].used, "ready again as a Week starts")
	assert_eq(seen, {"gems": 5, "gold": resources.worth("gold", 50)}, "one or the other, rolled afresh each Week")
	assert_eq(MapObjectManager.find("mystical_garden")["effect"]["refresh"], "week")


func test_a_skeleton_seldom_holds_an_artifact() -> void:
	var found := {"artifact": 0, "empty": 0}
	for number in 200:
		var setup := _site("skeleton")
		setup[1].number = number
		setup[0].manager.give_artifact = func(_class: String, _at: Vector2, _place: String) -> bool:
			found["artifact"] += 1
			return true
		setup[0].manager.announce = func(_text: String) -> void: found["empty"] += 1
		setup[0].visit(setup[1])
	assert_between(found["artifact"], 20, 65, "about a fifth")
	assert_eq(found["artifact"] + found["empty"], 200)


func test_the_warriors_tomb_gives_an_artifact_and_costs_morale_for_three_days() -> void:
	var hero := _hero("sandro")
	var morale := hero.stats.get_stat("morale")
	var setup := _site("warriors_tomb")
	var manager: MapObjectManager = setup[0].manager
	manager.hero = hero
	var classes: Array[String] = []
	var announced: Array[String] = []
	manager.give_artifact = func(artifact_class: String, _at: Vector2, _place: String) -> bool:
		classes.append(artifact_class)
		return true
	manager.announce = func(text: String) -> void: announced.append(text)
	assert_eq(setup[0].visit(setup[1]), {}, "no window")
	assert_true(setup[1].used)
	assert_eq(classes.size(), 1, "always an artifact")
	assert_eq(hero.stats.get_stat("morale"), morale - 3.0)
	assert_string_contains(announced[0], "3 Days")
	assert_almost_eq(manager.boost_left("map_object/warriors_tomb"), 3.0 * Calendar.day_seconds(), 0.1)
	manager.boost("map_object/warriors_tomb", "morale", -3.0, 0.0, "", "", 0.0, "flat")
	manager._end_boosts()
	assert_eq(hero.stats.get_stat("morale"), morale, "and it passes")


func test_the_idol_of_fortune_gives_luck_or_morale_by_the_day_of_the_week() -> void:
	var day := Calendar.day
	for case: Array in [[1, 1, 0], [2, 0, 1], [5, 1, 0], [6, 0, 1], [7, 1, 1]]:
		Calendar.day = case[0]
		var hero := _hero("sandro")
		var luck := hero.stats.get_stat("luck")
		var morale := hero.stats.get_stat("morale")
		var setup := _site("idol_of_fortune")
		setup[0].manager.hero = hero
		var announced: Array[String] = []
		setup[0].manager.announce = func(text: String) -> void: announced.append(text)
		assert_eq(setup[0].visit(setup[1]), {}, "no window")
		assert_eq(hero.stats.get_stat("luck"), luck + case[1], "Day %d" % case[0])
		assert_eq(hero.stats.get_stat("morale"), morale + case[2], "Day %d" % case[0])
		assert_string_contains(announced[0], "Luck and Morale" if case[0] == 7 else ("Luck" if case[1] else "Morale"))
	Calendar.day = day
	assert_eq(MapObjectManager.find("idol_of_fortune")["effect"]["refresh"], "week", "it resets each Week")


const MORALE_LUCK_PLACES := ["temple", "fountain_of_youth", "oasis", "faerie_ring", "swan_pond",
		"fountain_of_fortune", "rally_flag"]


func test_one_each_of_the_morale_and_luck_places_is_laid() -> void:
	var spots := MapObjectManager.layout(map, 3, MapObjectManager.entries(), rules)
	var ids := spots.map(func(spot: Dictionary) -> String: return spot["entry"]["id"])
	for id: String in MORALE_LUCK_PLACES:
		assert_eq(ids.count(id), 1, id)


# Visits a place with a fresh Hero hurt to half HP; returns [hero, announced, site].
func _visit_hurt(id: String) -> Array:
	var hero := _hero("sandro")
	hero.hp = hero.max_hp() * 0.5
	var setup := _site(id)
	setup[0].manager.hero = hero
	var announced: Array[String] = []
	setup[0].manager.announce = func(text: String) -> void: announced.append(text)
	assert_eq(setup[0].visit(setup[1]), {}, "%s: no window" % id)
	return [hero, announced, setup[1], setup[0].manager]


func test_the_temple_gives_two_morale_on_the_seventh_day() -> void:
	var day := Calendar.day
	for case: Array in [[1, 1], [6, 1], [7, 2]]:
		Calendar.day = case[0]
		var morale := _hero("sandro").stats.get_stat("morale")
		var visit := _visit_hurt("temple")
		assert_eq(visit[0].stats.get_stat("morale"), morale + case[1], "Day %d" % case[0])
		assert_string_contains(visit[1][0], "+%d Morale" % case[1])
	Calendar.day = day


func test_a_better_blessing_stays_when_a_worse_one_is_given() -> void:
	var day := Calendar.day
	Calendar.day = 7
	var visit := _visit_hurt("temple")
	var hero: Hero = visit[0]
	var morale := hero.stats.get_stat("morale")
	var setup := _site("temple")
	var manager: MapObjectManager = visit[3]
	setup[0].manager = manager
	Calendar.day = 8
	setup[0].visit(setup[1])
	assert_eq(hero.stats.get_stat("morale"), morale, "+2 stays, not +1")
	assert_string_contains(visit[1].back(), "stays")
	manager._boosts["map_object/temple"]["until"] = 0.0
	setup = _site("temple")
	setup[0].manager = manager
	setup[0].visit(setup[1])
	assert_eq(hero.stats.get_stat("morale"), morale - 1.0, "worn off, +1 is given")
	Calendar.day = day


func test_the_fountain_of_youth_oasis_and_rally_flag_heal_one_hp_a_second_for_ten_seconds() -> void:
	var regen := _hero("sandro").stats.get_stat("hp_regen")
	for id: String in ["fountain_of_youth", "oasis", "rally_flag"]:
		var visit := _visit_hurt(id)
		var hero: Hero = visit[0]
		assert_almost_eq(hero.stats.get_stat("hp_regen"), regen + 1.0, 0.001, id)
		assert_true(MapObjectManager.find(id)["effect"]["regen"]["seconds"] == 10, "%s: for 10 seconds" % id)
	var flag := _visit_hurt("rally_flag")
	var fresh := _hero("sandro")
	assert_eq(flag[0].stats.get_stat("morale"), fresh.stats.get_stat("morale") + 1, "the Rally Flag gives Morale")
	assert_eq(flag[0].stats.get_stat("luck"), fresh.stats.get_stat("luck") + 1, "and Luck")


func test_the_fountain_of_fortune_gives_one_of_its_luck_choices() -> void:
	var luck := _hero("sandro").stats.get_stat("luck")
	var seen := {}
	for run_seed in 12:
		Rng.seed_run(run_seed)
		var visit := _visit_hurt("fountain_of_fortune")
		var gained := int(visit[0].stats.get_stat("luck") - luck)
		assert_true(gained in [-1, 1, 2, 3], "Luck %d" % gained)
		assert_string_contains(visit[1][0], "%+d Luck" % gained)
		seen[gained] = true
	assert_gt(seen.size(), 1, "the seed picks different ones")


func test_the_swan_pond_gives_two_luck_and_slows_the_hero_a_while() -> void:
	var fresh := _hero("sandro")
	var visit := _visit_hurt("swan_pond")
	assert_eq(visit[0].stats.get_stat("luck"), fresh.stats.get_stat("luck") + 2, "+2 Luck")
	assert_lt(visit[0].stats.get_stat("move_speed"), fresh.stats.get_stat("move_speed"), "slower for a while")


func test_the_morale_and_luck_places_are_ready_again_one_to_four_weeks_later() -> void:
	var week := Calendar.week
	Calendar.week = 2
	for id: String in MORALE_LUCK_PLACES:
		var site: MapSite = _visit_hurt(id)[2]
		assert_true(site.used, id)
		var ready := int(site.state["ready_week"])
		assert_between(ready, 3, 6, id)
	Calendar.week = week


func test_the_witch_hut_offers_one_new_secondary_skill_with_decline() -> void:
	Rng.seed_run(5)
	var hero := _hero("sandro")
	var known := hero.skills.ids().duplicate()
	var setup := _site("witch_hut")
	setup[0].manager.hero = hero
	var window: Dictionary = setup[0].visit(setup[1])
	assert_eq(window["choices"].size(), 1)
	assert_eq(window["decline"], "Decline")
	var offered: String = window["choices"][0]["id"]
	assert_string_contains(window["text"], SkillManager.find(offered)["name"])
	setup[0].answered(setup[1], "")
	assert_eq(hero.skills.ids().size(), known.size(), "declining learns nothing")
	assert_false(setup[1].used, "and leaves the hut for later")
	window = setup[0].visit(setup[1])
	assert_eq(window["choices"][0]["id"], offered, "it offers the same skill again")
	setup[0].answered(setup[1], offered)
	assert_true(setup[1].used)
	assert_eq(hero.skills.ids().size(), known.size() + 1)
	assert_eq(hero.skills.level(offered), 1, "at Basic")


func test_a_full_hero_hears_the_witch_hut_in_a_line_without_a_window() -> void:
	Rng.seed_run(5)
	var hero := _hero("sandro")
	for skill: Dictionary in SkillManager.all():
		if hero.skills.ids().size() >= LevelUpPool.skill_cap(hero):
			break
		hero.skills.acquire(skill["id"])
	var setup := _site("witch_hut")
	setup[0].manager.hero = hero
	var said: Array[String] = []
	setup[0].manager.announce = func(text: String) -> void: said.append(text)
	assert_eq(setup[0].visit(setup[1]), {}, "no window, so no pause")
	assert_eq(said, [MapObjectManager.find("witch_hut")["effect"]["full_text"]] as Array[String])
	assert_false(setup[1].used, "the hut stays for later")


func test_the_university_sells_its_four_skills_at_a_click() -> void:
	Rng.seed_run(5)
	var hero := _hero("sandro")
	var setup := _site("university")
	setup[0].manager.hero = hero
	var cost: int = MapObjectManager.find("university")["effect"]["cost"]["gold"]
	SaveData.add_resource("gold", -SaveData.resource_cap())
	var poor: Dictionary = setup[0].visit(setup[1])
	assert_eq(poor["show"], "university", "in HoMM3's University window")
	assert_eq(poor["choices"].size(), 4, "one who can't pay still sees the skills")
	var first: String = poor["choices"][0]["id"]
	assert_eq(poor["status"].call(first), "poor", "on red bars")
	assert_false(poor["buy"].call(first), "and can't take one")
	assert_eq(hero.skills.level(first), 0)
	SaveData.add_resource("gold", cost * 2)
	var window: Dictionary = setup[0].visit(setup[1])
	assert_eq(window["status"].call(first), "available")
	assert_true(window["buy"].call(first), "a click buys it")
	assert_eq(hero.skills.level(first), 1)
	assert_eq(int(SaveData.resources()["gold"]), cost, "paid from what is owned")
	assert_eq(window["status"].call(first), "learned", "then it reads Learned")
	assert_false(window["buy"].call(first), "and isn't sold twice")
	var second: String = window["choices"][1]["id"]
	assert_true(window["buy"].call(second), "another in the same visit")
	assert_eq(window["status"].call(window["choices"][2]["id"]), "poor", "the Gold is spent")
	assert_false(setup[1].used, "the others are still for sale")
	var again: Dictionary = setup[0].visit(setup[1])
	assert_eq(again["choices"].size(), 4, "a known skill still shows, as Learned")
	SaveData.add_resource("gold", -SaveData.resource_cap())


func test_the_scholar_research_brings_a_scholar_on_day_one() -> void:
	var hero := _hero("sandro")
	SaveData.reset_town(hero.town)
	var world: Node2D = add_child_autofree(Node2D.new())
	var without: MapObjectManager = add_child_autofree(MapObjectManager.new())
	without.setup(hero, world, null, null, null)
	assert_eq(without._due.size(), 0)
	SaveData.add_research(hero.town, "scholar_start", {})
	var with: MapObjectManager = add_child_autofree(MapObjectManager.new())
	with.setup(hero, world, null, null, null)
	assert_eq(with._due.map(func(entry: Dictionary) -> String: return entry["id"]), ["scholar"])
	SaveData.reset_town(hero.town)


func test_the_places_scholar_passes_by_town_portal_and_an_artifacts_spell() -> void:
	var hero := _hero("sandro")
	for id: String in hero.spellbook.ids():
		hero.spellbook.remove(id)
	for id: String in ["town_portal", "titans_lightning_bolt"]:
		assert_true(hero.spellbook.acquire(id), id)
	var behavior: GDScript = MapObjectManager.BEHAVIORS["raise_spell"]
	assert_eq(behavior.raisable(hero), [] as Array[String])


func test_the_idols_days_do_not_take_each_other_off() -> void:
	var day := Calendar.day
	var hero := _hero("sandro")
	var luck := hero.stats.get_stat("luck")
	var morale := hero.stats.get_stat("morale")
	var first := _site("idol_of_fortune")
	first[0].manager.hero = hero
	Calendar.day = 7
	first[0].visit(first[1])
	var second := _site("idol_of_fortune")
	Calendar.day = 9
	second[0].manager = first[0].manager
	second[0].visit(second[1])
	assert_eq(hero.stats.get_stat("morale"), morale + 1, "Day 9 is Morale's: set again, not twice")
	assert_eq(hero.stats.get_stat("luck"), luck + 1, "Day 7's Luck stays on")
	Calendar.day = day


func test_the_witch_hut_says_so_when_its_skill_can_no_longer_be_learned() -> void:
	Rng.seed_run(5)
	var hero := _hero("sandro")
	var setup := _site("witch_hut")
	setup[0].manager.hero = hero
	var said: Array[String] = []
	setup[0].manager.announce = func(text: String) -> void: said.append(text)
	var offered: String = setup[0].visit(setup[1])["choices"][0]["id"]
	assert_true(hero.skills.acquire(offered), "learned at a level-up answered first")
	setup[0].answered(setup[1], offered)
	assert_eq(said, [MapObjectManager.find("witch_hut")["effect"]["nothing_text"]] as Array[String])
	assert_false(setup[1].used)


# A Grail hunt with a Seer's treasure still buried; [the hunt, what it says].
func _hunt_with_quest(hero: Hero) -> Array:
	var hunt: GrailHunt = add_child_autofree(GrailHunt.new())
	hunt.setup(hero, map, true)
	hunt.has_quest = func() -> bool: return true
	var said: Array[String] = []
	hunt.announce = func(text: String) -> void: said.append(text)
	return [hunt, said]


func test_a_dig_on_the_grails_tile_with_the_days_dig_used_does_not_lose_the_grail() -> void:
	var day := Calendar.day
	Calendar.day = 3
	var hero := _hero("sandro")
	var setup := _hunt_with_quest(hero)
	var hunt: GrailHunt = setup[0]
	var elsewhere := map.grail_spot
	for step in range(1, 9):
		if map.cover_of(map.grail_spot + Vector2i(step, 0)).is_empty():
			elsewhere = map.grail_spot + Vector2i(step, 0)
			break
	assert_ne(elsewhere, map.grail_spot)
	hunt.dug_on_day = 3
	hero.position = map.middle_of(elsewhere)
	assert_eq(hunt.dig(), "nothing")
	hero.position = map.middle_of(map.grail_spot)
	assert_eq(hunt.dig(), "nothing", "not searched for the Grail")
	assert_eq(setup[1][0], setup[1][1], "the Grail's tile says no more than another")
	assert_eq(setup[1][0], GrailHunt.MISS_USED_UP)
	assert_eq(hunt.dig(), GrailHunt.ON_HOLE, "not twice the same Day")
	Calendar.day = 4
	assert_eq(hunt.dig(), "grail", "the next Day it is found")
	assert_eq(hunt.holes.size(), 2, "one hole a tile")
	hero.position = map.middle_of(elsewhere)
	assert_eq(hunt.dig(), GrailHunt.ON_HOLE, "with the Grail found nothing is left to search")
	Calendar.day = day


func test_a_hole_searched_for_the_grail_stays_dug() -> void:
	var day := Calendar.day
	Calendar.day = 3
	var hero := _hero("sandro")
	var hunt: GrailHunt = _hunt_with_quest(hero)[0]
	hero.position = map.middle_of(map.grail_spot)
	map.grail_spot += Vector2i(1, 0)
	assert_eq(hunt.dig(), "nothing")
	Calendar.day = 4
	assert_eq(hunt.dig(), GrailHunt.ON_HOLE)
	map.grail_spot -= Vector2i(1, 0)
	Calendar.day = day
