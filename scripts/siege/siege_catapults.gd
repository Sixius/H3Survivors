class_name SiegeCatapults
extends Node2D
## The catapults outside the enemy castle: stage 3 of the siege plan.
##
## Each side has its sites (WorldMap.catapult_sites). The Hero sets up a catapult
## by riding onto an empty one, as long as Ballistics leaves one to set up: its
## level gives the run's count (per_level), and the Blacksmith's Catapult at
## least `bought` (it aims as with no Ballistics). None can be set up before
## first_week (stage 5), and they stand idle once the castle is taken. A catapult stays for the run and
## can't be harmed. After a throw it reloads (reload seconds, with or without the
## Hero). Loaded, it aims while the Hero is in its ring (aim seconds; leaving
## pauses the aim, it doesn't start over) and then throws. No skill changes either time. It throws
## at its own side only: that side's gate first, then a random section still
## standing.
## Each stone hits or misses by the current Ballistics level, from HoMM3's
## ballist.txt, and a hit takes 0, 1 or 2 points off (SiegeCastle.damage).
##
## While it reloads the catapult is drawn darker (reload_tint) with a small bar
## under it filling up (feel.json world_bars.catapult), and its ring is faint.
##
## Flat marks and rings are drawn by this node, under the units. Catapults stand
## among the units; stones and bursts fly above everything.

## Above the castle's strips and the units.
const AIR_Z := 60

## Takes a text to show, as Run.announce.
var announce: Callable = func(_text: String) -> void: pass

## The skills banished in this run (Run.banished), so Ballistics may never come.
var banished: Array[String] = []

var _castle: SiegeCastle
var _hero: Hero
var _rules: Dictionary = {}
## Of {"at": Vector2, "side", "sprite": AnimatedSprite2D or null, "bar":
## WorldBar or null, "loading", "aiming"}: seconds left until it is loaded, and seconds aimed so far.
var _sites: Array[Dictionary] = []
## Of {"at", "from", "to", "section", "hit", "age", "seconds", "sprite"}: stones
## waiting to leave (age below 0) or in the air.
var _stones: Array[Dictionary] = []
## Of {"sprite", "left"}: bursts playing.
var _bursts: Array[Dictionary] = []
var _units: Node2D
var _air := Node2D.new()
## The site the Hero was told has no catapult left, until they ride off it.
var _told := -1
## Glints were drawn last frame (see _sparkling).
var _sparkled := false
## The rings were taken away once the castle was taken.
var _rested := false


## Takes the map's catapult sites, west side first, for this castle and Hero.
func setup(castle: SiegeCastle, map: WorldMap, hero: Hero, units: Node2D, rules: Dictionary) -> void:
	_castle = castle
	_hero = hero
	_units = units
	_rules = rules
	var sites := map.catapult_sites()
	for i in sites.size():
		_sites.append({"at": sites[i], "side": "west" if i < sites.size() / 2 else "east",
				"sprite": null, "bar": null, "loading": 0.0, "aiming": 0.0})
	_air.z_as_relative = false
	_air.z_index = AIR_Z
	add_child(_air)
	queue_redraw()


## Catapults the Hero's Ballistics gives this run, or the Blacksmith's Catapult
## if that gives more.
func allowed() -> int:
	return _count(_rules, _level(), _hero.war_machines.count("catapult") if _hero != null else 0)


## Whether one more Catapult bought would let the Hero set up more than now.
static func more_would_help(hero: Hero) -> bool:
	var rules: Variant = JsonFile.cached_field(SiegeRules.PATH, "catapult")
	if not rules is Dictionary or hero.skills == null:
		return true
	var level := hero.skills.level("ballistics")
	var have := hero.war_machines.count("catapult")
	return _count(rules, level, have + 1) > _count(rules, level, have)


# Catapults to set up at that level of Ballistics with that many bought.
static func _count(rules: Dictionary, level: int, bought: int) -> int:
	var per_level: Array = rules["per_level"]
	return maxi(int(per_level[clampi(level, 0, per_level.size() - 1)]), int(rules.get("bought", 0)) * bought)


## Catapults set up so far.
func placed() -> int:
	return _sites.filter(func(site: Dictionary) -> bool: return site["sprite"] != null).size()


## Where the sites lie on the map, west side first.
func site_points() -> Array[Vector2]:
	var points: Array[Vector2] = []
	for site in _sites:
		points.append(site["at"])
	return points


