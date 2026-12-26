class_name EnemyAbilities
extends RefCounted
## HoMM3's creature abilities, as enemy creatures use them. abilities.json says
## which creature has which (enemy_creatures) and what each does
## (enemy_abilities). An enemy has one target, the Hero, so what an ability does
## to the creature struck in HoMM3 lands on the Hero (HeroEffects), on the
## Hero's creatures near the blow (Ally.afflict), or on both: each ability's
## "lands_on" says which. An attack that takes in an area (breath, a Fireball)
## strikes the Hero's creatures in it too.
##
## Every ability can be switched off ("off" in its entry) and any of its
## numbers changed for a session (override). What each did in a run is counted
## in `tally`, for the run log.
##
## A chance is rolled once a blow, as a HoMM3 stack attacks once. The rolls come
## from the run's seed and the creature's serial, not from Rng, whose sequence
## would otherwise depend on when enemies happen to strike.

const PATH := "res://data/abilities.json"
## The families an ability's entry may put it in ("kind"): an affliction's
## effect may be left by a blow that lands; a hold is an affliction that slows
## the Hero and stops a stack; a caster casts at a friend or at the Hero every
## few rounds; a resistance may turn a spell away.
const AFFLICTION := "affliction"
const HOLD := "hold"
const CASTER := "caster"
const RESISTANCE := "resistance"
## Holds share one place on the Hero, so two never add up to a standstill.
const HOLD_EFFECT := "hold"
## Those that raise the dead, in the order they are tried.
const RAISERS: Array[String] = ["resurrection", "summon_demons"]

## Puts a creature on the field: (stats, at) -> Creature. Run sets it, for
## those that raise the dead.
static var spawn := Callable()
## Creature id -> {blows, damage, mult}: blows that hatred made harder and what
## it added, for the run log (watch this number).
static var hatred: Dictionary = {}
## Effect id -> how often it landed on the Hero, for the run log.
static var landed: Dictionary = {}
## Effect id -> how often it landed on one of the Hero's creatures.
static var landed_creatures: Dictionary = {}
## Ability -> {creatures, times, amount}: how many with it took the field, how
## often it did something, and how much. What the amount is depends on the
## ability: Hit Points it added to blows, healed, took or kept off, mana
## drained, spells ended, the Hero's creatures struck. For the run log.
static var tally: Dictionary = {}

## Ability -> how many living enemies have it.
static var _living: Dictionary = {}
## When a Wraith may next drain mana, on GameClock: once a round for them all.
static var _next_drain := 0.0
## Creature id -> its entry in creatures_h3.json.
static var _raw: Dictionary = {}
## Ability -> {key: value}: numbers changed for this session, over the data's
## (the debug console, the bot's --abilities-off). "off": true switches it off.
static var _overrides: Dictionary = {}
static var _all_off := false
## Ability -> its entry with the overrides in.
static var _entries: Dictionary = {}


## Forgets the last run. Run calls it as a run starts.
static func reset() -> void:
	_living.clear()
	hatred.clear()
	landed.clear()
	landed_creatures.clear()
	tally.clear()
	_next_drain = 0.0
	_raw.clear()
	_entries.clear()


## The ability ids an enemy creature has.
static func of(creature_id: String) -> Array:
	if _all_off:
		return []
	var creatures: Variant = JsonFile.cached_field(PATH, "enemy_creatures")
	var ids: Array = creatures.get(creature_id, []) if creatures is Dictionary else []
	return ids.filter(func(id: String) -> bool: return is_on(id))


## An ability's entry, or {} after an error.
static func entry(ability: String) -> Dictionary:
	if _entries.has(ability):
		return _entries[ability]
	var abilities: Variant = JsonFile.cached_field(PATH, "enemy_abilities")
	var data: Dictionary = abilities.get(ability, {}) if abilities is Dictionary else {}
	if _overrides.has(ability) and not data.is_empty():
		data = data.merged(_overrides[ability], true)
	_entries[ability] = data
	return data


## The family an ability's entry puts it in (AFFLICTION, HOLD, CASTER or
## RESISTANCE), or "" for one with rules of its own.
static func kind(ability: String) -> String:
	return entry(ability).get("kind", "")


