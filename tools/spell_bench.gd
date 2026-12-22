extends AutoplayBot
## One spell against a crowd that never thins, in one line for
## tools/spell-measure.ps1. Its options, beside the bot's own (--seed,
## --difficulty, --town, --hero, --slot, --grails):
##
##   --spell=<id>       the only spell in the Spellbook; none for the base run
##   --spell-level=<n>  1 Basic to 4 Ultimate (4 needs --grails)
##   --foes=<town>      whose creatures the crowd is made of
##   --week=<n>         the Week the army has grown to
##   --level=<n>        the Hero's level by then
##   --for=<n>          seconds measured
##   --toughness=<n>    the crowd's Hit Points, times this: with creatures that
##                      fall to one blow, more damage would only be wasted
##   --ride             the Hero rides in a circle instead of standing still:
##                      fairer to spells that stop or slow enemies (Blind), as a
##                      standing Hero's army waits for enemies that never come
##
## The Hero has the same army, level and skills for every spell of a
## seed, so runs differ by the spell (and by what it does to the dice after it).
## Each fallen creature is replaced by one of its kind. No waves, no Days, no
## Experience: the army stays as it is. The Hero can be hurt and gets full Hit
## Points back below half, so harm can be counted and Cure has wounds to heal.

## The crowd: how many of each creature level, 1 to 7.
const CROWD: Array[int] = [10, 8, 7, 6, 4, 3, 2]
## How far from the Hero the crowd starts and comes back, in pixels.
const RING := Vector2(260, 360)
## Frames for the skipped Weeks and the level-ups to work through.
const SETTLE_FRAMES := 3
## The Hero's share of Hit Points below which they are filled up again.
const REFILL_BELOW := 0.5
## With --ride, how fast the way ridden turns, in radians a second.
const RIDE_TURN := 0.5
## Skills that would change the test itself: Tactics freezes the crowd.
const NO_SKILLS: Array[String] = ["tactics"]

var _given: Dictionary = {}
var _measuring := false
var _began := 0.0
var _settling := SETTLE_FRAMES
## The crowd's places: {raw, creature, serial}.
var _places: Array[Dictionary] = []
var _spell: SpellBase = null
var _last_cast := -INF
var _casts := 0
var _spent := 0.0
var _harm := 0.0
var _hits := 0
var _healed := 0.0
var _defeated_before := 0


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		_given[argument.trim_prefix("--").get_slice("=", 0)] = argument.get_slice("=", 1)
	super()


func _begin() -> void:
	await super()
	if _run == null or _run.hero == null:
		return
	_run.set_spawning(false)
	_run.hero.invulnerable = true
	Calendar.skip_to((int(_given.get("week", "5")) - 1) * Calendar.DAYS_PER_WEEK + 1)
	Calendar.stop()
	while _run.experience.level < int(_given.get("level", "16")):
		_run.experience.gain(ceilf(_run.experience.threshold(_run.experience.level + 1) - _run.experience.experience))


func _process(delta: float) -> void:
	super(delta)
	if _done or _run == null or _run.hero == null or GameClock.is_paused():
		return
	if not _measuring:
		_settling -= 1
		if _settling <= 0 and _run.level_up_offers().is_empty():
			_start()
		return
	var hero := _run.hero
	if hero.hp < hero.max_hp() * REFILL_BELOW:
		hero.hp = hero.max_hp()
	if _spell != null and _spell.last_cast > _last_cast:
		_last_cast = _spell.last_cast
		_casts += 1
		_spent += _spell.mana_cost()
	_fill_places()
	if GameClock.now() - _began >= float(_given.get("for", "60")):
		_end("done")