## Whether a catapult stands on a site.
func has_catapult(index: int) -> bool:
	return index >= 0 and index < _sites.size() and _sites[index]["sprite"] != null


## Whether the run's Week lets catapults be set up yet (none in Week 1: the
## a design rule, so the castle can't be taken that early).
func in_season() -> bool:
	return Calendar.week >= int(_rules["first_week"])


## Whether the Hero's flying creatures stay outside the walls for now
## (flyers_wait): until the Hero has set up a catapult, a gate or section is
## open or the Hero is inside. Never for a Hero who can't get a catapult any
## more: none from Ballistics or the Blacksmith, and no slot left to learn it or
## the skill banished.
func flyers_wait() -> bool:
	if not _rules.get("flyers_wait", false) or _hero == null or _castle.is_taken() or placed() > 0:
		return false
	var ground := _hero.map.siege_ground if _hero.map != null else null
	if ground == null or ground.is_breached() or ground.is_inside(_hero.position):
		return false
	return allowed() > 0 or not "ballistics" in banished and _hero.skills.ids().size() < LevelUpPool.skill_cap(_hero)


## Sets up a catapult on a site, if the Week allows and Ballistics leaves one,
## and the castle still stands. Returns whether it did.
func place(index: int) -> bool:
	if index < 0 or index >= _sites.size() or has_catapult(index) or placed() >= allowed() \
			or not in_season() or _castle.is_taken():
		return false
	var site := _sites[index]
	var sprite := AnimatedSprite2D.new()
	var frames := AssetDB.get_frames(_rules["art"])
	sprite.sprite_frames = frames
	sprite.centered = false
	var first := frames.get_frame_texture("idle", 0)
	var size := first.get_size() if first != null else Vector2.ZERO
	var anchor: Vector2 = (frames.get_meta("anchors", {}) as Dictionary).get("idle", Vector2(size.x / 2.0, size.y))
	sprite.offset = -anchor
	sprite.scale = Vector2.ONE * float(_rules["scale"])
	if site["side"] == "east":
		# Faces the castle: the picture throws to the right.
		sprite.flip_h = true
		sprite.offset.x = anchor.x - size.x
	sprite.position = (site["at"] as Vector2).round()
	sprite.play("idle")
	sprite.animation_finished.connect(func() -> void: sprite.play("idle"))
	_units.add_child(sprite)
	site["sprite"] = sprite
	# Under its feet and the middle of the picture, at the bar's own size whatever the catapult's.
	var bar := WorldBar.new("catapult")
	bar.scale = Vector2.ONE / sprite.scale
	bar.position = Vector2(WorldBar.picture_middle(first, anchor, sprite.flip_h),
			float(JsonFile.feel("world_bars").get("catapult", {}).get("below", 0.0)) / sprite.scale.y)
	sprite.add_child(bar)
	site["bar"] = bar
	site["loading"] = 0.0
	site["aiming"] = 0.0
	_show_reload(site)
	AudioDB.play_sfx(_rules["sound_place"])
	queue_redraw()
	return true


## Throws from a site's catapult now, loaded or not (tests), and starts it
## reloading. Returns whether it threw.
func throw_from(index: int) -> bool:
	if not has_catapult(index):
		return false
	if not _throw(_sites[index]):
		return false
	_sites[index]["loading"] = float(_rules["reload"])
	_sites[index]["aiming"] = 0.0
	_show_reload(_sites[index])
	queue_redraw()
	return true


# A catapult's look for its reload: darker, with its bar filling, until loaded.
func _show_reload(site: Dictionary) -> void:
	var sprite: AnimatedSprite2D = site["sprite"]
	var bar: WorldBar = site["bar"]
	if sprite == null or bar == null:
		return
	var reload := float(_rules["reload"])
	var loading := float(site["loading"]) > 0.0
	var tint := float(_rules.get("reload_tint", 1.0))
	sprite.self_modulate = Color(tint, tint, tint) if loading else Color.WHITE
	bar.visible = loading
	bar.fraction = 1.0 - float(site["loading"]) / reload if reload > 0.0 else 1.0


## A site's catapult: [seconds left reloading, seconds aimed].
func timers(index: int) -> Array[float]:
	return [_sites[index]["loading"], _sites[index]["aiming"]]


