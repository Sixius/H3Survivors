class_name MapObjectManager
extends Node
## Places on the adventure map: mines to flag, shrines, forts and the like, from
## data/map_objects.json. Most are laid with the map when the run starts; some
## drift in just off screen during the run, as chests do. Riding within reach of
## one visits it, and its behavior (scripts/map_objects/behaviors/) does the rest.
##
## Rolls are hashed from the run's seed, so Rng's sequence is left alone.

const PATH := "res://data/map_objects.json"
## No tile: what _spot gives when a place has nowhere to stand.
const NO_CELL := Vector2i(-1, -1)
## Open tiles kept between two places' ground, however near they are laid.
const FOOTPRINT_GAP := 1
## Effect type -> behavior. A new kind of place is a script here and a line below.
const BEHAVIORS := {
	"give_resources": preload("res://scripts/map_objects/behaviors/give_resources.gd"),
	"upgrade_allies": preload("res://scripts/map_objects/behaviors/upgrade_allies.gd"),
	"capture": preload("res://scripts/map_objects/behaviors/capture.gd"),
	"learn_spell": preload("res://scripts/map_objects/behaviors/learn_spell.gd"),
	"free_hero": preload("res://scripts/map_objects/behaviors/free_hero.gd"),
	"raise_primary": preload("res://scripts/map_objects/behaviors/raise_primary.gd"),
	"reveal_puzzle": preload("res://scripts/map_objects/behaviors/reveal_puzzle.gd"),
	"creature_bank": preload("res://scripts/map_objects/behaviors/creature_bank.gd"),
	"pull_experience": preload("res://scripts/map_objects/behaviors/pull_experience.gd"),
	"timed_boost": preload("res://scripts/map_objects/behaviors/timed_boost.gd"),
	"loot": preload("res://scripts/map_objects/behaviors/loot.gd"),
	"dig_quest": preload("res://scripts/map_objects/behaviors/dig_quest.gd"),
	"open_shop": preload("res://scripts/map_objects/behaviors/open_shop.gd"),
	"raise_spell": preload("res://scripts/map_objects/behaviors/raise_spell.gd"),
	"learn_skill": preload("res://scripts/map_objects/behaviors/learn_skill.gd"),
	"wish_shop": preload("res://scripts/map_objects/behaviors/wish_shop.gd"),
	"reveal_map": preload("res://scripts/map_objects/behaviors/reveal_map.gd"),
	"open_pandora": preload("res://scripts/map_objects/behaviors/open_pandora.gd"),
	"buy_level": preload("res://scripts/map_objects/behaviors/buy_level.gd"),
	"sell_artifacts": preload("res://scripts/map_objects/behaviors/sell_artifacts.gd"),
	"hire_creatures": preload("res://scripts/map_objects/behaviors/hire_creatures.gd"),
}

## A place wants a window. Answer it with answer(site, choice).
signal window_requested(site: MapSite, request: Dictionary)
## The Hero visited a place (its id in map_objects.json).
signal visited(place_id: String)
## The Market of Wishes became a place (its id in map_objects.json).
signal wished(place_id: String)

var hero: Hero
var allies: AllyManager
var resources: ResourceManager
var experience: ExperienceManager
## Shows a line of text over the map for a while: func(text: String).
var announce: Callable = func(_text: String) -> void: pass
## Shows a short line as plain text over the Hero's head for a while: func(text: String).
var note: Callable = func(_text: String) -> void: pass
## Puts an enemy on the map: func(stats: Dictionary, at: Vector2) -> Creature, as
## Run.spawn_creature. Creature banks set their guards with it; unset, they have none.
var spawn: Callable
## Finds an artifact of a class for the Hero, hopping out at a spot on the map:
## func(artifact_class: String, at: Vector2, place: String) -> bool, as
## Run.give_artifact. The Wagon and the creature banks use it; unset, their
## artifacts are passed by.
var give_artifact: Callable
## The skills banished in this run (Run.banished): no place draws them.
var banished: Array[String] = []
## Sets resource piles springing out of a hole to be picked up:
## func(piles: Array[Dictionary], at: Vector2, number: int), piles as
## [{resource, amount}] and number keeping each hole's hops apart. A Seer's
## treasure uses it; unset, the piles are picked up at once.
var drop_piles: Callable
## Lays a resource pile that stays until picked up:
## func(resource: String, amount: int, at: Vector2). A Seer's trail uses it;
## unset, there is no trail.
var lay_pile: Callable
## Shows that a place raised one of the Hero's spells: func(spell_id: String).
## The Scholar uses it; unset, nothing is shown.
var spell_upgraded: Callable
## Shows that a place changed the Hero's Luck or Morale:
## func(stat: String, amount: int). Unset, nothing is shown.
var stat_changed: Callable
## Shows the whole map on the minimap, the whole puzzle map and the arrows to
## buried treasure: func(). The Cartographer uses it; unset, nothing is shown.
var reveal_map: Callable
## Hands the Hero an artifact as one picked up, kept for the Town and told:
## func(artifact_id: String). The Black Market uses it; unset, a bought artifact
## goes on the Hero alone.
var take_artifact: Callable
## Pandora's Box is opened: the horde comes for the rest of the run and each
## Day from now counts score_mult times in the score: func(score_mult: float).
## Unset, nothing happens.
var open_pandora: Callable

## Every place in this run, in the order placed.
var sites: Array[MapSite] = []

