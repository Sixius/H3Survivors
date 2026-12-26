class_name SiegeGarrison
extends Node
## The enemy castle's defenders and towers: stage 4 of the siege plan.
##
## The garrison wakes the first time the Hero comes near the castle: as many
## creatures of the castle's town as the run's Week gives (stronger and more of
## them as it goes on), each at a post inside the walls. How each fights is
## GarrisonBehavior's. While the Hero is near, the keep sends out one more every
## few seconds until the garrison is back to its full size for the Week (none
## while the Hero stands at the keep, stage 6). Where dwellings stand in the
## courtyard (SiegeCastle) they send the defenders instead, each its own
## creature on its own timer: the keep's pace shared out by the creatures'
## growth, so as many come as before and in the same mix. A timer that has run
## out waits while the garrison is full, and all of them stand still while the
## Hero is at the keep. The
## keep and towers shoot arrows at the Hero or the nearest ally. Waves everywhere
## come at a share of their size while the Hero is near (wave_share). Dead
## defenders stay dead until the trickle replaces them. Kills give what wave
## enemies give, as they are made the same way. Until the walls are breached
## the trickle comes much faster (trickle_unbreached) and those it sends give
## only a share of their Experience (unbreached_xp). The more
## Towns are unlocked, the bigger, stronger and more often upgraded the garrison
## and the harder the arrows (by_towns), up to all of them.
##
## In each tower stands the town's shooter, inside its battlement as in the
## battle: idling, and turning to shoot with each arrow.
##
## Once the castle is taken, while the Hero stays near it the Hero's own Town's
## tower shooter stands in each tower and shoots the nearest enemy in reach; it
## goes a few seconds after the Hero leaves (towers.own).

## The box a tower's shooter is drawn in, round its feet, in battlefield pixels:
## wide and tall enough for any creature; only its bottom edge (the cut) clips.
const CLIP_HALF_WIDTH := 200.0
const CLIP_HEIGHT := 300.0
## How much of a tower shooter over its battlement is measured for its body's
## middle (AssetDB.body_middle), in battlefield pixels.
const WAIST := 24.0

## Takes (stats, position) and returns the Creature, as Run.spawn_creature.
var spawn: Callable
## Whose positions the towers may shoot at besides the Hero's; null for none.
var allies: AllyManager
## Where the towers' arrows fly; null leaves the towers silent.
var shots: EnemyShots
## The rules under "garrison" in siege.json.
var rules: Dictionary = {}
## Where the trickle comes out of the keep, and where walkers head for to get
## back inside.
var door := Vector2.ZERO
## The keep's flag: no trickle while the Hero stands at the keep. Null for none.
var keep: SiegeKeep
## The Experience the Hero's next level takes now (ExperienceManager.level_need),
## for xp_soft_cap; null gives every defender's Experience in full.
var level_need: Callable
## How much of by_towns applies: SiegeRules.unlock_share of the Towns unlocked.
var towns_share := 0.0

var _map: WorldMap
var _castle: SiegeCastle
var _hero: Hero
var _town := ""
## The castle on the map.
var _box := Rect2()
## The castle's mirror line on the map, splitting the west towers from the east.
var _middle_x := 0.0
var _members: Array[Creature] = []
## Those its Archangels and Pit Lords raised, by their serial then (a pooled
## creature may come back as another): no part of the garrison, but they fall with it.
var _raised: Dictionary[Creature, int] = {}
var _awake := false
## Taken by the Hero (stage 5): no defenders, towers or trickle any more.
var _fallen := false
var _next_trickle := 0.0
## How far each dwelling's timer has run towards its next defender (0 to 1), by
## creature level, and the game time they were last moved on (below 0: not yet).
var _dwelling_progress: Dictionary[int, float] = {}
var _dwellings_at := -1.0
## The Week and full size the garrison was last filled for, and whether the Hero
## has been away from the castle since (refresh()).
var _filled_week := 0
var _filled_size := 0
var _left := false
## The AI value of all who have held the castle, slain or not, and of each
## defender: the Gold for taking it goes by it, each place once. Those sent out
## during the siege don't count, or they could be waited for, nor do those who
## take their places in a later Week.
var guarded_value := 0.0
## Hero levels' worth of Experience its slain gave so far (xp_soft_cap),
## and the part of a point still owed.
var _xp_levels := 0.0
var _xp_owed := 0.0
var _values: Dictionary[Creature, float] = {}
## Of {"at": Vector2, "next": float, "sprite": UnitSprite, "pending": bool,
## "aim": Node2D or null}: where each tower shoots from, when next, and its
## shooter; pending while its shooting plays up to the frame its arrow leaves
## at (UnitSprite.climax_reached, HoMM3's timing: the arrow
## used to leave as the shooting began), aimed at aim or else the Hero.
var _towers: Array[Dictionary] = []
var _shooter := ""
var _arrow_damage := 0.0
## The Hero's own Town's tower shooter, for a taken castle's towers ("" for none).
var _own_shooter := ""
## Whether the Hero's shooters stand in the towers now, and since when the Hero
## has been away from the castle (below 0: near it).
var _own_manned := false
## When the fallen garrison's tower shooters have finished dying.
var _towers_free_at := 0.0
var _own_away_since := -1.0
## Inside the walls: near the walls (for shooters), and anywhere (the rest).
var _wall_posts: Array[Vector2] = []
var _posts: Array[Vector2] = []


