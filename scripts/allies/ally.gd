class_name Ally
extends Node2D
## A stack of the Hero's Town's creatures fighting alongside them, growing each
## Week (AllyManager keeps the count). It can't be hurt, and is not in
## SpatialGrid, so spells and enemy crowding pass it by.

## What an enemy creature's ability left on this stack is a buff with this
## before its id.
const AFFLICTION := "enemy_"
## What a Hero's spell on a stack is kept under, before the spell's id (the
## effect behavior's source).
const SPELL_SOURCE := "spell_"
## A buff with more seconds left than this lasts the whole run.
const LASTING_SECONDS := 100000.0
## The spell whose picture stands for an enemy ability's effect, where the
## ability's id isn't a spell's; and for each value a caster's spell gives.
const EFFECT_PICTURES := {"binding": "bind", "petrify": "stone_gaze", "blinding": "blind", "hold": "paralyze",
		"aging": "age"}
const BENEFIT_PICTURES := {"max_damage": "bless", "speed": "haste", "defense": "stone_skin"}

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
## The weight of the enemies in its Defend's reach this frame that a heavy
## enough stack could stop (none for a stack that holds nothing): what the run
## log sets against its Defend, to see how many creatures the crowd asks for.
var pressing := 0.0
## An enemy won over by Diplomacy: one creature, gone when its Days are up. Set
## before setup().
var guest := false
## How many creatures a guest stands for (Clone's copy of a stack). Set before
## setup().
var guest_count := 1
## Whether a Summon Elemental spell brought it.
var summoned := false

## While leaving, when it is gone; negative otherwise.
var _gone_at := -1.0
var _leave_seconds := 0.0
var _hero: Hero

const DEATH_STARE_ART := "ui/effect/death_stare"
var _manager: AllyManager
var _next_attack := 0.0
## The count last shown in its box.
var _shown_count := -1
## When it last struck back for the Hero (Counterstrike), within the last second.
var _answers: Array[float] = []
## Strikes to come at once at the same enemy, as {"at": GameClock time,
## "enemy": Creature, "serial": that enemy's, "double": a shot followed by a
## second, "gap": seconds after the last shot leaves}: good morale's extra strike and the Marksman's second
## arrow. A shooter's wait while its last shot has yet to leave.
var _follow_ups: Array[Dictionary] = []
## Shots begun but not yet let go, as {"enemy": Creature, "serial": that
## enemy's, "aim": where the enemy was last seen alive, "damage", "roll"}: each leaves at its shooting
## animation's climax frame (UnitSprite.climax_reached).
var _pending_shots: Array[Dictionary] = []
## The serial of the enemy a shooter shot at last.
var _shot_serial := 0
## A melee blow begun and not yet landed, as {"enemy": Creature, "serial",
## "damage", "roll", "hexes", "lucky"}, or empty: it lands at the middle frame of the
## attack animation (UnitSprite.climax_reached).
var _pending_blow: Dictionary = {}
## The ring shown round it as a blow all around lands (feel.json's
## all_around_ring), made the first time; one per stack, used again.
var _ring: Burst
## A jousting charge carried on past the enemy struck, as {"way": its
## direction, "left": pixels still to ride, "roll", "hexes", "lucky": the
## blow's, "struck": those it has struck}; empty when not ramming.
var _ram: Dictionary = {}
## Counts attacks, to vary the damage roll.
var _attacks := 0
## HoMM3's box with the stack's size, at its feet.
var _count_box: StackCountBox
## Spells on this stack: source id -> {values: {name -> amount}, until}. Names
## are those of spells.json's ally values: attack, defense, speed, max_damage,
## damage_bonus, slow_bonus, flyer_slow, luck, morale, attack_speed (0.5: it
## strikes half again as fast) and pierce_shots (its shots fly on through
## enemies). What enemy creatures'
## abilities leave on it is kept here too (afflict), under AFFLICTION + id, with
## min_damage (Curse) and held (Paralyze, Stone gaze: it stands and can't strike or cast).
var _buffs: Dictionary[String, Dictionary] = {}
## Whether it wears the tint of an affliction now.
var _tinted := false
## When its abilities next act by themselves (AllyAbilities.update), on
## GameClock, and how many rounds they have.
var ability_next := 0.0
var ability_round := 0
## Where it goes and how it gets there.
var movement := AllyMovement.new(self)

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
	cure()
	_follow_ups.clear()
	_pending_shots.clear()
	_pending_blow = {}
	if _ring != null:
		_ring.visible = false
	_ram = {}
	airborne = false
	movement.begin(hero, manager)
	ability_round = 0
	# Each stack begins its rounds at its own moment.
	ability_next = GameClock.now() + AllyAbilities.round_seconds() \
			* (posmod(hash([Rng.current_seed, creature_id, "start"]), 1000) / 1000.0)
	sprite.setup("creature/" + creature_id)
	movement.blink = Blink.new(creature_id, absi(creature_id.hash())) if Blink.can(sprite) else null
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


