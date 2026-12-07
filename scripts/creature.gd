# gdlint: disable=max-public-methods
class_name Creature
extends Node2D
## Base creature: Hit Points and a sprite, no physics body. Pooled, so all state
## is set in setup(). It stands still unless launch() gives it a behavior.

signal died(creature: Creature)
## Damage was taken. Sent after it, so is_alive() tells whether it killed.
signal hurt(creature: Creature, amount: float)
## The death animation is over and the node can go back to its pool.
signal finished(creature: Creature)
## A spell it is immune to reached it (feel.json immune_text sets how often).
signal immune(creature: Creature)

var creature_id := ""
## Which creature of the run this is, counted from 0 as they arrive. Stands in
## for the engine's object id where creatures need to differ, since that id
## changes from one start of the game to the next and a seed must replay the same.
var serial := 0
## HoMM3's creature level, 1 to 7.
var level := 1
var max_hp := 0.0
var hp := 0.0
var radius := 0.0
var xp := 0
## Pixels per second and damage per hit, for creatures with a behavior.
var speed := 0.0
var damage := 0.0
## The bottom of the damage range, which is all a cursed creature deals.
var min_damage := 0.0
## Lowers what allies deal. Spells ignore it.
var defense := 0.0
var is_boss := false
## Drawn height above the feet, scaled: see body_center().
var body_height := 0.0
## "", "mini_boss" or "boss".
var elite := ""
## The least share of every slowing it shrugs off, whatever its level (a Dragon
## Utopia's guards); 0 for its level's own.
var slow_resist_floor := 0.0
## The most of its Hit Points, as a share, it can lose within burst_window
## seconds (a creature bank's guard); 0 for no limit. Keeps a guard from falling
## to one blow or one moment's blows.
var burst_share := 0.0
var burst_window := 0.0
## Flying creatures in the air: they pass over others and are drawn above them.
var airborne := false
## A flyer forced down by a flying ally can't take off before this time.
var grounded_until := 0.0
var behavior: CreatureBehavior
## Who the behavior goes after, and where shooters put their projectiles.
var target: Hero
var shots: EnemyShots
## Traits such as "undead", which some spells ignore. Filled in by Task 4.
var flags: Array[String] = []
## "flying" is among flags, kept so the crowding needn't search them for each neighbor.
var flies := false
## Creatures in the stack this one stands for when it started (a creature
## bank's guard), or 0 for a single creature. See make_stack().
var stack_size := 0
## A wave's stack: "blue" or "red" (EnemyFactory.create_stack); "" for none.
var stack_tier := ""
## The run's CreatureDriver, which updates this creature along with the others;
## null and it updates itself (outside a run, as in tests).
var driver: CreatureDriver

## The stack's count box, made the first time a stack needs one.
var _count_box: StackCountBox
## The Hit Points bar over a boss (feel.json world_bars.boss elites), made the
## first time one needs it.
var hp_bar: WorldBar

## The burst window's start on GameClock, and what it lost since.
var _burst_start := -INF
var _burst_taken := 0.0

## When "Immune" last rose over it, on GameClock.
var _immune_shown_at := -INF
## Disease and curse, until these times on GameClock.
var _sick_until := 0.0
var _sick_damage_mult := 1.0
var _sick_defense := 0.0
var _cursed_until := 0.0
## Taken off the bottom of the damage range while cursed (Expert Curse).
var _curse_cut := 0.0
## Weakness: blows do this much less, until then.
var _weak_until := 0.0
var _weak_cut := 0.0
## Blind: stands still and does nothing until then, or until hurt.
var _blind_until := 0.0
## Defense taken away for good by Disrupting Ray, which adds up.
var _defense_cut := 0.0
## Forgetfulness: shots do this much less until then; 1 or more and it doesn't
## shoot at all.
var _forget_until := 0.0
var _forget_cut := 0.0
var _aged := false
var _poisoned := 0.0
## Quicksand: can't move until then, though it still strikes what it touches.
var _stuck_until := 0.0
## Luck and morale points given or taken (Misfortune and Sorrow take) until
## these times. Every enemy starts at 0.
var _luck_until := 0.0
var _luck := 0
var _morale_until := 0.0
var _morale := 0
## Berserk: attacks the nearest other creature within seek instead of the Hero
## until then.
var _berserk_until := 0.0
var _berserk_seek := 0.0
## Ultimate Berserk: those it strikes go berserk too.
var _berserk_spreads := false
## Whether it was last drawn berserk, so the tint goes when Berserk ends.
var _berserk_shown := false
## Frozen by Tactics, as last seen.
var _held := false
## The pale line of a creature frozen by Tactics is on (_frost).
var _frosted := false

