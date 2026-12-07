class_name Ally
extends Node2D
## A stack of the Hero's Town's creatures fighting alongside them, growing each
## Week (AllyManager keeps the count). It can't be hurt, and is not in
## SpatialGrid, so spells and enemy crowding pass it by.

var creature_id := ""
## The creature's entry from ContentFilter.
var raw: Dictionary = {}
## "attacker", "defender" or "support".
var role := ""
var radius := 0.0
var speed := 0.0
## Where this ally stands among the others, set by AllyManager.
var slot := 0

## The enemy being gone after, if any.
var target: Creature
## Flying allies are in the air while they travel.
var airborne := false
## An enemy won over by Diplomacy: one creature, gone when its Days are up. Set
## before setup().
var guest := false
## How many creatures a guest stands for (Clone's copy of a stack). Set before
## setup().
var guest_count := 1

## While leaving, when it is gone; negative otherwise.
var _gone_at := -1.0
var _leave_seconds := 0.0
var _hero: Hero
var _manager: AllyManager
var _next_attack := 0.0
## Strikes to come at once at the same enemy, as {"at": GameClock time,
## "enemy": Creature, "double": a shot followed by a second, "gap": seconds after
## the last shot leaves}: good morale's extra strike and the Marksman's second
## arrow. A shooter's wait while its last shot has yet to leave.
var _follow_ups: Array[Dictionary] = []
## Shots begun but not yet let go, as {"enemy": Creature, "aim": where the
## enemy was last seen alive, "damage", "roll"}: each leaves at its shooting
## animation's climax frame (UnitSprite.climax_reached).
var _pending_shots: Array[Dictionary] = []
## A melee blow begun and not yet landed, as {"enemy": Creature, "damage",
## "roll", "hexes", "lucky"}, or empty: it lands at the middle frame of the
## attack animation (UnitSprite.climax_reached).
var _pending_blow: Dictionary = {}
## Pixels walked since the last melee strike, for jousting.
var _travelled := 0.0
## Held on the ground, with a flyer it has brought down, until this time.
var _grounded_until := 0.0
## When a flying ally last took off or landed, on GameClock.
var _airborne_changed := -INF
## When it last moved faster than still_speed, on GameClock, and which way.
var _moved_at := -INF
var _last_motion := Vector2.RIGHT
## Counts attacks, to vary the damage roll.
var _attacks := 0
## Since when a castle wall has cut it off from the Hero; negative when not.
var _cut_off_since := -1.0
## For art that vanishes and appears instead of walking (Devils); null otherwise.
var _blink: Blink
## HoMM3's box with the stack's size, at its feet.
var _count_box: StackCountBox
## Spells on this stack: source id -> {values: {name -> amount}, until}. Names
## are those of spells.json's ally values: attack, defense, speed, max_damage,
## damage_bonus, slow_bonus, flyer_slow, luck and morale.
var _buffs: Dictionary[String, Dictionary] = {}

@onready var sprite: UnitSprite = $UnitSprite
@onready var _marker: Sprite2D = $Marker


## Call after the ally is in the tree and has its position.
func setup(creature: Dictionary, hero: Hero, manager: AllyManager) -> void:
	raw = creature
	creature_id = creature["id"]
	role = AllyManager.role_for(creature)
	_hero = hero
	_manager = manager
	target = null
	_next_attack = 0.0
	_follow_ups.clear()
	_pending_shots.clear()
	_pending_blow = {}
	_travelled = 0.0
	_grounded_until = 0.0
	airborne = false
	_airborne_changed = -INF
	_moved_at = -INF
	_last_motion = Vector2.RIGHT
	sprite.setup("creature/" + creature_id)
	_blink = Blink.new(creature_id, absi(creature_id.hash())) if Blink.can(sprite) else null
	var rules := AllyManager.rules()
	radius = maxf(rules["radius"],
			AssetDB.body_width("creature/" + creature_id) * sprite.scale.x * rules["radius_per_width"])
	_update_speed()
	# A ring underfoot tells allies from enemies, the army's green, a guest's blue.
	var texture := AssetDB.get_texture("ui/ally_marker")
	_marker.texture = texture
	var ring := JsonFile.feel("ally_marker")
	_marker.scale = Vector2(ring["width"], ring["height"]) * radius / texture.get_size()
	_marker.modulate = Color(ring["guest_color"] if guest else ring["color"])
	_add_count_box(radius * ring["height"] / 2.0)
	show_count()


## Whole creatures in the stack. The count stays with the tier, so an upgrade
## keeps it.
func count() -> int:
	return guest_count if guest else _manager.count(int(raw["level"]))


## Diplomacy's white flag, for a moment.
func wave_flag() -> void:
	var rules: Dictionary = JsonFile.feel("skill_effects")["white_flag"]
	add_child(WhiteFlag.new(float(rules["height"]), float(rules["size"]), float(rules["seconds"])))