## The Hero it fights beside.
func hero() -> Hero:
	return _hero


## Whole creatures fighting in the stack now: its own and those a spell raised
## or took for a while (Resurrection, Animate Dead, Sacrifice), never below 0.
func count() -> int:
	return maxi(own_count() + roundi(buff("raised")), 0)


## Whole creatures of the stack's own. The count stays with the tier, so an
## upgrade keeps it.
func own_count() -> int:
	return guest_count if guest else _manager.count(int(raw["level"]))


## Counterstrike: strikes back at once at a creature that hit the Hero,
## wherever it stands, at most as many times a second as the spell gives
## (the stack's "counter"); without a limit at Ultimate. Not while it is held.
func answer(attacker: Creature) -> void:
	var most := roundi(buff("counter"))
	if most <= 0 or _gone_at >= 0.0 or is_held() or count() <= 0 or not AllyTargeting.alive(attacker):
		return
	var now := GameClock.now()
	while not _answers.is_empty() and now - _answers[0] >= 1.0:
		_answers.pop_front()
	if _answers.size() >= most and buff("counter_unlimited") <= 0.0:
		return
	_answers.append(now)
	strike(attacker, _strike_damage(attacker, _roll(), 0.0, 1.0))


# A blow all around lands: for the creatures feel.json's all_around_ring
# names (their own attack barely shows it), a ring spreads out to its reach.
func _show_ring() -> void:
	var rules: Dictionary = JsonFile.feel("all_around_ring")
	if not creature_id in rules.get("creatures", []) or not "attack_all_around" in AllyAbilities.of(creature_id):
		return
	if _ring == null:
		_ring = Burst.new()
		_ring.z_index = 1
		add_child(_ring)
	var shown := rules.duplicate()
	shown["radius"] = float(AllyAbilities.entry("attack_all_around")["reach"])
	_ring.show_burst(Vector2.UP * float(rules["height"]), shown)
	_ring.visible = true


## Diplomacy's white flag, for a moment.
func wave_flag() -> void:
	var rules: Dictionary = JsonFile.feel("skill_effects")["white_flag"]
	add_child(WhiteFlag.new(float(rules["height"]), float(rules["size"]), float(rules["seconds"])))


## Walks away from the Hero, fading, and is freed after seconds.
func leave(seconds: float) -> void:
	_leave_seconds = maxf(seconds, 0.001)
	_gone_at = GameClock.now() + _leave_seconds
	target = null


## Shows the stack's size in its box, and a stack given up whole as faint.
func show_count() -> void:
	_shown_count = count()
	_count_box.set_count(_shown_count)
	# One walking off fades by the same alpha.
	if _gone_at < 0.0:
		modulate.a = 1.0 if _shown_count > 0 else float(JsonFile.feel("ally_marker")["given_up_alpha"])


# below: how far under its middle the ring underfoot reaches.
func _add_count_box(below: float) -> void:
	if _count_box == null:
		_count_box = StackCountBox.new(below)
		add_child(_count_box)
	else:
		_count_box.place(below)


## Whether the creature can fly.
func is_flying() -> bool:
	return "flying" in raw["flags"]


## The army it is part of.
func manager() -> AllyManager:
	return _manager


## A spell's values on this stack for duration seconds. The same source
## refreshes rather than stacks.
func add_buff(source_id: String, values: Dictionary, duration: float) -> void:
	_buffs[source_id] = {"values": values, "until": GameClock.now() + duration}


## Takes one spell's values off the stack.
func remove_buff(source_id: String) -> void:
	_buffs.erase(source_id)


## Moves the time a spell's values end at (Ultimate Mirth). Nothing without them.
func extend_buff(source_id: String, until: float) -> void:
	if _buffs.has(source_id):
		_buffs[source_id]["until"] = until


## An enemy creature's ability lands on this stack for seconds (EnemyAbilities):
## values as a spell's, negative to weaken. The same one again starts its time
## over. word: what rises over it ("Cursed").
func afflict(id: String, values: Dictionary, seconds: float, word: String) -> void:
	add_buff(AFFLICTION + id, values, seconds)
	_buffs[AFFLICTION + id]["word"] = word
	_hero.effects.applied_to.emit(self, word)
	_show_afflicted()


## What enemy creatures' abilities have on this stack now, as {id, name, left}.
func afflictions() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for source: String in _buffs:
		var left: float = _buffs[source]["until"] - GameClock.now()
		if source.begins_with(AFFLICTION) and left > 0.0:
			result.append({"id": source.trim_prefix(AFFLICTION), "name": _buffs[source].get("word", ""), "left": left})
	return result