## Source id -> {percent, until}. Only processed while there are any.
var _speed_effects: Dictionary[String, Dictionary] = {}

@onready var sprite: UnitSprite = $UnitSprite


func _ready() -> void:
	sprite.finished.connect(_on_animation_finished)
	_update_processing()


## Call after the creature is in the tree and has its position.
func setup(id: String, hit_points: float, body_radius: float, experience := 0) -> void:
	creature_id = id
	level = 1
	max_hp = hit_points
	hp = hit_points
	defense = 0.0
	radius = body_radius
	xp = experience
	flags.clear()
	flies = false
	behavior = null
	target = null
	is_boss = false
	elite = ""
	slow_resist_floor = 0.0
	burst_share = 0.0
	burst_window = 0.0
	_burst_start = -INF
	_burst_taken = 0.0
	stack_size = 0
	stack_tier = ""
	if _count_box != null:
		_count_box.visible = false
	if hp_bar != null:
		hp_bar.visible = false
	grounded_until = 0.0
	_immune_shown_at = -INF
	_sick_until = 0.0
	_cursed_until = 0.0
	_curse_cut = 0.0
	_weak_until = 0.0
	_weak_cut = 0.0
	_blind_until = 0.0
	_defense_cut = 0.0
	_forget_until = 0.0
	_forget_cut = 0.0
	_aged = false
	_poisoned = 0.0
	_stuck_until = 0.0
	_luck_until = 0.0
	_morale_until = 0.0
	_berserk_until = 0.0
	_berserk_shown = false
	_held = false
	_frosted = false
	sprite.hold(false)
	set_airborne(false)
	# On the ground, whatever the pooled creature was doing when it last left.
	sprite.position.y = 0.0
	_clear_effects()
	sprite.setup("creature/" + id)
	sprite.position = Vector2.ZERO
	SpatialGrid.register(self)


## Sets the creature on the Hero. stats comes from EnemyFactory.create().
func launch(stats: Dictionary, hero: Hero, enemy_shots: EnemyShots) -> void:
	setup(stats["id"], stats["hit_points"], stats["radius"], stats["xp"])
	level = stats["level"]
	flags.assign(stats["flags"])
	flies = "flying" in flags
	speed = stats["speed"]
	damage = stats["damage"]
	min_damage = stats["min_damage"]
	defense = stats["defense"]
	is_boss = stats.get("boss", false)
	elite = stats.get("elite", "")
	stack_tier = stats.get("stack_tier", "")
	sprite.scale *= stats["scale"]
	# Wide creatures take more room than their level alone gives them.
	var drawn := AssetDB.body_width("creature/" + creature_id) * sprite.scale.x
	radius = maxf(radius, drawn * CreatureBehavior.rules()["radius_per_width"])
	body_height = AssetDB.body_height("creature/" + creature_id) * sprite.scale.y
	_show_hp_bar()
	var outlines := JsonFile.feel("outlines")
	var line: Dictionary = outlines.get("elites", {}).get(elite, {})
	if not line.is_empty() and Calendar.month >= int(line.get("from_month", 1)):
		sprite.set_outline(Color(line["color"] as String), float(outlines["width"]),
				float(outlines["pulse"]) if line.get("pulsing", false) else 0.0, float(outlines["pulse_seconds"]))
	SpatialGrid.unregister(self)
	SpatialGrid.register(self)
	target = hero
	shots = enemy_shots
	behavior = CreatureBehavior.for_flags(flags)
	set_airborne("flying" in flags)
	_update_processing()


