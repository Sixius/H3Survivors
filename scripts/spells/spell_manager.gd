class_name SpellManager
extends Node
## The Hero's Spellbook: holds the spells, decides when they are cast and pools
## their effects.
##
## Mana comes in at the Hero's mana_regen. In "separate" mode every spell fills
## its own meter at that rate. In "shared" mode there is one meter and the spells
## take turns, in the order they were learned.
##
## A new behavior is one script (with its needs()), one line here and its spells
## in spells.json.

const BALANCE_PATH := "res://data/balance.json"
const MANA_MODES: Array[String] = ["separate", "shared"]
## The Input Map action for a click on the map (left mouse button).
const CLICK_ACTION := "map_click"
const EFFECT := preload("res://scenes/spell_effect.tscn")
const BEHAVIORS := {
	"projectile": preload("res://scripts/spells/behaviors/projectile.gd"),
	"orbit": preload("res://scripts/spells/behaviors/orbit.gd"),
	"aura": preload("res://scripts/spells/behaviors/aura.gd"),
	"burst": preload("res://scripts/spells/behaviors/burst.gd"),
	"line": preload("res://scripts/spells/behaviors/line.gd"),
	"effect": preload("res://scripts/spells/behaviors/effect.gd"),
	"chain": preload("res://scripts/spells/behaviors/chain.gd"),
	"ground": preload("res://scripts/spells/behaviors/ground.gd"),
	"teleport": preload("res://scripts/spells/behaviors/teleport.gd"),
	"guest": preload("res://scripts/spells/behaviors/guest.gd"),
	"town_portal": preload("res://scripts/spells/behaviors/town_portal.gd"),
}

## The highest level Expert Wisdom raises a spell to: Expert.
const BONUS_TOP := 3
## The bonus from which Wisdom (Ultimate) raises a spell as far as it goes:
## its Ultimate level once Ultimate Spells are unlocked.
const ULTIMATE_BONUS := 2

## How far above their ground position flying effects are drawn.
var effect_height := 0.0
## An orbit spell is cast with creatures within this many times its radius.
var orbit_reach := 1.0
var mana_mode := "separate"
## The one meter of shared mode.
var shared_mana := 0.0

## The Hero's creatures, for spells cast on them. Null without a run.
var allies: AllyManager
## Ends the run at once (Town Portal); set by the run, unset without one.
var leave_run: Callable
var _hero: Hero
var _spells: Dictionary[String, SpellBase] = {}
var _effects := NodePool.new(EFFECT)
## Effects that vanish by themselves: {node, from, until}.
var _flashes: Array[Dictionary] = []
## Impacts on creatures are capped, or a crowd would be buried in them.
var _impacts_max := 0
var _impacts := 0
## Shortest time between two casts of one spell, however fast mana comes in.
var _min_gap := 0.0
## Whose turn it is in shared mode.
var _turn := 0
## Spells the Hero doesn't know, cast from Spell Scrolls, while what they left
## in the world plays out: {spell, until}.
var _scroll_spells: Array[Dictionary] = []
## Spell id -> the levels of Wisdom's bonus (the stat spell_level_bonus) it has
## had already, so each rises once per level of bonus, the ones learned later too.
var _bonus_given: Dictionary[String, int] = {}


## Reads the mana and effect settings from balance.json for this Hero.
func setup(owner_hero: Hero) -> void:
	_hero = owner_hero
	var mana: Variant = JsonFile.load_field(BALANCE_PATH, "mana")
	if mana is Dictionary:
		_min_gap = mana.get("min_gap", 0.0)
		set_mana_mode(mana.get("mode", mana_mode))
	var height: Variant = JsonFile.load_field(BALANCE_PATH, "spell_effect_height")
	if height != null:
		effect_height = height
	var reach: Variant = JsonFile.load_field(BALANCE_PATH, "spell_orbit_reach")
	if reach != null:
		orbit_reach = reach
	var limit: Variant = JsonFile.load_field(BALANCE_PATH, "spell_impacts_max")
	if limit != null:
		_impacts_max = int(limit)


