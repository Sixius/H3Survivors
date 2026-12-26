class_name Hero
extends Node2D
## The player. Moves with the movement actions; no physics body.

const BALANCE_PATH := "res://data/balance.json"
const RESIST_SOUND := "sfx/magic_resist"
## Stops shorter than this, in seconds (a frame or two), still count as riding on.
const MOVING_GAP := 0.1
## The attack of a blow the Hero's Defense doesn't answer (siege towers, the
## moat, mines, enemy spells): take_damage() then skips the Defense rule.
const NO_ATTACK := -1.0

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
## What enemy creatures' abilities have left on the Hero (Disease, Curse, ...).
var effects := HeroEffects.new()
var skills := SkillManager.new()
var artifacts := ArtifactManager.new()
## Ids of the Blacksmith's war machines brought into this run (WarMachines.equip).
var war_machines: Array[String] = []
## Those of war_machines bought at a Weaponsmith, in the second slot: a
## Blacksmith still sells the first of each beside them.
var second_war_machines: Array[String] = []
## () -> Vector2: how far the player has moved the camera off by looking round
## with the minimap (Minimap.look_offset). Unset: not at all.
var look_offset := Callable()
## Class id, for the odds in classes.json.
var hero_class := ""
## The Secondary Hero's id (Ultimate Heroes), or "" without one.
var secondary_id := ""
## Takes no damage while on (debug).
var invulnerable := false
## Keeps the Hit Points bar hidden whatever Settings.hero_hp_bar says (the
## Victory and Defeat moments).
var hp_bar_hidden := false
## Camera shake's part of the camera's offset (FeelEffects sets it); the Hero
## adds what keeps the view on whole pixels.
var camera_shake := Vector2.ZERO
## Navigation's wind, 0 to 1: how much of momentum_max riding on has built up.
var wind := 0.0
## The share of speed kept from the enemies touching the Hero this frame
## (molasses()), 1 while standing still or riding free, for the run log.
var shove_now := 1.0
## The share of speed enemies take this frame, molasses and their abilities'
## slowing together, at most slow_limit(); 0 while standing still.
var slow_now := 0.0
## After a blow nothing else gets through until then, on GameClock.
var _safe_until := 0.0
## Ultimate First Aid: what is left to heal of the last blows, {"rate": Hit Points
## a second, "until": by GameClock}, strongest first; only the first one heals.
var _mends: Array[Dictionary] = []
var _grace := 0.0
## The same for Ultimate Armorer, which gives it back where the difficulty takes it away.
var _armorer_grace := 0.0
## Seconds of the same safety after an enemy's shot (hero_hit.shot_invulnerable_seconds).
var _shot_grace := 0.0
## Ultimate Scholar's "Choose randomly for me" was ticked: chance chooses for the
## rest of the run.
var study_by_chance := false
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
## enemy_behavior.shove in balance.json, with hero_clearance and _press_lift() added.
var _shove: Dictionary = {}
## enemy_behavior.collision in balance.json, with hero_clearance and
## _press_lift() added; {} for none.
var _collision: Dictionary = {}
## body_middle() and the frame it was worked out in.
var _middle := 0.0
var _middle_frame := -1
## Seconds until enemies pressing on the Hero next hurt them.
var _collision_wait := 0.0
## hero_defense in balance.json: the Hero's Defense against a creature's Attack.
var _defense_rule: Dictionary = {}
## enemy_behavior.hero_slow_limit: difficulty -> the most enemies slow the Hero.
var _slow_limits: Dictionary = {}
## No damage at all until then, on GameClock (the Sanctuary); _safe_until also
## holds a blow's short grace.
var _shielded_until := 0.0
## What made the Hero safe until _shielded_until (shield_until's why), for
## HurtTally.
var _shielded_by := ""
## Ultimate Shield: blows from creatures touching the Hero that still do nothing, until that time.
var _blocks_left := 0
var _blocks_until := 0.0

