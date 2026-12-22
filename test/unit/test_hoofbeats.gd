extends GutTest
## The Hero's hoofbeats: every terrain a map can have has its sounds.


func test_every_terrain_has_its_hoofbeats_on_a_road_and_off_it() -> void:
	var asset_map: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tools/importer/asset_map.json"))
	var sounds := {}
	for job: Dictionary in asset_map["jobs"]:
		if job["type"] == "sounds":
			sounds.merge(job["items"])
	var map: Dictionary = JsonFile.load_field("res://data/balance.json", "map")
	for terrain: String in map["terrains"]:
		for on_road: bool in [false, true]:
			assert_has(sounds, Hoofbeats.sound(terrain, on_road))


func test_the_sound_names_the_terrain_and_the_road() -> void:
	assert_eq(Hoofbeats.sound("snow", false), "sfx/hoof/snow")
	assert_eq(Hoofbeats.sound("snow", true), "sfx/hoof/snow_road")
