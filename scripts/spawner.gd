class_name Spawner
extends Node
## Sends creatures in from just off screen, in step with GameClock. Most are the
## Week's creature; the rest are those of the Towns at home on the terrain under
## the Hero (ContentFilter.native_terrain), worth no more AI value than the Week
## may draw (week_value) or than the Week's creature, with growth as their weight. A wave has an AI value budget for its Week
## (spawner.wave_budget) and each creature costs its AI value, so weak creatures
## come in numbers and strong ones seldom. Upgraded creatures don't come in these waves,
## unless the Week's creature is one (spawner.upgraded_week_chance).
## How many a wave buys is the difficulty's heads (Settings.heads): its budget
## times them, more each Week on harder difficulties.
## Above Normal a wave may also buy a stack (spawner.stacks): several of a far
## weaker creature of any Town in one body (EnemyFactory.create_stack), named
## as HoMM3 names a stack by its size. A blue one is Several (5) and hits a
## little harder than the Week's creature; a red one is a Pack to a Throng (10
## to 100, more as the Weeks, the difficulty and Impossible+ go up; past a
## Throng only on Impossible+, stacks.red_count.most_by_plus) and hits much
## harder. It costs the wave the AI value of all its creatures. Once
## spawner.single_limit of the waves' creatures are out, every creature bought comes in a
## stack (red by crowded_red's share; spawner.crowded may set both per
## difficulty), so the Hit Points on the field keep
## rising while the bodies stay within what the game can hold.
## After spawner.top_level_run arrivals of level 7 in a row the next is of a
## lower level, whatever it is (single, blue or red), so they never come alone.
## Experience per creature falls as a difficulty's heads rise above Normal's
## (xp_heads_power), so a Hero is about the same level on the same Day.
## On Impossible+ from plus.next_rank_from every creature comes a rank higher
## (next_rank()): a single one as a blue stack of its kind, a blue stack as a red
## one. A stack costs all its creatures' AI value, so fewer bodies come.
## Once Pandora's Box is opened (pandora) the horde comes for the rest of the
## run: spawner.pandora's max_alive (as many as the game can hold) and
## interval in place of the usual, and each wave brings per_wave creatures
## whatever their AI value, as well as its budget. The faster the Hero defeats
## enemies, the more of those come as blue or red stacks (pandora.stacks,
## horde_stack_tier()): stronger, not more, so the crowd on screen stays within
## what the game can hold. With each Day since the Box was opened more of them are
## stacks, and every stack is larger and strikes harder (horde_days()), without
## end, so nobody lasts for ever.

const BALANCE_PATH := "res://data/balance.json"
const TOP_LEVEL := 7
## horde_growth() stops here, long past what any Hero lives through, so a
## stack's count stays a number the game can hold.
const HORDE_GROWTH_MOST := 1e9

## The creature the Week is named after (ContentFilter), set by the Week's event.
var week_creature: Dictionary = {}
## The highest AI value the Week could have drawn (WeekMonthEvents.value_range),
## set with week_creature; the terrain's creatures may be worth as much.
var week_value := 0.0
## The ground the Hero walks, set by the run.
var map: WorldMap
## What share of their size waves come at, asked at each wave: fewer while the
## Hero is near the enemy castle (SiegeGarrison.wave_share).
var share: Callable = func() -> float: return 1.0
## Pandora's Box is open: the horde's rules (spawner.pandora) hold.
var pandora := false:
	set(open):
		pandora = open
		_pandora_from = Calendar.day if open else 0

var _hero: Hero
var _spawn: Callable
var _rules: Dictionary = {}
var _creatures: Array = []
var _next_at := 0.0
## GameClock's time at the last frame, for holding waves back under Tactics.
var _last_now := 0.0
## When to next look for enemies left far behind.
var _next_relocate := 0.0
## AI value left to spend on creatures, carried over to the next wave; below 0
## while a creature bought on credit is paid off.
var _owed := 0.0
## How many level 7 arrivals came in a row, up to the latest.
var _top_run := 0
## The Day pandora was set; 0 while it isn't.
var _pandora_from := 0
## GameClock times of the latest defeats, oldest first, for the Hero's pace.
var _defeats: Array[float] = []