signal defeated
## A hit slid off (Resistance).
signal resisted
## Defense, Armorer, artifacts and spells stopped amount of a blow or shot that
## would have done whole without them.
signal blocked(amount: float, whole: float)
## A hit took Hit Points. source: "contact/<creature>", "shot/<creature>",
## "collision/<creature>" (one signal for each creature pressing), "moat",
## "mine", "collision" when no creature is named, or "" when unknown. <creature>
## is Creature.log_name(): its id, and its kind when it has one.
signal hurt(amount: float, source: String)
## A creature's blow or shot got through to the Hero (Counterstrike answers it).
signal struck(attacker: Creature)
## heal gave Hit Points back. source: "spell/<id>", "necromancy" or "creature/<id>" (one of
## the Hero's creatures). Regeneration sends none: it comes every frame.
signal healed(amount: float, source: String)

@onready var sprite: UnitSprite = $UnitSprite
@onready var _camera := get_node_or_null("Camera2D") as Camera2D


func _ready() -> void:
	add_child(spellbook)
	add_child(WindTrail.new(self))


## The primary skills a run starts with, before artifacts: those the Hero (and a
## Secondary Hero) brings, the Town's Ultimate Upgrades, and the points of its
## special buildings (the Hall of Valhalla).
static func own_primary(brought: Dictionary, town_id: String) -> Dictionary:
	var primary := brought.duplicate()
	for more: Dictionary in [UltimateUpgrades.bonus(town_id), TownSpecials.primary(town_id)]:
		for skill: String in more:
			primary[skill] = int(primary.get(skill, 0)) + int(more[skill])
	return primary


## The primary skills the Hero screen shows on Day 1, for New Game: own_primary
## with the artifacts of the Town's chosen preset worn, as Run puts them on.
static func primary_at_start(data: Dictionary, secondary: Dictionary = {}) -> Dictionary:
	var town_id: String = data["town"]
	var start := StatBlock.new()
	start.set_primary_skills(own_primary(SecondaryHero.combined(data, secondary)["primary_skills"], town_id))
	var worn := ArtifactManager.new()
	worn.setup(start)
	worn.wear(SaveData.artifact_preset(town_id, SaveData.chosen_artifact_preset(town_id)))
	return start.primary_skills()


## Call after the Hero is in the tree. data is an entry from heroes.json;
## secondary the Secondary Hero's (Ultimate Heroes, SecondaryHero), or {}.
func setup(data: Dictionary, secondary: Dictionary = {}) -> void:
	hero_id = data["id"]
	secondary_id = String(secondary.get("id", ""))
	town = data["town"]
	hero_class = data["class"]
	var both := SecondaryHero.combined(data, secondary)
	stats.set_primary_skills(own_primary(both["primary_skills"], town))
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
	effects.setup(self)
	hp = max_hp()
	study_by_chance = false
	_safe_until = 0.0
	_shielded_until = 0.0
	_shielded_by = ""
	_collision_wait = 0.0
	wind = 0.0
	_heading = Vector2.ZERO
	var skill_rules: Variant = JsonFile.load_field(BALANCE_PATH, "skills")
	_navigation = skill_rules["navigation"] if skill_rules is Dictionary else {}
	var defense_rule: Variant = JsonFile.load_field(BALANCE_PATH, "hero_defense")
	_defense_rule = defense_rule if defense_rule is Dictionary else {}
	var behavior: Variant = JsonFile.load_field(BALANCE_PATH, "enemy_behavior")
	_slow_limits = behavior.get("hero_slow_limit", {}) if behavior is Dictionary else {}
	_shove = behavior.get("shove", {}) if behavior is Dictionary else {}
	if not _shove.is_empty():
		_shove = _shove.duplicate()
		_shove["clearance"] = float(behavior["hero_clearance"])
		_shove["fly_height"] = _press_lift(behavior)
	_collision = behavior.get("collision", {}) if behavior is Dictionary else {}
	if not _collision.is_empty():
		_collision = _collision.duplicate()
		_collision["clearance"] = float(behavior["hero_clearance"])
		_collision["fly_height"] = _press_lift(behavior)
	var hit: Variant = JsonFile.load_field("res://data/feel.json", "hero_hit")
	_grace = hit["invulnerable_seconds"] if hit is Dictionary else 0.0
	_armorer_grace = _grace
	_shot_grace = float((hit as Dictionary).get("shot_invulnerable_seconds", 0.0)) if hit is Dictionary else 0.0
	# Impossible+ from plus.no_level_gains_from: no moment of safety, but for
	# Ultimate Armorer's after a blow (_blow_grace).
	if Settings.plus_rule("no_level_gains_from"):
		_grace = 0.0
		_shot_grace = 0.0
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


