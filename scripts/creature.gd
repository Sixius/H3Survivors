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
## Its blow all around (attack_all_around) landed: it also strikes the Hero's
## creatures within radius of at.
signal struck_around(creature: Creature, at: Vector2, radius: float)

## What a spell or an ability leaves on it for a while (effect_left()).
const SICK := &"sick"
const CURSED := &"cursed"
const WEAK := &"weak"
const BLIND := &"blind"
const FORGETFUL := &"forgetful"
const STUCK := &"stuck"
const LUCK := &"luck"
const MORALE := &"morale"
const BERSERK := &"berserk"
const BOOSTED := &"boosted"
const GUARDED := &"guarded"
const STUNNED := &"stunned"
const SLOW_BLOWS := &"slow_blows"
## The speed effect a caster's Haste gives.
const HASTED := "ability_haste"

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
## HoMM3's Attack, set against the Hero's Defense when it strikes them
## (Hero.defense_mult()).
var attack := 0.0
var is_boss := false
## Drawn height above the feet, scaled: see body_center().
var body_height := 0.0
## "", "mini_boss" or "boss".
var elite := ""
## The rule that set a boss's or mini boss's Hit Points (EnemyFactory.boss_life():
## "life", "ai_value" or "elite"), for the run log; "" for the others.
var life_rule := ""
## The Month a Month's boss came in, which its artifact goes by however late it
## falls (Run); 0 for the others.
var came_in_month := 0
## The least share of every slowing it shrugs off, whatever its level (a Dragon
## Utopia's guards, a bordered creature's resistance); 0 for its level's own.
var slow_resist_floor := 0.0
## The share cut from Blind's and Berserk's time on this creature: a bordered
## creature's resistance (EnemyFactory "resist"); 0 for most.
var control_resist := 0.0
## The most of its Hit Points, as a share, it can lose within burst_window
## seconds (a creature bank's guard); 0 for no limit. Keeps a guard from falling
## to one blow or one moment's blows.
var burst_share := 0.0
var burst_window := 0.0
## What its shots are multiplied by for coming with the waves
## (Settings.crowd_shots()); 1 for bosses, guards, garrisons and the Hero's own.
var crowd_shots := 1.0
## Whether it came with the waves (EnemyFactory.join_crowd()): what is raised
## from it hits as they do.
var crowd := false
## Flying creatures in the air: they pass over others and are drawn above them.
var airborne := false
## A flyer forced down by a flying ally can't take off before this time.
var grounded_until := 0.0
var behavior: CreatureBehavior
## Who the behavior goes after, and where shooters put their projectiles.
var target: Hero
var shots: EnemyShots
## Traits such as "undead", which some spells ignore.
var flags: Array[String] = []
## "flying" is among flags, kept so the crowding needn't search them for each neighbor.
var flies := false
## Creatures in the stack this one stands for when it started (a wave's stack
## or a creature bank's guard), or 0 for a single creature. Only a bank's shows
## its count: see make_stack().
var stack_size := 0
## Its ability ids (EnemyAbilities), set as it takes the field.
var abilities: Array = []
## Whether EnemyAbilities counts it among the living with those abilities.
var ability_counted := false
## What its abilities keep for this life: casts left by ability, "reborn",
## "raised", "blow" (what multiplied its last blow), and what was counted.
var ability_state: Dictionary = {}
## When its next round begins, on GameClock, and how many it has had.
var ability_next := 0.0
var ability_round := 0
## Blows and shots so far, for the abilities' rolls.
var ability_rolls := 0
## Pixels moved since its last blow by contact (jousting).
var charged := 0.0
## Pixels its blow reaches past the usual (breath), and how near where its shot
## lands the Hero is still hit (a Fireball). EnemyAbilities sets them.
var ability_reach := 0.0
var ability_burst := 0.0
## The share of a bursting shot's damage its burst deals the Hero (burst_share).
var ability_burst_share := 1.0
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
## What is on it for a while: effect (SICK and the rest) -> {until, on
## GameClock, and the effect's own values}. Each effect's function (sicken(),
## curse() and so on) says what its values are. One that has run out goes the
## next time it is asked for (_has); empty for most creatures.
var _effects: Dictionary[StringName, Dictionary] = {}
## Defense taken away for good by Disrupting Ray, which adds up.
var _defense_cut := 0.0
var _aged := false
var _poisoned := 0.0
## Whether it was last drawn berserk, so the tint goes when Berserk ends.
var _berserk_shown := false
## Frozen by Tactics, as last seen.
var _held := false
## The pale line of a creature frozen by Tactics is on (_frost).
var _frosted := false