## Whether an ability's effect holds whom it lands on (HOLD).
static func holds(ability: String) -> bool:
	return kind(ability) == HOLD


## False for an ability switched off, in the data ("off") or for this session.
static func is_on(ability: String) -> bool:
	return not _all_off and not bool(entry(ability).get("off", false))


## Changes one number of an ability for this session, over the data's; "off"
## with true or false switches it. Creatures on the field keep the abilities
## they came with. A new run keeps the changes; clear_overrides() ends them.
static func override(ability: String, key: String, value: Variant) -> void:
	if not _overrides.has(ability):
		_overrides[ability] = {}
	_overrides[ability][key] = value
	_entries.erase(ability)


## Switches every ability off, or on again, for this session.
static func switch_all(on: bool) -> void:
	_all_off = not on


## What override() has changed, as ability -> {key: value}.
static func overrides() -> Dictionary:
	return _overrides.duplicate(true)


## Puts every ability back as the data has it: ends override() and switch_all().
static func clear_overrides() -> void:
	_overrides.clear()
	_entries.clear()
	_all_off = false


## What every ability shares (abilities.json enemy_rules): how near the Hero
## their creatures are struck with them, and how many.
static func rules() -> Dictionary:
	var found: Variant = JsonFile.cached_field(PATH, "enemy_rules")
	return found if found is Dictionary else {}


## Notes that an ability did something, and how much, for the run log.
static func count(ability: String, amount := 0.0) -> void:
	var row: Dictionary = tally.get_or_add(ability, {"creatures": 0, "times": 0, "amount": 0.0})
	row["times"] += 1
	row["amount"] += amount


static func names(creature_id: String) -> Array:
	return of(creature_id).map(func(id: String) -> String: return entry(id).get("name", id))


## What an ability does, in words (its "text" with its numbers in), "" with none.
static func text(ability: String) -> String:
	return AbilityText.fill(String(entry(ability).get("text", "")), entry(ability), round_seconds())


## A creature's abilities as [name, what it does] pairs, for its card.
static func terms(creature_id: String) -> Array:
	return of(creature_id).map(func(id: String) -> Array: return [entry(id).get("name", id), text(id)])


static func round_seconds() -> float:
	var seconds: Variant = JsonFile.cached_field(PATH, "round_seconds")
	return float(seconds) if seconds != null else 1.0


static func seconds(ability: String) -> float:
	return float(entry(ability).get("rounds", 0.0)) * round_seconds()


## A creature takes the field. Creature.launch calls it.
static func joined(creature: Creature) -> void:
	left(creature)
	creature.abilities = of(creature.creature_id)
	creature.ability_reach = 0.0
	creature.ability_burst = 0.0
	creature.ability_burst_share = 1.0
	if creature.abilities.is_empty():
		return
	for ability: String in creature.abilities:
		_living[ability] = int(_living.get(ability, 0)) + 1
		tally.get_or_add(ability, {"creatures": 0, "times": 0, "amount": 0.0})["creatures"] += 1
		var data := entry(ability)
		creature.ability_reach = maxf(creature.ability_reach, float(data.get("reach", 0.0)))
		if float(data.get("burst", 0.0)) > creature.ability_burst:
			creature.ability_burst = float(data["burst"])
			creature.ability_burst_share = float(data.get("burst_share", 1.0))
	creature.ability_counted = true
	# Each begins its rounds at its own moment, so a wave doesn't act as one.
	creature.ability_next = GameClock.now() + round_seconds() * _hashed([Rng.current_seed, creature.serial, "start"])


## A creature is gone, dead or not. Safe to call twice.
static func left(creature: Creature) -> void:
	if not creature.ability_counted:
		return
	creature.ability_counted = false
	for ability: String in creature.abilities:
		_living[ability] = maxi(int(_living.get(ability, 0)) - 1, 0)


## Living enemies with an ability.
static func living(ability: String) -> int:
	return int(_living.get(ability, 0))