## Hit Points as shown: rounded up, so the living never read 0, but never above
## the most shown.
func shown_hp() -> int:
	return mini(ceili(hp), roundi(max_hp()))


## True until Hit Points run out.
func is_alive() -> bool:
	return hp > 0.0


## The box round the Hero's drawn body (its idle art, the shadow left out)
## standing at a point: any part of it touches map places.
func body_box(at: Vector2 = position) -> Rect2:
	var box := sprite.solid_box()
	return Rect2(at + box.position, box.size)


## How far above the feet the middle of the drawn body is (Creature.contact_spot),
## worked out once a frame.
func body_middle() -> float:
	var frame := Engine.get_process_frames()
	if frame != _middle_frame:
		_middle_frame = frame
		_middle = -sprite.solid_box().get_center().y
	return _middle


## Resistance's roll: true when what is aimed at the Hero slides off. Hits ask
## here, and so should enemy curses and slows once there are any.
func resists() -> bool:
	var chance := stats.get_stat("resist_chance")
	if chance <= 0.0 or Rng.randf() >= chance:
		return false
	resisted.emit()
	AudioDB.play_sfx(RESIST_SOUND)
	return true


## Ultimate Shield: the next count blows from creatures touching the Hero do
## nothing, until that time. 0 takes what is left away.
func block_blows(count: int, until: float) -> void:
	_blocks_left = count
	_blocks_until = until


## How many blows Ultimate Shield still stops.
func blocks_left() -> int:
	return _blocks_left if GameClock.now() < _blocks_until else 0


## Ultimate Resistance (resist_effects): true when what an enemy's ability or
## spell would leave on the Hero does nothing.
func resists_effects() -> bool:
	if stats.get_stat("resist_effects") <= 0.0:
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
		HurtTally.add_healed(source, gained)
		healed.emit(gained, source)
	return gained


# Ultimate First Aid: wound_mend's share of a blow heals back
# over mend_seconds. Only the strongest of the healings under way counts; a weaker
# one takes over when it ends, if that still has time left.
func _start_mend(taken: float) -> void:
	var share := stats.get_stat("wound_mend")
	if share <= 0.0 or taken <= 0.0:
		return
	var seconds := float(JsonFile.cached_field(EnemyFactory.BALANCE_PATH, "skills")["first_aid"]["mend_seconds"])
	var rate := taken * share / seconds
	# One no stronger than this would end before it, so it never counts again:
	# the list stays strongest first.
	while not _mends.is_empty() and float(_mends[-1]["rate"]) <= rate:
		_mends.pop_back()
	_mends.append({"rate": rate, "until": GameClock.now() + seconds})


# The Hit Points the strongest wound still mending gives back this frame.
func _mended(delta: float) -> float:
	while not _mends.is_empty() and GameClock.now() >= float(_mends[0]["until"]):
		_mends.pop_front()
	return 0.0 if _mends.is_empty() else float(_mends[0]["rate"]) * delta


## Takes no damage until then, on GameClock (the Sanctuary). A later time
## already set is kept. why: what made the Hero safe, for HurtTally.
func shield_until(time: float, why := "") -> void:
	if time > _shielded_until:
		_shielded_by = why
	_safe_until = maxf(_safe_until, time)
	_shielded_until = maxf(_shielded_until, time)


