class_name HurtTally
extends RefCounted
## Damage the Hero took, by what dealt it, with what Defense and the like
## blocked and what never landed, and the Hit Points healed, by source: for the
## end screen's Damage taken tab. Each run switches it on and clears it as it
## starts.

## How a hit came, the first part of its source: a creature's blow, an enemy's
## shot, enemies pressing on the Hero, or a creature's ability (Death Stare).
const HOWS := ["contact", "shot", "collision", "ability"]

static var enabled := false
## Row -> {taken, blocked, prevented, blocked_by, prevented_by, hits, and the
## taken by each of HOWS it came by}.
## A row is "creature/<id>" for an enemy creature (bosses, guards and stacks of
## it together), else what hurt names: "moat", "mine", "collision", "other".
## taken: Hit Points lost. blocked: what Defense, Armorer, artifacts, spells and
## stopped of hits that landed (not what the max damage per hit cut off). prevented: whole hits that
## never landed (Resistance, the first blows Ultimate Shield blocks, the Sanctuary's
## or Rebirth's safety). blocked_by and prevented_by: cause -> damage, adding up
## to blocked and prevented. Causes: "defense", a
## StatBlock modifier source that lowers damage ("skill_armorer", "spell_shield",
## "artifacts", ...), "skill_resistance", "spell_shield"
## (a blow blocked whole), what made the Hero safe ("map_object/sanctuary", "rebirth"),
## "other". hits: blows, shots and the like that took Hit Points (enemies
## pressing on the Hero aren't hits).
static var taken: Dictionary = {}
## Source -> Hit Points given back: "spell/<id>", "creature/<id>" (one of the
## Hero's creatures), "level_up", "first_aid_tent", "first_aid" (the skill, with
## the wounds Ultimate mends), "regeneration" (artifacts and the rest),
## "necromancy" (living creatures slain) or
## "rebirth".
static var healed: Dictionary = {}


## source: as Hero.hurt names it ("contact/<creature>", "shot/<creature>",
## "collision/<creature>", "ability/<creature>", "moat", "mine", ...).
## blocked_by, prevented_by: cause -> damage (see taken).
static func add(source: String, lost: float, blocked_by := {}, prevented_by := {}) -> void:
	if not enabled:
		return
	var how := source.get_slice("/", 0)
	var row := row_of(source)
	var entry: Dictionary = taken.get_or_add(row, {"taken": 0.0, "blocked": 0.0, "prevented": 0.0,
			"blocked_by": {}, "prevented_by": {}, "hits": 0})
	entry["taken"] += maxf(lost, 0.0)
	if lost > 0.0 and how != "collision":
		entry["hits"] = int(entry.get("hits", 0)) + 1
	for pair: Array in [["blocked", blocked_by], ["prevented", prevented_by]]:
		var by: Dictionary = entry[pair[0] + "_by"]
		for cause: String in pair[1]:
			var part := float(pair[1][cause])
			if part > 0.0:
				entry[pair[0]] += part
				by[cause] = float(by.get(cause, 0.0)) + part
	if how in HOWS and lost > 0.0:
		entry[how] = float(entry.get(how, 0.0)) + lost


## Hit Points given back, by source.
static func add_healed(source: String, amount: float) -> void:
	if not enabled or amount <= 0.0:
		return
	healed[source] = float(healed.get(source, 0.0)) + amount


## The row a hurt source counts on: "creature/<id>" for a creature's, else the
## source itself ("other" for none).
static func row_of(source: String) -> String:
	var parts := source.split("/")
	if parts.size() >= 2 and parts[0] in HOWS:
		return "creature/" + parts[1]
	return source if not source.is_empty() else "other"


## Forgets everything counted, for a new run.
static func reset() -> void:
	taken.clear()
	healed.clear()