## Walks away from the Hero, fading, and is freed after seconds.
func leave(seconds: float) -> void:
	_leave_seconds = maxf(seconds, 0.001)
	_gone_at = GameClock.now() + _leave_seconds
	target = null


## Shows the stack's size in its box.
func show_count() -> void:
	_count_box.set_count(count())


# below: how far under its middle the ring underfoot reaches.
func _add_count_box(below: float) -> void:
	if _count_box == null:
		_count_box = StackCountBox.new(below)
		add_child(_count_box)


## Whether the creature can fly.
func is_flying() -> bool:
	return "flying" in raw["flags"]


## A spell's values on this stack for duration seconds. The same source
## refreshes rather than stacks.
func add_buff(source_id: String, values: Dictionary, duration: float) -> void:
	_buffs[source_id] = {"values": values, "until": GameClock.now() + duration}


## Takes one spell's values off the stack.
func remove_buff(source_id: String) -> void:
	_buffs.erase(source_id)


## Whether a spell's values are on the stack now.
func has_buff(source_id: String) -> bool:
	return _buffs.has(source_id) and GameClock.now() < _buffs[source_id]["until"]


## Attack added against this creature by spells naming it (Slayer's
## attack_vs: {ids, attack}).
func attack_against(creature_id: String) -> float:
	var total := 0.0
	for entry: Dictionary in _buffs.values():
		var against: Dictionary = entry["values"].get("attack_vs", {})
		if GameClock.now() < entry["until"] and creature_id in against.get("ids", []):
			total += against["attack"]
	return total


## All spells on the stack together for one value, 0 without any.
func buff(value: String) -> float:
	var total := 0.0
	for source: String in _buffs.keys():
		var entry: Dictionary = _buffs[source]
		if GameClock.now() >= entry["until"]:
			_buffs.erase(source)
		else:
			var amount: Variant = entry["values"].get(value, 0.0)
			total += amount if amount is float else 0.0
	return total


# Each frame: walk off if leaving; otherwise move by its role, rise or sink,
# fight and slow the enemies it touches.
func _process(delta: float) -> void:
	if _gone_at >= 0.0:
		_walk_off(delta)
		return
	_move(delta)
	_climb(delta)
	_fight()
	_slow_enemies()


## How much slower an enemy touching this ally moves, as a fraction. The
## creature's Defense is the base and the Hero's adds to it; defenders are
## better at it. Creature.speed_mult() caps the total.
func slow_strength() -> float:
	var rules := AllyManager.rules()
	var defense := defense_now()
	var bonus: float = rules["defender_slow_bonus"] if role == "defender" else 1.0
	return defense * rules["slow_per_defense"] * bonus * (1.0 + buff("slow_bonus"))


# Leaving: walks away from the Hero, fading, and is freed when its time is up.
func _walk_off(delta: float) -> void:
	var left := _gone_at - GameClock.now()
	if left <= 0.0:
		queue_free()
		return
	var away := _hero.position.direction_to(position)
	position += away * speed * delta
	sprite.update_motion(away * speed)
	modulate.a = left / _leave_seconds


# The picture rises and sinks; the marker stays on the ground.
func _climb(delta: float) -> void:
	var rules := AllyManager.rules()
	var height: float = rules["fly_height"] if airborne else 0.0
	# Only on a change: moving the sprite costs, and most of the time it stays put.
	if sprite.position.y != -height:
		sprite.position.y = move_toward(sprite.position.y, -height, rules["fly_climb_speed"] * delta)
	var layer := 1 if airborne else 0
	if z_index != layer:
		z_index = layer


# Enemies are never blocked, only slowed while they touch. Flyers are held up
# only by allies that fly too, which also force them to the ground and land with
# them.
func _slow_enemies() -> void:
	var rules := AllyManager.rules()
	var strength := slow_strength()
	for enemy in SpatialGrid.overlap_circle(position, radius + rules["slow_reach"]):
		if "flying" in enemy.flags:
			if not is_flying():
				# Air Shield on the stack lets it hold up part of a flyer's speed.
				var share := buff("flyer_slow")
				if share > 0.0:
					enemy.apply_speed_effect("ally_air_" + creature_id, -strength * share, rules["slow_linger"])
				continue
			enemy.force_down(rules["ground_seconds"])
			_set_airborne(false)
			_grounded_until = GameClock.now() + rules["ground_seconds"]
		enemy.apply_speed_effect("ally_" + creature_id, -strength, rules["slow_linger"])


## A hit on an enemy with the given Defense, struck by the whole stack. The Hero's Attack adds to the creature's own, and Offense
## (melee) or Archery (shooting) multiplies the result.
## enemy, when known, lets Slayer add its Attack against the creatures it names.
func damage_against(enemy_defense: float, roll: int, enemy: Creature = null) -> float:
	var attack := attack_now()
	if enemy != null:
		attack += attack_against(enemy.creature_id)
	return maxf(roll * count() * AllyManager.damage_bonus(attack - enemy_defense) * damage_mult(), 1.0)


