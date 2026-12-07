extends GutTest
## The hardest difficulties start locked on a new save; a Victory on the one
## below opens the next, for good.


func before_each() -> void:
	SaveData.reset_progress()


func after_all() -> void:
	SaveData.reset_progress()


func test_a_new_save_opens_only_easy_and_normal() -> void:
	assert_true(Settings.difficulty_unlocked("easy"))
	assert_true(Settings.difficulty_unlocked("normal"))
	for id: String in ["hard", "expert", "impossible"]:
		assert_false(Settings.difficulty_unlocked(id), id)
	assert_eq(Settings.open_difficulty("expert"), "normal")


func test_a_victory_opens_the_next_one_and_it_stays_open() -> void:
	SaveData.add_difficulty_won("easy")
	assert_false(Settings.difficulty_unlocked("hard"), "a Victory on Easy opens nothing locked")
	SaveData.add_difficulty_won("normal")
	assert_true(Settings.difficulty_unlocked("hard"))
	assert_false(Settings.difficulty_unlocked("expert"))
	SaveData.save()
	SaveData.load_save()
	assert_true(Settings.difficulty_unlocked("hard"), "kept in the save")
	assert_eq(Settings.open_difficulty("impossible"), "hard")


func test_reset_progress_locks_them_again() -> void:
	DebugConsole.execute("unlock_difficulties")
	assert_true(Settings.difficulty_unlocked("impossible"))
	SaveData.reset_progress()
	assert_false(Settings.difficulty_unlocked("hard"))
