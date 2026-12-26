extends GutTest
## The places only the Market of Wishes brings: the Cartographer, Pandora's Box,
## Black Market, Tree of Knowledge, Trading Post and Freelancer's Guild.

const HERO := preload("res://scenes/hero.tscn")
const RUN := preload("res://scripts/run.gd")
const ARTIFACT_MARKET := preload("res://ui/artifact_market_window.gd")
const RECRUIT_WINDOW := preload("res://ui/recruit_window.gd")
const WISHED := ["cartographer", "pandoras_box", "black_market", "forest_of_knowledge", "trading_post",
		"freelancers_guild", "weaponsmith"]

var rules: Dictionary
var gold_before := 0
var gems_before := 0


func before_all() -> void:
	rules = JsonFile.load_field(MapObjectManager.PATH, "rules")


func before_each() -> void:
	gold_before = int(SaveData.resources().get("gold", 0))
	gems_before = int(SaveData.resources().get("gems", 0))


func after_each() -> void:
	_set_owned("gold", gold_before)
	_set_owned("gems", gems_before)


func test_the_market_offers_them_and_they_are_never_laid_on_their_own() -> void:
	var wishes: Array = MapObjectManager.find("market_of_wishes")["effect"]["wishes"]
	var ids := wishes.map(func(wish: Dictionary) -> String: return String(wish["id"]) if wish.has("id") else wish["becomes"])
	for id: String in WISHED:
		assert_true(id in ids, id)
		assert_eq(int(MapObjectManager.find(id)["count"]), 0, id + " is only wished for")
	var map := WorldMap.new()
	map.generate(5, "dirt")
	var laid := MapObjectManager.layout(map, 3, MapObjectManager.entries(), rules).map(
			func(spot: Dictionary) -> String: return spot["entry"]["id"])
	for id: String in WISHED:
		assert_false(id in laid, id)


func test_no_wish_card_names_a_cost() -> void:
	var price := RegEx.create_from_string("[0-9]+ (Gold|Gems)")
	for wish: Dictionary in MapObjectManager.find("market_of_wishes")["effect"]["wishes"]:
		assert_null(price.search(String(wish.get("description", ""))), wish["name"])


func test_a_cartographer_shows_the_whole_map_for_free() -> void:
	var setup := _site("cartographer")
	var shown := [0]
	setup[0].manager.reveal_map = func() -> void: shown[0] += 1
	_set_owned("gold", 0)
	var offer: Dictionary = setup[0].visit(setup[1])
	assert_eq(offer["choices"].size(), 1, "free: offered with no Gold")
	setup[0].answered(setup[1], "")
	assert_eq(shown[0], 0, "declined")
	assert_false(setup[1].used)
	setup[0].answered(setup[1], offer["choices"][0]["id"])
	assert_eq(shown[0], 1)
	assert_eq(int(SaveData.resources()["gold"]), 0, "nothing paid")
	assert_true(setup[1].used)


func test_pandoras_box_opens_once_and_each_day_after_counts_more() -> void:
	var setup := _site("pandoras_box")
	var opened: Array[float] = []
	setup[0].manager.open_pandora = func(mult: float) -> void: opened.append(mult)
	var window: Dictionary = setup[0].visit(setup[1])
	assert_eq(window["choices"].size(), 1)
	assert_string_contains(window["text"], "3 times")
	setup[0].answered(setup[1], "")
	assert_true(opened.is_empty(), "declined: it stays shut")
	setup[0].answered(setup[1], "open")
	assert_eq(opened, [3.0])
	assert_true(setup[1].used)
	var run: Node = autofree(RUN.new())
	assert_eq(run.pandora_days(10), 10.0, "shut: the Days as they are")
	run.pandora_day = 5
	run.pandora_mult = 3.0
	assert_eq(run.pandora_days(10), 4.0 + 6.0 * 3.0, "Days 5 to 10 count three times")


func test_the_horde_holds_as_many_enemies_as_its_rules_allow() -> void:
	var spawner: Spawner = autofree(Spawner.new())
	spawner._rules = JsonFile.load_field("res://data/balance.json", "spawner")
	var usual := spawner.max_alive()
	spawner.pandora = true
	assert_eq(spawner.max_alive(), int(spawner._rules["pandora"]["max_alive"]))
	assert_gt(spawner.max_alive(), usual)
	assert_lt(spawner.interval(), float(spawner._rules["interval"]))


