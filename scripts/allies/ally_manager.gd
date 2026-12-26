# gdlint: disable=max-public-methods
class_name AllyManager
extends Node
## The Hero's creatures in a run: at most one per tier of the Hero's own Town, so
## never duplicates, and an upgraded creature takes its base creature's place.

## One of the Hero's creatures defeated an enemy with a blow or shot.
signal felled(ally: Ally, enemy: Creature)

const BALANCE_PATH := "res://data/balance.json"
const ALLY := preload("res://scenes/ally.tscn")
const SHOT := preload("res://scenes/spell_effect.tscn")
## The animations of show_effect(), and where their art is.
const EFFECT_ART := "ui/effect/"
const EFFECTS: Array[String] = ["good_morale", "bad_morale", "good_luck"]
const SHOT_ART := "ui/ally_shot"
const SYMBOL_TINT := preload("res://scripts/effects/symbol_tint.gdshader")
## Ultimate Precision: how wide the line is that a shot flying on strikes along,
## and the least way it flies past its target.
const PIERCE_WIDTH := 16.0
const PIERCE_LEAST := 120.0
## The speed of a shot that strikes at once (beam_shooters): the longest way in
## one frame.
const BEAM_SPEED := 1000000.0

static var _rules: Dictionary = {}
static var _formula: Dictionary = {}

## Whether flyers stay outside the enemy castle's walls for now
## (SiegeCatapults.flyers_wait).
var flyers_wait: Callable = func() -> bool: return false

var _hero: Hero
var _world: Node
## Tier -> Ally.
var _allies: Dictionary[int, Ally] = {}
var _shot_pool := NodePool.new(SHOT)
var _shots: Array[Dictionary] = []
var _beams := ShotBeams.new(SHOT)
## Ultimate Archery's rolls so far (_chain).
var _chain_rolls := 0
## Tier -> the base creature an upgrade until the Week's end stands in for.
var _until_week: Dictionary[int, String] = {}
## Tier -> the Day its Hill Fort upgrade ends on.
var _upgrade_ends: Dictionary[int, int] = {}
## Tier -> creatures it gains each Week, read from the Town when the run starts.
var _weekly: Dictionary[int, float] = {}
## Tier -> the stack's size, parts of a creature included. It stays with the tier,
## so an upgrade keeps the count.
var _stacks: Dictionary[int, float] = {}
## Enemies fighting for the Hero for a few Days (Diplomacy).
var _guests: Array[Ally] = []
## Guests who stay for a Week (a creature bank's reward): Ally -> [the Day they
## leave, the seconds it takes them to walk off then].
var _week_guests: Dictionary[Ally, Array] = {}
## Creatures of other Towns hired at a Freelancer's Guild, for the rest of the run.
var _hired: Array[Ally] = []
## Guests brought by a spell (Hypnotize, Clone): ally -> [until, leave seconds].
var _spell_guests: Dictionary[Ally, Array] = {}
## Morale and luck animations playing.
var _effects_shown: Array[Node] = []
## crowd_heading() for the frame it was worked out in.
var _crowd := Vector2.ZERO
var _crowd_frame := -1
## all() and fighters() for the frame they were made in: allies ask for them
## many times a frame. -1 once the army or its guests change.
var _all_made: Array[Ally] = []
var _all_frame := -1
var _fighters_made: Array[Ally] = []
var _fighters_frame := -1


## balance.json's allies block, read once (forget_rules() reads it again).
static func rules() -> Dictionary:
	if _rules.is_empty():
		var loaded: Variant = JsonFile.load_field(BALANCE_PATH, "allies")
		if loaded is Dictionary:
			_rules = loaded
	return _rules


## Read balance.json again on next use.
static func forget_rules() -> void:
	_rules = {}
	_formula = {}


## A setting listed per creature level, 1 to 7.
static func by_level(key: String, level: int) -> float:
	var listed: Array = rules()[key]
	return listed[clampi(level, 1, listed.size()) - 1]


## HoMM3's bonus for the difference between Attack and the target's Defense:
## what damage is multiplied by.
static func damage_bonus(difference: float) -> float:
	if _formula.is_empty():
		var loaded: Variant = JsonFile.load_field(BALANCE_PATH, "damage_formula")
		if not loaded is Dictionary:
			return 1.0
		_formula = loaded
	if difference >= 0.0:
		return 1.0 + minf(difference * _formula["per_attack"], _formula["max_bonus"])
	return 1.0 - minf(-difference * _formula["per_defense"], _formula["max_reduction"])


