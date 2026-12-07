extends GutTest
## A creature killed while its picture is lifted (mid-leap from an ambush, or
## hopping a mountain or wall) falls to the ground; a flyer struck down in the air
## stays as drawn; one taken from the pool again starts on the ground.

const CREATURE := preload("res://scenes/creature.tscn")


# A still Castle creature that flies, or one that doesn't.
func _enemy(flying: bool) -> Creature:
	var raw: Dictionary = ContentFilter.creatures("castle").filter(func(creature: Dictionary) -> bool:
		return ("flying" in creature.get("flags", [])) == flying)[0]
	var enemy: Creature = add_child_autofree(CREATURE.instantiate())
	enemy.launch(EnemyFactory.create(raw), null, null)
	enemy.set_process(false)
	return enemy


func test_one_killed_mid_leap_falls_to_the_ground() -> void:
	var enemy := _enemy(false)
	enemy.sprite.position.y = -20.0
	enemy.z_index = 1
	enemy.take_damage(enemy.hp, true)
	assert_false(enemy.is_alive())
	assert_eq(enemy.sprite.position.y, 0.0, "on the ground")
	assert_eq(enemy.z_index, 0, "among the others again")


func test_a_flyer_struck_down_in_the_air_stays_up() -> void:
	var enemy := _enemy(true)
	enemy.set_airborne(true)
	enemy.sprite.position.y = -26.0
	enemy.take_damage(enemy.hp, true)
	assert_eq(enemy.sprite.position.y, -26.0)


func test_one_taken_again_starts_on_the_ground() -> void:
	var enemy := _enemy(false)
	enemy.sprite.position.y = -12.0
	enemy.setup(enemy.creature_id, 10.0, 10.0)
	assert_eq(enemy.sprite.position.y, 0.0)
