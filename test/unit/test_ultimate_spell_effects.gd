extends GutTest
## What Ultimate spells do over time in the world: waves over the ground, a ray
## sweeping a cone, flames flying off, a wall that throws back, stacks that
## strike faster and shoot through enemies.

const HERO := preload("res://scenes/hero.tscn")
const CREATURE := preload("res://scenes/creature.tscn")
const TOWNS: Array[String] = ["castle", "tower", "rampart", "necropolis"]
const FRAME := 0.05

var hero: Hero
var allies: AllyManager
var _elapsed := 0.0


func before_each() -> void:
	_elapsed = GameClock._elapsed
	GameClock._elapsed = 100.0
	Rng.seed_run(7)
	for town in TOWNS:
		SaveData.reset_town(town)
		SaveData.add_building(town, TownRules.GRAIL, {})
	hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("sandro"))
	hero.set_process(false)
	hero.spellbook.set_process(false)
	hero.position = Vector2(4000, 4000)
	allies = add_child_autofree(AllyManager.new())
	allies.setup(hero, add_child_autofree(Node2D.new()))
	allies.set_process(false)
	for ally in allies.all():
		allies.remove(ally.creature_id)
	hero.spellbook.allies = allies


func after_each() -> void:
	GameClock._elapsed = _elapsed
	for town in TOWNS:
		SaveData.reset_town(town)


# The Hero knows the spell at that level.
func _learn(id: String, level := 4) -> SpellBase:
	hero.spellbook.acquire(id)
	for i in level - 1:
		hero.spellbook.level_up(id)
	return hero.spellbook.get_spell(id)


# A tough creature standing that far from the Hero.
func _enemy(away: Vector2, id := "pikeman") -> Creature:
	var enemy: Creature = add_child_autofree(CREATURE.instantiate())
	enemy.launch(EnemyFactory.create(EnemyAbilities.raw_of(id)), hero, null)
	enemy.set_process(false)
	enemy.speed = 0.0
	enemy.max_hp = 1e6
	enemy.hp = 1e6
	enemy.move_to(hero.position + away)
	return enemy


# Lets the spell work on for that long.
func _go_on(spell: SpellBase, seconds: float) -> void:
	for i in roundi(seconds / FRAME):
		GameClock._elapsed += FRAME
		spell.update(FRAME)


func _hurt(enemy: Creature) -> bool:
	return enemy.hp < enemy.max_hp


func test_ultimate_death_ripple_runs_out_and_strikes_each_enemy_once() -> void:
	var spell := _learn("death_ripple")
	var near := _enemy(Vector2(50, 0))
	var far := _enemy(Vector2(0, spell.stat("area") - 10.0))
	assert_true(spell.fire())
	_go_on(spell, 0.3)
	assert_true(_hurt(near))
	assert_false(_hurt(far), "the wave isn't there yet")
	var left := near.hp
	_go_on(spell, spell.stat("radiate"))
	assert_true(_hurt(far))
	assert_eq(near.hp, left, "struck once")
	assert_eq(spell._waves.size(), 0, "the wave is gone")


func test_ultimate_destroy_undead_is_a_constant_aura_for_the_undead_only() -> void:
	var spell := _learn("destroy_undead")
	var undead := _enemy(Vector2(60, 0), "zombie")
	var living := _enemy(Vector2(0, 60))
	assert_true(spell.fire())
	_go_on(spell, 1.5)
	var once := undead.hp
	assert_true(_hurt(undead))
	assert_true(spell.holds_back(), "one cast lasts")
	_go_on(spell, spell.stat("constant"))
	assert_lt(undead.hp, once, "struck again without another cast")
	assert_false(_hurt(living))
	# It follows the Hero.
	var other := _enemy(Vector2(900, 0), "zombie")
	hero.position += Vector2(860, 0)
	_go_on(spell, spell.stat("constant") + spell.stat("radiate"))
	assert_true(_hurt(other))
	spell.clear()
	assert_false(spell.holds_back())


