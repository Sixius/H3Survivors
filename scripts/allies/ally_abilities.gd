class_name AllyAbilities
extends RefCounted
## HoMM3's creature abilities, as the Hero's creatures use them. abilities.json
## says which creature has which, and what each does.

const PATH := "res://data/abilities.json"
## The families an ability's entry may put it in ("kind"): a caster casts
## every few rounds; a resistance may turn an enemy's ability away.
const CASTER := "caster"
const RESISTANCE := "resistance"
## What a caster's spell on a stack is kept under (Ally.add_buff).
const BLOODLUST := "ability_bloodlust"
const BENEFIT := "ability_benefit"
## What group_spells (the Enchanter) casts, on either side.
const GROUP_SPELLS: Array[String] = ["bless", "haste", "stone_skin", "slow", "weakness"]

## Ability -> the Day it last raised a creature (resurrection, summon_demons).
static var _raised_on: Dictionary = {}
## Whether a Phoenix has brought the Hero back this run.
static var _reborn := false
## Creature id -> its abilities that are on, as of() gives them.
static var _of: Dictionary = {}


## Forgets the last run. Run calls it as a run starts.
static func reset() -> void:
	_raised_on.clear()
	_reborn = false
	_of.clear()


## The ability ids a creature has, less those switched off.
static func of(creature_id: String) -> Array:
	if not _of.has(creature_id):
		var creatures: Variant = JsonFile.cached_field(PATH, "creatures")
		var ids: Array = creatures.get(creature_id, []) if creatures is Dictionary else []
		_of[creature_id] = ids.filter(is_on)
	return _of[creature_id]


## False for an ability switched off in the data ("off"): none of the Hero's
## creatures has it.
static func is_on(ability: String) -> bool:
	return not bool(entry(ability).get("off", false))


## An ability's entry, or {} after an error.
static func entry(ability: String) -> Dictionary:
	var abilities: Variant = JsonFile.cached_field(PATH, "abilities")
	return abilities.get(ability, {}) if abilities is Dictionary else {}


## The names of a creature's abilities, for its card.
static func names(creature_id: String) -> Array:
	return of(creature_id).map(func(id: String) -> String: return entry(id).get("name", id))


## What an ability does, in words (its "text" with its numbers in), "" with none.
static func text(ability: String) -> String:
	return AbilityText.fill(String(entry(ability).get("text", "")), entry(ability), round_seconds())


## A creature's abilities as [name, what it does] pairs, for its card.
static func terms(creature_id: String) -> Array:
	return of(creature_id).map(func(id: String) -> Array: return [entry(id).get("name", id), text(id)])


## How long an ability's effect lasts: its HoMM3 rounds times round_seconds.
static func seconds(ability: String) -> float:
	var round_seconds: Variant = JsonFile.cached_field(PATH, "round_seconds")
	return entry(ability).get("rounds", 0.0) * float(round_seconds if round_seconds != null else 0.0)


## What the damage of one hit is multiplied by. roll is from 0 up to 1.
## enemy_id is the creature struck; hexes how far the striker has charged
## (jousting_hexes).
static func damage_mult(creature_id: String, roll: Callable, enemy_id := "", hexes := 0.0) -> float:
	var own := of(creature_id)
	var mult := 1.0
	for ability: String in own:
		var data := entry(ability)
		if not data.has("damage_mult"):
			continue
		if data.has("ids"):
			# Hatred (Angels and Devils, Genies and Efreet, Titans and Black Dragons).
			if enemy_id in data["ids"]:
				mult *= data["damage_mult"]
		elif roll.call(ability) < data.get("chance", 1.0):
			# Death blow, the Thunderbird's lightning.
			mult *= data["damage_mult"]
	if "jousting" in own and not enemy_id in entry("jousting")["immune"]:
		mult *= 1.0 + entry("jousting")["per_hex"] * hexes
	return mult


## Whether a hit calls lightning down (the Thunderbird's). The roll is the one
## damage_mult() makes for the same hit, so both come together or not at all.
static func calls_lightning(creature_id: String, roll: Callable) -> bool:
	return "lightning" in of(creature_id) and roll.call("lightning") < float(entry("lightning")["chance"])


## The living enemies near the one struck that the lightning strikes too: the
## nearest first, no more than its most.
static func lightning_strikes(enemy: Creature) -> Array[Creature]:
	var data := entry("lightning")
	var at := enemy.position
	var near := SpatialGrid.in_radius(at, float(data["radius"])).filter(
			func(c: Creature) -> bool: return c != enemy and c.is_alive())
	near.sort_custom(func(a: Creature, b: Creature) -> bool:
			return a.position.distance_squared_to(at) < b.position.distance_squared_to(at))
	var struck: Array[Creature] = []
	struck.assign(near.slice(0, int(data["most"])))
	return struck