func test_the_horde_grows_with_each_day_and_never_stops() -> void:
	var day := Calendar.day
	Calendar.day = 20
	var spawner: Spawner = autofree(Spawner.new())
	spawner._rules = JsonFile.load_field("res://data/balance.json", "spawner")
	spawner.week_creature = ContentFilter.creatures("castle")[2]
	assert_eq(spawner.horde_growth("size"), 1.0, "shut: as they are")
	spawner.pandora = true
	var chance := spawner.horde_stack_chance("red")
	var first: Dictionary = spawner._stack_stats(ContentFilter.creatures("castle")[0], "blue", 5)
	assert_eq(int(first["stack"]), 5, "nothing more on the Day it opens")
	Calendar.day = 30
	assert_gt(spawner.horde_stack_chance("red"), chance, "more of it stacks")
	var later: Dictionary = spawner._stack_stats(ContentFilter.creatures("castle")[0], "blue", 5)
	assert_gt(float(later["hit_points"]), float(first["hit_points"]))
	assert_gt(float(later["damage"]), float(first["damage"]))
	assert_eq(spawner.horde_size(), int(spawner._rules["pandora"]["per_wave"]), "never more bodies")
	Calendar.day = 200
	assert_eq(spawner.horde_stack_chance("red"), 1.0, "all of it in the end")
	assert_gt(spawner.horde_growth("size"), 1000.0, "without an end")
	Calendar.day = day


func test_the_forest_of_knowledge_teaches_ten_levels_for_free_once() -> void:
	var forest := _site("forest_of_knowledge")
	assert_eq(forest[0].price(forest[1]), {}, "free")
	var experience: ExperienceManager = autofree(ExperienceManager.new())
	experience._rules = JsonFile.load_dict(ExperienceManager.PATH)
	forest[0].manager.experience = experience
	var offer: Dictionary = forest[0].visit(forest[1])
	forest[0].answered(forest[1], offer["choices"][0]["id"])
	assert_eq(experience.level, 11, "ten levels")
	assert_true(forest[1].used, "once a run")


func test_the_weaponsmith_sells_a_second_of_each_war_machine() -> void:
	var hero := _hero("sandro")
	var setup := _site("weaponsmith")
	assert_eq(setup[0].visit(setup[1]), {"show": "blacksmith", "title": "Weaponsmith", "copies": 2})
	assert_false(_site("war_machine_factory")[0].visit(_site("war_machine_factory")[1]).has("copies"))
	_set_owned("gold", 100000)
	WarMachines.equip(hero, [])
	var copies := hero.war_machines.count("first_aid_tent")
	var regen := hero.stats.get_stat("hp_regen")
	assert_eq(WarMachines.status("ammo_cart", hero, 2), "available", "sold without the first")
	assert_true(WarMachines.buy("ammo_cart", hero, 2), "into the second slot")
	assert_eq(WarMachines.status("ammo_cart", hero, 2), "bought", "one in the second slot")
	assert_eq(WarMachines.status("ammo_cart", hero), "available", "a Blacksmith still sells the first")
	assert_true(WarMachines.buy("ammo_cart", hero))
	assert_false(WarMachines.buy("ammo_cart", hero), "one at a Blacksmith")
	assert_eq(hero.war_machines.count("ammo_cart"), 2)
	if copies == 0:
		assert_true(WarMachines.buy("first_aid_tent", hero), "the first at a Blacksmith")
	assert_true(WarMachines.buy("first_aid_tent", hero, 2), "the second")
	assert_false(WarMachines.buy("first_aid_tent", hero, 2), "two at most")
	assert_eq(hero.war_machines.count("first_aid_tent"), 2)
	assert_almost_eq(hero.stats.get_stat("hp_regen"), regen + 0.5 * (2 - copies), 0.001, "the second heals too")
	assert_true(WarMachines.undo("ammo_cart", hero) and WarMachines.undo("ammo_cart", hero))
	assert_eq(hero.second_war_machines, ["first_aid_tent"] as Array[String], "undone, the Cart's second slot is free")


