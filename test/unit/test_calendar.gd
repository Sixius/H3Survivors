extends GutTest
## Calendar: Days, Weeks and Months, the signals sent as they turn, and game time moving them on.

var seen: Array[String] = []


func before_each() -> void:
	GameClock.reset()
	Calendar.start()
	seen = []
	Events.day_started.connect(_on_day)
	Events.week_started.connect(_on_week)
	Events.month_started.connect(_on_month)


func after_each() -> void:
	Events.day_started.disconnect(_on_day)
	Events.week_started.disconnect(_on_week)
	Events.month_started.disconnect(_on_month)
	Calendar.stop()


func test_it_begins_on_day_1() -> void:
	assert_eq([Calendar.day, Calendar.week, Calendar.month], [1, 1, 1])


func test_a_week_is_seven_days() -> void:
	Calendar.skip_to(7)
	assert_eq([Calendar.week, Calendar.day_of_week()], [1, 7])
	assert_does_not_have(seen, "week 2")
	Calendar.skip_to(8)
	assert_eq([Calendar.week, Calendar.day_of_week()], [2, 1])
	assert_has(seen, "week 2")


func test_a_month_is_four_weeks() -> void:
	Calendar.skip_to(29)
	assert_eq([Calendar.month, Calendar.week, Calendar.week_of_month()], [2, 5, 1])
	assert_has(seen, "month 2")


func test_every_signal_on_the_way_is_sent_once_and_in_order() -> void:
	Calendar.skip_to(9)
	assert_eq(seen, ["day 2", "day 3", "day 4", "day 5", "day 6", "day 7", "day 8", "week 2", "day 9"])


func test_it_cannot_go_back() -> void:
	Calendar.skip_to(5)
	Calendar.skip_to(3)
	assert_eq(Calendar.day, 5)


func test_game_time_moves_it_on_and_stop_holds_it() -> void:
	var day_seconds := Calendar.day_seconds()
	Calendar._day_seconds = 0.05
	await wait_seconds(0.2)
	assert_gt(Calendar.day, 1)
	Calendar.stop()
	var held := Calendar.day
	await wait_seconds(0.2)
	assert_eq(Calendar.day, held)
	Calendar._day_seconds = day_seconds


# The Calendar's signals, written down in the order they come.
func _on_day(day: int) -> void:
	seen.append("day %d" % day)


func _on_week(week: int) -> void:
	seen.append("week %d" % week)


func _on_month(month: int) -> void:
	seen.append("month %d" % month)