## Source id -> {percent, until}. Only processed while there are any.
var _speed_effects: Dictionary[String, Dictionary] = {}
## Stopped by one of the Hero's stacks (Defend) until then, on GameClock; the
## stack renews it while it touches.
var _hold_until := 0.0
## When the hold under way wears through and it breaks free.
var _hold_breaks := 0.0
## No stack can stop it again before then.
var _hold_free_until := 0.0
## While thrown back: {"from", "to": Vector2, "seconds", "gone"}; else empty.
var _throw: Dictionary = {}
## Running from the Hero until then (flee()).
var _flee_until := 0.0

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
	attack = 0.0
	radius = body_radius
	xp = experience
	flags.clear()
	flies = false
	behavior = null
	target = null
	is_boss = false
	elite = ""
	life_rule = ""
	came_in_month = 0
	slow_resist_floor = 0.0
	control_resist = 0.0
	burst_share = 0.0
	burst_window = 0.0
	crowd_shots = 1.0
	crowd = false
	_burst_start = -INF
	_burst_taken = 0.0
	stack_size = 0
	EnemyAbilities.left(self)
	abilities = []
	ability_state.clear()
	ability_next = 0.0
	ability_round = 0
	ability_rolls = 0
	charged = 0.0
	ability_reach = 0.0
	ability_burst = 0.0
	ability_burst_share = 1.0
	_effects.clear()
	_hold_until = 0.0
	_hold_breaks = 0.0
	_hold_free_until = 0.0
	_throw = {}
	_flee_until = 0.0
	stack_tier = ""
	if _count_box != null:
		_count_box.visible = false
	if hp_bar != null:
		hp_bar.visible = false
	grounded_until = 0.0
	_immune_shown_at = -INF
	_defense_cut = 0.0
	_aged = false
	_poisoned = 0.0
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
	attack = float(stats.get("attack", 0.0))
	crowd_shots = float(stats.get("crowd_shots", 1.0))
	crowd = stats.get("crowd", false)
	is_boss = stats.get("boss", false)
	elite = stats.get("elite", "")
	life_rule = String(stats.get("life", {}).get("rule", ""))
	came_in_month = int(stats.get("came_in_month", 0))
	stack_tier = stats.get("stack_tier", "")
	stack_size = int(stats.get("stack", 0))
	# A bordered creature's resistance (EnemyFactory): slowing and Blind and Berserk.
	slow_resist_floor = float(stats.get("resist", 0.0))
	control_resist = slow_resist_floor
	sprite.scale *= stats["scale"]
	# Wide creatures take more room than their level alone gives them.
	var drawn := AssetDB.body_width("creature/" + creature_id) * sprite.scale.x
	radius = maxf(radius, drawn * CreatureBehavior.rules()["radius_per_width"])
	body_height = AssetDB.body_height("creature/" + creature_id) * sprite.scale.y
	_show_hp_bar()
	var outlines := JsonFile.feel("outlines")
	# A stack's goes by its tier: a blue one may grow past a red one's least count.
	var line: Dictionary = outlines.get("elites", {}).get(elite if stack_tier.is_empty() else stack_tier, {})
	if not line.is_empty() and Calendar.curve_month() >= int(line.get("from_month", 1)):
		sprite.set_outline(Color(line["color"] as String), float(outlines["width"]),
				float(outlines["pulse"]) if line.get("pulsing", false) else 0.0, float(outlines["pulse_seconds"]))
	SpatialGrid.unregister(self)
	SpatialGrid.register(self)
	target = hero
	shots = enemy_shots
	behavior = CreatureBehavior.for_flags(flags)
	set_airborne("flying" in flags)
	EnemyAbilities.joined(self)
	_update_processing()