var _world: Node
var _rules: Dictionary = {}
## The entries that may appear in this run (see MapObjectBehavior.can_appear).
var _entries: Array = []
var _behaviors: Dictionary = {}
var _placed := 0
var _drifted: Array[MapSite] = []
var _drift_count := 0
var _next_drift := 0.0
## Drifting places that have turned up this run, by id (for per_run).
var _drifted_ids: Dictionary = {}
## Entries with every_weeks whose Week has come, waiting for a clear spot off screen.
var _due: Array[Dictionary] = []
## Timed boosts on the Hero: source -> {until (GameClock), fade_text}.
var _boosts: Dictionary = {}
## Places to lay again elsewhere: [{entry, day}], each on its Day (a Market of
## Wishes a Week after it became a shop).
var _returns: Array[Dictionary] = []
## Places laid again so far, each with rolls of its own.
var _returned := 0
## The Market of Wishes' wishes granted in this run, by wish id: each once a run.
var wishes_granted: Array[String] = []
## The run has ended: no ambient loops, whatever still runs.
var _run_over := false


## Every entry in map_objects.json.
static func entries() -> Array:
	var objects: Variant = JsonFile.cached_field(PATH, "objects")
	return objects if objects is Array else []


## An entry by id, or {} for none.
static func find(id: String) -> Dictionary:
	for entry: Dictionary in entries():
		if entry["id"] == id:
			return entry
	return {}


## Whether a drifting entry with every_weeks turns up as that Week starts: each
## time every_weeks Weeks have passed (Weeks 3, 5, 7 for 2), never in Week 1.
static func arrives_in_week(entry: Dictionary, week: int) -> bool:
	var every := int(entry.get("every_weeks", 0))
	return every > 0 and week > 1 and (week - 1) % every == 0


## Lays the map's places in world and starts the drifting ones.
func setup(run_hero: Hero, world: Node, run_allies: AllyManager, run_resources: ResourceManager,
		run_experience: ExperienceManager) -> void:
	hero = run_hero
	_world = world
	allies = run_allies
	resources = run_resources
	experience = run_experience
	var rules: Variant = JsonFile.load_field(PATH, "rules")
	if not rules is Dictionary:
		set_process(false)
		return
	_rules = rules
	for type: String in BEHAVIORS:
		var behavior: MapObjectBehavior = BEHAVIORS[type].new()
		behavior.manager = self
		_behaviors[type] = behavior
	_entries = []
	for entry: Dictionary in entries():
		var behavior: MapObjectBehavior = _behaviors.get(entry["effect"]["type"])
		if behavior == null or not behavior.can_appear(entry):
			continue
		if entry.has("difficulties") and not Settings.difficulty in entry["difficulties"]:
			continue
		var count := behavior.run_count(entry)
		if count != int(entry.get("count", 0)):
			entry = entry.duplicate()
			entry["count"] = count
		_entries.append(entry)
	if hero.map != null:
		for spot in layout(hero.map, Rng.current_seed, _entries, _rules):
			place(spot["entry"], spot["position"])
	_next_drift = GameClock.now() + _rules["drift"]["first_delay"]
	# One whose research is bought in the Hero's Town's Mage Guild is there on Day 1.
	for entry: Dictionary in _entries:
		if entry.has("day_one_research") and MageGuild.has(hero.town, entry["day_one_research"]):
			_due.append(entry)
	if not Events.week_started.is_connected(_on_week_started):
		Events.week_started.connect(_on_week_started)
	if not Events.run_ended.is_connected(_on_run_ended):
		Events.run_ended.connect(_on_run_ended)
	if not Events.day_started.is_connected(_on_day_started):
		Events.day_started.connect(_on_day_started)
	_returns.clear()
	_returned = 0
	wishes_granted.clear()


# The loops stop with the run, under the Victory or Defeat screen too.
func _on_run_ended(_result: String, _stats: Dictionary) -> void:
	_run_over = true
	AudioDB.set_ambient({})


## Lays a new place of that entry on its Day, at a new spot on the map, as the
## places laid with the map are (a Market of Wishes that became a shop).
func return_later(entry: Dictionary, day: int) -> void:
	_returns.append({"entry": entry, "day": day})


# Places due back today are laid again, each where there is room.
func _on_day_started(day: int) -> void:
	for waiting: Dictionary in _returns.duplicate():
		if day >= int(waiting["day"]) and lay_elsewhere(waiting["entry"]) != null:
			_returns.erase(waiting)


## A place of that entry at a new spot on the map, apart from the others and on
## open ground; null when the map has no room for it.
func lay_elsewhere(entry: Dictionary) -> MapSite:
	if hero == null or hero.map == null:
		return null
	var map := hero.map
	var cells: Array[Vector2i] = []
	var taken: Array[Rect2i] = []
	_grounds(cells, taken)
	_returned += 1
	var cell := _spot(map, [Rng.current_seed, "map_object_return", entry["id"], _returned],
			entry.get("distance", [0.0, 1.0]), entry.get("size", [1, 1]), _rules, cells, taken)
	if cell == NO_CELL:
		return null
	return place(entry, map.middle_of(cell))