## siege_rules: all of siege.json. Call after SiegeCastle has built the ground
## and cut its strips.
func setup(castle: SiegeCastle, map: WorldMap, hero: Hero, siege_rules: Dictionary) -> void:
	_map = map
	_castle = castle
	_hero = hero
	rules = siege_rules["garrison"]
	towns_share = SiegeRules.unlock_share(SaveData.towns_unlocked())
	_town = siege_rules["town"]
	var frame: Array = siege_rules["frame"]
	var corner := map.siege_point(Vector2(frame[0], frame[1]))
	_box = Rect2(corner, map.siege_point(Vector2(frame[0] + frame[2], frame[1] + frame[3])) - corner)
	_middle_x = map.siege_point(Vector2(siege_rules["mirror_x"], 0.0)).x
	var ground := map.siege_ground
	var door_at: Array = rules["door"]
	door = ground.nearest_open(map.siege_point(Vector2(door_at[0], door_at[1])))
	_wall_posts = ground.inside_points(int(rules["shooter_wall_cells"]))
	_posts = ground.inside_points()
	var towers: Dictionary = rules["towers"]
	_shooter = towers["shooter"]
	if towers.has("own") and hero != null and not hero.town.is_empty():
		_own_shooter = String(SiegeRules.read(hero.town).get("garrison", {}).get("towers", {}).get("shooter", ""))
	for post: Dictionary in towers["posts"]:
		for mirrored: bool in [false] if post.get("middle", false) else [false, true]:
			_towers.append(_man_tower(castle, siege_rules, post, mirrored))
	# Any town's creature: towers hit alike in every town, as in HoMM3.
	for creature: Dictionary in ContentFilter.all_creatures():
		if creature["id"] == towers["like"]:
			_arrow_damage = EnemyFactory.create(creature).get("damage", 0.0) * (1.0 + _by_towns("tower_damage"))


## Whether the Hero is near enough for the castle to wake, shoot and send out
## more, and for waves to thin. Never once the castle has fallen. within: in
## place of the garrison's own `near`, pixels from the walls (the siege music's).
func near(within := -1.0) -> bool:
	return not _fallen and _hero != null and _hero.is_alive() \
			and _from_walls(_hero.position) <= (within if within >= 0.0 else float(rules["near"]))


## The castle is taken: every defender dies as if slain (Experience and drops),
## the towers' shooters fall, and the towers and trickle stop for good.
func fall() -> void:
	if _fallen:
		return
	_fallen = true
	# None rises from it: no Phoenix by itself, none raised by an Archangel or a
	# Pit Lord that has still to fall.
	var falling := members().duplicate()
	for creature: Creature in _raised:
		if is_instance_valid(creature) and creature.is_alive() and creature.serial == _raised[creature]:
			falling.append(creature)
	for creature: Creature in falling:
		creature.ability_state["reborn"] = true
		creature.ability_state["raised"] = true
	for creature: Creature in falling:
		creature.take_damage(creature.hp, true)
	_members.clear()
	_raised.clear()
	for tower in _towers:
		tower["pending"] = false
		var sprite: UnitSprite = tower["sprite"]
		sprite.play("death")
		if sprite.has_group("death"):
			_towers_free_at = maxf(_towers_free_at, GameClock.now() + sprite.group_seconds("death"))
	if _castle != null:
		for level in _castle.dwelling_levels():
			_castle.dwelling_timer(level, -1.0)


## The battlefield y at which something covering box sorts behind every tower
## shooter that can be drawn over it; INF when none can.
func behind_shooters(box: Rect2) -> float:
	var foot := INF
	for tower in _towers:
		if (tower["drawn"] as Rect2).intersects(box):
			foot = minf(foot, float(tower["foot"]) - SiegeCastle.IN_FRONT / 2.0)
	return foot