## Where this creature's feet stand when its blows and pressing measure from
## the Hero: the Hero's position, moved by how much higher this creature's
## body middle is than the Hero's (enemy_behavior.contact_from_body), so they
## go body to body, not feet to feet. On the ground: flyers land to strike.
func contact_spot(hero: Hero) -> Vector2:
	if not CreatureBehavior.body_contact():
		return hero.position
	return hero.position + Vector2(0.0, body_height / 2.0 - hero.body_middle())


## Where a spell flying at body height (spell_effect_height) meets this
## creature: the middle of its drawn body, as high as it flies, brought down to
## that height. Tall creatures are hit over their whole height, not at the feet.
func body_center() -> Vector2:
	var effect: float = JsonFile.cached_field(EnemyFactory.BALANCE_PATH, "spell_effect_height")
	var middle := -sprite.position.y + body_height / 2.0
	return position + Vector2(0.0, -maxf(middle - effect, 0.0))


## The line up the middle of its drawn body, as high as it flies: [lower end,
## upper end], each its radius short of its feet and head, so that all within
## radius of the line is the body.
func body_column() -> PackedVector2Array:
	var tall := body_height
	if tall <= 0.0:
		# No art: as tall as makes the usual height its middle.
		var effect: float = JsonFile.cached_field(EnemyFactory.BALANCE_PATH, "spell_effect_height")
		tall = effect * 2.0
	var feet := position + Vector2(0.0, sprite.position.y)
	var short := minf(radius, tall / 2.0)
	return PackedVector2Array([feet + Vector2.UP * short, feet + Vector2.UP * (tall - short)])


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


## Gets up to amount Hit Points back, the fallen of a stack too (a Vampire
## Lord's drained life).
func heal(amount: float) -> void:
	if is_alive() and amount > 0.0:
		hp = minf(hp + amount, max_hp)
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
		amount = softened(amount, max_hp, level, oneshot_rules(), is_guarded())
		amount = _burst_limited(amount)
		braced = amount < asked
		# Shrugged off whole: no flash, no 0 rising over it.
		if burst_share > 0.0 and amount <= 0.0:
			if braced:
				sprite.play("defend")
			return
	hp = maxf(hp - amount, 0.0)
	# A blow wakes a blinded creature, as in HoMM3.
	_effects.erase(BLIND)
	if not is_alive():
		# A Phoenix may rise again, once.
		EnemyAbilities.reborn(self)
	_show_count()
	if is_alive():
		sprite.play("defend" if braced else "hit")
		hurt.emit(self, amount)
		return
	SpatialGrid.unregister(self)
	if behavior != null:
		xp = behavior.experience_left(self)
	behavior = null
	# Killed mid-leap (an ambush, a hop over a mountain or wall), it falls where it
	# is rather than lying in the air; a flyer struck down in the air stays as drawn.
	if not airborne:
		sprite.position.y = 0.0
		z_index = 0
	_held = false
	_frost(false)
	sprite.hold(false)
	_pass_curse()
	_clear_effects()
	EnemyAbilities.left(self)
	if _count_box != null:
		_count_box.visible = false
	sprite.play("death")
	hurt.emit(self, amount)
	AudioDB.play_sfx("sfx/creature/%s/death" % creature_id)
	Events.creature_died.emit(creature_id, position, xp)
	died.emit(self)
	EnemyAbilities.on_died(self)


## What would land of a blow that take_damage doesn't take whole, struck now
## (DamageTally counts it before the blow).
func lands(amount: float) -> float:
	amount = softened(amount, max_hp, level, oneshot_rules(), is_guarded())
	if burst_share <= 0.0:
		return amount
	var taken := _burst_taken if GameClock.now() - _burst_start < burst_window else 0.0
	return minf(amount, maxf(max_hp * burst_share - taken, 0.0))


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


## The one-shot protection that covers it (enemy_behavior.cheaty_oneshot_protection):
## none for a wave's blue or red stack unless the rules' stacks says so.
func oneshot_rules() -> Dictionary:
	var rules: Dictionary = CreatureBehavior.rules().get("cheaty_oneshot_protection", {})
	if not stack_tier.is_empty() and not bool(rules.get("stacks", true)):
		return {}
	return rules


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
	EnemyAbilities.left(self)
	finished.emit(self)