## Learns a spell at Basic. False if it is unknown, disabled or already known.
func acquire(id: String) -> bool:
	if _spells.has(id):
		return false
	var data := SpellData.find(id)
	if data.is_empty():
		push_error("%s: no spell with id '%s'" % [SpellData.PATH, id])
		return false
	if data["status"] != "enabled":
		push_warning("SpellManager: '%s' is disabled (%s)" % [id, data["status"]])
		return false
	for field: String in ["behavior", "base", "levels"]:
		if not data.has(field):
			push_error("%s: spell '%s': missing field '%s'" % [SpellData.PATH, id, field])
			return false
	var spell: SpellBase = BEHAVIORS[data["behavior"]].new()
	spell.setup(data, self, _hero)
	_spells[id] = spell
	# A new spell, the starting ones too, fills up before its first cast.
	spell.mana = 0.0
	give_level_bonus()
	return true


## Expert Wisdom (Ultimate +2, 2026-12-04): each known spell,
## and each learned later, rises spell_level_bonus levels once, never past
## Expert; Ultimate Wisdom adds one level more, up to the spell's Ultimate level
## when Ultimate Spells are unlocked.
func give_level_bonus() -> void:
	var bonus := int(_hero.stats.get_stat("spell_level_bonus")) if _hero != null and _hero.stats != null else 0
	if bonus <= 0:
		return
	for id: String in _spells:
		var given: int = _bonus_given.get(id, 0)
		if given >= bonus:
			continue
		_bonus_given[id] = bonus
		var spell: SpellBase = _spells[id]
		for i in bonus - given:
			var top := SpellBase.top_level(spell.data) if bonus >= ULTIMATE_BONUS else mini(BONUS_TOP, SpellBase.top_level(spell.data))
			if spell.level >= top or not spell.level_up():
				break


## A Spell Scroll read: casts one random spell of a spell level up to limit
## that has something to cast at, once, for no mana. A spell the Hero knows is
## cast as it is known; any other is cast at Basic and stays in the world for
## its duration and leave plus linger seconds, then is cleared. Never Town
## Portal (it would end the run). Returns the spell's name, or "" when none
## could be cast.
func cast_from_scroll(limit: int, linger: float) -> String:
	var pool: Array[Dictionary] = []
	for data: Dictionary in SpellData.all():
		if data.get("status") == "enabled" and BEHAVIORS.has(data.get("behavior", "")) \
				and data["behavior"] != "town_portal" and int(data["spell_level"]) <= limit:
			pool.append(data)
	while not pool.is_empty():
		var data: Dictionary = pool.pop_at(Rng.randi_range(0, pool.size() - 1))
		var known: SpellBase = _spells.get(data["id"])
		var spell: SpellBase = known
		if spell == null:
			spell = BEHAVIORS[data["behavior"]].new()
			spell.setup(data, self, _hero)
		if not spell.has_target() or not spell.fire():
			if known == null:
				spell.clear()
			continue
		if known == null:
			var stays := maxf(spell.stat("duration"), 0.0) + maxf(spell.stat("leave"), 0.0) + linger
			_scroll_spells.append({"spell": spell, "until": GameClock.now() + stays})
		return String(data["name"])
	return ""


## Spells cast from Spell Scrolls still in the world.
func scroll_spells() -> int:
	return _scroll_spells.size()


## False if the spell isn't known or is already at its highest level.
func level_up(id: String) -> bool:
	return _spells.has(id) and _spells[id].level_up()


## Forgets a spell, clearing what it has in the world. False if not known.
func remove(id: String) -> bool:
	if not _spells.has(id):
		return false
	_spells[id].clear()
	_spells.erase(id)
	_bonus_given.erase(id)
	return true


## A known spell, or null.
func get_spell(id: String) -> SpellBase:
	return _spells.get(id)


## The ids of the known spells, in the order learned.
func ids() -> Array:
	return _spells.keys()


## From 0 to 1: how much of the spell's mana has come in.
func charge(id: String) -> float:
	var spell: SpellBase = _spells.get(id)
	if spell == null:
		return 0.0
	var cost := spell.mana_cost()
	if cost <= 0.0:
		return 1.0
	return clampf((shared_mana if mana_mode == "shared" else spell.mana) / cost, 0.0, 1.0)


## Mana from outside, on top of what comes in by itself.
func add_mana(amount: float) -> void:
	var most := 0.0
	for spell: SpellBase in _spells.values():
		spell.mana = minf(spell.mana + amount, spell.mana_cost())
		most = maxf(most, spell.mana_cost())
	shared_mana = minf(shared_mana + amount, most)