## One raised from its dead (EnemyAbilities): it goes when the castle falls, at
## once when that has happened meanwhile.
func add_raised(creature: Creature) -> void:
	if _fallen:
		creature.take_damage(creature.hp, true)
		return
	_raised[creature] = creature.serial


## Whether the castle has fallen.
func has_fallen() -> bool:
	return _fallen


## What share of their size the waves come at now.
func wave_share() -> float:
	return float(rules["wave_share"]) if near() else 1.0


## Whether a defender should be out after the Hero rather than at its post:
## the Hero within the leash, and for one on foot a way to them. The highest
## flyers (flyers_wait_from_level) wait for a breach, or for the Hero inside.
func engaged(creature: Creature, role: String) -> bool:
	if _hero == null or not _hero.is_alive() or _from_walls(_hero.position) > float(rules["leash"]):
		return false
	if role == GarrisonBehavior.FLYER and creature.level >= int(rules.get("flyers_wait_from_level", 8)) \
			and not _breached() and not _map.siege_ground.is_inside(_hero.position):
		return false
	if role != GarrisonBehavior.WALKER or _map.siege_ground == null:
		return true
	return _map.siege_ground.can_reach(creature.position, _hero.position)


## The garrison's full size for the run's Week: the first Week's times
## start_by_difficulty and more each Week, grown by the Towns unlocked and
## by the difficulty's heads (heads_factor()), within size_cap.
func full_size() -> int:
	var size: Array = rules["size"]
	var grow := (1.0 + _by_towns("size")) * heads_factor()
	var start := int(size[0]) * float(rules.get("start_by_difficulty", {}).get(Settings.difficulty, 1.0))
	var full := mini(roundi((start + int(size[1]) * (Calendar.curve_week() - 1)) * grow), roundi(int(size[2]) * grow))
	return mini(full, int(rules.get("size_cap", full)))


## How much the difficulty's heads grow the garrison: its heads this Week over
## Normal's, to the power heads_power (0 or left out: 1), never below 1.
func heads_factor() -> float:
	var power := float(rules.get("heads_power", 0.0))
	var normal := Settings.heads(Calendar.curve_week(), "normal")
	if power <= 0.0 or normal <= 0.0:
		return 1.0
	return maxf(pow(Settings.heads(Calendar.curve_week()) / normal, power), 1.0)


## The Week the garrison's level and upgrades follow: the run's Week moved on at
## the difficulty's Week pace (spawner.week_pace), as the Weeks' creatures are.
func paced_week() -> int:
	var spawner: Variant = JsonFile.cached_field(Spawner.BALANCE_PATH, "spawner")
	var pace := float(spawner.get("week_pace", {}).get(Settings.difficulty, 1.0)) if spawner is Dictionary else 1.0
	return floori((Calendar.curve_week() - 1) * pace + 0.0001) + 1


## The highest creature level the garrison fields in the run's Week, by the
## paced Week, the Towns unlocked and level_by_difficulty, and never below the
## difficulty's own least (top_level_least), which counts from the first Day.
func top_level() -> int:
	var levels: Array = rules["level_by_week"]
	var extra := int(rules.get("level_by_difficulty", {}).get(Settings.difficulty, 0))
	var least := int(rules.get("top_level_least", {}).get(Settings.difficulty, 0))
	var paced := int(levels[clampi(paced_week(), 1, levels.size()) - 1]) + roundi(_by_towns("level")) + extra
	return mini(maxi(paced, least), 7)


# by_towns' value for key, scaled by how many Towns are unlocked.
func _by_towns(key: String) -> float:
	return float(rules.get("by_towns", {}).get(key, 0.0)) * towns_share


## The defenders still standing.
func members() -> Array[Creature]:
	_prune()
	return _members


## Whether the garrison has woken (the Hero came near once).
func is_awake() -> bool:
	return _awake


## Where the keep and towers shoot from, on the map.
func tower_points() -> Array[Vector2]:
	var points: Array[Vector2] = []
	for tower in _towers:
		points.append(tower["at"])
	return points


## Fills the garrison to full size at its posts and starts the trickle. One of
## each level it may field comes first, the highest before the rest, so the draw
## can't leave the high ones out.
func wake() -> void:
	if _fallen or spawn.is_null() or _posts.is_empty():
		return
	_awake = true
	_next_trickle = GameClock.now() + trickle_gap()
	# The towers take turns, so they don't all loose at once.
	var interval := float(rules["towers"]["interval"])
	for i in _towers.size():
		_towers[i]["next"] = GameClock.now() + interval * (i + 1) / _towers.size()
	_prune()
	_filled_week = Calendar.week
	_filled_size = full_size()
	_fill(_filled_size - _members.size())


