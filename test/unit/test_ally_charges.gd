extends GutTest
## Blows that reach past the enemy struck: a Dragon's breath along a line, and a
## jousting charge that rides on through those behind. And what becomes of blows
## and shots begun or still to follow, and of a stack given up for a while.

const HERO := preload("res://scenes/hero.tscn")
const CREATURE := preload("res://scenes/creature.tscn")

var hero: Hero
var allies: AllyManager
var _elapsed := 0.0


func before_each() -> void:
	_elapsed = GameClock._elapsed
	GameClock._elapsed = 100.0
	Rng.seed_run(7)
	hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("orrin"))
	hero.set_process(false)
	hero.spellbook.set_process(false)
	allies = add_child_autofree(AllyManager.new())
	allies.setup(hero, add_child_autofree(Node2D.new()))
	allies.set_process(false)
	for ally in allies.all():
		allies.remove(ally.creature_id)


func after_each() -> void:
	GameClock._elapsed = _elapsed


# A creature of Castle's after the Hero, too tough to fall, at a place measured
# from them.
func _enemy(id: String, at: Vector2) -> Creature:
	var raw: Dictionary = ContentFilter.creatures("castle").filter(
			func(each: Dictionary) -> bool: return each["id"] == id)[0]
	var enemy: Creature = add_child_autofree(CREATURE.instantiate())
	enemy.launch(EnemyFactory.create(raw), hero, null)
	enemy.set_process(false)
	enemy.max_hp = 1000000.0
	enemy.hp = enemy.max_hp
	enemy.move_to(hero.position + at)
	return enemy


# A stack of the Hero's beside them, standing still until the test moves it.
func _stack(id: String) -> Ally:
	assert_eq(allies.add(id), "")
	var stack := allies.army_ally(id)
	stack.set_process(false)
	stack.position = hero.position + Vector2(0, 60)
	return stack


# A Champion beside the Hero that has charged its whole Speed, its blow at
# enemy landed.
func _charged_champion(enemy: Creature) -> Ally:
	assert_eq(allies.add("champion"), "")
	var champion := allies.army_ally("champion")
	champion.set_process(false)
	champion.position = hero.position + Vector2(0, 60)
	champion.movement.travelled = 10000.0
	champion._attack(enemy, false)
	champion._land_blow()
	return champion


# Rides a ram to its end.
func _ride(champion: Ally) -> void:
	var steps := 0
	while not champion._ram.is_empty() and steps < 200:
		champion._ride_through(0.02)
		steps += 1


func test_breath_strikes_everyone_in_its_line() -> void:
	var data := AllyAbilities.entry("breath")
	var reach := float(data["reach"])
	var first := _enemy("swordsman", Vector2(200, 0))
	var behind := _enemy("swordsman", Vector2(200 + reach * 0.4, 0))
	var further := _enemy("swordsman", Vector2(200 + reach * 0.9, 4))
	var beyond := _enemy("swordsman", Vector2(200 + reach + 60, 0))
	var beside := _enemy("swordsman", Vector2(200 + reach * 0.5, float(data.get("width", 0.0)) + 60))
	var struck := AllyAbilities.also_struck("red_dragon", hero.position + Vector2(160, 0), first)
	assert_true(behind in struck and further in struck, "both on the breath's way")
	assert_false(first in struck or beyond in struck or beside in struck, "not the one struck, nor those out of its way")
	assert_true(AllyAbilities.also_struck("swordsman", hero.position + Vector2(160, 0), first).is_empty())


func test_a_long_charge_rides_on_through_those_behind() -> void:
	var ram: Dictionary = AllyAbilities.entry("jousting")["ram"]
	var first := _enemy("swordsman", Vector2(30, 60))
	var second := _enemy("swordsman", Vector2(70, 60))
	var third := _enemy("swordsman", Vector2(110, 62))
	var aside := _enemy("swordsman", Vector2(70, 160))
	var champion := _charged_champion(first)
	var was := champion.position
	assert_false(champion._ram.is_empty(), "the charge carries on")
	_ride(champion)
	assert_lt(second.hp, second.max_hp, "the one behind is ridden down")
	assert_lt(third.hp, third.max_hp, "and the next")
	assert_eq(aside.hp, aside.max_hp, "not one off its way")
	var hexes := minf(float(champion.raw["speed"]), 10000.0)
	assert_almost_eq(champion.position.x - was.x, hexes * float(ram["pixels_per_hex"]), 1.0, "as far as it charged")
	assert_almost_eq(first.max_hp - first.hp, (second.max_hp - second.hp) / float(ram["share"]), 0.01,
			"those ridden down take the ram's share of the blow")
	assert_eq(champion.movement.travelled, 0.0, "the next charge starts anew")


