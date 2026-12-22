class_name FeelEffects
extends Node2D
## What makes hits, deaths and pickups felt: damage numbers, white and red
## flashes, bursts and camera shake. Everything is tuned in feel.json. The run
## adds it above the units and tells it what happened.

const PATH := "res://data/feel.json"
const FLASH := preload("res://scripts/effects/flash.gdshader")
const NUMBER := preload("res://scenes/effects/damage_number.tscn")
const BURST := preload("res://scenes/effects/burst.tscn")

var _rules: Dictionary = {}
var _hero: Hero
var _camera: Camera2D
var _creature_flash := ShaderMaterial.new()
var _hero_flash := ShaderMaterial.new()
var _resist_flash := ShaderMaterial.new()
var _numbers := NodePool.new(NUMBER)
var _bursts := NodePool.new(BURST)
## Oldest first.
var _shown_numbers: Array[DamageNumber] = []
## "+2 [ore]" over the Hero's head, oldest first.
var _shown_gains: Array[DamageNumber] = []
## The resources' gain still rising, {node, amounts (resource -> amount, in the
## order first picked up), at}, which the next pile of any resource is added to;
## empty with none.
var _resource_gain: Dictionary = {}
## Those of _shown_numbers that say what an enemy's ability left on someone.
var _shown_words: Array[DamageNumber] = []
var _shown_deaths: Array[Burst] = []
var _shown_pops: Array[Burst] = []
var _shown_rings: Array[Burst] = []
var _shake_until := 0.0
## Game time from which the next blocked blow is shown again.
var _next_block := 0.0
## Numbers shown so far, to spread them sideways.
var _count := 0


func _init() -> void:
	# Above creatures, flyers and the Hero.
	z_index = 5
	_creature_flash.shader = FLASH
	_hero_flash.shader = FLASH
	_resist_flash.shader = FLASH


## Reads feel.json and listens for the Hero being hurt and resisting.
func setup(hero: Hero) -> void:
	_hero = hero
	_camera = hero.get_node_or_null("Camera2D")
	_rules = JsonFile.load_dict(PATH)
	if _rules.is_empty():
		return
	_creature_flash.set_shader_parameter("flash_color", Color(_rules["creature_flash"]["color"] as String))
	_hero_flash.set_shader_parameter("flash_color", Color(_rules["hero_hit"]["color"] as String))
	if not Events.hero_damaged.is_connected(_on_hero_damaged):
		Events.hero_damaged.connect(_on_hero_damaged)
	_resist_flash.set_shader_parameter("flash_color",
			Color(_rules["skill_effects"]["resist"]["color"] as String))
	if not hero.blocked.is_connected(_on_hero_blocked):
		hero.blocked.connect(_on_hero_blocked)
	if not hero.resisted.is_connected(_on_hero_resisted):
		hero.resisted.connect(_on_hero_resisted)
	if not hero.effects.applied.is_connected(_on_hero_affected):
		hero.effects.applied.connect(_on_hero_affected)
	if not hero.effects.applied_to.is_connected(_on_creature_affected):
		hero.effects.applied_to.connect(_on_creature_affected)
	if not hero.effects.changed.is_connected(_tint_hero):
		hero.effects.changed.connect(_tint_hero)
	_tint_hero()


## A creature took damage, whether or not it survived.
func creature_hit(creature: Creature, amount: float) -> void:
	if _rules.is_empty():
		return
	creature.sprite.flash(_creature_flash, _rules["creature_flash"]["seconds"])
	if creature.is_alive():
		AudioDB.play_sfx("sfx/creature/%s/%s" % [creature.creature_id, creature.hit_sound()])
	_number(amount, creature.position, "color")


## A spell it is immune to reached it: "Immune" rises over its head.
func creature_immune(creature: Creature) -> void:
	if _rules.is_empty():
		return
	var rules: Dictionary = _rules["immune_text"]
	var number := _take_number()
	number.show_text(rules["text"], creature.position + Vector2.UP * float(rules["height"]),
			Color(rules["color"] as String), rules["rise"], rules["seconds"], int(rules["scale"]))
	_shown_numbers.append(number)


