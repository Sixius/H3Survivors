extends SpellBase
## No damage: a spell that lasts for duration. Its target (in rules()) says who:
## - "hero": hero_stat ({stat, kind}; move_speed by percent without it) changes
##   by effect. With heal in base it heals instead: per_power x Spell Power +
##   heal Hit Points, cast only while the Hero is hurt.
## - "allies": the Hero's stacks get the ally values (Ally.buff). With all at 0
##   one stack, chosen by Settings.one_stack_target, or with random_stacks that
##   many random ones; with all at 1 every one.
##   roles, if given, limits which stacks can take it. slayer_attack is Attack
##   against the creatures in the first slayer_kinds lists of the spell's
##   slayer_kinds and every one of slayer_level, and slayer_damage is damage for
##   each of the stack's creatures against the same. only_stack_flags and not_stack_flags limit it to stacks with
##   one of those creature flags, or with none of them. Some values are worked
##   out for each stack:
##   - raise (Resurrection, Animate Dead): the stack fights with more creatures,
##     as many as per_power x Spell Power + raise Hit Points come to, at most
##     as many again as it has. It passes by stacks that would gain none.
##   - defense_to_attack (Frenzy): that share of the stack's Defense is added
##     to its Attack, and its Defense is gone.
##   - sacrifice (Sacrifice): the lowest stack gives up its creatures (all but
##     the share keep) and the highest fights with more, as raise does: worth
##     (per_power x Spell Power + the given-up creature's Hit Points +
##     sacrifice) for each creature given up. It needs two stacks.
## - "creatures": enemies within range of the Hero get creature_effect. With all
##   at 0 the nearest (or with pick "toughest" the one with the most Hit
##   Points); with all at 1 every one in a circle of radius area, laid where the
##   most of them stand within range. With permanent Forgetfulness lasts for
##   good, and the next cast passes by those who have forgotten. With sweep
##   Disrupting Ray swings across a cone that many degrees wide over
##   sweep_seconds, the picked enemy in its middle, striking each enemy it
##   passes once.

## What a stack can be given; a value left out is 0.
const ALLY_VALUES: Array[String] = ["attack", "defense", "speed", "max_damage", "damage_bonus",
		"slow_bonus", "flyer_slow", "luck", "morale", "counter", "attack_speed", "pierce_shots",
		"luck_splash", "counter_unlimited"]
## Ultimate Air Shield: how often the wind slows the flying enemies near the Hero,
## and how long each slowing lasts.
const GUST_EVERY := 0.25
const GUST_SECONDS := 0.5
## How many enemies are tried as the circle's middle, nearest first. Caps the
## cost in a crowd.
const CROWD_CANDIDATES := 24
## Long enough to outlast any run.
const PERMANENT_SECONDS := 1000000.0
## Ultimate Disrupting Ray: how wide the sweeping ray is.
const RAY_WIDTH := 16.0
## What each creature_effect does to an enemy, with effect as its strength.
## slow: speed change (-0.25 is 25% slower). curse: only the bottom of its damage
## range, less effect. weakness: effect less damage. blind: stands still until
## hurt. disrupt: effect less Defense for good, adding up. forget: shooters
## only, whose shots do effect less (at 1 they come to fight hand to hand).
## misfortune: luck lowered by effect, so blows may land weak. sorrow: morale
## lowered by effect, so blows may be let go by. berserk: attacks the nearest
## other creature within seek instead of the Hero; bosses and those already
## berserk can't be given it.
const CREATURE_EFFECTS: Array[String] = ["slow", "curse", "weakness", "blind", "disrupt", "forget",
		"misfortune", "sorrow", "berserk"]

var _hero_until := 0.0
## The effect last cast is still on until this time.
var _lasts_until := 0.0
## Stacks given the spell, so removing it can take it back.
var _stacks: Array[Ally] = []
## The Hero level, as specialties count it, the stacks were last given it at.
var _given_level := 0.0
## Ultimate Air Shield: when the wind next slows the flyers near the Hero.
var _next_gust := 0.0
## Ultimate Resurrection: when the last cast's creature stays for good (0: none
## waits), the tier of the stack it stays in (0: none; its Ally may give way to
## its upgrade meanwhile), and the Day one last stayed.
var _keep_at := 0.0
var _keep_in := 0
var _kept_day := -1000
## Ultimate Animate Dead: where and when enemies died lately ({"at", "time"}).
var _deaths: Array[Dictionary] = []
## The ray sweeping now: {"from", "to", "at": radians, "began", "struck":
## {instance id: true}, "nodes"}; else empty.
var _ray: Dictionary = {}