## Where a spell flying at body height (spell_effect_height) meets this
## creature: the middle of its drawn body, as high as it flies, brought down to
## that height. Tall creatures are hit over their whole height, not at the feet.
func body_center() -> Vector2:
	var effect: float = JsonFile.cached_field(EnemyFactory.BALANCE_PATH, "spell_effect_height")
	var middle := -sprite.position.y + body_height / 2.0
	return position + Vector2(0.0, -maxf(middle - effect, 0.0))


## In the air (drawn above the others and passing over them) or on the ground.
func set_airborne(value: bool) -> void:
	airborne = value
	z_index = 1 if value else 0


## Brings a flying creature down and keeps it there.
func force_down(seconds: float) -> void:
	if "flying" in flags:
		grounded_until = GameClock.now() + seconds
		set_airborne(false)


## What the run log calls it: its id, then its kind when it is not a plain
## creature: "<id>/boss", "/mini_boss", "/blue" or "/red" (a wave's stack),
## "/guard" (a creature bank's) or "/garrison" (a besieged castle's).
func log_name() -> String:
	var kind := ""
	# By elite only: is_boss is also on for mini-bosses and banks' guards.
	if elite == "boss":
		kind = "boss"
	elif elite == "mini_boss":
		kind = "mini_boss"
	elif not stack_tier.is_empty():
		kind = stack_tier
	elif behavior is GarrisonBehavior:
		kind = "garrison"
	elif elite == "guard" or stack_size > 0:
		kind = "guard"
	return creature_id if kind.is_empty() else "%s/%s" % [creature_id, kind]


## Whether the one-shot protection covers it at any level: a boss, mini-boss,
## bank guard, or a stack (a wave's, whose elite is its size name, or a bank's).
func is_guarded() -> bool:
	return is_boss or not elite.is_empty() or stack_size > 0


## The sound it makes when hit and still standing: "defend" while it shows its
## defending (a blow the one-shot protection or a bank guard's burst limit cut),
## as a HoMM3 stack braced in its defend stance; "wince" otherwise.
func hit_sound() -> String:
	return "defend" if sprite.current_group() == "defend" else "wince"


## True until its Hit Points run out (or it vanishes).
func is_alive() -> bool:
	return hp > 0.0


## Makes it a stack of size creatures, drawn as one with HoMM3's count box in
## red. Its Hit Points are already the whole stack's; the count is how many
## creatures' worth are left, rounded up, so it drops as they die off.
func make_stack(size: int) -> void:
	stack_size = maxi(size, 1)
	var below := radius * float(JsonFile.feel("stack_count")["enemy_below"])
	if _count_box == null:
		_count_box = StackCountBox.new(below, "enemy_tint")
		add_child(_count_box)
	_count_box.place(below)
	_count_box.visible = true
	_show_count()


## Adds creatures to a living stack, up to size in all, each at full Hit Points.
func grow_stack(size: int) -> void:
	if not is_alive() or stack_size <= 0 or size <= stack_size:
		return
	var each := max_hp / stack_size
	max_hp += each * (size - stack_size)
	hp += each * (size - stack_size)
	stack_size = size
	_show_count()


## Creatures left in the stack: 1 for a single creature, 0 once dead.
func stack_count() -> int:
	if not is_alive():
		return 0
	if stack_size <= 0:
		return 1
	var each := max_hp / stack_size
	# A hair over a whole creature's worth is still that many, not one more.
	return clampi(ceili(hp / each - 0.0001), 1, stack_size)