## Seconds left of an effect (SICK and the rest); 0 when it isn't on.
func effect_left(id: StringName) -> float:
	return float(_effects[id]["until"]) - GameClock.now() if _has(id) else 0.0


# Whether an effect is on now. One that has run out is taken off here, so a
# creature with nothing on it is told by the one look at _effects.
func _has(id: StringName) -> bool:
	if _effects.is_empty() or not _effects.has(id):
		return false
	if GameClock.now() < _effects[id]["until"]:
		return true
	_effects.erase(id)
	return false


## Weaker blows and a lower Defense for a while.
func sicken(damage_mult: float, defense_loss: float, duration: float) -> void:
	_effects[SICK] = {"until": GameClock.now() + duration, "damage_mult": damage_mult, "defense": defense_loss}


## Only the bottom of the damage range for a while.
## cut: a fraction taken off that bottom too. Ultimate Curse: should it die
## cursed, pass_on(other: Creature) -> bool is asked for the nearest others
## within reach until jumps of them have taken the curse. A stronger one still on
## it (a bigger cut, or as big with more jumps) stays.
func curse(duration: float, cut := 0.0, jumps := 0, reach := 0.0, pass_on := Callable()) -> void:
	if _has(CURSED) and (float(_effects[CURSED]["cut"]) > cut
			or (float(_effects[CURSED]["cut"]) == cut and int(_effects[CURSED]["jumps"]) > jumps)):
		return
	_effects[CURSED] = {"until": GameClock.now() + duration, "cut": cut, "jumps": jumps, "reach": reach,
			"pass_on": pass_on}


# A cursed creature that falls hands its curse on (Ultimate Curse).
func _pass_curse() -> void:
	if not _has(CURSED) or int(_effects[CURSED]["jumps"]) <= 0:
		return
	var entry := _effects[CURSED]
	var pass_on: Callable = entry["pass_on"]
	if not pass_on.is_valid():
		return
	var near: Array[Creature] = []
	for other in SpatialGrid.in_radius(position, float(entry["reach"])):
		if other != self and other.is_alive() and other.effect_left(CURSED) <= 0.0:
			near.append(other)
	near.sort_custom(func(a: Creature, b: Creature) -> bool:
		return position.distance_squared_to(a.position) < position.distance_squared_to(b.position))
	var left := int(entry["jumps"])
	for other in near:
		if left <= 0:
			break
		if pass_on.call(other):
			left -= 1


## Blows do cut (a fraction) less for a while. light (Ultimate Weakness): it
## doesn't slow the Hero as it presses meanwhile. A stronger one still on it stays.
func weaken(cut: float, duration: float, light := false) -> void:
	# Never more than all of its damage, however strong a specialty makes it.
	cut = clampf(cut, 0.0, 1.0)
	if _has(WEAK) and float(_effects[WEAK]["cut"]) > cut:
		return
	_effects[WEAK] = {"until": GameClock.now() + duration, "cut": cut, "light": light}


## Whether it slows the Hero as it presses on them: not while Ultimate Weakness is on it.
func slows_hero() -> bool:
	return not (_has(WEAK) and _effects[WEAK]["light"])


## The time between its blows or shots is multiplied by mult for a while (Ultimate Slow).
func slow_blows(mult: float, duration: float) -> void:
	_effects[SLOW_BLOWS] = {"until": GameClock.now() + duration, "mult": mult}


## What the time to its next blow or shot is multiplied by now.
func blow_gap_mult() -> float:
	return maxf(float(_effects[SLOW_BLOWS]["mult"]), 1.0) if _has(SLOW_BLOWS) else 1.0


## True while it stands frozen after letting a blow go by (Ultimate Sorrow).
func is_stunned() -> bool:
	return _has(STUNNED)


## Stands still and does nothing for a while, or until something hurts it.
## resist_cut: the share of control_resist taken off (the Hero's Spell Power,
## EnemyFactory.resist_cut()).
func blind(duration: float, resist_cut := 0.0) -> void:
	if is_alive():
		_effects[BLIND] = {"until": GameClock.now() + duration * (1.0 - control_resist * (1.0 - resist_cut))}
		_update_processing()


## True while Blind holds it.
func is_blind() -> bool:
	return _has(BLIND)