## Everything on this stack now, for its card's boxes: the Hero's spells, a
## caster's spell and what enemy creatures' abilities left, as {name, picture
## (a spell's small one, "" without), left (seconds; INF for the whole run),
## harmful}; the harmful first, then those soonest over.
func effects_now() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for source: String in _buffs:
		var entry: Dictionary = _buffs[source]
		var left: float = entry["until"] - GameClock.now()
		if left <= 0.0:
			continue
		var spell := ""
		var word := ""
		var harmful := false
		if source.begins_with(AFFLICTION):
			var id := source.trim_prefix(AFFLICTION)
			spell = EFFECT_PICTURES.get(id, id)
			word = entry.get("word", "")
			harmful = true
		elif source.begins_with(SPELL_SOURCE):
			spell = source.trim_prefix(SPELL_SOURCE)
			word = SpellData.shown_name(SpellData.find(spell))
		elif source == AllyAbilities.BLOODLUST:
			spell = "bloodlust"
		elif source == AllyAbilities.BENEFIT:
			for value: String in BENEFIT_PICTURES:
				if entry["values"].has(value):
					spell = BENEFIT_PICTURES[value]
		else:
			continue
		if word.is_empty():
			word = SpellData.shown_name(SpellData.find(spell))
		result.append({"name": word, "picture": "spell/%s/small" % spell, "harmful": harmful,
				"left": left if left < LASTING_SECONDS else INF})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["harmful"] != b["harmful"]:
			return a["harmful"]
		return a["left"] < b["left"])
	return result


func is_afflicted() -> bool:
	return not afflictions().is_empty()


## Takes off everything enemy creatures' abilities left on it (Cure).
func cure() -> void:
	for source: String in _buffs.keys():
		if source.begins_with(AFFLICTION):
			_buffs.erase(source)
	_show_afflicted()


## Struck by an enemy's attack that takes in an area: it can't strike for
## seconds (abilities.json enemy_rules.stagger_seconds).
func stagger(seconds: float) -> void:
	_next_attack = maxf(_next_attack, GameClock.now() + seconds)


## True while Paralyze, Stone gaze, Binding or Blinding holds it.
func is_held() -> bool:
	return buff("held") > 0.0


# The tint the Hero wears under an effect, on this stack while it has one.
func _show_afflicted() -> void:
	var now := is_afflicted()
	if now == _tinted or sprite == null:
		return
	_tinted = now
	var rules: Dictionary = JsonFile.feel("hero_effect_text")
	sprite.modulate = Color(rules["tint"] as String) if now and rules.has("tint") else Color.WHITE


## Whether a spell's values are on the stack now.
func has_buff(source_id: String) -> bool:
	return _buffs.has(source_id) and GameClock.now() < _buffs[source_id]["until"]


## "attack", or "damage" for each of its creatures, added against an enemy by
## spells naming it or its level (Slayer's attack_vs: {ids, level, attack,
## damage}).
func added_against(enemy: Creature, what: String) -> float:
	var total := 0.0
	for entry: Dictionary in _buffs.values():
		var against: Dictionary = entry["values"].get("attack_vs", {})
		if GameClock.now() < entry["until"] and (enemy.creature_id in against.get("ids", [])
				or enemy.level == int(against.get("level", -1))):
			total += float(against.get(what, 0.0))
	return total


## How many times its usual pace it strikes and shoots at now (Ultimate
## Bloodlust and Frenzy).
func attack_pace() -> float:
	return 1.0 + maxf(buff("attack_speed"), 0.0)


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
# fight and stop or slow the enemies it touches.
func _process(delta: float) -> void:
	if _gone_at >= 0.0:
		_walk_off(delta)
		return
	# A spell may have raised or taken creatures, or what it gave has run out.
	var fighting := count()
	if fighting != _shown_count:
		show_count()
	if _tinted:
		_show_afflicted()
	if _ring != null and _ring.visible:
		_ring.visible = _ring.advance()
	# Held by an enemy's ability, it stands where it is and can't strike, cast or
	# heal. Its rounds stand still too, as a held enemy's do: one that came due
	# meanwhile is had as soon as it is free.
	if is_held():
		_drop_begun()
		_ram = {}
		# Held while it teleports (Devils), it comes out of its flames first.
		if movement.blink != null and movement.blink.busy():
			movement.move(delta)
			_climb(delta)
		else:
			sprite.update_motion(Vector2.ZERO)
		_defend()
		return
	AllyAbilities.update(self, _hero)
	# Given up whole, it has nobody left to finish a blow, shot or charge begun; a
	# shooter would stand waiting for it.
	if fighting <= 0:
		_drop_begun()
		_ram = {}
	if not _ram.is_empty():
		_ride_through(delta)
		_climb(delta)
		_defend()
		return
	_update_speed()
	movement.move(delta)
	_climb(delta)
	# A stack given up whole (Sacrifice) only follows until it is back.
	if fighting > 0:
		_fight()
		_defend()


