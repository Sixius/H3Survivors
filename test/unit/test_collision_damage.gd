extends GutTest
## Collision damage: enemies pressing on the Hero wear them down a little, by
## difficulty, and Options can switch it off. With it, the Seer's gold by
## difficulty.

const HERO := preload("res://scenes/hero.tscn")
const CREATURE := preload("res://scenes/creature.tscn")

var hero: Hero
var rules: Dictionary
var _difficulty := ""
var _plus := 0
var _on := true


func before_each() -> void:
	_difficulty = Settings.difficulty
	_plus = Settings.impossible_plus
	_on = Settings.collision_damage
	Settings.difficulty = "impossible"
	Settings.collision_damage = true
	Rng.seed_run(7)
	hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("sandro"))
	hero.set_process(false)
	hero.spellbook.set_process(false)
	rules = JsonFile.load_field("res://data/balance.json", "enemy_behavior")["collision"]


func after_each() -> void:
	Settings.difficulty = _difficulty
	Settings.impossible_plus = _plus
	Settings.collision_damage = _on


# A still Castle creature at a point, after the Hero.
func _enemy(at: Vector2) -> Creature:
	var enemy: Creature = add_child_autofree(CREATURE.instantiate())
	enemy.launch(EnemyFactory.create(ContentFilter.creatures("castle")[0]), hero, null)
	enemy.set_process(false)
	enemy.move_to(at)
	return enemy


func test_it_is_very_little_below_impossible() -> void:
	var by: Dictionary = rules["by_difficulty"]
	for id: String in ["easy", "normal", "hard", "expert"]:
		Settings.difficulty = id
		assert_almost_eq(Hero.collision_factor(rules), float(by[id]), 0.0001)
		assert_lte(float(by[id]), 0.3, "%s: a small share of Impossible's" % id)
	Settings.difficulty = "impossible"
	assert_almost_eq(Hero.collision_factor(rules), 1.0, 0.0001)
	assert_almost_eq(Hero.collision_factor({"by_difficulty": {"impossible": 1.0}, "per_plus": 0.05}), 1.0, 0.0001,
			"no Impossible+ tier counts while it is locked or at 0")


func test_enemies_pressing_on_the_hero_wear_them_down() -> void:
	var edge := float(JsonFile.load_field("res://data/balance.json", "enemy_behavior")["hero_clearance"])
	var near := _enemy(hero.position + Vector2(edge, 0))
	_enemy(hero.position + Vector2(edge + near.radius + float(rules["margin"]) + 40.0, 0))
	assert_eq(hero.pressing(float(rules["margin"]), int(rules["most"])), [near] as Array[Creature],
			"only the one at the edge of the Hero's space presses")
	var full := hero.hp
	hero._collide(float(rules["tick"]) + 0.01)
	var lost := full - hero.hp
	assert_gt(lost, 0.0)
	assert_lte(lost, near.damage_dealt() * float(rules["share"]) + 0.0001, "a small share of one blow")
	# A blow's moment of invulnerability doesn't stop it.
	hero.take_damage(1.0)
	var after_blow := hero.hp
	hero._collide(float(rules["tick"]) + 0.01)
	assert_lt(hero.hp, after_blow)


func test_it_names_each_creature_pressing() -> void:
	var edge := float(JsonFile.load_field("res://data/balance.json", "enemy_behavior")["hero_clearance"])
	var plain := _enemy(hero.position + Vector2(edge, 0))
	var boss := _enemy(hero.position + Vector2(-edge, 0))
	boss.elite = "boss"
	var hurt := {}
	hero.hurt.connect(func(amount: float, source: String) -> void: hurt[source] = amount)
	var full := hero.hp
	hero._collide(float(rules["tick"]) + 0.01)
	assert_eq(hurt.keys().size(), 2, str(hurt))
	assert_true(hurt.has("collision/" + plain.creature_id) and hurt.has("collision/%s/boss" % boss.creature_id),
			"one part for each creature, by name and kind: " + str(hurt))
	var parts := 0.0
	for amount: float in hurt.values():
		parts += amount
	assert_almost_eq(parts, full - hero.hp, 0.0001, "the parts add up to what was taken")


