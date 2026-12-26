extends GutTest
## Ultimate Scouting: a click takes or visits what is on the screen from afar.

const HERO := preload("res://scenes/hero.tscn")
const SLACK := 8.0

var hero: Hero
var places: MapObjectManager


func before_each() -> void:
	Rng.seed_run(7)
	hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("sandro"))
	hero.set_process(false)
	hero.spellbook.set_process(false)
	places = autofree(MapObjectManager.new())
	places.hero = hero


# Something to pick up that says whether it was asked.
class Find:
	var here := true
	var asked := 0

	func take_at(_at: Vector2, _slack: float) -> bool:
		asked += 1
		return here


# A place standing at a point, run by the manager.
func _place(id: String, at: Vector2) -> MapSite:
	var site: MapSite = add_child_autofree(MapSite.new())
	var entry := MapObjectManager.find(id)
	site.setup(entry, entry["art"], JsonFile.load_field(MapObjectManager.PATH, "rules"), 0)
	site.position = at
	places.sites.append(site)
	var behavior: MapObjectBehavior = MapObjectManager.BEHAVIORS[entry["effect"]["type"]].new()
	behavior.manager = places
	places._behaviors[entry["effect"]["type"]] = behavior
	return site


func test_a_click_does_nothing_below_ultimate_scouting() -> void:
	var find := Find.new()
	assert_false(Scouting.click(hero, Vector2.ZERO, [find], places))
	assert_eq(find.asked, 0)
	hero.stats.add_modifier("test", "visit_by_click", "flat", 1.0)
	assert_true(Scouting.click(hero, Vector2.ZERO, [find], places))
	find.here = false
	assert_false(Scouting.click(hero, Vector2.ZERO, [find], places), "open ground is left to Dimension Door")


func test_only_the_ultimate_level_lets_the_player_click() -> void:
	var levels: Array = SkillManager.find("scouting")["levels"]
	var clicks := levels.map(func(level: Array) -> bool:
		return level.any(func(m: Dictionary) -> bool: return m["stat"] == "visit_by_click"))
	assert_eq(clicks, [false, false, false, true])


func test_a_clicked_place_far_away_is_visited_the_front_one_first() -> void:
	var back := _place("university", Vector2(300, 300))
	var front := _place("university", Vector2(300, 310))
	var middle := front.body_area().get_center()
	watch_signals(places)
	assert_false(places.call_at(front.body_area().end + Vector2.ONE * (SLACK + 2.0), SLACK), "beside it")
	assert_true(places.call_at(middle, SLACK))
	assert_signal_emitted(places, "visited")
	assert_true(front.leave_first)
	assert_false(back.leave_first)
	front.use_up()
	back.use_up()
	assert_false(places.call_at(middle, SLACK), "used up")


func test_a_clicked_mine_fills_its_ring_from_afar_while_on_the_screen() -> void:
	var mine := _place("ore_pit", Vector2(200, 200))
	var behavior := places.behavior_of(mine)
	var seconds: float = mine.entry["effect"]["seconds"]
	assert_true(places.call_at(mine.body_area().get_center(), SLACK))
	behavior.update(mine, false, seconds / 2.0)
	assert_almost_eq(mine.progress, 0.5, 0.01)
	mine.position = Vector2(90000, 90000)
	behavior.update(mine, false, seconds / 4.0)
	assert_lt(mine.progress, 0.5, "off the screen it drains")
	mine.position = Vector2(200, 200)
	behavior.update(mine, false, seconds / 8.0)
	assert_lt(mine.progress, 0.5, "and needs another click")


func test_a_clicked_pile_is_taken_wherever_the_hero_is() -> void:
	var piles: ResourceManager = add_child_autofree(ResourceManager.new())
	piles.setup(hero, add_child_autofree(Node2D.new()))
	piles.set_process(false)
	piles.drop("ore", 2, Vector2(400, 0))
	assert_false(piles.take_at(Vector2(200, 0), SLACK))
	assert_true(piles.take_at(Vector2(402, 3), SLACK))
	assert_eq(piles.piles().size(), 0)
	assert_eq(piles.collected["ore"], 2)


func test_a_picture_standing_above_its_place_is_reached_on_the_picture() -> void:
	var find: Sprite2D = autofree(Sprite2D.new())
	find.texture = PlaceholderTexture2D.new()
	(find.texture as PlaceholderTexture2D).size = Vector2(44, 44)
	find.offset = Vector2(0, -22)
	assert_eq(ResourceManager.reach_of(find, Vector2(0, -44)), 0.0, "its top")
	assert_eq(ResourceManager.reach_of(find, Vector2(0, 10)), 10.0, "below its foot")
