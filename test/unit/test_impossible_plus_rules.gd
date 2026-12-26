extends GutTest
## Impossible+'s rules by tier: creatures' Attack and Defense by level, the
## slowest creatures' Speed, more base Hit Points, Ultimate skill levels held
## back, and no safety after a hit.

const HERO := preload("res://scenes/hero.tscn")
const HERO_SELECT := preload("res://ui/hero_select.gd")

var _plus := 0
var _difficulty := ""
var _won := false
var _plus_won := {}


func before_each() -> void:
	_plus = Settings.impossible_plus
	_difficulty = Settings.difficulty
	_won = SaveData.won_on("impossible")
	_plus_won = SaveData._plus_won.duplicate()
	SaveData.add_difficulty_won("impossible")
	SaveData.add_plus_won("test_hero", 99)
	Settings.difficulty = "impossible"


func after_each() -> void:
	Settings.impossible_plus = _plus
	Settings.difficulty = _difficulty
	SaveData._plus_won = _plus_won
	if not _won:
		SaveData._difficulties_won.erase("impossible")


func test_attack_and_defense_go_in_turn_and_by_level() -> void:
	# [tier, level, attack, defense], as the author set them out.
	for row: Array in [[1, 1, 1, 0], [2, 1, 1, 1], [3, 2, 1, 0], [5, 1, 3, 2], [5, 2, 2, 1], [5, 3, 1, 0],
			[5, 4, 0, 0], [13, 7, 1, 0], [20, 1, 10, 10], [20, 7, 4, 4]]:
		Settings.impossible_plus = row[0]
		assert_eq(EnemyFactory.plus_points(true, row[1]), row[2], "Attack at +%d, level %d" % [row[0], row[1]])
		assert_eq(EnemyFactory.plus_points(false, row[1]), row[3], "Defense at +%d, level %d" % [row[0], row[1]])
	Settings.difficulty = "expert"
	assert_eq(EnemyFactory.plus_points(true, 1), 0, "nothing below Impossible")


func test_a_creature_gets_its_points_speed_and_hit_points() -> void:
	var pikeman := _raw("pikeman")
	Settings.impossible_plus = 0
	var plain := EnemyFactory.create(pikeman)
	Settings.impossible_plus = 20
	var harder := EnemyFactory.create(pikeman)
	assert_eq(harder["attack"], plain["attack"] + 10)
	assert_eq(harder["defense"], plain["defense"] + 10)
	assert_gt(harder["speed"], plain["speed"], "Pikemen (Speed 4) are among the slowest")
	var rules: Dictionary = JsonFile.load_dict("res://data/balance.json")["enemies"]
	assert_almost_eq(float(harder["hit_points"]), (float(pikeman["hp"]) + 5.0) * float(rules["hp_scale"]), 0.001)


func test_each_tier_brings_more_creatures() -> void:
	var plus: Dictionary = JsonFile.load_field("res://data/balance.json", "difficulties")["impossible"]["plus"]
	Settings.impossible_plus = 0
	var plain := [Settings.heads(5), Settings.heads(5, "normal"), Spawner.wave_worth(5), _wave_budget_spent()]
	Settings.impossible_plus = 3
	var more := 1.0 + 3 * float(plus["heads_per_tier"])
	assert_gt(more, 1.0)
	assert_almost_eq(Settings.heads(5), plain[0] * more, 0.001, "a straight line, not compounding")
	assert_almost_eq(Settings.heads(5, "normal"), plain[1], 0.001, "another difficulty's measure stays")
	assert_almost_eq(Spawner.wave_worth(5), plain[2] * more, 0.01, "a bank's guard is measured in as many")
	assert_almost_eq(_wave_budget_spent(), plain[3] * more, 0.01, "and a wave spends as much more")
	Settings.difficulty = "expert"
	var expert := Settings.heads(5)
	Settings.impossible_plus = 0
	assert_eq(Settings.heads(5), expert, "nothing extra on Expert")


# What one wave on Day 1 may spend, in AI value.
func _wave_budget_spent() -> float:
	var waves: BudgetSpy = autofree(BudgetSpy.new())
	waves.setup(null, func(_stats: Dictionary, _at: Vector2) -> void: pass)
	waves.week_creature = _raw("pikeman")
	waves.map = Grassland.new()
	waves._hero = autofree(HERO.instantiate())
	waves._wave()
	return waves.spent


## Grass everywhere, with no land to make.
class Grassland extends WorldMap:
	func terrain_of(_cell: Vector2i) -> String:
		return "grass"


## A Spawner that only notes what a wave may spend.
class BudgetSpy extends Spawner:
	var spent := 0.0

	func _buy(budget: float, _terrain: String) -> void:
		spent += budget