## The Attack it strikes with now: the creature's, the Hero's, spells', the
## Vial of Dragon Blood's and a creature specialty's.
func attack_now() -> float:
	return raw["att"] + _hero.stats.get_stat("attack") + buff("attack") + _dragon_bonus() \
			+ _hero.skills.creature_stat_bonus(raw, "att")


## The Defense it has now, added up as attack_now() is.
func defense_now() -> float:
	return raw["def"] + _hero.stats.get_stat("defense") + buff("defense") + _dragon_bonus() \
			+ _hero.skills.creature_stat_bonus(raw, "def")


## What its damage is multiplied by now: Offense (melee) or Archery and the
## other shooting bonuses (shooters), and spells.
func damage_mult() -> float:
	var skill := _hero.stats.get_stat("ranged_damage_mult" if role == "support" else "melee_damage_mult")
	return skill * (1.0 + buff("damage_bonus"))


## One creature's damage range now, before Attack against Defense: the lowest
## and highest roll (Bless makes both the highest) times damage_mult().
func damage_range() -> Vector2:
	var low := float(raw["dmg_max"] if buff("max_damage") > 0.0 else raw["dmg_min"])
	return Vector2(low, float(raw["dmg_max"])) * damage_mult()


## Its Speed now, in HoMM3's points: the creature's, the artifacts' and a
## creature specialty's.
func speed_points() -> float:
	return float(raw["speed"]) + _hero.stats.get_stat("ally_speed") + _hero.skills.creature_speed_bonus(raw)


# Lets go shots and lands blows whose animation has reached its moment, strikes
# what follows, then, when its next attack is due, picks an enemy in reach,
# attacks it and rolls morale for an extra strike or a lost one.
func _fight() -> void:
	for shot in _pending_shots:
		if _alive(shot["enemy"]):
			shot["aim"] = (shot["enemy"] as Creature).position
	if not _pending_shots.is_empty() and sprite.climax_reached():
		_release_shots()
	if not _pending_blow.is_empty() and sprite.climax_reached():
		_land_blow()
	_strike_follow_ups()
	# A defender left behind hurries back to its guard instead of fighting on.
	if GameClock.now() < _next_attack or (_blink != null and _blink.busy()) or trailing():
		return
	var rules := AllyManager.rules()
	var shooter := role == "support"
	var enemy: Creature = null
	# Its own target when in reach, else one no other ally is after.
	var reach: float = shoot_range() if shooter else radius + rules["melee_reach"]
	var near := SpatialGrid.in_radius(position, reach) if shooter else SpatialGrid.overlap_circle(position, reach)
	# One the shots already flying at it will fell is left to them (allies.overkill).
	enemy = target if target in near and not _manager.doomed(target) else _pick(near, position, reach)
	if enemy == null:
		return
	# The one a shooter shoots at is its target, so the others see it taken.
	if shooter:
		target = enemy
	var interval: float = rules["shoot_interval" if shooter else "attack_interval"]
	_next_attack = GameClock.now() + interval
	_attack(enemy, true)
	# Good morale: a second strike at the same enemy right after (HoMM3's extra
	# turn, which can't win another), or at another in reach when the first fell
	# to the first strike. Bad morale: the next strike is lost.
	match MoraleLuck.morale_roll(morale(), _chance("morale")):
		1:
			var extra_gap := float(MoraleLuck.rules()["extra_strike_gap"])
			_follow_ups.append({"at": GameClock.now() + extra_gap, "enemy": enemy, "double": true,
					"gap": extra_gap, "or_another": true})
			_manager.show_effect("good_morale", self)
		-1:
			_next_attack += interval
			_manager.show_effect("bad_morale", self)


# One strike or shot at an enemy, with its own damage and luck rolls. double:
# a Marksman's shot or a Crusader's blow is followed by a second at the same
# enemy.
func _attack(enemy: Creature, double: bool) -> void:
	var shooter := role == "support"
	var rolled := _roll()
	var hexes := 0.0 if shooter else AllyAbilities.jousting_hexes(_travelled, float(raw["speed"]))
	if not shooter:
		_travelled = 0.0
	var lucky := MoraleLuck.luck_mult(luck(), _chance("luck"))
	var damage := _strike_damage(enemy, rolled, hexes, lucky)
	if lucky > 1.0:
		_manager.show_effect("good_luck", self)
	sprite.face(enemy.position.x - position.x, true)
	if shooter:
		# A shot still waiting on the last animation goes now, as that is cut short.
		_release_shots()
		sprite.shoot_at(enemy.position - position)
		_pending_shots.append({"enemy": enemy, "aim": enemy.position, "damage": damage, "roll": rolled})
		_add_arrows(enemy)
	else:
		# So does a blow still waiting.
		_land_blow()
		# An attack longer than the time between blows plays faster, to be seen whole.
		sprite.attack_at(enemy.position - position, float(AllyManager.rules()["attack_interval"]))
		_pending_blow = {"enemy": enemy, "damage": damage, "roll": rolled, "hexes": hexes, "lucky": lucky}
	AudioDB.play_sfx("sfx/creature/%s/%s" % [creature_id, "shoot" if shooter else "attack"])
	if sprite.climax_reached():
		_release_shots()
		_land_blow()
	var gap := AllyAbilities.second_attack_gap(creature_id)
	if double and gap >= 0.0:
		_follow_ups.append({"at": GameClock.now() + gap, "enemy": enemy, "double": false, "gap": gap})


