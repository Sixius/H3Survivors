class_name SpellBase
extends RefCounted
## One spell in the Hero's Spellbook. A behavior overrides fire(), update() for
## whatever stays in the world, and has_target()/is_busy() where they matter.
## SpellManager decides when it is cast. All times are GameClock seconds.

## Level blocks in spells.json, in the order level_up() adds them.
const LEVEL_KEYS: Array[String] = ["basic", "advanced", "expert", "ultimate"]
## Stats the Hero's StatBlock scales.
const MULTIPLIERS := {"damage": "damage_mult", "area": "area_mult", "hole": "area_mult",
		"duration": "spell_duration_mult"}
## Seconds over which casts_per_second() is measured.
const RATE_WINDOW := 10.0

var id := ""
var data: Dictionary = {}
var level := 1
var manager: SpellManager
var hero: Hero
## Collected towards the next cast, when each spell fills its own meter.
var mana := 0.0
var last_cast := -INF

var _learned_at := 0.0
var _recent_casts: Array[float] = []


## Ties the spell to its data, its Spellbook and the Hero who casts it.
func setup(spell_data: Dictionary, spell_manager: SpellManager, owner_hero: Hero) -> void:
	data = spell_data
	id = data["id"]
	manager = spell_manager
	hero = owner_hero
	_learned_at = GameClock.now()


## A value from base plus the level blocks reached, with the Hero's multiplier.
## Damage is HoMM3's: per_power x Spell Power + the level's bonus, scaled down
## by balance.json spell_damage for spells that use Spell Power, and by potency
## for spells that hit seldom and therefore harder. A point of Spell Power comes
## to a whole number (power_damage()), so the texts are exact. A duration may be
## given in Days (duration_days).
func stat(name: String) -> float:
	var base: Dictionary = rules()["base"]
	var value := _raw(name, base.get(name, 0.0))
	if name == "duration":
		value += _raw("duration_days", base.get("duration_days", 0.0)) * Calendar.day_seconds()
	elif name == "damage":
		var potency := float(base.get("potency", 1.0))
		var per_power := _raw("per_power", base.get("per_power", 0.0))
		value *= potency
		if per_power > 0.0:
			value = value * float(damage_rules()["scale"]) + power_damage(per_power, potency) \
					* effective_power(hero.stats.get_stat("spell_power", filter()))
	if MULTIPLIERS.has(name):
		value *= hero.stats.get_stat(MULTIPLIERS[name], filter())
	return value


## What one point of Spell Power adds to a damage spell's hit, as its texts say:
## per_power after scale and potency, to the nearest whole number, at least 1.
static func power_damage(per_power: float, potency: float) -> float:
	return maxf(roundf(per_power * float(damage_rules()["scale"]) * potency), 1.0)


## Spell Power as damage spells count it: each point in full up to
## full_power_up_to, then power_after of a point each.
static func effective_power(spell_power: float) -> float:
	var damage := damage_rules()
	var full := float(damage["full_power_up_to"])
	if spell_power <= full:
		return spell_power
	return full + (spell_power - full) * float(damage["power_after"])


## balance.json spell_damage.
static func damage_rules() -> Dictionary:
	return JsonFile.cached_field(SpellManager.BALANCE_PATH, "spell_damage")


## The entry, or the block standing in for it while an option says so
## (SpellData.side): base, levels, target and what goes with them.
func rules() -> Dictionary:
	return SpellData.side(data)


## Mana one cast takes now, after the levels, balance.json's cost_mult and the
## Hero's cost cuts (magic schools). A living enemy Pegasus adds
## its mana to the cost (EnemyAbilities), and a Mage beside the Hero takes its
## own off (AllyAbilities).
func mana_cost() -> float:
	return maxf((_raw("mana_cost", data["mana_cost"]) + EnemyAbilities.mana_cost_added()
			- AllyAbilities.mana_cost_cut(hero)) * SpellManager.cost_mult()
			* hero.stats.get_stat("mana_cost_mult", filter()), 0.0)


## Mana a cast of the spell (its entry) takes at a level, for cards and lists;
## with the Hero, less their cost cuts. Leaves out what comes and goes: a living
## Pegasus and a Mage beside the Hero (mana_cost()).
static func cost_at(spell: Dictionary, at_level: int, for_hero: Hero = null) -> float:
	var cost := float(spell["mana_cost"])
	var block := SpellData.side(spell)
	if block.has("levels"):
		var order := SpellData.level_order(block)
		for i in mini(at_level, order.size()):
			cost += float(block["levels"][order[i]].get("mana_cost", 0.0))
	cost *= SpellManager.cost_mult()
	if for_hero != null:
		cost *= for_hero.stats.get_stat("mana_cost_mult", {"school": spell["school"], "behavior": spell["behavior"]})
	return maxf(cost, 0.0)


## The StatBlock filter for this spell's school and behavior.
func filter() -> Dictionary:
	return {"school": data["school"], "behavior": data["behavior"]}


## The highest level a spell may reach now: its 4th, Ultimate, only once Ultimate
## Spells are unlocked (docs/ULTIMATE-PLAN.md).
static func top_level(spell: Dictionary) -> int:
	return Ultimate.top_level(most_level(spell), "spells")


## The highest level a spell has, unlocked or not: its max_level, held at Expert
## while the rules in force (SpellData.side) have no Ultimate block (Shield and
## Air Shield on creatures).
static func most_level(spell: Dictionary) -> int:
	var most := int(spell.get("max_level", 0))
	if most > Ultimate.BASE_LEVELS and not (SpellData.side(spell).get("levels", {}) as Dictionary).has("ultimate"):
		return Ultimate.BASE_LEVELS
	return most


