extends GutTest
## The shots of the Hero's creatures that strike more than one enemy: the Arch
## Mage's ray, the Titan's jumping lightning and the Cyclops King's bursting
## boulder; the beams that strike at once; and the Thunderbird's lightning.

const HERO := preload("res://scenes/hero.tscn")
const CREATURE := preload("res://scenes/creature.tscn")
const LIFE := 1000000.0
const ROLL := 10
const FRAME := 1.0 / 60.0

var hero: Hero
var allies: AllyManager
var _elapsed := 0.0


func before_each() -> void:
	_elapsed = GameClock._elapsed
	GameClock._elapsed = 100.0
	Rng.seed_run(7)
	AllyAbilities.reset()
	hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("orrin"))
	hero.set_process(false)
	hero.spellbook.set_process(false)
	allies = add_child_autofree(AllyManager.new())
	allies.setup(hero, add_child_autofree(Node2D.new()))
	allies.set_process(false)
	hero.spellbook.allies = allies
	for ally in allies.all():
		allies.remove(ally.creature_id)


func after_each() -> void:
	GameClock._elapsed = _elapsed
	AllyAbilities.reset()


func _guest(id: String) -> Ally:
	var ally := allies.add_guest(EnemyAbilities.raw_of(id), hero.position)
	ally.set_process(false)
	return ally


# An enemy too tough to fall, at a place measured from the Hero.
func _enemy(at: Vector2) -> Creature:
	var enemy: Creature = add_child_autofree(CREATURE.instantiate())
	enemy.setup("pikeman", LIFE, 10.0)
	# As tall as launch() makes it.
	SpatialGrid.unregister(enemy)
	enemy.body_height = AssetDB.body_height("creature/pikeman") * enemy.sprite.scale.y
	SpatialGrid.register(enemy)
	enemy.set_process(false)
	enemy.move_to(hero.position + at)
	return enemy


# Shoots at target and lets every shot land; from the height of its middle, so
# a ray flies level, unless told how high.
func _shoot(shooter: Ally, target: Creature, frames := 400, lift := -1.0) -> void:
	var height := lift if lift >= 0.0 else ShotArt.middle_height(target, float(AllyManager.rules()["shot_height"]))
	allies.shoot(hero.position, target, _whole(shooter, target), shooter, ROLL, height)
	for i in frames:
		allies._process(FRAME)


func _whole(shooter: Ally, enemy: Creature) -> float:
	return shooter.damage_against(enemy.defense_now(), ROLL, enemy)


func _lost(enemy: Creature) -> float:
	return LIFE - enemy.hp


func test_an_arch_mages_ray_strikes_all_on_its_way_for_its_share() -> void:
	var mage := _guest("arch_mage")
	var target := _enemy(Vector2(100, 0))
	var before := _enemy(Vector2(50, 0))
	var behind := _enemy(Vector2(mage.shoot_range() - 10.0, 0))
	var aside := _enemy(Vector2(150, 60))
	var too_far := _enemy(Vector2(mage.shoot_range() + 60.0, 0))
	_shoot(mage, target)
	var share := float(AllyAbilities.entry("ray")["share"])
	assert_almost_eq(_lost(target), _whole(mage, target), 0.01, "the whole shot, once")
	assert_almost_eq(_lost(before), _whole(mage, before) * share, 0.01)
	assert_almost_eq(_lost(behind), _whole(mage, behind) * share, 0.01)
	assert_eq(_lost(aside), 0.0, "off its way")
	assert_eq(_lost(too_far), 0.0, "past its range")


func test_a_ray_strikes_those_its_drawn_line_crosses() -> void:
	# From a raised staff it goes down through the target's middle and on, at one angle.
	var mage := _guest("arch_mage")
	var lift := 60.0
	var lift_of_shots := float(AllyManager.rules()["shot_height"])
	for way: Vector2 in [Vector2(100, 0), Vector2(40, 0), Vector2(-120, 30), Vector2(20, 120), Vector2(20, -120)]:
		var target := _enemy(way)
		var line := ShotArt.ray_line(hero.position, lift, target.position, ShotArt.middle_height(target, lift_of_shots), mage.shoot_range())
		var middle := target.body_column()
		var on_line := Geometry2D.get_closest_point_to_segment((middle[0] + middle[1]) / 2.0, line[0], line[1])
		assert_almost_eq(on_line, (middle[0] + middle[1]) / 2.0, Vector2(0.1, 0.1), "through the target's middle")
		# One whose middle is on the line farther on, and one the same way over the ground but off the line.
		var up := (middle[0] + middle[1]) / 2.0 - target.position
		var far := line[0].lerp(line[1], 0.9)
		var crossed := _enemy(far - up - hero.position)
		var beside := _enemy(far - up + line[0].direction_to(line[1]).orthogonal() * 120.0 - hero.position)
		_shoot(mage, target, 400, lift)
		assert_gt(_lost(target), 0.0, str(way))
		assert_gt(_lost(crossed), 0.0, "crossed, " + str(way))
		assert_eq(_lost(beside), 0.0, "beside it, " + str(way))
		assert_eq(allies._beams.shown(), 1, "one straight beam")
		for enemy: Creature in [target, crossed, beside]:
			SpatialGrid.unregister(enemy)
		GameClock._elapsed += 1.0
		allies._process(FRAME)