func test_ultimate_disrupting_ray_sweeps_its_cone_one_side_to_the_other() -> void:
	var spell := _learn("disrupting_ray")
	var middle := _enemy(Vector2(100, 0))
	middle.hp = 2e6
	middle.max_hp = 2e6
	var half := deg_to_rad(spell.stat("sweep")) / 2.0
	var first := _enemy(Vector2.from_angle(-half * 0.8) * 100.0)
	var last := _enemy(Vector2.from_angle(half * 0.8) * 100.0)
	var outside := _enemy(Vector2.from_angle(half + 0.6) * 100.0)
	var defense := middle.defense_now()
	assert_true(spell.fire())
	_go_on(spell, spell.stat("sweep_seconds") / 4.0)
	assert_lt(first.defense_now(), defense)
	assert_eq(last.defense_now(), defense, "not there yet")
	_go_on(spell, spell.stat("sweep_seconds"))
	for enemy: Creature in [first, middle, last]:
		assert_almost_eq(enemy.defense_now(), defense - spell.stat("effect"), 0.001, "once each")
	assert_eq(outside.defense_now(), defense)
	assert_false(spell.is_busy())


func test_ultimate_inferno_blasts_the_same_spot_twice() -> void:
	var spell := _learn("inferno")
	var enemy := _enemy(Vector2(120, 0))
	assert_true(spell.fire())
	_go_on(spell, spell.stat("delay") + FRAME)
	var once := enemy.max_hp - enemy.hp
	assert_gt(once, 0.0)
	_go_on(spell, spell.stat("repeat_delay") + FRAME)
	assert_almost_eq(enemy.max_hp - enemy.hp, once * 2.0, 0.5)
	_go_on(spell, 3.0)
	assert_almost_eq(enemy.max_hp - enemy.hp, once * 2.0, 0.5, "and no more")


func test_fire_shields_flames_fly_on_when_it_is_cast_again_at_once() -> void:
	var spell := _learn("fire_shield")
	_enemy(Vector2(60, 0))
	assert_true(spell.fire())
	_go_on(spell, spell.stat("duration") + FRAME)
	assert_eq(spell._flying.size(), 4)
	assert_true(spell.fire())
	assert_eq(spell._flying.size(), 4, "a new cast leaves them flying")
	var far := _enemy((spell._flying[0]["direction"] as Vector2) * (spell.stat("area") + 100.0))
	_go_on(spell, 0.6)
	assert_true(_hurt(far), "through the enemies in their way")
	assert_eq(spell._flying.size(), 0)


func test_force_field_stands_on_both_sides_from_expert() -> void:
	var spell := _learn("force_field", 3)
	_enemy(Vector2(140, 0))
	assert_true(spell.fire())
	var spots: Array = spell._groups[0]["spots"]
	assert_eq(spots.size(), 6)
	assert_eq(spots.filter(func(spot: Vector2) -> bool: return spot.x > hero.position.x).size(), 3)
	assert_eq(spots.filter(func(spot: Vector2) -> bool: return spot.x < hero.position.x).size(), 3)


func test_ultimate_force_field_throws_back_in_a_slide() -> void:
	var spell := _learn("force_field")
	var enemy := _enemy(Vector2(140, 0))
	assert_true(spell.fire())
	enemy.move_to((spell._groups[0]["spots"] as Array)[1])
	var from := enemy.position
	spell.update(FRAME)
	assert_true(enemy.is_thrown())
	assert_eq(enemy.position, from, "not set down there at once")
	enemy._slide(spell.stat("throw_seconds") / 2.0)
	var halfway := enemy.position.distance_to(from)
	assert_gt(halfway, 0.0)
	enemy._slide(spell.stat("throw_seconds"))
	assert_false(enemy.is_thrown())
	assert_gt(enemy.position.distance_to(from), halfway)
	assert_gte(enemy.position.distance_to(from), spell.stat("throw"))