# A spell that counts the deaths near the Hero listens for them from the start.
func setup(spell_data: Dictionary, spell_manager: SpellManager, owner_hero: Hero) -> void:
	super.setup(spell_data, spell_manager, owner_hero)
	if spell_data.get("levels", {}).get("ultimate", {}).has("death_raise") \
			and not Events.creature_died.is_connected(_on_creature_died):
		Events.creature_died.connect(_on_creature_died)


## block is a spell entry or its on_creatures block.
static func needs(block: Dictionary) -> Array[String]:
	var result: Array[String] = []
	match block.get("target"):
		"hero":
			result.assign(["heal", "per_power"] if block.get("base", {}).has("heal") else ["duration", "effect"])
		"allies":
			result.assign(["duration", "all"])
		_:
			result.assign(["range", "all"])
			var kind: String = block.get("creature_effect", "slow")
			if kind != "disrupt":
				result.append_array(["area", "duration"])
			if kind == "berserk":
				result.append("seek")
			elif kind != "blind":
				result.append("effect")
	return result


# The Hero hurt (for a heal), a stack that can take it, or an enemy in range.
func has_target() -> bool:
	match rules().get("target"):
		"hero":
			return not _heals() or hero.hp < hero.max_hp() \
					or (stat("dispel") > 0.0 and EnemyAbilities.afflicted(hero))
		"allies":
			var stacks := _choices()
			return _sacrifice_gain(stacks) > 0 if _sacrifices() else not stacks.is_empty()
	return not _enemies().is_empty()


# Busy while the last cast's effect lasts.
func is_busy() -> bool:
	return GameClock.now() < _lasts_until or not _ray.is_empty()


# Haste, Bless and the rest wait for their last cast to wear off: casting again
# would only start it over. Heals and spells on enemies don't wait.
func holds_back() -> bool:
	var target: String = rules().get("target", "")
	return (target == "allies" or (target == "hero" and not _heals())) and is_busy()


# How long the last cast stays on the Hero or their stacks.
func time_left() -> float:
	if not holds_back() or (rules().get("target") == "allies" and stat("permanent") > 0.0):
		return 0.0
	return maxf(_lasts_until - GameClock.now(), 0.0)


## Ends the spell where it still works, for an enemy's Dispel; false when it doesn't.
func dispel() -> bool:
	if not holds_back():
		return false
	clear()
	_lasts_until = 0.0
	return true


# Casts it on the Hero, the stacks or the enemies, as its target says.
func fire() -> bool:
	var done := false
	match rules().get("target"):
		"hero":
			done = _on_the_hero()
		"allies":
			done = _on_stacks()
		_:
			done = _on_enemies()
	if not done:
		return false
	var forgotten := _kind() == "forget" and stat("permanent") > 0.0
	if _kind() != "disrupt" and not _heals() and not forgotten:
		var permanent: bool = rules().get("target") == "allies" and stat("permanent") > 0.0
		_lasts_until = GameClock.now() + (PERMANENT_SECONDS if permanent else stat("duration"))
	play_cast_sound()
	return true


# Each frame: the Hero's effect running out, and a permanent spell reaching new
# stacks.
func update(_delta: float) -> void:
	_sweep()
	if _hero_until > 0.0 and GameClock.now() >= _hero_until:
		_end_on_hero()
	_slow_flyers()
	_keep_raised()
	_keep_on_stacks()


# Takes the spell off the Hero and every stack it was given to.
func clear() -> void:
	_end_on_hero()
	_end_sweep()
	_keep_at = 0.0
	_keep_in = 0
	for ally in _stacks:
		if is_instance_valid(ally):
			ally.remove_buff(_source())
	_stacks.clear()