## Whole hexes in a charge of travelled pixels, at most the creature's Speed, as
## a HoMM3 charge can't be longer than one move.
static func jousting_hexes(travelled: float, creature_speed: float) -> float:
	var hex: float = entry("jousting").get("hex_pixels", 0.0)
	return minf(floorf(travelled / hex), creature_speed) if hex > 0.0 else 0.0


## A jousting creature's ram (jousting.ram), {} for one without: a charge of
## min_hexes or more carries on past the enemy struck, pixels_per_hex for each
## hex charged at speed, striking everyone within width of its body on the way
## for share of the blow.
static func ram(creature_id: String) -> Dictionary:
	return entry("jousting").get("ram", {}) if "jousting" in of(creature_id) else {}


## Whether a creature struck ends a ram: those jousting gains nothing against
## (Pikemen and Halberdiers, whose pikes stop a charge).
static func stops_ram(enemy_id: String) -> bool:
	return enemy_id in entry("jousting").get("immune", [])


## Seconds between the two attacks of a creature that shoots or strikes twice
## (Marksman, Crusader); negative for one attack only.
static func second_attack_gap(creature_id: String) -> float:
	for ability: String in ["double_shot", "double_strike"]:
		if ability in of(creature_id):
			return float(entry(ability).get("gap", 0.0))
	return -1.0


## Arrows a shooter lets go in one shot (the Grand Elf: 2), each at another
## enemy in range while there are enough; 1 for everyone else.
static func arrows(creature_id: String) -> int:
	return int(entry("two_arrows").get("arrows", 1)) if "two_arrows" in of(creature_id) else 1


## What creatures in the army add to its morale (Angels: +1, not more however
## many), as [name, value] pairs. creatures are entries from ContentFilter.
static func morale_parts(creatures: Array) -> Array:
	var best: Dictionary = {}
	for creature: Dictionary in creatures:
		if "morale" in of(creature["id"]) and int(entry("morale")["morale"]) > int(best.get("value", 0)):
			best = {"name": creature["name"], "value": int(entry("morale")["morale"])}
	return [] if best.is_empty() else [[UIText.t("%s in the army") % best["name"], best["value"]]]


## What a hit does besides damage. Call it before the damage is dealt.
static func on_hit(creature_id: String, enemy: Creature, _damage: float, hero: Hero, roll: Callable) -> void:
	for ability: String in of(creature_id):
		var data := entry(ability)
		if ability == "acid_breath":
			# Every blow eats at Defense, up to most of them; the chance is for
			# its harder blow (damage_mult).
			if hero != null and hero.spellbook != null and hero.spellbook.is_inside_tree():
				hero.spellbook.impact(ACID_ART, enemy.position, enemy)
			var eaten := int(enemy.ability_state.get("acid", 0))
			if eaten < int(data["most"]):
				enemy.ability_state["acid"] = eaten + 1
				enemy.disrupt(float(data["defense"]))
			continue
		if data.has("chance") and roll.call(ability) >= data["chance"]:
			continue
		match ability:
			"dispel":
				enemy.dispel()
			"disease":
				var attack: float = data["attack"]
				# Losing Attack costs what HoMM3's damage formula would take.
				enemy.sicken(1.0 / AllyManager.damage_bonus(attack), data["defense"], seconds(ability))
			"curse":
				enemy.curse(seconds(ability))
			"aging":
				if not enemy.is_boss:
					enemy.age(data["hit_points_mult"])
			"life_drain":
				# A set share of one Hit Point a hit, whatever the damage.
				if not "undead" in enemy.flags:
					hero.heal(float((data["per_hit"] as Dictionary).get(creature_id, 0.0)), "creature/" + creature_id)
			"mana_drain":
				hero.spellbook.add_mana(data["mana"])
			"binding", "stone_gaze", "paralyze":
				enemy.apply_speed_effect(ability, -1.0, seconds(ability))
			"weakness":
				enemy.weaken(1.0 - 1.0 / AllyManager.damage_bonus(data["attack"]), seconds(ability))
			"poison":
				enemy.poison(data["fraction"], data["most"])


## What a hit does once its damage is dealt (a blow would wake a creature
## blinded before it).
static func after_hit(creature_id: String, enemy: Creature, roll: Callable) -> void:
	if "blinding" in of(creature_id) and enemy.is_alive() and not enemy.is_boss \
			and roll.call("blinding") < entry("blinding")["chance"]:
		enemy.blind(seconds("blinding"))