## The Hero is back in a later Week: the weakest defenders give way, unseen, to
## as many of this Week's, and the Week's growth joins them (refresh, by
## difficulty). Those slain stay dead. The castle's Gold grows by the Week's
## growth and by what those who gave way counted for, so no place pays twice.
## now: whatever the Week (console).
func refresh(now := false) -> void:
	if not _awake or _fallen or (Calendar.week <= _filled_week and not now):
		return
	var grown := maxi(full_size() - _filled_size, 0)
	_filled_week = Calendar.week
	_filled_size = full_size()
	var rule: Dictionary = rules.get("refresh", {}).get(Settings.difficulty, {})
	if rule.is_empty():
		return
	var weakest := members().duplicate()
	weakest.sort_custom(func(a: Creature, b: Creature) -> bool:
		return a.level < b.level if a.level != b.level else a.serial < b.serial)
	weakest.resize(roundi(weakest.size() * float(rule["swap"])))
	var growth := roundi(grown * float(rule["grow"]))
	var paid := growth
	for creature: Creature in weakest:
		if creature_value(creature) > 0.0:
			paid += 1
		guarded_value -= creature_value(creature)
		creature.vanish()
	_prune()
	_fill(mini(weakest.size() + growth, _filled_size - _members.size()), paid)


# That many more at their posts: one of each level it may field, the highest
# first, then any. Only the first paid of them count for the castle's Gold.
func _fill(count: int, paid := 1 << 30) -> void:
	var top := top_level()
	for i in count:
		var creature := _add(null, maxi(top - i, 0))
		if creature == null and i < top:
			# No such level in this Town's roster: any other instead.
			creature = _add(null)
		if creature != null and i < paid:
			guarded_value += creature_value(creature)
		elif creature != null:
			_values[creature] = 0.0


## What a slain defender leaves of the Experience it is worth (xp_soft_cap): all
## of it until the castle's slain have given the Hero levels' worth, the share
## over until they have given as much again, then over of that, and so on. Parts
## of a point are kept for the next one.
func experience_left(worth: int) -> int:
	var cap: Dictionary = rules.get("xp_soft_cap", {})
	if cap.is_empty() or level_need.is_null() or worth <= 0:
		return worth
	var need := maxf(level_need.call(), 1.0)
	var levels := float(cap["levels"])
	var left := float(worth)
	while left > 0.0:
		var cuts := floori(_xp_levels / levels + 0.0001)
		var share := pow(float(cap["over"]), cuts)
		if share <= 0.0001:
			break
		var part := minf(left, ((cuts + 1) * levels - _xp_levels) * need / share)
		left -= part
		_xp_owed += part * share
		_xp_levels += part * share / need
	var given := floori(_xp_owed + 0.0001)
	_xp_owed = maxf(_xp_owed - given, 0.0)
	return given


## The AI value a defender counts for in guarded_value.
func creature_value(creature: Creature) -> float:
	return _values.get(creature, 0.0)


## Takes every defender off the field without a death (console).
func clear() -> void:
	for creature in members():
		creature.vanish()
	_members.clear()


# While the Hero is near: wakes the garrison the first time, then sends out
# defenders (from the dwellings, or the keep's trickle) and shoots the towers.
func _process(delta: float) -> void:
	_prune()
	if _fallen:
		_guard_taken(GameClock.now())
		return
	if not near():
		_dwellings_at = -1.0
		_left = true
		return
	if not _awake:
		wake()
		_left = false
		return
	if _left:
		_left = false
		refresh()
	var now := GameClock.now()
	var sending := _sending_levels()
	if not sending.is_empty():
		_run_dwellings(sending, now)
	elif now >= _next_trickle:
		_next_trickle = now + trickle_gap()
		if _members.size() < full_size() and not (keep != null and keep.at_keep()):
			_send()
	if Tactics.frozen():
		_hold_towers(delta)
	_shoot_towers(now)


# The towers' reloads wait while Tactics holds them, or all would shoot at once
# as it ends.
func _hold_towers(seconds: float) -> void:
	for tower in _towers:
		tower["next"] += seconds


# The creature levels whose dwelling stands and sends out defenders this Week.
func _sending_levels() -> Array[int]:
	var levels: Array[int] = []
	if _castle != null:
		var top := top_level()
		for level in _castle.dwelling_levels():
			if level <= top:
				levels.append(level)
	return levels


