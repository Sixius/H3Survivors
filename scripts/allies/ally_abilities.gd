class_name AllyAbilities
extends RefCounted
## HoMM3's creature abilities, as the Hero's creatures use them. abilities.json
## says which creature has which, and what each does.

const PATH := "res://data/abilities.json"


## The ability ids a creature has.
static func of(creature_id: String) -> Array:
	var creatures: Variant = JsonFile.cached_field(PATH, "creatures")
	return creatures.get(creature_id, []) if creatures is Dictionary else []


## An ability's entry, or {} after an error.
static func entry(ability: String) -> Dictionary:
	var abilities: Variant = JsonFile.cached_field(PATH, "abilities")
	return abilities.get(ability, {}) if abilities is Dictionary else {}


## The names of a creature's abilities, for its card.
static func names(creature_id: String) -> Array:
	return of(creature_id).map(func(id: String) -> String: return entry(id).get("name", id))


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


## Whole hexes in a charge of travelled pixels, at most the creature's Speed, as
## a HoMM3 charge can't be longer than one move.
static func jousting_hexes(travelled: float, creature_speed: float) -> float:
	var hex: float = entry("jousting").get("hex_pixels", 0.0)
	return minf(floorf(travelled / hex), creature_speed) if hex > 0.0 else 0.0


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
		if data.has("chance") and roll.call(ability) >= data["chance"]:
			continue
		match ability:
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


## The other creatures a blow also hits: the one behind (breath), or those
## around the striker at from (Cerberus: at most 2 more; Hydras, Psychic and
## Magic Elementals: all).
static func also_struck(creature_id: String, from: Vector2, enemy: Creature) -> Array[Creature]:
	var hit: Array[Creature] = []
	for ability: String in of(creature_id):
		var data := entry(ability)
		match ability:
			"breath":
				var behind := enemy.position + (enemy.position - from).normalized() * float(data["reach"])
				var nearest: Creature = null
				for creature in SpatialGrid.overlap_circle(behind, data["reach"] * 0.5):
					if creature != enemy and creature.is_alive() and (nearest == null
							or creature.position.distance_to(behind) < nearest.position.distance_to(behind)):
						nearest = creature
				if nearest != null:
					hit.append(nearest)
			"three_headed", "attack_all_around":
				var around := SpatialGrid.overlap_circle(from, data["reach"]).filter(
						func(c: Creature) -> bool: return c != enemy and c.is_alive())
				around.sort_custom(func(a: Creature, b: Creature) -> bool:
						return a.position.distance_to(from) < b.position.distance_to(from))
				var most := int(data.get("most", around.size()))
				for creature: Creature in around.slice(0, most):
					hit.append(creature)
	return hit