## The death animation and sound are the creature's own; this adds the burst.
func creature_death(at: Vector2) -> void:
	_burst(_shown_deaths, "death_effect", at)


## An enemy's blow all around landed at a point, reaching radius: for the
## creatures all_around_ring names, a ring spreads out to its edge.
func creature_struck_around(creature: Creature, at: Vector2, radius: float) -> void:
	if _rules.is_empty() or not creature.creature_id in _rules["all_around_ring"]["creatures"]:
		return
	var rules: Dictionary = _rules["all_around_ring"].duplicate()
	rules["radius"] = radius
	var burst: Burst = _shown_rings.pop_front() if _shown_rings.size() >= int(rules["max"]) else _bursts.take(self)
	burst.show_burst(at + Vector2.UP * float(rules["height"]), rules)
	_shown_rings.append(burst)


## Experience was taken in. It makes no sound.
func experience_taken(at: Vector2) -> void:
	_burst(_shown_pops, "experience_pop", at)


## A resource pile was picked up: its amount and icon rise over the Hero's head.
## While resources' gain is still rising, the amount is added to it (beside the
## others, "+250 [gold]  +5 [crystal]") and it starts again where it began, so
## many small piles of one or more resources (a Seer's treasure) read as one
## growing row and never lie over each other.
func resource_taken(resource: String, amount: int) -> void:
	if _rules.is_empty() or _hero == null:
		return
	var rules: Dictionary = _rules["resource_gain"]
	if not rules["enabled"]:
		return
	var gain: DamageNumber
	var at: Vector2
	var amounts: Dictionary = {}
	if not _resource_gain.is_empty() and _resource_gain["node"] in _shown_gains:
		gain = _resource_gain["node"]
		amounts = _resource_gain["amounts"]
		at = _resource_gain["at"]
	else:
		at = Vector2.UP * (float(rules["height"]) + _gain_lift())
		gain = _take_gain()
		_shown_gains.append(gain)
	amounts[resource] = int(amounts.get(resource, 0)) + amount
	var row: Array[Dictionary] = []
	for shown: String in amounts:
		row.append({"amount": amounts[shown], "icon": AssetDB.get_texture("ui/resource_small/" + shown)})
	gain.show_gains(row, at, Color(rules["color"] as String), rules["rise"], rules["seconds"], _hero)
	_resource_gain = {"node": gain, "amounts": amounts, "at": at}


## The amount the gain now rising shows for a resource, or 0 with none.
func gain_shown(resource: String) -> int:
	if _resource_gain.is_empty() or not _resource_gain["node"] in _shown_gains:
		return 0
	return int((_resource_gain["amounts"] as Dictionary).get(resource, 0))


## How many gains rise over the Hero's head now.
func gains_shown() -> int:
	return _shown_gains.size()


## A place on the map raised a spell (the Scholar): the spell's icon, small, and
## a word rise over the Hero's head, among the resources gained.
func spell_upgraded(spell_id: String) -> void:
	if _rules.is_empty() or _hero == null:
		return
	var rules: Dictionary = _rules["spell_upgrade"]
	var gain := _take_gain()
	gain.show_icon_text(rules["text"], Vector2.UP * (float(rules["height"]) + _gain_lift()),
			Color(rules["color"] as String), rules["rise"], rules["seconds"],
			AssetDB.get_texture("spell/" + spell_id), rules["icon_scale"], _hero)
	_shown_gains.append(gain)


## A place on the map changed the Hero's Luck or Morale (the Warrior's Tomb, the
## Idol of Fortune): the stat's small picture and "+1" or "-3" rise over the
## Hero's head, among the resources gained. The picture is
## always the small set's +1 (IMRLS/ILCKS), which
## reads as Morale or Luck whatever the number beside it.
func stat_changed(stat: String, amount: int) -> void:
	if _rules.is_empty() or _hero == null or amount == 0:
		return
	var rules: Dictionary = _rules["stat_change"]
	var kind := stat + "_small"
	var gain := _take_gain()
	gain.show_icon_text("%+d" % amount, Vector2.UP * (float(rules["height"]) + _gain_lift()),
			Color((rules["color_up"] if amount > 0 else rules["color_down"]) as String), rules["rise"], rules["seconds"],
			AssetDB.get_texture(MoraleLuck.icon(kind, 1)), rules["icon_scale"], _hero)
	_shown_gains.append(gain)