## Stones in the air or about to leave.
func stones_flying() -> int:
	return _stones.size()


# Each frame: stones and bursts move on, the sparkle redraws; while the castle
# stands, the Hero sets up catapults on empty sites they ride onto, and loaded
# catapults aim while the Hero is in their ring, then throw.
func _process(delta: float) -> void:
	_fly(delta)
	_burst(delta)
	# The sparkle moves each frame; one more redraw clears it once it stops.
	var sparkling := _sparkling() and _empty_in_view()
	if sparkling or _sparkled:
		queue_redraw()
	_sparkled = sparkling
	# Once the castle is taken, the catapults stand idle.
	if _hero != null and _castle.is_taken() and not _rested:
		_rested = true
		queue_redraw()
	if _hero == null or not _hero.is_alive() or _castle.is_taken():
		return
	var ultimate := _level() > Ultimate.BASE_LEVELS
	var near_any := _sites.any(func(site: Dictionary) -> bool:
		return site["sprite"] != null and (site["at"] as Vector2).distance_to(_hero.position) <= float(_rules["fire_reach"]))
	var on_site := -1
	for i in _sites.size():
		var site := _sites[i]
		var distance := site["at"].distance_to(_hero.position) as float
		if site["sprite"] == null:
			if distance <= float(_rules["place_reach"]):
				on_site = i
				if place(i):
					_place_together(i)
				elif _told != i:
					_told = i
					announce.call(_rules["none_text"] if in_season() else _rules["week_text"])
			continue
		var was_loading: float = site["loading"]
		var was_aiming: float = site["aiming"]
		site["loading"] = maxf(was_loading - delta, 0.0)
		# Ultimate Ballistics: every loaded catapult aims while the Hero is in any one's ring.
		var in_reach := distance <= float(_rules["fire_reach"]) or (ultimate and near_any)
		if site["loading"] <= 0.0 and in_reach and not _marks(site).is_empty():
			site["aiming"] += delta
			if site["aiming"] >= float(_rules["aim"]):
				site["aiming"] = 0.0
				if _throw(site):
					site["loading"] = float(_rules["reload"])
					_throw_together(i)
		if site["loading"] != was_loading or site["aiming"] != was_aiming:
			_show_reload(site)
			queue_redraw()
	if on_site < 0:
		_told = -1


# Empty sites as flat marks (with glints); catapults as rings, faint while
# reloading, the aim filling them.
func _draw() -> void:
	var marker: Array = _rules.get("marker_color", [1, 1, 1, 0.3])
	var ring: Array = _rules.get("ring_color", [1, 1, 1, 0.8])
	for site in _sites:
		if site["sprite"] == null:
			draw_set_transform(site["at"], 0.0, Vector2(1.0, 0.5))
			draw_circle(Vector2.ZERO, float(_rules["marker_radius"]), Color(marker[0], marker[1], marker[2], marker[3]))
			draw_set_transform(Vector2.ZERO)
			if _sparkled:
				# On the flat mark, squashed as it is.
				Sparkle.draw(self, site["at"], Vector2(1.0, 0.5) * float(_rules["marker_radius"]), _rules["sparkle"])
		elif not _castle.is_taken():
			# Faint while reloading, plain when loaded, with the aim filling it.
			var color := Color(ring[0], ring[1], ring[2], ring[3])
			var reach := float(_rules["fire_reach"])
			if site["loading"] > 0.0:
				color.a *= float(_rules["reload_fade"])
			draw_arc(site["at"], reach, 0.0, TAU, 64, color, 2.0)
			if site["aiming"] > 0.0:
				var share := clampf(site["aiming"] / float(_rules["aim"]), 0.0, 1.0)
				draw_arc(site["at"], reach, -PI / 2.0, -PI / 2.0 + TAU * share, 64, Color(color, 1.0), 4.0)


# Glints over empty sites while the castle stands, so they catch the eye.
func _sparkling() -> bool:
	if not _rules.has("sparkle") or _castle == null or _castle.is_taken():
		return false
	return _sites.any(func(site: Dictionary) -> bool: return site["sprite"] == null)


# Whether an empty site's mark is on screen: nobody sees the others glint.
func _empty_in_view() -> bool:
	var viewport := get_viewport()
	var view := (get_global_transform_with_canvas().affine_inverse() * viewport.get_visible_rect()).grow(float(_rules["marker_radius"]) * 2.0)
	return _sites.any(func(site: Dictionary) -> bool: return site["sprite"] == null and view.has_point(site["at"]))