## A stack's Defend: the weight of enemies it can stop (Ally._defend), count x
## Hit Points x (1 + per_defense x defense) x its role's share. defense: the
## creature's own with the Hero's and the rest added (Ally.defense_now).
static func defend_weight(creature: Dictionary, count: float, defense: float) -> float:
	var holds: Dictionary = rules()["defend"]
	var share := float(holds["role"].get(role_for(creature), 0.0))
	return count * float(creature["hp"]) * maxf(1.0 + float(holds["per_defense"]) * defense, 0.0) * share


## Which way round the Hero the enemies within allies.defend.crowd_reach weigh
## most, nearer ones more: a direction whose length, 0 to 1, says how much of
## the crowd is that side (1 all of it, near 0 all round). Zero with none.
func crowd_heading() -> Vector2:
	var frame := Engine.get_process_frames()
	if frame == _crowd_frame or _hero == null:
		return _crowd
	_crowd_frame = frame
	var reach := float(rules()["defend"]["crowd_reach"])
	var pull := Vector2.ZERO
	var total := 0.0
	for creature in SpatialGrid.in_radius(_hero.position, reach):
		var apart := creature.position - _hero.position
		var weight := creature.weight() * maxf(1.0 - apart.length() / reach, 0.0)
		if weight > 0.0 and apart != Vector2.ZERO:
			pull += apart.normalized() * weight
			total += weight
	_crowd = pull / total if total > 0.0 else Vector2.ZERO
	return _crowd


## Ranged creatures support, and one that strikes and returns (Harpies) attacks.
## Otherwise Attack against Defense decides, and tier settles a tie.
static func role_for(creature: Dictionary) -> String:
	if "ranged" in creature["flags"]:
		return "support"
	if "strike_and_return" in AllyAbilities.of(creature["id"]):
		return "attacker"
	if creature["att"] != creature["def"]:
		return "attacker" if creature["att"] > creature["def"] else "defender"
	return "defender" if creature["level"] <= rules()["defender_ties_up_to_level"] else "attacker"


## Starts the Hero off with a creature from every dwelling built in their Town; a
## Town with no buildings yet gives its tier 1 creature. Allies appear in world.
func setup(hero: Hero, world: Node) -> void:
	_hero = hero
	_world = world
	_weekly.clear()
	_stacks.clear()
	_guests.clear()
	_week_guests.clear()
	_hired.clear()
	_changed()
	for tier in range(1, 8):
		_weekly[tier] = AllyGrowth.weekly(hero.town, tier)
	var built := TownRules.creatures(hero.town)
	if built.is_empty():
		for creature: Dictionary in ContentFilter.creatures(hero.town):
			if int(creature["level"]) == 1 and not creature["upgraded"]:
				built.append(creature["id"])
				break
	if built.is_empty():
		push_warning("AllyManager: no creatures for town %s" % hero.town)
	for creature_id in built:
		add(creature_id)
	if not Events.week_started.is_connected(_on_week_started):
		Events.week_started.connect(_on_week_started)
	if not Events.day_started.is_connected(_on_day_started):
		Events.day_started.connect(_on_day_started)
	if not hero.struck.is_connected(_on_hero_struck):
		hero.struck.connect(_on_hero_struck)


# Stacks under Counterstrike strike back at whoever hit the Hero.
func _on_hero_struck(attacker: Creature) -> void:
	for ally in all():
		ally.answer(attacker)


## Every creature with an upgrade becomes it for a Week from now (the Hill Fort;
## 7 Days from the visit, where it used to end with the
## Week). Returns the upgraded creatures' ids.
func upgrade_until_week() -> Array[String]:
	var result: Array[String] = []
	for tier: int in _allies.keys():
		var ally: Ally = _allies[tier]
		var better := upgrade_of(ally.raw)
		if ally.raw["upgraded"] or better.is_empty():
			continue
		var base_id := ally.creature_id
		if add(better["id"]).is_empty():
			_until_week[tier] = base_id
			_upgrade_ends[tier] = Calendar.day + Calendar.DAYS_PER_WEEK
			result.append(better["id"])
	return result


## The upgraded creature of the same Town and tier, or {} when there is none.
func upgrade_of(creature: Dictionary) -> Dictionary:
	if creature["upgraded"]:
		return {}
	for other: Dictionary in ContentFilter.creatures(creature["town"]):
		if int(other["level"]) == int(creature["level"]) and other["upgraded"]:
			return other
	return {}


## The Hill Fort's upgrades whose Week is over on this Day go back to their base
## creatures; all of them with no Day given.
func end_week_upgrades(day := -1) -> void:
	for tier: int in _until_week.keys():
		if day >= 0 and day < int(_upgrade_ends.get(tier, 0)):
			continue
		var present: Ally = _allies.get(tier)
		if present != null and present.raw["upgraded"]:
			for creature: Dictionary in ContentFilter.creatures(_hero.town):
				if creature["id"] == _until_week[tier]:
					_become(present, creature)
		_until_week.erase(tier)
		_upgrade_ends.erase(tier)