## spawn is called with (stats, position). False, with an error, if there are no
## creatures.
func setup(hero: Hero, spawn: Callable) -> bool:
	_hero = hero
	_spawn = spawn
	var rules: Variant = JsonFile.load_field(BALANCE_PATH, "spawner")
	if rules is Dictionary:
		_rules = rules
	week_creature = {}
	week_value = 0.0
	pandora = false
	_top_run = 0
	_defeats.clear()
	if not Events.creature_died.is_connected(_on_creature_died):
		Events.creature_died.connect(_on_creature_died)
	_creatures = ContentFilter.all_creatures()
	if _creatures.is_empty():
		push_error("Spawner: no creatures")
	_next_at = GameClock.now() + _rules.get("first_delay", 0.0)
	_last_now = GameClock.now()
	set_process(not _creatures.is_empty() and not _rules.is_empty())
	return not _creatures.is_empty()


## The creatures of a terrain that may come along with the Week's creature:
## those of the Towns at home there, and those of no Town that
## spawner.terrain_creatures names for it (Nomads, Mummies and golems on sand). Other
## creatures of no Town have no terrain, so they only come in their own Week.
## Those worth less than spawner.terrain_least of the dearest of them stay away,
## so the weakest drop out as the Weeks go on.
func locals(terrain: String) -> Array:
	if week_creature.is_empty() or terrain.is_empty():
		return []
	var most := maxf(week_value, float(week_creature["ai_value"]))
	var named: Array = _rules.get("terrain_creatures", {}).get(terrain, [])
	var home := _creatures.filter(func(creature: Dictionary) -> bool:
		return creature["id"] != week_creature["id"] \
				and float(creature["ai_value"]) <= most \
				and not creature["upgraded"] \
				and (ContentFilter.native_terrain(creature) == terrain or creature["id"] in named))
	var share := float(_rules.get("terrain_least", 0.0))
	if share <= 0.0:
		return home
	var dearest := 0.0
	for creature: Dictionary in home:
		dearest = maxf(dearest, float(creature["ai_value"]))
	return home.filter(func(creature: Dictionary) -> bool: return float(creature["ai_value"]) >= dearest * share)


## The creatures a stack of this tier and count may be made of: any that may
## come, plain or upgraded, of which that many are worth no more than
## stacks.max_worth of the Week's creature.
func stack_creatures(tier: String, count: int) -> Array:
	if week_creature.is_empty():
		return []
	var most := _stack_worth(tier)
	return _creatures.filter(func(creature: Dictionary) -> bool:
		return EnemyFactory.stack_cost(creature, count) <= most and creature["id"] != week_creature["id"])


# The most AI value a stack of this tier may be worth this Week: max_worth's, or
# for a blue one the difficulty's own in stacks.blue_growth.
func _stack_worth(tier: String) -> float:
	var stacks: Dictionary = _rules.get("stacks", {})
	var most := float(stacks.get("max_worth", {}).get(tier, 0.0))
	if tier == "blue":
		most = float(stacks.get("blue_growth", {}).get(Settings.difficulty, {}).get("max_worth", most))
	return float(week_creature["ai_value"]) * most


# The creatures of a blue stack worth at least stacks.blue_growth's least_worth
# share of the most it may be worth on the run's difficulty, so each stack takes
# the place of more single creatures; all of them where none is that dear.
func _dear_enough(creatures: Array, tier: String, count: int) -> Array:
	if tier != "blue":
		return creatures
	var least := float(_rules.get("stacks", {}).get("blue_growth", {}).get(Settings.difficulty, {}).get("least_worth", 0.0))
	if least <= 0.0:
		return creatures
	var floor_worth := _stack_worth(tier) * least
	var dear := creatures.filter(func(creature: Dictionary) -> bool:
		return EnemyFactory.stack_cost(creature, count) >= floor_worth)
	return dear if not dear.is_empty() else creatures