# What one strike or shot does to enemy. hexes: the way walked since the last
# blow, for jousting. lucky: the luck roll's multiplier.
func _strike_damage(enemy: Creature, rolled: float, hexes: float, lucky: float) -> float:
	return damage_against(enemy.defense_now() * AllyAbilities.defense_left(creature_id), rolled, enemy) \
			* AllyAbilities.damage_mult(creature_id, _chance, enemy.creature_id, hexes) * lucky \
			+ AllyAbilities.death_stare_damage(creature_id, enemy, count(), _chance("death_stare"))


# Lands the blow begun, at its enemy. When that one fell meanwhile, at another
# in reach, so that no blow is lost to the wait for the animation; with none in
# reach it strikes the air.
func _land_blow() -> void:
	if _pending_blow.is_empty():
		return
	var blow := _pending_blow
	_pending_blow = {}
	# What follows comes its gap after the blow lands, not cutting the swing short.
	var now := GameClock.now()
	for entry in _follow_ups:
		entry["at"] = maxf(entry["at"], now + float(entry["gap"]))
	var enemy: Creature = blow["enemy"] if _alive(blow["enemy"]) else null
	var damage: float = blow["damage"]
	if enemy == null:
		enemy = _in_reach()
		if enemy == null:
			return
		damage = _strike_damage(enemy, blow["roll"], blow["hexes"], blow["lucky"])
	# Breath and blows all around land first, while the creature struck is
	# still there to aim past.
	var defense_left := AllyAbilities.defense_left(creature_id)
	for other in AllyAbilities.also_struck(creature_id, position, enemy):
		var hurt := damage_against(other.defense_now() * defense_left, blow["roll"], other) * float(blow["lucky"])
		DamageTally.add("creature/" + creature_id, other, hurt)
		other.take_damage(hurt)
	strike(enemy, damage)


# A Grand Elf's other arrows, let go with the first: each at another enemy in
# range, nearest first, and at the first one again when there are no more.
# Each has its own damage and luck rolls.
func _add_arrows(first: Creature) -> void:
	var more := AllyAbilities.arrows(creature_id) - 1
	if more <= 0:
		return
	var others := SpatialGrid.in_radius(position, shoot_range()).filter(
			func(creature: Creature) -> bool: return creature != first and creature.is_alive())
	others.sort_custom(func(a: Creature, b: Creature) -> bool:
		return position.distance_squared_to(a.position) < position.distance_squared_to(b.position))
	for i in more:
		var enemy: Creature = others[i] if i < others.size() else first
		var rolled := _roll()
		var damage := damage_against(enemy.defense_now() * AllyAbilities.defense_left(creature_id), rolled, enemy) \
				* AllyAbilities.damage_mult(creature_id, _chance, enemy.creature_id, 0.0) \
				* MoraleLuck.luck_mult(luck(), _chance("luck"))
		_pending_shots.append({"enemy": enemy, "aim": enemy.position, "damage": damage, "roll": rolled,
				"beside": i + 1})


# Lets the shots begun go, from where the art lets them go, at their enemies. A
# shot at one slain meanwhile still flies to where it was last seen, as a shot
# in flight does, and lands there without a hit.
func _release_shots() -> void:
	var height: float = AllyManager.rules()["shot_height"]
	for shot in _pending_shots:
		var enemy: Variant = shot["enemy"]
		var aim: Vector2 = shot["aim"]
		var launch := ShotArt.launch(sprite, position, aim, height)
		# Arrows let go together leave a little apart, so two at one enemy are both seen.
		if shot.has("beside"):
			launch["from"] += (aim - position).orthogonal().normalized() \
					* float(AllyManager.rules().get("arrow_gap", 0.0)) * int(shot["beside"])
		if _alive(enemy):
			_manager.shoot(launch["from"], enemy, shot["damage"], self, shot["roll"], launch["lift"])
		elif is_instance_valid(enemy):
			_manager.shoot(launch["from"], enemy, shot["damage"], self, shot["roll"], launch["lift"], aim)
	if not _pending_shots.is_empty():
		# What follows comes its gap after the shot leaves, not cutting the shooting short.
		var now := GameClock.now()
		for entry in _follow_ups:
			entry["at"] = maxf(entry["at"], now + float(entry["gap"]))
	_pending_shots.clear()


# Whether an enemy (which may have been freed) is still on the field and alive.
func _alive(enemy: Variant) -> bool:
	return is_instance_valid(enemy) and (enemy as Creature).is_inside_tree() and (enemy as Creature).is_alive()