## What Defense of the creature struck counts (Behemoths see through part).
static func defense_left(creature_id: String) -> float:
	var left := 1.0
	for ability: String in of(creature_id):
		left *= float(entry(ability).get("defense_left", 1.0))
	return left


## A creature's morale after its own rule (Minotaurs: at least +1).
static func least_morale(creature_id: String, morale: int) -> int:
	if "least_morale" in of(creature_id):
		return maxi(morale, int(entry("least_morale")["morale"]))
	return morale


## Damage that kills whole creatures of the stack struck (a Mighty Gorgon's death
## stare): each of count gorgons has chance to kill one. roll is from 0 up to 1.
## Bosses are spared.
static func death_stare_damage(creature_id: String, enemy: Creature, count: int, roll: float) -> float:
	if not "death_stare" in of(creature_id) or enemy.is_boss:
		return 0.0
	var kills := floori(count * float(entry("death_stare")["chance"]) + roll)
	return kills * enemy.max_hp / maxi(enemy.stack_size, 1)


## The other creatures a blow also hits: those behind in a line (breath), or those
## around the striker at from (Cerberus: at most 2 more; Hydras, Psychic and
## Magic Elementals: all).
static func also_struck(creature_id: String, from: Vector2, enemy: Creature) -> Array[Creature]:
	var hit: Array[Creature] = []
	for ability: String in of(creature_id):
		var data := entry(ability)
		match ability:
			"breath":
				# Everyone on the breath's way past the one struck: reach pixels on,
				# width to either side.
				var way := (enemy.position - from).normalized()
				var reach := float(data["reach"])
				var width := float(data.get("width", 0.0))
				for creature in SpatialGrid.overlap_circle(enemy.position + way * reach * 0.5, reach * 0.5 + width):
					if creature == enemy or not creature.is_alive():
						continue
					var off := creature.position - enemy.position
					var along := off.dot(way)
					if along > 0.0 and along <= reach + creature.radius and absf(off.cross(way)) <= width + creature.radius:
						hit.append(creature)
			"three_headed", "attack_all_around":
				var around := SpatialGrid.overlap_circle(from, data["reach"]).filter(
						func(c: Creature) -> bool: return c != enemy and c.is_alive())
				around.sort_custom(func(a: Creature, b: Creature) -> bool:
						return a.position.distance_to(from) < b.position.distance_to(from))
				var most := int(data.get("most", around.size()))
				for creature: Creature in around.slice(0, most):
					hit.append(creature)
	return hit


## The Hero's fighters (the army and every guest) that have an ability.
static func holders(hero: Hero, ability: String) -> Array[Ally]:
	var found: Array[Ally] = []
	if hero == null or hero.spellbook == null or hero.spellbook.allies == null:
		return found
	for ally in hero.spellbook.allies.fighters():
		if is_instance_valid(ally) and ability in of(ally.creature_id):
			found.append(ally)
	return found


## Whether a creature with the ability fights beside the Hero now.
static func army_has(hero: Hero, ability: String) -> bool:
	# holders() without its list, stopping at the first: every spell's cost asks each frame.
	if hero == null or hero.spellbook == null or hero.spellbook.allies == null:
		return false
	for ally in hero.spellbook.allies.fighters():
		if is_instance_valid(ally) and ability in of(ally.creature_id):
			return true
	return false


## A stack's luck after its own rule (Halflings: at least +1).
static func least_luck(creature_id: String, luck: int) -> int:
	if "luck" in of(creature_id):
		return maxi(luck, int(entry("luck")["luck"]))
	return luck


## What the Hero's creatures take from every enemy's luck (Devils: 1), not
## more however many.
static func enemy_luck_cut(hero: Hero) -> int:
	return int(entry("lowers_luck").get("luck", 0)) if army_has(hero, "lowers_luck") else 0


## What they take from every enemy's morale (Bone and Ghost Dragons: 1).
static func enemy_morale_cut(hero: Hero) -> int:
	return int(entry("lowers_morale").get("morale", 0)) if army_has(hero, "lowers_morale") else 0


## Mana each of the Hero's spells costs less while a Mage fights beside them.
static func mana_cost_cut(hero: Hero) -> float:
	return float(entry("spell_cost").get("mana", 0.0)) if army_has(hero, "spell_cost") else 0.0


## Rounds more an enemy caster waits between casts while a Pegasus fights
## beside the Hero.
static func caster_delay(hero: Hero) -> int:
	return int(entry("magic_damper").get("rounds", 0)) if army_has(hero, "magic_damper") else 0


