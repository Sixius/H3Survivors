class_name Hero
extends Node2D
## The player. Moves with the movement actions; no physics body.

const BALANCE_PATH := "res://data/balance.json"
const RESIST_SOUND := "sfx/magic_resist"
## Stops shorter than this, in seconds (a frame or two), still count as riding on.
const MOVING_GAP := 0.1

var hero_id := ""
## The ground ridden over; null where there is none, as in some tests.
var map: WorldMap
## The Hero's own Town, whose creatures can fight for them.
var town := ""
var stats := StatBlock.new()
var hp := 0.0
## Unit vector of the last movement, for spells aimed where the Hero faces.
var facing := Vector2.RIGHT
var spellbook := SpellManager.new()
var skills := SkillManager.new()
var artifacts := ArtifactManager.new()
## Ids of the Blacksmith's war machines brought into this run (WarMachines.equip).
var war_machines: Array[String] = []
## Class id, for the odds in classes.json.
var hero_class := ""
## The Secondary Hero's id (Ultimate Heroes), or "" without one.
var secondary_id := ""
## Takes no damage while on (debug).
var invulnerable := false
## Keeps the Hit Points bar hidden whatever Settings.hero_hp_bar says (the
## Victory and Defeat moments).
var hp_bar_hidden := false
## Navigation's wind, 0 to 1: how much of momentum_max riding on has built up.
var wind := 0.0
## After a blow nothing else gets through until then, on GameClock.
var _safe_until := 0.0
var _grace := 0.0
## The Hit Points bar under the rider (Settings.hero_hp_bar).
var hp_bar: WorldBar
## When the moat next hurts the Hero; negative while out of it.
var _moat_hit_at := -1.0
## Which way the Hero last moved, for telling a turn back.
var _heading := Vector2.ZERO
## When, on GameClock, the Hero last moved.
var _moved_at := 0.0
## When the Hero set off this time; see moving_for().
var _moving_since := 0.0
var _navigation: Dictionary = {}
## enemy_behavior.shove in balance.json, with hero_clearance and fly_height added.
var _shove: Dictionary = {}
## enemy_behavior.collision in balance.json, with hero_clearance and fly_height
## added; {} for none.
var _collision: Dictionary = {}
## Seconds until enemies pressing on the Hero next hurt them.
var _collision_wait := 0.0
## No damage at all until then, on GameClock (the Sanctuary); _safe_until also
## holds a blow's short grace.
var _shielded_until := 0.0

signal defeated
## A hit slid off (Resistance).
signal resisted
## A blow or shot was thrown back by Ultimate Shield or Air Shield.
signal reflected
## A hit took Hit Points. source: "contact/<creature>", "shot/<creature>",
## "collision/<creature>" (one signal for each creature pressing), "moat",
## "mine", "collision" when no creature is named, or "" when unknown. <creature>
## is Creature.log_name(): its id, and its kind when it has one.
signal hurt(amount: float, source: String)
## heal gave Hit Points back. source: "spell/<id>" or "creature/<id>" (one of
## the Hero's creatures). Regeneration sends none: it comes every frame.
signal healed(amount: float, source: String)

@onready var sprite: UnitSprite = $UnitSprite


func _ready() -> void:
	add_child(spellbook)
	add_child(WindTrail.new(self))