## A place of that entry on open ground near a point, tiles [least, most] tiles
## away, never over another's ground; with no room there, on the nearest open
## ground past least (up to the rules' near_reach times most away), and only then elsewhere
## on the map. Null when the map has no room at all.
func lay_near(entry: Dictionary, at: Vector2, tiles: Array) -> MapSite:
	if hero == null or hero.map == null:
		return null
	var map := hero.map
	var cells: Array[Vector2i] = []
	var taken: Array[Rect2i] = []
	_grounds(cells, taken)
	_returned += 1
	var size: Array = entry.get("size", [1, 1])
	var middle := map.cell_at(at)
	for attempt in int(_rules.get("tries", 60)):
		var key := [Rng.current_seed, "map_object_near", entry["id"], _returned, attempt]
		var far := lerpf(float(tiles[0]), float(tiles[1]), _hashed(key + ["far"]))
		var cell := middle + Vector2i((Vector2.from_angle(_hashed(key + ["angle"]) * TAU) * far).round())
		if _fits(map, cell, size) and not overlaps(cell, size, taken):
			return place(entry, map.middle_of(cell))
	var nearest := _nearest_open(map, middle, size, float(tiles[0]), float(tiles[1]) * float(_rules.get("near_reach", 4)), taken)
	if nearest != NO_CELL:
		return place(entry, map.middle_of(nearest))
	return lay_elsewhere(entry)


# The open tile nearest to middle, at least least and at most most tiles away,
# where a place of that size fits apart from the others. NO_CELL when none.
static func _nearest_open(map: WorldMap, middle: Vector2i, size: Array, least: float, most: float,
		taken: Array[Rect2i]) -> Vector2i:
	var best := NO_CELL
	var best_far := INF
	var reach := ceili(most)
	for y in range(middle.y - reach, middle.y + reach + 1):
		for x in range(middle.x - reach, middle.x + reach + 1):
			var cell := Vector2i(x, y)
			var far := Vector2(cell - middle).length()
			if far < least or far > most or far >= best_far:
				continue
			if _fits(map, cell, size) and not overlaps(cell, size, taken):
				best = cell
				best_far = far
	return best


# Every place's tile and ground, for laying another apart from them.
func _grounds(cells: Array[Vector2i], taken: Array[Rect2i]) -> void:
	for site in sites:
		var cell := hero.map.cell_at(site.position)
		cells.append(cell)
		taken.append(footprint(cell, site.entry.get("size", [1, 1])))


# Used places with "refresh": "week" fill again, and those whose ready_week
# (the Hill Fort's refresh_weeks) has come. Places with every_weeks are due.
func _on_week_started(week: int) -> void:
	for entry: Dictionary in _entries:
		if entry["placement"] == "drift" and arrives_in_week(entry, week) and not entry in _due:
			_due.append(entry)
	for site in sites:
		if not site.used:
			continue
		if site.entry["effect"].get("refresh", "") == "week" \
				or (site.state.has("ready_week") and week >= int(site.state["ready_week"])):
			site.state.erase("ready_week")
			site.refill()


## Where the map's places go: [{entry, position}], the same for the same seed.
## Each stands on open ground (no scenery, no road, not over the Grail) between
## its distance shares of the way to the edge, apart from the others. The fewest
## go first. None is left out: one that finds no spot that far from the others
## stands nearer to them, or elsewhere on the map (see _spot).
## Creature banks go before all, one of every kind (see _lay_banks).
static func layout(map: WorldMap, run_seed: int, objects: Array, rules: Dictionary) -> Array[Dictionary]:
	var wanted := objects.filter(func(entry: Dictionary) -> bool:
		return entry["placement"] == "map" and int(entry.get("count", 0)) > 0)
	wanted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["count"]) < int(b["count"]) or (a["count"] == b["count"] and a["id"] < b["id"]))
	var cells: Array[Vector2i] = []
	# The ground each place laid so far stands on, so none is laid over another.
	var taken: Array[Rect2i] = []
	var result: Array[Dictionary] = []
	var corners: Variant = rules.get("bank_corners")
	if corners is Dictionary:
		var banks := wanted.filter(func(entry: Dictionary) -> bool:
			return entry["effect"]["type"] == "creature_bank")
		if not banks.is_empty():
			wanted = wanted.filter(func(entry: Dictionary) -> bool: return not entry in banks)
			_lay_banks(map, run_seed, banks, rules, corners, cells, taken, result)
	for entry: Dictionary in wanted:
		var distance: Array = entry.get("distance", [0.0, 1.0])
		var size: Array = entry.get("size", [1, 1])
		for i in int(entry["count"]):
			var cell := _spot(map, [run_seed, "map_object", entry["id"], i], distance, size, rules, cells, taken)
			if cell != NO_CELL:
				cells.append(cell)
				taken.append(footprint(cell, size))
				result.append({"entry": entry, "position": map.middle_of(cell)})
	return result


