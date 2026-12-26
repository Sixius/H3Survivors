extends Node
## HoMM3's calendar, driven by GameClock: a Week is 7 Days and a Month 4 Weeks.
## day, week and month count from 1 and keep counting up for the whole run. It
## only runs between start() and stop().

const BALANCE_PATH := "res://data/balance.json"
const DAYS_PER_WEEK := 7
const WEEKS_PER_MONTH := 4

var day := 1
var week := 1
var month := 1
## How fast the enemies' strength moves along its Weeks: the usual run's length
## over this run's, so a run twice as long climbs the same curve at half the
## speed (curve_week()). start() sets it back to 1; Run sets it from its length.
var pace := 1.0

var _day_seconds := 300.0 / (DAYS_PER_WEEK * WEEKS_PER_MONTH)
var _started_at := 0.0
var _running := false


# The Day's length is known before a run too: the Tavern tells how long one takes.
func _ready() -> void:
	_read_day_seconds()


## Back to Day 1 and begin counting. No signals are sent for the first Day,
## Week or Month; they mark changes.
func start() -> void:
	_read_day_seconds()
	day = 1
	week = 1
	month = 1
	pace = 1.0
	_started_at = GameClock.now()
	_running = true


## Stops counting, as when the run ends; day, week and month keep their values.
func stop() -> void:
	_running = false


## 1 to 7.
func day_of_week() -> int:
	return (day - 1) % DAYS_PER_WEEK + 1


## 1 to 4.
func week_of_month() -> int:
	return (week - 1) % WEEKS_PER_MONTH + 1


## Days until the next Month starts: 28 on a Month's first Day, 1 on its last.
func days_to_next_month() -> int:
	var length := DAYS_PER_WEEK * WEEKS_PER_MONTH
	return length - (day - 1) % length


## The Week of the usual run's curve that a Week of this run stands for (pace):
## what the enemies' strength follows, so a longer run stretches it.
func curve_week(of_week := -1) -> int:
	var own := week if of_week < 0 else of_week
	return own if pace >= 1.0 else floori((own - 1) * pace + 0.0001) + 1


## The Month of curve_week(): the run's own at the usual length.
func curve_month() -> int:
	return month if pace >= 1.0 else (curve_week() - 1) / WEEKS_PER_MONTH + 1


## How many seconds of game time one Day lasts.
func day_seconds() -> float:
	return _day_seconds


# Takes the Day's length from balance.json's month_seconds.
func _read_day_seconds() -> void:
	var rules: Variant = JsonFile.load_field(BALANCE_PATH, "calendar")
	if rules is Dictionary and rules.has("month_seconds"):
		_day_seconds = rules["month_seconds"] / (DAYS_PER_WEEK * WEEKS_PER_MONTH)


## Jumps forward to a Day, sending every signal on the way. For debugging.
func skip_to(target_day: int) -> void:
	if target_day <= day:
		return
	_started_at = GameClock.now() - (target_day - 1) * _day_seconds
	_advance(target_day)


# The Day follows from the game time passed since start(), so it never drifts.
func _process(_delta: float) -> void:
	if _running:
		_advance(floori((GameClock.now() - _started_at) / _day_seconds) + 1)


# Steps one Day at a time up to target_day, so that no Day, Week or Month
# signal is skipped even after a long frame or a skip_to().
func _advance(target_day: int) -> void:
	while day < target_day:
		day += 1
		var new_week := (day - 1) / DAYS_PER_WEEK + 1
		var new_month := (new_week - 1) / WEEKS_PER_MONTH + 1
		var week_turned := new_week != week
		var month_turned := new_month != month
		week = new_week
		month = new_month
		Events.day_started.emit(day)
		if week_turned:
			Events.week_started.emit(week)
		if month_turned:
			Events.month_started.emit(month)
