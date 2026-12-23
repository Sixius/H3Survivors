class_name ArtAhead
extends Node
## Has art read before a run first shows it (AssetDB.load_ahead), as a creature
## held up the game for 3 to 15 ms the first time it was seen and an effect for
## 2 to 4: the Week's creature and its mini boss, the effects of the Hero's
## spells and of morale and luck, creatures the Hero's spells and Necromancy
## bring, the guards of banks and of the castle the Hero is near, whatever the
## next waves may bring, and late in the Week those the next Week, its boss and
## the boss's escort may be drawn from. It only asks what may come, never rolls
## (Rng) and changes nothing in the game, so the same seed plays the same game
## with or without it. Numbers: feel.json art_ahead.

const ART := "creature/"
const DEMONS := "summon_demons"
## In how many directions the ground round the Hero is looked at.
const WAYS := 8

var _run: Run
var _spawner: Spawner
var _events: WeekMonthEvents
var _rules: Dictionary = {}
var _wait := 0.0
## What was worked out this Week, by what for: it stays the same until the next,
## and going through every creature takes a few milliseconds.
var _known: Dictionary[String, Array] = {}
## The sheets of the Hero's spells by spell, and of morale and luck (""), found
## on disk once a run.
var _sheets: Dictionary[String, Array] = {}


func _init(run: Run, spawner: Spawner, events: WeekMonthEvents) -> void:
	_run = run
	_spawner = spawner
	_events = events
	set_process(false)


## Call once the run's Week has its creature.
func setup() -> void:
	_rules = JsonFile.feel("art_ahead")
	# In the next frame, as the Week's own creatures come in this one.
	_events.week_creature_chosen.connect(func(_creature: Dictionary) -> void:
		_known.clear()
		_wait = 0.0)
	set_process(int(_rules.get("most", 0)) > 0)


func _exit_tree() -> void:
	AssetDB.load_ahead([], 0)


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or _run.hero == null:
		return
	_wait = float(_rules["seconds"])
	AssetDB.watch("ahead list", true)
	AssetDB.load_ahead(wanted(), int(_rules["most"]))
	AssetDB.watch("ahead list", false)


## The art ids of the effects and creatures that may come, the surest and
## soonest first.
func wanted() -> Array[String]:
	var ids: Dictionary[String, bool] = {}
	var add := func(creatures: Array) -> void:
		for creature: Dictionary in creatures:
			if not creature.is_empty():
				ids[ART + creature["id"]] = true
	var week := _spawner.week_creature
	var weeks: Array = [] if week.is_empty() else _once("week", func() -> Array: return [week, _events.upgrade_of(week)])
	add.call(weeks)
	for id: String in effects(_run.hero.spellbook):
		ids[id] = true
	add.call(brought(_run.hero.spellbook, _run.necromancy))
	add.call(demons(_run.allies.army_creatures(), weeks))
	var at := _run.hero.position
	var near := float(_rules["near"])
	for site: MapSite in _run.map_objects.sites:
		if site.position.distance_to(at) <= near:
			for id: String in place_creatures(site):
				ids[ART + id] = true
	var garrison := _run.siege_castle().garrison
	if garrison.near(near):
		add.call(_once("garrison", garrison.roster))
	var week_ends := Calendar.DAYS_PER_WEEK - Calendar.day_of_week() < int(_rules["days"])
	if week_ends:
		add.call(_once("next week", _events.next_week))
	var here := _terrain_at(at)
	# A crowd may bring stacks the Week's waves otherwise don't.
	var crowd := _spawner.crowded() or _spawner.pandora
	add.call(_once("%s, crowd %s" % [here, crowd], _spawner.may_come.bind(here)))
	# The ground the Hero may ride onto next: its creatures come with the first wave there.
	for way in WAYS:
		var there := _terrain_at(at + Vector2.from_angle(TAU * way / WAYS) * near / 2.0)
		if there != here:
			add.call(_once(there, _spawner.locals.bind(there)))
	if week_ends:
		add.call(_once("next escort", _events.next_escort.bind(_known["next week"])))
	var result: Array[String] = []
	result.assign(ids.keys())
	return result


## The sheets of the effects the Hero's spells show, and of morale and luck.
func effects(spells: SpellManager) -> Array[String]:
	if not _sheets.has(""):
		_sheets[""] = AllyManager.EFFECTS.map(func(kind: String) -> String: return AllyManager.EFFECT_ART + kind)
	var ids: Array[String] = []
	ids.append_array(_sheets[""])
	for spell: String in spells.ids():
		if not _sheets.has(spell):
			_sheets[spell] = AssetDB.folders_in("spell/" + spell)
		ids.append_array(_sheets[spell])
	return ids


## The entries of the creatures the Hero's spells (Elementals) and Necromancy
## bring; {} for a spell that brings none.
static func brought(spells: SpellManager, necromancy: Necromancy) -> Array:
	var creatures: Array = spells.ids().map(func(id: String) -> Dictionary: return spells.get_spell(id).summoned())
	if necromancy.power() > 0.0:
		creatures.append(necromancy.raised_creature())
	return creatures


## The entry of the Demon that Pit Lords raise from the dead, for one in the
## Hero's army or among the Week's creatures (entries). Pit Lords of a castle or
## a ground come with their Town's Demons anyway.
static func demons(army: Array, weeks: Array) -> Array:
	var creatures: Array = []
	if army.any(func(creature: Dictionary) -> bool: return DEMONS in AllyAbilities.of(creature["id"])):
		creatures.append(EnemyAbilities.raw_of(AllyAbilities.entry(DEMONS)["creature"]))
	if weeks.any(func(creature: Dictionary) -> bool: return DEMONS in EnemyAbilities.of(creature["id"])):
		creatures.append(EnemyAbilities.raw_of(EnemyAbilities.entry(DEMONS)["creature"]))
	return creatures


# The answer to a question that holds for the Week, asked only once in it.
func _once(what: String, ask: Callable) -> Array:
	if not _known.has(what):
		_known[what] = ask.call()
	return _known[what]


func _terrain_at(at: Vector2) -> String:
	return _run.map.terrain_of(_run.map.cell_at(at))


## The creatures a place on the map may set out: a bank's guards and reward,
## and those a Freelancer's Guild has offered.
static func place_creatures(site: MapSite) -> Array[String]:
	var ids: Array[String] = []
	var effect: Dictionary = site.entry.get("effect", {})
	if site.state.get("beaten", false):
		return ids
	for field: String in ["guard", "upgraded_guard", "reward_creature"]:
		if effect.get(field) is String:
			ids.append(effect[field])
	for level: Variant in effect.get("levels", []):
		if level is Dictionary:
			for id: String in level.get("stacks", {}):
				if not id in ids:
					ids.append(id)
	for offer: Dictionary in site.state.get("offers", []):
		ids.append(offer["id"])
	return ids