# A tile for a place. First by the rules' tries at the full spacing from the
# others. On a crowded map it may then stand nearer (the rules' closer shares of
# the spacing, each with as many tries), then takes the open tile of its ring
# farthest from the others, and at last such a tile anywhere on the map. Never
# over another's ground. NO_CELL only when the map has no open ground left for it.
static func _spot(map: WorldMap, key: Array, distance: Array, size: Array, rules: Dictionary,
		cells: Array[Vector2i], taken: Array[Rect2i]) -> Vector2i:
	var start := map.cell_at(Vector2.ZERO)
	var half := map.size / 2.0
	var clear: float = rules["start_clear"]
	for share: float in [1.0] + rules.get("closer", []):
		# At least a tile apart, so no two stand on one spot.
		var spacing := maxf(float(rules["spacing"]) * share, 1.0)
		for attempt in int(rules["tries"]):
			# The first round's rolls are as they were before places could stand nearer.
			var roll: Array = key + ([attempt] if share == 1.0 else [attempt, "closer", share])
			var angle := _hashed(roll + ["angle"]) * TAU
			var far := lerpf(distance[0], distance[1], _hashed(roll + ["far"])) * half
			var cell := start + Vector2i((Vector2.from_angle(angle) * far).round())
			if Vector2(cell - start).length() < clear or not _fits(map, cell, size) or overlaps(cell, size, taken):
				continue
			if cells.any(func(other: Vector2i) -> bool: return Vector2(other - cell).length() < spacing):
				continue
			return cell
	var in_ring := _farthest(map, size, clear, cells, taken, func(offset: Vector2) -> bool:
		return offset.length() >= distance[0] * half and offset.length() <= distance[1] * half)
	return in_ring if in_ring != NO_CELL else _farthest(map, size, clear, cells, taken, Callable())


# The open tile for a place that is farthest from the places laid so far, among
# those whose offset from the start (in tiles) allowed takes; every tile
# outside the start's clearing with no allowed. NO_CELL when there is none.
static func _farthest(map: WorldMap, size: Array, clear: float, cells: Array[Vector2i],
		taken: Array[Rect2i], allowed: Callable) -> Vector2i:
	var start := map.cell_at(Vector2.ZERO)
	var best := NO_CELL
	var best_apart := 0.0
	for y in map.size:
		for x in map.size:
			var cell := Vector2i(x, y)
			var offset := Vector2(cell - start)
			if offset.length() < clear or (allowed.is_valid() and not allowed.call(offset)) \
					or not _fits(map, cell, size) or overlaps(cell, size, taken):
				continue
			var apart := INF
			for other in cells:
				apart = minf(apart, Vector2(other - cell).length())
			if apart > best_apart:
				best_apart = apart
				best = cell
	return best


# Every kind of creature bank, once each: the four strongest (effect.least_waves)
# one towards each of the map's four corners, which one where shuffled by the
# seed; the rest round the middle, spread evenly over the directions between.
# With fewer than four kinds, they repeat in the corners.
static func _lay_banks(map: WorldMap, run_seed: int, banks: Array, rules: Dictionary,
		corners: Dictionary, cells: Array[Vector2i], taken: Array[Rect2i], result: Array[Dictionary]) -> void:
	var kinds := banks.duplicate()
	kinds.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var first := float(a["effect"].get("least_waves", 0.0))
		var second := float(b["effect"].get("least_waves", 0.0))
		return first > second or (first == second and a["id"] < b["id"]))
	var shuffle := func(a: Dictionary, b: Dictionary) -> bool:
		return _hashed([run_seed, "bank_kind", a["id"]]) < _hashed([run_seed, "bank_kind", b["id"]])
	var strong := kinds.slice(0, 4)
	strong.sort_custom(shuffle)
	for corner in 4:
		_lay_bank(map, [run_seed, "bank_corner", corner], strong[corner % strong.size()],
				PI / 4.0 + corner * PI / 2.0, PI / 4.0, rules, corners, cells, taken, result)
	var easy := kinds.slice(4)
	easy.sort_custom(shuffle)
	for i in easy.size():
		_lay_bank(map, [run_seed, "bank_middle", i], easy[i], i * TAU / easy.size(), PI / easy.size(),
				rules, corners, cells, taken, result)


# One creature bank in a direction, within cone degrees of it and the bank's own
# distance shares. Where that finds no spot it tries again at any distance up to
# the edge (fallback_distance), then takes the open tile within side (an angle to
# either hand) farthest from the other places, and at last any such tile.
static func _lay_bank(map: WorldMap, roll: Array, entry: Dictionary, direction: float, side: float, rules: Dictionary,
		corners: Dictionary, cells: Array[Vector2i], taken: Array[Rect2i], result: Array[Dictionary]) -> void:
	var start := map.cell_at(Vector2.ZERO)
	var half := map.size / 2.0
	var cone := minf(deg_to_rad(float(corners["cone_degrees"])), side * 2.0)
	var size: Array = entry.get("size", [1, 1])
	var found := NO_CELL
	for distance: Array in [entry.get("distance", [0.0, 1.0]), corners["fallback_distance"]]:
		for attempt in int(rules["tries"]):
			var key := roll + [distance, attempt]
			var angle := direction + (_hashed(key + ["angle"]) - 0.5) * cone
			var far := lerpf(distance[0], distance[1], _hashed(key + ["far"])) * half
			var cell := start + Vector2i((Vector2.from_angle(angle) * far).round())
			if Vector2(cell - start).length() < rules["start_clear"] or not _fits(map, cell, size) \
					or overlaps(cell, size, taken):
				continue
			if cells.any(func(other: Vector2i) -> bool: return Vector2(other - cell).length() < rules["spacing"]):
				continue
			found = cell
			break
		if found != NO_CELL:
			break
	if found == NO_CELL:
		var towards := Vector2.from_angle(direction)
		found = _farthest(map, size, rules["start_clear"], cells, taken, func(offset: Vector2) -> bool:
			return absf(towards.angle_to(offset)) <= side)
	if found == NO_CELL:
		found = _farthest(map, size, rules["start_clear"], cells, taken, Callable())
	if found != NO_CELL:
		cells.append(found)
		taken.append(footprint(found, size))
		result.append({"entry": entry, "position": map.middle_of(found)})