## Call after the Hero is in the tree. data is an entry from heroes.json;
## secondary the Secondary Hero's (Ultimate Heroes, SecondaryHero), or {}.
func setup(data: Dictionary, secondary: Dictionary = {}) -> void:
	hero_id = data["id"]
	secondary_id = String(secondary.get("id", ""))
	town = data["town"]
	hero_class = data["class"]
	var both := SecondaryHero.combined(data, secondary)
	# The Town's Ultimate Upgrades are the Hero's own from the start.
	var primary: Dictionary = both["primary_skills"]
	var upgrades := UltimateUpgrades.bonus(town)
	for skill: String in upgrades:
		primary[skill] = int(primary.get(skill, 0)) + int(upgrades[skill])
	stats.set_primary_skills(primary)
	artifacts.setup(stats)
	skills.setup(stats)
	if data.get("specialty") != null:
		skills.set_specialty(data["specialty"])
	if secondary.get("specialty") is Dictionary:
		skills.set_secondary_specialty(secondary["specialty"])
	for entry: Dictionary in both["starting_skills"]:
		skills.acquire(entry["id"])
		for i in int(entry["level"]) - 1:
			skills.level_up(entry["id"])
	# A war machine specialty (Torosar's Ballista) brings its skill too.
	for machine: String in skills.specialty_war_machines():
		var machine_skill: String = WarMachines.find(machine).get("skill", "")
		if not machine_skill.is_empty():
			skills.acquire(machine_skill)
	hp = max_hp()
	_safe_until = 0.0
	_shielded_until = 0.0
	_collision_wait = 0.0
	wind = 0.0
	_heading = Vector2.ZERO
	var skill_rules: Variant = JsonFile.load_field(BALANCE_PATH, "skills")
	_navigation = skill_rules["navigation"] if skill_rules is Dictionary else {}
	var behavior: Variant = JsonFile.load_field(BALANCE_PATH, "enemy_behavior")
	_shove = behavior.get("shove", {}) if behavior is Dictionary else {}
	if not _shove.is_empty():
		_shove = _shove.duplicate()
		_shove["clearance"] = float(behavior["hero_clearance"])
		_shove["fly_height"] = float(behavior.get("fly_height", 0.0))
	_collision = behavior.get("collision", {}) if behavior is Dictionary else {}
	if not _collision.is_empty():
		_collision = _collision.duplicate()
		_collision["clearance"] = float(behavior["hero_clearance"])
		_collision["fly_height"] = float(behavior.get("fly_height", 0.0))
	var hit: Variant = JsonFile.load_field("res://data/feel.json", "hero_hit")
	_grace = hit["invulnerable_seconds"] if hit is Dictionary else 0.0
	sprite.setup("hero/" + hero_id)
	if hp_bar == null:
		hp_bar = WorldBar.new("hero")
		hp_bar.position = Vector2(0.0, float(JsonFile.feel("world_bars")["hero"]["below"]))
		add_child(hp_bar)
	_show_hp_bar()
	spellbook.clear()
	spellbook.setup(self)
	for spell: String in both["spells"]:
		spellbook.acquire(spell)


## The most Hit Points the Hero can have now.
func max_hp() -> float:
	return stats.get_stat("max_hp")


## True until Hit Points run out.
func is_alive() -> bool:
	return hp > 0.0


## The box round the Hero's drawn body (its idle art, the shadow left out)
## standing at a point: any part of it touches map places.
func body_box(at: Vector2 = position) -> Rect2:
	var box := sprite.solid_box()
	return Rect2(at + box.position, box.size)


## Resistance's roll: true when what is aimed at the Hero slides off. Hits ask
## here, and so should enemy curses and slows once there are any.
func resists() -> bool:
	var chance := stats.get_stat("resist_chance")
	if chance <= 0.0 or Rng.randf() >= chance:
		return false
	resisted.emit()
	AudioDB.play_sfx(RESIST_SOUND)
	return true


## Gives back up to amount Hit Points, never past the most. Returns how many
## came back. source: what healed, for healed.
func heal(amount: float, source: String) -> float:
	assert(is_finite(amount), "Hero: healing of %s from %s" % [amount, source])
	if not is_alive():
		return 0.0
	var gained := clampf(amount, 0.0, max_hp() - hp)
	if gained > 0.0:
		hp += gained
		healed.emit(gained, source)
	return gained


## Takes no damage until then, on GameClock (the Sanctuary). A later time
## already set is kept.
func shield_until(time: float) -> void:
	_safe_until = maxf(_safe_until, time)
	_shielded_until = maxf(_shielded_until, time)