## Seconds a creature flies back toward the Hero after a blow (Harpies); 0 for
## the others.
static func return_seconds(creature_id: String) -> float:
	return float(entry("strike_and_return").get("seconds", 0.0)) if "strike_and_return" in of(creature_id) else 0.0


## Whether a stack is immune to an enemy ability's effect: by an ability of its
## own (immune_to), or as one of the mindless by their flags.
static func is_immune(ally: Ally, enemy_ability: String) -> bool:
	for ability: String in of(ally.creature_id):
		if enemy_ability in entry(ability).get("immune_to", []):
			return true
	var mind := entry("mind_immunity")
	return is_on("mind_immunity") and enemy_ability in mind.get("immune_to", []) \
			and mind.get("flags", []).any(func(flag: String) -> bool: return flag in ally.raw.get("flags", []))


## Whether an enemy ability's effect is kept off a stack: by an immunity of its
## own (immune_to; the mindless by their flags), or by the chance of its magic
## resistance or of a Unicorn's aura near it. The chance holds for a round at a
## time, as the enemies' does.
static func shrugs_off(ally: Ally, hero: Hero, enemy_ability: String) -> bool:
	if is_immune(ally, enemy_ability):
		return true
	var own := of(ally.creature_id)
	var chance := 0.0
	for ability: String in own:
		if entry(ability).get("kind", "") == RESISTANCE:
			chance = maxf(chance, float(entry(ability)["chance"]))
	var aura := entry("resistance_aura")
	if chance < float(aura.get("chance", 0.0)):
		for other in holders(hero, "resistance_aura"):
			if other.position.distance_to(ally.position) <= float(aura["radius"]):
				chance = float(aura["chance"])
				break
	if chance <= 0.0:
		return false
	var round_now := floori(GameClock.now() / round_seconds())
	return _hashed([Rng.current_seed, ally.creature_id, enemy_ability, round_now]) < chance


## The share of their Hit Points the Hero rises with when they fall while a
## Phoenix fights beside them, once a run; 0 when they stay down.
static func rebirth(hero: Hero) -> float:
	if _reborn or not army_has(hero, "rebirth"):
		return 0.0
	_reborn = true
	return float(entry("rebirth")["fraction"])


## A Day begins: the Archangels raise one creature, every_days Days apart, in
## the army's strongest other stack whose creature has no more Hit Points than
## hit_points for each Archangel. Returns the stack raised in, or null.
static func on_day(manager: AllyManager, hero: Hero, day: int) -> Ally:
	var data := entry("resurrection")
	if data.is_empty() or day - int(_raised_on.get("resurrection", -1000000)) < int(data["every_days"]):
		return null
	var raisers := 0
	for ally in manager.all():
		if "resurrection" in of(ally.creature_id):
			raisers += ally.count()
	var best: Ally = null
	for ally in manager.all():
		if not "resurrection" in of(ally.creature_id) and ally.count() > 0 \
				and float(ally.raw["hp"]) <= float(data["hit_points"]) * raisers \
				and (best == null or int(ally.raw["level"]) > int(best.raw["level"])):
			best = ally
	if best == null:
		return null
	_raised_on["resurrection"] = day
	manager.add_creatures(int(best.raw["level"]), 1.0)
	hero.effects.applied_to.emit(best, UIText.t("Resurrected"))
	return best


## A stack's blow felled an enemy: a Pit Lord raises a Demon from it, every_days
## Days apart, that fights beside the Hero for a Week. Returns it, or null.
static func on_kill(ally: Ally, enemy: Creature, manager: AllyManager) -> Ally:
	if not "summon_demons" in of(ally.creature_id) or enemy.is_boss:
		return null
	var data := entry("summon_demons")
	if Calendar.day - int(_raised_on.get("summon_demons", -1000000)) < int(data["every_days"]):
		return null
	var raw := EnemyAbilities.raw_of(String(data["creature"]))
	if raw.is_empty():
		return null
	_raised_on["summon_demons"] = Calendar.day
	return manager.add_week_guest(raw, enemy.position, float(data["seconds"]))