## Gets Hit Points back, up to the top of its last creature: the dead stay dead,
## as a stack heals in HoMM3.
func heal_top() -> void:
	if not is_alive():
		return
	hp = max_hp if stack_size <= 0 else minf(stack_count() * max_hp / stack_size, max_hp)
	_show_count()


# Shows the stack's count and the boss bar's fill as they are now.
func _show_count() -> void:
	if _count_box != null and stack_size > 0:
		_count_box.set_count(stack_count())
	if hp_bar != null and hp_bar.visible:
		hp_bar.fraction = hp / max_hp if max_hp > 0.0 else 0.0
		hp_bar.visible = is_alive()


# A boss gets a small Hit Points bar over its head.
func _show_hp_bar() -> void:
	var rules: Dictionary = JsonFile.feel("world_bars").get("boss", {})
	if not elite in rules.get("elites", []):
		return
	if hp_bar == null:
		hp_bar = WorldBar.new("boss")
		add_child(hp_bar)
	# Wider over a large body (looks only).
	var drawn := AssetDB.body_width("creature/" + creature_id) * absf(sprite.scale.x)
	hp_bar.widen_to(minf(drawn * float(rules.get("width_per_body", 0.0)), float(rules.get("max_width", INF))))
	hp_bar.visible = true
	_place_hp_bar()
	_show_count()


# Over the drawn body, which a flyer lifts.
func _place_hp_bar() -> void:
	var above := float(JsonFile.feel("world_bars")["boss"]["above"])
	hp_bar.position = Vector2(0.0, sprite.position.y - body_height - above)


## A spell it is immune to reached it: sends immune, at most once per
## feel.json immune_text.every seconds, so lasting spells don't flood the screen.
func show_immune() -> void:
	if not is_alive():
		return
	var now := GameClock.now()
	if now - _immune_shown_at < float(JsonFile.feel("immune_text")["every"]):
		return
	_immune_shown_at = now
	immune.emit(self)


## whole: the blow lands in full whatever the creature (the console, a castle
## taken); otherwise a mighty creature, a boss or a stack takes less of a great
## blow (softened).
func take_damage(amount: float, whole := false) -> void:
	# Debug builds only: a NaN or negative blow is a bug in what dealt it.
	assert(is_finite(amount) and amount >= 0.0, "Creature: a blow of %s to %s" % [amount, creature_id])
	if not is_alive():
		return
	# Braced: the one-shot protection or a bank guard's burst limit took
	# some of this blow; it shows HoMM3's defending instead of its hit.
	var braced := false
	if not whole:
		var asked := amount
		amount = softened(amount, max_hp, level, CreatureBehavior.rules().get("cheaty_oneshot_protection", {}),
				is_guarded())
		amount = _burst_limited(amount)
		braced = amount < asked
		# Shrugged off whole: no flash, no 0 rising over it.
		if burst_share > 0.0 and amount <= 0.0:
			if braced:
				sprite.play("defend")
			return
	hp = maxf(hp - amount, 0.0)
	# A blow wakes a blinded creature, as in HoMM3.
	_blind_until = 0.0
	_show_count()
	if is_alive():
		sprite.play("defend" if braced else "hit")
		hurt.emit(self, amount)
		return
	SpatialGrid.unregister(self)
	behavior = null
	# Killed mid-leap (an ambush, a hop over a mountain or wall), it falls where it
	# is rather than lying in the air; a flyer struck down in the air stays as drawn.
	if not airborne:
		sprite.position.y = 0.0
		z_index = 0
	_held = false
	_frost(false)
	sprite.hold(false)
	_clear_effects()
	if _count_box != null:
		_count_box.visible = false
	sprite.play("death")
	hurt.emit(self, amount)
	AudioDB.play_sfx("sfx/creature/%s/death" % creature_id)
	Events.creature_died.emit(creature_id, position, xp)
	died.emit(self)