func test_ultimate_forgetfulness_is_for_good_and_goes_on_to_others() -> void:
	var spell := _learn("forgetfulness")
	var archer := _enemy(Vector2(100, 0), "archer")
	assert_true(spell.fire())
	assert_eq(archer.shot_mult(), 0.0)
	GameClock._elapsed += 600.0
	assert_eq(archer.shot_mult(), 0.0)
	assert_false(spell.has_target(), "nobody left who can shoot")
	_enemy(Vector2(0, 100), "archer")
	assert_true(spell.has_target())


func test_ultimate_slayer_is_against_every_level_7_creature() -> void:
	assert_eq(allies.add("skeleton"), "")
	var stack := allies.army_ally("skeleton")
	stack.set_process(false)
	var spell := _learn("slayer")
	assert_true(spell.fire())
	var giant := _enemy(Vector2(90, 0), "ghost_dragon")
	var small := _enemy(Vector2(0, 90))
	for level_7: String in ["archangel", "bone_dragon"]:
		assert_almost_eq(stack.added_against(_enemy(Vector2(0, -90), level_7), "attack"), 8.0, 0.001, level_7)
	assert_almost_eq(stack.added_against(giant, "damage"), 8.0, 0.001)
	assert_eq(stack.added_against(small, "attack"), 0.0)
	assert_gt(stack.damage_against(0.0, 2, giant), stack.damage_against(0.0, 2, small) * 4.0)
	GameClock._elapsed += spell.stat("duration") + 0.1
	assert_eq(stack.added_against(giant, "damage"), 0.0)


func test_ultimate_bloodlust_and_frenzy_quicken_the_blows() -> void:
	assert_eq(allies.add("skeleton"), "")
	var stack := allies.army_ally("skeleton")
	stack.set_process(false)
	assert_eq(stack.attack_pace(), 1.0)
	for id: String in ["bloodlust", "frenzy"]:
		var spell := _learn(id)
		assert_true(spell.fire(), id)
		assert_almost_eq(stack.attack_pace(), 1.5, 0.001, id)
		hero.spellbook.remove(id)
		assert_eq(stack.attack_pace(), 1.0, id)


func test_ultimate_precisions_shots_fly_on_through_enemies() -> void:
	assert_eq(allies.add("lich"), "")
	var lich := allies.army_ally("lich")
	lich.set_process(false)
	lich.position = hero.position
	var target := _enemy(Vector2(100, 0))
	var behind := _enemy(Vector2(170, 0))
	var aside := _enemy(Vector2(170, 90))
	_learn("precision")
	for pierces: bool in [false, true]:
		if pierces:
			assert_true(hero.spellbook.get_spell("precision").fire())
		allies._shots.clear()
		target.hp = target.max_hp
		allies.shoot(lich.position, target, 10.0, lich, 10)
		for i in 60:
			allies._process(FRAME)
		assert_true(_hurt(target))
		assert_eq(_hurt(behind), pierces)
		assert_false(_hurt(aside))
		assert_eq(allies._shots.size(), 0, "the shot ends with its range")


func test_fire_wall_rises_burns_and_dies_down() -> void:
	if not AssetDB.has_texture("spell/fire_wall/rise"):
		pending("needs the spell's art imported")
		return
	var spell := _learn("fire_wall", 1)
	_enemy(Vector2(100, 0))
	assert_true(spell.fire())
	var looks: Array[String] = []
	while spell.is_busy():
		if looks.is_empty() or looks[-1] != spell._groups[0]["look"]:
			looks.append(spell._groups[0]["look"])
		_go_on(spell, FRAME)
	assert_eq(looks, ["rise", "effect", "end"] as Array[String])


func test_titans_bolt_fades_out() -> void:
	if not AssetDB.has_texture("spell/titans_lightning_bolt/effect"):
		pending("needs the spell's art imported")
		return
	var bolt := hero.spellbook.impact("spell/titans_lightning_bolt/effect", hero.position, null, 0.6)
	GameClock._elapsed += 0.3
	hero.spellbook.update_effects()
	assert_almost_eq(bolt.modulate.a, 0.5, 0.01)
	var showing := hero.spellbook.effects_in_use()
	GameClock._elapsed += 0.4
	hero.spellbook.update_effects()
	assert_eq(hero.spellbook.effects_in_use(), showing - 1)
