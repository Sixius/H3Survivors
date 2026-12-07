class_name WeekMonthEvents
extends Node
## Every Week has its creature, the "Week of the ...". Each Week aims at an AI
## value that rises as the run goes on (spawner.week_values in balance.json),
## faster on harder difficulties (spawner.week_pace), and draws a creature of
## any level whose AI value lies near it (spawner.week_band). Past the list's
## end the aim stays, the band reaches further down each Week
## (spawner.week_band_widen) and has no top, so the great Dragons may come; the
## first Week's has no bottom.
## Upgraded creatures get Weeks of their own once the aim is high enough, sooner
## on harder difficulties (spawner.upgraded_from_value). Above Normal a plain creature may come upgraded
## (spawner.upgraded_week_chance), giving the Experience of its plain form.
## Partway through the Week its upgrade arrives as a mini boss
## (spawner.upgraded_day), and some Weeks of each Month open with a boss
## (spawner.bosses_by_week_of_month).

signal announced(text: String)
signal week_creature_chosen(creature: Dictionary)

const BALANCE_PATH := "res://data/balance.json"
const BOSS_LEVEL := 7

var _spawner: Spawner
var _spawn: Callable
## The AI value each step of the run aims at (spawner.week_values).
var _values: Array = []
## The band round the aim, as [low, high] shares of it.
var _band: Array = [0.0, 1.0]
## Past the list's end, the band's low share is multiplied by this each step.
var _band_widen := 1.0
## Upgraded creatures may be a Week's creature from this aim on, on the run's
## difficulty: 0 from the first Week, below 0 never.
var _upgraded_from := -1.0
## How many steps of week_values each Week moves on the run's difficulty.
var _pace := 1.0
## The chance that the Week's creature comes upgraded, on the run's difficulty.
var _upgraded_chance := 0.0
var _bosses: Dictionary = {}
var _upgraded_day := 0
## spawner.rare_creatures: {ids, weight, from_month}, or {}.
var _rare: Dictionary = {}
## From this Month on the Months' bosses come upgraded; 0 never.
var _upgraded_bosses_from := 0
## Ids of those that have had their Week.
var _had: Dictionary = {}
## Called with the Week's number as each Week starts; a non-empty String they
## return is added to the Week's message (Scholar, Tactics).
var week_lines: Array[Callable] = []


## Reads spawner's rules for the run's difficulty. spawn(stats, position) puts a
## creature on the field (for the bosses and mini bosses sent here).
func setup(spawner: Spawner, spawn: Callable) -> void:
	_spawner = spawner
	_spawn = spawn
	_had = {}
	var rules: Variant = JsonFile.load_field(BALANCE_PATH, "spawner")
	if rules is Dictionary:
		_values = rules.get("week_values", [])
		_band = rules.get("week_band", [0.0, 1.0])
		_band_widen = float(rules.get("week_band_widen", 1.0))
		_upgraded_from = float(rules.get("upgraded_from_value", {}).get(Settings.difficulty, -1.0))
		_bosses = rules.get("bosses_by_week_of_month", {})
		_upgraded_day = int(rules.get("upgraded_day", 0))
		_rare = rules.get("rare_creatures", {})
		_upgraded_bosses_from = int(rules.get("upgraded_bosses_from_month", 0))
		_pace = float(rules.get("week_pace", {}).get(Settings.difficulty, 1.0))
		_upgraded_chance = float(rules.get("upgraded_week_chance", {}).get(Settings.difficulty, 0.0))
	if not Events.week_started.is_connected(_on_week_started):
		Events.week_started.connect(_on_week_started)
		Events.day_started.connect(_on_day_started)


## Week 1, which Calendar sends no signal for. Call once the spawner is set up.
func begin() -> void:
	_on_week_started(1)


## Give the Week to this creature. Also used by the debug console.
func choose(creature: Dictionary) -> void:
	_spawner.week_creature = creature
	_spawner.week_value = value_range(Calendar.week)[1]
	_had[creature["id"]] = true
	week_creature_chosen.emit(creature)


## The AI value a Week aims at; the last one listed lasts. Week 1 is always the
## first; each later Week moves on _pace steps (rounded down).
func value_for(week: int) -> float:
	if _values.is_empty():
		return 0.0
	return float(_values[clampi(_step(week), 0, _values.size() - 1)])


## [lowest, highest] AI value a Week's creature may have. The list's first
## entry has no lowest (0); its last entry and beyond have no highest (INF), and
## beyond it the lowest drops each step.
func value_range(week: int) -> Array:
	var aim := value_for(week)
	var step := _step(week)
	var past := step - (_values.size() - 1)
	var low := 0.0 if step <= 0 else aim * float(_band[0]) * pow(_band_widen, maxi(past, 0))
	return [low, INF if past >= 0 else aim * float(_band[1])]


# Which entry of week_values a Week is at: harder difficulties move faster
# (the tiny extra keeps 1.0 x 3 from rounding down to 2).
func _step(week: int) -> int:
	return floori((week - 1) * _pace + 0.0001)


# A new Week: draws its creature (maybe upgraded), sends a boss on the Weeks
# that have one, and announces it all in one message.
func _on_week_started(week: int) -> void:
	var lines: PackedStringArray = []
	var chosen := _draw(week)
	if not chosen.is_empty():
		_had[chosen["id"]] = true
		if not chosen["upgraded"] and _upgraded_chance > 0.0 and Rng.randf() < _upgraded_chance:
			chosen = upgraded_week(chosen)
		choose(chosen)
		lines.append(UIText.t("Week of the %s") % chosen["name"])
	if week > 1 and _bosses.get(str(Calendar.week_of_month()), "") == "boss":
		var arrived := _send_boss()
		if not arrived.is_empty():
			lines.append(UIText.t("%s %s boss approaches") % ["An" if arrived[0].to_upper() in "AEIOU" else "A", arrived])
	for line_of: Callable in week_lines:
		var line: String = line_of.call(week)
		if not line.is_empty():
			lines.append(line)
	if not lines.is_empty():
		announced.emit("\n".join(lines))