## Whether a shot is begun or still to follow (a Marksman's second, morale's
## extra one): a shooter stands still until they have left.
func holds_for_shots() -> bool:
	return not _pending_shots.is_empty() or not _follow_ups.is_empty()


## Shots begun and not yet let go (a Grand Elf's two arrows).
func shots_waiting() -> int:
	return _pending_shots.size()


# The strikes due now, at their enemy while it lives.
func _strike_follow_ups() -> void:
	if not _pending_shots.is_empty() or not _pending_blow.is_empty():
		return
	var now := GameClock.now()
	var due := _follow_ups.filter(func(entry: Dictionary) -> bool: return now >= entry["at"])
	if due.is_empty():
		return
	_follow_ups.assign(_follow_ups.filter(func(entry: Dictionary) -> bool: return now < entry["at"]))
	for entry: Dictionary in due:
		var enemy: Variant = entry["enemy"]
		if is_instance_valid(enemy) and (enemy as Creature).is_inside_tree() and (enemy as Creature).is_alive():
			_attack(enemy, entry["double"])
		elif entry.get("or_another", false):
			# Its enemy fell to the first strike: the extra one finds another in reach.
			var other := _in_reach()
			if other != null:
				_attack(other, entry["double"])


# The enemy it would strike now from where it stands: its target when in reach,
# else the nearest in reach that no other ally is after. Null with none.
func _in_reach() -> Creature:
	var shooter := role == "support"
	var reach: float = shoot_range() if shooter else radius + AllyManager.rules()["melee_reach"]
	var near := SpatialGrid.in_radius(position, reach) if shooter else SpatialGrid.overlap_circle(position, reach)
	near = near.filter(func(creature: Creature) -> bool: return creature.is_alive())
	return target if target in near else _pick(near, position, reach)


## Strikes still to come at once (morale's extra one, a second arrow).
func follow_ups_waiting() -> int:
	return _follow_ups.size()


## The stack's morale, -3 to +3: the army's with Mirth on top.
func morale() -> int:
	if ignores_morale():
		return 0
	return clampi(_manager.morale_of(raw) + roundi(buff("morale")), -MoraleLuck.LIMIT,
			MoraleLuck.most(_hero.stats, "morale"))


## True for the undead while balance.json says they ignore morale.
func ignores_morale() -> bool:
	return MoraleLuck.undead_ignore() and "undead" in raw.get("flags", [])


## The stack's luck, -3 to +3: the Hero's with Fortune on top.
func luck() -> int:
	return clampi(MoraleLuck.luck_of(_hero.stats) + roundi(buff("luck")), -MoraleLuck.LIMIT,
			MoraleLuck.most(_hero.stats, "luck"))


## One blow landing, with whatever the creature's abilities add to it.
func strike(enemy: Creature, damage: float) -> void:
	AllyAbilities.on_hit(creature_id, enemy, damage, _hero, _chance)
	DamageTally.add("creature/" + creature_id, enemy, damage)
	enemy.take_damage(damage)
	AllyAbilities.after_hit(creature_id, enemy, _chance)


## How far it shoots: farther for higher levels, and with the Golden Bow.
func shoot_range() -> float:
	return AllyManager.by_level("shoot_range", int(raw["level"])) * _hero.stats.get_stat("ally_range_mult")


# The Vial of Dragon Blood's Attack and Defense, for Dragons only.
func _dragon_bonus() -> float:
	return _hero.stats.get_stat("dragon_bonus") if "dragon" in creature_id else 0.0


# The creature's Speed with the artifacts' points and a creature specialty's,
# through the speed curve.
func _update_speed() -> void:
	var rules := AllyManager.rules()
	speed = maxf(EnemyFactory.curve(rules["speed_curve"], speed_points()),
			rules["min_speed"])


# From 0 up to 1, for an ability on this attack.
func _chance(ability: String) -> float:
	return posmod(hash([Rng.current_seed, creature_id, _attacks, ability]), 1000000) / 1000000.0


# A value in the damage range. It comes from the run's seed without drawing on
# Rng, whose sequence would otherwise depend on when allies happen to strike.
func _roll() -> int:
	_attacks += 1
	# Bless: always the top of the range.
	if buff("max_damage") > 0.0:
		return int(raw["dmg_max"])
	var low := int(raw["dmg_min"])
	return low + posmod(hash([Rng.current_seed, creature_id, _attacks]), int(raw["dmg_max"]) - low + 1)


# Each role decides where it wants to be; _walk takes it there.
func _move(delta: float) -> void:
	_update_speed()
	# Shooters stand still until a shot begun or still to follow has left: a
	# Marksman doesn't walk on between its two shots. Once
	# it has left they move on, sliding while the shooting plays out.
	if role == "support" and holds_for_shots():
		sprite.update_motion(Vector2.ZERO)
		return
	match role:
		"attacker":
			_hunt(delta)
		"defender":
			_guard(delta)
		_:
			_support(delta)


