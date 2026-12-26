class_name HeroEffects
extends RefCounted
## What enemy creatures' abilities leave on the Hero for a while: Disease,
## Curse, Poison, Binding and the rest (EnemyAbilities lands them). Each is a
## set of changes to the Hero's stats that go when its time is up, or a bare
## mark others ask for with has() (Curse, Fear). Hero keeps one as `effects`.

## An effect landed. name: the word for it ("Cursed").
signal applied(id: String, name: String)
## An effect landed on one of the Hero's creatures (Ally.afflict).
signal applied_to(creature: Node2D, name: String)
signal changed

const SOURCE := "effect_"

var _hero: Hero
## id -> {name, until, times, changes}. changes: [stat, kind, value] rows, each
## counted `times` over.
var _active: Dictionary[String, Dictionary] = {}


func setup(hero: Hero) -> void:
	_hero = hero
	clear()


## Lands an effect for seconds. The same one again starts its time over, and
## adds up as far as most times. changes: [stat, kind, value] rows for the
## Hero's StatBlock.
func apply(id: String, name: String, seconds: float, changes: Array = [], most := 1) -> void:
	if _hero == null or not _hero.is_alive():
		return
	var entry: Dictionary = _active.get(id, {"times": 0})
	entry["name"] = name
	entry["until"] = GameClock.now() + seconds
	entry["times"] = mini(int(entry["times"]) + 1, maxi(most, 1))
	entry["changes"] = changes
	_active[id] = entry
	_set_stats(id, entry)
	applied.emit(id, name)
	changed.emit()


func has(id: String) -> bool:
	return _active.has(id) and GameClock.now() < float(_active[id]["until"])


## Seconds an effect still lasts, 0 without it.
func left(id: String) -> float:
	return maxf(float(_active[id]["until"]) - GameClock.now(), 0.0) if has(id) else 0.0


## How many times over an effect counts now (Poison, acid), 0 without it.
func times(id: String) -> int:
	return int(_active[id]["times"]) if has(id) else 0


func any() -> bool:
	return not _active.is_empty()


## The share of the Hero's speed the effects take now, from 0 to 1: their
## move_speed percent changes added up. They are not on the Hero's stats: Hero
## adds this to molasses, up to Hero.slow_limit().
func slow() -> float:
	var total := 0.0
	for id: String in _active:
		if not has(id):
			continue
		var entry: Dictionary = _active[id]
		for row: Array in entry.get("changes", []):
			if row[0] == "move_speed" and row[1] == "percent":
				total -= float(row[2]) * int(entry["times"])
	return clampf(total, 0.0, 1.0)


## The effects on the Hero now, as {id, name, left, times}.
func active() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for id: String in _active:
		if has(id):
			result.append({"id": id, "name": _active[id]["name"], "left": left(id), "times": times(id)})
	return result


## Takes every effect off (Cure, a new run).
func clear() -> void:
	if _hero != null:
		for id: String in _active:
			_hero.stats.remove_modifiers(SOURCE + id)
	var had := not _active.is_empty()
	_active.clear()
	if had:
		changed.emit()


## Ends what has run out. Hero calls it every frame.
func update() -> void:
	if _active.is_empty():
		return
	var now := GameClock.now()
	for id: String in _active.keys():
		if now >= float(_active[id]["until"]):
			_hero.stats.remove_modifiers(SOURCE + id)
			_active.erase(id)
			changed.emit()


## The changes to the stats a primary skill feeds, for points of it lost
## (balance.json stats.primary_skills), as rows for apply().
static func primary_loss(skill: String, points: float) -> Array:
	var map: Variant = JsonFile.cached_field(StatBlock.BALANCE_PATH, "stats")
	var rows: Array = []
	if map is Dictionary:
		for rule: Dictionary in map.get("primary_skills", {}).get(skill, []):
			rows.append([rule["stat"], "flat", -points * float(rule["per_point"])])
	return rows


# Puts an effect's changes on the Hero's stats, in place of those it had.
func _set_stats(id: String, entry: Dictionary) -> void:
	var stats := _hero.stats
	stats.remove_modifiers(SOURCE + id)
	for row: Array in entry["changes"]:
		# Slowing goes through slow() instead, under the Hero's one limit with
		# molasses (Hero.slow_limit).
		if row[0] == "move_speed" and row[1] == "percent":
			continue
		stats.add_modifier(SOURCE + id, row[0], row[1], float(row[2]) * int(entry["times"]))
	# Fewer Hit Points at the most leaves no more than that.
	_hero.hp = minf(_hero.hp, _hero.max_hp())