func test_ultimate_precision_gives_a_ray_its_whole_damage_once() -> void:
	var mage := _guest("arch_mage")
	mage.add_buff("spell_precision", {"pierce_shots": 1.0}, 1000.0)
	var target := _enemy(Vector2(100, 0))
	var behind := _enemy(Vector2(160, 0))
	_shoot(mage, target)
	assert_almost_eq(_lost(target), _whole(mage, target), 0.01)
	assert_almost_eq(_lost(behind), _whole(mage, behind), 0.01, "whole, and not a second time")


func test_a_mages_bolt_strikes_only_its_target() -> void:
	var mage := _guest("mage")
	var target := _enemy(Vector2(100, 0))
	var behind := _enemy(Vector2(150, 0))
	_shoot(mage, target, 1)
	assert_eq(_lost(target), 0.0, "it flies")
	assert_eq(allies._beams.shown(), 0)
	_shoot(mage, target)
	assert_gt(_lost(target), 0.0)
	assert_eq(_lost(behind), 0.0)


func test_an_evil_eyes_beam_strikes_at_once_and_only_its_target() -> void:
	var eye := _guest("evil_eye")
	var target := _enemy(Vector2(200, 0))
	var before := _enemy(Vector2(100, 0))
	var behind := _enemy(Vector2(230, 0))
	_shoot(eye, target, 1)
	assert_almost_eq(_lost(target), _whole(eye, target), 0.01, "on the next frame")
	assert_eq(_lost(before) + _lost(behind), 0.0)
	assert_eq(allies._shots.size(), 0)
	assert_eq(allies._beams.shown(), 1, "its beam shows")
	GameClock._elapsed += float(JsonFile.feel("shots")["beam"]["seconds"]) + 0.01
	allies._process(FRAME)
	assert_eq(allies._beams.shown(), 0, "and fades")


func test_a_beam_whose_target_fell_goes_on_to_its_range() -> void:
	var eye := _guest("evil_eye")
	var target := _enemy(Vector2(100, 0))
	var behind := _enemy(Vector2(150, 0))
	allies.shoot(hero.position, target, 10.0, eye, ROLL, -1.0, target.position)
	allies._process(FRAME)
	assert_eq(_lost(target) + _lost(behind), 0.0, "a miss strikes nobody")
	assert_eq(allies._shots.size(), 0)
	assert_eq(allies._beams.shown(), 1)


func test_a_titans_lightning_jumps_to_the_nearest_others_once_each() -> void:
	var titan := _guest("titan")
	var data := AllyAbilities.entry("chain_shot")
	var step := float(data["radius"]) * 0.5
	var enemies: Array[Creature] = []
	for i in int(data["most"]) + 2:
		enemies.append(_enemy(Vector2(100.0 + step * i, 0)))
	_shoot(titan, enemies[0])
	assert_almost_eq(_lost(enemies[0]), _whole(titan, enemies[0]), 0.01, "never back to the first")
	for i in range(1, int(data["most"]) + 1):
		assert_almost_eq(_lost(enemies[i]), _whole(titan, enemies[i]) * float(data["share"]), 0.01, "jump %d, once" % i)
	assert_eq(_lost(enemies[-1]), 0.0, "no more than its most")


func test_a_titans_lightning_jumps_no_farther_than_its_radius() -> void:
	var titan := _guest("titan")
	var target := _enemy(Vector2(100, 0))
	var far := _enemy(Vector2(100.0 + float(AllyAbilities.entry("chain_shot")["radius"]) + 40.0, 0))
	_shoot(titan, target)
	assert_gt(_lost(target), 0.0)
	assert_eq(_lost(far), 0.0)