func test_each_tier_gives_bosses_and_stacks_more_hit_points() -> void:
	var plus: Dictionary = JsonFile.load_field("res://data/balance.json", "difficulties")["impossible"]["plus"]
	var ogre := _raw("ogre")
	var made := func() -> Dictionary: return {
			"a Month's boss": EnemyFactory.create_boss(ogre, 1, false, 4),
			"a mini boss": EnemyFactory.create_mini_boss(ogre, 2),
			"a blue stack": EnemyFactory.create_stack(ogre, "blue", 5, ogre),
			"a red stack": EnemyFactory.create_stack(ogre, "red", 20, ogre),
			"a plain creature": EnemyFactory.create(ogre)}
	Settings.impossible_plus = 0
	var plain: Dictionary = made.call()
	Settings.impossible_plus = 3
	var harder: Dictionary = made.call()
	var more := 1.0 + 3 * float(plus["bordered_hp_per_tier"])
	assert_gt(more, 1.0)
	for kind: String in plain:
		var expected: float = plain[kind]["hit_points"] * (1.0 if kind == "a plain creature" else more)
		assert_almost_eq(float(harder[kind]["hit_points"]), expected, expected * 0.0001, kind)


func test_every_tier_adds_the_same_step() -> void:
	for key: String in ["heads_per_tier", "bordered_hp_per_tier"]:
		var step := Settings.plus_growth(key, 1) - 1.0
		assert_gt(step, 0.0, key)
		for tier: int in [0, 5, 20, 100]:
			assert_almost_eq(Settings.plus_growth(key, tier), 1.0 + step * tier, 0.0001, "%s at +%d" % [key, tier])
	Settings.impossible_plus = 10
	Settings.difficulty = "expert"
	assert_eq(Settings.plus_growth("heads_per_tier"), 1.0, "nothing below Impossible")


func test_only_the_slowest_third_is_faster() -> void:
	Settings.impossible_plus = 5
	var top := EnemyFactory.slow_speed_top()
	var rows: Array = JsonFile.load_dict("res://data/creatures_h3.json")["creatures"]
	var slow := rows.filter(func(row: Dictionary) -> bool: return float(row["speed"]) <= top).size()
	assert_between(slow, 1, int(rows.size() * 0.33), "at most a third")
	assert_eq(EnemyFactory.plus_speed({"speed": top + 1.0}), 0.0)
	assert_eq(EnemyFactory.plus_speed({"speed": top}), 1.0)
	Settings.impossible_plus = 4
	assert_eq(EnemyFactory.plus_speed({"speed": top}), 0.0, "not before tier 5")


func test_ultimate_skill_levels_wait_for_hero_level_15_from_tier_10() -> void:
	var hero: Hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("sandro"))
	hero.set_process(false)
	hero.skills.set_hero_level(14)
	Settings.impossible_plus = 9
	assert_false(LevelUpPool.ultimate_held_back(hero, Ultimate.BASE_LEVELS))
	Settings.impossible_plus = 10
	assert_true(LevelUpPool.ultimate_held_back(hero, Ultimate.BASE_LEVELS))
	assert_false(LevelUpPool.ultimate_held_back(hero, Ultimate.BASE_LEVELS - 1), "Expert still offered")
	hero.skills.set_hero_level(15)
	assert_false(LevelUpPool.ultimate_held_back(hero, Ultimate.BASE_LEVELS))


func test_no_safety_after_a_hit_from_tier_15() -> void:
	Settings.impossible_plus = 14
	var hero: Hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("sandro"))
	assert_gt(hero._grace, 0.0)
	Settings.impossible_plus = 15
	hero.setup(HeroData.find("sandro"))
	assert_eq(hero._grace, 0.0)
	assert_eq(hero._shot_grace, 0.0)
	assert_eq(hero._blow_grace(), 0.0)
	hero.stats.add_modifier("test", "blow_grace_mult", "percent", 1.0)
	assert_almost_eq(hero._blow_grace(), 2.0 * float(JsonFile.feel("hero_hit")["invulnerable_seconds"]), 0.0001,
			"Ultimate Armorer's moment, as its card says")


func test_spells_cost_half_again_as_much_from_tier_25() -> void:
	var more := Settings.plus_value("spell_cost_mult")
	assert_eq(more, 1.5)
	var hero: Hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("solmyr"))
	hero.set_process(false)
	hero.spellbook.set_process(false)
	var bolt := SpellData.find("lightning_bolt")
	Settings.impossible_plus = 24
	var before := SpellManager.cost_mult()
	var plain := [SpellBase.cost_at(bolt, 1), hero.spellbook._spells.values()[0].mana_cost()]
	Settings.impossible_plus = 25
	assert_almost_eq(SpellManager.cost_mult(), before * more, 0.0001)
	assert_almost_eq(SpellBase.cost_at(bolt, 1), float(plain[0]) * more, 0.001, "on its card")
	assert_almost_eq(hero.spellbook._spells.values()[0].mana_cost(), float(plain[1]) * more, 0.001, "and when cast")