# Each Week every stack grows by its weekly growth.
func _on_week_started(_week: int) -> void:
	for tier: int in _allies:
		_stacks[tier] = stack(tier) + weekly_growth(tier)
		_allies[tier].show_count()


# A creature bank's guests leave a Week after they came, and the Hill Fort's
# upgrades end a Week after they were given.
func _on_day_started(day: int) -> void:
	end_week_upgrades(day)
	AllyAbilities.on_day(self, _hero, day)
	for ally: Ally in _week_guests.keys():
		if not is_instance_valid(ally):
			_week_guests.erase(ally)
			_changed()
		elif day >= int(_week_guests[ally][0]):
			ally.leave(float(_week_guests[ally][1]))
			_week_guests.erase(ally)
			_changed()


## Adds creatures to a tier's stack at once (Necromancy).
func add_creatures(tier: int, amount: float) -> void:
	_stacks[tier] = stack(tier) + amount
	if _allies.has(tier):
		_allies[tier].show_count()


## The entries of the creatures in the army, for its morale. Guests don't count.
func army_creatures() -> Array:
	return all().map(func(ally: Ally) -> Dictionary: return ally.raw)


## The morale a creature fights with now (0 for the undead).
func morale_of(creature: Dictionary) -> int:
	return MoraleLuck.morale_of(creature, _hero.stats, army_creatures())


## The game's morale or luck animation over a creature, with its sound:
## one of EFFECTS. It rides on the creature and is gone once it has played
## through. Only a few show at once. times: that many
## symbols in a column (a win that counts double or triple), each starting a
## moment after the one under it (morale_luck's rise and delay), in colours of
## their own. Both can be switched off, and neither is used before Ultimate Skills.
func show_effect(kind: String, on: Node2D, times := 1) -> void:
	AudioDB.play_sfx("sfx/" + kind)
	var rules: Dictionary = JsonFile.feel("skill_effects")["morale_luck"]
	# Untyped: a freed effect can't be passed as a Node.
	_effects_shown.assign(_effects_shown.filter(func(node: Variant) -> bool: return is_instance_valid(node)))
	if _effects_shown.size() >= int(rules["max"]):
		return
	var ultimate := times > 1 and Ultimate.is_unlocked("skills")
	var recoloured := ultimate and Settings.ultimate_procs_recoloured
	var symbols := times if ultimate and Settings.ultimate_procs_stacked else 1
	# The last one up is added first, so the lower symbols show in front of its sparks.
	for i in range(symbols - 1, -1, -1):
		var effect := AnimatedSprite2D.new()
		effect.sprite_frames = AssetDB.get_frames(EFFECT_ART + kind)
		effect.position = Vector2(0.0, -float(rules["height"]) - float(rules["rise"]) * i)
		effect.z_index = 3
		if recoloured and (i > 0 or symbols == 1):
			effect.material = _symbol_tint(kind, i if i > 0 else times - 1)
		# "idle" loops in the shared frames, so the first wrap means it has played once.
		effect.animation_finished.connect(effect.queue_free)
		effect.animation_looped.connect(effect.queue_free)
		on.add_child(effect)
		if i == 0:
			effect.play("idle")
			_effects_shown.append(effect)
			continue
		effect.hide()
		var start := effect.create_tween()
		start.tween_interval(float(rules["delay"]) * i)
		start.tween_callback(effect.show)
		start.tween_callback(effect.play.bind("idle"))


# The colour of the symbol this many up in the column; its sparks keep theirs.
func _symbol_tint(kind: String, up: int) -> ShaderMaterial:
	var rules: Dictionary = JsonFile.feel("skill_effects")["morale_luck"]
	var colors: Array = rules["colors"]
	var sparks: Dictionary = rules["sparks"].get(kind, {})
	if colors.is_empty() or sparks.is_empty():
		return null
	var tint := ShaderMaterial.new()
	tint.shader = SYMBOL_TINT
	tint.set_shader_parameter("tint", Color(String(colors[mini(up, colors.size()) - 1])))
	tint.set_shader_parameter("white_from", float(sparks["white"]))
	tint.set_shader_parameter("all_from", float(sparks["all"]))
	return tint


## The ally in a tier, or null.
func in_tier(tier: int) -> Ally:
	return _allies.get(tier)