# Heals the Hero, or puts the spell's stat change on them for its duration,
# with its animation (or ring).
func _on_the_hero() -> bool:
	var feel := JsonFile.feel("spells")
	if _heals():
		# With dispel (Ultimate Cure) it also takes off what enemies' abilities
		# left on the Hero and their creatures.
		var cures: bool = stat("dispel") > 0.0 and EnemyAbilities.afflicted(hero)
		if hero.hp >= hero.max_hp() and not cures:
			return false
		if cures:
			EnemyAbilities.cure(hero)
		hero.heal(_heal_amount(), "spell/" + id)
		var healing := manager.animate(art("effect"), hero.position, Vector2.ZERO, 0.0, hero)
		if healing == null:
			_ring_on_hero(feel)
		else:
			# At full size it dwarfed the rider.
			healing.scale_by(float(feel.get("hero_heal_scale", 1.0)))
			# Higher, on the rider and not at the horse's feet, and in front of
			# them.
			healing.lift(float(feel.get("hero_heal_lift", 0.0)))
			healing.z_index = 1
		return true
	# The option may have moved it here from the stacks since the last cast.
	clear()
	var changes: Dictionary = rules().get("hero_stat", {"stat": "move_speed", "kind": "percent"})
	# A specialty in this spell (Xsi's Stone Skin) counts the Hero as level 1.
	hero.stats.add_modifier(_source(), changes["stat"], changes["kind"], stat("effect") * hero.skills.spell_mult(id, 1))
	# Ultimate Stone Skin: small blows do nothing.
	if stat("blow_floor") > 0.0:
		hero.stats.add_modifier(_source(), "blow_floor", "flat", stat("blow_floor"))
	_hero_until = GameClock.now() + stat("duration")
	# Ultimate Shield: the first blows after the cast do nothing.
	if stat("blocks") > 0.0:
		hero.block_blows(int(stat("blocks")), _hero_until)
	_next_gust = 0.0
	var shown := manager.animate(art("effect"), hero.position, Vector2.ZERO, 0.0, hero)
	if shown == null:
		_ring_on_hero(feel)
	else:
		# At full size and strength the game's animation would hide the rider.
		shown.scale_by(feel["hero_animation_scale"])
		shown.modulate.a = feel["hero_animation_alpha"]
		# Some sit on the rider, as Cure does, in front of them.
		var lift := float(feel.get("hero_animation_lifts", {}).get(id, 0.0))
		if lift > 0.0:
			shown.lift(lift)
			shown.z_index = 1
	return true


# The spell's ring under the Hero, when it has no animation. Without ring art
# the stand-in would be a flat coloured square, so nothing is shown then.
func _ring_on_hero(feel: Dictionary) -> void:
	if Settings.spell_circles and AssetDB.has_texture(art("area")):
		manager.flash(art("area"), hero.position, Vector2(feel["hero_ring_width"], feel["hero_ring_height"]),
				feel["effect_ring_seconds"], true)


# Gives the spell's values to one stack or all that can take it.
func _on_stacks() -> bool:
	var stacks := _choices()
	if stacks.is_empty():
		return false
	if _sacrifices():
		return _sacrifice(stacks)
	_end_on_hero()
	_given_level = hero.skills.counted_level()
	if stat("all") <= 0.0:
		if stat("random_stacks") > 0.0:
			stacks = _random_stacks(stacks)
		else:
			stacks = [_one_stack(stacks)]
	var values := _stack_values()
	# Some, as Prayer's, would hide the stack at full strength.
	var alpha := float(JsonFile.feel("spells").get("stack_hit_alphas", {}).get(id, 1.0))
	for ally in stacks:
		ally.add_buff(_source(), _own_values(_for_stack(values, ally), ally), _stack_seconds())
		var hit := manager.impact(art("hit"), ally.position, ally)
		if hit != null:
			hit.modulate.a = alpha
		if not ally in _stacks:
			_stacks.append(ally)
		# Ultimate Resurrection: of those raised, some stay when the time is up.
		if stat("keeps") > 0.0 and not ally.guest:
			_keep_at = GameClock.now() + stat("duration")
			_keep_in = int(ally.raw["level"])
	# Ultimate Mirth: each enemy the Hero's creatures defeat makes it last longer.
	if stat("kill_seconds") > 0.0 and not manager.allies.felled.is_connected(_on_felled):
		manager.allies.felled.connect(_on_felled)
	# Untyped: a stack that has gone can't be passed as an Ally, and the filter would stop there.
	_stacks.assign(_stacks.filter(func(ally: Variant) -> bool: return is_instance_valid(ally)))
	return true


