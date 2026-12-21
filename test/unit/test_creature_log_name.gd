extends GutTest
## Creature.log_name: what the run log calls an enemy, its id and its kind, so
## exported runs tell damage dealers from fodder.

const CREATURE := preload("res://scenes/creature.tscn")


# A still creature with those stats.
func _enemy(stats: Dictionary) -> Creature:
	var enemy: Creature = add_child_autofree(CREATURE.instantiate())
	enemy.launch(stats, null, null)
	enemy.set_process(false)
	return enemy


# One of Castle's creatures.
func _raw(index := 0) -> Dictionary:
	return ContentFilter.creatures("castle")[index]


func test_a_plain_creature_is_its_id() -> void:
	var enemy := _enemy(EnemyFactory.create(_raw()))
	assert_eq(enemy.log_name(), enemy.creature_id)


func test_bosses_and_mini_bosses_say_so() -> void:
	var enemy := _enemy(EnemyFactory.create(_raw()))
	enemy.elite = "boss"
	assert_eq(enemy.log_name(), enemy.creature_id + "/boss")
	enemy.elite = "mini_boss"
	assert_eq(enemy.log_name(), enemy.creature_id + "/mini_boss")


# As the game makes them: EnemyFactory sets the boss flag for every elite, and a
# bank sets it for its guards.
func test_made_mini_bosses_and_bank_guards_are_not_called_bosses() -> void:
	var boss := _enemy(EnemyFactory.create(_raw(), "boss"))
	assert_eq(boss.log_name(), boss.creature_id + "/boss")
	var mini := _enemy(EnemyFactory.create(_raw(), "mini_boss"))
	assert_eq(mini.life_rule, "elite", "and knows what set its Hit Points")
	assert_true(mini.is_boss, "a mini-boss is kept out like a boss")
	assert_eq(mini.log_name(), mini.creature_id + "/mini_boss")
	var guard := _enemy(EnemyFactory.create_guard(_raw(), 5, 1.2))
	assert_eq(guard.log_name(), guard.creature_id + "/guard")


func test_a_waves_stack_names_its_tier_and_a_banks_guard_is_a_guard() -> void:
	var stats := EnemyFactory.create_stack(_raw(), "red", 20, _raw(6))
	assert_false(stats.is_empty(), "a red stack is made")
	var red := _enemy(stats)
	assert_eq(red.log_name(), red.creature_id + "/red")
	var guard := _enemy(EnemyFactory.create(_raw()))
	guard.make_stack(10)
	assert_eq(guard.log_name(), guard.creature_id + "/guard")


func test_a_pooled_creature_forgets_its_stack() -> void:
	var enemy := _enemy(EnemyFactory.create_stack(_raw(), "blue", 5, _raw(6)))
	assert_eq(enemy.log_name(), enemy.creature_id + "/blue")
	enemy.launch(EnemyFactory.create(_raw(1)), null, null)
	assert_eq(enemy.log_name(), enemy.creature_id)