## Creatures a tier gains each Week.
func weekly_growth(tier: int) -> float:
	var weekly: float = _weekly.get(tier, 0.0)
	if _hero == null or weekly <= 0.0:
		return weekly
	# A creature specialty in this tier (Straker's Walking Dead) brings more of them.
	weekly *= 1.0 + _hero.skills.creature_growth_share({"town": _hero.town, "level": tier})
	return _hero.artifacts.growth(tier, weekly)


## What a creature of the army gains each Week, for its card; -1 for one that
## isn't in it (a guest).
func growth_of(creature_id: String) -> float:
	for tier: int in _allies:
		if _allies[tier].creature_id == creature_id:
			return weekly_growth(tier)
	return -1.0


## A tier's stack, parts of a creature included.
func stack(tier: int) -> float:
	if not _stacks.has(tier):
		_stacks[tier] = AllyGrowth.starting_stack(weekly_growth(tier))
	return _stacks[tier]


## The whole creatures in a tier's stack: what fights and what is shown.
func count(tier: int) -> int:
	return floori(stack(tier) + 0.0001)


## "" when added, otherwise why not.
func add(creature_id: String) -> String:
	for creature: Dictionary in ContentFilter.creatures(_hero.town):
		if creature["id"] != creature_id:
			continue
		var tier := int(creature["level"])
		var present: Ally = _allies.get(tier)
		if present != null:
			if present.creature_id == creature_id:
				return UIText.t("already with you")
			if not creature["upgraded"]:
				return UIText.t("%s is already upgraded") % present.raw["name"]
			_become(present, creature)
			return ""
		var ally: Ally = ALLY.instantiate()
		ally.position = _hero.position + Vector2.from_angle(tier) * rules()["follow_distance"]
		_world.add_child(ally)
		ally.setup(creature, _hero, self)
		_allies[tier] = ally
		_changed()
		_assign_slots()
		return ""
	return UIText.t("not a creature of %s") % _hero.town.capitalize()


# The stack becomes another creature of its tier where it stands. It stays the
# same Ally, so the spells on it last on, and the spells still know it.
func _become(ally: Ally, creature: Dictionary) -> void:
	ally.setup(creature, _hero, self)
	_changed()


## Takes a creature's stack out of the army (the count stays with its tier).
## False when the army has no such creature.
func remove(creature_id: String) -> bool:
	for tier: int in _allies:
		var ally: Ally = _allies[tier]
		if ally.creature_id == creature_id:
			_allies.erase(tier)
			_changed()
			ally.get_parent().remove_child(ally)
			ally.queue_free()
			_assign_slots()
			return true
	return false


## An enemy won over by Diplomacy: it fights as one creature of its kind until
## dismiss_guests. Not in all(), so it takes no army slot and isn't saved.
func add_guest(creature: Dictionary, at: Vector2) -> Ally:
	var ally: Ally = ALLY.instantiate()
	ally.position = at
	ally.guest = true
	_world.add_child(ally)
	ally.setup(creature, _hero, self)
	_guests.append(ally)
	_changed()
	ally.slot = _allies.size() + _guests.size() - 1
	ally.wave_flag()
	return ally


## One creature that fights beside the Hero for a Week (7 Days from now), then walks off
## over leave_seconds (a creature bank's reward). Not Diplomacy's: guests() and
## dismiss_guests() leave it be. Not in all(), never saved.
func add_week_guest(creature: Dictionary, at: Vector2, leave_seconds: float) -> Ally:
	var ally: Ally = ALLY.instantiate()
	ally.position = at
	ally.guest = true
	_world.add_child(ally)
	ally.setup(creature, _hero, self)
	_week_guests[ally] = [Calendar.day + Calendar.DAYS_PER_WEEK, leave_seconds]
	_changed()
	ally.slot = _allies.size() + _guests.size() + _week_guests.size() - 1
	return ally


## A guest brought by a spell (Hypnotize, Clone): it fights beside the Hero for
## seconds, then walks off over leave_seconds. count: how many creatures it
## stands for. Not Diplomacy's, not in all(), never saved.
func add_spell_guest(creature: Dictionary, at: Vector2, seconds: float, leave_seconds: float,
		count := 1) -> Ally:
	var ally: Ally = ALLY.instantiate()
	ally.position = at
	ally.guest = true
	ally.guest_count = maxi(count, 1)
	_world.add_child(ally)
	ally.setup(creature, _hero, self)
	_spell_guests[ally] = [GameClock.now() + seconds, leave_seconds]
	_changed()
	ally.slot = fighters().size() - 1
	return ally