## What one blow or shot of a creature's is multiplied by: Death blow,
## lightning, acid, hatred, jousting and the Hero's Defense seen through. Call
## it once for each blow, before the damage is dealt.
static func blow_mult(creature: Creature, hero: Hero, contact: bool) -> float:
	creature.ability_state.erase("blow")
	if creature.abilities.is_empty():
		return 1.0
	creature.ability_rolls += 1
	var defense_left := 1.0
	var sees_through := ""
	# Ability -> what it multiplies this blow by, kept for on_hit's tallies.
	var parts := {}
	for ability: String in creature.abilities:
		var data := entry(ability)
		if data.has("defense_left"):
			defense_left *= float(data["defense_left"])
			sees_through = ability
		if data.has("ids"):
			# Hatred counts while the Hero's army holds the hated creature.
			if _army_holds(hero, data["ids"]):
				parts[ability] = float(data["damage_mult"])
		elif data.has("damage_mult") and data.has("chance") and _roll(creature, ability) < float(data["chance"]):
			parts[ability] = float(data["damage_mult"])
		elif ability == "jousting" and contact:
			if not _army_holds(hero, data.get("immune", [])):
				var speed := float(raw_of(creature.creature_id).get("speed", 0.0))
				var charge := 1.0 + float(data["per_hex"]) * minf(floorf(creature.charged / float(data["hex_pixels"])), speed)
				if charge > 1.0:
					parts[ability] = charge
	if contact:
		creature.charged = 0.0
	if defense_left < 1.0:
		var through := through_defense(hero, creature.attack, defense_left)
		if through > 1.0:
			parts[sees_through] = through
	var mult := 1.0
	for part: float in parts.values():
		mult *= part
	if not parts.is_empty():
		creature.ability_state["blow"] = parts
	return mult


## What a blow of a creature with this attack is multiplied by when only
## defense_left of the Hero's Defense counts (Behemoths), beside the Defense rule
## the Hero applies in full. What else lowers the damage is left as it is.
static func through_defense(hero: Hero, attack: float, defense_left: float) -> float:
	return hero.defense_mult(attack, defense_left) / maxf(hero.defense_mult(attack), 0.001)


## What a blow or shot that took `taken` Hit Points from the Hero does besides.
static func on_hit(creature: Creature, hero: Hero, taken: float, contact: bool, at := Vector2.INF) -> void:
	if taken <= 0.0 or creature.abilities.is_empty():
		return
	var parts: Dictionary = creature.ability_state.get("blow", {})
	for ability: String in parts:
		var mult := float(parts[ability])
		var added := taken * (1.0 - 1.0 / mult)
		count(ability, added)
		if entry(ability).has("ids"):
			var hated: Dictionary = hatred.get_or_add(creature.creature_id, {"blows": 0, "damage": 0.0, "mult": mult})
			hated["blows"] += 1
			hated["damage"] += added
	# An attack that takes in an area strikes the Hero's creatures in it too.
	var struck: Array[Ally] = []
	var area := _area(creature, contact)
	if not area.is_empty():
		var middle := hero.position if at == Vector2.INF else at
		struck = creatures_near(hero, middle, float(area["radius"]), -1)
		count(area["ability"], struck.size())
		if area["ability"] == "attack_all_around":
			creature.struck_around.emit(creature, middle, float(area["radius"]))
		var stagger := float(rules().get("stagger_seconds", 0.0))
		if stagger > 0.0:
			for ally in struck:
				ally.stagger(stagger)
	for ability: String in creature.abilities:
		var data := entry(ability)
		if data.get("contact_only", false) and not contact:
			continue
		match ability:
			"life_drain":
				var before := creature.hp
				creature.heal(taken * float(data["fraction"]))
				count(ability, creature.hp - before)
			"death_stare":
				# Every creature of a stack has its own chance, as in HoMM3.
				var chance := 1.0 - pow(1.0 - float(data["chance"]), creature.stack_count())
				if hero.is_alive() and _roll(creature, ability) < chance:
					var lost := hero.hp * float(data["fraction"])
					hero.lose(lost, "ability/death_stare", creature)
					_show_art(hero, Ally.DEATH_STARE_ART, hero)
					count(ability, lost)
					_note(hero, ability, data)
			"acid_breath":
				_show_art(hero, AllyAbilities.ACID_ART, hero)
				_land(hero, ability, data, struck)
			"dispel":
				var ended := hero.spellbook.dispel()
				if ended > 0:
					count(ability, ended)
					_note(hero, ability, data)
			_:
				if data.get("kind", "") in [AFFLICTION, HOLD] and (not data.has("chance") or _roll(creature, ability) < float(data["chance"])):
					_land(hero, ability, data, struck)