func test_a_black_market_sells_seven_artifacts_at_twice_their_cost_in_any_resource() -> void:
	var setup := _site("black_market")
	var manager: MapObjectManager = setup[0].manager
	manager.hero = _hero("sandro")
	var taken: Array[String] = []
	manager.take_artifact = func(id: String) -> void: taken.append(id)
	var request: Dictionary = setup[0].visit(setup[1])
	assert_eq(request["show"], "black_market")
	var ids: Array = request["stock"]
	var classes := ids.map(func(id: String) -> String: return ArtifactManager.find(id)["class"])
	assert_eq(classes, ["treasure", "treasure", "treasure", "minor", "minor", "minor", "major", "relic", "relic"])
	var first: String = ids[0]
	var gold: int = request["price"].call(first, "gold")
	assert_eq(gold, roundi(float(ArtifactManager.find(first)["cost"]) * 2.0), "2 times its cost")
	assert_eq(request["price"].call(first, "wood"), roundi(gold / 125.0), "Wood at half its 250")
	_set_owned("gold", gold - 1)
	assert_false(request["buy"].call(first, "gold"), "too little Gold")
	_set_owned("gold", gold)
	assert_true(request["buy"].call(first, "gold"))
	assert_eq(taken, [first], "at once, with nothing to pick up")
	assert_eq(int(SaveData.resources()["gold"]), 0)
	assert_eq(setup[0].visit(setup[1])["stock"], [""] + ids.slice(1), "sold once, and its square stays empty")
	var window: Control = autofree(ARTIFACT_MARKET.new(setup[0].visit(setup[1])))
	assert_eq(window.artifact_slots.size(), 9)
	assert_eq(window._prices[0].text, window.days_text(Calendar.days_to_next_month()), "with the Days until new stock")
	assert_eq(window.artifact_slots[0].hint, "", "and nothing to buy")
	assert_eq(window.shines.keys(), [7, 8], "the two Relics shine")
	var relic := String(window._stock[8])
	_set_owned("gold", window.price(8, "gold"))
	window.pick_wanted(8)
	assert_true(window.buy())
	assert_eq(window.shines.keys(), [7], "%s is sold, and its glints gone" % relic)


func test_a_black_market_fills_every_square_again_next_month() -> void:
	var was := [Calendar.day, Calendar.month]
	var setup := _site("black_market")
	setup[0].manager.hero = _hero("sandro")
	Calendar.day = 28
	assert_eq(Calendar.days_to_next_month(), 1)
	assert_eq(ARTIFACT_MARKET.days_text(1), "1 Day")
	var stock: Array = setup[0].visit(setup[1])["stock"]
	setup[1].state["stock"] = stock.map(func(_id: String) -> String: return "")
	assert_false(setup[0].visit(setup[1]).has("show"), "all sold: only the words")
	Calendar.day = 29
	Calendar.month = 2
	assert_eq(Calendar.days_to_next_month(), 28)
	assert_false("" in setup[0].visit(setup[1])["stock"], "new stock in every square")
	Calendar.day = was[0]
	Calendar.month = was[1]


func test_the_trading_post_trades_as_five_marketplaces() -> void:
	var entry := MapObjectManager.find("trading_post")
	var rate := float(entry["effect"]["effectiveness"])
	assert_eq(MarketRules.offer("gold", "wood"), Vector2i(2500, 1), "a Marketplace")
	assert_eq(MarketRules.offer("gold", "wood", rate), Vector2i(833, 1), "the Trading Post")
	var setup := _site("trading_post")
	var request: Dictionary = setup[0].visit(setup[1])
	assert_eq(request, {"show": "market", "title": "Trading Post", "rate": rate})


func test_a_freelancers_guild_hires_out_other_towns_creatures_stronger_later_and_never_restocks() -> void:
	var hero := _hero("sandro")
	var world: Node2D = add_child_autofree(Node2D.new())
	var allies: AllyManager = add_child_autofree(AllyManager.new())
	allies.setup(hero, world)
	var setup := _site("freelancers_guild")
	var manager: MapObjectManager = setup[0].manager
	manager.hero = hero
	manager.allies = allies
	var request: Dictionary = setup[0].visit(setup[1])
	assert_eq(request["show"], "recruit")
	var offers: Array = request["offers"]
	assert_eq(offers.size(), 3)
	for offer: Dictionary in offers:
		assert_ne(offer["town"], "necropolis", "never the Hero's own Town")
		assert_between(int(offer["level"]), 1, 2, "Week 1: tiers 1 and 2")
		assert_eq(int(offer["price"]), MarketRules.creature_price(offer["id"]))
	var offer: Dictionary = offers[0]
	_set_owned("gold", int(offer["price"]) * 2)
	assert_false(request["buy"].call(offer["id"], 3), "too little Gold")
	assert_true(request["buy"].call(offer["id"], 2))
	assert_eq(int(SaveData.resources()["gold"]), 0)
	var hired := allies.hired()
	assert_eq(hired.size(), 1)
	assert_eq(hired[0].count(), 2)
	assert_true(hired[0] in allies.fighters(), "they fight beside the Hero")
	assert_false(hired[0] in allies.all(), "and take no tier")
	assert_eq(int(setup[0].visit(setup[1])["offers"][0]["available"]), int(offer["growth"]) - 2,
			"what is left stays for the Week")
	var this_week := Calendar.week
	Calendar.week += 1
	assert_eq(int(setup[0].offers_of(setup[1])[0]["available"]), int(offer["growth"]), "filled up next Week")
	assert_eq(setup[0].offers_of(setup[1])[0]["id"], offer["id"], "the same kinds")
	Calendar.week = this_week
	var window: Control = autofree(RECRUIT_WINDOW.new(setup[0].visit(setup[1])))
	assert_eq(window.cards.size(), 3)
	var late := _site("freelancers_guild")
	late[0].manager.hero = hero
	var weeks: Array = MapObjectManager.find("freelancers_guild")["effect"]["top_tier_by_week"]
	var week := Calendar.week
	Calendar.week = weeks.size() + 3
	var tiers: Array = late[0].offers_of(late[1]).map(func(o: Dictionary) -> int: return int(o["level"]))
	Calendar.week = week
	for tier: int in tiers:
		assert_between(tier, 5, 7, "late in the run, the top tiers")


