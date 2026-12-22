extends GutTest
## A triple strike's and triple luck's symbols (AllyManager.show_effect): stacked
## and recoloured once three Towns have their Grail building (Ultimate Skills),
## each with an option that is hidden until then.

const HERO := preload("res://scenes/hero.tscn")
const OPTIONS := preload("res://ui/options.gd")
const TOWNS: Array[String] = ["castle", "tower", "rampart"]

var hero: Hero


func before_each() -> void:
	hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("sandro"))
	hero.set_process(false)
	hero.spellbook.set_process(false)


func after_each() -> void:
	_grail_buildings(0)
	for id: String in ["ultimate_procs_stacked", "ultimate_procs_recoloured"]:
		Settings.set(id, Settings.default_value(id))


# Grail buildings in exactly the first `count` Towns.
func _grail_buildings(count: int) -> void:
	for town in TOWNS:
		SaveData.reset_town(town)
	for i in count:
		SaveData.add_building(TOWNS[i], TownRules.GRAIL, {})


func test_only_the_colours_are_on_and_both_options_hidden_until_ultimate_skills() -> void:
	assert_true(Settings.default_value("ultimate_procs_recoloured"))
	assert_false(Settings.default_value("ultimate_procs_stacked"))
	var options: Node = autofree(OPTIONS.new())
	for id: String in ["ultimate_procs_stacked", "ultimate_procs_recoloured"]:
		_grail_buildings(2)
		assert_false(options.is_drawn(id))
		_grail_buildings(3)
		assert_true(options.is_drawn(id))


func test_a_triple_shows_one_plain_symbol_until_ultimate_skills() -> void:
	var allies: AllyManager = add_child_autofree(AllyManager.new())
	allies.setup(hero, add_child_autofree(Node2D.new()))
	_grail_buildings(2)
	var creature: Node2D = add_child_autofree(Node2D.new())
	allies.show_effect("good_luck", creature, 3)
	assert_eq(creature.get_child_count(), 1)
	assert_null((creature.get_child(0) as Node2D).material)


func test_the_options_stack_and_recolour_a_triples_symbols() -> void:
	_grail_buildings(3)
	for look: Array in [[true, true], [true, false], [false, true], [false, false]]:
		var allies: AllyManager = add_child_autofree(AllyManager.new())
		allies.setup(hero, add_child_autofree(Node2D.new()))
		Settings.ultimate_procs_stacked = look[0]
		Settings.ultimate_procs_recoloured = look[1]
		var creature: Node2D = add_child_autofree(Node2D.new())
		allies.show_effect("good_morale", creature, 3)
		var tinted := creature.get_children().filter(func(effect: Node2D) -> bool: return effect.material != null)
		assert_eq(creature.get_child_count(), 3 if look[0] else 1, str(look))
		assert_eq(tinted.size(), 0 if not look[1] else (2 if look[0] else 1), str(look))
		var plain: Node2D = add_child_autofree(Node2D.new())
		allies.show_effect("good_morale", plain)
		assert_null((plain.get_child(0) as Node2D).material, "an ordinary one stays gold")


func test_one_two_or_three_symbols_show_in_a_column() -> void:
	Settings.ultimate_procs_stacked = true
	_grail_buildings(3)
	var allies: AllyManager = add_child_autofree(AllyManager.new())
	allies.setup(hero, add_child_autofree(Node2D.new()))
	for times in [1, 2]:
		var other: Node2D = add_child_autofree(Node2D.new())
		allies.show_effect("good_luck", other, times)
		assert_eq(other.get_child_count(), times)
	var creature: Node2D = add_child_autofree(Node2D.new())
	allies.show_effect("good_luck", creature, 3)
	assert_eq(creature.get_child_count(), 3)
	var heights := creature.get_children().map(func(effect: Node2D) -> float: return effect.position.y)
	assert_true(heights[0] < heights[1] and heights[1] < heights[2], "the lowest in front: %s" % str(heights))
	await wait_seconds(2.5)
	assert_eq(creature.get_child_count(), 0, "all gone after one play each")
