class_name SpellScrolls
extends Node2D
## Eagle Eye: a defeated shooting creature may drop a Spell Scroll. Riding over
## it uses it up: it casts one random spell of a spell level up to
## scroll_spell_level once, for no mana (SpellManager.cast_from_scroll; in place of raising a known spell). With nothing to cast at, it
## turns into Experience, so it is never wasted. A scroll within pull_radius of
## the Hero flies to them, faster the longer it flies; the others stay where
## they fell until the Hero comes that near.

const BALANCE_PATH := "res://data/balance.json"
const ART := "artifact/spell_scroll"
const SOUND := "sfx/scroll"
## A flying scroll's speed, kept on its sprite.
const FLYING := &"flying_speed"

## Scrolls read this run, for the end screen.
var read_count := 0
## Shows a message, such as Run.announce.
var announce: Callable = func(_text: String) -> void: pass

var _hero: Hero
var _experience: ExperienceManager
var _rules: Dictionary = {}
var _scrolls: Array[Sprite2D] = []


## Starts a run with no scrolls lying.
func setup(hero: Hero, experience: ExperienceManager) -> void:
	_hero = hero
	_experience = experience
	read_count = 0
	for scroll in _scrolls:
		scroll.queue_free()
	_scrolls.clear()
	var rules: Variant = JsonFile.load_field(BALANCE_PATH, "skills")
	_rules = rules["scrolls"] if rules is Dictionary else {}


## Connect to each creature's died signal.
func on_creature_died(creature: Creature) -> void:
	# Eagle Eye artifacts add to the skill and never give it.
	var chance := _hero.stats.get_stat("scroll_chance") \
			if _hero != null and _hero.skills.level("eagle_eye") > 0 else 0.0
	if chance <= 0.0 or not "ranged" in creature.flags or Rng.randf() >= chance:
		return
	var at := creature.position
	if _hero.map != null:
		at = _hero.map.clamp_inside(at, _hero.map.tile)
	drop(at)


## Lays a scroll on the ground at a point.
func drop(at: Vector2) -> void:
	var scroll := Sprite2D.new()
	scroll.texture = AssetDB.get_texture(ART)
	var size := scroll.texture.get_size()
	scroll.scale = Vector2.ONE * float(_rules.get("size", 22.0)) / maxf(maxf(size.x, size.y), 1.0)
	scroll.position = at
	add_child(scroll)
	_scrolls.append(scroll)


## How many scrolls lie on the ground.
func lying() -> int:
	return _scrolls.size()


# Sets the scrolls near enough flying to the Hero and reads every one that arrives.
func _process(delta: float) -> void:
	if _hero == null or not _hero.is_alive():
		return
	var reach := float(_rules.get("radius", 10.0)) + _hero.stats.get_stat("pickup_radius")
	var pull := float(_rules.get("pull_radius", 0.0))
	for i in range(_scrolls.size() - 1, -1, -1):
		var scroll := _scrolls[i]
		if scroll.has_meta(FLYING) or scroll.position.distance_to(_hero.position) <= pull:
			var speed: float = scroll.get_meta(FLYING, 0.0) + float(_rules.get("pull_acceleration", 0.0)) * delta
			scroll.set_meta(FLYING, speed)
			scroll.position = scroll.position.move_toward(_hero.position, speed * delta)
		if _scrolls[i].position.distance_to(_hero.position) <= reach:
			_scrolls[i].queue_free()
			_scrolls.remove_at(i)
			read()


## What a Scroll does when taken. Returns its message.
func read() -> String:
	read_count += 1
	AudioDB.play_sfx(SOUND)
	var limit := int(_hero.stats.get_stat("scroll_spell_level"))
	var cast := _hero.spellbook.cast_from_scroll(limit, float(_rules.get("linger", 0.0)))
	var text := UIText.t("Spell Scroll: you cast %s") % cast
	if cast.is_empty():
		var amount := float(_rules.get("experience", 0.0))
		_experience.gain(amount * _hero.stats.get_stat("xp_mult"), "scroll")
		text = UIText.t("Spell Scroll: nothing to cast at, +%d Experience") % roundi(amount)
	announce.call(text)
	return text
