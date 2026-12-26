class_name SpellManager
extends Node
## The Hero's Spellbook: holds the spells, decides when they are cast and pools
## their effects.
##
## Mana comes in at the Hero's mana_regen. In "separate" mode every spell fills
## its own meter, the regeneration shared among the spells still filling
## (mana.split; a full spell waiting to be cast takes none). In "shared" mode
## there is one meter and the spells take turns, in the order they were learned.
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
	"effect": preload("res://scripts/spells/behaviors/effect.gd"),
	"chain": preload("res://scripts/spells/behaviors/chain.gd"),
	"ground": preload("res://scripts/spells/behaviors/ground.gd"),
	"teleport": preload("res://scripts/spells/behaviors/teleport.gd"),
	"guest": preload("res://scripts/spells/behaviors/guest.gd"),
	"town_portal": preload("res://scripts/spells/behaviors/town_portal.gd"),
	"strike": preload("res://scripts/spells/behaviors/strike.gd"),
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
## For the run log: the mana that came in at mana_regen this run, and what of it
## was lost on a meter already full, by spell id ("shared" for shared mode's meter).
var mana_in := 0.0
var mana_wasted: Dictionary = {}

## The Hero's creatures, for spells cast on them. Null without a run.
var allies: AllyManager
## Ends the run at once (Town Portal); set by the run, unset without one.
var leave_run: Callable
## Takes a click on the map before any spell does: click_first(spot) -> bool,
## true when it was used (Ultimate Scouting). Set by the run, unset without one.
var click_first: Callable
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
## Separate mode: each filling spell gets the regeneration / (spells filling ^
## this); 0 gives each the whole regeneration (mana.split).
var _split := 0.0
## Separate mode: spell id -> its mana cost last frame. A cost that changes (a
## Pegasus living or dying, a level, an artifact) keeps the meter's share, so
## the charge never steps back by itself; a dearer spell
## then fills slower.
var _costs_seen: Dictionary[String, float] = {}
## Whose turn it is in shared mode.
var _turn := 0
## Spells the Hero doesn't know, cast from Spell Scrolls, while what they left
## in the world plays out: {spell, until}.
var _scroll_spells: Array[Dictionary] = []
## Spell id -> the levels of Wisdom's bonus (the stat spell_level_bonus) it has
## had already, so each rises once per level of bonus, the ones learned later too.
var _bonus_given: Dictionary[String, int] = {}
## The spells a worn artifact casts -> the level the Hero has of them without it:
## 0 for one in the Spellbook only because of the artifact.
var _own_levels: Dictionary[String, int] = {}
## ArtifactManager.revision when those were last looked through.
var _artifacts_seen := -1


## Reads the mana and effect settings from balance.json for this Hero.
func setup(owner_hero: Hero) -> void:
	_hero = owner_hero
	var mana: Variant = JsonFile.load_field(BALANCE_PATH, "mana")
	if mana is Dictionary:
		_min_gap = mana.get("min_gap", 0.0)
		_split = float(mana.get("split", 0.0))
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
	# One still at work from a scroll would take the new one's buff off as it ends.
	var scrolled := _scroll_entry(id)
	if not scrolled.is_empty():
		(scrolled["spell"] as SpellBase).clear()
		_scroll_spells.erase(scrolled)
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
		var top := SpellBase.top_level(spell.data) if bonus >= ULTIMATE_BONUS else mini(BONUS_TOP, SpellBase.top_level(spell.data))
		# One an artifact raised keeps the bonus on the Hero's own level too.
		var own: int = _own_levels.get(id, 0)
		if own > 0:
			_own_levels[id] = maxi(mini(own + bonus - given, top), own)
		for i in bonus - given:
			if spell.level >= top or not spell.level_up():
				break


## A Spell Scroll read: casts one random spell of a spell level up to limit
## that has something to cast at, once, for no mana. A spell the Hero knows is
## cast as it is known; any other is cast at Basic and stays in the world for
## its duration and leave plus linger seconds, then is cleared. Never Town
## Portal (it would end the run), nor a spell that is never offered. Returns the spell's name, or "" when none
## could be cast.
func cast_from_scroll(limit: int, linger: float) -> String:
	var pool: Array[Dictionary] = []
	for data: Dictionary in SpellData.all():
		if data.get("status") == "enabled" and BEHAVIORS.has(data.get("behavior", "")) \
				and data["behavior"] != "town_portal" and int(data["spell_level"]) <= limit \
				and SpellData.is_offered(data):
			pool.append(data)
	return _cast_one_of(pool, linger)