## The Hero's Defense against attack (HoMM3's rule) lowers or raises the damage,
## never below least_blow and never above most_share of the most Hit Points (one
## blow is never most of a life); then Armorer, artifacts and spells cut it.
## defeated is sent once, when Hit Points run out.
## contact: dealt by a creature touching the Hero, which leaves them briefly
## invulnerable. shot: an enemy's projectile, which does too, for its own while
## (shot_invulnerable_seconds), so shooters can't land together. Shield cuts
## the first, Air Shield the second. A resisted hit counts for nothing. source: what dealt it, for hurt.
## attacker: the creature that dealt it, if any (for struck and strike_back()).
## follow_up: the second blow of a creature that strikes twice, which the short
## safety after a blow doesn't stop (the Sanctuary still does).
## attack: the striking creature's Attack; NO_ATTACK for damage Defense doesn't
## answer.
## Returns the Hit Points taken, 0 when nothing got through.
func take_damage(amount: float, contact := false, shot := false, source := "", attacker: Creature = null,
		follow_up := false, attack := NO_ATTACK) -> float:
	# Debug builds only: a NaN or negative blow is a bug in what dealt it.
	assert(is_finite(amount) and amount >= 0.0, "Hero: a blow of %s from %s" % [amount, source])
	if invulnerable or not is_alive():
		return 0.0
	if GameClock.now() < (_shielded_until if follow_up else _safe_until):
		# The Sanctuary's safety counts as prevented; a blow's short grace not.
		if GameClock.now() < _shielded_until:
			HurtTally.add(source, 0.0, {}, {_safe_cause(): amount})
		return 0.0
	if resists():
		HurtTally.add(source, 0.0, {}, {"skill_resistance": amount})
		return 0.0
	if contact and _blocks_left > 0 and GameClock.now() < _blocks_until:
		_blocks_left -= 1
		_safe_until = GameClock.now() + _blow_grace()
		HurtTally.add(source, 0.0, {}, {"spell_shield": amount})
		blocked.emit(amount, amount)
		return 0.0
	wind = 0.0
	if contact:
		_safe_until = GameClock.now() + _blow_grace()
	elif shot:
		_safe_until = maxf(_safe_until, GameClock.now() + _shot_grace)
	var taken := amount
	if attack >= 0.0 and amount > 0.0:
		taken = maxf(amount * defense_mult(attack), float(_defense_rule.get("least_blow", 0.0)))
	var cut := damage_cut(contact, shot)
	# What the armour alone left, before the limit on one blow.
	var stopped := amount - taken * cut
	var after_defense := taken
	var capped := minf(taken, most_blow())
	taken = capped * cut
	# Ultimate Stone Skin: a blow this small does nothing.
	if taken <= stats.get_stat("blow_floor"):
		HurtTally.add(source, 0.0, {}, {"spell_stone_skin": amount})
		blocked.emit(amount, amount)
		return 0.0
	hp = maxf(hp - taken, 0.0)
	var blocked_by := blocked_parts(capped * (1.0 - cut), contact, shot)
	# What the max damage per hit cut off is left out: it is no one's block.
	blocked_by["defense"] = amount - after_defense
	HurtTally.add(source, taken, blocked_by)
	_start_mend(taken)
	sprite.play("hit")
	AudioDB.play_sfx("sfx/hero_hit")
	Events.hero_damaged.emit(taken)
	hurt.emit(taken, source)
	if stopped > 0.0:
		blocked.emit(stopped, amount)
	if attacker != null:
		struck.emit(attacker)
	if not is_alive():
		if not _rise():
			defeated.emit()
	elif contact and attacker != null and taken > 0.0:
		strike_back(attacker)
	return taken