## How much slower an enemy touching this ally moves, as a fraction. The
## creature's Defense is the base and the Hero's adds to it; defenders are
## better at it. Creature.speed_mult() caps the total.
func slow_strength() -> float:
	var rules := AllyManager.rules()
	# Below 0 (Frenzy, then a Disease) it slows nothing: it never speeds them up.
	var defense := maxf(defense_now(), 0.0)
	var bonus: float = rules["defender_slow_bonus"] if role == "defender" else 1.0
	return defense * rules["slow_per_defense"] * bonus * (1.0 + buff("slow_bonus"))


## Its Defend: the weight of enemies it can stop, count x Hit Points x (1 +
## per_defense x its Defense with the Hero's) x its role's share (allies.defend).
func defend() -> float:
	return AllyManager.defend_weight(raw, count(), defense_now())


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


# Defend: of the enemies within allies.defend.zone pixels of touching it, it
# stops the lightest while their weight together stays within its own, and
# slows the rest of those it touches. Flyers are held up only by
# allies that fly too, which also force them to the ground and land with them;
# one that has landed by itself may be stopped by any. Stronger creatures
# (allies.defend.levels_above) and those Creature.may_be_held refuses are only
# slowed. A hold wears through sooner the less the stack outweighs what it holds.
func _defend() -> void:
	var rules := AllyManager.rules()
	var strength := slow_strength()
	var holds: Dictionary = rules["defend"]
	var touch: float = radius + rules["slow_reach"]
	var full := defend()
	var held := 0.0
	pressing = 0.0
	var touching := SpatialGrid.overlap_circle(position, touch + (float(holds["zone"]) if full > 0.0 else 0.0))
	# Each enemy's weight, read once: nothing below changes an enemy's Hit
	# Points. Only a stack that can hold asks for it.
	var weights: Array[float] = []
	if full > 0.0:
		for enemy in touching:
			weights.append(enemy.weight())
	if full > 0.0 and touching.size() > 1:
		# The lightest first; serial settles a tie, so every run holds the same ones.
		var order := range(touching.size())
		order.sort_custom(func(a: int, b: int) -> bool:
			return weights[a] < weights[b] or (weights[a] == weights[b] and touching[a].serial < touching[b].serial))
		var sorted: Array[Creature] = []
		var sorted_weights: Array[float] = []
		for i: int in order:
			sorted.append(touching[i])
			sorted_weights.append(weights[i])
		touching = sorted
		weights = sorted_weights
	for i in touching.size():
		var enemy := touching[i]
		var weight := weights[i] if full > 0.0 else 0.0
		if full > 0.0 and may_hold(enemy, holds):
			pressing += weight
		# In the zone but not touching: stopped if it fits, else left alone.
		if position.distance_to(enemy.position) > touch + enemy.radius:
			if not (enemy.flies and enemy.airborne and not is_flying()) and _hold(enemy, weight, full, held, holds, rules):
				held += weight
			continue
		if "flying" in enemy.flags:
			if not is_flying():
				if not enemy.airborne and _hold(enemy, weight, full, held, holds, rules):
					held += weight
					continue
				# Air Shield on the stack lets it hold up part of a flyer's speed.
				var share := buff("flyer_slow")
				if share > 0.0:
					enemy.apply_speed_effect("ally_air_" + creature_id, -strength * share, rules["slow_linger"])
				continue
			enemy.force_down(rules["ground_seconds"])
			movement.ground(rules["ground_seconds"])
		if _hold(enemy, weight, full, held, holds, rules):
			held += weight
			continue
		enemy.apply_speed_effect("ally_" + creature_id, -strength, rules["slow_linger"])


## Whether a stack heavy enough could stop enemy: one Creature.may_be_held allows,
## not too strong, and not a flyer in the air passing over one that can't fly.
## holds: allies.defend.
func may_hold(enemy: Creature, holds: Dictionary) -> bool:
	if enemy.flies and enemy.airborne and not is_flying():
		return false
	return enemy.may_be_held() and enemy.level <= int(raw["level"]) + int(holds["levels_above"])


# Stops enemy when it may be stopped and its weight (Creature.weight()) still
# fits within full beside the weight already held. True when it is stopped.
func _hold(enemy: Creature, weight: float, full: float, held: float, holds: Dictionary, rules: Dictionary) -> bool:
	if full <= 0.0 or held + weight > full or not may_hold(enemy, holds):
		return false
	var breaking: Dictionary = holds["break"]
	var seconds := float(breaking["least"]) * pow(full / maxf(held + weight, 0.001), float(breaking["power"]))
	return enemy.hold(minf(seconds, float(breaking["most"])), rules["slow_linger"], float(holds["free_seconds"]))