# Leaves an ability's effect where its entry says (lands_on): on the Hero, on
# their creatures near them, or on both. struck: the Hero's creatures an area
# attack took in, which get it whatever the entry says. With no creature to
# land on, an effect meant for them lands on the Hero.
static func _land(hero: Hero, ability: String, data: Dictionary, struck: Array[Ally]) -> void:
	var where: String = data.get("lands_on", "hero")
	if where == "hero" and not struck.is_empty():
		where = "both"
	var reached := 0
	if where != "hero":
		for ally in (struck if not struck.is_empty() else creatures_near(hero, hero.position)):
			if afflict_creature(ally, ability):
				reached += 1
	if where != "creatures" or reached == 0:
		afflict(hero, ability)


## The Hero's creatures within radius of a spot, nearest first, and no more
## than `most` of them. Left out, radius and most are the rules' creature_radius
## and creatures_most; most below 0 is all of them.
static func creatures_near(hero: Hero, at: Vector2, radius := -1.0, most := 0) -> Array[Ally]:
	var found: Array[Ally] = []
	if hero == null or hero.spellbook == null or hero.spellbook.allies == null:
		return found
	if radius < 0.0:
		radius = float(rules().get("creature_radius", 0.0))
	if most == 0:
		most = int(rules().get("creatures_most", 1))
	for ally in hero.spellbook.allies.fighters():
		if is_instance_valid(ally) and ally.position.distance_to(at) <= radius + ally.radius:
			found.append(ally)
	found.sort_custom(func(a: Ally, b: Ally) -> bool:
		return a.position.distance_squared_to(at) < b.position.distance_squared_to(at))
	if most > 0 and found.size() > most:
		found.resize(most)
	return found


## What an ability's effect is on one of the Hero's creatures, as values for
## Ally.afflict; {} for one that means nothing there (Aging, Poison: they have
## no Hit Points to lose).
static func creature_values(ability: String) -> Dictionary:
	var data := entry(ability)
	if data.is_empty():
		return {}
	match ability:
		"disease":
			return {"attack": -float(data["attack"]), "defense": -float(data["defense"])}
		"weakness":
			return {"attack": -float(data["attack"])}
		"curse":
			return {"min_damage": 1.0}
		"acid_breath":
			return {"defense": -float(data["defense"])}
	return {"held": 1.0} if holds(ability) else {}


## Leaves an ability's effect on one of the Hero's creatures, for its rounds.
## False when it means nothing there.
static func afflict_creature(ally: Ally, ability: String) -> bool:
	var values := creature_values(ability)
	if values.is_empty() or ally == null:
		return false
	# Kept off by the stack's own immunity or magic resistance: it has landed,
	# and done nothing.
	if AllyAbilities.shrugs_off(ally, ally.hero(), ability):
		ally.hero().effects.applied_to.emit(ally, UIText.t("Resisted"))
		return true
	var data := entry(ability)
	ally.afflict(HOLD_EFFECT if holds(ability) else ability, values, seconds(ability),
			data.get("effect", data["name"]))
	landed_creatures[ability] = int(landed_creatures.get(ability, 0)) + 1
	return true


## Whether anything of the abilities' is on the Hero or their creatures now.
static func afflicted(hero: Hero) -> bool:
	if hero.effects.any():
		return true
	if hero.spellbook != null and hero.spellbook.allies != null:
		for ally in hero.spellbook.allies.fighters():
			if is_instance_valid(ally) and ally.is_afflicted():
				return true
	return false


## Takes everything of the abilities' off the Hero and their creatures (Cure).
static func cure(hero: Hero) -> void:
	hero.effects.clear()
	if hero.spellbook != null and hero.spellbook.allies != null:
		for ally in hero.spellbook.allies.fighters():
			if is_instance_valid(ally):
				ally.cure()


