extends GutTest
## Records count from balance.json's records_from: older runs stay in High Scores
## and Recent Runs, after the records and marked with their game version.

const HIGH_SCORES := preload("res://ui/high_scores.gd")
const RECENT_RUNS := preload("res://ui/recent_runs.gd")


func after_each() -> void:
	SaveData.reset_progress()


func test_a_run_counts_as_a_record_from_records_from_on() -> void:
	var first := str(JsonFile.load_field(SaveData.BALANCE_PATH, "records_from"))
	assert_true(SaveData.is_record(first))
	assert_true(SaveData.is_record(first + ".3"), "a playtest build of it")
	assert_false(SaveData.is_record("0.5.17"))
	assert_false(SaveData.is_record(""), "a run with no version is older")


func test_older_runs_rank_after_every_record_and_show_their_version() -> void:
	SaveData._high_scores = [{"hero": "sandro", "days": 84, "creatures_defeated": 900, "seed": 1,
			"victory": true, "game_version": "0.5.17"}, {"hero": "sandro", "days": 60, "creatures_defeated": 500,
			"seed": 2, "victory": false}]
	SaveData.add_high_score("sandro", 30, 200, 3)
	var scores := SaveData.high_scores()
	assert_eq(int(scores[0]["days"]), 30, "the record first, though shorter")
	assert_eq(HIGH_SCORES.rank(scores[0], 0), "1")
	assert_eq(HIGH_SCORES.rank(scores[1], 1), "0.5.17")
	assert_eq(HIGH_SCORES.rank(scores[2], 2), "Old")


func test_recent_runs_mark_an_older_game() -> void:
	var run := {"hero": "sandro", "days": 24, "level": 10, "log": {"game_version": "0.5.17"}}
	assert_string_ends_with(RECENT_RUNS.line(run), " (0.5.17)")
	run["log"]["game_version"] = str(ProjectSettings.get_setting("application/config/version", ""))
	assert_false(RECENT_RUNS.line(run).contains("("), "a record has no mark")
	run.erase("log")
	assert_string_ends_with(RECENT_RUNS.line(run), " (an older game)")

