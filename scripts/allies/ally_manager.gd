# gdlint: disable=max-public-methods
class_name AllyManager
extends Node
## The Hero's creatures in a run: at most one per tier of the Hero's own Town, so
## never duplicates, and an upgraded creature takes its base creature's place.

const BALANCE_PATH := "res://data/balance.json"
const ALLY := preload("res://scenes/ally.tscn")
const SHOT := preload("res://scenes/spell_effect.tscn")
const SHOT_ART := "ui/ally_shot"

static var _rules: Dictionary = {}
static var _formula: Dictionary = {}

var _hero: Hero
var _world: Node
## Tier -> Ally.
var _allies: Dictionary[int, Ally] = {}
var _shot_pool := NodePool.new(SHOT)
var _shots: Array[Dictionary] = []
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


## Ranged creatures support. Otherwise Attack against Defense decides, and tier
## settles a tie.
static func role_for(creature: Dictionary) -> String:
	if "ranged" in creature["flags"]:
		return "support"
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
		var at := ally.position
		if add(better["id"]).is_empty():
			_allies[tier].position = at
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
			var at := present.position
			remove(present.creature_id)
			if add(_until_week[tier]).is_empty():
				_allies[tier].position = at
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
	for ally: Ally in _week_guests.keys():
		if not is_instance_valid(ally):
			_week_guests.erase(ally)
		elif day >= int(_week_guests[ally][0]):
			ally.leave(float(_week_guests[ally][1]))
			_week_guests.erase(ally)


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
## "good_morale", "bad_morale" or "good_luck". It rides on the creature and is
## gone once it has played through. Only a few show at once.
func show_effect(kind: String, on: Node2D) -> void:
	AudioDB.play_sfx("sfx/" + kind)
	var rules: Dictionary = JsonFile.feel("skill_effects")["morale_luck"]
	# Untyped: a freed effect can't be passed as a Node.
	_effects_shown.assign(_effects_shown.filter(func(node: Variant) -> bool: return is_instance_valid(node)))
	if _effects_shown.size() >= int(rules["max"]):
		return
	var effect := AnimatedSprite2D.new()
	effect.sprite_frames = AssetDB.get_frames("ui/effect/" + kind)
	effect.position = Vector2(0.0, -float(rules["height"]))
	effect.z_index = 3
	# "idle" loops in the shared frames, so the first wrap means it has played once.
	effect.animation_finished.connect(effect.queue_free)
	effect.animation_looped.connect(effect.queue_free)
	on.add_child(effect)
	effect.play("idle")
	_effects_shown.append(effect)


## The ally in a tier, or null.
func in_tier(tier: int) -> Ally:
	return _allies.get(tier)


## Creatures a tier gains each Week.
func weekly_growth(tier: int) -> float:
	var weekly: float = _weekly.get(tier, 0.0)
	return _hero.artifacts.growth(tier, weekly) if _hero != null and weekly > 0.0 else weekly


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
			remove(present.creature_id)
		var ally: Ally = ALLY.instantiate()
		ally.position = _hero.position + Vector2.from_angle(tier) * rules()["follow_distance"]
		_world.add_child(ally)
		ally.setup(creature, _hero, self)
		_allies[tier] = ally
		_assign_slots()
		return ""
	return UIText.t("not a creature of %s") % _hero.town.capitalize()


## Takes a creature's stack out of the army (the count stays with its tier).
## False when the army has no such creature.
func remove(creature_id: String) -> bool:
	for tier: int in _allies:
		var ally: Ally = _allies[tier]
		if ally.creature_id == creature_id:
			_allies.erase(tier)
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
## creature banks' guests.
func fighters() -> Array[Ally]:
	var result := all()
	for ally in _guests:
		if is_instance_valid(ally):
			result.append(ally)
	result.append_array(week_guests())
	result.append_array(hired())
	result.append_array(spell_guests())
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


## The army's stack of that creature, null when it has none.
func army_ally(creature_id: String) -> Ally:
	for ally in all():
		if ally.creature_id == creature_id:
			return ally
	return null