# The area a creature's blow (contact) or shot takes in, as {radius, ability};
# {} for an attack on the Hero alone. A shot's area is that of its burst.
static func _area(creature: Creature, contact: bool) -> Dictionary:
	var best := {}
	for ability: String in creature.abilities:
		var data := entry(ability)
		if data.has("area") and data.has("burst") != contact \
				and float(data["area"]) > float(best.get("radius", 0.0)):
			best = {"radius": float(data["area"]), "ability": ability}
	return best


## Leaves an ability's effect on the Hero (HeroEffects), for its rounds.
static func afflict(hero: Hero, ability: String) -> void:
	var data := entry(ability)
	if data.is_empty() or not hero.is_alive():
		return
	# Fear is the army's, not the Hero's own: Ultimate Resistance lets it by.
	if ability != "fear" and hero.resists_effects():
		return
	var changes: Array = []
	var most := 1
	var id := HOLD_EFFECT if holds(ability) else ability
	match ability:
		"disease":
			changes = HeroEffects.primary_loss("attack", data["attack"]) + HeroEffects.primary_loss("defense", data["defense"])
		"weakness":
			changes = HeroEffects.primary_loss("attack", data["attack"])
		"aging":
			changes = [["max_hp", "percent", float(data["hit_points_mult"]) - 1.0]]
		"poison":
			changes = [["max_hp", "percent", -float(data["fraction"])]]
			most = int(data["most"])
		"acid_breath":
			changes = HeroEffects.primary_loss("defense", data["defense"])
			most = int(data["most"])
		"group_spells":
			id = "slow"
			changes = [["move_speed", "percent", -float(data["slow"])]]
		_:
			if holds(ability):
				changes = [["move_speed", "percent", -float(data["slow"])]]
	hero.effects.apply(id, data.get("effect", data["name"]), seconds(ability), changes, most)
	landed[ability] = int(landed.get(ability, 0)) + 1


## What a creature does by itself each round: regenerating, draining mana,
## frightening, casting. Creature calls it every frame while it has abilities.
static func update(creature: Creature) -> void:
	var now := GameClock.now()
	if now < creature.ability_next or creature.target == null:
		return
	creature.ability_next = now + round_seconds()
	creature.ability_round += 1
	var hero := creature.target
	for ability: String in creature.abilities:
		match ability:
			"regeneration":
				var before := creature.hp
				creature.heal_top()
				if creature.hp > before:
					count(ability, creature.hp - before)
			"mana_drain":
				if now >= _next_drain:
					_next_drain = now + round_seconds()
					hero.spellbook.drain_mana(float(entry(ability)["mana"]))
					count(ability, float(entry(ability)["mana"]))
			"fear":
				if _roll(creature, ability) < float(entry(ability)["chance"]):
					afflict(hero, ability)
			_:
				if kind(ability) == CASTER:
					_cast(creature, ability, hero)


## Whether a rebirth brings a creature that just fell back (a Phoenix, once):
## its Hit Points are set again. Of a stack, a share rises.
static func reborn(creature: Creature) -> bool:
	if not "rebirth" in creature.abilities or creature.ability_state.get("reborn", false):
		return false
	creature.ability_state["reborn"] = true
	var stack := maxi(creature.stack_size, 1)
	var risen := floori(stack * float(entry("rebirth")["fraction"]) + _roll(creature, "rebirth"))
	if risen <= 0:
		return false
	creature.hp = creature.max_hp * mini(risen, stack) / stack
	count("rebirth", mini(risen, stack))
	return true


## A creature died: an Archangel near it may raise it, or a Pit Lord a Demon
## from it, once each. What rises gives no Experience and is not raised again;
## from a wave's creature it hits as the waves do, and from a castle's defender
## it falls with the castle.
static func on_died(dead: Creature) -> void:
	if dead.ability_state.get("raised", false) or dead.is_boss or dead.stack_size > 0 or not spawn.is_valid():
		return
	for ability: String in RAISERS:
		if living(ability) <= 0:
			continue
		var data := entry(ability)
		var raw := raw_of(dead.creature_id if ability == "resurrection" else String(data["creature"]))
		if raw.is_empty() or (ability == "resurrection" and float(raw["hp"]) > float(data["hit_points"])):
			continue
		for other in SpatialGrid.in_radius(dead.position, float(data["radius"])):
			if other == dead or not other.is_alive() or not ability in other.abilities \
					or int(other.ability_state.get(ability, data["casts"])) <= 0:
				continue
			other.ability_state[ability] = int(other.ability_state.get(ability, data["casts"])) - 1
			other.sprite.play("attack")
			count(ability)
			var stats := EnemyFactory.create(raw)
			stats["xp"] = 0
			if dead.crowd:
				EnemyFactory.join_crowd(stats)
			# Deferred: this arrives while the dead creature is still being dealt with.
			var garrison := (dead.behavior as GarrisonBehavior).garrison if dead.behavior is GarrisonBehavior else null
			_raise.call_deferred(stats, dead.position, garrison)
			return