func test_a_level_up_takes_a_primary_skill_from_tier_35() -> void:
	var hero := _knight()
	Settings.impossible_plus = 34
	assert_eq(LevelUpPool.lose_primary(hero, 2, "attack"), "", "not before its tier")
	Settings.impossible_plus = 35
	hero.stats.set_primary_skills({"attack": 5, "defense": 5, "spell_power": 5, "knowledge": 5})
	var lost := LevelUpPool.lose_primary(hero, 2, "attack")
	assert_has(["defense", "spell_power", "knowledge"], lost, "never the one gained")
	assert_eq(hero.stats.base_primary_skills()[lost], 4)
	hero.stats.set_primary_skills({"attack": 5, "defense": 5, "spell_power": 5, "knowledge": 5})
	assert_eq(LevelUpPool.lose_primary(hero, 2, "attack"), lost, "the same seed takes the same")


func test_the_skills_a_class_seldom_gains_go_most_often() -> void:
	Settings.impossible_plus = 35
	var hero := _knight()
	hero.stats.set_primary_skills({"attack": 5, "defense": 5, "spell_power": 5, "knowledge": 5})
	var weights := LevelUpPool.loss_weights(hero, 2, "knowledge")
	# A Knight gains Attack 35, Defense 45 and Spell Power 10 of 100 times.
	assert_almost_eq(float(weights["spell_power"]) / float(weights["attack"]), 3.5, 0.001)
	assert_gt(float(weights["attack"]), float(weights["defense"]))
	assert_eq(float(weights["knowledge"]), 0.0, "the one gained stays")


func test_no_primary_skill_falls_below_its_least() -> void:
	Settings.impossible_plus = 35
	var hero := _knight()
	hero.stats.set_primary_skills({"attack": 0, "defense": 1, "spell_power": 1, "knowledge": 1})
	assert_eq(LevelUpPool.lose_primary(hero, 2, "attack"), "defense", "the only one that can fall")
	assert_eq(LevelUpPool.lose_primary(hero, 3, "attack"), "", "then none")
	assert_eq(hero.stats.base_primary_skills(), {"attack": 0, "defense": 0, "spell_power": 1, "knowledge": 1})


func test_the_level_up_window_shows_the_skill_lost() -> void:
	var hero := _knight()
	for lost: String in ["", "spell_power"]:
		var window: Control = load("res://ui/level_up_screen.tscn").instantiate()
		window.setup(hero, 2, "attack", LevelUpPool.offers(hero, 2), lost)
		add_child_autofree(window)
		var words: Array = window.find_children("*", "Label", true, false).map(func(label: Label) -> String: return label.text)
		assert_has(words, "Attack +1")
		assert_eq("Spell Power -1" in words, lost != "")
		var middles: Array = window.find_children("*", "Label", true, false).filter(func(label: Label) -> bool:
			return label.text in ["Attack +1", "Spell Power -1"]).map(func(label: Label) -> float:
				return label.position.x + label.size.x / 2.0)
		assert_almost_eq(middles.reduce(func(sum: float, x: float) -> float: return sum + x, 0.0) / middles.size(),
				window.WINDOW.x / 2.0, 1.0, "evenly round the middle")


func _knight() -> Hero:
	var hero: Hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("orrin"))
	hero.set_process(false)
	hero.spellbook.set_process(false)
	return hero


## A Spawner that needs no screen or Hero.
class OffScreen extends Spawner:
	func edge_position() -> Vector2:
		return Vector2.ZERO


# What waves of this budget send in a Week, as their stats.
func _sent(week: int, budget: float) -> Array[Dictionary]:
	var sent: Array[Dictionary] = []
	var spawner: Spawner = autofree(OffScreen.new())
	spawner.setup(null, func(stats: Dictionary, _at: Vector2) -> void: sent.append(stats))
	spawner.week_creature = _raw("swordsman")
	var before := Calendar.week
	Calendar.week = week
	Rng.seed_run(3)
	spawner._buy(budget, "grass")
	Calendar.week = before
	return sent


func test_every_wave_creature_comes_a_rank_higher_from_tier_30() -> void:
	var tiers := func(sent: Array[Dictionary]) -> Array:
		return sent.map(func(stats: Dictionary) -> String: return stats.get("stack_tier", ""))
	var worth := func(sent: Array[Dictionary]) -> float:
		return sent.reduce(func(total: float, stats: Dictionary) -> float:
			return total + float(_raw(stats["id"])["ai_value"]) * int(stats.get("stack", 1)), 0.0)
	for week: int in [1, 5]:
		Settings.impossible_plus = 29
		var plain := _sent(week, 200000.0)
		assert_has(tiers.call(plain), "", "singles before it")
		Settings.impossible_plus = 30
		var higher := _sent(week, 200000.0)
		assert_does_not_have(tiers.call(higher), "", "Week %d: none alone" % week)
		assert_has(tiers.call(higher), "blue", "those once single")
		assert_eq("red" in tiers.call(higher), week > 1, "those once blue, from their Week on")
		assert_lt(higher.size(), plain.size(), "fewer bodies")
		assert_almost_eq(worth.call(higher) / worth.call(plain), 1.0, 0.05, "worth as much in all")