# The level-ups are chosen: the field is cleared, the Spellbook holds only the
# spell measured, and the counting begins.
func _start() -> void:
	for creature in SpatialGrid.all().duplicate():
		if creature.is_alive():
			creature.vanish()
	_run.experience.process_mode = Node.PROCESS_MODE_DISABLED
	var hero := _run.hero
	for id: String in hero.spellbook.ids().duplicate():
		hero.spellbook.remove(id)
	if not _learn(str(_given.get("spell", ""))) or not _set_places():
		_done = true
		_quit(1)
		return
	hero.invulnerable = false
	hero.hp = hero.max_hp()
	hero.spellbook.fill_mana()
	hero.hurt.connect(func(amount: float, _source: String) -> void:
		_harm += amount
		_hits += 1)
	hero.healed.connect(func(amount: float, _source: String) -> void: _healed += amount)
	DamageTally.reset()
	_defeated_before = _run.creatures_defeated()
	_began = GameClock.now()
	_measuring = true
	_fill_places()


# Puts the spell in the Spellbook at the level asked for. Set, not raised, so a
# level Wisdom gives can't take it past that. True with no spell to learn.
func _learn(id: String) -> bool:
	if id.is_empty():
		return true
	var level := int(_given.get("spell-level", "1"))
	var book := _run.hero.spellbook
	if not book.acquire(id):
		printerr("spell bench: can't learn '%s'" % id)
		return false
	_spell = book.get_spell(id)
	if level < 1 or level > SpellBase.top_level(_spell.data):
		printerr("spell bench: '%s' has no level %d here" % [id, level])
		return false
	_spell.level = level
	return true


# The crowd's places: each level's creatures of the Town by turns.
func _set_places() -> bool:
	var foes := str(_given.get("foes", "castle"))
	var pool := ContentFilter.creatures(foes)
	for i in CROWD.size():
		var kinds := pool.filter(func(raw: Dictionary) -> bool: return int(raw["level"]) == i + 1)
		if kinds.is_empty():
			printerr("spell bench: no level %d creatures in '%s'" % [i + 1, foes])
			return false
		for j in CROWD[i]:
			_places.append({"raw": kinds[j % kinds.size()], "creature": null, "serial": -1})
	return true


# Sends a creature to each place whose own has fallen. The pool gives nodes out
# again, so the serial says whether it is still the same one.
func _fill_places() -> void:
	for place in _places:
		var creature: Creature = place["creature"]
		if creature != null and creature.serial == place["serial"] and creature.is_alive():
			continue
		var stats := EnemyFactory.create(place["raw"])
		EnemyFactory.join_crowd(stats)
		stats["hit_points"] = float(stats["hit_points"]) * float(_given.get("toughness", "10"))
		var at := _run.hero.position + Vector2.from_angle(Rng.randf() * TAU) * lerpf(RING.x, RING.y, Rng.randf())
		creature = _run.spawn_creature(stats, at)
		place["creature"] = creature
		place["serial"] = creature.serial


# The Hero stands still, or with --ride rides round in a circle.
func _best_direction() -> Vector2:
	if not _measuring or not _given.has("ride"):
		return Vector2.ZERO
	return Vector2.from_angle(GameClock.now() * RIDE_TURN)


# Skills before spells, which the bench takes out again.
func _worth(offer: Dictionary) -> float:
	if offer["kind"] == "spell" or offer["id"] in NO_SKILLS:
		return -2.0
	return super(offer)


func _on_run_ended(_result: String, _stats: Dictionary) -> void:
	_end("slain")


func _end(how: String) -> void:
	if _done:
		return
	_done = true
	_steer(Vector2.ZERO)
	var by_spells := 0.0
	var by_army := 0.0
	for source: String in DamageTally.totals:
		if source.begins_with("spell/"):
			by_spells += DamageTally.totals[source]
		else:
			by_army += DamageTally.totals[source]
	print("SPELL %s" % JSON.stringify({"spell": _given.get("spell", ""), "level": int(_given.get("spell-level", "0")),
			"foes": _given.get("foes", "castle"), "hero": _run.hero.hero_id, "difficulty": Settings.difficulty,
			"seed": Rng.current_seed, "end": how, "seconds": GameClock.now() - _began, "army": by_army,
			"spells": by_spells, "defeated": _run.creatures_defeated() - _defeated_before, "casts": _casts,
			"mana": _spent, "harm": _harm, "hits": _hits, "healed": _healed, "hit_points": _run.hero.max_hp()}))
	_quit(0)