## Lowest tier first.
func all() -> Array[Ally]:
	var tiers := _allies.keys()
	tiers.sort()
	var result: Array[Ally] = []
	for tier: int in tiers:
		result.append(_allies[tier])
	return result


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
	var shot := {"node": node, "target": target, "aim": aim, "lost": false, "damage": damage,
			"from": from, "at": from, "lift": lift if lift >= 0.0 else height,
			"end_lift": height if lost else ShotArt.middle_height(target, height),
			"shooter": shooter, "creature": shooter.creature_id, "roll": roll,
			"speed": by_level("shot_speed", int(shooter.raw["level"])),
			"range": shooter.shoot_range()}
	if lost:
		_miss(shot)
	_shots.append(shot)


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
	for i in range(_shots.size() - 1, -1, -1):
		var shot := _shots[i]
		var node: SpellEffect = shot["node"]
		var target: Creature = shot["target"]
		var alive: bool = not shot["lost"] and target.is_inside_tree() and target.is_alive()
		if alive:
			shot["aim"] = target.position
			# It arrives at the middle of the body, however tall or high up.
			shot["end_lift"] = ShotArt.middle_height(target, shot["end_lift"])
		elif not shot["lost"]:
			_miss(shot)
		# "at" is on the straight path; a zigzagging shot is only drawn to its side.
		var at: Vector2 = shot["at"]
		var heading: Vector2 = shot["aim"] - at
		at = at.move_toward(shot["aim"], shot["speed"] * delta)
		shot["at"] = at
		var gone := at.distance_to(shot["from"])
		var reach := maxf(gone + at.distance_to(shot["aim"]), 1.0)
		ShotArt.aim(node, shot["creature"], ShotArt.arc_heading(shot["creature"], gone / reach, heading, reach))
		node.position = at + ShotArt.zigzag(shot["creature"], gone, heading)
		node.lift(ShotArt.lift_along(shot["lift"], shot["end_lift"], gone / reach)
				+ ShotArt.arc(shot["creature"], gone / reach, heading))
		if at.is_equal_approx(shot["aim"]):
			ShotArt.land(_hero.spellbook, shot["creature"], at)
			# The shooter may have been replaced by its upgrade since.
			var shooter: Variant = shot["shooter"]
			if is_instance_valid(shooter):
				if alive:
					(shooter as Ally).strike(target, shot["damage"])
				_cloud(shooter as Ally, target, at, shot["roll"])
			elif alive:
				DamageTally.add("creature/" + String(shot["creature"]), target, shot["damage"])
				target.take_damage(shot["damage"])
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


# A Lich's death cloud also hurts the living around where its shot lands, a
# Magog's fireball everything there.
func _cloud(shooter: Ally, target: Creature, at: Vector2, roll: int) -> void:
	var own := AllyAbilities.of(shooter.creature_id)
	var ability := "death_cloud" if "death_cloud" in own else "fireball" if "fireball" in own else ""
	if ability.is_empty():
		return
	for creature in SpatialGrid.overlap_circle(at, AllyAbilities.entry(ability)["radius"]):
		if creature != target and not (ability == "death_cloud" and "undead" in creature.flags):
			var damage := shooter.damage_against(creature.defense_now(), roll, creature)
			DamageTally.add("creature/" + shooter.creature_id, creature, damage)
			creature.take_damage(damage)


# A spell's guests whose time is up walk off.
func _send_off_spell_guests() -> void:
	if _spell_guests.is_empty():
		return
	var now := GameClock.now()
	for ally: Ally in _spell_guests.keys():
		if not is_instance_valid(ally):
			_spell_guests.erase(ally)
		elif now >= float(_spell_guests[ally][0]):
			ally.leave(float(_spell_guests[ally][1]))
			_spell_guests.erase(ally)


# The pool's waiting shots are not in the tree, so they are freed here.
func _exit_tree() -> void:
	_shot_pool.clear()


# Numbers the army's stacks from the lowest tier, for their places round the Hero.
func _assign_slots() -> void:
	var index := 0
	for ally in all():
		ally.slot = index
		index += 1