## Its shots do cut (a fraction) less for a while; at 1 it forgets to shoot
## and comes to fight hand to hand.
func forget(cut: float, duration: float) -> void:
	_effects[FORGETFUL] = {"until": GameClock.now() + duration, "cut": cut}


## What its shots are multiplied by now: its crowd_shots, less what it has
## forgotten; 0 when it has forgotten to shoot.
func shot_mult() -> float:
	return crowd_shots * (maxf(1.0 - float(_effects[FORGETFUL]["cut"]), 0.0) if _has(FORGETFUL) else 1.0)


## Can't move for a while (Quicksand); it still strikes what it touches.
func stick(duration: float) -> void:
	if is_alive():
		# A shorter one never cuts short the one under way.
		var until := GameClock.now() + duration
		if _has(STUCK):
			until = maxf(until, _effects[STUCK]["until"])
		_effects[STUCK] = {"until": until}


## True while Quicksand holds it.
func is_stuck() -> bool:
	return _has(STUCK)


## Luck changed by points for a while: below 0 (Misfortune) its blows may land
## weak, above 0 lucky ones land double. The latest change replaces the last.
## foe_luck (Ultimate Misfortune): luck the Hero's creatures gain against it meanwhile.
func change_luck(points: int, duration: float, foe_luck := 0) -> void:
	_effects[LUCK] = {"until": GameClock.now() + duration, "points": points, "foe_luck": foe_luck}


## The luck one of the Hero's creatures gains for a blow or shot at it.
func luck_against() -> int:
	return int(_effects[LUCK]["foe_luck"]) if _has(LUCK) else 0


## Morale changed by points for a while: below 0 (Sorrow) it may let a blow go
## by, above 0 it may win a quick extra one. freeze (Ultimate Sorrow): seconds
## it stands frozen after letting one go by.
func change_morale(points: int, duration: float, freeze := 0.0) -> void:
	_effects[MORALE] = {"until": GameClock.now() + duration, "points": points, "freeze": freeze}


## Its luck now, from -3 up to MoraleLuck.enemy_most() (0 unless the option
## allows more). A Halfling's own is at least +1.
func luck() -> int:
	var own := EnemyAbilities.least_luck(self, int(_effects[LUCK]["points"]) if _has(LUCK) else 0) \
			- AllyAbilities.enemy_luck_cut(target)
	return clampi(own, -MoraleLuck.LIMIT, MoraleLuck.enemy_most())


## Its morale now, from -3 up to MoraleLuck.enemy_most(): +1 while an Angel
## lives, and a Minotaur's own at least +1.
func morale() -> int:
	var own := (int(_effects[MORALE]["points"]) if _has(MORALE) else 0) + EnemyAbilities.morale(self) \
			- AllyAbilities.enemy_morale_cut(target)
	return clampi(EnemyAbilities.least_morale(self, own), -MoraleLuck.LIMIT, MoraleLuck.enemy_most())


## The damage of one blow or shot of its own: damage_dealt() with its luck
## rolled. Rng is drawn on only while it has luck.
func blow() -> float:
	if luck() == 0:
		return damage_dealt()
	return damage_dealt() * MoraleLuck.enemy_luck_mult(luck(), Rng.randf())


## Its morale's roll for a blow or shot: 1 for a quick extra one, -1 to let it
## go by, 0 for neither. Rng is drawn on only while it has morale.
func morale_roll() -> int:
	if morale() == 0:
		return 0
	var roll := MoraleLuck.morale_roll(morale(), Rng.randf())
	if roll < 0 and _has(MORALE) and float(_effects[MORALE]["freeze"]) > 0.0:
		_effects[STUNNED] = {"until": GameClock.now() + float(_effects[MORALE]["freeze"])}
	return roll


## Turns on the other creatures for a while (Berserk): it goes for the nearest
## one within seek, and leaves the Hero alone. resist_cut as for blind(). takes:
## func(creature: Creature) -> bool, whether one it struck can catch it.
func go_berserk(duration: float, seek: float, spreads := false, resist_cut := 0.0, takes := Callable()) -> void:
	if is_alive():
		_effects[BERSERK] = {"until": GameClock.now() + duration * (1.0 - control_resist * (1.0 - resist_cut)),
				"seek": seek, "spreads": spreads, "takes": takes}
		_tint()


