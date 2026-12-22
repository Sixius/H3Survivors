extends GutTest
## Collision damage: enemies pressing on the Hero wear them down a little, by
## difficulty, against the Hero's Defense. With it, the Seer's gold by
## difficulty.

const HERO := preload("res://scenes/hero.tscn")
const CREATURE := preload("res://scenes/creature.tscn")

var hero: Hero
var rules: Dictionary
var _difficulty := ""
var _plus := 0


func before_each() -> void:
	_difficulty = Settings.difficulty
	_plus = Settings.impossible_plus
	Settings.difficulty = "impossible"
	Rng.seed_run(7)
	hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("sandro"))
	hero.set_process(false)
	hero.spellbook.set_process(false)
	rules = JsonFile.load_field("res://data/balance.json", "enemy_behavior")["collision"]


func after_each() -> void:
	Settings.difficulty = _difficulty
	Settings.impossible_plus = _plus


# A still creature of a kind, after the Hero.
func _creature(raw: Dictionary) -> Creature:
	var enemy: Creature = add_child_autofree(CREATURE.instantiate())
	enemy.launch(EnemyFactory.create(raw), hero, null)
	enemy.set_process(false)
	return enemy


# A still Castle creature at a point, after the Hero.
func _enemy(at: Vector2) -> Creature:
	var enemy: Creature = add_child_autofree(CREATURE.instantiate())
	enemy.launch(EnemyFactory.create(ContentFilter.creatures("castle")[0]), hero, null)
	enemy.set_process(false)
	enemy.move_to(at)
	return enemy


func test_it_is_very_little_up_to_normal_and_rises_to_impossible() -> void:
	var by: Dictionary = rules["by_difficulty"]
	var below := 0.0
	for id: String in ["easy", "normal", "hard", "expert"]:
		Settings.difficulty = id
		assert_almost_eq(Hero.collision_factor(rules), float(by[id]), 0.0001)
		assert_between(float(by[id]), below, 1.0, "%s: no less than the difficulty below, no more than Impossible" % id)
		below = float(by[id])
		if id in ["easy", "normal"]:
			assert_lte(below, 0.3, "%s: a small share of Impossible's" % id)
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
	assert_almost_eq(lost, near.damage_dealt() * hero.defense_mult(near.attack) * float(rules["share"])
			* Hero.collision_factor(rules) * hero.crowd_factor(hero._collision), 0.0001,
			"a small share of one blow against the Hero's Defense, grown by the crowd round the Hero")
	# A blow's moment of invulnerability doesn't stop it.
	hero.take_damage(1.0)
	var after_blow := hero.hp
	hero._collide(float(rules["tick"]) + 0.01)
	assert_lt(hero.hp, after_blow)


func test_contact_is_measured_between_body_middles() -> void:
	assert_true(CreatureBehavior.rules().get("contact_from_body", false), "contact goes body to body")
	var enemy := _enemy(hero.position)
	assert_gt(enemy.body_height, 0.0)
	var spot := enemy.contact_spot(hero)
	assert_almost_eq(spot.x, hero.position.x, 0.0001, "only the height moves")
	assert_almost_eq(spot.y - enemy.body_height / 2.0, hero.position.y - hero.body_middle(), 0.0001,
			"standing there, the creature's body middle is level with the Hero's")


func test_the_heros_space_is_round_where_contact_is_measured() -> void:
	for raw: Dictionary in ContentFilter.creatures("castle"):
		var enemy := _creature(raw)
		var spot := enemy.contact_spot(hero)
		var reach := enemy.behavior._reach(enemy)
		for side: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			var out := enemy.behavior._outside_hero(enemy, spot + side * reach * 0.5)
			assert_almost_eq(out.distance_to(spot), reach, 0.01, "%s: pushed out as far as it reaches" % raw["id"])
			assert_almost_eq(enemy.behavior._outside_hero(enemy, out).distance_to(out), 0.0, 0.05, "%s: and stays there" % raw["id"])


func test_a_creature_ahead_of_a_riding_hero_is_shoved_along() -> void:
	for raw: Dictionary in ContentFilter.creatures("castle"):
		var enemy := _creature(raw)
		enemy.move_to(enemy.contact_spot(hero) + Vector2(enemy.behavior._reach(enemy), 0))
		for step in 60:
			hero.position.x += 2.0
			enemy.move_to(enemy.behavior._outside_hero(enemy, enemy.position))
		assert_lt(enemy.position.distance_to(enemy.contact_spot(hero)), enemy.behavior._reach(enemy) + 1.0,
				"%s: still against the Hero, not slid off round the side" % raw["id"])


func test_a_flyer_in_the_air_presses_as_it_stands() -> void:
	var edge := float(CreatureBehavior.rules()["hero_clearance"])
	var flyer := _enemy(hero.position)
	flyer.move_to(hero.position + Vector2(edge + flyer.radius + float(rules["margin"]) + 10.0, 0))
	flyer.set_airborne(true)
	assert_eq(hero.pressing(float(rules["margin"]), int(rules["most"])), [] as Array[Creature],
			"no further off in the air than on the ground")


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


func test_a_crowd_makes_the_pressing_harder_above_normal() -> void:
	var edge := float(JsonFile.load_field("res://data/balance.json", "enemy_behavior")["hero_clearance"])
	for i in 3:
		_enemy(hero.position + Vector2.from_angle(i * 2.0) * edge)
	var few := hero.crowd_factor(hero._collision)
	for i in 17:
		_enemy(hero.position + Vector2.from_angle(i * 0.37) * (edge + 30.0))
	var many := hero.crowd_factor(hero._collision)
	assert_gt(few, 1.0)
	assert_gt(many, few * 2.0, "twenty in the crowd are far worse than three")
	Settings.difficulty = "normal"
	assert_eq(hero.crowd_factor(hero._collision), 1.0, "Normal keeps today's small ticks")


func test_no_more_than_most_enemies_count() -> void:
	var edge := float(JsonFile.load_field("res://data/balance.json", "enemy_behavior")["hero_clearance"])
	for i in int(rules["most"]) + 6:
		_enemy(hero.position + Vector2.from_angle(i * 0.4) * edge)
	assert_eq(hero.pressing(float(rules["margin"]), int(rules["most"])).size(), int(rules["most"]))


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


func test_a_waves_blue_or_red_stack_takes_great_blows_in_full_a_bank_stack_not() -> void:
	var blow: Dictionary = CreatureBehavior.rules()["cheaty_oneshot_protection"]
	assert_false(bool(blow.get("stacks", true)), "the rules leave wave stacks out")
	for tier in ["blue", "red"]:
		var enemy := _enemy(hero.position + Vector2(300, 0))
		enemy.level = 7
		enemy.elite = EnemyFactory.stack_size(10)
		enemy.stack_tier = tier
		enemy.max_hp = 1000.0
		enemy.hp = 1000.0
		enemy.take_damage(900.0)
		assert_almost_eq(enemy.hp, 100.0, 0.001, "a %s stack takes it all, even of level 7" % tier)
	var guard := _enemy(hero.position + Vector2(300, 0))
	guard.level = 1
	guard.stack_size = 10
	guard.max_hp = 1000.0
	guard.hp = 1000.0
	guard.take_damage(900.0)
	assert_gt(guard.hp, 100.0, "a bank's stack is still guarded")