## Which stack the next buy is, by the run's difficulty and Week: "red", "blue"
## or "" for a single creature. Once single_limit enemies are out it is always
## a stack, where the Week allows one: red by crowded_red's share.
func stack_tier() -> String:
	var stacks: Dictionary = _rules.get("stacks", {})
	var from: Dictionary = stacks.get("from_week", {})
	if crowded():
		var red_open := Calendar.curve_week() >= int(from.get("red", 1))
		if red_open and Rng.randf() < float(_crowded_rule("red", "crowded_red")):
			return "red"
		if Calendar.curve_week() >= int(from.get("blue", 1)):
			return "blue"
		return "red" if red_open else ""
	var chances: Dictionary = stacks.get("chance", {}).get(Settings.difficulty, {})
	if chances.is_empty():
		return ""
	var roll := Rng.randf()
	for tier: String in ["red", "blue"]:
		if Calendar.curve_week() < int(from.get(tier, 1)):
			continue
		roll -= red_chance() if tier == "red" else blue_chance()
		if roll < 0.0:
			return tier
	return ""


## The chance that a creature a wave buys is a blue stack this Week: the
## difficulty's, rising with the Weeks where stacks.blue_growth says so.
func blue_chance() -> float:
	return _grown_chance("blue")


## The chance that a creature a wave buys is a red stack this Week: the
## difficulty's, rising with the Weeks where stacks.red_growth says so.
func red_chance() -> float:
	return _grown_chance("red")


# A tier's chance this Week: stacks.chance's, plus <tier>_growth's per_week for
# each Week after the tier's first, up to its most.
func _grown_chance(tier: String) -> float:
	var stacks: Dictionary = _rules.get("stacks", {})
	var chance := float(stacks.get("chance", {}).get(Settings.difficulty, {}).get(tier, 0.0))
	var growth: Dictionary = stacks.get(tier + "_growth", {}).get(Settings.difficulty, {})
	if growth.is_empty():
		return chance
	var weeks := maxi(Calendar.curve_week() - int(stacks.get("from_week", {}).get(tier, 1)), 0)
	return minf(chance + float(growth["per_week"]) * weeks, maxf(float(growth["most"]), chance))


# One of spawner.crowded's numbers for the run's difficulty, or the common rule's
# where the difficulty names none.
func _crowded_rule(key: String, common: String) -> Variant:
	var own: Dictionary = _rules.get("crowded", {}).get(Settings.difficulty, {})
	return own.get(key, _rules.get(common, 0.0))


## Whether single_limit of the waves' creatures are out, so creatures bought
## come in stacks. A castle's garrison, banks' guards and bosses don't count.
func crowded() -> bool:
	if not _rules.has("single_limit") and not _rules.get("crowded", {}).get(Settings.difficulty, {}).has("single_limit"):
		return false
	var limit := int(_crowded_rule("single_limit", "single_limit"))
	if SpatialGrid.count() < limit:
		return false
	var out := 0
	for creature in SpatialGrid.all():
		if creature.crowd:
			out += 1
	return out >= limit