# Ultimate Ballistics: setting up a catapult sets up one on every other empty
# site of its side too, nearest first, as far as the catapults left go.
func _place_together(first: int) -> void:
	if _level() <= Ultimate.BASE_LEVELS:
		return
	var at: Vector2 = _sites[first]["at"]
	var others: Array[int] = []
	for i in _sites.size():
		if i != first and _sites[i]["side"] == _sites[first]["side"] and not has_catapult(i):
			others.append(i)
	others.sort_custom(func(a: int, b: int) -> bool:
		return at.distance_squared_to(_sites[a]["at"]) < at.distance_squared_to(_sites[b]["at"]))
	for i in others:
		if not place(i):
			return


# Ultimate Ballistics: when one catapult throws, every other loaded one throws
# with it, wherever the Hero stands.
func _throw_together(first: int) -> void:
	if _level() <= Ultimate.BASE_LEVELS:
		return
	for i in _sites.size():
		var site := _sites[i]
		if i != first and site["sprite"] != null and float(site["loading"]) <= 0.0 and _throw(site):
			site["loading"] = float(_rules["reload"])
			site["aiming"] = 0.0
			_show_reload(site)


# What still stands on a site's side: the gate and wall sections left to break.
func _marks(site: Dictionary) -> Array:
	return _castle.sections_of(site["side"]).filter(
			func(section: String) -> bool: return not _castle.is_destroyed(section))


# Starts a throw at the side's next mark: each stone rolls to hit by the
# Ballistics level. False when nothing there stands.
func _throw(site: Dictionary) -> bool:
	var marks := _marks(site)
	if marks.is_empty():
		return false
	var accuracy: Dictionary = _rules["accuracy"][clampi(_level(), 0, 3)]
	var sprite: AnimatedSprite2D = site["sprite"]
	sprite.play("attack")
	AudioDB.play_sfx(_rules["sound_throw"])
	var from: Vector2 = site["at"] - Vector2(0.0, float(_rules["release_height"]))
	for stone in int(accuracy["stones"]):
		var section := _aim(marks)
		var chance: float = accuracy["gate"] if section.begins_with("gate_") else accuracy["wall"]
		var hit := Rng.randf() < chance
		var to := _castle.target_point(section)
		if not hit:
			var spread := float(_rules["miss_spread"])
			to += Vector2.from_angle(Rng.randf() * TAU) * lerpf(spread * 0.5, spread, Rng.randf())
		_stones.append({"from": from, "to": to, "section": section, "hit": hit,
				"age": -(float(_rules["release"]) + stone * float(_rules["stone_gap"])), "sprite": null})
	_throw_with_creatures(marks)
	return true


# The Hero's creatures that attack siege walls (Cyclops) throw whenever a
# catapult does, at the same side: one stone each stack, as with the Ballistics
# level the creature has in HoMM3 (abilities.json attacks_walls).
func _throw_with_creatures(marks: Array) -> void:
	var allies: AllyManager = _hero.spellbook.allies if _hero != null and _hero.spellbook != null else null
	if allies == null:
		return
	for ally: Ally in allies.fighters():
		var level := -1
		for ability: String in AllyAbilities.of(ally.creature_id):
			level = maxi(level, int(AllyAbilities.entry(ability).get("ballistics", -1)))
		# One held still (Petrified, Blinded) throws nothing.
		if level < 0 or ally.is_held():
			continue
		var accuracy: Dictionary = _rules["accuracy"][clampi(level, 0, 3)]
		var section := _aim(marks)
		var hit := Rng.randf() < float(accuracy["gate"] if section.begins_with("gate_") else accuracy["wall"])
		var to := _castle.target_point(section)
		if not hit:
			var spread := float(_rules["miss_spread"])
			to += Vector2.from_angle(Rng.randf() * TAU) * lerpf(spread * 0.5, spread, Rng.randf())
		ally.sprite.shoot_at(to - ally.position)
		_stones.append({"from": ally.position - Vector2(0.0, float(_rules["release_height"])), "to": to,
				"section": section, "hit": hit, "level": level, "age": -float(_rules["release"]), "sprite": null})


