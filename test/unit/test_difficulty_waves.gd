extends GutTest
## A difficulty's own wave sizes by Week (wave_weeks) and its crowd's blows
## and shots (crowd_blows, crowd_shots), beside its heads.

var _difficulty := ""


## Sends to one spot, needing no screen or Hero.
class OffScreen extends Spawner:
	func edge_position() -> Vector2:
		return Vector2.ZERO


func before_each() -> void:
	_difficulty = Settings.difficulty


func after_each() -> void:
	Settings.difficulty = _difficulty


func _block(id: String) -> Dictionary:
	return JsonFile.load_field("res://data/balance.json", "difficulties")[id]


func test_a_week_past_the_list_counts_one() -> void:
	for id: String in ["easy", "normal", "hard", "expert", "impossible"]:
		Settings.difficulty = id
		var weeks: Array = _block(id).get("wave_weeks", [])
		for week in weeks.size():
			assert_almost_eq(Settings.wave_week(week + 1), float(weeks[week]), 0.0001, "%s, Week %d" % [id, week + 1])
		assert_eq(Settings.wave_week(weeks.size() + 1), 1.0, id + ", past its list")
		assert_eq(Settings.wave_week(0), 1.0)


func test_the_crowds_blows_are_the_difficultys() -> void:
	for id: String in ["easy", "normal", "hard", "expert", "impossible"]:
		Settings.difficulty = id
		assert_almost_eq(Settings.crowd_blows(), float(_block(id).get("crowd_blows", 1.0)), 0.0001, id)


func test_the_crowds_shots_are_the_difficultys() -> void:
	for id: String in ["easy", "normal", "hard", "expert", "impossible"]:
		Settings.difficulty = id
		assert_almost_eq(Settings.crowd_shots(), float(_block(id).get("crowd_shots", 1.0)), 0.0001, id)


func test_only_what_the_waves_send_shoots_at_the_crowds_share() -> void:
	Settings.difficulty = "expert"
	var share := float(_block("expert")["crowd_shots"])
	assert_ne(share, 1.0, "Expert has its own")
	var spawner: Spawner = autofree(OffScreen.new())
	var sent: Array[Dictionary] = []
	spawner.setup(null, func(stats: Dictionary, _at: Vector2) -> void: sent.append(stats))
	spawner._send(EnemyFactory.create(ContentFilter.creatures("castle")[0]))
	var enemy: Creature = add_child_autofree(preload("res://scenes/creature.tscn").instantiate())
	enemy.launch(sent[0], null, null)
	enemy.set_process(false)
	assert_almost_eq(enemy.shot_mult(), share, 0.0001, "a wave's creature")
	assert_true(enemy.crowd)
	enemy.forget(0.5, 10.0)
	assert_almost_eq(enemy.shot_mult(), share * 0.5, 0.0001, "Forgetfulness on top")
	enemy.launch(EnemyFactory.create(ContentFilter.creatures("castle")[0]), null, null)
	enemy.set_process(false)
	assert_almost_eq(enemy.shot_mult(), 1.0, 0.0001, "a guard, a garrison or a boss, pooled after it")
	assert_false(enemy.crowd)


func test_heads_leave_the_weeks_wave_sizes_out() -> void:
	Settings.difficulty = "normal"
	var block := _block("normal")
	assert_almost_eq(Settings.heads(5), float(block["heads"]) * (1.0 + float(block.get("heads_per_week", 0.0)) * 4.0),
			0.0001, "Experience and banks' guards go by heads alone")


func test_an_unknown_difficulty_counts_one_and_keeps_its_id() -> void:
	Settings.difficulty = "no_such"
	assert_eq(Settings.wave_week(1), 1.0)
	assert_eq(Settings.crowd_blows(), 1.0)
	assert_eq(Settings.crowd_shots(), 1.0)
	assert_eq(Settings.heads(3), 1.0)
	assert_eq(Settings.heads(3, "no_such_either"), 1.0)
	assert_eq(Settings.difficulty_name(), "no_such")
	assert_true(Settings.difficulty_unlocked("no_such"), "nothing locks it")


func test_a_plus_tiers_name_is_impossibles_with_the_tier() -> void:
	var title := String(_block("impossible")["name"])
	assert_eq(Settings.plus_name(0), title)
	assert_eq(Settings.plus_name(3), title + "+3")