func test_a_cyclops_kings_boulder_bursts_and_a_cyclops_does_not() -> void:
	var data := AllyAbilities.entry("boulder_burst")
	var target := _enemy(Vector2(120, 0))
	var near := _enemy(Vector2(120, float(data["radius"]) * 0.75))
	var far := _enemy(Vector2(120, float(data["radius"]) + 50.0))
	_shoot(_guest("cyclops"), target)
	assert_gt(_lost(target), 0.0)
	assert_eq(_lost(near), 0.0, "a plain boulder")
	target.hp = LIFE
	var king := _guest("cyclops_king")
	_shoot(king, target)
	assert_almost_eq(_lost(target), _whole(king, target), 0.01)
	assert_almost_eq(_lost(near), _whole(king, near) * float(data["share"]), 0.01)
	assert_eq(_lost(far), 0.0)


func test_the_enemys_own_shooters_have_none_of_it() -> void:
	for id: String in ["arch_mage", "titan", "cyclops_king"]:
		for ability: String in ["ray", "chain_shot", "boulder_burst"]:
			assert_does_not_have(EnemyAbilities.of(id), ability, id)
	assert_true(EnemyAbilities.entry("ray").is_empty())


func test_with_no_beam_shooters_the_rays_fly_again() -> void:
	var rules := AllyManager.rules()
	var kept: Array = rules["beam_shooters"]
	rules["beam_shooters"] = []
	var eye := _guest("evil_eye")
	var target := _enemy(Vector2(200, 0))
	_shoot(eye, target, 1)
	assert_eq(_lost(target), 0.0, "still on its way")
	assert_eq(allies._beams.shown(), 0)
	rules["beam_shooters"] = kept


# One blow of a Thunderbird's at the first of enemies, with its lightning or without.
func _blow(bird: Ally, enemies: Array[Creature], lightning: bool) -> void:
	# The attack whose roll gives what is asked for.
	for i in 1000:
		bird._attacks = i
		if AllyAbilities.calls_lightning(bird.creature_id, bird._chance) == lightning:
			break
	var damage := bird._strike_damage(enemies[0], ROLL, 0.0, 1.0)
	bird._pending_blow = {"enemy": enemies[0], "serial": enemies[0].serial, "damage": damage, "roll": ROLL, "hexes": 0.0,
			"lucky": 1.0, "lightning": AllyAbilities.calls_lightning(bird.creature_id, bird._chance)}
	bird._land_blow()


func test_a_thunderbirds_lightning_strikes_the_nearest_other_and_not_its_target() -> void:
	var bird := _guest("thunderbird")
	var data := AllyAbilities.entry("lightning")
	var enemies: Array[Creature] = [_enemy(Vector2(20, 0))]
	for i in int(data["most"]) + 1:
		enemies.append(_enemy(Vector2(20.0 + float(data["radius"]) * (0.4 + 0.1 * i), 0)))
	var far := _enemy(Vector2(20, float(data["radius"]) + 60.0))
	_blow(bird, enemies, true)
	assert_almost_eq(_lost(enemies[0]), _whole(bird, enemies[0]), 0.01, "a plain hit")
	for i in range(1, int(data["most"]) + 1):
		assert_almost_eq(_lost(enemies[i]), _whole(bird, enemies[i]) * float(data["share"]), 0.01, "the bolt")
	assert_eq(_lost(enemies[-1]), 0.0, "no more than its most")
	assert_eq(_lost(far), 0.0)


func test_a_thunderbirds_lightning_strikes_a_lone_target() -> void:
	var bird := _guest("thunderbird")
	var data := AllyAbilities.entry("lightning")
	var enemies: Array[Creature] = [_enemy(Vector2(20, 0)), _enemy(Vector2(20, float(data["radius"]) + 60.0))]
	_blow(bird, enemies, true)
	assert_almost_eq(_lost(enemies[0]), _whole(bird, enemies[0]) * (1.0 + float(data["share"])), 0.01)
	assert_eq(_lost(enemies[1]), 0.0)


func test_a_blow_without_lightning_strikes_one() -> void:
	var bird := _guest("thunderbird")
	var enemies: Array[Creature] = [_enemy(Vector2(20, 0)), _enemy(Vector2(50, 0))]
	_blow(bird, enemies, false)
	assert_almost_eq(_lost(enemies[0]), _whole(bird, enemies[0]), 0.01)
	assert_eq(_lost(enemies[1]), 0.0)