## How many creatures a stack of this tier holds now. A blue one is always its
## smallest. A red one grows from stacks.red_count.start for the difficulty by
## per_week each Week after red stacks begin, and by per_plus for each level of
## Impossible+, from the tier's least (enemies.stacks) to its most, which
## Impossible+ tiers raise past a Throng (red_count.most_by_plus).
func stack_count(tier: String) -> int:
	var limits: Array = EnemyFactory.stack_rules().get(tier, {}).get("count", [1, 1])
	var growth: Dictionary = _rules.get("stacks", {}).get("red_count", {})
	if tier != "red" or growth.is_empty():
		return int(limits[0])
	var weeks := maxi(Calendar.curve_week() - int(_rules["stacks"].get("from_week", {}).get("red", 1)), 0)
	var need := float(growth.get("start", {}).get(Settings.difficulty, limits[0])) \
			* pow(float(growth.get("per_week", 1.0)), weeks) \
			* (1.0 + float(growth.get("per_plus", 0.0)) * Settings.plus_tier())
	var most := int(limits[1])
	if growth.has("most_by_plus"):
		most = maxi(roundi(EnemyFactory.curve(growth["most_by_plus"], Settings.plus_tier())), most)
	return clampi(roundi(need), int(limits[0]), most)


## Whether the next arrival must be below level 7: spawner.top_level_run of that
## level came in a row (0 or left out: never).
func lower_due() -> bool:
	var most := int(_rules.get("top_level_run", 0))
	return most > 0 and _top_run >= most


# Those of the creatures below level 7.
func _lower(creatures: Array) -> Array:
	return creatures.filter(func(creature: Dictionary) -> bool: return int(creature["level"]) < TOP_LEVEL)


## A creature for a wave on a terrain, or {} before a Week's creature is set.
## While lower_due() it is one of the terrain's below level 7, with growth times
## AI value as their weight, so it is seldom one of the weakest.
func pick(terrain: String) -> Dictionary:
	var others := locals(terrain)
	if lower_due():
		others = _lower(others)
		if not others.is_empty() and int(week_creature["level"]) >= TOP_LEVEL:
			return Rng.pick_weighted(others, others.map(func(creature: Dictionary) -> float:
				return float(creature["growth"]) * float(creature["ai_value"])))
	if others.is_empty() or Rng.randf() < float(_rules["week_share"]):
		return week_creature
	var weights := others.map(func(creature: Dictionary) -> float: return creature["growth"])
	return Rng.pick_weighted(others, weights)


## Where something of the given size enters: a random spot just outside the
## view, on the map rather than in the mountains around it, and outside the
## castle's walls. Spots within road_clearance tiles of a road are rolled
## again, up to road_tries times; then the last one is taken.
func edge_position() -> Vector2:
	var at := _edge_spot()
	var clearance := int(_rules.get("road_clearance", 0))
	if map == null or clearance <= 0:
		return at
	for attempt in int(_rules.get("road_tries", 0)):
		if not map.near_road(at, clearance):
			break
		at = _edge_spot()
	return at


# A random spot just outside the view, as edge_position gives, roads or not.
func _edge_spot() -> Vector2:
	var half: Vector2 = get_viewport().get_visible_rect().size / 2.0 + Vector2.ONE * _rules["margin"]
	var offset: Vector2
	# While the Hero moves, some come in ahead, so fewer gather behind.
	var moving := _hero.still_for() <= Hero.MOVING_GAP
	if moving and Rng.randf() < _by_difficulty("ahead_chance"):
		var way := _hero.facing.rotated(deg_to_rad((Rng.randf() * 2.0 - 1.0) * _by_difficulty("ahead_spread")))
		# Where that way leaves the rectangle.
		var reach := minf(half.x / maxf(absf(way.x), 0.001), half.y / maxf(absf(way.y), 0.001))
		offset = way * reach
		return _outside_walls(_hero.position + offset)
	# Walk a random distance along the rectangle's four sides.
	var along: float = Rng.randf() * (half.x + half.y) * 4.0
	if along < half.x * 2.0:
		offset = Vector2(along - half.x, -half.y)
	elif along < half.x * 4.0:
		offset = Vector2(along - half.x * 3.0, half.y)
	elif along < half.x * 4.0 + half.y * 2.0:
		offset = Vector2(-half.x, along - half.x * 4.0 - half.y)
	else:
		offset = Vector2(half.x, along - half.x * 4.0 - half.y * 3.0)
	return _outside_walls(_hero.position + offset)