## Defense lowers the damage. defeated is sent once, when Hit Points run out.
## contact: dealt by a creature touching the Hero, which leaves them briefly
## invulnerable. shot: an enemy's projectile. Shield cuts the first, Air Shield
## the second. A resisted hit counts for nothing. source: what dealt it, for hurt.
## attacker: the creature that dealt it, if any; Ultimate Shield and Air Shield
## may throw a blow or a shot back at it (contact_reflect_chance,
## shot_reflect_chance), and the Hero then takes nothing.
func take_damage(amount: float, contact := false, shot := false, source := "", attacker: Creature = null) -> void:
	# Debug builds only: a NaN or negative blow is a bug in what dealt it.
	assert(is_finite(amount) and amount >= 0.0, "Hero: a blow of %s from %s" % [amount, source])
	if invulnerable or not is_alive() or GameClock.now() < _safe_until:
		return
	if resists():
		return
	var reflect := stats.get_stat("contact_reflect_chance") if contact else \
			(stats.get_stat("shot_reflect_chance") if shot else 0.0)
	if reflect > 0.0 and attacker != null and Rng.randf() < reflect:
		if contact:
			_safe_until = GameClock.now() + _grace
		if attacker.is_alive():
			DamageTally.add("spell/shield" if contact else "spell/air_shield", attacker, amount)
			attacker.take_damage(amount)
		reflected.emit()
		return
	wind = 0.0
	if contact:
		_safe_until = GameClock.now() + _grace
	var taken := maxf(amount * (1.0 - stats.get_stat("damage_reduction")), 0.0)
	if contact:
		taken *= 1.0 - stats.get_stat("contact_damage_reduction")
	elif shot:
		taken *= 1.0 - stats.get_stat("shot_damage_reduction")
	hp = maxf(hp - taken, 0.0)
	sprite.play("hit")
	AudioDB.play_sfx("sfx/hero_hit")
	Events.hero_damaged.emit(taken)
	hurt.emit(taken, source)
	if not is_alive():
		defeated.emit()


# Each frame: rides by the movement keys (faster with Navigation's wind, slower
# shoving through enemies, wading the moat or crossing rough ground), stays out
# of walls and inside the map, takes moat and collision damage, and regenerates.
func _process(delta: float) -> void:
	var velocity := Input.get_vector("move_left", "move_right", "move_up", "move_down") \
			* stats.get_stat("move_speed") * (1.0 + wind * stats.get_stat("momentum_max"))
	if not velocity.is_zero_approx():
		facing = velocity.normalized()
		velocity *= shove_factor(facing)
	var ground := map.siege_ground if map != null else null
	if ground != null and ground.is_moat(position):
		velocity *= float(ground.rules["moat_speed"])
	elif map != null:
		velocity *= map.speed_factor(position, stats.get_stat("scenery_cut"))
	var next := position + velocity * delta
	if ground != null:
		next = ground.slide(position, next)
	if map != null:
		next = map.clamp_to_edge(next)
	# Pressing into a wall is standing still.
	sprite.update_motion(velocity if not next.is_equal_approx(position) else Vector2.ZERO)
	update_wind(next - position, delta)
	if not next.is_equal_approx(position):
		if still_for() > MOVING_GAP:
			_moving_since = GameClock.now()
		_moved_at = GameClock.now()
	position = next
	if ground != null:
		_wade(ground)
	_collide(delta)
	if is_alive():
		hp = minf(hp + stats.get_stat("hp_regen") * delta, max_hp())
	_show_hp_bar()


# Shows or hides the bar under the Hero and fills it to the Hit Points left.
func _show_hp_bar() -> void:
	if hp_bar == null:
		return
	hp_bar.visible = Settings.hero_hp_bar and is_alive() and not hp_bar_hidden
	if hp_bar.visible:
		hp_bar.fraction = hp / maxf(max_hp(), 1.0)


## Seconds since the Hero last moved.
func still_for() -> float:
	return GameClock.now() - _moved_at


## Seconds the Hero has been riding without stopping; 0 while standing.
func moving_for() -> float:
	return GameClock.now() - _moving_since if still_for() <= MOVING_GAP else 0.0


## What collision damage is multiplied by on the difficulty chosen: its share in
## rules.by_difficulty (0 where it has none), and per_plus more for each
## Impossible+ tier.
static func collision_factor(rules: Dictionary) -> float:
	return float(rules.get("by_difficulty", {}).get(Settings.difficulty, 0.0)) \
			+ float(rules.get("per_plus", 0.0)) * Settings.plus_tier()


## The enemies pressing on the Hero now: those within margin pixels of the edge
## of the space round the Hero, the nearest first, at most most of them. The
## blind, the frozen and the berserk don't press.
func pressing(margin: float, most: int) -> Array[Creature]:
	var edge := float(_collision.get("clearance", 0.0)) + margin
	var lift_most := float(_collision.get("fly_height", 0.0))
	var found: Array[Creature] = []
	if Tactics.frozen():
		return found
	for creature in SpatialGrid.in_radius(position, edge + lift_most + SpatialGrid.max_radius()):
		var lift := lift_most if creature.airborne else 0.0
		if creature.is_alive() and creature.behavior != null and not creature.is_blind() and not creature.is_berserk() \
				and position.distance_to(creature.position) - creature.radius - lift <= edge:
			found.append(creature)
	if found.size() > most:
		found.sort_custom(func(a: Creature, b: Creature) -> bool:
			return position.distance_squared_to(a.position) < position.distance_squared_to(b.position))
		found.resize(most)
	return found