func test_a_market_of_wishes_stands_elsewhere_a_week_after_a_wish() -> void:
	var setup := _site("market_of_wishes")
	var manager: MapObjectManager = setup[0].manager
	manager.hero = _hero("sandro")
	assert_eq(int(setup[1].entry["effect"]["return_days"]), 7)
	manager._returns.clear()
	setup[0].answered(setup[1], "university")
	var returns: Array = manager._returns
	assert_eq(returns.size(), 1)
	assert_eq(returns[0]["entry"]["id"], "market_of_wishes")
	assert_eq(int(returns[0]["day"]), Calendar.day + 7)


func test_each_wish_once_a_run_and_the_shrines_all_four() -> void:
	var setup := _site("market_of_wishes")
	var manager: MapObjectManager = setup[0].manager
	manager.hero = _hero("sandro")
	setup[0].answered(setup[1], "shrine")
	assert_eq(setup[1].entry["id"], "shrine_of_magic_incantation", "it becomes the first shrine")
	var again := _site("market_of_wishes")
	again[0].manager = manager
	var ids: Array = again[0].visit(again[1])["choices"].map(func(choice: Dictionary) -> String: return choice["id"])
	assert_false("shrine" in ids, "wished once, gone for the run")
	assert_eq(ids.size(), MapObjectManager.find("market_of_wishes")["effect"]["wishes"].size() - 1)
	for id: String in ids:
		manager.wishes_granted.append(id)
	var empty: Dictionary = again[0].visit(again[1])
	assert_true(empty["choices"].is_empty(), "nothing left to wish for")


func test_icons_centre_on_their_solid_part_not_their_shadow() -> void:
	var image := Image.create_empty(40, 20, false, Image.FORMAT_RGBA8)
	image.fill_rect(Rect2i(20, 5, 10, 10), Color.WHITE)
	image.fill_rect(Rect2i(0, 10, 20, 5), Color(0, 0, 0, 0.5))
	var cut: Texture2D = MapObjectWindow._trimmed(ImageTexture.create_from_image(image))
	var solid := MapObjectWindow._solid_rect(cut.get_image(), cut.get_image().get_used_rect())
	assert_almost_eq(solid.position.x + solid.size.x / 2.0, cut.get_width() / 2.0, 0.5, "the box in the middle")


# [behavior, site] for an entry, with a manager that is not in a run.
func _site(id: String) -> Array:
	var manager: MapObjectManager = autofree(MapObjectManager.new())
	manager._rules = rules
	var entry := MapObjectManager.find(id)
	var behavior: MapObjectBehavior = MapObjectManager.BEHAVIORS[entry["effect"]["type"]].new()
	behavior.manager = manager
	var site: MapSite = autofree(MapSite.new())
	site.setup(entry, entry["art"], rules, 0)
	return [behavior, site]


func test_the_shrines_wished_for_stand_near_the_hero() -> void:
	var around: Array = MapObjectManager.find("market_of_wishes")["effect"]["around_tiles"]
	var most := float(around[1]) * float(rules["near_reach"])
	for run_seed in range(1, 7):
		var map := WorldMap.new()
		map.generate(run_seed, ["grass", "dirt", "snow", "swamp"][run_seed % 4])
		var hero := _hero("sandro")
		hero.map = map
		var world: Node2D = add_child_autofree(Node2D.new())
		var manager: MapObjectManager = add_child_autofree(MapObjectManager.new())
		manager.setup(hero, world, null, null, null)
		manager.set_process(false)
		# Where the map's places stand, as a Market of Wishes may.
		var spots: Array = manager.sites.slice(0, 15).map(func(site: MapSite) -> Vector2: return site.position)
		for at: Vector2 in spots:
			for id: String in ["shrine_of_magic_gesture", "shrine_of_magic_thought", "shrine_of_magic_mastery"]:
				var site := manager.lay_near(MapObjectManager.find(id), at, around)
				assert_not_null(site, "seed %d" % run_seed)
				if site != null:
					assert_lte(site.position.distance_to(at), (most + 2.0) * map.tile,
							"seed %d: %s near %s, not across the map" % [run_seed, id, at])
		hero.map = null