## How much further than the rules say an attacker ranges from the Hero: 1 for
## an army of one, more with each other stack fighting beside the Hero
## (attacker_roam), who then has others to guard them. 1 for the other roles.
func roam() -> float:
	var rules: Dictionary = AllyManager.rules().get("attacker_roam", {})
	if role != "attacker" or rules.is_empty():
		return 1.0
	return minf(1.0 + float(rules["per_ally"]) * maxi(_manager.fighters().size() - 1, 0), float(rules["max"]))


## Whether a defender has been left behind by a riding Hero: further than
## defender_trail_distance from them while they ride. It then stops fighting and
## hurries back to its guard.
func trailing() -> bool:
	return role == "defender" and _hero.moving_for() > 0.0 \
			and position.distance_to(_hero.position) > float(AllyManager.rules().get("defender_trail_distance", INF))


# Goes out after enemies, preferring one no other attacker has picked.
func _hunt(delta: float) -> void:
	var rules := AllyManager.rules()
	var reach: float = rules["hunt_radius"] * roam()
	if not _worth_chasing(target, reach * rules["chase_slack"]):
		target = _pick_prey(reach)
	if target == null:
		_walk(_formation_spot(), delta, null)
		return
	var goal := target.position + target.position.direction_to(position) * (radius + target.radius)
	_walk(goal, delta, target)


# Stands between the Hero and the nearest enemy, and meets it if it comes close.
func _guard(delta: float) -> void:
	var rules := AllyManager.rules()
	# The nearest threat to the Hero, unless another ally is already on it.
	target = _pick(SpatialGrid.in_radius(_hero.position, rules["guard_radius"]), _hero.position,
			rules["guard_radius"])
	if target == null:
		_walk(_formation_spot(), delta, null, trailing())
		return
	# Several defenders spread out instead of standing on each other.
	var spread := _defender_spread()
	var threat := _hero.position.direction_to(target.position)
	var distance: float = rules["guard_distance"]
	var goal := _hero.position + threat.rotated(spread) * distance
	if trailing():
		# Back between the Hero and the threat first, as fast as it can.
		_walk(goal, delta, null, true)
		return
	if _hero.position.distance_to(target.position) < distance:
		goal = target.position + target.position.direction_to(position) * (radius + target.radius)
	_walk(goal, delta, target)


# Stays by the Hero, behind them as seen from the nearest enemy.
func _support(delta: float) -> void:
	var rules := AllyManager.rules()
	var reach := shoot_range()
	if not (_worth_chasing(target, INF) and position.distance_to(target.position) <= reach and target not in _taken()):
		target = _pick(SpatialGrid.in_radius(position, reach), position, reach)
	var goal := _formation_spot()
	if target != null:
		goal = _hero.position + target.position.direction_to(_hero.position).rotated(rules["support_spread"] * (slot % 3 - 1)) \
				* rules["follow_distance"]
	# Fallen behind, it hurries to catch up.
	_walk(goal, delta, target, position.distance_to(_hero.position) > float(rules.get("support_trail_distance", INF)))


# Pooled enemies are reused, so a dead or distant one is let go.
func _worth_chasing(creature: Creature, reach: float) -> bool:
	return creature != null and creature.is_inside_tree() and creature.is_alive() \
			and creature.position.distance_to(_hero.position) <= reach


# An attacker's next enemy, within reach of the Hero.
func _pick_prey(reach: float) -> Creature:
	return _pick(SpatialGrid.in_radius(_hero.position, reach), position, reach)


# The enemies other allies and guests are after that their next blow will fell.
func _felled_by_others() -> Array[Creature]:
	var result: Array[Creature] = []
	for ally in _manager.fighters():
		var prey := ally.target
		if ally != self and prey != null and is_instance_valid(prey) and prey.is_alive() \
				and ally.expected_blow(prey) >= prey.hp:
			result.append(prey)
	return result


# The enemies the other allies and guests are after.
func _taken() -> Array[Creature]:
	var result: Array[Creature] = []
	for ally in _manager.fighters():
		if ally != self and ally.target != null:
			result.append(ally.target)
	return result


## What one strike of the whole stack at an enemy comes to on a middling roll.
func expected_blow(enemy: Creature) -> float:
	return damage_against(enemy.defense_now(), (int(raw["dmg_min"]) + int(raw["dmg_max"])) / 2, enemy)