# Moves each dwelling's timer on and sends a defender out of those that have
# run out, while the garrison is short. Each takes the trickle's gap times the
# whole roster's weight over its own creature's (_weight).
func _run_dwellings(levels: Array[int], now: float) -> void:
	var step := maxf(now - _dwellings_at, 0.0) if _dwellings_at >= 0.0 else 0.0
	_dwellings_at = now
	var held := keep != null and keep.at_keep()
	var growth: Dictionary[int, float] = {}
	var all := 0.0
	var sent := ContentFilter.creatures(_town).filter(func(creature: Dictionary) -> bool:
		return not creature["upgraded"] and int(creature["level"]) in levels)
	var weights := _weights(sent)
	for i in sent.size():
		growth[int(sent[i]["level"])] = weights[i]
		all += weights[i]
	for level in levels:
		if growth.get(level, 0.0) <= 0.0:
			continue
		var progress: float = _dwelling_progress.get(level, 0.0)
		if not held:
			progress = minf(progress + step * growth[level] / (trickle_gap() * all), 1.0)
			if progress >= 1.0 and _members.size() < full_size():
				_send(level)
				progress = 0.0
		_dwelling_progress[level] = progress
		_castle.dwelling_timer(level, progress)


# The trickle's next defender: of a creature level out of its dwelling, or any
# (0) out of the keep. Before the walls are breached it gives less Experience.
func _send(level := 0) -> void:
	var creature := _add(door, level)
	if creature != null and not _breached():
		creature.xp = maxi(roundi(creature.xp * float(rules["unbreached_xp"])), 1)


## Seconds between two of the trickle: much shorter until the walls are breached.
func trickle_gap() -> float:
	return float(rules["trickle"] if _breached() else rules["trickle_unbreached"])


# Whether a gate or section is open (or there are no walls at all).
func _breached() -> bool:
	return _map == null or _map.siege_ground == null or _map.siege_ground.is_breached()


# One more defender of the Week's strength, at its post or coming out (from:
# the keep's door, or its own dwelling's where one stands). level above 0 asks
# for a creature of that level. Returns it, or null when none came.
func _add(from: Variant, level := 0) -> Creature:
	var raw := _roll(level)
	if raw.is_empty():
		return null
	var role := GarrisonBehavior.role_for(raw["flags"])
	var posts := _wall_posts if role == GarrisonBehavior.SHOOTER and not _wall_posts.is_empty() else _posts
	var post: Vector2 = posts[Rng.randi_range(0, posts.size() - 1)]
	if from != null and _castle != null:
		# Out of its own dwelling where one stands, else out of the keep.
		var dwelling := _castle.dwelling_door(int(raw["level"]))
		if dwelling != Vector2.INF:
			from = dwelling
	var creature: Creature = spawn.call(EnemyFactory.create(raw), post if from == null else from)
	if creature == null:
		return null
	creature.behavior = GarrisonBehavior.new(self, creature.flags, post)
	_values[creature] = float(raw["ai_value"]) if raw.get("ai_value") != null and from == null else 0.0
	if from == null and creature.airborne:
		# Already at its post, down on the ground.
		creature.set_airborne(false)
	if not creature in _members:
		_members.append(creature)
	return creature


# A creature of the castle's town: no higher in level than the Week allows, the
# lower ones more often (_weight), and upgraded more often as the run goes on.
func _roll(level := 0) -> Dictionary:
	var top := top_level()
	var roster := ContentFilter.creatures(_town)
	var plain := roster.filter(func(creature: Dictionary) -> bool:
		return not creature["upgraded"] and int(creature["level"]) <= top \
				and (level <= 0 or int(creature["level"]) == level))
	if plain.is_empty():
		return {}
	var picked: Dictionary = Rng.pick_weighted(plain, _weights(plain))
	var upgraded := minf(float(rules["upgraded_per_week"]) * (paced_week() - 1), float(rules["upgraded_most"])) \
			+ _by_towns("upgraded") + float(rules.get("upgraded_by_difficulty", {}).get(Settings.difficulty, 0.0))
	if Rng.randf() < upgraded:
		for creature: Dictionary in roster:
			if creature["upgraded"] and creature["level"] == picked["level"]:
				return creature
	return picked


## The creatures the garrison may field this Week, plain and upgraded, the
## highest first as they come (_fill).
func roster() -> Array:
	var top := top_level()
	var result := ContentFilter.creatures(_town).filter(func(creature: Dictionary) -> bool:
		return int(creature["level"]) <= top)
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["level"]) > int(b["level"]) if a["level"] != b["level"] else a["id"] < b["id"])
	return result


