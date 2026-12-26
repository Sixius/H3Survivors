class_name ResourceManager
extends Node
## Piles of resources appear just off screen during a run. The Hero has to ride
## within "reach" of the pile's picture (pickup_radius is for Experience). What they take is
## added to what they own at once, so it is kept however the run ends.
## The Towns' halls and Estates add gold at the start of each Day. Settings are in
## balance.json under "resources".

const BALANCE_PATH := "res://data/balance.json"
const PILE := preload("res://scenes/resource_pile.tscn")
const ART := "ui/resource_pile/"
## How many pickup sounds the game has.
const PICKUP_SOUNDS := 7
## Ways round the view tried for a pile clear of scenery.
const OPEN_TRIES := 12

## A pile was picked up: what it came to after the gold bonus and the difficulty.
signal picked_up(resource: String, amount: int)

## (Vector2) -> bool: whether something else stands there (a map place). Unset:
## nothing does.
var blocked: Callable
## Resource -> amount picked up in this run.
var collected: Dictionary = {}
## Piles picked up, for taking the sounds in turn.
var _picked := 0

var _hero: Hero
var _world: Node
var _rules: Dictionary = {}
var _pool := NodePool.new(PILE)
## Of {"node": Sprite2D, "resource": String, "amount": int}.
var _piles: Array[Dictionary] = []
var _next_at := 0.0
## Piles made so far in this run.
var _count := 0


## Piles appear in world.
func setup(hero: Hero, world: Node) -> void:
	_hero = hero
	_world = world
	collected = {}
	_count = 0
	var rules: Variant = JsonFile.load_field(BALANCE_PATH, "resources")
	if rules is Dictionary:
		_rules = rules
	_next_at = GameClock.now() + _rules.get("first_delay", 0.0)
	set_process(not _rules.is_empty())
	if not Events.day_started.is_connected(_on_day_started):
		Events.day_started.connect(_on_day_started)
	if not Events.week_started.is_connected(_on_week_started):
		Events.week_started.connect(_on_week_started)


## A pile at a point. With too many about, the one furthest from the Hero goes.
## A kept pile (a Seer's trail) stays until picked up and counts for nothing.
func drop(resource: String, amount: int, at: Vector2, kept := false) -> void:
	var loose := range(_piles.size()).filter(func(i: int) -> bool: return not _piles[i].get("kept", false))
	if not kept and loose.size() >= int(_rules["max_piles"]):
		var furthest: int = loose[0]
		for i: int in loose:
			if _hero.position.distance_squared_to(_piles[i]["node"].position) \
					> _hero.position.distance_squared_to(_piles[furthest]["node"].position):
				furthest = i
		_remove(furthest)
	# Never on or under scenery.
	if _hero != null and _hero.map != null:
		at = _hero.map.open_spot(at)
	var node: PileSprite = _pool.take(_world)
	# On whole pixels, as the ground is, or it shivers against it as the view moves.
	node.position = at.round()
	node.show_art(ART + resource)
	_piles.append({"node": node, "resource": resource, "amount": amount, "kept": kept})


## What is lying around, as {"node", "resource", "amount"}.
func piles() -> Array[Dictionary]:
	return _piles


# Lays the piles due by now just off screen, and picks up those the Hero reaches.
func _process(_delta: float) -> void:
	if _hero == null or not _hero.is_alive():
		return
	while GameClock.now() >= _next_at:
		_next_at += _rules["interval"]
		_appear()
	var reach: float = _rules["reach"]
	for i in range(_piles.size() - 1, -1, -1):
		var pile := _piles[i]
		if reach_of(pile["node"], _hero.position) <= reach:
			take_pile(pile["resource"], pile["amount"])
			_remove(i)


## Takes the pile whose picture lies within slack pixels of a point, wherever the
## Hero is. True when there was one.
func take_at(at: Vector2, slack: float) -> bool:
	for i in range(_piles.size() - 1, -1, -1):
		var pile := _piles[i]
		if reach_of(pile["node"], at) <= slack:
			take_pile(pile["resource"], pile["amount"])
			_remove(i)
			return true
	return false


## The winning moment: every pile in view is picked up and flies into the Hero
## (VictorySweep), with one pickup sound. Returns how many.
func sweep(view: Rect2, seconds: float) -> int:
	var swept := 0
	for i in range(_piles.size() - 1, -1, -1):
		var pile := _piles[i]
		var node: Sprite2D = pile["node"]
		if not view.has_point(node.position):
			continue
		pick_up(pile["resource"], pile["amount"])
		_piles.remove_at(i)
		VictorySweep.fly(self, node, _hero, seconds, _pool.release.bind(node))
		swept += 1
	if swept > 0:
		AudioDB.play_sfx("sfx/pickup_%d" % (_picked % PICKUP_SOUNDS + 1))
		_picked += 1
	return swept


## How far a point is from a pile's picture: 0 on it. The picture may stand above
## its place (its offset), as what springs out of a hole does.
static func reach_of(node: Sprite2D, at: Vector2) -> float:
	var half := node.texture.get_size() / 2.0 if node.texture != null else Vector2.ZERO
	return ((at - node.position - node.offset).abs() - half).max(Vector2.ZERO).length()