# What a stack is given at the spell's level.
func _stack_values() -> Dictionary:
	var values := {}
	for value in ALLY_VALUES:
		var amount := stat(value)
		if amount != 0.0:
			values[value] = amount
	var kinds := int(stat("slayer_kinds"))
	if kinds > 0:
		var ids: Array = []
		for listed: Array in (data["slayer_kinds"] as Array).slice(0, kinds):
			ids.append_array(listed)
		values["attack_vs"] = {"ids": ids, "attack": stat("slayer_attack")}
		if stat("slayer_level") > 0.0:
			values["attack_vs"]["level"] = int(stat("slayer_level"))
			values["attack_vs"]["damage"] = stat("slayer_damage")
	return values


# At Ultimate, hero_attack and hero_defense add the Hero's own primary skill in
# full to what the spell gives. A specialty in the spell
# makes only the spell's part larger, not this one.
func _with_own_skill(values: Dictionary) -> Dictionary:
	var primary := hero.stats.primary_skills()
	var added := values
	for skill: String in ["attack", "defense"]:
		if stat("hero_" + skill) > 0.0:
			added = added.duplicate()
			added[skill] = float(added.get(skill, 0.0)) + float(primary.get(skill, 0))
	return added


# Ultimate Mirth: an enemy fell to the Hero's creatures while the spell is on.
func _on_felled(_ally: Ally, _enemy: Creature) -> void:
	var now := GameClock.now()
	var more := stat("kill_seconds")
	if more <= 0.0 or now >= _lasts_until or rules().get("target") != "allies":
		return
	var until := minf(_lasts_until + more, maxf(now + stat("kill_days_most") * Calendar.day_seconds(), _lasts_until))
	_lasts_until = until
	for ally in _stacks:
		if is_instance_valid(ally):
			ally.extend_buff(_source(), until)


# Ultimate Resurrection: when the last cast's time is up, keeps of the raised
# creatures stay in their stack for good, at most once in keep_every_days Days.
func _keep_raised() -> void:
	if _keep_at <= 0.0 or GameClock.now() < _keep_at:
		return
	_keep_at = 0.0
	var stack: Ally = manager.allies.in_tier(_keep_in) if manager.allies != null else null
	_keep_in = 0
	if stack == null or stat("keeps") <= 0.0 or Calendar.day - _kept_day < int(stat("keep_every_days")):
		return
	_kept_day = Calendar.day
	manager.allies.add_creatures(int(stack.raw["level"]), stat("keeps"))
	manager.impact(art("hit"), stack.position, stack)


# Ultimate Air Shield: while it is on the Hero, flying enemies near them are slowed.
func _slow_flyers() -> void:
	var slow := stat("slow_flyers")
	if slow <= 0.0 or _hero_until <= 0.0 or GameClock.now() < _next_gust:
		return
	_next_gust = GameClock.now() + GUST_EVERY
	for creature in SpatialGrid.in_radius(hero.position, stat("slow_flyers_range")):
		if creature.flies and creature.is_alive() and not ignores(creature):
			creature.apply_speed_effect(_source(), -slow, GUST_SECONDS)


# Ultimate Animate Dead: notes each enemy's death for death_days.
func _on_creature_died(_creature_id: String, at: Vector2, _xp: int) -> void:
	var seconds := stat("death_days") * Calendar.day_seconds()
	if seconds <= 0.0:
		return
	var now := GameClock.now()
	while not _deaths.is_empty() and now - float(_deaths[0]["time"]) > seconds:
		_deaths.pop_front()
	_deaths.append({"at": at, "time": now})


## Ultimate Animate Dead: the enemies that died within death_range of the Hero
## in the last death_days.
func deaths_near() -> int:
	var seconds := stat("death_days") * Calendar.day_seconds()
	var reach := stat("death_range")
	var now := GameClock.now()
	var found := 0
	for death in _deaths:
		if now - float(death["time"]) <= seconds and hero.position.distance_to(death["at"]) <= reach:
			found += 1
	return found


# How long a stack keeps it: for good once permanent (Ultimate Haste).
func _stack_seconds() -> float:
	return PERMANENT_SECONDS if stat("permanent") > 0.0 else stat("duration")


# A permanent spell, once cast, also goes on every stack that comes later, and
# is given anew when the Hero levels up: a specialty in it (Cyra's Haste) grows.
func _keep_on_stacks() -> void:
	if _stacks.is_empty() or stat("permanent") <= 0.0 or rules().get("target") != "allies":
		return
	var level := hero.skills.counted_level()
	var grown := level != _given_level
	_given_level = level
	for ally in _eligible():
		if grown or not ally.has_buff(_source()):
			ally.add_buff(_source(), _own_values(_for_stack(_stack_values(), ally), ally), PERMANENT_SECONDS)
			if not ally in _stacks:
				_stacks.append(ally)


