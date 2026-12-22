extends GutTest
## The Grail can be found on a map with any Town's castle: it lies clear of the
## walls, every Obelisk stands, and what is dug up lands within reach.


func test_the_grail_can_be_dug_up_on_a_map_with_any_towns_castle() -> void:
	const TERRAINS: Array[String] = ["grass", "dirt", "sand", "rough", "swamp", "snow", "lava", "subterranean"]
	var day := Calendar.day
	Calendar.day = 3
	var hero: Hero = add_child_autofree(preload("res://scenes/hero.tscn").instantiate())
	hero.setup(HeroData.find("sandro"))
	hero.set_process(false)
	hero.spellbook.set_process(false)
	var rules: Dictionary = JsonFile.load_field(MapObjectManager.PATH, "rules")
	var towns := SiegeRules.towns()
	for i in towns.size():
		var town: String = towns[i]
		SiegeRules.town_choice = town
		var map := WorldMap.new()
		map.generate(100 + i, TERRAINS[i % TERRAINS.size()])
		var units: Node2D = add_child_autofree(Node2D.new())
		var castle: SiegeCastle = autofree(SiegeCastle.new())
		castle.setup(map, units)
		hero.map = map
		var spot := map.grail_spot
		assert_ne(spot, WorldMap.NO_SPOT, town + ": it is buried")
		var at := map.middle_of(spot)
		var ground := map.siege_ground
		assert_true(ground == null or not (ground.is_blocked(at) or ground.is_inside(at) or ground.is_moat(at)),
				town + ": clear of the castle")
		var laid := MapObjectManager.layout(map, 100 + i, MapObjectManager.entries(), rules)
		assert_eq(laid.filter(func(place: Dictionary) -> bool: return place["entry"]["id"] == "obelisk").size(), 8,
				town + ": every Obelisk stands")
		var hunt: GrailHunt = add_child_autofree(GrailHunt.new())
		hunt.setup(hero, map, true)
		hero.position = at
		assert_eq(hunt.dig(), "grail", town + ": dug up")
		var drops: ArtifactDrops = add_child_autofree(ArtifactDrops.new())
		drops.setup(hero, units, map.tile)
		drops.spawn_grail(at, 100 + i)
		var lies := drops.spots()[0]
		assert_true(ground == null or not (ground.is_blocked(lies) or ground.is_inside(lies)), town + ": within reach")
		assert_eq(map.cover_of(map.cell_at(lies)), "", town + ": on open ground")
	SiegeRules.town_choice = ""
	Calendar.day = day