## Casts one random spell of spell_ids that is enabled and offered and has something to
## cast at, once, for no mana, as a Spell Scroll does (a Faerie Dragon beside
## the Hero). odds: spell id to its weight in the draw, 1 when left out; all alike
## without it. Returns the spell's name, or "" when none could be cast.
func cast_free(spell_ids: Array, linger: float, odds: Dictionary = {}) -> String:
	var pool: Array[Dictionary] = []
	for data: Dictionary in SpellData.all():
		if data["id"] in spell_ids and data.get("status") == "enabled" and SpellData.is_offered(data) \
				and BEHAVIORS.has(data.get("behavior", "")):
			pool.append(data)
	return _cast_one_of(pool, linger, 1, odds)


## Casts one random enabled spell of a school that the Hero doesn't know (any of
## the school when they know them all) and that has something to cast at, once,
## for no mana, at level (1 Basic to 3 Expert) when it isn't known: a Tome.
## Never Town Portal, nor a spell that is never offered. Returns the spell's name, or "" when none could be cast.
func cast_school(school: String, level: int, linger: float) -> String:
	var unknown: Array[Dictionary] = []
	var known: Array[Dictionary] = []
	for data: Dictionary in SpellData.all():
		if data.get("school") == school and data.get("status") == "enabled" \
				and BEHAVIORS.has(data.get("behavior", "")) and data["behavior"] != "town_portal" \
				and SpellData.is_offered(data):
			(known if _spells.has(data["id"]) else unknown).append(data)
	var cast := _cast_one_of(unknown, linger, level)
	return cast if not cast.is_empty() else _cast_one_of(known, linger, level)


# Casts the first spell of pool, tried in random order, that has something to
# cast at; one the Hero doesn't know at level, never past Expert. One still in
# the world from an earlier cast is cast again rather than twice over, so the
# first can't take off what the second gave. odds as in cast_free. Returns its
# name, or "".
func _cast_one_of(pool: Array[Dictionary], linger: float, level := 1, odds: Dictionary = {}) -> String:
	while not pool.is_empty():
		var at := Rng.randi_range(0, pool.size() - 1) if odds.is_empty() else -1
		if at < 0:
			var drawn: Variant = Rng.pick_weighted(range(pool.size()),
					pool.map(func(each: Dictionary) -> float: return float(odds.get(each["id"], 1.0))))
			if drawn == null:
				return ""
			at = drawn
		var data: Dictionary = pool.pop_at(at)
		var known: SpellBase = _spells.get(data["id"])
		var spell: SpellBase = known
		var again: Dictionary = {}
		var level_before := 0
		if spell == null:
			again = _scroll_entry(data["id"])
			if again.is_empty():
				spell = BEHAVIORS[data["behavior"]].new()
				spell.setup(data, self, _hero)
			else:
				spell = again["spell"]
				level_before = spell.level
			spell.level = clampi(level, 1, mini(Ultimate.BASE_LEVELS, int(data.get("max_level", 1))))
		if not spell.has_target() or not spell.fire():
			if not again.is_empty():
				spell.level = level_before
			elif known == null:
				spell.clear()
			continue
		if known == null:
			var until := GameClock.now() + maxf(spell.stat("duration"), 0.0) + maxf(spell.stat("leave"), 0.0) + linger
			if again.is_empty():
				_scroll_spells.append({"spell": spell, "until": until})
			else:
				again["until"] = maxf(float(again["until"]), until)
		return String(data["name"])
	return ""


# The entry in _scroll_spells of a spell, {} when none of it is in the world.
func _scroll_entry(id: String) -> Dictionary:
	for entry in _scroll_spells:
		if (entry["spell"] as SpellBase).id == id:
			return entry
	return {}


## Spells cast from Spell Scrolls still in the world.
func scroll_spells() -> int:
	return _scroll_spells.size()


## False if the spell isn't known or is already at its highest level. A level of
## one a worn artifact casts is the Hero's own, and stays without the artifact.
func level_up(id: String) -> bool:
	if not _spells.has(id) or not _spells[id].level_up():
		return false
	if _own_levels.has(id):
		_own_levels[id] += 1
	return true


## Forgets a spell, clearing what it has in the world. False if not known.
func remove(id: String) -> bool:
	if not _spells.has(id):
		return false
	_spells[id].clear()
	_spells.erase(id)
	_bonus_given.erase(id)
	_costs_seen.erase(id)
	_own_levels.erase(id)
	return true


