extends SpellBase
## A pulse that damages everything within radius area of the Hero. It waits
## while none there can be hurt (Destroy Undead with no undead near). Ultimate:
## with returns, it hits again return_delay later (Armageddon). With radiate the
## pulse is a wave: it runs out over the ground to the edge of the area in that
## many seconds, striking each creature once as it reaches it, its art under the
## creatures' feet (feel.json spells.waves; Death Ripple). With constant, one
## cast lasts for good: a pulse every that many seconds, round the Hero wherever
## they ride (Destroy Undead). With destroy, a creature that is no boss, guard
## or stack is destroyed outright, whatever its Hit Points.
## A spell with "effect" art plays it once over the whole area: stretched over
## it, or with effect_tile laid side by side in squares that wide (Armageddon's
## rain of fire).

var _returns_at := 0.0
## When the next pulse of a constant aura comes; 0 while none is on.
var _next_pulse := 0.0
## Waves running out: {"middle": Vector2 (a constant one follows the Hero),
## "from": GameClock seconds, "area", "struck": {instance id: true}, "nodes"}.
var _waves: Array[Dictionary] = []


static func needs(_data: Dictionary) -> Array[String]:
	return ["damage", "area"]


# A creature in reach that the spell can hurt.
func has_target() -> bool:
	return SpatialGrid.overlap_circle(hero.position, stat("area")).any(
			func(creature: Creature) -> bool: return not ignores(creature))


# Busy until a returning pulse has come, and for good once a constant aura is on.
func is_busy() -> bool:
	return GameClock.now() < _returns_at or _next_pulse > 0.0


# A constant aura is never cast again, even when casting when full.
func holds_back() -> bool:
	return _next_pulse > 0.0


# Moves the waves on, and pulses again when a returning or constant one is due.
func update(_delta: float) -> void:
	_run_waves()
	if _next_pulse > 0.0 and GameClock.now() >= _next_pulse:
		_next_pulse = GameClock.now() + stat("constant")
		_pulse()
	if _returns_at > 0.0 and GameClock.now() >= _returns_at:
		_returns_at = 0.0
		_pulse()


# One pulse now, and with Ultimate a returning one later, or one after another.
# One for certain creatures only (Destroy Undead) waits until any is near, also
# when casting when full; a constant one starts at once.
func fire() -> bool:
	if data.has("only_flags") and stat("constant") <= 0.0 and not has_target():
		return false
	if stat("constant") > 0.0:
		_next_pulse = GameClock.now() + stat("constant")
	if stat("returns") > 0.0:
		_returns_at = GameClock.now() + stat("return_delay")
	return _pulse()


# Takes the waves out of the world and ends a constant aura.
func clear() -> void:
	for wave in _waves:
		_release(wave)
	_waves.clear()
	_returns_at = 0.0
	_next_pulse = 0.0


# Hits every creature in reach it may touch, with its ring when shown, or sends
# the wave that will.
func _pulse() -> bool:
	if stat("radiate") > 0.0:
		_send_wave()
		return true
	for creature in SpatialGrid.overlap_circle(hero.position, stat("area")):
		if _touches(creature):
			_strike(creature)
	# Without ring art the stand-in would be a flat coloured square.
	if Settings.spell_circles and AssetDB.has_texture(art("area")):
		manager.flash(art("area"), hero.position, Vector2.ONE * stat("area") * 2.0, JsonFile.feel("spells")["aura_ring_seconds"], true)
	_show_effect()
	play_cast_sound()
	return true


# Whether the spell is for this creature at all: Destroy Undead passes the living
# by without calling them "Immune".
func _touches(creature: Creature) -> bool:
	var only: Array = data.get("only_flags", [])
	return only.is_empty() or only.any(func(flag: String) -> bool: return flag in creature.flags)


# Its blow on one creature: the spell's damage, or with destroy the end of any
# it may hurt that isn't guarded (Creature.is_guarded).
func _strike(creature: Creature) -> void:
	if stat("destroy") <= 0.0 or ignores(creature) or creature.is_guarded():
		hit(creature)
		return
	manager.impact(art("hit"), creature.position, creature)
	DamageTally.add("spell/" + id, creature, creature.hp, true)
	creature.take_damage(creature.hp, true)


# A wave setting off from the Hero. A constant aura makes its sound only while
# it has someone to strike.
func _send_wave() -> void:
	var nodes: Array[SpellEffect] = []
	if AssetDB.has_texture(art("hit")):
		for i in maxi(int(_look().get("copies", 1)), 1):
			nodes.append(manager.take_effect(art("hit"), hero.position, Vector2.ZERO, true))
	_waves.append({"middle": hero.position, "from": GameClock.now(), "area": stat("area"), "struck": {},
			"nodes": nodes})
	_place_wave(_waves[-1], 0.0)
	if stat("constant") <= 0.0 or has_target():
		play_cast_sound()


# Runs every wave out, striking whom it has reached, and takes away those done.
func _run_waves() -> void:
	for i in range(_waves.size() - 1, -1, -1):
		var wave := _waves[i]
		if stat("constant") > 0.0:
			wave["middle"] = hero.position
		var share := minf((GameClock.now() - float(wave["from"])) / maxf(stat("radiate"), 0.001), 1.0)
		for creature in SpatialGrid.overlap_circle(wave["middle"], float(wave["area"]) * share):
			var key := creature.get_instance_id()
			if not wave["struck"].has(key) and creature.is_alive() and _touches(creature):
				wave["struck"][key] = true
				_strike(creature)
		if share >= 1.0:
			_release(wave)
			_waves.remove_at(i)
		else:
			_place_wave(wave, share)


# A wave's art at a share of its way: one picture growing over the ground it has
# covered, or copies of it in a ring at its front. It fades from fade_from on.
func _place_wave(wave: Dictionary, share: float) -> void:
	var look := _look()
	var nodes: Array = wave["nodes"]
	var reach := float(wave["area"]) * share
	var fade_from := clampf(float(look.get("fade_from", 1.0)), 0.0, 0.999)
	var alpha := float(look.get("alpha", 1.0)) * clampf((1.0 - share) / (1.0 - fade_from), 0.0, 1.0)
	for i in nodes.size():
		var node: SpellEffect = nodes[i]
		node.position = wave["middle"]
		if nodes.size() > 1:
			node.position += Vector2.from_angle(TAU * i / nodes.size()) * reach
			node.fit_width(float(look.get("size", 48.0)))
		else:
			node.fit_width(maxf(reach * 2.0, 1.0))
		node.modulate.a = alpha


# How its wave is drawn: feel.json spells.waves.
func _look() -> Dictionary:
	return JsonFile.feel("spells").get("waves", {}).get(id, {})


# Gives a wave's pictures back.
func _release(wave: Dictionary) -> void:
	for node: SpellEffect in wave["nodes"]:
		manager.release_effect(node)


# The spell's own animation over its area, where it has one.
func _show_effect() -> void:
	if not AssetDB.has_texture(art("effect")):
		return
	var area := stat("area")
	var tile := stat("effect_tile")
	if tile <= 0.0:
		manager.animate(art("effect"), hero.position, Vector2(area * 2.0, 0.0), 0.0)
		return
	var across := ceili(area * 2.0 / tile)
	var corner := hero.position - Vector2.ONE * (across * tile / 2.0)
	for column in across:
		for row in across:
			var middle := corner + (Vector2(column, row) + Vector2.ONE * 0.5) * tile
			if middle.distance_to(hero.position) <= area + tile / 2.0:
				manager.animate(art("effect"), middle, Vector2(tile, tile), 0.0)
