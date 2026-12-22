extends GutTest
## The ground inside each Town's castle: it fills the patches siege.json gives,
## on both sides, so no ground from outside shows beside gates and broken walls.


func after_each() -> void:
	SiegeRules.town_choice = ""


func test_the_patches_are_filled_on_both_sides() -> void:
	if not AssetDB.has_texture("ui/siege/castle/keep"):
		pending("needs the castles' art imported")
		return
	for town: String in SiegeRules.towns():
		SiegeRules.town_choice = town
		var map := WorldMap.new()
		map.generate(5, "dirt")
		var castle: SiegeCastle = autofree(SiegeCastle.new())
		castle.setup(map, autofree(Node2D.new()))
		var rules := castle.rules()
		var ground := castle._courtyard.get_image()
		var bare := 0
		for patch: Array in rules["courtyard"]["patches"]:
			var box := Rect2i(int(patch[0]), int(patch[1]), int(patch[2]), int(patch[3]))
			assert_lte(box.end.x, int(rules["mirror_x"]), town + ": patches lie on the west half")
			for y in range(box.position.y, box.end.y):
				for x in range(box.position.x, box.end.x):
					for across: int in [x, int(rules["mirror_x"]) * 2 - 1 - x]:
						var at := Vector2i(across - int(rules["frame"][0]), y - int(rules["frame"][1]))
						if Rect2i(Vector2i.ZERO, ground.get_size()).has_point(at) and ground.get_pixelv(at).a < 1.0:
							bare += 1
		assert_eq(bare, 0, town + ": no bare ground within its patches")