## A known spell, or null.
func get_spell(id: String) -> SpellBase:
	return _spells.get(id)


## The ids of the known spells, in the order learned.
func ids() -> Array:
	return _spells.keys()


## The spells helping the Hero and their creatures now, as {id, name, left}
## (left: the seconds they still last): those known, then those cast from
## scrolls and Tomes.
func helping() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var spells: Array = _spells.values()
	for scrolled in _scroll_spells:
		spells.append(scrolled["spell"])
	for spell: SpellBase in spells:
		var left := spell.time_left()
		if left > 0.0:
			result.append({"id": spell.id, "name": spell.data["name"], "left": left})
	return result


## How many spells the Hero learned: those a worn artifact casts take no room
## in the Spellbook (progression.json spell_cap).
func learned_count() -> int:
	return _spells.size() - _own_levels.values().count(0)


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


## Takes mana gathered towards the next casts away (an enemy Wraith).
func drain_mana(amount: float) -> void:
	for spell: SpellBase in _spells.values():
		spell.mana = maxf(spell.mana - amount, 0.0)
	shared_mana = maxf(shared_mana - amount, 0.0)


## Ends every helpful spell still working on the Hero and their stacks (an
## enemy Serpent Fly's blow). Returns how many it ended.
func dispel() -> int:
	var ended := 0
	for spell: SpellBase in _spells.values():
		if spell.dispel():
			ended += 1
	for entry in _scroll_spells:
		if (entry["spell"] as SpellBase).dispel():
			ended += 1
	return ended


## Every spell is ready to be cast at once, also one an artifact put on just now
## brings (a run's first Day starts before the first frame).
func fill_mana() -> void:
	_keep_artifact_spells()
	var most := 0.0
	for spell: SpellBase in _spells.values():
		spell.mana = spell.mana_cost()
		most = maxf(most, spell.mana_cost())
	shared_mana = most


## What every spell's mana cost is multiplied by, from balance.json: mana's
## cost_mult, and Impossible+'s plus.spell_cost_mult from plus.spell_cost_from.
static func cost_mult() -> float:
	var mana: Variant = JsonFile.cached_field(BALANCE_PATH, "mana")
	var plus := Settings.plus_value("spell_cost_mult", 1.0) if Settings.plus_rule("spell_cost_from") else 1.0
	return (float(mana.get("cost_mult", 1.0)) if mana is Dictionary else 1.0) * plus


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
## the effect, or null. follow: the unit it stays on as that unit moves. fade:
## above 0 it fades out over that many seconds instead of playing once through.
func impact(art_id: String, position: Vector2, follow: Node2D = null, fade := 0.0) -> SpellEffect:
	if _impacts >= _impacts_max or not AssetDB.has_texture(art_id):
		return null
	var node := take_effect(art_id, position, Vector2.ZERO)
	node.scale_by(AssetDB.unit_scale("creature/"))
	# Art anchored at its bottom stands on the ground.
	if node.stands_on_ground():
		node.lift(0.0)
	_add_flash(node, fade if fade > 0.0 else node.play_once(), fade > 0.0, true, follow)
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
	_own_levels.clear()
	_artifacts_seen = -1
	for entry in _scroll_spells:
		(entry["spell"] as SpellBase).clear()
	_scroll_spells.clear()
	for flashing in _flashes:
		_effects.release(flashing["node"])
	_flashes.clear()
	_impacts = 0


# A spell a worn artifact casts (Titan's Thunder, Ironfist of the Ogre) is in
# the Spellbook while the artifact is worn, at the level the artifact gives with
# Wisdom's on top, and leaves with it. One the Hero knows is at that level
# meanwhile too, unless their own is higher.
func _keep_artifact_spells() -> void:
	if _hero == null or _hero.artifacts == null or _hero.artifacts.revision == _artifacts_seen:
		return
	_artifacts_seen = _hero.artifacts.revision
	var cast := _hero.artifacts.cast_spells()
	# So the Hero's own levels hold all of Wisdom's before they are noted.
	give_level_bonus()
	for id: String in _own_levels.keys():
		if id in cast:
			continue
		if _own_levels[id] <= 0:
			remove(id)
			continue
		var spell: SpellBase = _spells[id]
		if spell.level > _own_levels[id]:
			# What the higher level left on (a Haste that never ends) goes with it.
			spell.dispel()
			spell.level = _own_levels[id]
		_own_levels.erase(id)
	for id: String in cast:
		if _own_levels.has(id):
			continue
		var own := _spells[id].level if _spells.has(id) else 0
		if own <= 0 and not acquire(id):
			continue
		var spell: SpellBase = _spells[id]
		# The artifact's level, then Wisdom's on top, whichever came first.
		spell.level = mini(cast[id], SpellBase.top_level(spell.data))
		_bonus_given.erase(id)
		give_level_bonus()
		spell.level = maxi(spell.level, own)
		_own_levels[id] = own