## Passes its Berserk on to a creature it struck, for as long as its own lasts
## (Ultimate Berserk). Bosses are left out, and those the spell can't touch.
func spread_berserk(victim: Creature) -> void:
	if is_berserk() and _effects[BERSERK]["spreads"] and victim.is_alive() and not victim.is_berserk() \
			and not victim.is_boss:
		var takes: Callable = _effects[BERSERK]["takes"]
		if not takes.is_valid() or takes.call(victim):
			victim.go_berserk(effect_left(BERSERK), berserk_seek(), true, 0.0, takes)


## True while Berserk lasts.
func is_berserk() -> bool:
	return _has(BERSERK)


## How far a berserk creature looks for another to attack; 0 for one that isn't.
func berserk_seek() -> float:
	return float(_effects[BERSERK]["seek"]) if _has(BERSERK) else 0.0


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


## A caster's spell on it for a while: blows damage_mult harder and Defense
## added. The latest replaces the last.
func boost(damage_mult: float, defense_added: float, duration: float) -> void:
	if is_alive():
		_effects[BOOSTED] = {"until": GameClock.now() + duration, "damage_mult": damage_mult, "defense": defense_added}


func is_boosted() -> bool:
	return _has(BOOSTED)


## Ends what casters' spells gave it (a Serpent Fly's blow). True if any was on it.
func dispel() -> bool:
	var had := is_boosted() or _has(GUARDED)
	_effects.erase(BOOSTED)
	_effects.erase(GUARDED)
	# Haste is kept with the slows.
	return _speed_effects.erase(HASTED) or had


## A Protection spell on it for a while: the Hero's spells of school do only
## mult of their damage.
func guard(school: String, mult: float, duration: float) -> void:
	if is_alive():
		_effects[GUARDED] = {"until": GameClock.now() + duration, "school": school, "mult": mult}


## What the damage of a spell of school is multiplied by now: 1 unless a
## Protection spell from that school is on it.
func spell_guard(school: String) -> float:
	return float(_effects[GUARDED]["mult"]) if _has(GUARDED) and school == _effects[GUARDED]["school"] else 1.0


## What a blow of this creature's does now.
func damage_dealt() -> float:
	var dealt := min_damage * (1.0 - float(_effects[CURSED]["cut"])) if _has(CURSED) else damage
	if _has(WEAK):
		dealt *= 1.0 - float(_effects[WEAK]["cut"])
	if _has(BOOSTED):
		dealt *= float(_effects[BOOSTED]["damage_mult"])
	return dealt * (float(_effects[SICK]["damage_mult"]) if _has(SICK) else 1.0)


## Its Defense with Disrupting Ray and disease taken off, never below 0.
func defense_now() -> float:
	var boosted := float(_effects[BOOSTED]["defense"]) if _has(BOOSTED) else 0.0
	var sick := float(_effects[SICK]["defense"]) if _has(SICK) else 0.0
	return maxf(defense + boosted - _defense_cut - sick, 0.0)


## percent is a fraction: -0.25 makes it 25% slower. The same source refreshes
## rather than stacks.
func apply_speed_effect(source_id: String, percent: float, duration: float) -> void:
	if not is_alive():
		return
	_speed_effects[source_id] = {"percent": percent, "until": GameClock.now() + duration}
	_tint()
	_update_processing()


## Whether one of the Hero's stacks has stopped it now (Defend), for the run
## log, the bot and the allies' choice of whom to strike.
func held_by_allies() -> bool:
	return GameClock.now() < _hold_until


## Its weight against a stack's Defend: its Hit Points left in HoMM3's (a
## stack's whole count), as count x Hit Points.
func weight() -> float:
	return hp / maxf(float(JsonFile.cached_field(EnemyFactory.BALANCE_PATH, "enemies")["hp_scale"]), 0.001)


## Whether a stack of the Hero's can stop it at all: bosses, mini bosses, blue
## and red stacks, bank guards and a siege's garrison are only ever slowed.
func may_be_held() -> bool:
	return is_alive() and not is_guarded() and not behavior is BankGuardBehavior 			and not behavior is GarrisonBehavior