## The tiles a place of size (wide, high) standing on cell covers: its foot is
## the middle of the bottom row, as _fits reads it.
static func footprint(cell: Vector2i, size: Array) -> Rect2i:
	var width := int(size[0])
	var height := int(size[1])
	return Rect2i(cell.x - width / 2, cell.y - height + 1, width, height)


## Whether a place of size standing on cell would come within FOOTPRINT_GAP
## tiles of any of the ground in taken.
static func overlaps(cell: Vector2i, size: Array, taken: Array[Rect2i]) -> bool:
	var ground := footprint(cell, size).grow(FOOTPRINT_GAP)
	return taken.any(func(other: Rect2i) -> bool: return ground.intersects(other))


## The places standing on each other's ground: [[a, b]] for each pair, for the
## debug command and the checks. None should be.
func overlapping() -> Array:
	var result: Array = []
	if hero == null or hero.map == null:
		return result
	var grounds: Array[Rect2i] = []
	for site in sites:
		grounds.append(footprint(hero.map.cell_at(site.position), site.entry.get("size", [1, 1])))
	for i in sites.size():
		for j in range(i + 1, sites.size()):
			if grounds[i].intersects(grounds[j]):
				result.append([sites[i], sites[j]])
	return result


## Whether a point lies on a place's drawn body (MapSite.body), or within margin
## pixels of it.
func on_body(at: Vector2, margin := 0.0) -> bool:
	return sites.any(func(site: MapSite) -> bool:
		return Rect2(site.position + site.body().position, site.body().size).grow(margin).has_point(at))


## Whether a point lies on a place's ground, or within margin tiles of it.
func covers(at: Vector2, margin := 0) -> bool:
	if hero == null or hero.map == null:
		return false
	var cell := hero.map.cell_at(at)
	return sites.any(func(site: MapSite) -> bool:
		return footprint(hero.map.cell_at(site.position), site.entry.get("size", [1, 1])) \
				.grow(margin).has_point(cell))


# Open ground for size tiles, wide and high, standing on cell, outside the
# castle's patch, off rivers and off the Grail's tile.
static func _fits(map: WorldMap, cell: Vector2i, size: Array) -> bool:
	var width := int(size[0])
	for y in range(-int(size[1]) + 1, 1):
		for x in range(-width / 2, width - width / 2):
			var at := cell + Vector2i(x, y)
			if not map.has_cell(at) or not map.cover_of(at).is_empty() or not map.road_of(at).is_empty() \
					or not map.river_of(at).is_empty() or map.in_siege(at) or at == map.grail_spot:
				return false
	return true


## A place of that entry, standing at a point.
func place(entry: Dictionary, at: Vector2) -> MapSite:
	var site := MapSite.new()
	at = _on_map(entry, at)
	# On whole pixels, as the ground is, or it shivers against it as the view moves.
	site.position = at.round()
	var art: String = entry["art"]
	if hero != null and hero.map != null:
		art = entry.get("terrain_art", {}).get(hero.map.terrain_of(hero.map.cell_at(at)), art)
	# Some get another look, whatever the ground (the red Obelisk).
	if entry.has("rare_art") and roll(_placed, "rare_art") < float(entry["rare_art"]["chance"]):
		art = entry["rare_art"]["art"]
	var tile := float(hero.map.tile) if hero != null and hero.map != null else 32.0
	site.setup(entry, art, _rules, _placed, tile)
	_placed += 1
	_world.add_child(site)
	sites.append(site)
	return site


# The nearest spot to at where all of a place's ground (its size in tiles, its
# foot at the middle of the bottom edge) lies on the map, never out on the
# mountains around it: drifting places appear just off screen and the debug
# commands place beside the Hero, both of which may be past the edge.
func _on_map(entry: Dictionary, at: Vector2) -> Vector2:
	if hero == null or hero.map == null or not hero.map.bounds.has_area():
		return at
	var tile := float(hero.map.tile)
	var ground: Array = entry.get("size", [1, 1])
	var half := float(ground[0]) * tile / 2.0
	var bounds: Rect2 = hero.map.bounds
	return Vector2(clampf(at.x, bounds.position.x + half, bounds.end.x - half),
			clampf(at.y, bounds.position.y + float(ground[1]) * tile, bounds.end.y))


## The part of the Hero's body that touches places, standing at a point: its
## body box less rules.hero_top_cut of its height off the top.
func hero_touch_box(at: Vector2 = hero.position) -> Rect2:
	var box := hero.body_box(at)
	var cut := box.size.y * float(_rules.get("hero_top_cut", 0.0))
	return Rect2(box.position + Vector2(0.0, cut), box.size - Vector2(0.0, cut))


## The shared rules in map_objects.json, once set up.
func rules() -> Dictionary:
	return _rules


## The behavior that runs a place.
func behavior_of(site: MapSite) -> MapObjectBehavior:
	return _behaviors.get(site.entry["effect"]["type"])