# Brings what was raised onto the field, marked so that it is not raised again.
static func _raise(stats: Dictionary, at: Vector2, garrison: SiegeGarrison = null) -> void:
	if stats.is_empty() or not spawn.is_valid():
		return
	var risen: Variant = spawn.call(stats, at)
	if risen is Creature:
		(risen as Creature).ability_state["raised"] = true
		if is_instance_valid(garrison):
			garrison.add_raised(risen)


## True for a spell (its entry in spells.json) that passes a creature by: a
## mind spell on the mindless, fire on a creature of fire and so on.
static func immune(creature: Creature, spell: Dictionary) -> bool:
	var id: String = spell["id"]
	var mind := entry("mind_immunity")
	if id in mind.get("spells", []) and is_on("mind_immunity") and ("mind_immunity" in creature.abilities
			or mind.get("flags", []).any(func(flag: String) -> bool: return flag in creature.flags)):
		_count_once(creature, "immune/" + id, "mind_immunity")
		return true
	for ability: String in creature.abilities:
		var data := entry(ability)
		if id in data.get("immune_spells", []) or spell.get("school", "") in data.get("immune_schools", []):
			_count_once(creature, "immune/" + id, ability)
			return true
	return false


## Whether a creature's magic resistance (a Dwarf's own, or a Unicorn's aura
## near it) turns a spell away now. It holds for a round at a time, so a spell
## that asks again within the round gets the same answer.
static func resists(creature: Creature, spell_id: String) -> bool:
	var chance := 0.0
	var by := ""
	for ability: String in creature.abilities:
		if kind(ability) == RESISTANCE and float(entry(ability)["chance"]) > chance:
			chance = float(entry(ability)["chance"])
			by = ability
	if living("resistance_aura") > 0:
		var aura := entry("resistance_aura")
		if chance < float(aura["chance"]):
			for other in SpatialGrid.in_radius(creature.position, float(aura["radius"])):
				if other.is_alive() and "resistance_aura" in other.abilities:
					chance = float(aura["chance"])
					by = "resistance_aura"
					break
	if chance <= 0.0:
		return false
	var round_now := floori(GameClock.now() / round_seconds())
	if _hashed([Rng.current_seed, creature.serial, spell_id, round_now]) >= chance:
		return false
	# Counted once for a spell and a round, however often the spell asks.
	var key := "%s/%d" % [spell_id, round_now]
	if creature.ability_state.get("resisted", "") != key:
		creature.ability_state["resisted"] = key
		count(by)
	return true


## What a spell's damage on a creature is multiplied by: a Golem's share, twice
## for what it is vulnerable to, and a Protection spell cast on it.
static func spell_damage_mult(creature: Creature, spell: Dictionary) -> float:
	var mult := creature.spell_guard(String(spell.get("school", "")))
	for ability: String in creature.abilities:
		var data := entry(ability)
		if data.has("spell_damage_mult") and not data.has("casts"):
			mult *= float(data["spell_damage_mult"])
		if spell["id"] in data.get("vulnerable_spells", []):
			mult *= float(data["damage_mult"])
	return mult


## Notes what a creature's abilities did to a spell that would have dealt
## `damage` without them: what they kept off, or what a vulnerability added.
static func count_spell_damage(creature: Creature, spell: Dictionary, damage: float) -> void:
	for ability: String in creature.abilities:
		var data := entry(ability)
		if data.has("spell_damage_mult") and not data.has("casts"):
			count(ability, damage * (1.0 - float(data["spell_damage_mult"])))
		if spell["id"] in data.get("vulnerable_spells", []):
			count(ability, damage * (float(data["damage_mult"]) - 1.0))