func test_no_more_than_most_enemies_count() -> void:
	var edge := float(JsonFile.load_field("res://data/balance.json", "enemy_behavior")["hero_clearance"])
	for i in int(rules["most"]) + 6:
		_enemy(hero.position + Vector2.from_angle(i * 0.4) * edge)
	assert_eq(hero.pressing(float(rules["margin"]), int(rules["most"])).size(), int(rules["most"]))


func test_options_switch_it_off() -> void:
	var edge := float(JsonFile.load_field("res://data/balance.json", "enemy_behavior")["hero_clearance"])
	_enemy(hero.position + Vector2(edge, 0))
	Settings.collision_damage = false
	var full := hero.hp
	hero._collide(float(rules["tick"]) + 0.01)
	assert_eq(hero.hp, full)


func test_the_sanctuary_and_invulnerability_stop_it() -> void:
	hero.invulnerable = true
	var full := hero.hp
	hero.take_collision(5.0)
	assert_eq(hero.hp, full)
	hero.invulnerable = false
	hero.take_collision(5.0)
	assert_lt(hero.hp, full)


func test_a_seers_gold_grows_a_bit_with_difficulty() -> void:
	var behavior: GDScript = MapObjectManager.BEHAVIORS["dig_quest"]
	var effect: Dictionary = MapObjectManager.find("seers_hut")["effect"]
	assert_eq(behavior.gold_factor(effect, "easy", 0), 1.0)
	assert_eq(behavior.gold_factor(effect, "normal", 0), 1.0)
	var last := 1.0
	for id: String in ["hard", "expert", "impossible"]:
		var factor: float = behavior.gold_factor(effect, id, 0)
		assert_gt(factor, last, id)
		last = factor
	assert_lte(last, 2.0, "a bit, not a multiple")
	assert_almost_eq(behavior.gold_factor(effect, "impossible", 4), last + 4.0 * float(effect["gold_per_plus"]), 0.0001)
	assert_eq(behavior.gold_factor({}, "impossible", 9), 1.0, "none without settings")


func test_a_seers_treasure_holds_what_the_purse_lacks_most() -> void:
	var behavior: GDScript = MapObjectManager.BEHAVIORS["dig_quest"]
	var effect: Dictionary = MapObjectManager.find("seers_hut")["effect"]
	assert_eq(int(effect["purse_bottom"]), 4)
	var purse := {"wood": 50, "ore": 40, "mercury": 3, "sulfur": 9, "crystal": 7, "gems": 20, "gold": 0}
	for roll: float in [0.0, 0.3, 0.6, 0.99]:
		var got: Array[String] = behavior.wanted(effect, purse, [0.9, roll] as Array[float])
		assert_eq(got.size(), 2)
		assert_eq(got[0], "mercury", "first what the purse holds least of, whatever is rolled")
		assert_true(got[1] in ["crystal", "sulfur", "gems"], "then one of the 4 lowest: %s" % got[1])
	assert_eq(behavior.wanted(effect, purse, [0.0, 0.0] as Array[float])[1], "crystal")
	assert_eq(behavior.wanted(effect, purse, [0.0, 0.99] as Array[float])[1], "gems")
	assert_eq(behavior.wanted(effect, {}, [0.0, 0.0] as Array[float]), ["wood", "ore"] as Array[String],
			"an empty purse: the list's order settles it")
	var plain := effect.duplicate()
	plain.erase("purse_bottom")
	assert_eq(behavior.wanted(plain, purse, [0.99, 0.0] as Array[float]), ["gems", "wood"] as Array[String],
			"without purse_bottom each is rolled from the whole list")


func test_enemy_shooters_do_not_fire_as_one() -> void:
	var fuzz: Dictionary = CreatureBehavior.rules()["shoot_fuzz"]
	var interval := float(CreatureBehavior.rules()["shoot_interval"])
	var firsts := {}
	for i in 12:
		var enemy := _enemy(hero.position + Vector2(200 + i, 0))
		enemy.serial = 100 + i
		var behavior := CreatureBehavior.new()
		var began := GameClock.now()
		assert_true(behavior.holds_first_shot(enemy) or float(fuzz["first"]) == 0.0 or behavior._next_attack <= began)
		var wait := behavior._next_attack - began
		assert_between(wait, 0.0, float(fuzz["first"]))
		firsts[snappedf(wait, 0.01)] = true
		for shot in 5:
			assert_between(behavior.shoot_wait(enemy), interval * (1.0 - float(fuzz["interval"])) - 0.001,
					interval * (1.0 + float(fuzz["interval"])) + 0.001)
	assert_gt(firsts.size(), 6, "their first shots are spread out")