# Where a stone goes: the gate while it stands, then a section still standing,
# the one nearest to breaking first (ties at random). A mark the hitting stones
# already in the air will break counts as broken, so stones thrown together
# spread over what is left instead of all falling on one.
# With Ultimate Ballistics the barrage spreads over the gate and the walls
# alike: each stone goes to a mark the fewest stones in the air fly at, the gate
# first of equals.
func _aim(marks: Array) -> String:
	var needed: Dictionary[String, int] = {}
	var aimed: Dictionary[String, int] = {}
	for section: String in marks:
		needed[section] = _castle.points_left(section)
		aimed[section] = 0
	for stone in _stones:
		if needed.has(stone["section"]):
			aimed[stone["section"]] += 1
			if stone["hit"]:
				needed[stone["section"]] -= _sure_points(stone)
	var open := marks.filter(func(section: String) -> bool: return needed[section] > 0)
	if open.is_empty():
		open = marks
	if _level() > Ultimate.BASE_LEVELS:
		var least := INF
		for section: String in open:
			least = minf(least, aimed[section])
		open = open.filter(func(section: String) -> bool: return aimed[section] == least)
	if open[0].begins_with("gate_"):
		return open[0]
	var fewest := INF
	for section: String in open:
		fewest = minf(fewest, needed[section])
	var weakest := open.filter(func(section: String) -> bool: return needed[section] == fewest)
	return weakest[Rng.randi_range(0, weakest.size() - 1)]


# The points a hitting stone takes off at least (2 at Expert); 1 where it may be none.
func _sure_points(stone: Dictionary) -> int:
	var odds: Array = _rules["accuracy"][clampi(int(stone.get("level", _level())), 0, 3)]["damage"]
	return 2 if float(odds[0]) + float(odds[1]) <= 0.0 else 1


# Each stone waits its turn, then flies in an arc and lands.
func _fly(delta: float) -> void:
	var seconds := float(_rules.get("stone_seconds", 1.0))
	for stone: Dictionary in _stones.duplicate():
		stone["age"] += delta
		if stone["age"] < 0.0:
			continue
		if stone["sprite"] == null:
			var sprite := AnimatedSprite2D.new()
			sprite.sprite_frames = AssetDB.get_frames(_rules["stone"])
			sprite.play("idle")
			_air.add_child(sprite)
			stone["sprite"] = sprite
		var t := minf(stone["age"] / seconds, 1.0)
		var lift := sin(t * PI) * float(_rules["stone_height"])
		(stone["sprite"] as Node2D).position = (stone["from"] as Vector2).lerp(stone["to"], t) - Vector2(0.0, lift)
		if t >= 1.0:
			(stone["sprite"] as Node).queue_free()
			_stones.erase(stone)
			_land(stone)


# A stone lands: a hit takes 0 to 2 points off its section; a burst and sound
# either way.
func _land(stone: Dictionary) -> void:
	var section: String = stone["section"]
	var hit: bool = stone["hit"] and not _castle.is_destroyed(section)
	if hit:
		# A creature's stone hits as its own Ballistics level does.
		var accuracy: Dictionary = _rules["accuracy"][clampi(int(stone.get("level", _level())), 0, 3)]
		var points: int = Rng.pick_weighted([0, 1, 2], accuracy["damage"])
		_castle.damage(section, points)
	AudioDB.play_sfx(_rules["sound_hit"] if hit else _rules["sound_miss"])
	var sprite := AnimatedSprite2D.new()
	var frames := AssetDB.get_frames(_rules["hit"])
	sprite.sprite_frames = frames
	sprite.position = stone["to"]
	sprite.scale = Vector2.ONE * (1.0 if hit else float(_rules["miss_scale"]))
	sprite.play("idle")
	_air.add_child(sprite)
	var fps := maxf(frames.get_animation_speed("idle"), 1.0)
	_bursts.append({"sprite": sprite, "left": frames.get_frame_count("idle") / fps})


# Frees each landing burst once it has played.
func _burst(delta: float) -> void:
	for burst: Dictionary in _bursts.duplicate():
		burst["left"] -= delta
		if burst["left"] <= 0.0:
			(burst["sprite"] as Node).queue_free()
			_bursts.erase(burst)


# The Hero's Ballistics level, 0 without it.
func _level() -> int:
	return _hero.skills.level("ballistics") if _hero != null and _hero.skills != null else 0