## Ultimate Offense: an enemy whose blow landed is struck
## back at once for contact_counter x (Attack + 1), by the Hero's Attack against
## its Defense, as a creature's blow (AllyManager.damage_bonus). Returns the
## damage dealt, 0 without the stat.
func strike_back(attacker: Creature) -> float:
	var counter := stats.get_stat("contact_counter")
	if counter <= 0.0 or not attacker.is_alive():
		return 0.0
	var attack := stats.get_stat("attack")
	var damage := maxf(counter * (attack + 1.0) * AllyManager.damage_bonus(attack - attacker.defense_now()), 1.0)
	DamageTally.add("offense", attacker, damage)
	attacker.take_damage(damage)
	return damage


## What a creature's blow, shot or pressing is multiplied by against the Hero's
## Defense (hero_defense in balance.json, HoMM3's rule): `above` less for each
## point the Defense is above attack, down to 1 - most_cut, and `below` more for
## each point under it, up to most_mult for the difficulty. defense_left: the share of the Defense
## that counts (a Behemoth sees through the rest). 1 without the rule.
func defense_mult(attack: float, defense_left := 1.0) -> float:
	if _defense_rule.is_empty():
		return 1.0
	var gap := stats.get_stat("defense") * defense_left - attack
	if gap >= 0.0:
		return maxf(1.0 - float(_defense_rule["above"]) * gap, 1.0 - float(_defense_rule["most_cut"]))
	return minf(1.0 - float(_defense_rule["below"]) * gap, for_difficulty(_defense_rule, "most_mult", 1.0))


## The most one blow or shot takes before Armorer and the like: most_share for
## the difficulty of the most Hit Points (hero_defense; 1 is the whole life).
func most_blow() -> float:
	return for_difficulty(_defense_rule, "most_share", 1.0) * max_hp()


## rules[key] for the difficulty chosen: a number for every difficulty, or one per
## difficulty id (Impossible+ takes Impossible's); fallback where there is none.
static func for_difficulty(rules: Dictionary, key: String, fallback: float) -> float:
	var value: Variant = rules.get(key, fallback)
	if value is Dictionary:
		return float(value.get(Settings.difficulty, fallback))
	return float(value)


## What Armorer, artifacts and spells stopped of a hit (cut: the damage they
## took off), shared out by what lowers it: each of damage_reduction and
## contact_ or shot_damage_reduction by how much it cuts, and within it by each
## source's flat modifier. {StatBlock source: damage}, "other" for what no flat
## modifier names.
func blocked_parts(cut: float, contact: bool, shot: bool) -> Dictionary:
	var parts := {}
	if cut <= 0.0:
		return parts
	var lowered: Array[String] = ["damage_reduction"]
	if contact:
		lowered.append("contact_damage_reduction")
	elif shot:
		lowered.append("shot_damage_reduction")
	var weights := {}
	var whole := 0.0
	for stat in lowered:
		var value := clampf(stats.get_stat(stat), 0.0, 0.999)
		if value > 0.0:
			weights[stat] = -log(1.0 - value)
			whole += weights[stat]
	if whole <= 0.0:
		return {"other": cut}
	for stat: String in weights:
		var share := cut * float(weights[stat]) / whole
		var sources := stats.flat_sources(stat).filter(func(entry: Dictionary) -> bool: return float(entry["value"]) > 0.0)
		var named := 0.0
		for entry: Dictionary in sources:
			named += float(entry["value"])
		if named <= 0.0:
			parts["other"] = float(parts.get("other", 0.0)) + share
			continue
		for entry: Dictionary in sources:
			parts[entry["source"]] = float(parts.get(entry["source"], 0.0)) + share * float(entry["value"]) / named
	return parts


# What made the Hero safe now, for HurtTally: shield_until's why, else "other".
func _safe_cause() -> String:
	return _shielded_by if not _shielded_by.is_empty() else "other"


## What is left of damage after Armorer, artifacts and spells (damage_reduction,
## and contact_ or shot_damage_reduction for a blow or a shot), last of all.
func damage_cut(contact: bool, shot: bool) -> float:
	var kept := maxf(1.0 - stats.get_stat("damage_reduction"), 0.0)
	if contact:
		kept *= 1.0 - stats.get_stat("contact_damage_reduction")
	elif shot:
		kept *= 1.0 - stats.get_stat("shot_damage_reduction")
	return kept