## Morale an enemy has before spells change it: +1 while an Angel lives.
static func morale(_creature: Creature) -> int:
	return int(entry("morale").get("morale", 0)) if living("morale") > 0 else 0


## A creature's morale after its own rule (Minotaurs: at least +1).
static func least_morale(creature: Creature, morale_now: int) -> int:
	if "least_morale" in creature.abilities:
		return maxi(morale_now, int(entry("least_morale")["morale"]))
	return morale_now


## A creature's luck after its own rule (Halflings: at least +1).
static func least_luck(creature: Creature, luck_now: int) -> int:
	if "luck" in creature.abilities:
		return maxi(luck_now, int(entry("luck")["luck"]))
	return luck_now


## What living enemies do to the Hero's army's morale, as [name, value] pairs
## (Bone and Ghost Dragons: -1, however many).
static func hero_morale_parts() -> Array:
	if living("lowers_morale") <= 0:
		return []
	return [["Enemy undead Dragons", -int(entry("lowers_morale")["morale"])]]


## What living enemies do to the Hero's luck (Devils: -1, however many).
static func hero_luck() -> int:
	return -int(entry("lowers_luck")["luck"]) if living("lowers_luck") > 0 else 0


## hero_luck() as [name, value] pairs.
static func hero_luck_parts() -> Array:
	return [["Enemy Devils", hero_luck()]] if living("lowers_luck") > 0 else []


## Mana every spell of the Hero's costs more while a Pegasus lives.
static func mana_cost_added() -> float:
	return float(entry("magic_damper")["mana"]) if living("magic_damper") > 0 else 0.0


## Seconds to the second blow or shot of a creature that attacks twice
## (ability: "double_strike" or "double_shot"); negative for one attack only.
static func second_attack_gap(creature: Creature, ability: String) -> float:
	return float(entry(ability).get("gap", 0.0)) if ability in creature.abilities else -1.0


## A creature's entry in creatures_h3.json, or {}.
static func raw_of(creature_id: String) -> Dictionary:
	if _raw.is_empty():
		for raw: Dictionary in ContentFilter.all_creatures():
			_raw[raw["id"]] = raw
	return _raw.get(creature_id, {})


# One cast of a caster's, when it is due and it has casts left.
static func _cast(creature: Creature, ability: String, hero: Hero) -> void:
	var data := entry(ability)
	var casts_left := int(creature.ability_state.get(ability, data["casts"]))
	# A Pegasus beside the Hero makes every caster wait longer.
	var every := roundi(float(data["every_rounds"])) + AllyAbilities.caster_delay(hero)
	if casts_left <= 0 or creature.ability_round % maxi(every, 1) != 0:
		return
	var duration := seconds(ability)
	var done := false
	match ability:
		"bloodlust":
			var friend := _friend(creature, float(data["radius"]),
					func(c: Creature) -> bool: return not c.is_boosted() and not "ranged" in c.flags)
			if friend != null:
				friend.boost(float(data["damage_mult"]), 0.0, duration)
				_show(hero, "bloodlust", friend)
				done = true
		"random_benefit":
			var friend := _friend(creature, float(data["radius"]), func(c: Creature) -> bool: return not c.is_boosted())
			if friend != null:
				_benefit(friend, data, floori(_roll(creature, ability) * 3.0), duration, hero)
				done = true
		"offensive_spells":
			if creature.shots != null and creature.position.distance_to(hero.position) <= float(data["range"]):
				creature.sprite.face(hero.position.x - creature.position.x)
				creature.shots.fire(creature.body_center(), hero, creature.blow() * float(data["damage_mult"]),
						creature.creature_id, creature.level, null, 0.0, 0.0, -1.0, creature, Hero.NO_ATTACK)
				done = true
		"group_spells":
			done = _group_spell(creature, data, duration, hero)
		_:
			# The Elementals' Protection spells.
			var school: String = data["school"]
			var friend := _friend(creature, float(data["radius"]),
					func(c: Creature) -> bool: return c.spell_guard(school) >= 1.0)
			if friend != null:
				friend.guard(school, float(data["spell_damage_mult"]), duration)
				_show(hero, ability, friend)
				done = true
	if done:
		count(ability)
		creature.ability_state[ability] = casts_left - 1
		creature.sprite.cast_at(hero.position - creature.position)