## A hit on an enemy with the given Defense, struck by the whole stack. The Hero's Attack adds to the creature's own, and Offense
## (melee) or Archery (shooting) multiplies the result.
## enemy, when known, lets Slayer add its Attack and damage against the creatures
## it names.
func damage_against(enemy_defense: float, roll: int, enemy: Creature = null) -> float:
	var attack := attack_now()
	var each := float(roll)
	if enemy != null:
		attack += added_against(enemy, "attack")
		each += added_against(enemy, "damage")
	return maxf(each * count() * AllyManager.damage_bonus(attack - enemy_defense) * damage_mult(), 1.0)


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
		if AllyTargeting.same(shot["enemy"], shot["serial"]):
			shot["aim"] = (shot["enemy"] as Creature).position
	if not _pending_shots.is_empty() and sprite.climax_reached():
		_release_shots()
	if not _pending_blow.is_empty() and sprite.climax_reached():
		_land_blow()
	_strike_follow_ups()
	# A defender left behind hurries back to its guard instead of fighting on.
	if GameClock.now() < _next_attack or (movement.blink != null and movement.blink.busy()) \
			or movement.trailing():
		return
	# A jousting stack strikes with a charge behind it, and takes a run-up for one first.
	if movement.charge_short() and GameClock.now() < _next_attack + float(AllyAbilities.ram(creature_id).get("run_up_patience", 0.0)):
		return
	# Fear (an enemy Azure Dragon): the living don't strike while it lasts.
	if _hero.effects.has("fear") and not "undead" in raw["flags"] and not "non_living" in raw["flags"]:
		return
	# Strikes there was no time for go at once now, or they would pile up.
	for i in _follow_ups.size():
		_strike_next(INF)
	var rules := AllyManager.rules()
	var shooter := role == "support"
	var enemy: Creature = null
	# Its own target when in reach, else one no other ally is after.
	var reach: float = shoot_range() if shooter else radius + rules["melee_reach"]
	var near := SpatialGrid.in_radius(position, reach) if shooter else SpatialGrid.overlap_circle(position, reach)
	# One the shots already flying at it will fell is left to them (allies.overkill).
	# A ray looks for the best line every time, another beam only until it has
	# shot at its target once, so it finishes what it began.
	var keeps := target in near and not _manager.doomed(target)
	if keeps and AllyTargeting.aims_beam(self):
		keeps = target.serial == _shot_serial and not AllyTargeting.aims_line(self)
	enemy = target if keeps else AllyTargeting.pick(self, near, position, reach, true)
	if enemy == null:
		return
	# The one a shooter shoots at is its target, so the others see it taken.
	if shooter:
		target = enemy
		_shot_serial = enemy.serial
	var interval := attack_interval()
	_next_attack = GameClock.now() + interval
	_attack(enemy, true)
	# Good morale: a second strike at the same enemy right after (HoMM3's extra
	# turn, which can't win another), or at another in reach when the first fell
	# to the first strike. From +4 some wins count double or
	# triple: two or three strikes more (MoraleLuck.wins). Bad morale: the next strike is lost.
	var extra := MoraleLuck.morale_roll(morale(), _chance("morale"))
	match extra:
		1, 2, 3:
			var extra_gap := float(MoraleLuck.rules()["extra_strike_gap"])
			for strike in extra:
				_follow_ups.append({"at": GameClock.now() + extra_gap * (strike + 1), "enemy": enemy,
						"serial": enemy.serial, "double": true, "gap": extra_gap, "or_another": true})
			_manager.show_effect("good_morale", self, extra)
		-1:
			_next_attack += interval
			_manager.show_effect("bad_morale", self)


## Seconds from one attack to the next: a shooter's own (allies.shoot_intervals)
## or every shooter's, a melee stack's, less with a spell that speeds it up.
func attack_interval() -> float:
	var rules := AllyManager.rules()
	var seconds := float(rules["attack_interval"])
	if role == "support":
		seconds = float((rules["shoot_intervals"] as Dictionary).get(creature_id, rules["shoot_interval"]))
	return seconds / attack_pace()