# How often each of these comes: _weight, the low levels' cut together so they
# make up no more than the difficulty's share (low_share). Without higher levels
# to take their place they are left as they are.
func _weights(creatures: Array) -> Array:
	var weights := creatures.map(_weight)
	var rule: Dictionary = rules.get("low_share", {})
	var most := float(rule.get("by_difficulty", {}).get(Settings.difficulty, 1.0))
	if most >= 1.0:
		return weights
	var up_to := int(rule["up_to_level"])
	var low := 0.0
	var high := 0.0
	for i in weights.size():
		if int(creatures[i]["level"]) <= up_to:
			low += weights[i]
		else:
			high += weights[i]
	if high <= 0.0 or low <= most * (low + high):
		return weights
	var cut := most * high / (low * (1.0 - most))
	for i in weights.size():
		if int(creatures[i]["level"]) <= up_to:
			weights[i] *= cut
	return weights


# How often a creature comes against the others: its growth, times the
# difficulty's for a medium level (garrison.medium).
func _weight(creature: Dictionary) -> float:
	var medium: Dictionary = rules.get("medium", {})
	var weight := float(creature["growth"])
	if not medium.is_empty() and int(creature["level"]) >= int(medium["levels"][0]) \
			and int(creature["level"]) <= int(medium["levels"][1]):
		weight *= float(medium["by_difficulty"].get(Settings.difficulty, 1.0))
	return weight


# The keep and towers each loose an arrow every interval at the nearest of the
# Hero and the allies in reach. Allies can't be hurt, so an arrow at one only
# spends itself there.
func _shoot_towers(now: float) -> void:
	# Held by Tactics, like everything that shoots.
	if shots == null or Tactics.frozen():
		return
	var towers: Dictionary = rules["towers"]
	var reach := float(towers["reach"])
	for tower in _towers:
		if tower["pending"]:
			if (tower["sprite"] as UnitSprite).climax_reached():
				_loose(tower)
			continue
		if now < tower["next"]:
			continue
		var at: Vector2 = tower["at"]
		var side: float = tower["side"]
		var aim: Node2D = null
		var nearest := at.distance_to(_hero.position) if _on_side(_hero.position, side) else INF
		if allies != null:
			for ally in allies.all():
				if is_instance_valid(ally) and _on_side(ally.position, side) \
						and at.distance_to(ally.position) < nearest:
					nearest = at.distance_to(ally.position)
					aim = ally
		if nearest > reach:
			continue
		tower["next"] = now + float(towers["interval"])
		var target: Vector2 = aim.position if aim != null else _hero.position
		var sprite: UnitSprite = tower["sprite"]
		sprite.face(target.x - at.x, true)
		sprite.play("shoot")
		AudioDB.play_sfx("sfx/creature/%s/shoot" % _shooter)
		tower["pending"] = true
		tower["aim"] = aim
		# Art without a climax frame lets the arrow go at once.
		if sprite.climax_reached():
			_loose(tower)


# A tower's arrow leaves, at the ally it aimed at if that one is still there,
# else at the Hero.
func _loose(tower: Dictionary) -> void:
	tower["pending"] = false
	var towers: Dictionary = rules["towers"]
	var speed := float(towers["speed"])
	var aim: Variant = tower["aim"]
	tower["aim"] = null
	shots.fire(tower["at"], _hero, _arrow_damage, _shooter, 1, aim if is_instance_valid(aim) else null, speed,
			float(towers["reach"]) / speed + 0.2)


## Whether the Hero's own shooters stand in the taken castle's towers now.
func own_manned() -> bool:
	return _own_manned


# A taken castle: the Hero near it brings their own Town's shooters into the
# towers, who shoot the nearest enemy each; linger seconds after the Hero has
# gone further they leave.
func _guard_taken(now: float) -> void:
	var own: Dictionary = rules["towers"].get("own", {})
	if own.is_empty() or _own_shooter.is_empty() or _hero == null:
		return
	var close := _hero.is_alive() and _from_walls(_hero.position) <= float(own["near"])
	if close:
		_own_away_since = -1.0
		# The garrison's shooters die first: their towers' sprites are taken over.
		if not _own_manned and now >= _towers_free_at:
			_man_own(true)
	elif _own_manned:
		if _own_away_since < 0.0:
			_own_away_since = now
		elif now - _own_away_since >= float(own["linger"]):
			_man_own(false)
	if _own_manned and not Tactics.frozen():
		_shoot_own(now, own)