# The upgrade of the Week's creature, or a great one of it when it has none.
func _on_day_started(_day: int) -> void:
	var featured := _spawner.week_creature
	if Calendar.day_of_week() != _upgraded_day or featured.is_empty():
		return
	var raw := upgrade_of(featured)
	_spawn.call(EnemyFactory.create(raw, "mini_boss"), _spawner.edge_position())
	announced.emit(UIText.t("A mighty %s approaches") % raw["name"])


## The creature's upgraded form for a Week, worth the plain form's Experience:
## a copy carrying the plain form's ai_value, which only Experience reads.
func upgraded_week(creature: Dictionary) -> Dictionary:
	var upgraded := upgrade_of(creature)
	if upgraded == creature:
		return creature
	upgraded = upgraded.duplicate()
	upgraded["ai_value"] = creature["ai_value"]
	return upgraded


## The creature's upgraded form, or itself when there is none.
func upgrade_of(creature: Dictionary) -> Dictionary:
	if creature["town"] != ContentFilter.NEUTRAL:
		for other: Dictionary in ContentFilter.creatures(creature["town"]):
			if other["upgraded"] and int(other["level"]) == int(creature["level"]):
				return other
	return creature


## The creatures a Week may draw: those that may come now with an AI value in
## the Week's range, upgraded ones only once the aim has reached
## spawner.upgraded_from_value. When none is in range, the one nearest the aim.
func candidates(week: int) -> Array:
	var aim := value_for(week)
	var upgraded_too := _upgraded_from >= 0.0 and aim >= _upgraded_from
	var all: Array = allowed(ContentFilter.all_creatures().filter(func(creature: Dictionary) -> bool:
		return upgraded_too or not creature["upgraded"]))
	var limits := value_range(week)
	var pool: Array = all.filter(func(creature: Dictionary) -> bool:
		return float(creature["ai_value"]) >= limits[0] and float(creature["ai_value"]) <= limits[1])
	if pool.is_empty() and not all.is_empty():
		var nearest: Dictionary = all[0]
		for creature: Dictionary in all:
			if absf(float(creature["ai_value"]) - aim) < absf(float(nearest["ai_value"]) - aim):
				nearest = creature
		pool = [nearest]
	return pool


# One of the Week's candidates that has not had a Week yet, as long as there is
# one.
func _draw(week: int) -> Dictionary:
	var pool := candidates(week)
	if pool.is_empty():
		push_error("WeekMonthEvents: no creature for Week %d" % week)
		return {}
	var fresh: Array = pool.filter(func(creature: Dictionary) -> bool: return not _had.has(creature["id"]))
	# Once every common one has had its Week, the rare ones left would be sure to
	# come; they stay at their weight against all the rest instead.
	if not fresh.is_empty() and (fresh.any(_is_common) or not pool.any(_is_common)):
		pool = fresh
	return draw_from(pool)


# Whether a creature is not one of spawner.rare_creatures.
func _is_common(creature: Dictionary) -> bool:
	return not creature["id"] in _rare.get("ids", [])


## The creatures that may come now: the rare ones (spawner.rare_creatures) only
## from their Month on.
func allowed(creatures: Array) -> Array:
	if _rare.is_empty() or Calendar.month >= int(_rare["from_month"]):
		return creatures
	return creatures.filter(func(creature: Dictionary) -> bool: return not creature["id"] in _rare["ids"])


## One of them by Rng, the rare ones at their weight against 1 for the rest.
func draw_from(creatures: Array) -> Dictionary:
	var rare: Array = _rare.get("ids", [])
	if not creatures.any(func(creature: Dictionary) -> bool: return creature["id"] in rare):
		return creatures[Rng.randi_range(0, creatures.size() - 1)]
	var weights := creatures.map(func(creature: Dictionary) -> float:
		return float(_rare["weight"]) if creature["id"] in rare else 1.0)
	var chosen: Variant = Rng.pick_weighted(creatures, weights)
	return chosen if chosen is Dictionary else creatures[0]


# A base level 7 creature that is kin to the Week's, upgraded from Month
# upgraded_bosses_from_month on when it has an upgrade. Returns its name, or "".
# A Week of a creature of no Town may bring any level 7: kin only among those of
# no Town, it drew the Crystal Dragon every time in the first Month, when the
# other neutral Dragons (all rare) can't come yet.
func _send_boss() -> String:
	if _spawner.week_creature.is_empty():
		return ""
	var kinship: String = ContentFilter.kinship(_spawner.week_creature)
	var candidates: Array = ContentFilter.all_creatures().filter(func(creature: Dictionary) -> bool:
		return int(creature["level"]) == BOSS_LEVEL and not creature["upgraded"] \
				and (kinship == "no_town" or ContentFilter.kinship(creature) == kinship))
	if candidates.is_empty():
		push_error("WeekMonthEvents: no boss of kind %s" % kinship)
		return ""
	candidates = allowed(candidates)
	if candidates.is_empty():
		return ""
	var raw: Dictionary = draw_from(candidates)
	if _upgraded_bosses_from > 0 and Calendar.month >= _upgraded_bosses_from:
		raw = upgrade_of(raw)
	_spawn.call(EnemyFactory.create(raw, "boss"), _spawner.edge_position())
	return raw["name"]