# One strike or shot at an enemy, with its own damage and luck rolls. double:
# a Marksman's shot or a Crusader's blow is followed by a second at the same
# enemy.
func _attack(enemy: Creature, double: bool) -> void:
	var shooter := role == "support"
	var rolled := _roll()
	var hexes := 0.0 if shooter else AllyAbilities.jousting_hexes(movement.travelled, float(raw["speed"]))
	if not shooter:
		movement.travelled = 0.0
	var luck_roll := _chance("luck")
	var luck_now := luck_against(enemy)
	var lucky := MoraleLuck.luck_mult(luck_now, luck_roll)
	var damage := _strike_damage(enemy, rolled, hexes, lucky)
	if lucky > 1.0:
		_manager.show_effect("good_luck", self, MoraleLuck.wins("good_luck", luck_now, luck_roll))
	sprite.face(enemy.position.x - position.x, true)
	if shooter:
		# A shot still waiting on the last animation goes now, as that is cut short.
		_release_shots()
		sprite.shoot_at(enemy.position - position, attack_interval(), attack_pace())
		_pending_shots.append({"enemy": enemy, "serial": enemy.serial, "aim": enemy.position, "damage": damage,
				"roll": rolled, "splash": buff("luck_splash") if lucky > 1.0 else 0.0})
		_add_arrows(enemy)
	else:
		# So does a blow still waiting.
		_land_blow()
		# An attack longer than the time between blows plays faster, to be seen whole.
		sprite.attack_at(enemy.position - position, attack_interval(), attack_pace())
		_pending_blow = {"enemy": enemy, "serial": enemy.serial, "damage": damage, "roll": rolled, "hexes": hexes,
				"lucky": lucky, "lightning": AllyAbilities.calls_lightning(creature_id, _chance)}
	AudioDB.play_sfx("sfx/creature/%s/%s" % [creature_id, "shoot" if shooter else "attack"])
	if sprite.climax_reached():
		_release_shots()
		_land_blow()
	var gap := AllyAbilities.second_attack_gap(creature_id)
	if double and gap >= 0.0:
		_follow_ups.append({"at": GameClock.now() + gap, "enemy": enemy, "serial": enemy.serial, "double": false,
				"gap": gap})


# What one strike or shot does to enemy. hexes: the way walked since the last
# blow, for jousting. lucky: the luck roll's multiplier.
func _strike_damage(enemy: Creature, rolled: float, hexes: float, lucky: float) -> float:
	var stare := AllyAbilities.death_stare_damage(creature_id, enemy, count(), _chance("death_stare"))
	if stare > 0.0 and _hero != null and _hero.spellbook != null and _hero.spellbook.is_inside_tree():
		_hero.spellbook.impact(DEATH_STARE_ART, enemy.position, enemy)
	return damage_against(enemy.defense_now() * AllyAbilities.defense_left(creature_id), rolled, enemy) \
			* AllyAbilities.damage_mult(creature_id, _chance, enemy.creature_id, hexes) * lucky + stare


# Forgets the blow and shots begun and those to follow: they would land long
# after, wherever their enemy has got to.
func _drop_begun() -> void:
	_pending_blow = {}
	_pending_shots.clear()
	_follow_ups.clear()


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
	var enemy: Creature = blow["enemy"] if AllyTargeting.same(blow["enemy"], blow["serial"]) else null
	var damage: float = blow["damage"]
	if enemy == null:
		enemy = _in_reach()
		if enemy == null:
			return
		damage = _strike_damage(enemy, blow["roll"], blow["hexes"], blow["lucky"])
		blow["lightning"] = AllyAbilities.calls_lightning(creature_id, _chance)
	# Breath and blows all around land first, while the creature struck is
	# still there to aim past.
	var defense_left := AllyAbilities.defense_left(creature_id)
	for other in AllyAbilities.also_struck(creature_id, position, enemy):
		var hurt := damage_against(other.defense_now() * defense_left, blow["roll"], other) * float(blow["lucky"])
		DamageTally.add("creature/" + creature_id, other, hurt)
		other.take_damage(hurt)
		if not other.is_alive():
			_manager.felled.emit(self, other)
	var bolt := 0.0
	if blow.get("lightning", false):
		bolt = _call_lightning(enemy, blow["roll"], float(blow["lucky"]))
	_show_ring()
	if float(blow["lucky"]) > 1.0:
		splash(enemy, damage, buff("luck_splash"))
	damage += bolt
	strike(enemy, damage)
	_start_ram(enemy, blow)


# Lightning from the sky on those near the enemy struck, each for the ability's
# share of a blow at them. With nobody near it falls on that enemy, as HoMM3's
# does: then this gives what it adds to the blow, otherwise 0.
func _call_lightning(enemy: Creature, roll: int, lucky: float) -> float:
	var share := float(AllyAbilities.entry("lightning")["share"])
	var others := AllyAbilities.lightning_strikes(enemy)
	if others.is_empty():
		_manager.show_lightning(enemy)
		return damage_against(enemy.defense_now(), roll, enemy) * share * lucky
	for other in others:
		_manager.show_lightning(other)
		var hurt := damage_against(other.defense_now(), roll, other) * share * lucky
		DamageTally.add("creature/" + creature_id, other, hurt)
		other.take_damage(hurt)
		if not other.is_alive():
			_manager.felled.emit(self, other)
	return 0.0