func test_red_stacks_keep_to_their_most_at_tier_30() -> void:
	Settings.impossible_plus = 30
	var most := int(JsonFile.load_field("res://data/balance.json", "spawner")["stacks"]["red_count"]["most_by_plus"].back()[1])
	for stats in _sent(9, 2000000.0):
		if stats["stack_tier"] == "red":
			assert_lte(int(stats["stack"]), most)


func test_the_artifact_hunt_finds_one_more_every_five_tiers() -> void:
	var every := int(JsonFile.load_field(ArtifactManager.PATH, "hunt_find")["plus_every"])
	for run_seed in 20:
		Settings.impossible_plus = 0
		var plain := ArtifactManager.hunt_classes(run_seed)
		for row: Array in [[every - 1, 0], [every, 1], [every * 2, 2], [100, 100 / every]]:
			Settings.impossible_plus = row[0]
			var classes := ArtifactManager.hunt_classes(run_seed)
			assert_eq(classes.size(), plain.size() + int(row[1]), "tier %d" % row[0])
			assert_eq(classes.slice(0, plain.size()), plain, "the same ones first")
	Settings.impossible_plus = 0
	var none := ArtifactManager.hunt_classes(1).size()
	Settings.impossible_plus = 100
	Settings.difficulty = "expert"
	assert_eq(ArtifactManager.hunt_classes(1).size(), none, "nothing extra below Impossible")


func test_the_hunts_many_artifacts_land_apart() -> void:
	var drops: ArtifactDrops = add_child_autofree(ArtifactDrops.new())
	drops.set_process(false)
	drops.setup(null, add_child_autofree(Node2D.new()), 32.0)
	var ids: Array[String] = []
	ids.resize(25)
	ids.fill("centaur_axe")
	for run_seed in 10:
		drops.spawn(Vector2.ZERO, ids, run_seed)
		var spots := drops.spots().slice(run_seed * 25)
		assert_eq(spots.size(), 25)
		var close := 0
		for i in spots.size():
			assert_lt(spots[i].length(), 32.0 * 9.0, "still in view")
			for j in range(i + 1, spots.size()):
				if spots[i].distance_to(spots[j]) < 16.0:
					close += 1
		assert_lt(close, 4, "seed %d: hardly any on top of another" % run_seed)


func test_the_difficulty_text_lists_the_rules() -> void:
	Settings.impossible_plus = 20
	var text := "\n".join(HERO_SELECT.plus_lines())
	assert_string_contains(text, "lv.1: +10/+10")
	assert_string_contains(text, "lv.7: +4/+4")
	assert_string_contains(text, "+1 Speed")
	assert_string_contains(text, "+5 base Hit Points")
	assert_string_contains(text, "no Hit Points or Spell Points")
	assert_false(text.contains("more Spell Points"), "not before its tier")
	Settings.impossible_plus = 25
	assert_string_contains("\n".join(HERO_SELECT.plus_lines()), "50% more Spell Points")
	var short := "\n".join(HERO_SELECT.plus_lines(25, true))
	for rule: String in ["lv.1: +13/+12 to lv.7: +7/+6", "Slowest: +1 Speed", "+5 base Hit Points", "50% more Spell Points"]:
		assert_string_contains(short, rule)
	assert_lt(short.count("\n"), "\n".join(HERO_SELECT.plus_lines()).count("\n"), "the same rules in fewer lines")
	assert_false(text.contains("primary skill"), "not before its tier")
	Settings.impossible_plus = 30
	assert_string_contains("\n".join(HERO_SELECT.plus_lines()), "a rank higher")
	Settings.impossible_plus = 35
	assert_string_contains("\n".join(HERO_SELECT.plus_lines()), "another primary skill -1")


func _raw(id: String) -> Dictionary:
	for row: Dictionary in JsonFile.load_dict("res://data/creatures_h3.json")["creatures"]:
		if row["id"] == id:
			return row
	return {}


func test_the_card_of_impossible_is_the_same_whatever_is_chosen() -> void:
	Settings.impossible_plus = 20
	var chosen := HERO_SELECT.difficulty_lines("impossible")
	Settings.difficulty = "expert"
	assert_eq(HERO_SELECT.difficulty_lines("impossible"), chosen)
	assert_eq(HERO_SELECT.plus_lines(), [] as Array[String], "nothing extra counts on Expert")