func test_a_roc_calls_no_lightning() -> void:
	assert_false(AllyAbilities.calls_lightning("roc", func(_ability: String) -> float: return 0.0))
	assert_true(AllyAbilities.calls_lightning("thunderbird", func(_ability: String) -> float: return 0.0))


func test_a_master_gremlin_shoots_faster_than_the_other_shooters() -> void:
	var rules := AllyManager.rules()
	var gremlin := _guest("master_gremlin")
	assert_eq(gremlin.attack_interval(), float(rules["shoot_intervals"]["master_gremlin"]))
	assert_lt(gremlin.attack_interval(), float(rules["shoot_interval"]))
	assert_eq(_guest("mage").attack_interval(), float(rules["shoot_interval"]))
	assert_eq(_guest("pikeman").attack_interval(), float(rules["attack_interval"]))
	# Its shooting is over before the next one starts.
	gremlin._attack(_enemy(Vector2(100, 0)), false)
	assert_eq(gremlin.sprite.current_group(), "shoot")
	var seconds := gremlin.sprite.group_seconds(gremlin.sprite.current_animation()) / gremlin.sprite._pace
	assert_lt(seconds, gremlin.attack_interval() + 0.001)


func _pick(shooter: Ally, enemies: Array[Creature]) -> Creature:
	return AllyTargeting.pick(shooter, enemies, shooter.position, shooter.shoot_range(), true)


func test_an_arch_mage_picks_the_line_with_more_enemies() -> void:
	var mage := _guest("arch_mage")
	mage.position = hero.position
	var alone := _enemy(Vector2(140, 0))
	var first := _enemy(Vector2(0, 150))
	for i in 3:
		_enemy(Vector2(0, 180.0 + 20.0 * i))
	var both: Array[Creature] = [alone, first]
	assert_eq(_pick(mage, both), first)
	assert_eq(AllyTargeting.pick(mage, both, mage.position, mage.shoot_range()), alone, "not when it only walks")
	assert_eq(_pick(_guest("mage"), both), alone, "a Mage takes the nearer")


func test_an_enemy_at_the_hero_comes_before_a_better_line() -> void:
	var mage := _guest("arch_mage")
	mage.position = hero.position + Vector2(0, -60)
	var at_hero := _enemy(Vector2(-50, 0))
	var first := _enemy(Vector2(130, -60))
	for i in 12:
		_enemy(Vector2(150.0 + 10.0 * i, -60))
	assert_eq(_pick(mage, [first, at_hero] as Array[Creature]), at_hero)
	var pulls: Dictionary = AllyManager.rules()["beam_aim"]
	var most := maxf(float(pulls["line_pull"]) * int(pulls["line_most"]), float(pulls["waste_pull"]))
	assert_lt(most, float(AllyManager.rules()["defend"]["held_first"]), "a stopped enemy comes first too")
	assert_lt(most, float(AllyManager.rules()["bank_pull"]["pull"]))


func test_an_arch_mage_picks_anew_for_every_shot() -> void:
	var mage := _guest("arch_mage")
	mage.position = hero.position
	var alone := _enemy(Vector2(140, 0))
	var first := _enemy(Vector2(0, 150))
	for i in 3:
		_enemy(Vector2(0, 180.0 + 20.0 * i))
	mage.target = alone
	mage._fight()
	assert_eq(mage.target, first)


func test_an_evil_eye_prefers_an_enemy_that_can_take_the_shot() -> void:
	var eye := _guest("evil_eye")
	eye.position = hero.position
	var weak := _enemy(Vector2(150, 0))
	var strong := _enemy(Vector2(-150, 0))
	weak.hp = eye.expected_blow(weak) * 0.2
	assert_eq(_pick(eye, [weak, strong] as Array[Creature]), strong)
	assert_eq(_pick(eye, [strong, weak] as Array[Creature]), strong, "whichever comes first")


func test_an_evil_eye_finishes_what_it_shot_at() -> void:
	var eye := _guest("evil_eye")
	eye.position = hero.position
	var hurt := _enemy(Vector2(150, 0))
	var whole := _enemy(Vector2(-150, 0))
	hurt.hp = eye.expected_blow(hurt) * 0.2
	hurt.serial = 1
	whole.serial = 2
	eye.target = hurt
	eye._shot_serial = hurt.serial
	eye._fight()
	assert_eq(eye.target, hurt, "though another could take the whole shot")
	eye._shot_serial = 0
	eye._next_attack = 0.0
	eye._fight()
	assert_eq(eye.target, whole, "one it has not shot at yet it may leave")