# The candidate nearest to from, where one another ally is after counts as
# penalty farther, so several allies spread over the enemies instead of all
# striking the same one. One standing near another ally's enemy counts a little
# farther too (allies.hunt_apart), so they don't all hunt the same way and
# bunch up. One that another ally's next blow, or the shots
# flying at it, will fell counts allies.overkill.penalty farther still, so
# strong stacks near a weak enemy go for different ones.
# A shooter also counts allies.shot_at_penalty farther for each shot of
# another's flying at it, so shooters lean a little toward different enemies
# when there are several. A creature bank's guard counts
# up to allies.bank_pull.pull nearer, the nearer the Hero is to its bank. For
# a defender, one behind the Hero counts up to allies.defender_front farther.
func _pick(candidates: Array[Creature], from: Vector2, penalty: float) -> Creature:
	var taken := _taken()
	var felled := _felled_by_others()
	var overkill := float(AllyManager.rules().get("overkill", {}).get("penalty", 0.0))
	var taken_mult := float(AllyManager.rules().get("taken_mult", 1.0))
	var apart: Dictionary = AllyManager.rules().get("hunt_apart", {})
	var within := float(apart.get("within", 0.0))
	var shot_at := float(AllyManager.rules().get("shot_at_penalty", 0.0)) if role == "support" else 0.0
	var bank_pull: Dictionary = AllyManager.rules().get("bank_pull", {})
	var front := float(AllyManager.rules().get("defender_front", 0.0)) if role == "defender" else 0.0
	var ahead := _hero.facing.normalized() if _hero.facing.length() > 0.1 else Vector2.RIGHT
	var best: Creature = null
	var best_score := INF
	for creature in candidates:
		# Each ally already on it counts again, times allies.taken_mult, so even
		# strong enemies, stacks and bosses don't draw them all.
		var score := from.distance_to(creature.position) + penalty * taken_mult * taken.count(creature)
		if creature in felled or _manager.doomed(creature):
			score += overkill
		if shot_at > 0.0:
			score += shot_at * _manager.shots_at(creature, self)
		if not bank_pull.is_empty() and creature.behavior is BankGuardBehavior:
			score -= _bank_pull(bank_pull, (creature.behavior as BankGuardBehavior).bank)
		if front > 0.0 and creature.position != _hero.position:
			# 0 straight ahead, 1 straight behind.
			score += front * (1.0 - ahead.dot((creature.position - _hero.position).normalized())) / 2.0
		if within > 0.0 and not creature in taken:
			for other in taken:
				var gap := creature.position.distance_to(other.position)
				if gap < within:
					score += float(apart["penalty"]) * (1.0 - gap / within)
		if score < best_score:
			best = creature
			best_score = score
	return best


# How much nearer a guard of the bank at bank counts: bank_pull's pull with the
# Hero at the bank, nothing from within pixels away.
func _bank_pull(bank_pull: Dictionary, bank: Vector2) -> float:
	var within := float(bank_pull["within"])
	if within <= 0.0:
		return 0.0
	var closeness := 1.0 - _hero.position.distance_to(bank) / within
	return float(bank_pull["pull"]) * clampf(closeness, 0.0, 1.0)


# Its place around the Hero, or beside the Hero when a castle wall is in the way.
func _rejoin_spot() -> Vector2:
	var spot := _formation_spot()
	var ground := _hero.map.siege_ground if _hero.map != null else null
	if ground == null:
		return spot
	spot = ground.nearest_open(spot)
	return spot if ground.can_reach(spot, _hero.position) else _hero.position


# The angle off the middle a defender takes among the defenders, so they stand
# side by side rather than on each other.
func _defender_spread() -> float:
	var defenders := _manager.all().filter(func(a: Ally) -> bool: return a.role == "defender")
	return (defenders.find(self) - (defenders.size() - 1) / 2.0) * float(AllyManager.rules()["defender_spread"])


# The ally's own place around the Hero when there is nothing to do: attackers
# stand guard in a ring further out than the defenders and shooters, and
# defenders in a row ahead of the Hero, the way they ride.
func _formation_spot() -> Vector2:
	var rules := AllyManager.rules()
	if role == "defender":
		var ahead := _hero.facing if _hero.facing.length() > 0.1 else Vector2.RIGHT
		return _hero.position + ahead.rotated(_defender_spread()) * float(rules["follow_distance"])
	var angle := TAU * slot / maxi(_manager.fighters().size(), 1) + PI / 2.0
	var distance: float = rules["attacker_follow_distance"] if role == "attacker" else rules["follow_distance"]
	return _hero.position + Vector2.from_angle(angle) * distance


# Takes off or lands, noting when, so it doesn't bob up and down.
func _set_airborne(up: bool) -> void:
	if airborne != up:
		airborne = up
		_airborne_changed = GameClock.now()


