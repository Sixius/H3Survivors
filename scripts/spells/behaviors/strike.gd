extends SpellBase
## Strikes single enemies at once, wherever they stand within range of the
## Hero: the count with the most Hit Points left that the spell can hurt
## (Implosion, Titan's Lightning Bolt). Its "effect" art, when it has one, plays
## on each of them as well as its "hit" (the bolt coming down), fading out over
## feel.json spells.strike_fades where the spell is listed there.


static func needs(_data: Dictionary) -> Array[String]:
	return ["damage", "count", "range"]


# An enemy in range that the spell can hurt.
func has_target() -> bool:
	return not _targets().is_empty()


# Hits the toughest enemies in range, each once.
func fire() -> bool:
	var targets := _targets()
	if targets.is_empty():
		return false
	targets.sort_custom(func(a: Creature, b: Creature) -> bool: return a.hp > b.hp)
	for creature: Creature in targets.slice(0, maxi(int(stat("count")), 1)):
		var fade := float(JsonFile.feel("spells").get("strike_fades", {}).get(id, 0.0))
		var bolt := manager.impact(art("effect"), creature.position, creature, fade)
		# The bolt comes down in front of what it strikes.
		if bolt != null:
			bolt.z_index = 1
		hit(creature)
	play_cast_sound()
	return true


# The living enemies in range the spell can touch.
func _targets() -> Array[Creature]:
	var result: Array[Creature] = []
	for creature in SpatialGrid.in_radius(hero.position, stat("range")):
		if creature.is_alive() and not ignores(creature):
			result.append(creature)
	return result