func test_a_stack_given_up_shows_again_when_it_grows() -> void:
	var stack := _stack("pikeman")
	stack.add_buff("spell_sacrifice", {"raised": -float(stack.own_count())}, 10.0)
	stack._process(0.01)
	assert_almost_eq(stack.modulate.a, float(JsonFile.feel("ally_marker")["given_up_alpha"]), 0.001, "faint while given up")
	allies.add_creatures(1, 5.0)
	stack._process(0.01)
	assert_eq(stack.count(), 5)
	assert_eq(stack.modulate.a, 1.0)


func test_a_stack_given_up_rides_no_further() -> void:
	var first := _enemy("swordsman", Vector2(30, 60))
	var second := _enemy("swordsman", Vector2(90, 60))
	var champion := _charged_champion(first)
	assert_false(champion._ram.is_empty(), "the charge carries on")
	champion.add_buff("spell_sacrifice", {"raised": -float(champion.own_count())}, 10.0)
	for i in 20:
		champion._process(0.02)
	assert_true(champion._ram.is_empty(), "nobody is left to ride on")
	assert_eq(second.hp, second.max_hp, "the one behind is unhurt")


func test_a_blow_begun_is_lost_when_the_stack_is_held() -> void:
	var stack := _stack("pikeman")
	var enemy := _enemy("swordsman", Vector2(30, 60))
	stack._pending_blow = {"enemy": enemy, "serial": enemy.serial, "damage": 50.0, "roll": 1, "hexes": 0.0, "lucky": 1.0}
	stack._follow_ups.append({"at": 0.0, "enemy": enemy, "serial": enemy.serial, "double": false, "gap": 0.0})
	stack.afflict("hold", {"held": 1.0}, 2.0, "Paralyzed")
	stack._process(0.01)
	enemy.move_to(hero.position + Vector2(2000, 0))
	GameClock._elapsed += 3.0
	assert_false(stack.is_held())
	for i in 3:
		stack._process(0.01)
		stack._land_blow()
	assert_eq(enemy.hp, enemy.max_hp, "not struck from afar once the hold is over")


func test_what_is_begun_passes_by_a_newcomer_in_its_enemys_place() -> void:
	var enemy := _enemy("swordsman", Vector2(200, 60))
	var pikeman := _stack("pikeman")
	pikeman._attack(enemy, false)
	assert_false(pikeman._pending_blow.is_empty())
	pikeman._follow_ups.append({"at": 0.0, "enemy": enemy, "serial": enemy.serial, "double": false, "gap": 0.0})
	var archer := _stack("archer")
	archer._attack(enemy, false)
	assert_eq(archer.shots_waiting(), 1)
	# The enemy vanished, and its node is another creature now.
	enemy.serial += 1
	pikeman._land_blow()
	pikeman._follow_ups[0]["at"] = 0.0
	pikeman._strike_follow_ups()
	assert_true(pikeman._pending_blow.is_empty(), "nothing follows at the newcomer")
	archer._release_shots()
	assert_true(allies._shots[0]["lost"], "the shot flies on past it")
	assert_eq(enemy.hp, enemy.max_hp)


func test_strikes_due_together_land_one_after_the_other() -> void:
	var stack := _stack("pikeman")
	var enemy := _enemy("swordsman", Vector2(30, 60))
	var gap := MoraleLuck.rules()["extra_strike_gap"] as float
	for i in 2:
		stack._follow_ups.append({"at": 0.0, "enemy": enemy, "serial": enemy.serial, "double": false, "gap": gap,
				"or_another": true})
	stack._strike_follow_ups()
	assert_eq(stack.follow_ups_waiting(), 1, "the other waits")
	stack._land_blow()
	var hp := enemy.hp
	assert_lt(hp, enemy.max_hp)
	stack._strike_follow_ups()
	assert_true(stack._pending_blow.is_empty(), "its gap after the first landed")
	GameClock._elapsed += gap + 0.01
	stack._strike_follow_ups()
	stack._land_blow()
	assert_lt(enemy.hp, hp)
	assert_eq(stack.follow_ups_waiting(), 0)


func test_an_extra_strike_reaches_no_further_than_the_blow() -> void:
	var stack := _stack("pikeman")
	var enemy := _enemy("swordsman", stack.position + Vector2(200, 0))
	stack._follow_ups.append({"at": 0.0, "enemy": enemy, "serial": enemy.serial, "double": false, "gap": 0.0,
			"or_another": true})
	stack._strike_follow_ups()
	assert_true(stack._pending_blow.is_empty(), "its charge went on past it")
	assert_eq(stack.follow_ups_waiting(), 0)