func test_a_mighty_creature_does_not_fall_to_one_great_blow() -> void:
	var blow: Dictionary = CreatureBehavior.rules()["cheaty_oneshot_protection"]
	var from := int(blow["from_level"])
	assert_eq(Creature.softened(20.0, 100.0, from, blow), 20.0, "a blow below the share is unchanged")
	assert_eq(Creature.softened(500.0, 100.0, from - 1, blow), 500.0, "lesser creatures take every blow in full")
	var full := 100.0 * float(blow["share"])
	assert_almost_eq(Creature.softened(100.0, 100.0, from, blow), full + (100.0 - full) * float(blow["over"]), 0.001)
	assert_lt(Creature.softened(100.0, 100.0, from, blow), 100.0, "its whole Hit Points in one blow don't fell it")
	assert_gt(Creature.softened(200.0, 100.0, from, blow), Creature.softened(100.0, 100.0, from, blow),
			"a greater blow still does more")
	assert_eq(Creature.softened(500.0, 100.0, 7, {}), 500.0, "none without settings")
	assert_lt(Creature.softened(500.0, 100.0, 1, blow, true), 500.0, "a boss or a stack of any level is guarded")
	var enemy := _enemy(hero.position + Vector2(300, 0))
	enemy.level = 7
	enemy.max_hp = 1000.0
	enemy.hp = 1000.0
	enemy.take_damage(1000.0)
	assert_true(enemy.is_alive(), "a level 7 creature outlives a blow of all its Hit Points")
	assert_almost_eq(enemy.hp, 1000.0 - Creature.softened(1000.0, 1000.0, 7, blow), 0.001)
	enemy.take_damage(enemy.hp, true)
	assert_false(enemy.is_alive(), "a whole blow (the console) still fells it")


func test_a_blow_softened_shows_defending_a_full_one_the_hit() -> void:
	var enemy := _enemy(hero.position + Vector2(300, 0))
	var frames := SpriteFrames.new()
	var texture := ImageTexture.create_from_image(Image.create(2, 2, false, Image.FORMAT_RGBA8))
	for group: String in ["idle", "hit", "defend"]:
		if not frames.has_animation(group):
			frames.add_animation(group)
		frames.set_animation_loop(group, group == "idle")
		frames.add_frame(group, texture)
		frames.add_frame(group, texture)
	enemy.sprite._sprite.sprite_frames = frames
	enemy.level = int(CreatureBehavior.rules()["cheaty_oneshot_protection"]["from_level"])
	enemy.max_hp = 1000.0
	enemy.hp = 1000.0
	enemy.take_damage(10.0)
	assert_eq(enemy.sprite.current_group(), "hit", "a small blow lands whole")
	assert_eq(enemy.hit_sound(), "wince", "and it winces")
	enemy.sprite.play("idle")
	enemy.take_damage(900.0)
	assert_eq(enemy.sprite.current_group(), "defend", "a great blow, softened")
	assert_eq(enemy.hit_sound(), "defend", "the sound goes with the defending")
	enemy.take_damage(10.0)
	assert_eq(enemy.sprite.current_group(), "defend", "a small blow leaves it braced")


func test_a_boss_or_a_stack_of_level_1_is_guarded_a_lone_creature_not() -> void:
	var blow: Dictionary = CreatureBehavior.rules()["cheaty_oneshot_protection"]
	for kind: String in ["lone", "boss", "wave stack", "bank stack"]:
		var enemy := _enemy(hero.position + Vector2(300, 0))
		enemy.level = 1
		enemy.is_boss = kind == "boss"
		enemy.elite = EnemyFactory.stack_size(5) if kind == "wave stack" else ""
		enemy.stack_size = 5 if kind == "bank stack" else 0
		enemy.max_hp = 1000.0
		enemy.hp = 1000.0
		enemy.take_damage(900.0)
		if kind == "lone":
			assert_almost_eq(enemy.hp, 100.0, 0.001, "a lone level 1 creature takes it all")
		else:
			assert_almost_eq(enemy.hp, 1000.0 - Creature.softened(900.0, 1000.0, 1, blow, true), 0.001,
					"a level 1 %s takes less" % kind)
