class_name DamageTally
extends RefCounted
## Damage dealt to enemies, by source and Week, for the end screen and the
## autoplay report. Each run switches it on and clears it as it starts. Only
## the hit points a blow actually takes count in totals; a killing blow's
## overkill is kept apart, in excess.

static var enabled := false
## Week -> {group: damage}, the groups being "spells", "creatures", "ballista"
## and "catapult" (the riding one).
static var by_week: Dictionary = {}
## Source -> damage over the whole run.
static var totals: Dictionary = {}
## Source -> what its killing blows dealt past the last Hit Point, over the run.
static var excess: Dictionary = {}


## Call before the blow lands. source: "spell/<id>", "creature/<id>" (one of
## the Hero's creatures), "ballista", "catapult" or "offense" (Ultimate
## Offense's strike back). whole: as for Creature.take_damage; otherwise only
## what lands of the blow counts.
static func add(source: String, target: Creature, amount: float, whole := false) -> void:
	if not enabled or target == null or not target.is_alive():
		return
	if not whole:
		amount = target.lands(amount)
	var dealt := minf(amount, target.hp)
	var week: Dictionary = by_week.get_or_add(Calendar.week, {})
	var group := source
	if source.begins_with("spell/"):
		group = "spells"
	elif source.begins_with("creature/"):
		group = "creatures"
	week[group] = week.get(group, 0.0) + dealt
	totals[source] = totals.get(source, 0.0) + dealt
	if amount > dealt:
		excess[source] = excess.get(source, 0.0) + amount - dealt


## Forgets everything counted, for a new run.
static func reset() -> void:
	by_week.clear()
	totals.clear()
	excess.clear()