## The level it works at now, for the texts: below its own when it went on
## creatures (Settings.protection_on_creatures) after it was raised past what
## it has there.
func shown_level() -> int:
	return mini(level, maxi(most_level(data), 1))


## Raises the spell a level. False when it is at the highest it may reach now.
func level_up() -> bool:
	if level >= top_level(data):
		return false
	level += 1
	if level > Ultimate.BASE_LEVELS:
		SaveData.mark_ultimate_seen("spells", data["id"])
	return true


## Casts the spell and notes when. False means there was nothing to cast it at.
func cast() -> bool:
	if not fire():
		return false
	last_cast = GameClock.now()
	_recent_casts.append(last_cast)
	return true


## The values this behavior reads from a spell's "base"; the data check asks for
## them. Every behavior says its own.
static func needs(_data: Dictionary) -> Array[String]:
	return []


## Does what the spell does. False if there was nothing to cast it at.
func fire() -> bool:
	return true


## Whether casting now would reach something.
func has_target() -> bool:
	return true


## True while the last cast is still working. Unless Settings.cast_when_full, it
## is not cast again meanwhile.
func is_busy() -> bool:
	return false


## True while a buff on the Hero or their stacks from the last cast is still on:
## it waits for it to wear off, even when casting when full.
func holds_back() -> bool:
	return false


## Seconds the last cast still helps the Hero or their creatures, for the HUD's
## list; 0 when it doesn't, and for a spell that lasts for good.
func time_left() -> float:
	return 0.0


## True while another spell should be cast before this one (the Elemental spells
## take turns).
func yields() -> bool:
	return false


## Each frame: moves on whatever the spell left in the world.
func update(_delta: float) -> void:
	pass


## Ends what the last cast left on the Hero and their stacks, if it is a
## helpful spell still working (an enemy Serpent Fly's blow). True when it did.
func dispel() -> bool:
	return false


## Releases whatever the spell has in the world.
func clear() -> void:
	pass


## How often it has been cast lately (over RATE_WINDOW seconds).
func casts_per_second() -> float:
	var now := GameClock.now()
	while not _recent_casts.is_empty() and now - _recent_casts[0] > RATE_WINDOW:
		_recent_casts.pop_front()
	var span := clampf(now - _learned_at, 1.0, RATE_WINDOW)
	return _recent_casts.size() / span


## Deals the spell's damage, unless the creature has a flag the spell ignores
## (then "Immune" rises over it). mult: a share of it (Chain Lightning's later leaps).
## art_scale sizes the hit animation; 0 shows none.
func hit(creature: Creature, mult := 1.0, art_scale := 1.0) -> void:
	if ignores(creature):
		creature.show_immune()
	else:
		if art_scale > 0.0:
			var node := manager.impact(art("hit"), creature.position, creature)
			if node != null and art_scale != 1.0:
				node.scale_by(art_scale)
			# A strike drawn to go with the hit, where the art has one (Chain Lightning's).
			var strike := manager.impact(art("impact"), creature.position, creature)
			if strike != null and art_scale != 1.0:
				strike.scale_by(art_scale)
		var damage := stat("damage") * hero.skills.spell_mult(id, creature.level) * mult * _crit()
		if not creature.abilities.is_empty():
			EnemyAbilities.count_spell_damage(creature, data, damage)
		damage *= EnemyAbilities.spell_damage_mult(creature, data)
		DamageTally.add("spell/" + id, creature, damage)
		creature.take_damage(damage)


# Ultimate Sorcery: 2 when this hit deals double damage, a chance of
# spell_crit_per_power for each point of the Hero's Spell Power; else 1.
func _crit() -> float:
	var chance := hero.stats.get_stat("spell_crit_per_power")
	if chance <= 0.0:
		return 1.0
	return 2.0 if Rng.randf() < chance * hero.stats.get_stat("spell_power", filter()) else 1.0


## True for a creature the spell passes by: one with a flag it ignores, one
## without any of its only_flags (Destroy Undead), or one immune to spells of
## its level (abilities.json spell_immunity: the Dragons). Also one whose
## abilities turn this spell away (EnemyAbilities: fire on an Efreet, mind
## spells on the undead, a Dwarf's magic resistance while it holds).
func ignores(creature: Creature) -> bool:
	if int(data["spell_level"]) <= immune_up_to(creature.creature_id):
		return true
	if EnemyAbilities.immune(creature, data) or EnemyAbilities.resists(creature, id):
		return true
	var only: Array = data.get("only_flags", [])
	if not only.is_empty() and not only.any(func(flag: String) -> bool: return flag in creature.flags):
		return true
	return data["ignores_flags"].any(func(flag: String) -> bool: return flag in creature.flags)


## The highest spell level a creature is immune to, 0 for none.
static func immune_up_to(creature_id: String) -> int:
	var immunity: Variant = JsonFile.cached_field(AllyAbilities.PATH, "spell_immunity")
	return int(immunity.get(creature_id, 0)) if immunity is Dictionary else 0


## The spell's own sound (sfx/spell/<id>), when it has one.
func play_cast_sound() -> void:
	AudioDB.play_sfx("sfx/spell/" + id)


## The entry of the creature the spell brings at its level; {} for none.
func summoned() -> Dictionary:
	return {}


## Art for the spell: "effect" is the thing itself, "area" the circle it covers,
## "hit" what plays on a creature it reaches.
func art(kind: String) -> String:
	return "spell/%s/%s" % [id, kind]


# A value from base plus each level block reached, in the order level_order()
# gives, without the Hero's multipliers.
func _raw(name: String, base: float) -> float:
	var levels: Dictionary = rules()["levels"]
	var order := SpellData.level_order(rules())
	# A block without an Ultimate level stays at its Expert values.
	for i in mini(level, order.size()):
		base += levels[order[i]].get(name, 0.0)
	return base