# Jousting: a charge long enough carries on past the enemy struck
# (AllyAbilities.ram), unless that one's pikes stop it.
func _start_ram(enemy: Creature, blow: Dictionary) -> void:
	var ram := AllyAbilities.ram(creature_id)
	if ram.is_empty() or float(blow["hexes"]) < float(ram["min_hexes"]) or AllyAbilities.stops_ram(enemy.creature_id):
		return
	var way := position.direction_to(enemy.position)
	if way == Vector2.ZERO:
		way = movement.last_motion.normalized()
	_ram = {"way": way, "left": float(blow["hexes"]) * float(ram["pixels_per_hex"]), "roll": blow["roll"],
			"hexes": blow["hexes"], "lucky": blow["lucky"], "struck": [enemy]}


# The ram under way: straight on at its speed, striking each enemy its body
# meets once, for the ram's share of the blow with the charge's bonus. It ends
# when its way is ridden, at a Pikeman or Halberdier, at a castle wall, or at
# the end of its leash.
func _ride_through(delta: float) -> void:
	var ram := AllyAbilities.ram(creature_id)
	var way: Vector2 = _ram["way"]
	var pace := float(ram["speed"])
	var step := minf(pace * delta, float(_ram["left"]))
	var next := position + way * step
	var ground := _hero.map.siege_ground if _hero.map != null else null
	if ground != null:
		next = ground.slide(position, next)
	var done := position.distance_to(next) < step * 0.5
	if next.distance_to(_hero.position) > float(AllyManager.rules()["leash"]) * movement.roam():
		done = true
	position = next
	_ram["left"] = float(_ram["left"]) - step
	movement.moved_at = GameClock.now()
	movement.last_motion = way * pace
	sprite.update_motion(movement.last_motion)
	var struck: Array = _ram["struck"]
	for enemy in SpatialGrid.overlap_circle(position, radius + float(ram["width"])):
		if not enemy.is_alive() or enemy in struck:
			continue
		struck.append(enemy)
		strike(enemy, _strike_damage(enemy, _ram["roll"], _ram["hexes"], _ram["lucky"]) * float(ram["share"]))
		if AllyAbilities.stops_ram(enemy.creature_id):
			done = true
			break
	if done or float(_ram["left"]) <= 0.0:
		_ram = {}
		movement.travelled = 0.0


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
		var lucky := MoraleLuck.luck_mult(luck_against(enemy), _chance("luck"))
		var damage := damage_against(enemy.defense_now() * AllyAbilities.defense_left(creature_id), rolled, enemy) \
				* AllyAbilities.damage_mult(creature_id, _chance, enemy.creature_id, 0.0) * lucky
		_pending_shots.append({"enemy": enemy, "serial": enemy.serial, "aim": enemy.position, "damage": damage,
				"roll": rolled, "beside": i + 1, "splash": buff("luck_splash") if lucky > 1.0 else 0.0})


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
		if AllyTargeting.same(enemy, shot["serial"]):
			_manager.shoot(launch["from"], enemy, shot["damage"], self, shot["roll"], launch["lift"])
			if float(shot.get("splash", 0.0)) > 0.0:
				_manager.tag_last_shot("splash", shot["splash"])
		elif is_instance_valid(enemy):
			_manager.shoot(launch["from"], enemy, shot["damage"], self, shot["roll"], launch["lift"], aim)
	if not _pending_shots.is_empty():
		# What follows comes its gap after the shot leaves, not cutting the shooting short.
		var now := GameClock.now()
		for entry in _follow_ups:
			entry["at"] = maxf(entry["at"], now + float(entry["gap"]))
	_pending_shots.clear()


## Whether a shot is begun or still to follow (a Marksman's second, morale's
## extra one): a shooter stands still until they have left.
func holds_for_shots() -> bool:
	return not _pending_shots.is_empty() or not _follow_ups.is_empty()


## Shots begun and not yet let go (a Grand Elf's two arrows).
func shots_waiting() -> int:
	return _pending_shots.size()


# The earliest strike due now; any others due wait their gap after it, so each
# is seen.
func _strike_follow_ups() -> void:
	if _pending_shots.is_empty() and _pending_blow.is_empty():
		_strike_next(GameClock.now())