# A node for something gained, the oldest making way when resource_gain's max show.
func _take_gain() -> DamageNumber:
	if _shown_gains.size() >= int(_rules["resource_gain"]["max"]):
		var oldest: DamageNumber = _shown_gains.pop_front()
		_forget_gain(oldest)
		return oldest
	return _numbers.take(self)


# A gain's node is done or shows something else now: no resource adds to it.
func _forget_gain(node: DamageNumber) -> void:
	if not _resource_gain.is_empty() and _resource_gain["node"] == node:
		_resource_gain = {}


# How far up a new gain starts, above any still rising, so they don't overlap.
func _gain_lift() -> float:
	var lift := 0.0
	for shown in _shown_gains:
		lift = maxf(lift, shown.rise_so_far() + shown.height())
	return lift


## How many damage numbers show now.
func numbers_shown() -> int:
	return _shown_numbers.size()


## How many bursts show now.
func bursts_shown() -> int:
	return _shown_deaths.size() + _shown_pops.size() + _shown_rings.size()


## Idle and busy effect nodes, for the debug overlay.
func pool_text() -> String:
	return UIText.t("numbers %d used, %d idle; bursts %d used, %d idle") % [
			_numbers.in_use(), _numbers.idle(), _bursts.in_use(), _bursts.idle()]


# Hero.take_damage plays the sound and starts the invulnerability.
func _on_hero_damaged(amount: float) -> void:
	if _hero == null:
		return
	_hero.sprite.flash(_hero_flash, _rules["hero_hit"]["flash_seconds"])
	_number(amount, _hero.position, "hero_color")
	if Settings.camera_shake:
		_shake_until = GameClock.now() + _rules["camera_shake"]["seconds"]


# The Hero's armour stopped much of a blow: a clang, and "Blocked 12" beside them.
# At most one every hero_block.every seconds, so a crowd's blows don't ring on.
func _on_hero_blocked(amount: float, whole: float) -> void:
	if _hero == null or not Settings.blocked_hits_shown or not _rules.has("hero_block"):
		return
	var rules: Dictionary = _rules["hero_block"]
	if amount < whole * float(rules["share"]) or amount < float(rules["least"]) or GameClock.now() < _next_block:
		return
	_next_block = GameClock.now() + float(rules["every"])
	AudioDB.play_sfx(rules["sound"])
	var number := _take_number()
	number.show_text(UIText.t("Blocked %d") % roundi(amount),
			_hero.position + Vector2(float(rules["aside"]), -float(rules["height"])),
			Color(rules["color"] as String), rules["rise"], rules["seconds"], int(rules["scale"]))
	_shown_numbers.append(number)


# An enemy's ability left something on the Hero: its word rises over them, as
# "Immune" does over a creature.
func _on_hero_affected(_id: String, text: String) -> void:
	if _hero != null:
		_effect_word(text, _hero.position)


# The same over one of the Hero's creatures.
func _on_creature_affected(creature: Node2D, text: String) -> void:
	if is_instance_valid(creature):
		_effect_word(text, creature.position)


# Several at once stand in rows, not over each other.
func _effect_word(text: String, at: Vector2) -> void:
	if _rules.is_empty() or not _rules.has("hero_effect_text"):
		return
	var rules: Dictionary = _rules["hero_effect_text"]
	var number := _take_number()
	number.show_text(text, at + Vector2.UP * float(rules["height"]),
			Color(rules["color"] as String), rules["rise"], rules["seconds"], int(rules["scale"]))
	var rows := 1
	var others := _shown_words.duplicate()
	# The lowest first: each row is put on top of the one it would lie over.
	others.sort_custom(func(a: DamageNumber, b: DamageNumber) -> bool: return a.position.y > b.position.y)
	for other: DamageNumber in others:
		if rows < int(rules["rows"]) and number.lies_over(other):
			number.lift(number.position.y - other.position.y + number.height())
			rows += 1
	_shown_words.append(number)
	_shown_numbers.append(number)