## A Hero with this spell as specialty (Cyra's Haste) makes its values larger,
## most on low-level creatures, as spell_mult does for damage. What the Hero's own
## skill adds comes on top.
func _for_stack(values: Dictionary, ally: Ally) -> Dictionary:
	var mult := hero.skills.spell_mult(id, int(ally.raw.get("level", 1)))
	if mult == 1.0:
		return _with_own_skill(values)
	var scaled := values.duplicate()
	for value in ALLY_VALUES:
		if scaled.has(value):
			scaled[value] *= mult
	# Adela's Bless adds from Basic on what the specialty adds at Expert.
	if stat("specialty_bonus") > 0.0 and not scaled.has("damage_bonus"):
		scaled["damage_bonus"] = stat("specialty_bonus") * (mult - 1.0)
	# Coronius's Slayer: more Attack against the creatures it names.
	if scaled.has("attack_vs"):
		scaled["attack_vs"] = scaled["attack_vs"].duplicate()
		for what: String in ["attack", "damage"]:
			if scaled["attack_vs"].has(what):
				scaled["attack_vs"][what] *= mult
	return _with_own_skill(scaled)


# What the spell works out for this stack itself, added to its values: the
# creatures raised, and Frenzy's Defense turned into Attack.
func _own_values(values: Dictionary, ally: Ally) -> Dictionary:
	var raise := stat("raise")
	var turned := stat("defense_to_attack")
	if raise <= 0.0 and turned <= 0.0:
		return values
	var own := values.duplicate()
	if raise > 0.0:
		own["raised"] = float(_raised(ally, _raise_points()))
	if turned > 0.0:
		# Its Defense without this spell's last cast.
		ally.remove_buff(_source())
		var defense := maxf(ally.defense_now(), 0.0)
		own["attack"] = float(own.get("attack", 0.0)) + defense * turned
		own["defense"] = float(own.get("defense", 0.0)) - defense
	return own


# Hit Points a cast raises: per_power x Spell Power + the level's raise, more
# with a specialty in the spell (the Hero counting as level 1). Ultimate
# Animate Dead: death_raise more for each enemy that died near the Hero lately.
func _raise_points() -> float:
	var fallen := stat("death_raise") * deaths_near() if stat("death_raise") > 0.0 else 0.0
	return (stat("per_power") * hero.stats.get_stat("spell_power", filter()) + stat("raise") + fallen) \
			* hero.skills.spell_mult(id, 1)


# How many creatures that many Hit Points raise in a stack: whole ones, at most
# as many again as it has of its own.
func _raised(ally: Ally, points: float) -> int:
	return clampi(floori(points / maxf(float(ally.raw["hp"]), 1.0)), 0, ally.own_count())


# Whether the spell gives up one stack for another (Sacrifice).
func _sacrifices() -> bool:
	return rules()["base"].has("sacrifice")


# How many creatures Sacrifice brings the highest stack for the lowest: 0 when
# that is not worth one of them, or there is one stack only.
func _sacrifice_gain(stacks: Array[Ally]) -> int:
	if stacks.size() < 2:
		return 0
	var given: Ally = stacks.front()
	var points := (stat("per_power") * hero.stats.get_stat("spell_power", filter()) + float(given.raw["hp"])
			+ stat("sacrifice")) * given.own_count() * hero.skills.spell_mult(id, 1)
	return _raised(stacks.back(), points)


# Sacrifice: the lowest stack gives up its creatures and the highest gains.
func _sacrifice(stacks: Array[Ally]) -> bool:
	var gain := _sacrifice_gain(stacks)
	if gain <= 0:
		return false
	var given: Ally = stacks.front()
	var gains: Ally = stacks.back()
	for ally: Ally in [given, gains]:
		ally.remove_buff(_source())
	var lost := given.own_count() - floori(given.own_count() * clampf(stat("keep"), 0.0, 1.0))
	given.add_buff(_source(), {"raised": -float(lost)}, stat("duration"))
	gains.add_buff(_source(), {"raised": float(gain)}, stat("duration"))
	manager.impact(art("effect"), given.position, given)
	manager.impact(art("hit"), gains.position, gains)
	for ally: Ally in [given, gains]:
		if not ally in _stacks:
			_stacks.append(ally)
	return true