## Creatures hired at a Freelancer's Guild: they fight beside the Hero for the
## rest of the run as one guest a kind, count creatures more of a kind already
## hired. Not in all(), so they take no tier and aren't kept after the run.
func add_hired(creature: Dictionary, count: int, at: Vector2) -> Ally:
	for ally: Ally in hired():
		if ally.creature_id == creature["id"]:
			ally.guest_count += maxi(count, 1)
			ally.show_count()
			return ally
	var ally: Ally = ALLY.instantiate()
	ally.position = at
	ally.guest = true
	ally.guest_count = maxi(count, 1)
	_world.add_child(ally)
	ally.setup(creature, _hero, self)
	_hired.append(ally)
	_changed()
	ally.slot = fighters().size() - 1
	ally.show_count()
	return ally


## The creatures hired at Freelancer's Guilds.
func hired() -> Array[Ally]:
	var result: Array[Ally] = []
	for ally: Ally in _hired:
		if is_instance_valid(ally):
			result.append(ally)
	return result


## The guests a spell brought, still fighting.
func spell_guests() -> Array[Ally]:
	var result: Array[Ally] = []
	for ally: Ally in _spell_guests:
		if is_instance_valid(ally):
			result.append(ally)
	return result


## The guests staying for a Week.
func week_guests() -> Array[Ally]:
	var result: Array[Ally] = []
	for ally: Ally in _week_guests:
		if is_instance_valid(ally):
			result.append(ally)
	return result


## Everyone fighting beside the Hero: the army, then Diplomacy's guests and the
## creature banks' guests. Shared for the frame: read it, never change it.
func fighters() -> Array[Ally]:
	var frame := Engine.get_process_frames()
	if _fighters_frame == frame:
		return _fighters_made
	var result := all().duplicate()
	for ally in _guests:
		if is_instance_valid(ally):
			result.append(ally)
	result.append_array(week_guests())
	result.append_array(hired())
	result.append_array(spell_guests())
	_fighters_made = result
	_fighters_frame = frame
	return result


## Diplomacy's guests.
func guests() -> Array[Ally]:
	return _guests.duplicate()


## Guests walk off over seconds and vanish: all of them, or those `only` says
## (func(ally: Ally) -> bool).
func dismiss_guests(seconds: float, only := Callable()) -> void:
	for ally: Ally in _guests.duplicate():
		if only.is_valid() and not only.call(ally):
			continue
		ally.leave(seconds)
		_guests.erase(ally)
		_changed()


## A spell's guests walk off now, over seconds, whatever time they had left.
func dismiss_spell_guests(seconds: float) -> void:
	for ally in spell_guests():
		ally.leave(seconds)
		_spell_guests.erase(ally)
		_changed()


## The army's stack of that creature, null when it has none.
func army_ally(creature_id: String) -> Ally:
	for ally in all():
		if ally.creature_id == creature_id:
			return ally
	return null


## Lowest tier first. Shared for the frame: read it, never change it.
func all() -> Array[Ally]:
	var frame := Engine.get_process_frames()
	if _all_frame == frame:
		return _all_made
	var tiers := _allies.keys()
	tiers.sort()
	var result: Array[Ally] = []
	for tier: int in tiers:
		result.append(_allies[tier])
	_all_made = result
	_all_frame = frame
	return result


# The army or its guests changed: all() and fighters() are made again. A new
# array each time, so a loop over the old one goes on as before.
func _changed() -> void:
	_all_frame = -1
	_fighters_frame = -1


## A projectile that follows its target and deals damage on arrival. roll is the
## shooter's damage roll, for what a death cloud does to those around. lift: how
## high over from it sets off (see ShotArt.launch), sinking to the usual height
## by the time it lands; below 0 for the usual height all the way. A shot whose
## target is gone (lost_at, or slain on the way) misses: it flies on along its
## way until it has gone the shooter's shooting range from where it set off,
## and lands there (it used to drop where the target was).
func shoot(from: Vector2, target: Creature, damage: float, shooter: Ally, roll: int, lift := -1.0,
		lost_at := Vector2.INF) -> void:
	var node: SpellEffect = _shot_pool.take(_world)
	node.position = from
	var height: float = rules()["shot_height"]
	var lost := lost_at.is_finite()
	var aim := lost_at if lost else target.position
	ShotArt.show(node, shooter.creature_id, from.direction_to(aim), SHOT_ART,
			lift if lift >= 0.0 else height)
	var beam: bool = shooter.creature_id in rules()["beam_shooters"]
	if beam:
		# Only its beam is seen, drawn as it lands (_draw_beam).
		node.modulate.a = 0.0
	var shot := {"node": node, "target": target, "serial": target.serial, "aim": aim, "lost": false, "damage": damage,
			"from": from, "at": from, "lift": lift if lift >= 0.0 else height,
			"end_lift": height if lost else ShotArt.middle_height(target, height),
			"shooter": shooter, "creature": shooter.creature_id, "roll": roll,
			"speed": BEAM_SPEED if beam else by_level("shot_speed", int(shooter.raw["level"])), "beam": beam,
			"range": shooter.shoot_range(), "pierces": shooter.buff("pierce_shots") > 0.0}
	if lost:
		_miss(shot)
	_shots.append(shot)