# Puts the Hero's shooters in the towers, or takes them away.
func _man_own(on: bool) -> void:
	_own_manned = on
	_own_away_since = -1.0
	var interval := float(rules["towers"]["own"]["interval"])
	for i in _towers.size():
		var tower := _towers[i]
		var sprite: UnitSprite = tower["sprite"]
		tower["pending"] = false
		tower["aim"] = null
		sprite.visible = on
		if on:
			sprite.setup("creature/" + _own_shooter)
			# The battle's size, as the garrison's: setup() gives the map's.
			sprite.scale = Vector2.ONE * float(tower["scale"])
			# Facing out of the castle, as the garrison's did.
			_face_own(tower, 1.0 if (tower["at"] as Vector2).x > _middle_x else -1.0)
			tower["next"] = GameClock.now() + interval * (i + 1) / _towers.size()


# Turns one of the Hero's tower shooters to face along x and stands it so that
# its body, not its feet, is where the garrison's shooter's was: Medusas and
# others have their feet far from under them.
func _face_own(tower: Dictionary, x: float) -> void:
	var hidden := float(tower["hidden"])
	var own := "creature/" + _own_shooter
	var theirs := "creature/" + _shooter
	var own_height := AssetDB.body_height(own)
	var their_height := AssetDB.body_height(theirs)
	var own_hidden := hidden * own_height / their_height if their_height > 0.0 else hidden
	# The garrison's keeps the side its spot was fitted to: facing out.
	var out := 1.0 if (tower["at"] as Vector2).x > _middle_x else -1.0
	var way := -1.0 if x < 0.0 else 1.0
	var shift := out * AssetDB.body_middle(theirs, hidden, hidden + WAIST) \
			- way * AssetDB.body_middle(own, own_hidden, own_hidden + WAIST)
	var sprite: UnitSprite = tower["sprite"]
	sprite.face(x, true)
	sprite.position = tower["place"] + Vector2(shift, -own_raise(hidden, own_height, their_height)) * float(tower["scale"])


## How much higher than the garrison's shooter the Hero's stands, in the battle's
## pixels: the battlement hides the same share of either body (hidden pixels of
## the garrison's), so a short creature still shows over it.
static func own_raise(hidden: float, own_height: float, garrison_height: float) -> float:
	if garrison_height <= 0.0:
		return 0.0
	return hidden * (1.0 - own_height / garrison_height)


# Each tower looses an arrow every interval at the enemy nearest it in reach,
# on its side of the castle; it leaves at the shooting's climax, as the
# garrison's do.
func _shoot_own(now: float, own: Dictionary) -> void:
	if allies == null:
		return
	var towers: Dictionary = rules["towers"]
	var reach := float(towers["reach"])
	for tower in _towers:
		var sprite: UnitSprite = tower["sprite"]
		if tower["pending"]:
			if sprite.climax_reached():
				_loose_own(tower, own)
			continue
		if now < tower["next"]:
			continue
		var at: Vector2 = tower["at"]
		var aim: Creature = null
		var nearest := reach
		for creature in SpatialGrid.in_radius(at, reach):
			var gap := at.distance_to(creature.position)
			if creature.is_alive() and gap <= nearest and _on_side(creature.position, tower["side"]):
				nearest = gap
				aim = creature
		if aim == null:
			continue
		tower["next"] = now + float(own["interval"])
		_face_own(tower, aim.position.x - at.x)
		sprite.play("shoot")
		AudioDB.play_sfx("sfx/creature/%s/shoot" % _own_shooter)
		tower["pending"] = true
		tower["aim"] = aim
		if sprite.climax_reached():
			_loose_own(tower, own)


# One of the Hero's tower arrows leaves, at the enemy it aimed at if that one is
# still there: the roll times the Hero's Attack + 1, as a Ballista bolt's.
func _loose_own(tower: Dictionary, own: Dictionary) -> void:
	tower["pending"] = false
	var aim: Variant = tower["aim"]
	tower["aim"] = null
	if not is_instance_valid(aim) or not (aim as Creature).is_alive():
		return
	var enemy := aim as Creature
	var roll: Array = own["damage"]
	var damage := WarMachines.shot_damage(_hero, float(own["attack"]), enemy.defense_now(),
			Rng.randi_range(int(roll[0]), int(roll[1])), true)
	var towers: Dictionary = rules["towers"]
	allies.shoot_from(tower["at"], enemy, damage, _own_shooter, float(towers["speed"]), float(towers["reach"]), "towers")


# Whether pos is on a tower's side of the castle (side -1 west, 1 east, 0 either).
func _on_side(pos: Vector2, side: float) -> bool:
	return side == 0.0 or signf(pos.x - _middle_x) == side


