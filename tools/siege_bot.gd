extends AutoplayBot
## The balance bot fights one siege and prints a line about it, for
## tools/siege-measure.ps1. Its options, beside the bot's own (--seed,
## --difficulty, --town, --hero, --slot):
##
##   --castle=<town>    whose castle it is
##   --week=<n>         the Week it is besieged in
##   --level=<n>        the Hero's level by then, its choices the bot's
##   --outside=<n>      seconds under the walls before the west side falls
##   --limit=<n>        seconds after which it gives up
##
## It also gives the Experience those slain were worth and the levels that brings.
##
## The Hero comes with full Hit Points and mana and the army the Weeks brought,
## stands where the west catapults stand, then goes in by the west side and
## holds the keep. No waves come, so all that is lost is lost to the castle.

const START_HEALTH_WAIT := 3

var _given: Dictionary = {}
var _besieging := false
var _began := 0.0
var _broken := false
var _lost := 0.0
var _shot_lost := 0.0
var _defeated_before := 0
## Experience the slain were worth so far, those of the castle's fall too.
var _slain_worth := 0.0
var _settling := START_HEALTH_WAIT


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		_given[argument.trim_prefix("--").get_slice("=", 0)] = argument.get_slice("=", 1)
	SiegeRules.town_choice = _given.get("castle", "castle")
	super()


func _begin() -> void:
	await super()
	if _run == null or _run.hero == null:
		return
	_run.set_spawning(false)
	_run.hero.invulnerable = true
	_run.siege_castle().keep.taken.connect(_end.bind("taken"))
	_run.hero.hurt.connect(func(amount: float, source: String) -> void:
		if _besieging:
			_lost += amount
			if source.begins_with("shot/"):
				_shot_lost += amount)
	Events.creature_died.connect(func(_id: String, _at: Vector2, xp: int) -> void:
		if _besieging:
			_slain_worth += xp)
	Calendar.skip_to((int(_given.get("week", "5")) - 1) * Calendar.DAYS_PER_WEEK + 1)
	while _run.experience.level < int(_given.get("level", "20")):
		_run.experience.gain(ceilf(_run.experience.threshold(_run.experience.level + 1) - _run.experience.experience))


func _process(delta: float) -> void:
	super(delta)
	if _done or _run == null or _run.hero == null or GameClock.is_paused():
		return
	if not _besieging:
		_settling -= 1
		if _settling <= 0 and _run.level_up_offers().is_empty():
			_besiege()
		return
	var passed := GameClock.now() - _began
	if not _broken and passed >= float(_given.get("outside", "20")):
		_broken = true
		for section in _run.siege_castle().sections_of("west"):
			_run.siege_castle().set_state(section, SiegeCastle.DESTROYED)
	if passed >= float(_given.get("limit", "180")):
		_end("given up")


# The level-ups are chosen: whatever the skipped Weeks brought goes, and the
# Hero comes up to the castle as good as new.
func _besiege() -> void:
	for creature in SpatialGrid.all().duplicate():
		if creature.is_alive():
			creature.vanish()
	var hero := _run.hero
	hero.position = _camp()
	hero.invulnerable = false
	hero.hp = hero.max_hp()
	hero.spellbook.fill_mana()
	_defeated_before = _run.creatures_defeated()
	_began = GameClock.now()
	_besieging = true


# The middle one of the west catapults' places.
func _camp() -> Vector2:
	return _run.siege_castle().catapults.site_points()[1]


# Its camp until the walls are down, then the keep, by the way that is open.
func _goal(_threats: Array[Creature]) -> Vector2:
	var hero := _run.hero
	if not _besieging or not _broken:
		return _camp() if hero.position.distance_to(_camp()) > 60.0 else Vector2.INF
	var castle := _run.siege_castle()
	if castle.keep.at_keep():
		return Vector2.INF
	var door := castle.garrison.door
	return hero.position + hero.map.siege_ground.steer(hero.position, door, hero.position.direction_to(door), true) * 100.0


func _on_run_ended(_result: String, _stats: Dictionary) -> void:
	_end("slain")


func _end(how: String) -> void:
	if _done:
		return
	_done = true
	_steer(Vector2.ZERO)
	var most := _run.hero.max_hp()
	print("SIEGE %s" % JSON.stringify({"castle": _given.get("castle", "castle"), "difficulty": Settings.difficulty,
			"seed": Rng.current_seed, "end": how, "seconds": GameClock.now() - _began, "lost": _lost / most,
			"shots": _shot_lost / most, "left": maxf(_run.hero.hp, 0.0) / most, "hit_points": most,
			"defeated": _run.creatures_defeated() - _defeated_before, "standing": _run.siege_castle().garrison.members().size(),
			"flag": _run.siege_castle().keep.progress, "worth": _slain_worth, "levels": _levels_gained()}))
	_quit(0)


# How many levels the Experience of all it slew, lying or picked up, brings the
# Hero from the level it came with.
func _levels_gained() -> float:
	var came := int(_given.get("level", "20"))
	var total := _run.experience.threshold(came) + _slain_worth * _run.hero.stats.get_stat("xp_mult")
	var level := came
	while total >= _run.experience.threshold(level + 1):
		level += 1
	var low := _run.experience.threshold(level)
	return level - came + (total - low) / (_run.experience.threshold(level + 1) - low)