# Each frame: the artifacts' spells, Wisdom's bonus, each spell's update, the scroll spells' time,
# mana coming in (and casting), and the timed effects fading or following.
func _process(delta: float) -> void:
	_keep_artifact_spells()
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
	mana_in += income
	if mana_mode == "shared":
		_cast_from_shared_meter(income)
	else:
		_cast_from_own_meters(income)
	update_effects()


## Moves the effects shown for a time on, fades them and takes away those done:
## every frame in a run, and by the editors' films, which cast by hand.
func update_effects() -> void:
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


# Counts mana that came in over a full meter as lost (mana_wasted).
func _waste(id: String, over: float) -> void:
	if over > 0.0:
		mana_wasted[id] = float(mana_wasted.get(id, 0.0)) + over


# A left click on the map goes to the thing under it (Ultimate Scouting), else
# to the spells that take one (Dimension Door).
# Clicks on the windows and buttons never come here.
func _unhandled_input(event: InputEvent) -> void:
	if _hero == null or not event.is_action_pressed(CLICK_ACTION):
		return
	var spot := _hero.get_global_mouse_position()
	if click_first.is_valid() and click_first.call(spot):
		get_viewport().set_input_as_handled()
		return
	for spell: SpellBase in _spells.values():
		if spell.has_method("click") and spell.click(spot):
			get_viewport().set_input_as_handled()
			return


# Separate mode: each spell's own meter fills, and it casts when full. The
# income is shared among the spells still filling (filling_share()); with every
# meter full it is lost, in equal parts.
func _cast_from_own_meters(income: float) -> void:
	var filling := filling_count()
	var share := income * _share_of(filling)
	for spell: SpellBase in _spells.values():
		var cost := spell.mana_cost()
		var seen: float = _costs_seen.get(spell.id, cost)
		if seen > 0.0 and not is_equal_approx(seen, cost):
			spell.mana *= cost / seen
		_costs_seen[spell.id] = cost
		if spell.mana >= cost:
			if filling == 0:
				_waste(spell.id, income / _spells.size())
		else:
			_waste(spell.id, spell.mana + share - cost)
			# The next cast fills while the last one is still working.
			spell.mana = minf(spell.mana + share, cost)
		if spell.mana >= cost and _may_cast(spell) and (Settings.cast_when_full or spell.has_target()) \
				and spell.cast():
			spell.mana -= cost


## Separate mode: the spells whose meter isn't full yet.
func filling_count() -> int:
	var filling := 0
	for spell: SpellBase in _spells.values():
		if spell.mana < spell.mana_cost():
			filling += 1
	return filling


## Separate mode: the share of the regeneration each filling spell gets now
## (1 / filling ^ mana.split; 1 with one or none filling).
func filling_share() -> float:
	return _share_of(filling_count())


# filling_share() with that many filling.
func _share_of(filling: int) -> float:
	return 1.0 / pow(float(filling), _split) if filling > 1 else 1.0


# The spell whose turn it is waits for the meter to hold its cost, so cheap
# spells can't starve dear ones. One that can't be cast now is passed over.
func _cast_from_shared_meter(income: float) -> void:
	if _spells.is_empty():
		return
	var spells: Array = _spells.values()
	var most := 0.0
	for spell: SpellBase in spells:
		most = maxf(most, spell.mana_cost())
	_waste("shared", shared_mana + income - most)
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


# Past the shortest gap (none for an Ultimate magic school's spells), and
# unless casting when full, done with the last cast. A buff on the Hero's side
# always waits for its last cast to wear off, and an Elemental spell for its turn.
func _may_cast(spell: SpellBase) -> bool:
	var gap := _min_gap * (_hero.stats.get_stat("cast_gap_mult", spell.filter()) if _hero != null and _hero.stats != null else 1.0)
	return GameClock.now() - spell.last_cast >= gap \
			and (Settings.cast_when_full or not spell.is_busy()) \
			and not spell.holds_back() and not spell.yields()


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