# A tower's shooter, standing in its battlement: the creature, then the pictures
# that cover it, sorted in front of every wall strip it overlaps. Mirrored for
# the east side, where it faces right.
func _man_tower(castle: SiegeCastle, siege_rules: Dictionary, post: Dictionary, mirrored: bool) -> Dictionary:
	var mirror_x: float = siege_rules["mirror_x"]
	var scale: float = siege_rules["scale"]
	var stand := Vector2(post["stand"][0], post["stand"][1])
	if mirrored:
		stand.x = mirror_x * 2.0 - stand.x
	var sprite := UnitSprite.new()
	sprite.setup("creature/" + _shooter)
	# The battle's size, to fit its battlement, not the map's smaller creatures.
	sprite.scale = Vector2.ONE * scale
	var size := Vector2(AssetDB.body_width("creature/" + _shooter), 90.0)
	var foot := castle.front_foot(Rect2(stand - Vector2(size.x / 2.0, size.y), size))
	var tower := Node2D.new()
	tower.position = _map.siege_point(Vector2(stand.x, foot))
	# Nothing of the shooter below its battlement's top is drawn, so its legs
	# never show through the battlement's gaps, whatever the animation does.
	# The box reaches CLIP_HEIGHT up from where it stands, not from foot: a tall
	# piece behind (Dungeon's keep and spires) pushes foot far down, which cut
	# off the shooter's head.
	var cut := float(post.get("cut", stand.y))
	var clip := Control.new()
	clip.clip_contents = true
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip.position = Vector2(-CLIP_HALF_WIDTH, stand.y - foot - CLIP_HEIGHT) * scale
	clip.size = Vector2(CLIP_HALF_WIDTH * 2.0, CLIP_HEIGHT + cut - stand.y) * scale
	sprite.position = Vector2(0.0, stand.y - foot) * scale - clip.position
	clip.add_child(sprite)
	tower.add_child(clip)
	for cover: Dictionary in post["covers"]:
		for flipped: bool in [mirrored, not mirrored] if cover.get("both", false) else [mirrored]:
			tower.add_child(_cover(cover, flipped, mirror_x, Vector2(stand.x, foot), scale))
	castle.add_upright(tower)
	# Facing out of the castle, as defenders face the attacker.
	sprite.face(1.0 if mirrored else -1.0, true)
	var muzzle := stand - Vector2(0.0, float(rules["towers"]["shoot_height"]))
	var side := 0.0
	if post.get("own_side", false):
		side = 1.0 if mirrored else -1.0
	# Where the shooter can be drawn, facing either way, down to its cut.
	var frames := AssetDB.get_frames("creature/" + _shooter)
	var first := frames.get_frame_texture("idle", 0)
	var canvas := first.get_size() if first != null else size
	var anchor: Vector2 = (frames.get_meta("anchors", {}) as Dictionary).get("idle", Vector2(canvas.x / 2.0, canvas.y))
	var half := maxf(anchor.x, canvas.x - anchor.x)
	var drawn := Rect2(stand.x - half, stand.y - anchor.y, half * 2.0, maxf(cut - (stand.y - anchor.y), 0.0))
	return {"at": _map.siege_point(muzzle), "next": 0.0, "sprite": sprite, "side": side, "drawn": drawn, "foot": foot,
			"pending": false, "aim": null, "scale": scale, "place": sprite.position, "hidden": maxf(stand.y - cut, 0.0)}


# One picture over a tower's shooter, placed against the tower node's spot
# (origin, on the battlefield).
func _cover(cover: Dictionary, flipped: bool, mirror_x: float, origin: Vector2, scale: float) -> Sprite2D:
	var texture := AssetDB.get_texture(cover["art"])
	var size := texture.get_size()
	var rows: Array = cover.get("rows", [0, int(size.y)])
	var region := AtlasTexture.new()
	region.atlas = texture
	region.region = Rect2(0, rows[0], size.x, rows[1] - rows[0])
	var at := Vector2(cover["at"][0], float(cover["at"][1]) + rows[0])
	if flipped:
		at.x = mirror_x * 2.0 - at.x - size.x
	var picture := Sprite2D.new()
	picture.texture = region
	picture.centered = false
	picture.flip_h = flipped
	picture.scale = Vector2.ONE * scale
	picture.position = (at - origin) * scale
	return picture


# How far a point is from the castle's frame, 0 inside it.
func _from_walls(pos: Vector2) -> float:
	return Vector2(maxf(maxf(_box.position.x - pos.x, pos.x - _box.end.x), 0.0),
			maxf(maxf(_box.position.y - pos.y, pos.y - _box.end.y), 0.0)).length()


# Drops those dead, dismissed or taken back for something else.
func _prune() -> void:
	_members = _members.filter(func(creature: Creature) -> bool:
		return is_instance_valid(creature) and creature.is_alive() \
				and creature.behavior is GarrisonBehavior and (creature.behavior as GarrisonBehavior).garrison == self)