# Bless, Haste or Stone Skin on an enemy, as far as they mean anything for one.
static func _benefit(friend: Creature, data: Dictionary, pick: int, duration: float, hero: Hero) -> void:
	match pick:
		0:
			friend.boost(float(data["damage_mult"]), 0.0, duration)
			_show(hero, "bless", friend)
		1:
			friend.apply_speed_effect(Creature.HASTED, float(data["speed"]), duration)
			_show(hero, "haste", friend)
		_:
			friend.boost(1.0, float(data["defense"]), duration)
			_show(hero, "stone_skin", friend)


# An Enchanter's spell: one of three on every enemy near it, or Slow or
# Weakness on the Hero when they are near (the Hero may resist).
static func _group_spell(creature: Creature, data: Dictionary, duration: float, hero: Hero) -> bool:
	var pick := AllyAbilities.group_spell(data["odds"], _roll(creature, "group_spells"))
	var radius := float(data["radius"])
	if pick >= 3:
		if creature.position.distance_to(hero.position) > radius:
			return false
		if not hero.resists() and not (pick != 3 and hero.resists_effects()):
			if pick == 3:
				afflict(hero, "group_spells")
			else:
				hero.effects.apply("weakness", entry("weakness").get("effect", "Weakened"), duration,
						HeroEffects.primary_loss("attack", data["attack"]))
				landed["weakness"] = int(landed.get("weakness", 0)) + 1
		return true
	var any := false
	for friend in SpatialGrid.in_radius(creature.position, radius):
		if friend.is_alive():
			_benefit(friend, data, pick, duration, hero)
			any = true
	return any


# The nearest other living enemy within radius that suits, or the caster
# itself when none does and it suits; null otherwise.
static func _friend(creature: Creature, radius: float, suits: Callable) -> Creature:
	var best: Creature = null
	var closest := INF
	for other in SpatialGrid.in_radius(creature.position, radius):
		if other == creature or not other.is_alive() or not suits.call(other):
			continue
		var distance := creature.position.distance_squared_to(other.position)
		if distance < closest:
			closest = distance
			best = other
	if best == null and suits.call(creature):
		best = creature
	return best


# An ability's animation on a unit or the Hero, where the art has it.
static func _show_art(hero: Hero, art_id: String, on: Node2D) -> void:
	if hero != null and hero.spellbook != null and hero.spellbook.is_inside_tree():
		hero.spellbook.impact(art_id, on.position, on)


# The spell's own animation on the creature it was cast on, where the art has one.
static func _show(hero: Hero, spell_id: String, on: Creature) -> void:
	if hero != null and hero.spellbook != null and hero.spellbook.is_inside_tree():
		hero.spellbook.impact("spell/%s/effect" % spell_id, on.position, on)


# Something that is no lasting effect landed on the Hero: its word rises, and
# the run log counts it.
static func _note(hero: Hero, ability: String, data: Dictionary) -> void:
	hero.effects.applied.emit(ability, data.get("effect", data["name"]))
	landed[ability] = int(landed.get(ability, 0)) + 1


# Counts an ability once for this creature and key (a spell it is immune to
# asks about it many times).
static func _count_once(creature: Creature, key: String, ability: String) -> void:
	if not creature.ability_state.has(key):
		creature.ability_state[key] = true
		count(ability)


# Whether one of these creatures is in the Hero's army (Hatred, Jousting).
static func _army_holds(hero: Hero, ids: Array) -> bool:
	if ids.is_empty() or hero == null or hero.spellbook == null or hero.spellbook.allies == null:
		return false
	for creature: Dictionary in hero.spellbook.allies.army_creatures():
		if creature["id"] in ids:
			return true
	return false


# From 0 up to 1, for an ability on this blow or round of this creature.
static func _roll(creature: Creature, ability: String) -> float:
	return _hashed([Rng.current_seed, creature.serial, creature.ability_rolls, creature.ability_round, ability])


static func _hashed(key: Array) -> float:
	return posmod(hash(key), 1000000) / 1000000.0