# What lands of a blow within the burst window: no more than is left of
# burst_share of its Hit Points; the next window starts afresh.
func _burst_limited(amount: float) -> float:
	if burst_share <= 0.0:
		return amount
	var now := GameClock.now()
	if now - _burst_start >= burst_window:
		_burst_start = now
		_burst_taken = 0.0
	var landed := minf(amount, maxf(max_hp * burst_share - _burst_taken, 0.0))
	_burst_taken += landed
	return landed


## What a blow of amount does to a creature of this level with these Hit Points
## in all (mighty creatures fell to one or two blows; bosses
## and stacks too, 2026-12-05). From rules.from_level up, and for a guarded one
## (a boss, mini-boss, bank guard or stack) at any level, one blow takes
## rules.share of the Hit Points in full and only rules.over of what is above
## that, so it takes several great blows however great; a blow below the share,
## as a weak army strikes, is unchanged.
static func softened(amount: float, hit_points: float, creature_level: int, rules: Dictionary,
		guarded := false) -> float:
	if rules.is_empty() or hit_points <= 0.0 or (creature_level < int(rules["from_level"]) and not guarded):
		return amount
	var full := hit_points * float(rules["share"])
	return amount if amount <= full else full + (amount - full) * float(rules["over"])


## Leaves the field without dying: no Experience, no death, not counted as
## defeated (Diplomacy). The run takes it back as after a death.
func vanish() -> void:
	if not is_alive():
		return
	hp = 0.0
	SpatialGrid.unregister(self)
	behavior = null
	_held = false
	_frost(false)
	sprite.hold(false)
	_clear_effects()
	finished.emit(self)


## Weaker blows and a lower Defense for a while.
func sicken(damage_mult: float, defense_loss: float, duration: float) -> void:
	_sick_until = GameClock.now() + duration
	_sick_damage_mult = damage_mult
	_sick_defense = defense_loss


## Only the bottom of the damage range for a while.
## cut: a fraction taken off that bottom too.
func curse(duration: float, cut := 0.0) -> void:
	_cursed_until = GameClock.now() + duration
	_curse_cut = cut


## Blows do cut (a fraction) less for a while.
func weaken(cut: float, duration: float) -> void:
	_weak_until = GameClock.now() + duration
	_weak_cut = cut


## Stands still and does nothing for a while, or until something hurts it.
func blind(duration: float) -> void:
	if is_alive():
		_blind_until = GameClock.now() + duration
		_update_processing()


## True while Blind holds it.
func is_blind() -> bool:
	return GameClock.now() < _blind_until


## Its shots do cut (a fraction) less for a while; at 1 it forgets to shoot
## and comes to fight hand to hand.
func forget(cut: float, duration: float) -> void:
	_forget_until = GameClock.now() + duration
	_forget_cut = cut


## What its shots are multiplied by now; 0 when it has forgotten to shoot.
func shot_mult() -> float:
	return maxf(1.0 - _forget_cut, 0.0) if GameClock.now() < _forget_until else 1.0


## Can't move for a while (Quicksand); it still strikes what it touches.
func stick(duration: float) -> void:
	if is_alive():
		_stuck_until = maxf(_stuck_until, GameClock.now() + duration)


## True while Quicksand holds it.
func is_stuck() -> bool:
	return GameClock.now() < _stuck_until


## Luck changed by points for a while: below 0 (Misfortune) its blows may land
## weak, above 0 lucky ones land double. The latest change replaces the last.
func change_luck(points: int, duration: float) -> void:
	_luck = points
	_luck_until = GameClock.now() + duration


## Morale changed by points for a while: below 0 (Sorrow) it may let a blow go
## by, above 0 it may win a quick extra one.
func change_morale(points: int, duration: float) -> void:
	_morale = points
	_morale_until = GameClock.now() + duration


## Its luck now, from -3 up to MoraleLuck.enemy_most() (0 unless the option allows more).
func luck() -> int:
	return clampi(_luck if GameClock.now() < _luck_until else 0, -MoraleLuck.LIMIT, MoraleLuck.enemy_most())


