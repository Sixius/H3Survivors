class_name ChestManager
extends Node
## HoMM3's treasure chests: they appear just off screen during a run, and one the
## Hero reaches offers Gold or Experience, or now and then holds an artifact.
## Settings are in balance.json under "chests".

const BALANCE_PATH := "res://data/balance.json"
const PILE := preload("res://scenes/resource_pile.tscn")
const ART := "ui/chest"

## The Hero reached a chest. outcome is {gold, experience}, or {artifact: true}.
signal opened(outcome: Dictionary)

var _hero: Hero
var _world: Node
var _rules: Dictionary = {}
var _pool := NodePool.new(PILE)
var _chests: Array[Sprite2D] = []
var _next_at := 0.0
## Whether a point is on a place on the map (MapObjectManager.covers): a chest
## laid there is tried further off screen. Unset, none is.
var blocked: Callable
## Chests placed, and opened, so far in this run.
var _placed := 0
var _opened := 0


## Chests appear in world.
func setup(hero: Hero, world: Node) -> void:
	_hero = hero
	_world = world
	_placed = 0
	_opened = 0
	var rules: Variant = JsonFile.load_field(BALANCE_PATH, "chests")
	if rules is Dictionary:
		_rules = rules
	_next_at = GameClock.now() + _rules.get("first_delay", 0.0)
	set_process(not _rules.is_empty())


## How many tiles further out a chest is tried when the clear spot beside a road
## would bring it back on screen.
const OUTWARD_TRIES := 6


## A chest at a point. With too many about, the oldest goes. outward, when given,
## is the way off screen: a chest moved off a road or scenery that would come
## back into view, or onto a place on the map, is tried further that way instead.
func drop(at: Vector2, outward := Vector2.ZERO) -> void:
	if _chests.size() >= int(_rules["max_chests"]):
		_pool.release(_chests.pop_front())
	# Never on a road or among scenery: beside it instead.
	if _hero != null and _hero.map != null:
		var spot := _hero.map.open_spot(at)
		if outward != Vector2.ZERO:
			for step in OUTWARD_TRIES:
				if not _in_view(spot) and not (blocked.is_valid() and blocked.call(spot)):
					break
				spot = _hero.map.open_spot(at + outward.normalized() * _hero.map.tile * (step + 1))
		at = spot
	var node: PileSprite = _pool.take(_world)
	# On whole pixels, as the ground is, or it shivers against it as the view moves.
	node.position = at.round()
	node.show_art(ART)
	_chests.append(node)


## Where the chests lie now (for the minimap).
func positions() -> PackedVector2Array:
	var result := PackedVector2Array()
	for chest in _chests:
		result.append(chest.position)
	return result


## What the next chest opened holds, from the run's seed and its number.
func next_outcome() -> Dictionary:
	var outcomes: Array = _rules["outcomes"]
	var total: float = _rules["artifact_weight"]
	for outcome: Dictionary in outcomes:
		total += outcome["weight"]
	var roll := _roll(_opened, "content") * total
	_opened += 1
	for outcome: Dictionary in outcomes:
		roll -= outcome["weight"]
		if roll < 0.0:
			return outcome
	return {"artifact": true}


## What a chest holds when it has no artifact to give.
func plain_outcome() -> Dictionary:
	return _rules["outcomes"][0]


# Lays the chests due by now just off screen, and opens any the Hero has reached.
func _process(_delta: float) -> void:
	if _hero == null or not _hero.is_alive():
		return
	while GameClock.now() >= _next_at:
		_next_at += _rules["interval"]
		var direction := Vector2.from_angle(_roll(_placed, "direction") * TAU)
		_placed += 1
		var at := ResourceManager.off_screen(get_viewport(), _hero, direction, _rules["margin"])
		# Near the map's edge that is on the Hero's other side.
		drop(at, at - _hero.position)
	var radius := _hero.stats.get_stat("pickup_radius")
	for i in range(_chests.size() - 1, -1, -1):
		if _chests[i].position.distance_to(_hero.position) <= radius:
			_open(i)


## Opens the chest whose picture lies within slack pixels of a point, wherever
## the Hero is. True when there was one.
func take_at(at: Vector2, slack: float) -> bool:
	for i in range(_chests.size() - 1, -1, -1):
		if ResourceManager.reach_of(_chests[i], at) <= slack:
			_open(i)
			return true
	return false


# Takes a chest off the map and says what it held.
func _open(index: int) -> void:
	_pool.release(_chests[index])
	_chests.remove_at(index)
	AudioDB.play_sfx("sfx/chest")
	opened.emit(next_outcome())


# Whether a point is on the screen round the Hero.
func _in_view(at: Vector2) -> bool:
	var view := get_viewport().get_visible_rect().size
	return Rect2(_hero.position - view / 2.0, view).has_point(at)


# From 0 up to, but not reaching, 1. Rng's sequence is left alone.
func _roll(number: int, key: String) -> float:
	return posmod(hash([Rng.current_seed, "chest", number, key]), 1000000) / 1000000.0


# The pool's waiting chests are not in the tree, so they are freed here.
func _exit_tree() -> void:
	_pool.clear()