# Seconds of safety after a blow: as long as Ultimate Armorer's card says on
# every difficulty.
func _blow_grace() -> float:
	var mult := stats.get_stat("blow_grace_mult")
	return (_armorer_grace if mult > 1.0 else _grace) * mult


## Takes amount Hit Points straight off, past Defense, Resistance and the
## safety after a blow (a Mighty Gorgon's death stare). source: for hurt.
## attacker: the creature that took them, for HurtTally, if any.
func lose(amount: float, source: String, attacker: Creature = null) -> void:
	if invulnerable or not is_alive() or amount <= 0.0:
		return
	var counted := "ability/" + attacker.log_name() if attacker != null else source
	if GameClock.now() < _shielded_until:
		HurtTally.add(counted, 0.0, {}, {_safe_cause(): amount})
		return
	hp = maxf(hp - amount, 0.0)
	HurtTally.add(counted, amount)
	Events.hero_damaged.emit(amount)
	hurt.emit(amount, source)
	if not is_alive() and not _rise():
		defeated.emit()


# Fallen while a Phoenix fights beside them, the Hero rises once a run with a
# share of their Hit Points (AllyAbilities.rebirth), safe for a moment. False
# when they stay down.
func _rise() -> bool:
	var share := AllyAbilities.rebirth(self)
	if share <= 0.0:
		return false
	hp = max_hp() * share
	HurtTally.add_healed("rebirth", hp)
	shield_until(GameClock.now() + float(AllyAbilities.entry("rebirth").get("seconds", 0.0)), "rebirth")
	effects.applied.emit("rebirth", UIText.t("Reborn"))
	return true


# Each frame: rides by the movement keys (faster with Navigation's wind, slower
# shoving through enemies, wading the moat or crossing rough ground), stays out
# of walls and inside the map, takes moat and collision damage, and regenerates.
func _process(delta: float) -> void:
	var velocity := Input.get_vector("move_left", "move_right", "move_up", "move_down") \
			* stats.get_stat("move_speed") * (1.0 + wind * stats.get_stat("momentum_max"))
	shove_now = 1.0
	slow_now = 0.0
	if not velocity.is_zero_approx():
		facing = velocity.normalized()
		var dragged := molasses()
		shove_now = 1.0 - dragged
		slow_now = minf(dragged + effects.slow(), slow_limit())
		velocity *= 1.0 - slow_now
	var ground := map.siege_ground if map != null else null
	if ground != null and ground.is_moat(position):
		velocity *= float(ground.rules["moat_speed"])
	elif map != null:
		velocity *= map.speed_factor(position, stats.get_stat("scenery_cut"), stats.get_stat("road_bonus_mult"))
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
	effects.update()
	if is_alive():
		var regen := stats.get_stat("hp_regen") * delta
		var mended := _mended(delta)
		var before := hp
		hp = minf(hp + regen + mended, max_hp())
		if hp > before:
			_tally_regeneration((hp - before) * regen / (regen + mended))
			HurtTally.add_healed("first_aid", (hp - before) * mended / (regen + mended))
	_show_hp_bar()
	_steady_view()


# Counts Hit Points that came back by themselves under what brings them: the First
# Aid Tent, the First Aid skill, or "regeneration" for artifacts and the rest.
func _tally_regeneration(amount: float) -> void:
	if not HurtTally.enabled or amount <= 0.0:
		return
	var parts := stats.flat_sources("hp_regen")
	var whole := 0.0
	for part: Dictionary in parts:
		whole += float(part["value"])
	if whole <= 0.0:
		HurtTally.add_healed("regeneration", amount)
		return
	for part: Dictionary in parts:
		var source := "regeneration"
		match part["source"]:
			"war_machine":
				source = "first_aid_tent"
			"skill_first_aid":
				source = "first_aid"
		HurtTally.add_healed(source, amount * float(part["value"]) / whole)