# Puts the effect on one enemy (or starts Ultimate Disrupting Ray's sweep), or on
# every one in the circle laid where most stand.
func _on_enemies() -> bool:
	var targets := _enemies()
	var everyone := stat("all") > 0.0
	if not everyone and not targets.is_empty():
		targets = [_one_enemy(targets)]
	if targets.is_empty():
		return false
	if not everyone:
		if stat("sweep") > 0.0:
			_start_sweep(targets[0])
			return true
		for creature in targets:
			_affect(creature)
			manager.impact(art("hit"), creature.position, creature)
		return true
	# The biggest group; at Ultimate (groups) the next biggest of those left too.
	var left := targets
	for group in 1 + maxi(int(stat("groups")), 0):
		if left.is_empty():
			break
		var middle := _crowd_middle(left)
		var caught := _in_circle(middle)
		for creature in SpatialGrid.overlap_circle(middle, stat("area")):
			if ignores(creature):
				creature.show_immune()
		for creature in caught:
			_affect(creature)
			manager.impact(art("hit"), creature.position, creature)
		# Without ring art the stand-in would be a flat coloured square.
		if Settings.spell_circles and AssetDB.has_texture(art("area")):
			manager.flash(art("area"), middle, Vector2.ONE * stat("area") * 2.0,
					JsonFile.feel("spells")["effect_ring_seconds"], true)
		left = left.filter(func(creature: Creature) -> bool:
			return not creature in caught and creature.position.distance_to(middle) > stat("area"))
	return true


# Ultimate Disrupting Ray: the ray sets off at one edge of its cone, made of the
# spell's "effect" art laid end to end (feel.json spells.sweep_ray).
func _start_sweep(target: Creature) -> void:
	_end_sweep()
	var aim := hero.position.angle_to_point(target.body_center())
	var half := deg_to_rad(stat("sweep")) / 2.0
	var nodes: Array[SpellEffect] = []
	if AssetDB.has_texture(art("effect")):
		var look: Dictionary = JsonFile.feel("spells")["sweep_ray"]
		for i in maxi(roundi((stat("range") - float(look["gap"])) / float(look["piece"])), 1):
			var node := manager.take_effect(art("effect"), hero.position, Vector2(float(look["piece"]), 0.0))
			node.z_index = ShotArt.FLYING_Z
			nodes.append(node)
	_ray = {"from": aim - half, "to": aim + half, "at": aim - half, "began": GameClock.now(), "struck": {},
			"nodes": nodes}
	_sweep()


# Swings the ray on round the Hero, in steps small enough that nobody it passes
# is missed, and ends it at the cone's other edge.
func _sweep() -> void:
	if _ray.is_empty():
		return
	var share := clampf((GameClock.now() - float(_ray["began"])) / maxf(stat("sweep_seconds"), 0.001), 0.0, 1.0)
	var to := lerpf(_ray["from"], _ray["to"], share)
	var reach := stat("range")
	var steps := maxi(ceili((to - float(_ray["at"])) * reach / RAY_WIDTH), 1)
	for step in steps:
		var end := hero.position + Vector2.from_angle(lerpf(_ray["at"], to, (step + 1.0) / steps)) * reach
		for creature in _takers(SpatialGrid.along_line(hero.position, end, RAY_WIDTH, true)):
			var key := creature.get_instance_id()
			if not _ray["struck"].has(key) and creature.is_alive():
				_ray["struck"][key] = true
				_affect(creature)
				manager.impact(art("hit"), creature.position, creature)
	_ray["at"] = to
	if share >= 1.0:
		_end_sweep()
		return
	var look: Dictionary = JsonFile.feel("spells")["sweep_ray"]
	var nodes: Array = _ray["nodes"]
	for i in nodes.size():
		var node: SpellEffect = nodes[i]
		node.position = hero.position + Vector2.from_angle(to) * (float(look["gap"]) + float(look["piece"]) * (i + 0.5))
		node.turn_to(to)


# Takes the ray out of the world.
func _end_sweep() -> void:
	for node: SpellEffect in _ray.get("nodes", []):
		manager.release_effect(node)
	_ray = {}