func test_strikes_there_was_no_time_for_land_with_the_next_attack() -> void:
	var stack := _stack("pikeman")
	var enemy := _enemy("swordsman", Vector2(4, 60))
	for i in 4:
		stack._follow_ups.append({"at": GameClock.now() + 1.0, "enemy": enemy, "serial": enemy.serial, "double": false,
				"gap": 1.0})
	stack._next_attack = INF
	stack._fight()
	assert_eq(stack.follow_ups_waiting(), 4, "not yet")
	stack._next_attack = 0.0
	var before := stack._attacks
	stack._fight()
	assert_eq(stack.follow_ups_waiting(), 0, "they don't pile up")
	assert_eq(stack._attacks - before, 5, "each struck, and the attack itself")


func test_a_shooter_given_up_follows_the_hero() -> void:
	var stack := _stack("archer")
	var enemy := _enemy("swordsman", Vector2(200, 60))
	stack._attack(enemy, false)
	stack._follow_ups.append({"at": INF, "enemy": enemy, "serial": enemy.serial, "double": false, "gap": 0.0})
	assert_true(stack.holds_for_shots())
	stack.add_buff("spell_sacrifice", {"raised": -float(stack.own_count())}, 10.0)
	hero.position += Vector2(-300, 0)
	var was := stack.position
	for i in 5:
		stack._process(0.05)
	assert_false(stack.holds_for_shots())
	assert_lt(stack.position.x, was.x, "it doesn't stand waiting for a shot")


func test_a_short_charge_does_not() -> void:
	var first := _enemy("swordsman", Vector2(30, 60))
	assert_eq(allies.add("champion"), "")
	var champion := allies.army_ally("champion")
	champion.set_process(false)
	champion.position = hero.position + Vector2(0, 60)
	champion.movement.travelled = 0.0
	champion._attack(first, false)
	champion._land_blow()
	assert_true(champion._ram.is_empty())


func test_pikes_stop_a_charge() -> void:
	var first := _enemy("swordsman", Vector2(30, 60))
	var pikeman := _enemy("pikeman", Vector2(70, 60))
	var behind := _enemy("swordsman", Vector2(120, 60))
	var champion := _charged_champion(first)
	_ride(champion)
	assert_lt(pikeman.hp, pikeman.max_hp, "the Pikeman is struck")
	assert_eq(behind.hp, behind.max_hp, "and the charge ends there")
	var other := _charged_champion_at(pikeman)
	assert_true(other._ram.is_empty(), "a blow at a Pikeman starts none")


# The Champion again, charged, its blow at enemy landed.
func _charged_champion_at(enemy: Creature) -> Ally:
	var champion := allies.army_ally("champion")
	champion._ram = {}
	champion.movement.travelled = 10000.0
	champion._attack(enemy, false)
	champion._land_blow()
	return champion


func test_between_blows_it_takes_a_run_up_for_its_next_charge() -> void:
	var ram: Dictionary = AllyAbilities.entry("jousting")["ram"]
	if not ram.get("run_up", false):
		pass_test("the run-up is switched off")
		return
	var foe := _enemy("swordsman", Vector2(200, 0))
	assert_eq(allies.add("champion"), "")
	var champion := allies.army_ally("champion")
	champion.set_process(false)
	champion.position = foe.position + Vector2(-(champion.radius + foe.radius), 0)
	champion.movement.travelled = 0.0
	champion._next_attack = GameClock.now()
	assert_true(champion.movement.charge_short())
	champion._fight()
	assert_eq(champion._attacks, 0, "no blow without a charge behind it")
	var steps := 0
	while champion.movement.charge_short() and steps < 400:
		champion.movement.hunt(0.02)
		steps += 1
	assert_false(champion.movement.charge_short(), "it rides until it has one")
	assert_gt(champion.position.distance_to(foe.position), champion.radius + foe.radius + 20.0, "away from its enemy")
	champion.movement.hunt(0.02)
	assert_eq(champion.target, foe, "then it goes for its enemy again")
	champion.position = foe.position + Vector2(-(champion.radius + foe.radius), 0)
	champion._fight()
	assert_eq(champion._attacks, 1, "and strikes")


func test_walled_in_it_strikes_without_a_charge() -> void:
	var ram: Dictionary = AllyAbilities.entry("jousting")["ram"]
	var foe := _enemy("swordsman", Vector2(200, 0))
	assert_eq(allies.add("champion"), "")
	var champion := allies.army_ally("champion")
	champion.set_process(false)
	champion.position = foe.position + Vector2(-(champion.radius + foe.radius), 0)
	champion.movement.travelled = 0.0
	champion._next_attack = GameClock.now() - float(ram.get("run_up_patience", 0.0)) - 0.1
	champion._fight()
	assert_eq(champion._attacks, 1)