## What the camera shows round the Hero, in world coordinates: also while the
## player looks elsewhere with the minimap and the battle goes on. Without a
## camera (tests), everywhere.
func view_rect() -> Rect2:
	var camera := get_node_or_null("Camera2D") as Camera2D
	if camera == null or not camera.is_inside_tree():
		return Rect2(-Vector2.ONE * 1e9, Vector2.ONE * 2e9)
	var shown := camera.get_viewport().get_visible_rect().size / camera.zoom
	var aside: Vector2 = look_offset.call() if look_offset.is_valid() else Vector2.ZERO
	return Rect2(camera.get_screen_center_position() - aside - shown / 2.0, shown)


# Keeps the view's corner a quarter of a pixel past a whole pixel, wherever
# between pixels the Hero rides: the ground and what lies still on it (piles,
# chests, places) then move on the screen together, instead of each stepping to
# the next pixel at its own moment. The quarter keeps pictures on whole and on
# half pixels (centred ones of odd size) off a pixel's very edge, where the
# picture's own edge row would be drawn from beside it.
func _steady_view() -> void:
	if _camera == null:
		return
	var corner := get_viewport().get_visible_rect().size / 2.0 - _camera.global_position
	_camera.offset = corner - corner.floor() - Vector2.ONE * 0.25 + camera_shake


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


## How much the crowd round the Hero adds to its pressing (collision.crowd):
## 1 + growth for the difficulty x the enemies within reach pixels of the space
## round the Hero, so twenty pressing in are deadly where three are nothing.
## 1 where the difficulty has no growth.
func crowd_factor(rules: Dictionary) -> float:
	var crowd: Dictionary = rules.get("crowd", {})
	var growth := float(crowd.get("growth", {}).get(Settings.difficulty, 0.0))
	if growth <= 0.0:
		return 1.0
	var edge := float(rules.get("clearance", 0.0)) + float(crowd.get("reach", 0.0))
	var near := 0
	for creature in SpatialGrid.in_radius(position, edge + SpatialGrid.max_radius()):
		if creature.is_alive() and creature.behavior != null 				and position.distance_to(creature.position) - creature.radius <= edge:
			near += 1
	return 1.0 + growth * near


# How much further off a flyer in the air presses: fly_height, or none when
# contact goes body to body (enemy_behavior.contact_from_body), where a flyer
# counts as it stands, as its blows do once it lands.
static func _press_lift(behavior: Dictionary) -> float:
	if behavior.get("contact_from_body", false):
		return 0.0
	return float(behavior.get("fly_height", 0.0))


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
				and creature.contact_spot(self).distance_to(creature.position) - creature.radius - lift <= edge:
			found.append(creature)
	if found.size() > most:
		found.sort_custom(func(a: Creature, b: Creature) -> bool:
			return position.distance_squared_to(a.position) < position.distance_squared_to(b.position))
		found.resize(most)
	return found


# Collision damage: every tick the enemies pressing on the
# Hero each do share of one of their blows against the Hero's Defense
# (defense_mult()), times the difficulty's factor and crowd_factor(). It is
# apart from their blows: it leaves no moment of invulnerability and that moment
# doesn't stop it.
func _collide(delta: float) -> void:
	if _collision.is_empty() or not is_alive():
		return
	_collision_wait -= delta
	if _collision_wait > 0.0:
		return
	_collision_wait = float(_collision["tick"])
	var factor := collision_factor(_collision)
	if factor <= 0.0:
		return
	var total := 0.0
	var whole := 0.0
	var by := {}
	var pressed := pressing(float(_collision["margin"]), int(_collision["most"]))
	if not pressed.is_empty():
		factor *= crowd_factor(_collision)
	for creature in pressed:
		var dealt := creature.damage_dealt() * defense_mult(creature.attack)
		total += dealt
		whole += creature.damage_dealt()
		by[creature.log_name()] = float(by.get(creature.log_name(), 0.0)) + dealt
	if total > 0.0:
		take_collision(total * float(_collision["share"]) * factor, by,
				whole * float(_collision["share"]) * factor)