## Notes something on the shot last let go (Ultimate Fortune's "splash": the
## reach of a lucky shot's damage round its target).
func tag_last_shot(key: String, value: Variant) -> void:
	if not _shots.is_empty():
		_shots[-1][key] = value


## A shot of no ally's (a taken castle's tower, SiegeGarrison): creature's
## projectile from from at target, at speed, for damage counted under source in
## DamageTally; one whose target is gone flies on to reach from where it set off.
func shoot_from(from: Vector2, target: Creature, damage: float, creature: String, speed: float, reach: float,
		source: String, lift := -1.0) -> void:
	var node: SpellEffect = _shot_pool.take(_world)
	node.position = from
	var height: float = rules()["shot_height"]
	ShotArt.show(node, creature, from.direction_to(target.position), SHOT_ART, lift if lift >= 0.0 else height)
	_shots.append({"node": node, "target": target, "serial": target.serial, "aim": target.position, "lost": false, "damage": damage,
			"from": from, "at": from, "lift": lift if lift >= 0.0 else height,
			"end_lift": ShotArt.middle_height(target, height), "shooter": null, "creature": creature, "roll": 0,
			"speed": speed, "range": reach, "source": source})


## Whether the allies' shots flying at an enemy will fell it, so no more need be
## aimed at it (allies.overkill).
func doomed(enemy: Creature) -> bool:
	if enemy == null or not is_instance_valid(enemy) or not enemy.is_alive():
		return false
	var coming := 0.0
	for shot in _shots:
		if shot["target"] == enemy and not shot["lost"]:
			coming += float(shot["damage"])
	return coming >= enemy.hp


## How many of the allies' shots now flying at an enemy were shot by others
## than shooter.
func shots_at(enemy: Creature, shooter: Ally) -> int:
	var count := 0
	for shot in _shots:
		if shot["target"] == enemy and not shot["lost"] and shot["shooter"] != shooter:
			count += 1
	return count


# Moves the allies' shots: each follows its target (or flies on past it once
# the target is gone), and lands with its damage, impact and any cloud.
func _process(delta: float) -> void:
	_send_off_spell_guests()
	_beams.update()
	for i in range(_shots.size() - 1, -1, -1):
		var shot := _shots[i]
		var node: SpellEffect = shot["node"]
		var target: Creature = shot["target"]
		var alive: bool = not shot["lost"] and AllyTargeting.same(target, shot["serial"])
		if alive:
			shot["aim"] = target.position
			# It arrives at the middle of the body, however tall or high up.
			shot["end_lift"] = ShotArt.middle_height(target, shot["end_lift"])
		elif not shot["lost"]:
			_miss(shot)
		# "at" is on the straight path; a zigzagging shot is only drawn to its side.
		var at: Vector2 = shot["at"]
		var heading: Vector2 = shot["aim"] - at
		var was := at
		at = at.move_toward(shot["aim"], shot["speed"] * delta)
		shot["at"] = at
		if shot.has("through"):
			_strike_through(shot, was, at)
		var gone := at.distance_to(shot["from"])
		var reach := maxf(gone + at.distance_to(shot["aim"]), 1.0)
		ShotArt.aim(node, shot["creature"], ShotArt.arc_heading(shot["creature"], gone / reach, heading, reach))
		node.position = at + ShotArt.zigzag(shot["creature"], gone, heading)
		node.lift(ShotArt.lift_along(shot["lift"], shot["end_lift"], gone / reach)
				+ ShotArt.arc(shot["creature"], gone / reach, heading))
		if at.is_equal_approx(shot["aim"]):
			if shot.get("beam", false):
				_draw_beam(shot, at)
			if shot.has("through"):
				_shot_pool.release(node)
				_shots.remove_at(i)
				continue
			# The shooter may have been replaced by its upgrade since.
			var shooter: Variant = shot["shooter"]
			var chained: bool = shot.get("chained", false)
			if not chained or _cloud_ability(shot["creature"]).is_empty():
				ShotArt.land(_hero.spellbook, shot["creature"], at, _cloud_ability(shot["creature"]))
			if is_instance_valid(shooter) and not chained:
				# Those on its way first, while the creature aimed at still stands.
				var ray := _strike_ray(shot, at)
				if alive:
					(shooter as Ally).splash(target, shot["damage"], float(shot.get("splash", 0.0)))
					(shooter as Ally).strike(target, shot["damage"])
					_chain(shot, at)
					_jump(shot, at)
				_cloud(shooter as Ally, target, at, shot["roll"])
				if alive and shot["pierces"] and not ray:
					_fly_on(shot)
					continue
			elif alive:
				DamageTally.add(String(shot.get("source", "creature/" + String(shot["creature"]))), target, shot["damage"])
				target.take_damage(shot["damage"])
				if is_instance_valid(shooter) and not target.is_alive():
					felled.emit(shooter as Ally, target)
			_shot_pool.release(node)
			_shots.remove_at(i)