# Where the circle catches the most enemies: on one of the nearest within range,
# the nearer one on a tie.
func _crowd_middle(targets: Array[Creature]) -> Vector2:
	var tried := targets.duplicate()
	tried.sort_custom(func(a: Creature, b: Creature) -> bool:
		return hero.position.distance_squared_to(a.position) < hero.position.distance_squared_to(b.position))
	var best: Vector2 = tried[0].position
	var most := 0
	for creature: Creature in tried.slice(0, CROWD_CANDIDATES):
		var caught := _in_circle(creature.position).size()
		if caught > most:
			most = caught
			best = creature.position
	return best


# The enemies the spell can work on within its area of a point.
func _in_circle(middle: Vector2) -> Array[Creature]:
	return _takers(SpatialGrid.overlap_circle(middle, stat("area")))


# Puts the spell's effect on one enemy.
func _affect(creature: Creature) -> void:
	# A specialty in this spell (Cuthbert's Weakness) makes it stronger, most on
	# low-level creatures, as spell_mult does for damage.
	var effect := stat("effect") * hero.skills.spell_mult(id, creature.level)
	match _kind():
		"slow":
			creature.apply_speed_effect(_source(), effect, stat("duration"))
			if stat("blow_gap") > 1.0:
				creature.slow_blows(stat("blow_gap"), stat("duration"))
		"curse":
			creature.curse(stat("duration"), effect, int(stat("jumps")), stat("jump_range"), _pass_curse)
		"weakness":
			creature.weaken(effect, stat("duration"), stat("light") > 0.0)
		"blind":
			creature.blind(stat("duration"), _resist_cut())
		"disrupt":
			creature.disrupt(effect)
		"forget":
			creature.forget(minf(effect, 1.0), PERMANENT_SECONDS if stat("permanent") > 0.0 else stat("duration"))
		"misfortune":
			creature.change_luck(-roundi(effect), stat("duration"), int(stat("foe_luck")))
		"sorrow":
			creature.change_morale(-roundi(effect), stat("duration"), stat("freeze"))
		"berserk":
			creature.go_berserk(stat("duration"), stat("seek"), stat("spreads") > 0.0, _resist_cut(), _can_take)


# Ultimate Curse: a cursed creature that fell hands the curse to this one, if
# the spell can work on it. Its time starts over.
func _pass_curse(creature: Creature) -> bool:
	if ignores(creature):
		return false
	_affect(creature)
	manager.impact(art("hit"), creature.position, creature)
	return true


# Ultimate Berserk asks before it spreads: not to a creature the spell can't touch.
func _can_take(creature: Creature) -> bool:
	return not ignores(creature)


# The share of a bordered creature's resistance the Hero's Spell Power takes off.
func _resist_cut() -> float:
	return EnemyFactory.resist_cut(hero.stats.get_stat("spell_power", filter()))


# The Hero's stacks that can take the spell, lowest tier first.
func _eligible() -> Array[Ally]:
	var result: Array[Ally] = []
	if manager.allies == null:
		return result
	var roles: Array = rules().get("roles", [])
	# Flying stacks hold up flyers already, so Air Shield passes them by.
	var walkers_only := stat("flyer_slow") > 0.0
	# Mirth passes by stacks whose morale can't change (the undead, when they ignore it).
	var morale := stat("morale") != 0.0
	var only: Array = rules().get("only_stack_flags", [])
	var never: Array = rules().get("not_stack_flags", [])
	# A raising spell passes by a stack it would add nothing to.
	var points := _raise_points() if stat("raise") > 0.0 else 0.0
	# So does Bless below Expert, by one whose damage is always the same (Angels),
	# unless a specialty in it adds damage and there are others to take it too: on
	# one stack the top of its range is worth more.
	var highest_only := stat("max_damage") > 0.0 and stat("damage_bonus") <= 0.0 \
			and (stat("all") <= 0.0 or stat("specialty_bonus") <= 0.0 or hero.skills.spell_mult(id, 1) <= 1.0)
	for ally in manager.allies.all():
		if morale and ally.ignores_morale():
			continue
		var flags: Array = ally.raw.get("flags", [])
		if (not only.is_empty() and not only.any(func(flag: String) -> bool: return flag in flags)) \
				or never.any(func(flag: String) -> bool: return flag in flags):
			continue
		if points > 0.0 and _raised(ally, points) <= 0:
			continue
		# As in HoMM3, a Dragon immune to spells of this level isn't raised either.
		if points > 0.0 and int(data["spell_level"]) <= immune_up_to(ally.creature_id):
			continue
		if highest_only and ally.raw["dmg_min"] == ally.raw["dmg_max"]:
			continue
		if (roles.is_empty() or ally.role in roles) and not (walkers_only and ally.is_flying()):
			result.append(ally)
	return result