# The Hero is tinted for as long as anything is on them.
func _tint_hero() -> void:
	if _hero == null or _hero.sprite == null or not _rules.has("hero_effect_text"):
		return
	_hero.sprite.modulate = Color(_rules["hero_effect_text"]["tint"] as String) if _hero.effects.any() else Color.WHITE


# Resistance: a pale shimmer instead of the red flash.
func _on_hero_resisted() -> void:
	_hero.sprite.flash(_resist_flash, _rules["skill_effects"]["resist"]["seconds"])


# A damage number rising from a point, a little to one side of the last.
func _number(amount: float, at: Vector2, color_key: String) -> void:
	var rules: Dictionary = _rules["damage_numbers"]
	if not rules["enabled"] or not Settings.damage_numbers:
		return
	var number := _take_number()
	# Hits on one spot don't write over each other.
	_count += 1
	var aside := (_count % 3 - 1) * float(rules["spread"])
	number.show_number(amount, at + Vector2(aside, -float(rules["height"])), Color(rules[color_key] as String),
			rules["rise"], rules["seconds"])
	number.pop(float(rules.get("scale", 1.0)), float(rules.get("pop", 1.0)), float(rules.get("pop_seconds", 0.0)))
	_shown_numbers.append(number)


# A free number, or the oldest shown one once damage_numbers.max are up.
func _take_number() -> DamageNumber:
	if _shown_numbers.size() >= int(_rules["damage_numbers"]["max"]):
		var oldest: DamageNumber = _shown_numbers.pop_front()
		_shown_words.erase(oldest)
		return oldest
	return _numbers.take(self)


# A burst of the kind at a point; the oldest makes way once its max show.
func _burst(shown: Array[Burst], kind: String, at: Vector2) -> void:
	if _rules.is_empty():
		return
	var rules: Dictionary = _rules[kind]
	var burst: Burst
	if shown.size() >= int(rules["max"]):
		burst = shown.pop_front()
	else:
		burst = _bursts.take(self)
	burst.show_burst(at + Vector2.UP * float(rules["height"]), rules)
	shown.append(burst)


# Moves the numbers, bursts and gains on, giving back those whose time is up,
# and shakes the camera.
func _process(_delta: float) -> void:
	for i in range(_shown_numbers.size() - 1, -1, -1):
		if not _shown_numbers[i].advance():
			_shown_words.erase(_shown_numbers[i])
			_numbers.release(_shown_numbers[i])
			_shown_numbers.remove_at(i)
	for shown: Array[Burst] in [_shown_deaths, _shown_pops, _shown_rings]:
		for i in range(shown.size() - 1, -1, -1):
			if not shown[i].advance():
				_bursts.release(shown[i])
				shown.remove_at(i)
	for i in range(_shown_gains.size() - 1, -1, -1):
		if not _shown_gains[i].advance():
			_forget_gain(_shown_gains[i])
			_numbers.release(_shown_gains[i])
			_shown_gains.remove_at(i)
	_shake()


# Jitter that dies away. Made from the clock, so the run's random sequence is
# left alone.
func _shake() -> void:
	if _camera == null or _rules.is_empty():
		return
	var rules: Dictionary = _rules["camera_shake"]
	var left := _shake_until - GameClock.now()
	if left <= 0.0:
		_hero.camera_shake = Vector2.ZERO
		return
	var strength: float = rules["intensity"] * left / rules["seconds"]
	var time: float = GameClock.now() * rules["speed"]
	_hero.camera_shake = (Vector2(sin(time * 2.3), cos(time * 3.1)) * strength).round()


# The pools' waiting nodes are not in the tree, so they are freed here.
func _exit_tree() -> void:
	_numbers.clear()
	_bursts.clear()
