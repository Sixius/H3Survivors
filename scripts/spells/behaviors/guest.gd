extends SpellBase
## A creature fights beside the Hero for duration seconds, then walks off over
## leave seconds. The spell's guest_source says which:
## - "enemy" (Hypnotize): of the enemies within range, the one with the most Hit
##   Points left that has no more than per_power x Spell Power + effect. No
##   boss, elite or bank guard's stack, and none the spell can't touch.
## - "stack" (Clone): a copy of the Hero's stack of the highest tier up to
##   creature level effect, as many as it holds.
## - "summon" (the Elemental spells): effect x Spell Power of the creature the
##   spell's summons names, at least one, range from the Hero. As in HoMM3, it waits
##   while another spell's summoned creatures are still there. With several of
##   them ready, the one cast longest ago comes first (yields()).
## It isn't cast again while its last guest is still there.
## Ultimate: with more, Hypnotize wins over that many more enemies in one cast.
## With daily, Clone is cast once each Day and its copy stays for days Days, so
## several fight at once ("Clones"). With upgraded, a summon brings the creature
## its summons_upgraded names instead.

var _until := 0.0
## The Day a daily spell was last cast on.
var _cast_day := 0


static func needs(data: Dictionary) -> Array[String]:
	var result: Array[String] = ["duration", "leave", "effect"]
	if data.get("guest_source") == "summon":
		result.append("range")
	if data.get("guest_source") == "enemy":
		result.append_array(["range", "per_power"])
	return result


# An enemy it could win over, a stack it could copy, or room to summon.
func has_target() -> bool:
	if _summons():
		return manager.allies != null and not summoned().is_empty() and not _others_summoned()
	return (_enemy() if _from_enemies() else _stack()) != null


# Busy while the last guest fights (or, cast daily, for the rest of the Day).
func is_busy() -> bool:
	if stat("daily") > 0.0:
		return _cast_day == Calendar.day
	return GameClock.now() < _until


# It waits for its guest to leave even when casting when full.
func holds_back() -> bool:
	return is_busy()


# Another Elemental spell is ready too and was cast longer ago. It may still wait
# for this one's creatures to walk off.
func yields() -> bool:
	if not _summons():
		return false
	for other_id: String in manager.ids():
		var other := manager.get_spell(other_id)
		if other != self and other.data.get("guest_source") == "summon" and other.last_cast < last_cast \
				and not other.holds_back() and not other.summoned().is_empty() and manager.charge(other_id) >= 1.0:
			return true
	return false


# Wins over the enemies, or copies the stack, as a guest for the spell's time.
func fire() -> bool:
	if manager.allies == null:
		return false
	var guest: Ally = null
	var seconds := stat("duration")
	if _from_enemies():
		for i in 1 + maxi(int(stat("more")), 0):
			var enemy := _enemy()
			if enemy == null:
				break
			var at := enemy.position
			enemy.vanish()
			guest = manager.allies.add_spell_guest(_entry(enemy.creature_id), at, seconds, stat("leave"))
			manager.impact(art("hit"), guest.position, guest)
		if guest == null:
			return false
	elif _summons():
		var creature := summoned()
		if creature.is_empty() or _others_summoned():
			return false
		var at := hero.position + Vector2.from_angle(Rng.randf() * TAU) * stat("range")
		var number := floori(stat("effect") * hero.stats.get_stat("spell_power", filter()))
		guest = manager.allies.add_spell_guest(creature, at, seconds, stat("leave"), maxi(number, 1))
		guest.summoned = true
		manager.impact(art("hit"), guest.position, guest)
	else:
		var stack := _stack()
		if stack == null:
			return false
		if stat("daily") > 0.0:
			seconds = stat("days") * Calendar.day_seconds() * hero.stats.get_stat("spell_duration_mult", filter())
			_cast_day = Calendar.day
		var at := stack.position + Vector2.from_angle(Rng.randf() * TAU) * stack.radius * 2.0
		guest = manager.allies.add_spell_guest(stack.raw, at, seconds, stat("leave"), stack.count())
		manager.impact(art("hit"), guest.position, guest)
	_until = GameClock.now() + seconds
	play_cast_sound()
	return true


# Hypnotize's way (enemies), not Clone's (the Hero's own stack).
func _from_enemies() -> bool:
	return data.get("guest_source") == "enemy"


# The Elemental spells' way: a creature from nowhere.
func _summons() -> bool:
	return data.get("guest_source") == "summon"


## The creature a summon brings at its level; {} when there is no such creature.
func summoned() -> Dictionary:
	var upgraded := stat("upgraded") > 0.0 and data.has("summons_upgraded")
	return _entry(data["summons_upgraded"] if upgraded else data.get("summons", ""))


# Whether another spell's summoned creatures still fight: HoMM3 lets only one
# kind be summoned at a time. One cloned or hypnotized is not summoned.
func _others_summoned() -> bool:
	var own: Array = [data.get("summons", ""), data.get("summons_upgraded", "")]
	for ally in manager.allies.spell_guests():
		if ally.summoned and not ally.creature_id in own:
			return true
	return false


# The toughest enemy in range the spell can win over; null for none.
func _enemy() -> Creature:
	var most := stat("per_power") * hero.stats.get_stat("spell_power", filter()) + stat("effect")
	var best: Creature = null
	for creature in SpatialGrid.in_radius(hero.position, stat("range")):
		if not creature.is_alive() or creature.is_boss or not creature.elite.is_empty() \
				or creature.stack_size > 0 or creature.hp > most or ignores(creature) \
				or _entry(creature.creature_id).is_empty():
			continue
		if best == null or creature.hp > best.hp:
			best = creature
	return best


# The Hero's stack of the highest tier the spell can copy, none given up whole
# (Sacrifice); null for none.
func _stack() -> Ally:
	if manager.allies == null:
		return null
	var best: Ally = null
	for ally in manager.allies.all():
		if int(ally.raw["level"]) <= int(stat("effect")) and ally.count() > 0:
			best = ally
	return best


# A creature's entry by id, or {} for none.
func _entry(creature_id: String) -> Dictionary:
	for entry: Dictionary in ContentFilter.all_creatures():
		if entry["id"] == creature_id:
			return entry
	return {}