# Those a cast now chooses from: one for only some of the stacks passes by a stack
# given up whole (Sacrifice), unless it raises the fallen.
func _choices() -> Array[Ally]:
	var stacks := _eligible()
	if stat("all") > 0.0 or stat("raise") > 0.0 or _sacrifices():
		return stacks
	var standing: Array[Ally] = []
	for ally in stacks:
		if ally.count() > 0:
			standing.append(ally)
	return standing


# random_stacks of them, or all when there are fewer.
func _random_stacks(stacks: Array[Ally]) -> Array[Ally]:
	var picked: Array[Ally] = []
	for i in mini(roundi(stat("random_stacks")), stacks.size()):
		picked.append(stacks.pop_at(Rng.randi_range(0, stacks.size() - 1)))
	return picked


# The highest tier, or with the "fighting" option the stack closest to the enemy
# it is after (the highest tier when none is after one).
func _one_stack(stacks: Array[Ally]) -> Ally:
	var chosen: Ally = stacks.back()
	if Settings.one_stack_target != "fighting":
		return chosen
	var closest := INF
	for ally in stacks:
		var enemy := ally.target
		if enemy == null or not enemy.is_inside_tree() or not enemy.is_alive():
			continue
		var distance := ally.position.distance_squared_to(enemy.position)
		if distance < closest:
			closest = distance
			chosen = ally
	return chosen


# The enemies within range the spell can work on.
func _enemies() -> Array[Creature]:
	return _takers(SpatialGrid.overlap_circle(hero.position, stat("range")))


# Those the spell can work on: not ignored, and shooters for Forgetfulness.
# Berserk passes by bosses and those already berserk, so a new cast finds new
# ones.
func _takers(creatures: Array[Creature]) -> Array[Creature]:
	var result: Array[Creature] = []
	var shooters_only := _kind() == "forget"
	var berserk := _kind() == "berserk"
	var for_good := shooters_only and stat("permanent") > 0.0
	for creature in creatures:
		if for_good and creature.shot_mult() <= 0.0:
			continue
		if berserk and (creature.is_boss or creature.is_berserk()):
			continue
		if not ignores(creature) and (not shooters_only or "ranged" in creature.flags):
			result.append(creature)
	return result


# The nearest of them, or the toughest when the spell picks that way.
func _one_enemy(targets: Array[Creature]) -> Creature:
	var chosen: Creature = targets[0]
	var toughest: bool = rules().get("pick") == "toughest"
	for creature in targets:
		if toughest:
			if creature.hp > chosen.hp:
				chosen = creature
		elif hero.position.distance_squared_to(creature.position) \
				< hero.position.distance_squared_to(chosen.position):
			chosen = creature
	return chosen


# Whether the spell heals (Cure) instead of changing a stat.
func _heals() -> bool:
	return rules()["base"].has("heal")


## HoMM3's: per_power x Spell Power + the level's heal, Spell Power with
## diminishing returns where power_half is given.
# A specialty in this spell (Uland's Cure) heals more, the Hero counting as level 1.
func _heal_amount() -> float:
	return (stat("per_power") * heal_power(hero.stats.get_stat("spell_power", filter()), stat("power_half")) \
			+ stat("heal")) * hero.skills.spell_mult(id, 1)


## Spell Power as a heal counts it: SP / (1 + SP / half), half of it at half;
## all of it without half (0).
static func heal_power(power: float, half: float) -> float:
	if half <= 0.0 or power <= 0.0:
		return power
	return power / (1.0 + power / half)


# Its creature_effect: slow when not given.
func _kind() -> String:
	return rules().get("creature_effect", "slow")


# Takes the spell's stat change off the Hero.
func _end_on_hero() -> void:
	hero.stats.remove_modifiers(_source())
	if _hero_until > 0.0 and stat("blocks") > 0.0:
		hero.block_blows(0, 0.0)
	_hero_until = 0.0


# Its modifiers' and buffs' source id.
func _source() -> String:
	return Ally.SPELL_SOURCE + id