# Collision damage: every tick the enemies pressing on the
# Hero each do share of one of their blows, times the difficulty's factor. It
# is apart from their blows: it leaves no moment of invulnerability and that
# moment doesn't stop it. Options' Collision damage switches it off.
func _collide(delta: float) -> void:
	if _collision.is_empty() or not Settings.collision_damage or not is_alive():
		return
	_collision_wait -= delta
	if _collision_wait > 0.0:
		return
	_collision_wait = float(_collision["tick"])
	var factor := collision_factor(_collision)
	if factor <= 0.0:
		return
	var total := 0.0
	var by := {}
	for creature in pressing(float(_collision["margin"]), int(_collision["most"])):
		var dealt := creature.damage_dealt()
		total += dealt
		by[creature.log_name()] = float(by.get(creature.log_name(), 0.0)) + dealt
	if total > 0.0:
		take_collision(total * float(_collision["share"]) * factor, by)


## Damage from enemies pressing on the Hero: Defense and Shield lower it as they
## do a blow, the Sanctuary stops it, a blow's moment of invulnerability does
## not. No sound and no wince: it comes too often. by: creature (log_name) ->
## its part of the damage, to tell who it came from; empty for none named.
func take_collision(amount: float, by := {}) -> void:
	if invulnerable or not is_alive() or GameClock.now() < _shielded_until:
		return
	var taken := maxf(amount * (1.0 - stats.get_stat("damage_reduction")), 0.0) \
			* (1.0 - stats.get_stat("contact_damage_reduction"))
	if taken <= 0.0:
		return
	hp = maxf(hp - taken, 0.0)
	Events.hero_damaged.emit(taken)
	var whole := 0.0
	for part: float in by.values():
		whole += part
	if whole <= 0.0:
		hurt.emit(taken, "collision")
	else:
		for creature: String in by:
			hurt.emit(taken * float(by[creature]) / whole, "collision/" + creature)
	if not is_alive():
		defeated.emit()


## Riding into enemies held at the edge of the space round the Hero shoves them
## aside, which is slower: the share of speed kept riding that way, 1 when free.
func shove_factor(direction: Vector2) -> float:
	if _shove.is_empty():
		return 1.0
	var edge := float(_shove["clearance"]) + float(_shove["margin"])
	var pressed := 0
	for creature in SpatialGrid.in_radius(position, edge + float(_shove["fly_height"]) + SpatialGrid.max_radius()):
		var to := creature.position - position
		var lift := float(_shove["fly_height"]) if creature.airborne else 0.0
		if to.length() - creature.radius - lift <= edge and to.normalized().dot(direction) >= float(_shove["cone"]):
			pressed += 1
	return 1.0 - minf(pressed * float(_shove["slow_per_creature"]), float(_shove["max_slow"]))


## Navigation: riding on fills the wind over momentum_seconds; standing still
## lets it out over drain_seconds, and turning back empties it at once.
func update_wind(moved: Vector2, delta: float) -> void:
	if stats.get_stat("momentum_max") <= 0.0 or _navigation.is_empty():
		wind = 0.0
		return
	if moved.is_zero_approx():
		wind = maxf(wind - delta / float(_navigation["drain_seconds"]), 0.0)
		return
	var way := moved.normalized()
	if _heading != Vector2.ZERO \
			and absf(rad_to_deg(_heading.angle_to(way))) >= float(_navigation["turn_back_degrees"]):
		wind = 0.0
	else:
		wind = minf(wind + delta / float(_navigation["momentum_seconds"]), 1.0)
	_heading = way


# The moat hurts steadily, starting a tick after stepping in.
func _wade(ground: SiegeGround) -> void:
	if not ground.is_moat(position):
		_moat_hit_at = -1.0
		return
	var tick := float(ground.rules["moat_tick"])
	if _moat_hit_at < 0.0:
		_moat_hit_at = GameClock.now() + tick
	elif GameClock.now() >= _moat_hit_at:
		_moat_hit_at += tick
		take_damage(float(ground.rules["moat_damage"]), false, false, "moat")