# A shot that misses: it flies on the way it was going until range pixels from
# where it set off (no less far than it was aimed), at the usual height.
func _miss(shot: Dictionary) -> void:
	shot["lost"] = true
	var from: Vector2 = shot["from"]
	var aim: Vector2 = shot["aim"]
	var way := from.direction_to(aim)
	if way != Vector2.ZERO:
		shot["aim"] = from + way * maxf(float(shot["range"]), from.distance_to(aim))
	shot["end_lift"] = float(rules()["shot_height"])


# Ultimate Precision: a shot that struck its target flies on the way it was going,
# for what is left of its range but at least PIERCE_LEAST.
func _fly_on(shot: Dictionary) -> void:
	var at: Vector2 = shot["at"]
	var from: Vector2 = shot["from"]
	var left := maxf(float(shot["range"]) - at.distance_to(from), PIERCE_LEAST)
	shot["through"] = {(shot["target"] as Creature).get_instance_id(): true}
	shot["lost"] = true
	shot["aim"] = at + from.direction_to(at) * left
	shot["from"] = at
	shot["lift"] = shot["end_lift"]


# What a shot flying on passes through: each enemy once, with the shot's roll
# against that one's own Defense.
func _strike_through(shot: Dictionary, from: Vector2, to: Vector2) -> void:
	var shooter: Variant = shot["shooter"]
	if not is_instance_valid(shooter):
		return
	var ally: Ally = shooter
	for enemy in SpatialGrid.along_line(from, to, PIERCE_WIDTH):
		var key := enemy.get_instance_id()
		if shot["through"].has(key) or not enemy.is_alive():
			continue
		shot["through"][key] = true
		ally.strike(enemy, ally.damage_against(
				enemy.defense_now() * AllyAbilities.defense_left(ally.creature_id), shot["roll"], enemy))


# Ultimate Archery: a shot that hit may fly on, once, to the
# nearest other enemy within shot_chain_range, by the Hero's shot_chain chance for
# each point of Attack. Only the shot flies on: no cloud, no other ability.
func _chain(shot: Dictionary, at: Vector2) -> void:
	var chance := _hero.stats.get_stat("shot_chain") * _hero.stats.get_stat("attack")
	if chance <= 0.0:
		return
	# From the run's seed without drawing on Rng, as Ally's rolls are.
	_chain_rolls += 1
	if posmod(hash([Rng.current_seed, "shot_chain", _chain_rolls]), 1000000) / 1000000.0 >= chance:
		return
	var next := _nearest_other(at, float(rules()["shot_chain_range"]), [shot["target"]] as Array[Creature])
	if next == null:
		return
	var shooter: Ally = shot["shooter"]
	var damage := shooter.damage_against(next.defense_now() * AllyAbilities.defense_left(shooter.creature_id), shot["roll"], next)
	shoot(at, next, damage, shooter, shot["roll"], shot["end_lift"])
	_shots[-1]["chained"] = true


# Where a beam ends: at its aim, or with a ray at the end of the shooter's
# range. A shot sent on by Ultimate Archery is only a shot.
func _beam_end(shot: Dictionary, at: Vector2) -> Vector2:
	if shot.get("chained", false) or shot.has("through") or not "ray" in AllyAbilities.of(shot["creature"]):
		return at
	var from: Vector2 = shot["from"]
	return from + from.direction_to(at) * maxf(float(shot["range"]), from.distance_to(at))


# Down to the middle of the one aimed at, then level: straight from a raised
# staff to its far end, a ray would pass over the heads of those it strikes.
func _draw_beam(shot: Dictionary, at: Vector2) -> void:
	_beams.beam(_world, shot["creature"], shot["from"], shot["lift"], at, shot["end_lift"])
	var end := _beam_end(shot, at)
	if not end.is_equal_approx(at):
		_beams.beam(_world, shot["creature"], at, shot["end_lift"], end, shot["end_lift"])