## Every spell is ready to be cast at once.
func fill_mana() -> void:
	var most := 0.0
	for spell: SpellBase in _spells.values():
		spell.mana = spell.mana_cost()
		most = maxf(most, spell.mana_cost())
	shared_mana = most


## What every spell's mana cost is multiplied by, from balance.json.
static func cost_mult() -> float:
	var mana: Variant = JsonFile.cached_field(BALANCE_PATH, "mana")
	return mana.get("cost_mult", 1.0) if mana is Dictionary else 1.0


## Mana coming in each second.
func mana_per_second() -> float:
	return _hero.stats.get_stat("mana_regen")


## False for a mode that doesn't exist. Meters start empty in the new mode.
func set_mana_mode(mode: String) -> bool:
	if not mode in MANA_MODES:
		return false
	mana_mode = mode
	shared_mana = 0.0
	_turn = 0
	for spell: SpellBase in _spells.values():
		spell.mana = 0.0
	return true


## An effect in the world, until given back to release_effect(). See
## SpellEffect.show_art() for size.
func take_effect(art_id: String, position: Vector2, size: Vector2, flat := false) -> SpellEffect:
	var node: SpellEffect = _effects.take(_hero.get_parent())
	node.position = position
	node.show_art(art_id, size, flat, 0.0 if flat else effect_height)
	return node


## Gives an effect from take_effect() back to the pool.
func release_effect(node: SpellEffect) -> void:
	_effects.release(node)


## An effect shown for the given time, fading out unless fade is false.
func flash(art_id: String, position: Vector2, size: Vector2, seconds: float, flat := false,
		fade := true) -> SpellEffect:
	var node := take_effect(art_id, position, size, flat)
	_add_flash(node, seconds, fade, false)
	return node


## Plays the art's animation once and removes it. Null without that art.
## follow: a unit it stays on as that unit moves.
func animate(art_id: String, position: Vector2, size := Vector2.ZERO, height := -1.0,
		follow: Node2D = null) -> SpellEffect:
	if not AssetDB.has_texture(art_id):
		return null
	var node := take_effect(art_id, position, size)
	if height >= 0.0:
		node.lift(height)
	_add_flash(node, node.play_once(), false, false, follow)
	return node


## The "hit" animation of a spell on one creature, if there is room for another:
## the effect, or null. follow: the unit it stays on as that unit moves.
func impact(art_id: String, position: Vector2, follow: Node2D = null) -> SpellEffect:
	if _impacts >= _impacts_max or not AssetDB.has_texture(art_id):
		return null
	var node := take_effect(art_id, position, Vector2.ZERO)
	node.scale_by(AssetDB.unit_scale("creature/"))
	# Art anchored at its bottom stands on the ground.
	if node.stands_on_ground():
		node.lift(0.0)
	_add_flash(node, node.play_once(), false, true, follow)
	_impacts += 1
	return node


# Keeps an effect for its time (fading, and following a unit, when asked).
func _add_flash(node: SpellEffect, seconds: float, fade: bool, is_impact: bool, follow: Node2D = null) -> void:
	var now := GameClock.now()
	_flashes.append({"node": node, "from": now, "until": now + seconds, "fade": fade, "impact": is_impact,
			"follow": follow})
	if follow != null:
		node.global_position = _on_unit(follow)


# Where an effect on a unit goes: its foot, raised as high as it is drawn, so
# one on a flyer in the air (or a creature hopping) is on its body, not on the
# ground under it.
static func _on_unit(unit: Node2D) -> Vector2:
	var sprite: Variant = unit.get("sprite")
	var lift := (sprite as Node2D).position.y if sprite is Node2D else 0.0
	return unit.global_position + Vector2(0.0, lift)


## Effect nodes out of the pool now (for the debug overlay).
func effects_in_use() -> int:
	return _effects.in_use()


## Effect nodes waiting in the pool.
func effects_idle() -> int:
	return _effects.idle()


## Forgets every spell and takes all their effects out of the world.
func clear() -> void:
	for id: String in _spells.keys():
		remove(id)
	for entry in _scroll_spells:
		(entry["spell"] as SpellBase).clear()
	_scroll_spells.clear()
	for flashing in _flashes:
		_effects.release(flashing["node"])
	_flashes.clear()
	_impacts = 0