# A spawner number for the run's difficulty (or the same for all), 0 when missing.
func _by_difficulty(key: String) -> float:
	var value: Variant = _rules.get(key, 0.0)
	return float(value.get(Settings.difficulty, 0.0)) if value is Dictionary else float(value)


# Never inside the castle's walls: pushed out away from its middle, or on the
# Hero's other side where that would bring it into view.
func _outside_walls(at: Vector2) -> Vector2:
	if map != null:
		at = map.mirror_inside(at, _hero.position)
	var ground := map.siege_ground if map != null else null
	if ground == null:
		return at
	var pushed := ground.outside_point(at)
	var view := get_viewport().get_visible_rect().size
	if pushed != at and Rect2(_hero.position - view / 2.0, view).has_point(pushed):
		var opposite := _hero.position * 2.0 - at
		if map.has_cell(map.cell_at(opposite)) and ground.outside_point(opposite) == opposite:
			return opposite
	return pushed


# Sends each wave that is due, and now and then brings back enemies left far behind.
func _process(_delta: float) -> void:
	# Tactics holds waves back only while the Hero stands still; riding, they
	# keep coming, frozen like the rest.
	var now := GameClock.now()
	if Tactics.frozen() and (_hero == null or _hero.still_for() > Hero.MOVING_GAP):
		_next_at += maxf(now - _last_now, 0.0)
	_last_now = now
	# Waves are timed from the previous wave's due time, so frame rate has no say.
	while GameClock.now() >= _next_at:
		_next_at += interval()
		_wave()
	if GameClock.now() >= _next_relocate:
		_next_relocate = GameClock.now() + float(_rules["relocate_interval"])
		_relocate_left_behind()


## Wave enemies the Hero has left far out of view come back in at a new spot
## just off screen, as new ones enter. The castle's garrison keeps its posts,
## and a bank's guard stays tied to its bank.
func _relocate_left_behind() -> void:
	if _hero == null or not _hero.is_alive():
		return
	var half: Vector2 = get_viewport().get_visible_rect().size / 2.0 + Vector2.ONE * float(_rules["relocate_margin"])
	for creature in SpatialGrid.all():
		if not creature.is_alive() or creature.behavior == null or creature.behavior is GarrisonBehavior \
				or creature.behavior is BankGuardBehavior:
			continue
		var away := (creature.position - _hero.position).abs()
		if away.x > half.x or away.y > half.y:
			creature.move_to(edge_position())


## Weeks into overtime: past the end of Month overtime.after_month (a game set
## to last longer than that), 0 before. Waves come more often and bigger each.
func overtime_weeks() -> int:
	var overtime: Dictionary = _rules.get("overtime", {})
	if overtime.is_empty():
		return 0
	return maxi(Calendar.curve_week() - int(overtime["after_month"]) * Calendar.WEEKS_PER_MONTH, 0)


## Seconds between waves, shorter each Week of overtime.
func interval() -> float:
	if pandora:
		return float(_rules["pandora"]["interval"])
	var weeks := overtime_weeks()
	if weeks == 0:
		return float(_rules["interval"])
	var overtime: Dictionary = _rules["overtime"]
	return maxf(float(_rules["interval"]) * pow(float(overtime["interval_mult_per_week"]), weeks),
			float(overtime["min_interval"]))


## How many enemies may be out at once, more in overtime.
func max_alive() -> int:
	if pandora:
		return int(_rules["pandora"]["max_alive"])
	var weeks := overtime_weeks()
	if weeks == 0:
		return int(_rules["max_alive"])
	var overtime: Dictionary = _rules["overtime"]
	return mini(int(_rules["max_alive"]) + int(overtime["max_alive_per_week"]) * weeks, int(overtime["max_alive_cap"]))


## The AI value a wave may spend in a Week (spawner.wave_budget), on the run's
## difficulty: it moves along the list as the Weeks' aims do (week_pace), and
## past its end grows by wave_budget_after of the last entry each step.
func wave_budget(week: int) -> float:
	return budget_in(_rules, week)


