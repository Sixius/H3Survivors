extends SpellBase
## A pulse that damages everything within radius area of the Hero. It waits
## while none there can be hurt (Destroy Undead with no undead near). Ultimate:
## with returns, the wave rolls back in return_delay later and hits again (Death
## Ripple); with all_kinds, only_flags no longer holds it back (Destroy Undead).

var _returns_at := 0.0


static func needs(_data: Dictionary) -> Array[String]:
	return ["damage", "area"]


# A creature in reach that the spell can hurt.
func has_target() -> bool:
	return SpatialGrid.overlap_circle(hero.position, stat("area")).any(
			func(creature: Creature) -> bool: return not ignores(creature))


# Busy until a returning wave has rolled back.
func is_busy() -> bool:
	return GameClock.now() < _returns_at


# The returning wave, when its time comes.
func update(_delta: float) -> void:
	if _returns_at > 0.0 and GameClock.now() >= _returns_at:
		_returns_at = 0.0
		_pulse()


# One pulse now, and a returning one later with Ultimate.
func fire() -> bool:
	if stat("returns") > 0.0:
		_returns_at = GameClock.now() + stat("return_delay")
	return _pulse()


# Hits every creature in reach it may touch, with its ring when shown.
func _pulse() -> bool:
	var only: Array = data.get("only_flags", [])
	for creature in SpatialGrid.overlap_circle(hero.position, stat("area")):
		# Destroy Undead passes the living by without calling them "Immune".
		if only.is_empty() or stat("all_kinds") > 0.0 \
				or only.any(func(flag: String) -> bool: return flag in creature.flags):
			hit(creature)
	# Without ring art the stand-in would be a flat coloured square.
	if Settings.spell_circles and AssetDB.has_texture(art("area")):
		manager.flash(art("area"), hero.position, Vector2.ONE * stat("area") * 2.0, JsonFile.feel("spells")["aura_ring_seconds"], true)
	play_cast_sound()
	return true