# Each frame: boosts running out, the ambient loops, drifting and due places,
# then every place's behavior, told whether the Hero touches it; places that
# leave once used go.
func _process(delta: float) -> void:
	_end_boosts()
	if hero == null or not hero.is_alive() or _run_over:
		AudioDB.set_ambient({})
		return
	AudioDB.set_ambient(ambient_levels())
	_drift()
	_arrive()
	# Once a frame, not once a place: no place moves the Hero.
	var touch_box := hero_touch_box()
	for site in sites:
		if site.used or site.waiting:
			continue
		var near := site.touches(touch_box)
		if site.leave_first:
			# Left only once clear by leave_margin, so a Hero on the edge (a
			# body box that changes with the frame) doesn't visit twice.
			if near or site.touches(touch_box.grow(float(_rules.get("leave_margin", 0.0)))):
				continue
			site.leave_first = false
		var behavior := behavior_of(site)
		if behavior != null:
			behavior.update(site, near, delta)
	# Places that leave once used up (the Scholar) go now, not while they are run.
	for i in range(sites.size() - 1, -1, -1):
		# Not while its window is open: the answer goes to the place.
		if sites[i].used and not sites[i].waiting and sites[i].entry.get("leaves", false):
			_play_removal(sites[i])
			_drifted.erase(sites[i])
			_remove(sites[i])


## The places' ambient loops as the Hero hears them now, {sound id: share of
## full volume}: each place's entry's ambient by its tiles from the Hero
## (rules.ambient), the nearest place of a sound setting its level.
func ambient_levels() -> Dictionary:
	var levels := {}
	var rules: Dictionary = _rules.get("ambient", {})
	if hero == null or rules.is_empty():
		return levels
	var steps: Array = rules["distances"]
	var tile := float(hero.map.tile) if hero.map != null else 32.0
	var at := hero.position
	var step_count := steps.size()
	var heard := step_count * tile
	for site in sites:
		# Most are too far off to hear by either axis alone, whatever they are.
		if absf(at.x - site.position.x) > heard + site.ground_size.x or absf(at.y - site.position.y) > heard + site.ground_size.y:
			continue
		var id: String = site.entry.get("ambient", "")
		if id == "":
			continue
		var tiles := tiles_off(site, at, tile)
		if tiles < step_count:
			levels[id] = maxf(float(levels.get(id, 0.0)), float(rules["volume"]) * float(steps[tiles]))
	return levels


## Whole tiles between a point and a place's ground (its size above its foot),
## counted as a king moves: 0 on it.
static func tiles_off(site: MapSite, at: Vector2, tile: float) -> int:
	var size: Array = site.entry.get("size", [1, 1])
	var half := float(size[0]) * tile / 2.0
	var dx := maxf(absf(at.x - site.position.x) - half, 0.0)
	var dy := maxf(maxf(site.position.y - float(size[1]) * tile - at.y, at.y - site.position.y), 0.0)
	return int(ceilf(maxf(dx, dy) / tile))


# A place going from the map plays one of its removal_sounds, rolled.
func _play_removal(site: MapSite) -> void:
	var sounds: Array = site.entry.get("removal_sounds", [])
	if not sounds.is_empty():
		var at := roll(site.number, "removal%d" % site.refills)
		AudioDB.play_sfx(sounds[mini(int(at * sounds.size()), sounds.size() - 1)])


## The player clicked the map at a point (Ultimate Scouting): the place drawn
## there within slack pixels, the frontmost first, is visited as if the Hero
## stood by it. True when there was one that can be.
func call_at(at: Vector2, slack: float) -> bool:
	var front: MapSite = null
	for site in sites:
		if not site.used and not site.waiting and site.body_area().grow(slack).has_point(at) \
				and (front == null or site.position.y > front.position.y):
			front = site
	var behavior := behavior_of(front) if front != null else null
	if behavior == null:
		return false
	behavior.called(front)
	return true


## Whether any of a place's body is in view round the Hero.
func on_screen(site: MapSite) -> bool:
	return site.is_inside_tree() and hero != null and hero.view_rect().intersects(site.body_area())


## Visits a place now: shows its window, if it has one. Until the Hero rides
## out of reach it won't be visited again.
func visit(site: MapSite) -> void:
	var behavior := behavior_of(site)
	if behavior == null or site.used or site.waiting:
		return
	site.leave_first = true
	var request := behavior.visit(site)
	visited.emit(String(site.entry.get("id", "")))
	if site.entry.has("sound"):
		AudioDB.play_sfx(site.entry["sound"])
	if not request.is_empty():
		site.waiting = true
		window_requested.emit(site, request)


## Shows a place's window from its answer to the last one (the Market of
## Time's second question). Answer it with answer(site, choice).
func ask(site: MapSite, request: Dictionary) -> void:
	site.waiting = true
	window_requested.emit(site, request)


## The answer to a window: a choice's id, or "" for OK or Decline.
func answer(site: MapSite, choice: String) -> void:
	if not site.waiting:
		return
	site.waiting = false
	behavior_of(site).answered(site, choice)


## What the places add to the run's totals when it ends, as {resource: amount}.
func run_bonus(collected: Dictionary) -> Dictionary:
	var total := {}
	for type: String in _behaviors:
		var of_type: Array[MapSite] = []
		of_type.assign(sites.filter(func(site: MapSite) -> bool: return site.entry["effect"]["type"] == type))
		var bonus: Dictionary = _behaviors[type].run_bonus(of_type, collected)
		for resource: String in bonus:
			total[resource] = int(total.get(resource, 0)) + int(bonus[resource])
	return total


## The mines held, by the resource they add to: {resource: {mines, share}}, share
## being the part of the run's total they add together (0.2 for two at 10%).
func held_mines() -> Dictionary:
	var held := {}
	var mult := hero.skills.mine_mult() if hero != null else 1.0
	for site in sites:
		var effect: Dictionary = site.entry["effect"]
		if site.owned and effect.has("resource") and effect.has("run_bonus"):
			var row: Dictionary = held.get_or_add(effect["resource"], {"mines": 0, "share": 0.0})
			row["mines"] += 1
			row["share"] += float(effect["run_bonus"]) * mult
	return held