## What one wave of a Week is worth in AI value on the run's difficulty,
## before the castle's share and overtime: its budget times the difficulty's
## heads (what a bank's guard is measured in, rules.bank.least_waves).
static func wave_worth(week: int) -> float:
	var rules: Variant = JsonFile.cached_field(BALANCE_PATH, "spawner")
	return budget_in(rules if rules is Dictionary else {}, week) * Settings.heads(week)


## wave_budget() of these spawner rules.
static func budget_in(rules: Dictionary, week: int) -> float:
	var budgets: Array = rules.get("wave_budget", [])
	if budgets.is_empty():
		return 0.0
	var pace := float(rules.get("week_pace", {}).get(Settings.difficulty, 1.0))
	var step := floori((week - 1) * pace + 0.0001)
	var last := budgets.size() - 1
	if step <= last:
		return float(budgets[maxi(step, 0)])
	return float(budgets[last]) * (1.0 + float(rules.get("wave_budget_after", 0.0)) * (step - last))


# One wave: Pandora's horde if the Box is open, then creatures bought with the
# Week's budget (scaled by overtime, the difficulty's heads and its wave_weeks,
# and the castle's share).
func _wave() -> void:
	if week_creature.is_empty():
		return
	var overtime := 1.0
	if overtime_weeks() > 0:
		overtime += float(_rules["overtime"]["count_per_week"]) * overtime_weeks()
	if pandora:
		_horde(map.terrain_of(map.cell_at(_hero.position)))
	_buy(wave_budget(Calendar.curve_week()) * overtime * Settings.heads(Calendar.curve_week())
			* Settings.wave_week(Calendar.curve_week()) * float(share.call()), map.terrain_of(map.cell_at(_hero.position)))


## What a creature's Experience is multiplied by on the run's difficulty this
## Week: Normal's heads over its own, to the power xp_heads_power; never above 1,
## so Easy keeps its own.
func xp_factor() -> float:
	var power := float(_rules.get("xp_heads_power", 0.0))
	var own := Settings.heads(Calendar.curve_week())
	if power <= 0.0 or own <= 0.0:
		return 1.0
	return minf(pow(Settings.heads(Calendar.curve_week(), "normal") / own, power), 1.0)


# Sends a creature in at the edge, its Experience cut by xp_factor(): rounded
# up or down by chance, so a creature worth 1 gives that share on average.
func _send(stats: Dictionary) -> void:
	_top_run = _top_run + 1 if int(stats["level"]) >= TOP_LEVEL else 0
	EnemyFactory.join_crowd(stats)
	var factor := xp_factor()
	if factor < 1.0:
		var share := int(stats["xp"]) * factor
		stats["xp"] = floori(share) + (1 if Rng.randf() < share - floorf(share) else 0)
	_spawn.call(stats, edge_position())


## How many creatures each of the horde's waves brings: pandora.per_wave on
## Normal, scaled by the difficulty's heads against Normal's.
func horde_size() -> int:
	return roundi(float(_rules["pandora"]["per_wave"]) * Settings.heads(Calendar.curve_week())
			/ maxf(Settings.heads(Calendar.curve_week(), "normal"), 0.001))


# Pandora's Box's horde: horde_size() creatures of the terrain, up to max_alive,
# some as stacks. They cost no budget.
func _horde(terrain: String) -> void:
	for i in horde_size():
		if SpatialGrid.count() >= max_alive():
			return
		var stack := _ranked_stack(horde_stack_tier())
		if not stack.is_empty():
			_send(stack["stats"])
			continue
		var raw := pick(terrain)
		if raw.is_empty():
			return
		_send(_one_of(raw)["stats"])