# A still Hero of that id.
func _hero(id: String) -> Hero:
	var hero: Hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find(id))
	hero.set_process(false)
	hero.spellbook.set_process(false)
	return hero


# Exactly that much of a resource.
func _set_owned(resource: String, amount: int) -> void:
	SaveData.add_resource(resource, amount - int(SaveData.resources().get(resource, 0)))


func test_an_arrow_stands_toward_each_buried_treasure_until_the_hero_is_near() -> void:
	var arrow_rules := {"distance": 70, "apart": 30, "near": 90}
	var from := Vector2(500, 500)
	var ways: Array[String] = []
	for index in 8:
		var targets: Array[Vector2] = [from + Vector2.from_angle(index * TAU / 8.0 + 0.2) * 800.0]
		var arrow := TreasureArrows.layout(from, targets, arrow_rules)[0]
		assert_almost_eq(from.distance_to(arrow["at"]), 70.0, 0.1)
		ways.append(TreasureArrows.ARROWS[arrow["way"]])
	assert_eq(ways, TreasureArrows.ARROWS)
	var near: Array[Vector2] = [from + Vector2(80, 0)]
	assert_eq(TreasureArrows.layout(from, near, arrow_rules).size(), 0, "near it only the X shows")
	var same_way: Array[Vector2] = [from + Vector2(800, 0), from + Vector2(900, 10), from + Vector2(700, -10)]
	var arrows := TreasureArrows.layout(from, same_way, arrow_rules)
	for i in 3:
		for j in i:
			assert_gte((arrows[i]["at"] as Vector2).distance_to(arrows[j]["at"]), 30.0, "none covers another")


func test_the_grail_is_buried_until_dug_up() -> void:
	var map := WorldMap.new()
	map.generate(5, "dirt")
	var hunt: GrailHunt = add_child_autofree(GrailHunt.new())
	hunt.setup(_hero("sandro"), map, false)
	assert_eq(hunt.buried_spot(), WorldMap.NO_SPOT, "no hunt")
	hunt.setup(_hero("sandro"), map, true)
	assert_ne(map.grail_spot, WorldMap.NO_SPOT)
	assert_eq(hunt.buried_spot(), map.grail_spot)
	hunt.grail_out = true
	assert_eq(hunt.buried_spot(), WorldMap.NO_SPOT, "out of the hole")
	hunt.take_grail()
	assert_eq(hunt.buried_spot(), WorldMap.NO_SPOT, "carried")
	hunt.carried = false
	hunt.hoard_found = true
	assert_eq(hunt.buried_spot(), WorldMap.NO_SPOT, "the hoard dug up")


func test_the_weaponsmith_sells_no_catapult_that_adds_none() -> void:
	var hero := _hero("sandro")
	_set_owned("gold", 100000)
	WarMachines.equip(hero, [])
	assert_eq(WarMachines.status("catapult", hero, 2), "available", "without Ballistics")
	hero.skills.acquire("ballistics")
	assert_eq(WarMachines.status("catapult", hero, 2), "no_use", "Basic gives one already")
	assert_false(WarMachines.buy("catapult", hero, 2))
	assert_eq(WarMachines.status("catapult", hero), "available", "a Blacksmith's stays on sale")
	WarMachines.equip(hero, ["catapult"])
	assert_eq(WarMachines.status("catapult", hero, 2), "available", "with one along, a second makes two")
	hero.skills.level_up("ballistics")
	assert_eq(WarMachines.status("catapult", hero, 2), "no_use", "Advanced gives two")


func test_the_weaponsmiths_ballista_rides_beside_artillerys() -> void:
	var hero := _hero("sandro")
	_set_owned("gold", 100000)
	WarMachines.equip(hero, [])
	hero.skills.acquire("artillery")
	assert_eq(WarMachines.owned("ballista", hero), 1, "Artillery's own")
	assert_true(WarMachines.buy("ballista", hero, 2))
	assert_eq(WarMachines.owned("ballista", hero), 2)
	assert_eq(WarMachines.status("ballista", hero), "bought", "a Blacksmith has no more to sell")