## Obelisks visited (x) and laid (y) this run.
func obelisks() -> Vector2i:
	return BEHAVIORS["reveal_puzzle"].visited(sites)


## The Seer's Huts whose treasure is still buried, quest given, nearest the
## Hero first.
func dig_quests() -> Array[MapSite]:
	var open: Array[MapSite] = _behaviors["dig_quest"].open_quests() if _behaviors.has("dig_quest") else []
	if hero != null:
		open.sort_custom(func(a: MapSite, b: MapSite) -> bool:
			return _quest_distance(a) < _quest_distance(b))
	return open


## Buries the treasure of every Seer's Hut not visited yet, as visiting would
## (the Cartographer).
func bury_treasures() -> void:
	for site in sites:
		if site.entry["effect"]["type"] == "dig_quest" and not site.used:
			_behaviors["dig_quest"].bury(site)


# How far the Hero is from a Seer's buried spot (squared, for sorting).
func _quest_distance(site: MapSite) -> float:
	return hero.position.distance_squared_to(hero.map.middle_of(site.state["quest"]["cell"])) \
			if hero.map != null else 0.0


## What the Seer's maps show, for the minimap: the land round each treasure
## still buried, as rectangles of size pixels round the spot. None while
## Settings.minimap_seer_area is off.
func seer_areas(size: Vector2) -> Array[Rect2]:
	var areas: Array[Rect2] = []
	if Settings.minimap_seer_area:
		for site in dig_quests():
			areas.append(Rect2(hero.map.middle_of(site.state["quest"]["cell"]) - size / 2.0, size))
	return areas


## A dig at a tile: digs up a Seer's treasure buried within reach of it. Returns
## whether one was found.
func dig_up(cell: Vector2i) -> bool:
	return _behaviors.has("dig_quest") and _behaviors["dig_quest"].dig_up(cell)


## Shows the Seer's map again for a Hut with its quest, as touching the Hut
## does: the HUD's button.
func show_seer_map(site: MapSite) -> void:
	if site.used or site.waiting or not site.state.has("quest"):
		return
	site.waiting = true
	window_requested.emit(site, _behaviors["dig_quest"].seer_map(site, site.entry["effect"]["again_text"]))


## How many places with an effect of that type the map holds; those of one id
## only, when it is given.
func count_sites(type: String, id := "") -> int:
	return sites.filter(func(site: MapSite) -> bool:
		return site.entry["effect"]["type"] == type and id in ["", site.entry["id"]]).size()


## How many creature banks' guards were beaten this run (of that bank's id, when given).
func banks_beaten(id := "") -> int:
	return sites.filter(func(site: MapSite) -> bool:
		return site.state.get("beaten", false) and id in ["", site.entry["id"]]).size()


## Takes what the banks beaten and not yet visited hold (of that bank's id, when
## given), with no window: the run was won by beating them. The artifacts hop out
## by the bank, or by the Hero where it stands outside view.
func take_bank_rewards(id: String, view: Rect2) -> void:
	for site in sites:
		if site.state.get("beaten", false) and not site.used and id in ["", site.entry["id"]]:
			_behaviors["creature_bank"].take_reward(site, site.position if view.has_point(site.position) else hero.position)


## How many Seers' treasures were dug up this run.
func treasures_dug() -> int:
	return sites.filter(func(site: MapSite) -> bool:
		return site.entry["effect"]["type"] == "dig_quest" and site.used and site.state.has("quest")).size()


## How many places fly the Hero's flag.
func owned_count() -> int:
	return sites.filter(func(site: MapSite) -> bool: return site.owned).size()


# A drifting place now and then, just off screen, the oldest going when too many.
func _drift() -> void:
	var drift: Dictionary = _rules["drift"]
	while GameClock.now() >= _next_drift:
		_next_drift += drift["interval"]
		var pool := _entries.filter(func(entry: Dictionary) -> bool:
			return entry["placement"] == "drift" and drift_weight(entry) > 0.0)
		if pool.is_empty():
			continue
		var weights := pool.map(drift_weight)
		var entry: Dictionary = pool[_pick(weights, roll(_drift_count, "drift_kind"))]
		var angle := roll(_drift_count, "drift_direction") * TAU
		_drift_count += 1
		var leaving: MapSite = _drifted.front() if _drifted.size() >= int(drift["max"]) else null
		# None clear, none this time.
		var site := _place_off_screen(entry, angle, leaving)
		if site != null:
			if leaving != null:
				_remove(_drifted.pop_front())
			_drifted.append(site)
			_drifted_ids[entry["id"]] = int(_drifted_ids.get(entry["id"], 0)) + 1


# A place of entry just off screen: round the screen from angle until a side is
# clear of every place but leaving. Null when none is clear.
func _place_off_screen(entry: Dictionary, angle: float, leaving: MapSite) -> MapSite:
	var drift: Dictionary = _rules["drift"]
	var others := sites.filter(func(site: MapSite) -> bool: return site != leaving)
	var steps := int(drift["directions"])
	for step in steps:
		var direction := Vector2.from_angle(angle + TAU * step / steps)
		var at := ResourceManager.off_screen(get_viewport(), hero, direction, drift["margin"])
		if clear_spot(hero.map, at, entry, others, _rules):
			return place(entry, at)
	return null