## Stopped by a stack's Defend: break_seconds is how long until it wears the
## hold through, from the hold's start; linger how long this touch keeps it.
## A hold cut short and taken up again before then goes on with the same time.
## Once broken it can't be stopped again for free_seconds. False when it can't
## be stopped now.
func hold(break_seconds: float, linger: float, free_seconds: float) -> bool:
	var now := GameClock.now()
	if now >= _hold_breaks:
		if now < _hold_free_until:
			return false
		_hold_breaks = now + break_seconds
		_hold_free_until = _hold_breaks + free_seconds
	_hold_until = minf(now + linger, _hold_breaks)
	return true


## Thrown back (Ultimate Force Field): it slides to a point over seconds, braced
## in HoMM3's defending pose, and does nothing else meanwhile.
func throw_to(at: Vector2, seconds: float) -> void:
	if seconds <= 0.0:
		move_to(at)
	elif is_alive():
		_throw = {"from": position, "to": at, "seconds": seconds, "gone": 0.0}


## True while it slides back from a throw.
func is_thrown() -> bool:
	return not _throw.is_empty()


# The slide: fast at first, then slower. A charge under way is lost with it.
func _slide(delta: float) -> void:
	_throw["gone"] += delta
	var share := clampf(float(_throw["gone"]) / float(_throw["seconds"]), 0.0, 1.0)
	move_to((_throw["from"] as Vector2).lerp(_throw["to"], 1.0 - (1.0 - share) * (1.0 - share)))
	charged = 0.0
	if share >= 1.0:
		_throw = {}


## What movement speed is multiplied by. All slowing together stops at max_slow,
## so nothing comes to a standstill, and higher levels shrug off part of it.
## Quicksand and a stack's Defend stop it.
func speed_mult() -> float:
	if is_stuck() or GameClock.now() < _hold_until:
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


## Runs from the Hero for that many seconds (Ultimate Diplomacy).
func flee(seconds: float) -> void:
	_flee_until = maxf(_flee_until, GameClock.now() + seconds)


## Whether it is running from the Hero now.
func is_fleeing() -> bool:
	return GameClock.now() < _flee_until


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
	# Most have nothing on them, and are not asked about each effect.
	var affected := not _effects.is_empty()
	var holding: bool = behavior != null and (Tactics.frozen() or (affected and (is_blind() or is_stunned())))
	# A Devil on its way through its flames comes out of them first.
	var frozen := holding and not behavior.is_teleporting()
	var berserk := affected and is_berserk()
	if berserk != _berserk_shown:
		_berserk_shown = berserk
		_tint()
	if frozen != _held:
		_held = frozen
		sprite.hold(frozen)
		_tint()
		_frost(frozen)
	# Stopped by a stack's Defend, it shows HoMM3's defending pose.
	# So does one sliding back from a throw, and one stuck in Quicksand.
	sprite.brace(behavior != null and not frozen and (held_by_allies() or is_thrown() or (affected and is_stuck())))
	if frozen and Tactics.frozen() and "ranged" in flags:
		behavior.hold_reload(delta)
	if behavior != null and not frozen and is_thrown():
		_slide(delta)
	elif behavior != null and not frozen:
		if (berserk or is_fleeing()) and behavior.is_hopping():
			# It comes down first.
			behavior.update(self, delta)
		elif berserk:
			behavior.rampage(self, delta)
		elif is_fleeing():
			behavior.flee(self, delta)
		else:
			behavior.update(self, delta)
			if not abilities.is_empty() and not holding:
				EnemyAbilities.update(self)
	if hp_bar != null and hp_bar.visible:
		_place_hp_bar()
	# One with a behavior stays with its driver, which is what called this.
	if behavior == null or driver == null:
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
	charged += position.distance_to(at)
	position = at
	SpatialGrid.update(self)


# Leaving the tree (back to its pool or freed): out of the grid and the driver.
func _exit_tree() -> void:
	EnemyAbilities.left(self)
	SpatialGrid.unregister(self)
	if driver != null:
		driver.drive(self, false)


# Once the death animation ends, the run may take the body back to its pool.
func _on_animation_finished(group: String) -> void:
	if group == "death":
		finished.emit(self)