# The earliest strike to come that is due by then, at its enemy while it lives.
# Morale's extra ones go to the best other enemy in reach once theirs has fallen,
# or will to the shots already flying at it, or is out of a melee stack's reach
# (its charge went on past it); the strikes after that stay on the new one.
func _strike_next(by: float) -> void:
	var due := -1
	for i in _follow_ups.size():
		if by >= _follow_ups[i]["at"] and (due < 0 or _follow_ups[i]["at"] < _follow_ups[due]["at"]):
			due = i
	if due < 0:
		return
	var entry: Dictionary = _follow_ups.pop_at(due)
	var enemy: Variant = entry["enemy"]
	var standing := AllyTargeting.same(enemy, entry["serial"])
	if standing and entry.get("or_another", false) and role != "support" \
			and AllyTargeting.gap(self, enemy) > float(AllyManager.rules()["melee_reach"]):
		standing = false
	if entry.get("or_another", false) and (not standing or _manager.doomed(enemy)):
		var other := _in_reach()
		if other != null:
			for later in _follow_ups:
				if later.get("or_another", false) and later["enemy"] == enemy:
					later["enemy"] = other
					later["serial"] = other.serial
			enemy = other
			standing = true
			if role == "support":
				target = other
	if standing:
		_attack(enemy, entry["double"])


# The enemy it would strike now from where it stands: its target when in reach,
# else the one in reach it would choose next. Null with none.
func _in_reach() -> Creature:
	var shooter := role == "support"
	var reach: float = shoot_range() if shooter else radius + AllyManager.rules()["melee_reach"]
	var near := SpatialGrid.in_radius(position, reach) if shooter else SpatialGrid.overlap_circle(position, reach)
	near = near.filter(func(creature: Creature) -> bool: return creature.is_alive())
	return target if target in near and not _manager.doomed(target) else AllyTargeting.pick(self, near, position, reach)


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


## Its luck for a blow or shot at this enemy: its own, with what Ultimate
## Misfortune on the enemy adds, within the same limits.
func luck_against(enemy: Creature) -> int:
	var more := enemy.luck_against() if enemy != null else 0
	return luck() if more == 0 else clampi(luck() + more, -MoraleLuck.LIMIT, MoraleLuck.most(_hero.stats, "luck"))


## Ultimate Fortune: a lucky blow's or shot's damage also lands on the enemies
## within reach pixels of its target's edge. Nothing with reach 0.
func splash(enemy: Creature, damage: float, reach: float) -> void:
	if reach <= 0.0:
		return
	for other in SpatialGrid.overlap_circle(enemy.position, enemy.radius + reach):
		if other != enemy and other.is_alive():
			DamageTally.add("spell/fortune", other, damage)
			other.take_damage(damage)
			if not other.is_alive():
				_manager.felled.emit(self, other)


## The stack's luck, -3 to +3: the Hero's with Fortune on top.
func luck() -> int:
	var own := AllyAbilities.least_luck(creature_id, MoraleLuck.luck_of(_hero.stats) + roundi(buff("luck")))
	return clampi(own, -MoraleLuck.LIMIT, MoraleLuck.most(_hero.stats, "luck"))


## One blow landing, with whatever the creature's abilities add to it.
func strike(enemy: Creature, damage: float) -> void:
	AllyAbilities.on_hit(creature_id, enemy, damage, _hero, _chance)
	DamageTally.add("creature/" + creature_id, enemy, damage)
	enemy.take_damage(damage)
	AllyAbilities.after_hit(creature_id, enemy, _chance)
	if not enemy.is_alive():
		AllyAbilities.on_kill(self, enemy, _manager)
		_manager.felled.emit(self, enemy)
	var back := AllyAbilities.return_seconds(creature_id)
	if back > 0.0 and role == "attacker":
		movement.return_until = GameClock.now() + back


## How far it shoots: farther for higher levels, and with the Golden Bow.
func shoot_range() -> float:
	return AllyManager.by_level("shoot_range", int(raw["level"])) * _hero.stats.get_stat("ally_range_mult")


# The Vial of Dragon Blood's Attack and Defense, for Dragons only (a Dragon Fly
# is none).
func _dragon_bonus() -> float:
	return _hero.stats.get_stat("dragon_bonus") if creature_id.ends_with("_dragon") else 0.0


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
	# Cursed by an enemy (a Black Knight), the Hero or this stack: always the
	# bottom of the range. The Hero's doesn't work on a stack immune to it.
	if _hero.effects.has("curse") and not AllyAbilities.is_immune(self, "curse") or buff("min_damage") > 0.0:
		return low
	return low + posmod(hash([Rng.current_seed, creature_id, _attacks]), int(raw["dmg_max"]) - low + 1)


## What one strike of the whole stack at an enemy comes to on a middling roll.
func expected_blow(enemy: Creature) -> float:
	return damage_against(enemy.defense_now(), (int(raw["dmg_min"]) + int(raw["dmg_max"])) / 2, enemy)
