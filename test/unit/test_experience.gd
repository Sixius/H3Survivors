extends GutTest
## Experience on the ground: dragged along off screen, combined there, colored by worth.

const HERO := preload("res://scenes/hero.tscn")
const VIEW := Rect2(0, 0, 400, 300)

var hero: Hero
var manager: ExperienceManager
var margin: float


func before_each() -> void:
	hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("sandro"))
	hero.set_process(false)
	hero.spellbook.set_process(false)
	manager = add_child_autofree(ExperienceManager.new())
	manager.setup(hero, add_child_autofree(Node2D.new()))
	manager.set_process(false)
	margin = JsonFile.load_dict(ExperienceManager.PATH)["edge_margin"]


func test_experience_in_view_stays_put() -> void:
	manager.drop(5, Vector2(100, 100))
	manager.drag_along(VIEW)
	assert_eq(manager.pickup_positions()[0], Vector2(100, 100))


func test_experience_left_behind_waits_just_outside_the_view() -> void:
	manager.drop(5, Vector2(-1000, 150))
	manager.drag_along(VIEW)
	var at: Vector2 = manager.pickup_positions()[0]
	var scatter: float = JsonFile.load_dict(ExperienceManager.PATH)["edge_scatter"]
	assert_eq(at.y, 150.0)
	assert_between(at.x, -margin - scatter, -margin)


func test_experience_dragged_along_lies_jumbled_not_in_a_row() -> void:
	for i in 6:
		manager.drop(5, Vector2(-1000, 40.0 + i * 50.0))
	manager.drag_along(VIEW)
	var depths := {}
	for at: Vector2 in manager.pickup_positions():
		depths[snappedf(at.x, 0.5)] = true
	assert_gt(depths.size(), 3, "at several depths past the edge")


func test_experience_held_at_the_map_border_is_not_in_a_row() -> void:
	# The map's left border lies where the view's edge would be past it.
	var map: WorldMap = autofree(WorldMap.new())
	map.bounds = Rect2(0, -2000, 4000, 4000)
	hero.map = map
	for i in 6:
		manager.drop(5, Vector2(-1000, 40.0 + i * 50.0))
	manager.drag_along(VIEW)
	var depths := {}
	for at: Vector2 in manager.pickup_positions():
		assert_gte(at.x, float(map.tile), "inside the map")
		depths[snappedf(at.x, 0.5)] = true
	assert_gt(depths.size(), 3, "each at its own distance from the border")


func test_experience_meeting_at_the_edge_combines() -> void:
	manager.drop(5, Vector2(-1000, 150))
	manager.drop(7, Vector2(-600, 152))
	manager.drop(3, Vector2(1000, 150))
	manager.drag_along(VIEW)
	assert_eq(manager.pickup_count(), 2)
	var values := manager._pickups.map(func(p: ExperiencePickup) -> int: return p.value)
	values.sort()
	assert_eq(values, [3, 12])


func test_experience_flying_to_the_hero_is_not_dragged() -> void:
	manager.drop(5, Vector2(-1000, 150))
	manager._pickups[0].pulled = true
	manager.drag_along(VIEW)
	assert_eq(manager.pickup_positions()[0], Vector2(-1000, 150))


func test_worth_picks_the_tier() -> void:
	var tiers: Array = JsonFile.feel("experience_pickup")["tiers"]
	assert_eq(ExperiencePickup.tier_of(0), 0)
	assert_eq(ExperiencePickup.tier_of(int(tiers[1]["from"]) - 1), 0)
	assert_eq(ExperiencePickup.tier_of(int(tiers[1]["from"])), 1)
	assert_eq(ExperiencePickup.tier_of(int(tiers.back()["from"]) * 10), tiers.size() - 1)


func test_each_tier_takes_its_tint_and_bigger_is_larger() -> void:
	var tiers: Array = JsonFile.feel("experience_pickup")["tiers"]
	manager.drop(1, Vector2(100, 100))
	var pickup: ExperiencePickup = manager._pickups[0]
	var sprite: Sprite2D = pickup.get_node("Sprite")
	assert_eq(sprite.material == null, String(tiers[0]["tint"]).is_empty(), "a tint only where the tier has one")
	var small := sprite.scale
	var first: Material = sprite.material
	pickup.add(int(tiers[1]["from"]))
	assert_eq(sprite.material == null, String(tiers[1]["tint"]).is_empty())
	assert_ne(sprite.material, first, "the next tier looks different")
	assert_gt(sprite.scale.x, small.x)


func test_ultimate_learning_lowers_the_growth_past_the_table_and_keeps_the_level() -> void:
	var table: Array = JsonFile.load_dict(ExperienceManager.PATH)["experience"]["table"]
	var plain := manager.threshold(table.size() + 10)
	manager.gain(manager.threshold(table.size() + 5))
	var before := manager.level
	manager.gain(0.25 * (manager.threshold(before + 1) - manager.threshold(before)))
	hero.stats.add_modifier("skill_learning", "xp_growth_cut", "flat", 0.06)
	assert_lt(manager.threshold(table.size() + 10), plain, "each level past the table needs less")
	assert_eq(manager.threshold(table.size()), manager.threshold(table.size(), 1.2), "the table itself stays")
	manager.gain(0.0)
	assert_eq(manager.level, before, "no sudden level-ups")
	var share := (manager.experience - manager.threshold(before)) / (manager.threshold(before + 1) - manager.threshold(before))
	assert_almost_eq(share, 0.25, 0.001, "the share of the level done is kept")


func test_experience_stays_put_while_the_minimap_shows_other_land() -> void:
	manager.drop(5, Vector2(-20000, 150))
	manager.looking_away = func() -> bool: return true
	manager._process(0.0)
	assert_eq(manager.pickup_positions()[0], Vector2(-20000, 150))
	manager.looking_away = func() -> bool: return false
	manager._process(0.0)
	assert_gt(manager.pickup_positions()[0].x, -20000.0, "dragged along again")


func test_a_learning_stone_counts_only_what_still_lies() -> void:
	manager.drop(5, Vector2(100, 100))
	assert_eq(manager.pull_all(), 1)
	assert_eq(manager.pull_all(), 0, "already on its way")