# The places whose Week has come (every_weeks) turn up just off screen, apart
# from the weighted drift and its limit. One with no clear side waits and tries
# again. Earlier ones still unused stay, so several may stand on the map.
func _arrive() -> void:
	for entry: Dictionary in _due.duplicate():
		var angle := roll(Calendar.week, "arrive/" + String(entry["id"])) * TAU
		if _place_off_screen(entry, angle, null) != null:
			_due.erase(entry)


## How likely a drifting entry is to be the next one now: its weight, nothing
## once it has turned up per_run times, and with gold_weight [full, none] in full
## while the Gold owned is below full, falling evenly to nothing at none.
func drift_weight(entry: Dictionary) -> float:
	if entry.has("per_run") and int(_drifted_ids.get(entry["id"], 0)) >= int(entry["per_run"]):
		return 0.0
	var weight := float(entry.get("weight", 0.0))
	if entry.has("gold_weight"):
		weight *= gold_share(int(SaveData.resources().get("gold", 0)), entry["gold_weight"])
		if weight < 0.0001:
			weight = 0.0
	return weight


## 1 below full, 0 from none, evenly between.
static func gold_share(gold: int, range_: Array) -> float:
	var full := float(range_[0])
	var none := float(range_[1])
	if none <= full:
		return 1.0 if gold < full else 0.0
	return clampf((none - gold) / (none - full), 0.0, 1.0)


## A boost on the Hero for some seconds of GameClock: stat raised by percent
## (0.25 is +25%), or with stat "invulnerable", no damage taken. Another from the
## same source starts the time again rather than adding to it. fade_text is
## announced when it runs out, and warn_text (with %d for the seconds left)
## warn_seconds before that.
func boost(source: String, stat: String, percent: float, seconds: float, fade_text := "",
		warn_text := "", warn_seconds := 0.0, kind := "percent") -> void:
	var until := GameClock.now() + seconds
	if stat == "invulnerable":
		hero.shield_until(until, source)
	else:
		hero.stats.remove_modifiers(source)
		hero.stats.add_modifier(source, stat, kind, percent)
	_boosts[source] = {"until": until, "amount": percent, "fade_text": fade_text,
			"warn_text": warn_text if seconds > warn_seconds else "", "warn_at": until - warn_seconds}


## Shows a change to the Hero's Luck or Morale over their head; other stats
## show nothing.
func show_stat_change(stat: String, amount: int) -> void:
	if stat in ["luck", "morale"] and stat_changed.is_valid():
		stat_changed.call(stat, amount)


## Seconds of GameClock left on a boost, 0 when it is not on.
func boost_left(source: String) -> float:
	if not _boosts.has(source):
		return 0.0
	return maxf(float(_boosts[source]["until"]) - GameClock.now(), 0.0)


## What a boost gives while it is on (its percent or points); -INF when it isn't.
func boost_amount(source: String) -> float:
	return float(_boosts[source]["amount"]) if boost_left(source) > 0.0 else -INF


# Warns before boosts run out, then takes those that have off and says so.
func _end_boosts() -> void:
	for source: String in _boosts.keys():
		var warning: String = _boosts[source]["warn_text"]
		if not warning.is_empty() and GameClock.now() >= float(_boosts[source]["warn_at"]):
			_boosts[source]["warn_text"] = ""
			var left := ceili(float(_boosts[source]["until"]) - GameClock.now())
			if left > 0:
				announce.call(warning % left if "%d" in warning else warning)
		if GameClock.now() < float(_boosts[source]["until"]):
			continue
		var fade: String = _boosts[source]["fade_text"]
		_boosts.erase(source)
		if hero != null:
			hero.stats.remove_modifiers(source)
		if not fade.is_empty():
			announce.call(fade)


## Whether a drifting place of that entry may stand at a point: on open ground
## (as layout's places, when there is a map) and spacing tiles from every other place.
static func clear_spot(map: WorldMap, at: Vector2, entry: Dictionary, others: Array, rules: Dictionary) -> bool:
	var tile := float(map.tile) if map != null else 32.0
	if map != null and not _fits(map, map.cell_at(at), entry.get("size", [1, 1])):
		return false
	var apart := float(rules["spacing"]) * tile
	# A plain loop: run for every side tried while a place waits for one, each frame.
	for site: MapSite in others:
		if not (site.position.distance_to(at) >= apart):
			return false
	return true


# Takes a place off the map for good.
func _remove(site: MapSite) -> void:
	sites.erase(site)
	site.get_parent().remove_child(site)
	site.queue_free()


## From 0 up to, but not reaching, 1: the same for the same seed, number and key.
func roll(number: int, key: String) -> float:
	return _hashed([Rng.current_seed, "map_object", number, key])


# From 0 up to 1, fixed by the key.
static func _hashed(key: Array) -> float:
	return posmod(hash(key), 1000000) / 1000000.0


# An index in proportion to the weights.
static func _pick(weights: Array, at: float) -> int:
	var total := 0.0
	for weight: float in weights:
		total += weight
	var left := at * total
	for i in weights.size():
		left -= weights[i]
		if left < 0.0:
			return i
	return weights.size() - 1


# The run is over: the loops stop and the lists let go of the places.
func _exit_tree() -> void:
	AudioDB.set_ambient({})
	sites.clear()
	_drifted.clear()
	_due.clear()
	_boosts.clear()