## Its morale now, from -3 up to MoraleLuck.enemy_most().
func morale() -> int:
	return clampi(_morale if GameClock.now() < _morale_until else 0, -MoraleLuck.LIMIT, MoraleLuck.enemy_most())


## The damage of one blow or shot of its own: damage_dealt() with its luck
## rolled. Rng is drawn on only while it has luck.
func blow() -> float:
	if luck() == 0:
		return damage_dealt()
	return damage_dealt() * MoraleLuck.enemy_luck_mult(luck(), Rng.randf())


## Its morale's roll for a blow or shot: 1 for a quick extra one, -1 to let it
## go by, 0 for neither. Rng is drawn on only while it has morale.
func morale_roll() -> int:
	return MoraleLuck.morale_roll(morale(), Rng.randf()) if morale() != 0 else 0


## Turns on the other creatures for a while (Berserk): it goes for the nearest
## one within seek, and leaves the Hero alone.
func go_berserk(duration: float, seek: float, spreads := false) -> void:
	if is_alive():
		_berserk_until = GameClock.now() + duration
		_berserk_seek = seek
		_berserk_spreads = spreads
		_tint()


## Passes its Berserk on to a creature it struck, for as long as its own lasts
## (Ultimate Berserk). Bosses are left out, as the spell leaves none it can't touch.
func spread_berserk(victim: Creature) -> void:
	if _berserk_spreads and is_berserk() and victim.is_alive() and not victim.is_berserk() and not victim.is_boss:
		victim.go_berserk(_berserk_until - GameClock.now(), _berserk_seek, true)


## True while Berserk lasts.
func is_berserk() -> bool:
	return GameClock.now() < _berserk_until


## How far a berserk creature looks for another to attack.
func berserk_seek() -> float:
	return _berserk_seek


## Lowers Defense for the rest of its life. Repeated casts add up.
func disrupt(points: float) -> void:
	_defense_cut += points


## Cuts Hit Points, for good and only once.
func age(hit_points_mult: float) -> void:
	if _aged or not is_alive():
		return
	_aged = true
	max_hp *= hit_points_mult
	hp = minf(hp * hit_points_mult, max_hp)
	_show_count()


## Takes fraction of its full Hit Points off its most, for good, till most of
## them is gone in all (a Wyvern Monarch's poison).
func poison(fraction: float, most: float) -> void:
	if not is_alive() or _poisoned >= most:
		return
	var cut := minf(fraction, most - _poisoned)
	max_hp *= (1.0 - _poisoned - cut) / (1.0 - _poisoned)
	_poisoned += cut
	hp = minf(hp, max_hp)
	_show_count()


## What a blow of this creature's does now.
func damage_dealt() -> float:
	var dealt := min_damage * (1.0 - _curse_cut) if GameClock.now() < _cursed_until else damage
	if GameClock.now() < _weak_until:
		dealt *= 1.0 - _weak_cut
	return dealt * (_sick_damage_mult if GameClock.now() < _sick_until else 1.0)


## Its Defense with Disrupting Ray and disease taken off, never below 0.
func defense_now() -> float:
	return maxf(defense - _defense_cut - (_sick_defense if GameClock.now() < _sick_until else 0.0), 0.0)


## percent is a fraction: -0.25 makes it 25% slower. The same source refreshes
## rather than stacks.
func apply_speed_effect(source_id: String, percent: float, duration: float) -> void:
	if not is_alive():
		return
	_speed_effects[source_id] = {"percent": percent, "until": GameClock.now() + duration}
	_tint()
	_update_processing()