# Each frame: Wisdom's bonus, each spell's update, the scroll spells' time,
# mana coming in (and casting), and the timed effects fading or following.
func _process(delta: float) -> void:
	# Wisdom may reach Expert or Ultimate at any time (a level-up, the Witch Hut).
	give_level_bonus()
	for spell: SpellBase in _spells.values():
		spell.update(delta)
	for i in range(_scroll_spells.size() - 1, -1, -1):
		var scrolled: SpellBase = _scroll_spells[i]["spell"]
		if GameClock.now() >= float(_scroll_spells[i]["until"]):
			scrolled.clear()
			_scroll_spells.remove_at(i)
		else:
			scrolled.update(delta)
	var income := mana_per_second() * delta
	if mana_mode == "shared":
		_cast_from_shared_meter(income)
	else:
		_cast_from_own_meters(income)
	var now := GameClock.now()
	for i in range(_flashes.size() - 1, -1, -1):
		var flashing: Dictionary = _flashes[i]
		if now >= flashing["until"]:
			_effects.release(flashing["node"])
			if flashing["impact"]:
				_impacts -= 1
			_flashes.remove_at(i)
		else:
			if flashing["fade"]:
				flashing["node"].modulate.a = 1.0 - inverse_lerp(flashing["from"], flashing["until"], now)
			# On a unit: it moves with it. One gone or dead leaves it where it was.
			# Pooled units come back as others, so a dead one is let go for good.
			var follow: Variant = flashing["follow"]
			if follow == null:
				continue
			var gone: bool = not is_instance_valid(follow) or not (follow as Node2D).is_inside_tree()
			if gone or (follow.has_method("is_alive") and not follow.is_alive()):
				flashing["follow"] = null
				continue
			(flashing["node"] as Node2D).global_position = _on_unit(follow as Node2D)


# A left click on the map goes to the spells that take one (Dimension Door).
# Clicks on the windows and buttons never come here.
func _unhandled_input(event: InputEvent) -> void:
	if _hero == null or not event.is_action_pressed(CLICK_ACTION):
		return
	var spot := _hero.get_global_mouse_position()
	for spell: SpellBase in _spells.values():
		if spell.has_method("click") and spell.click(spot):
			get_viewport().set_input_as_handled()
			return


# Separate mode: each spell's own meter fills, and it casts when full.
func _cast_from_own_meters(income: float) -> void:
	for spell: SpellBase in _spells.values():
		var cost := spell.mana_cost()
		# The next cast fills while the last one is still working.
		spell.mana = minf(spell.mana + income, cost)
		if spell.mana >= cost and _may_cast(spell) and spell.cast():
			spell.mana -= cost


# The spell whose turn it is waits for the meter to hold its cost, so cheap
# spells can't starve dear ones. One that can't be cast now is passed over.
func _cast_from_shared_meter(income: float) -> void:
	if _spells.is_empty():
		return
	var spells: Array = _spells.values()
	var most := 0.0
	for spell: SpellBase in spells:
		most = maxf(most, spell.mana_cost())
	shared_mana = minf(shared_mana + income, most)
	for step in spells.size():
		var index := (_turn + step) % spells.size()
		var spell: SpellBase = spells[index]
		if not _may_cast(spell) or not (Settings.cast_when_full or spell.has_target()):
			continue
		var cost := spell.mana_cost()
		if shared_mana < cost:
			_turn = index
			return
		if spell.cast():
			shared_mana -= cost
			_turn = (index + 1) % spells.size()
			return


# Past the shortest gap, and unless casting when full, done with the last cast.
# A buff on the Hero's side always waits for its last cast to wear off.
func _may_cast(spell: SpellBase) -> bool:
	return GameClock.now() - spell.last_cast >= _min_gap \
			and (Settings.cast_when_full or not spell.is_busy()) and not spell.holds_back()


# The effects live next to the Hero, not under it. When the run is torn down
# their parent frees them, so only the idle ones are freed here.
# While the game is paused under a window nothing here runs, so a spell that
# changed the pointer (Dimension Door) gives it back first; it takes it again
# when play goes on.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_release_pointer()


# Spells that take a click (Dimension Door) give the pointer back.
func _release_pointer() -> void:
	for spell: SpellBase in _spells.values():
		if spell.has_method("click"):
			spell.clear()


# Gives the pointer back and frees the pool's waiting effects.
func _exit_tree() -> void:
	_release_pointer()
	_effects.clear()