# Steps toward goal, keeping apart from other allies and off the Hero.
# catch_up: never slower than a hurry, to get back to a Hero riding away.
func _walk(goal: Vector2, delta: float, look_at_creature: Creature, catch_up := false) -> void:
	var rules := AllyManager.rules()
	var pace := speed * (1.0 + buff("speed"))
	var hero_speed := _hero.stats.get_stat("move_speed")
	# Standing guard by the Hero (no enemy to go for), a faster creature keeps the
	# Hero's pace, so it doesn't dash ahead, stop and dash again.
	# A defender may go a little faster, to get back in front of a moving Hero.
	if look_at_creature == null and not catch_up:
		pace = minf(pace, hero_speed * (float(rules["hurry"]) if role == "defender" else 1.0))
	var from_hero := position.distance_to(_hero.position)
	# An attacker's leash is longer the more creatures fight beside the Hero.
	var leash: float = rules["leash"] * roam()
	# Never left behind: it hurries when far off, and rejoins when very far.
	if from_hero > leash * rules["rejoin_leashes"]:
		position = _rejoin_spot()
		return
	var hurry := maxf(pace, hero_speed * rules["hurry"])
	if catch_up:
		pace = hurry
	if from_hero > leash:
		pace = hurry
		goal = _hero.position
	else:
		# The leash tightens the further out it is: its goal bends toward the
		# Hero and it hurries, more and more, from leash_pull_from to leash.
		var from: float = rules["leash_pull_from"] * roam()
		var pull := clampf((from_hero - from) / maxf(leash - from, 1.0), 0.0, 1.0)
		if pull > 0.0:
			goal = goal.lerp(_hero.position, pull * pull)
			pace = lerpf(pace, hurry, pull)
	var ground := _hero.map.siege_ground if _hero.map != null else null
	if ground != null and not airborne:
		if not ground.can_reach(position, _hero.position):
			# Allies can't climb: cut off, it rejoins beside the Hero after a while.
			if _cut_off_since < 0.0:
				_cut_off_since = GameClock.now()
			elif GameClock.now() >= _cut_off_since + float(ground.rules["ally_rejoin_seconds"]):
				_cut_off_since = -1.0
				position = _rejoin_spot()
				return
		else:
			_cut_off_since = -1.0
			# Round the walls towards the Hero while they are in the way.
			var straight := position.direction_to(goal)
			var way := ground.steer(position, _hero.position, straight)
			if way != straight:
				goal = position + way * position.distance_to(goal)
		if ground.is_moat(position):
			pace *= float(ground.rules["moat_speed"])
	var velocity := Vector2.ZERO
	if position.distance_to(goal) > rules["arrive_distance"]:
		velocity = position.direction_to(goal) * minf(pace, position.distance_to(goal) / maxf(delta, 0.001))
	# Not shoved along while fading in or out, or it would be seen to slide.
	var still := false
	if _blink != null:
		velocity = _blink.velocity(sprite, velocity, position.distance_to(goal), delta)
		still = _blink.busy() and velocity.is_zero_approx()
	# Not sliding along mid-blow; a shooter whose shots have left may.
	if sprite.holds_still() and not (role == "support" and not holds_for_shots()):
		velocity = Vector2.ZERO
		still = true
	var next := position + velocity * delta
	for other in (_manager.fighters() if not still else []):
		var room: float = (radius + other.radius) * rules["spacing"]
		if other != self and next.distance_to(other.position) < room:
			next += other.position.direction_to(next) * (room - next.distance_to(other.position)) * rules["spacing_push"]
	var clear: float = radius + rules["hero_clearance"]
	if next.distance_to(_hero.position) < clear and not still:
		# It gives way slowly, so the Hero rides through rather than shoving it along.
		next = next.move_toward(_hero.position + _hero.position.direction_to(next) * clear,
				rules["hero_push_speed"] * delta)
	if is_flying():
		# Up once the Hero has ridden a while, or for a long journey; down on
		# arrival once the Hero has stood still a while. Each lasts a least time,
		# so short stops, dodges and blows nearby don't keep it bobbing.
		var left := next.distance_to(goal)
		var resting: bool = _hero.still_for() >= float(rules["land_after_still"])
		var held: float = rules["min_air_seconds"] if airborne else rules["min_ground_seconds"]
		if GameClock.now() >= _airborne_changed + held:
			if not airborne and GameClock.now() >= _grounded_until \
					and (_hero.moving_for() >= float(rules["takeoff_after_moving"]) or left > rules["takeoff_distance"]):
				_set_airborne(true)
			elif airborne and resting and left <= rules["land_distance"]:
				_set_airborne(false)
	if ground != null and not airborne:
		next = ground.slide(position, next)
	var moved := (next - position) / maxf(delta, 0.001)
	_travelled += position.distance_to(next)
	position = next
	var walking: bool = moved.length() > rules["still_speed"]
	if walking:
		_moved_at = GameClock.now()
		_last_motion = moved
	# Trailing a riding Hero it stops and starts from frame to frame; it keeps its
	# walk a moment after stopping, and a flyer in the air always flies, so it
	# isn't seen landing and taking off many times a second.
	var keeps_going := airborne or GameClock.now() < _moved_at + float(rules["motion_hold_seconds"])
	if walking:
		sprite.update_motion(moved)
	elif keeps_going and not sprite.holds_still():
		sprite.update_motion(_last_motion)
	else:
		sprite.update_motion(Vector2.ZERO)
	# Walking, it faces the way it goes, so it never walks backwards.
	if look_at_creature != null and not walking:
		sprite.face(look_at_creature.position.x - position.x)
