extends GutTest
## RunLog keeps every Day sample only in the first Week and the last Month
## before the end; between them each Week's last Day and the Day the Hit Points
## fell lowest.


func test_days_kept() -> void:
	var run_log: RunLog = autofree(RunLog.new())
	for day in range(1, 61):
		# Day 20 is the lowest share; Day 40 lost more Hit Points, but of more.
		var low := 30.0 if day == 20 else 120.0 if day == 40 else 80.0
		var most := 100.0 if day != 40 else 200.0
		run_log._days.append({"day": day, "hit_points_low": low, "max_hit_points": most})
	var kept: Array = run_log._kept_days().map(func(sample: Dictionary) -> int: return sample["day"])
	var expected: Array = [1, 2, 3, 4, 5, 6, 7, 14, 20, 21, 28]
	expected.append_array(range(33, 61))
	assert_eq(kept, expected, "the first Week, each Week's end, the lowest Day and the last 28 Days")


func test_short_run_keeps_every_day() -> void:
	var run_log: RunLog = autofree(RunLog.new())
	for day in range(1, 30):
		run_log._days.append({"day": day, "hit_points_low": 50.0, "max_hit_points": 100.0})
	assert_eq(run_log._kept_days().size(), 29, "a run of 29 Days keeps them all")