# Spends a wave's budget on creatures for a terrain: each costs its AI value.
# The last one may be bought on credit, which later waves pay off before more
# come.
func _buy(budget: float, terrain: String) -> void:
	_owed += budget
	while _owed > 0.0:
		if SpatialGrid.count() >= max_alive():
			_owed = 0.0
			return
		if _buy_stack():
			continue
		var raw := pick(terrain)
		if raw.is_empty():
			return
		var one := _one_of(raw)
		_owed -= float(one["cost"])
		_send(one["stats"])


## Whether the waves' creatures come a rank higher (Impossible+ from
## plus.next_rank_from).
func next_rank() -> bool:
	return Settings.plus_rule("next_rank_from")


# One creature of its kind for a wave, as {stats, cost}: a single one, or a blue
# stack of them while next_rank() holds.
func _one_of(raw: Dictionary) -> Dictionary:
	if next_rank():
		var count := stack_count("blue")
		var stats := _stack_stats(raw, "blue", count)
		if not stats.is_empty():
			return {"stats": stats, "cost": EnemyFactory.stack_cost(raw, count)}
	return {"stats": EnemyFactory.create(raw), "cost": maxf(float(raw["ai_value"]), 1.0)}


# _stack_of() a tier rolled for the waves, a blue one as a red one while
# next_rank() holds; blue still where no creature is weak enough for a red one.
func _ranked_stack(tier: String) -> Dictionary:
	if tier == "blue" and next_rank():
		var stack := _stack_of("red")
		if not stack.is_empty():
			return stack
	return _stack_of(tier)


# Buys a stack in place of a single creature when the roll says so and there is
# a creature weak enough. A red stack too dear for this Week comes smaller,
# made of the weakest creature. False when none was bought.
func _buy_stack() -> bool:
	var stack := _ranked_stack(stack_tier())
	if stack.is_empty():
		return false
	_owed -= float(stack["cost"])
	_send(stack["stats"])
	return true


## Which stack the horde's next creature is (pandora.stacks): "red", "blue" or
## "" for a single creature, by horde_stack_chance().
func horde_stack_tier() -> String:
	var roll := Rng.randf()
	for tier: String in ["red", "blue"]:
		roll -= horde_stack_chance(tier)
		if roll < 0.0:
			return tier
	return ""


## The chance that the horde's next creature is a stack of the tier: from its
## "slow" value with no enemy defeated lately to its "fast" one at pace_full
## defeats a second (pandora.stacks), and per_day more each Day since the Box was
## opened.
func horde_stack_chance(tier: String) -> float:
	var stacks: Dictionary = _rules.get("pandora", {}).get("stacks", {})
	if stacks.is_empty():
		return 0.0
	var chance: Dictionary = stacks.get(tier, {})
	var share := clampf(defeat_pace() / maxf(float(stacks["pace_full"]), 0.1), 0.0, 1.0)
	return minf(lerpf(float(chance.get("slow", 0.0)), float(chance.get("fast", 0.0)), share)
			+ float(chance.get("per_day", 0.0)) * horde_days(), 1.0)


## Days since Pandora's Box was opened; 0 on that Day and while it is shut.
func horde_days() -> int:
	return maxi(Calendar.day - _pandora_from, 0) if pandora else 0


## What the stacks' size ("size") or blows ("damage") are multiplied by for the
## Days since the Box was opened: pandora.stacks' <what>_per_day, compounding.
func horde_growth(what: String) -> float:
	var stacks: Dictionary = _rules.get("pandora", {}).get("stacks", {})
	return minf(pow(float(stacks.get(what + "_per_day", 1.0)), horde_days()), HORDE_GROWTH_MOST)


## Enemies the Hero has defeated a second, over pandora.stacks.pace_seconds.
func defeat_pace() -> float:
	var seconds := float(_rules.get("pandora", {}).get("stacks", {}).get("pace_seconds", 10.0))
	var since := GameClock.now() - seconds
	while not _defeats.is_empty() and _defeats[0] < since:
		_defeats.pop_front()
	return _defeats.size() / maxf(seconds, 0.1)