# The Arch Mage's ray also strikes everyone else on its way, for the ability's
# share of the damage, or all of it with Ultimate Precision, which would let the
# shot fly on. True when the shot was a ray.
func _strike_ray(shot: Dictionary, at: Vector2) -> bool:
	if not "ray" in AllyAbilities.of(shot["creature"]):
		return false
	var data := AllyAbilities.entry("ray")
	for enemy in SpatialGrid.along_line(shot["from"], _beam_end(shot, at), float(data["width"]) * 2.0):
		if enemy.is_alive() and (enemy != shot["target"] or shot["lost"]):
			_also_strike(shot["shooter"], enemy, shot["roll"], 1.0 if shot["pierces"] else float(data["share"]))
	return true


# A Titan's lightning jumps on from the creature it struck, each time to the
# nearest not struck yet.
func _jump(shot: Dictionary, at: Vector2) -> void:
	if not "chain_shot" in AllyAbilities.of(shot["creature"]):
		return
	var data := AllyAbilities.entry("chain_shot")
	var struck: Array[Creature] = [shot["target"]]
	var from := at
	var lift := float(shot["end_lift"])
	for i in int(data["most"]):
		var next := _nearest_other(from, float(data["radius"]), struck)
		if next == null:
			return
		struck.append(next)
		var end_lift := ShotArt.middle_height(next, lift)
		_beams.jump(_world, from, lift, next.position, end_lift)
		from = next.position
		lift = end_lift
		_also_strike(shot["shooter"], next, shot["roll"], float(data["share"]))


## A bolt from the sky on a creature (feel.json shots.sky_bolt). Looks only.
func show_lightning(creature: Creature) -> void:
	if _hero.spellbook == null or not _hero.spellbook.is_inside_tree():
		return
	var look: Dictionary = JsonFile.feel("shots")["sky_bolt"]
	var bolt := _hero.spellbook.impact(look["art"], creature.position, creature, float(look["fade"]))
	if bolt != null:
		# In front of what it strikes, as Titan's Lightning Bolt.
		bolt.z_index = 1
		bolt.scale_by(float(look["scale"]))
	_hero.spellbook.impact(look["hit"], creature.position, creature)
	AudioDB.play_sfx(look["sound"])


# The nearest living creature within reach pixels that is none of struck; null for none.
func _nearest_other(at: Vector2, reach: float, struck: Array[Creature]) -> Creature:
	var next: Creature = null
	var nearest := reach
	for creature in SpatialGrid.in_radius(at, reach):
		var gap := at.distance_to(creature.position)
		if not creature in struck and creature.is_alive() and gap <= nearest:
			nearest = gap
			next = creature
	return next


# A shot's damage to a creature it wasn't aimed at: share of its roll against
# that one's own Defense.
func _also_strike(shooter: Ally, creature: Creature, roll: int, share: float) -> void:
	var damage := shooter.damage_against(
			creature.defense_now() * AllyAbilities.defense_left(shooter.creature_id), roll, creature) * share
	DamageTally.add("creature/" + shooter.creature_id, creature, damage)
	creature.take_damage(damage)
	if not creature.is_alive():
		felled.emit(shooter, creature)


# The ability that makes a creature's shot burst where it lands, "" for none.
static func _cloud_ability(creature_id: String) -> String:
	var own := AllyAbilities.of(creature_id)
	for ability: String in ["death_cloud", "fireball", "boulder_burst"]:
		if ability in own:
			return ability
	return ""


# A Lich's death cloud also hurts the living around where its shot lands, a
# Magog's fireball or a Cyclops King's boulder everything there.
func _cloud(shooter: Ally, target: Creature, at: Vector2, roll: int) -> void:
	var ability := _cloud_ability(shooter.creature_id)
	if ability.is_empty():
		return
	for creature in SpatialGrid.overlap_circle(at, AllyAbilities.entry(ability)["radius"]):
		if creature != target and not (ability == "death_cloud" and "undead" in creature.flags):
			_also_strike(shooter, creature, roll, float(AllyAbilities.entry(ability).get("share", 1.0)))


# A spell's guests whose time is up walk off.
func _send_off_spell_guests() -> void:
	if _spell_guests.is_empty():
		return
	var now := GameClock.now()
	for ally: Ally in _spell_guests.keys():
		if not is_instance_valid(ally):
			_spell_guests.erase(ally)
			_changed()
		elif now >= float(_spell_guests[ally][0]):
			ally.leave(float(_spell_guests[ally][1]))
			_spell_guests.erase(ally)
			_changed()


# The pool's waiting shots are not in the tree, so they are freed here.
func _exit_tree() -> void:
	_shot_pool.clear()
	_beams.clear()


# Numbers the army's stacks from the lowest tier, for their places round the Hero.
func _assign_slots() -> void:
	var index := 0
	for ally in all():
		ally.slot = index
		index += 1