# Rolled from the run's seed and the pile's number, so the creatures' random
# sequence is left alone.
func _appear() -> void:
	var number := _count
	_count += 1
	var weights: Dictionary = _rules["weights"]
	var total := 0.0
	for resource: String in weights:
		total += weights[resource]
	var roll := _roll(number, "kind") * total
	var chosen: String = weights.keys().back()
	for resource: String in weights:
		roll -= weights[resource]
		if roll < 0.0:
			chosen = resource
			break
	var amounts: Array = _rules["amounts"][chosen]
	var step := int(_rules["gold_step"]) if chosen == "gold" else 1
	var steps := int(amounts[1]) / step - int(amounts[0]) / step + 1
	var amount := (int(amounts[0]) / step + int(_roll(number, "amount") * steps)) * step
	# Off screen and clear of scenery: other ways round the view until one is.
	# Failing that, the first whose nearest open ground is still off screen.
	var view := get_viewport().get_visible_rect().size
	var seen := Rect2(_hero.position - view / 2.0, view)
	var spots: Array[Vector2] = []
	for attempt in OPEN_TRIES:
		var direction := Vector2.from_angle(_roll(number, "direction%d" % attempt) * TAU)
		spots.append(off_screen(get_viewport(), _hero, direction, _rules["margin"]))
	var at := spots[0]
	if _hero.map != null:
		var free := func(spot: Vector2) -> bool: return not (blocked.is_valid() and blocked.call(spot))
		var open := spots.filter(func(spot: Vector2) -> bool: return _hero.map.open_spot(spot) == spot and free.call(spot))
		if open.is_empty():
			open = spots.map(func(spot: Vector2) -> Vector2: return _hero.map.open_spot(spot)).filter(
					func(spot: Vector2) -> bool: return not seen.has_point(spot) and free.call(spot))
		if not open.is_empty():
			at = open[0]
	drop(chosen, amount, at)


## A point just outside the view around the Hero, the given way, or the opposite
## way where that is off the map.
static func off_screen(viewport: Viewport, hero: Hero, direction: Vector2, margin: float) -> Vector2:
	var half: Vector2 = viewport.get_visible_rect().size / 2.0 + Vector2.ONE * margin
	var reach := minf(half.x / maxf(absf(direction.x), 0.001), half.y / maxf(absf(direction.y), 0.001))
	var at := hero.position + direction * reach
	return hero.map.mirror_inside(at, hero.position) if hero.map != null else at


## What an amount found in a run comes to. The difficulty changes gold.
func worth(resource: String, amount: int) -> int:
	if resource != "gold":
		return amount
	return roundi(amount * Settings.difficulty_multipliers().get("gold_mult", 1.0))


## Adds what that comes to, to what is owned and what this run has gathered.
func gain(resource: String, amount: int) -> void:
	amount = worth(resource, amount)
	collected[resource] = int(collected.get(resource, 0)) + amount
	SaveData.add_resource(resource, amount)


## A pile picked up: gains it, shows it over the Hero's head and plays the
## next of the game's pickup sounds (in turn, so Rng is left alone).
func take_pile(resource: String, amount: int) -> void:
	pick_up(resource, amount)
	AudioDB.play_sfx("sfx/pickup_%d" % (_picked % PICKUP_SOUNDS + 1))
	_picked += 1


## Gains a find on the map and shows it over the Hero's head.
func pick_up(resource: String, amount: int) -> void:
	picked_up.emit(resource, worth(resource, amount))
	gain(resource, amount)


## Adds an amount as it is, with no skill's bonus: what mines add at the end.
func add_bonus(resource: String, amount: int) -> void:
	collected[resource] = int(collected.get(resource, 0)) + amount
	SaveData.add_resource(resource, amount)


# Each Day: the Town's gold (hall, Estates, a gold specialty) and the daily
# income of artifacts.
func _on_day_started(_day: int) -> void:
	if _hero == null or not _hero.is_alive():
		return
	# The Hero's own Town's hall, Estates and a gold specialty (Clavius).
	var gold := TownRules.gold_per_day(_hero.town) + roundi(_hero.stats.get_stat("gold_per_day"))
	if gold > 0:
		gain("gold", gold)
	_give_income("income_per_day")


# Each Week: the Resource Silo, the weekly income of artifacts, and resource
# specialties on their Weeks.
func _on_week_started(week: int) -> void:
	if _hero != null and _hero.is_alive():
		# The Hero's own Town's Resource Silo, as it is.
		var silo := TownRules.income_per_week(_hero.town)
		for resource: String in silo:
			add_bonus(resource, silo[resource])
		# Its Mystic Pond and Treasury, as they are.
		var special := TownSpecials.week_income(_hero.town, func(key: String) -> float:
			return _roll(week, key), int(collected.get("gold", 0)))
		for resource: String in special:
			add_bonus(resource, special[resource])
		_give_income("income_per_week")
		_give_specialty(week)


# A resource specialty (Rissa's Mercury): its amount every specialty_weeks Weeks,
# as it is, with no skill's bonus. The Secondary Hero's counts too.
func _give_specialty(week: int) -> void:
	var every := int(_rules.get("specialty_weeks", 0))
	if every <= 0 or (week - 1) % every != 0:
		return
	for entry: Dictionary in _hero.skills.specialties():
		if not String(entry.get("resource", "")).is_empty():
			add_bonus(entry["resource"], int(entry.get("amount", 1)))


# Endless Purse, Cart of Ore and the like, as they are, with no skill's bonus.
func _give_income(field: String) -> void:
	var income: Dictionary = _hero.artifacts.income(field)
	for resource: String in income:
		add_bonus(resource, income[resource])


## From 0 up to, but not reaching, 1.
func _roll(number: int, key: String) -> float:
	return posmod(hash([Rng.current_seed, "resource", number, key]), 1000000) / 1000000.0


# Takes a pile off the map, back into the pool.
func _remove(index: int) -> void:
	_pool.release(_piles[index]["node"])
	_piles.remove_at(index)


# The pool's waiting piles are not in the tree, so they are freed here.
func _exit_tree() -> void:
	_pool.clear()