# Notes each defeat for the Hero's pace (Pandora's stacks).
func _on_creature_died(_creature_id: String, _at: Vector2, _xp: int) -> void:
	_defeats.append(GameClock.now())
	defeat_pace()  # Drops the old ones, so the list stays short.


# A stack of the tier as {stats, cost}, or {} for none ("" or no creature weak
# enough).
func _stack_of(tier: String) -> Dictionary:
	if tier.is_empty():
		return {}
	var choices := _stack_choices(tier)
	if choices.is_empty():
		return {}
	var weaker: Array = choices[0]
	var count: int = choices[1]
	if lower_due():
		weaker = _lower_stack(tier, count)
		if weaker.is_empty():
			return {}
	var raw: Dictionary = weaker[Rng.randi_range(0, weaker.size() - 1)]
	var stats := _stack_stats(raw, tier, count)
	if stats.is_empty():
		return {}
	return {"stats": stats, "cost": EnemyFactory.stack_cost(raw, count)}


# A stack's stats, grown with the Days since Pandora's Box was opened (more
# creatures in it, harder blows). What it costs a wave doesn't grow.
func _stack_stats(raw: Dictionary, tier: String, count: int) -> Dictionary:
	var stats := EnemyFactory.create_stack(raw, tier, roundi(count * horde_growth("size")), week_creature)
	if not stats.is_empty():
		stats["damage"] *= horde_growth("damage")
		stats["min_damage"] *= horde_growth("damage")
	return stats


# The creatures below level 7 a stack of this tier and count may be made of. A
# blue one's keep blue_growth's least_worth as a share of the dearest of them.
func _lower_stack(tier: String, count: int) -> Array:
	var lower := _lower(stack_creatures(tier, count))
	if tier != "blue":
		return lower
	var least := float(_rules.get("stacks", {}).get("blue_growth", {}).get(Settings.difficulty, {}).get("least_worth", 0.0))
	var dearest := 0.0
	for creature: Dictionary in lower:
		dearest = maxf(dearest, float(creature["ai_value"]))
	return lower.filter(func(creature: Dictionary) -> bool: return float(creature["ai_value"]) >= dearest * least)


# What a stack of the tier is drawn from now, as [creatures, count], or [] for
# no creature weak enough.
func _stack_choices(tier: String) -> Array:
	var count := stack_count(tier)
	var weaker := stack_creatures(tier, count)
	if weaker.is_empty() and tier == "red":
		var weakest := 0.0
		for creature: Dictionary in _creatures:
			if creature["id"] != week_creature["id"]:
				var worth := maxf(float(creature["ai_value"]), 1.0)
				weakest = worth if weakest == 0.0 else minf(weakest, worth)
		var least := int(EnemyFactory.stack_rules().get(tier, {}).get("count", [1, 1])[0])
		count = floori(_stack_worth(tier) / maxf(weakest, 1.0))
		if count < least:
			return []
		weaker = stack_creatures(tier, count)
	return [] if weaker.is_empty() else [_dear_enough(weaker, tier, count), count]


## The creatures this Week's waves may bring on a terrain, without rolling: the
## Week's, those at home there and those of the stacks the difficulty has.
func may_come(terrain: String) -> Array:
	if week_creature.is_empty():
		return []
	var result: Array = [week_creature]
	result.append_array(locals(terrain))
	var stacks: Dictionary = _rules.get("stacks", {})
	for tier: String in ["blue", "red"]:
		# A blue stack a rank higher is a red one, before red ones come by themselves.
		var from := "blue" if next_rank() else tier
		if Calendar.curve_week() < int(stacks.get("from_week", {}).get(from, 1)):
			continue
		if _grown_chance(tier) > 0.0 or crowded() or pandora:
			var choices := _stack_choices(tier)
			if not choices.is_empty():
				result.append_array(choices[0])
	return result