## What movement speed is multiplied by. All slowing together stops at max_slow,
## so nothing comes to a standstill, and higher levels shrug off part of it.
func speed_mult() -> float:
	if is_stuck():
		return 0.0
	# Nothing slowing it, as for most: resisted() leaves 1 as it is.
	if _speed_effects.is_empty():
		return 1.0
	var total := 1.0
	for effect: Dictionary in _speed_effects.values():
		total += effect["percent"]
	return resisted(maxf(total, 1.0 - CreatureBehavior.rules()["max_slow"]))


## A speed multiplier after this creature's slow resistance. Speeding up is left
## as it is.
func resisted(factor: float) -> float:
	if factor >= 1.0:
		return factor
	return 1.0 - (1.0 - factor) * (1.0 - maxf(CreatureBehavior.by_level("slow_resist", level), slow_resist_floor))


# Only when no CreatureDriver drives it (as in tests).
func _process(delta: float) -> void:
	tick(delta)


## One update: its effects running out, its tint and its behavior. Each frame,
## or with the seconds since the last one (CreatureDriver).
func tick(delta: float) -> void:
	if not _speed_effects.is_empty():
		var ended := false
		for source: String in _speed_effects.keys():
			if GameClock.now() >= _speed_effects[source]["until"]:
				_speed_effects.erase(source)
				ended = true
		# Only an effect running out can change the tint here (apply_speed_effect
		# tints as one starts); tinting every frame parsed a colour each time.
		if ended:
			_tint()
	var frozen: bool = behavior != null and (Tactics.frozen() or is_blind())
	if is_berserk() != _berserk_shown:
		_berserk_shown = is_berserk()
		_tint()
	if frozen != _held:
		_held = frozen
		sprite.hold(frozen)
		_tint()
		_frost(frozen)
	if behavior != null and not frozen:
		if is_berserk():
			behavior.rampage(self, delta)
		else:
			behavior.update(self, delta)
	if hp_bar != null and hp_bar.visible:
		_place_hp_bar()
	_update_processing()


# Ends every slowing and speeding effect.
func _clear_effects() -> void:
	_speed_effects.clear()
	_tint()
	_update_processing()


# Idle creatures cost nothing per frame.
func _update_processing() -> void:
	var wanted := behavior != null or not _speed_effects.is_empty()
	if driver != null:
		set_process(false)
		driver.drive(self, wanted and is_inside_tree())
	else:
		set_process(wanted)


# Frozen, a creature without a line of its own gets a pale one round its body,
# so it stands out on dark ground; it goes when it thaws.
func _frost(on: bool) -> void:
	var rules: Dictionary = JsonFile.feel("skill_effects")["tactics"]
	if on and not sprite.has_outline() and rules.has("outline"):
		sprite.set_outline(Color(rules["outline"] as String), float(rules.get("outline_width", 1.0)))
		_frosted = true
	elif not on and _frosted:
		sprite.clear_outline()
		_frosted = false


# Slowed creatures look blue, and frozen ones grey.
func _tint() -> void:
	if sprite != null and _held:
		sprite.modulate = Color(JsonFile.feel("skill_effects")["tactics"]["tint"] as String)
	elif sprite != null and is_berserk():
		sprite.modulate = Color(JsonFile.feel("spells")["berserk_tint"] as String)
	elif sprite != null:
		var by_spell := _speed_effects.keys().any(func(source: String) -> bool:
			return source.begins_with("spell_") and _speed_effects[source]["percent"] < 0.0)
		sprite.modulate = Color(JsonFile.feel("slowed")["color"] as String) if by_spell else Color.WHITE


## Puts the creature at a point, keeping SpatialGrid up to date. Every move of a
## creature goes through here.
func move_to(at: Vector2) -> void:
	position = at
	SpatialGrid.update(self)


# Leaving the tree (back to its pool or freed): out of the grid and the driver.
func _exit_tree() -> void:
	SpatialGrid.unregister(self)
	if driver != null:
		driver.drive(self, false)


# Once the death animation ends, the run may take the body back to its pool.
func _on_animation_finished(group: String) -> void:
	if group == "death":
		finished.emit(self)