## What a stack does by itself each round: its regeneration heals the Hero, an
## Azure Dragon frightens, casters cast. Ally calls it every frame it isn't held.
static func update(ally: Ally, hero: Hero) -> void:
	var now := GameClock.now()
	if now < ally.ability_next:
		return
	var own := of(ally.creature_id)
	ally.ability_next = now + round_seconds()
	if own.is_empty():
		return
	ally.ability_round += 1
	for ability: String in own:
		var data := entry(ability)
		match ability:
			"regeneration":
				hero.heal(float(data["heal"]), "creature/" + ally.creature_id)
			"fear":
				if _round_roll(ally, ability) < float(data["chance"]):
					for enemy in SpatialGrid.in_radius(ally.position, float(data["radius"])):
						if enemy.is_alive() and enemy.may_be_held():
							enemy.apply_speed_effect("ability_fear", -1.0, seconds(ability))
			_:
				if data.get("kind", "") == CASTER and ally.ability_round % maxi(int(data["every_rounds"]), 1) == 0:
					ally.sprite.cast_at(Vector2.LEFT if ally.sprite.is_facing_left() else Vector2.RIGHT, false)
					_cast(ally, hero, ability, data)


static func round_seconds() -> float:
	var found: Variant = JsonFile.cached_field(PATH, "round_seconds")
	return float(found) if found != null else 1.0


# One cast of a caster's.
static func _cast(ally: Ally, hero: Hero, ability: String, data: Dictionary) -> void:
	var duration := seconds(ability)
	var fighters: Array[Ally] = hero.spellbook.allies.fighters() if hero.spellbook != null \
			and hero.spellbook.allies != null else ([] as Array[Ally])
	match ability:
		"bloodlust":
			# The strongest stack that fights hand to hand and has none yet.
			var best: Ally = null
			for other in fighters:
				if other.role != "support" and not other.has_buff(BLOODLUST) \
						and (best == null or int(other.raw["level"]) > int(best.raw["level"])):
					best = other
			if best != null:
				best.add_buff(BLOODLUST, {"attack": float(data["attack"])}, duration)
				_show(hero, "bloodlust", best)
		"random_benefit":
			var free := fighters.filter(func(other: Ally) -> bool: return not other.has_buff(BENEFIT))
			if not free.is_empty():
				var pick := floori(_round_roll(ally, ability) * 3.0)
				_benefit(free[floori(_round_roll(ally, "stack") * free.size())], data, pick, duration, hero)
		"group_spells":
			var pick := group_spell(data["odds"], _round_roll(ally, ability))
			if pick < 3:
				for other in fighters:
					_benefit(other, data, pick, duration, hero)
				return
			for enemy in SpatialGrid.in_radius(ally.position, float(data["radius"])):
				if not enemy.is_alive():
					continue
				if pick == 3:
					enemy.apply_speed_effect("ability_slow", -float(data["slow"]), duration)
				else:
					enemy.weaken(1.0 - 1.0 / AllyManager.damage_bonus(data["attack"]), duration)
		"offensive_spells":
			if hero.spellbook != null:
				hero.spellbook.cast_free(data["spells"], float(data["linger"]), data["odds"])


## The place in GROUP_SPELLS of the spell a roll (0 to 1) gives, by abilities.json's
## odds (spell id -> weight).
static func group_spell(odds: Dictionary, roll: float) -> int:
	var total := 0.0
	for id in GROUP_SPELLS:
		total += float(odds.get(id, 0.0))
	var left := roll * total
	for i in GROUP_SPELLS.size():
		left -= float(odds.get(GROUP_SPELLS[i], 0.0))
		if left < 0.0:
			return i
	return 0


# Bless, Haste or Stone Skin on a stack.
static func _benefit(stack: Ally, data: Dictionary, pick: int, duration: float, hero: Hero) -> void:
	match pick:
		0:
			stack.add_buff(BENEFIT, {"max_damage": 1.0}, duration)
			_show(hero, "bless", stack)
		1:
			stack.add_buff(BENEFIT, {"speed": float(data["speed"])}, duration)
			_show(hero, "haste", stack)
		_:
			stack.add_buff(BENEFIT, {"defense": float(data["defense"])}, duration)
			_show(hero, "stone_skin", stack)


## HoMM3's Acid Breath, shown on each enemy a Rust Dragon breathes on.
const ACID_ART := "ui/effect/acid_breath"


# The spell's own animation on the stack it was cast on, where the art has one.
static func _show(hero: Hero, spell_id: String, on: Ally) -> void:
	if hero.spellbook != null and hero.spellbook.is_inside_tree():
		hero.spellbook.impact("spell/%s/effect" % spell_id, on.position, on)


# From 0 up to 1, for an ability in this round of this stack's.
static func _round_roll(ally: Ally, ability: String) -> float:
	return _hashed([Rng.current_seed, ally.creature_id, ally.ability_round, ability])


static func _hashed(key: Array) -> float:
	return posmod(hash(key), 1000000) / 1000000.0