## Damage from enemies pressing on the Hero, after the Defense rule: Armorer and
## Shield lower it as they do a blow (damage_cut()), the Sanctuary stops it, a blow's moment of invulnerability does
## not. No sound and no wince: it comes too often. by: creature (log_name) ->
## its part of the damage, to tell who it came from; empty for none named.
## before_defense: amount before the Defense rule, for HurtTally's blocked;
## negative when it is amount.
func take_collision(amount: float, by := {}, before_defense := -1.0) -> void:
	if invulnerable or not is_alive():
		return
	var whole := 0.0
	for part: float in by.values():
		whole += part
	var raw := before_defense if before_defense >= 0.0 else amount
	if GameClock.now() < _shielded_until:
		_count_collision(by, whole, 0.0, {}, {_safe_cause(): raw})
		return
	var taken := amount * damage_cut(true, false)
	if taken <= 0.0:
		return
	hp = maxf(hp - taken, 0.0)
	_start_mend(taken)
	Events.hero_damaged.emit(taken)
	var blocked_by := blocked_parts(amount - taken, true, false)
	blocked_by["defense"] = raw - amount
	_count_collision(by, whole, taken, blocked_by, {})
	if whole <= 0.0:
		hurt.emit(taken, "collision")
	else:
		for creature: String in by:
			hurt.emit(taken * float(by[creature]) / whole, "collision/" + creature)
	if not is_alive() and not _rise():
		defeated.emit()


# Shares out a collision tick's taken, blocked and prevented (cause -> damage)
# between the creatures pressing, by their part of it (by, adding up to whole).
func _count_collision(by: Dictionary, whole: float, taken: float, blocked_by: Dictionary,
		prevented_by: Dictionary) -> void:
	if whole <= 0.0:
		HurtTally.add("collision", taken, blocked_by, prevented_by)
		return
	for creature: String in by:
		var part := float(by[creature]) / whole
		var blocked := {}
		for cause: String in blocked_by:
			blocked[cause] = float(blocked_by[cause]) * part
		var prevented := {}
		for cause: String in prevented_by:
			prevented[cause] = float(prevented_by[cause]) * part
		HurtTally.add("collision/" + creature, taken * part, blocked, prevented)


## Molasses: how much the enemies touching the Hero slow them, whichever way
## they ride, from 0 up to slow_limit(). It goes by the crowd's weight, its
## Hit Points (a stack's count in full), against half_weight, which the Hero's
## Defense raises by per_defense a point: the limit x most_share x weight /
## (weight + half).
func molasses() -> float:
	if _shove.is_empty():
		return 0.0
	var edge := float(_shove["clearance"]) + float(_shove["margin"])
	var weight := 0.0
	for creature in SpatialGrid.in_radius(position, edge + float(_shove["fly_height"]) + SpatialGrid.max_radius()):
		var lift := float(_shove["fly_height"]) if creature.airborne else 0.0
		if creature.is_alive() and creature.behavior != null and creature.slows_hero() \
				and creature.contact_spot(self).distance_to(creature.position) - creature.radius - lift <= edge:
			weight += creature.hp
	if weight <= 0.0:
		return 0.0
	var half := float(_shove["half_weight"]) \
			* maxf(1.0 + float(_shove["per_defense"]) * stats.get_stat("defense"), 0.1)
	return slow_limit() * float(_shove.get("most_share", 1.0)) * weight / (weight + half)


## The most enemies may slow the Hero together on the difficulty chosen,
## molasses and their abilities alike (enemy_behavior.hero_slow_limit; Impossible+
## keeps Impossible's). 1 where it has none.
func slow_limit() -> float:
	return clampf(float(_slow_limits.get(Settings.difficulty, 1.0)), 0.0, 1.0)


## How fast the Hero rides now, with what slows them this frame.
func speed_now() -> float:
	return stats.get_stat("move_speed") * (1.0 - slow_now)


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
