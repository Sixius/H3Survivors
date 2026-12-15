# gdlint: disable=max-public-methods
class_name Run
extends Node2D
## One run: the ground, the Hero, their allies, the enemies and what sends them.

signal exit_requested
signal new_game_requested
## The end screen's Towns: leave the run for the Towns screen.
signal towns_requested
signal restart_requested(hero_id: String)
## An enemy arrived.
signal creature_spawned(creature: Creature)

const BALANCE_PATH := "res://data/balance.json"
const HERO := preload("res://scenes/hero.tscn")
const CREATURE := preload("res://scenes/creature.tscn")
const PAUSE_SOURCE := "run_menu"
const DEBUG_SOURCE := "debug_command"
## Pixels round a place's picture where no artifact lands.
const DROP_PLACE_MARGIN := 20.0
## How often the boss music looks for a boss on screen, in seconds.
const BOSS_CHECK_SECONDS := 0.25
const END_SOURCE := "run_end"
const PORTAL_SOURCE := "town_portal"
const LEVEL_SOURCE := "level_up"
const HERO_SOURCE := "hero_screen"
const BOOK_SOURCE := "spell_book"
const CHEST_SOURCE := "chest"
const PLACE_SOURCE := "map_object"
const PUZZLE_SOURCE := "puzzle"
const CHEST_WINDOW := preload("res://ui/chest_window.gd")
const BLACKSMITH_WINDOW := preload("res://ui/blacksmith_window.gd")
const LEVEL_UP := preload("res://ui/level_up_screen.tscn")
const HUD := preload("res://ui/hud.tscn")
const HERO_SCREEN := preload("res://ui/hero_screen.gd")
const SPELL_BOOK := preload("res://ui/spell_book.gd")
const SYSTEM_OPTIONS := preload("res://ui/system_options.tscn")
const UNIVERSITY_WINDOW := preload("res://ui/university_window.gd")
const MARKET_WINDOW := preload("res://ui/market_window.gd")
const ARTIFACT_MARKET_WINDOW := preload("res://ui/artifact_market_window.gd")
const RECRUIT_WINDOW := preload("res://ui/recruit_window.gd")
const DEFEAT := preload("res://ui/defeat_screen.tscn")
const VICTORY := preload("res://ui/victory_screen.tscn")
const REVEAL_PUZZLE := preload("res://scripts/map_objects/behaviors/reveal_puzzle.gd")

var hero: Hero
## The Secondary Hero riding beside the Hero, only for show; null without one.
var companion: HeroCompanion
var allies := AllyManager.new()
## Surviving this many Days wins. start() sets it from balance.json. It also
## sets Calendar.pace, so a longer run stretches the enemies' curve.
var victory_days := 84:
	set(days):
		victory_days = days
		Calendar.pace = minf(float(TavernGoals.usual_days()) / maxi(days, 1), 1.0)
var experience := ExperienceManager.new()
var resources := ResourceManager.new()
var chests := ChestManager.new()
var map_objects := MapObjectManager.new()
## Digging for the Grail, the holes left and the Grail carried.
var grail_hunt := GrailHunt.new()
## The Tavern's goal for this run (TavernGoals); inactive for a plain survival.
var victory_goal := VictoryGoal.new()
## The Artifact hunt's find, hopping out of the hole to be picked up.
var artifact_drops := ArtifactDrops.new()
## Rewards dropped so far, so each hops its own way.
var _reward_drops := 0
## Artifacts bought at a Black Market this run, each with a scatter of its own.
var _bought_drops := 0
## The Day Pandora's Box was opened (0 while shut), and how many times each Day
## from it counts in the score.
var pandora_day := 0
var pandora_mult := 1.0
var effects := FeelEffects.new()
## Secondary skills that act in the run.
var tactics := Tactics.new()
var scrolls := SpellScrolls.new()
var ballista := Ballista.new()
## The Weaponsmith's second Ballista.
var ballista_2 := Ballista.new()
## Expert Ballistics' catapult, riding with the Hero.
var field_catapult := FieldCatapult.new()
var diplomacy := Diplomacy.new()
var necromancy := Necromancy.new()
## What happened, for balancing (the run's stats' "log").
var log := RunLog.new()

var map := WorldMap.new()
## The run's debug console commands.
var debug: RunDebug

var _ground := TerrainGround.new()
## The enemy castle, if the map has one: its moat on the ground, its walls with the units.
var _siege := SiegeCastle.new()
## The castle's siege music plays (near the castle, until it is taken).
var _siege_music := false
## When the Hero last rode out of the castle's reach with the siege music on
## (it lingers; INF while not out), and when the combat music last came back
## (the siege music waits before it starts again; -INF for never).
var _siege_left_at := INF
var _siege_music_stopped_at := -INF
## Times the siege music has given way this run: each makes the wait before it
## may start again longer (music.again_growth).
var _siege_music_stops := 0
## A boss is on screen, or was lately (its tune has played), and when a boss
## was last seen on screen.
var _boss_music := false
var _boss_seen_at := -INF
var _boss_checked_at := -INF
## The siege stats of the Town's special buildings are on (TownSpecials), and
## when that was last looked at.
var _town_siege := false
var _town_siege_checked_at := -INF
## Times the combat playlist came back after the siege music, for a fresh order.
var _music_returns := 0
## feel.json combat_music, read when the run's music starts; {} until then.
var _music_rules := {}
## What the run's music plays: "combat", a terrain id (Options' Run music on
## Terrain), or "" before it starts. The terrain the Hero is on that isn't
## yet the one playing, and since when.
var _run_music := ""
var _terrain_seen := ""
var _terrain_since := 0.0
## Hero and creatures, drawn in order of height on screen. Stays at the origin,
## which SpatialGrid relies on.
var _units := Node2D.new()
var _ui := CanvasLayer.new()
var _creatures := NodePool.new(CREATURE)
## Updates the creatures taken from the pool, all in one loop.
var _driver := CreatureDriver.new()
var _shots := EnemyShots.new()
var _spawner := Spawner.new()
var _events := WeekMonthEvents.new()
var _announcement := Label.new()
## A short word as plain text over the Hero's head (the Hill Fort's "No creatures to upgrade").
var hero_note := HeroNote.new()
## The Hero has fallen and its last moment plays, before the Defeat screen.
var _dying := false
## Whether the winning moment is playing, before the Victory screen.
var _winning := false
## The screen when the winning moment began: what lies in it is swept in.
var _sweep_view := Rect2()
var _announced_until := 0.0
## GameClock's time of the last announcement.
var _announced_at := -INF
var _creatures_defeated := 0
## Creatures taken so far, numbering each (Creature.serial).
var _creatures_taken := 0
## How the run stood at each Day, for the statistics.
var _history: Array[Dictionary] = []
## Levels reached but not yet chosen for, oldest first.
var _pending_levels: Array[int] = []
var _level_screen: Control
var _offers: Array = []
## Level-up rerolls and skill banishes left in this run, from the research of
## the Hero's Town's Mage Guild (MageGuild).
var rerolls_left := 0
var banishes_left := 0
## Ids of the skills banished in this run: never offered again.
var banished: Array[String] = []
## The level now being chosen for, the ids turned down at it by a reroll or
## banish, and the redraws so far in the run (each rolls its own way).
var _level_shown := 0
var _rejected: Array[String] = []
var _redraws := 0
## Set by a debug command: one-choice level-ups take their choice with
## no window for the rest of this run.
var skip_single_level_ups := false
## Opened chests still to be chosen from, oldest first.
var _pending_chests: Array[Dictionary] = []
var _chest_window: CHEST_WINDOW
## Places on the map whose windows wait their turn, as [site, request], oldest first.
var _pending_places: Array[Array] = []
var _place_window: MapObjectWindow
## The Prison's show, which takes a place window's turn.
var _prison_show: PrisonShow
## The Seer's map in the spell book, which takes a place window's turn.
var _seer_window: SeerMapWindow
## The War Machine Factory's shop (the Town Blacksmith's window), centred in
## its holder; it takes a place window's turn.
var _place_shop: Control
## The puzzle map: after an Obelisk (taking a place window's turn), or from its key.
var _puzzle_window: PuzzleWindow
## Opened from an Obelisk, so closing it answers the place.
var _puzzle_for_place := false
## The land around the Grail, drawn once for the puzzle window.
var _puzzle_picture := PuzzlePicture.new()
## The Seer's maps, by dig spot, each drawn when first shown.
var _seer_pictures: Dictionary[Vector2i, PuzzlePicture] = {}
var _hud: Control
var _options: Control
var _hero_screen: Control
## Only when opened straight from the run.
var _spell_book: Control
var _end_screen: Control
## Ultimate Town Portal's choice of Town, while it is open.
var portal_window: TownPortalWindow
var _portal_asks_after := 0.0
## Holds riding keys back for a moment as a window pops up by itself.
var _input_guard := PopupInputGuard.new()


func _ready() -> void:
	# Below the flat spell effects, which sit just under the units.
	_ground.z_index = -10
	add_child(_ground)
	_siege.z_index = -5
	add_child(_siege)
	_units.y_sort_enabled = true
	add_child(_units)
	# Right after the units, where the creatures used to be updated in the tree's order.
	add_child(_driver)
	add_child(_ui)
	add_child(_input_guard)
	_ui.child_entered_tree.connect(_on_window_added)
	add_child(_shots)
	_shots.setup(_units)
	add_child(_spawner)
	_spawner.set_process(false)
	add_child(_events)
	add_child(allies)
	add_child(experience)
	add_child(resources)
	add_child(chests)
	chests.opened.connect(_on_chest_opened)
	add_child(map_objects)
	# Holes lie on the ground, under the castle and the units.
	grail_hunt.z_index = -8
	add_child(grail_hunt)
	grail_hunt.announce = announce
	grail_hunt.artifacts_found.connect(_on_artifacts_found)
	grail_hunt.grail_dug_up.connect(_on_grail_dug_up)
	grail_hunt.dig_up = map_objects.dig_up
	grail_hunt.has_quest = func() -> bool: return not map_objects.dig_quests().is_empty()
	# Their shadows on the ground, just above the holes.
	artifact_drops.z_index = -7
	add_child(artifact_drops)
	artifact_drops.collect = _take_dug_artifact
	artifact_drops.collect_pile = resources.take_pile
	artifact_drops.collect_grail = grail_hunt.take_grail
	# Off places' pictures, with room for the artifact's own (about a box wide).
	artifact_drops.on_place = func(at: Vector2) -> bool: return map_objects.on_body(at, DROP_PLACE_MARGIN)
	map_objects.window_requested.connect(_on_place_window)
	map_objects.announce = announce
	map_objects.note = hero_note.show_text
	add_child(effects)
	experience.collected_at.connect(effects.experience_taken)
	resources.picked_up.connect(effects.resource_taken)
	add_child(tactics)
	_units.add_child(scrolls)
	_units.add_child(ballista)
	ballista_2.second = true
	_units.add_child(ballista_2)
	_units.add_child(field_catapult)
	add_child(diplomacy)
	add_child(necromancy)
	necromancy.announce = announce
	scrolls.announce = announce
	diplomacy.dismiss = dismiss_creature
	_announcement.theme = UIKit.theme()
	_announcement.theme_type_variation = &"HommTitle"
	_announcement.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_announcement.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_announcement.offset_top = 70.0
	_ui.add_child(_announcement)
	_ui.add_child(hero_note)
	Events.creature_died.connect(_on_creature_died)
	Events.level_up.connect(_on_level_up)
	Events.day_started.connect(_on_day_started)
	Events.week_started.connect(_on_week_started_for_town)
	debug = RunDebug.new(self)
	add_child(debug)
	debug.register()


## Call after the run is in the tree.
func start(hero_id: String) -> void:
	# Edits to the data files apply from here.
	JsonFile.forget()
	Rng.start_run()
	GameClock.reset()
	# Damage by creature and spell, for the end screen.
	DamageTally.reset()
	DamageTally.enabled = true
	# Damage the Hero took and healed, for the end screen's Damage taken.
	HurtTally.reset()
	HurtTally.enabled = true
	var data := HeroData.find(hero_id)
	if data.is_empty():
		exit_requested.emit()
		return
	hero = HERO.instantiate()
	_units.add_child(hero)
	# Ultimate Heroes: the Secondary Hero chosen on New Game brings their own.
	var secondary := SecondaryHero.for_run(hero_id)
	hero.setup(data, secondary)
	hero_note.setup(hero)
	# The artifacts of the Town's preset chosen in the Artifacts screen.
	hero.artifacts.wear(SaveData.artifact_preset(hero.town, SaveData.chosen_artifact_preset(hero.town)))
	# The war machines bought at a Blacksmith, for this run only.
	# A Ballista bought by a Hero who starts with their own is paid back.
	var brought := WarMachines.refund_own(hero, SaveData.take_war_machines())
	WarMachines.equip(hero, brought[0])
	var ballista_refund: Dictionary = brought[1]
	# Mana: the difficulty's share (less than none above Normal) and the home
	# Town's Mage Guild.
	hero.stats.add_modifier("difficulty", "mana_regen", "flat",
			Settings.difficulty_multipliers().get("mana_regen", 0.0))
	hero.stats.add_modifier("mage_guild", "mana_regen", "flat",
			TownRules.standing_total(hero.town, "mana_regen"))
	# The Town's special buildings' lasting stats.
	TownSpecials.apply_start(hero)
	# And what was researched there.
	rerolls_left = int(MageGuild.total(hero.town, "rerolls"))
	banishes_left = int(MageGuild.total(hero.town, "banishes"))
	hero.defeated.connect(_on_hero_defeated)
	ContentFilter.reload()
	CreatureBehavior.forget_rules()
	AllyManager.forget_rules()
	MoraleLuck.forget_rules()
	EnemyAbilities.reset()
	AllyAbilities.reset()
	EnemyAbilities.spawn = spawn_creature
	# The Hero starts on their own Town's native terrain.
	# A Hero moved to another Town by the Ultimate Town Portal still starts on
	# their home Town's terrain (native to the Hero).
	var home := ContentFilter.creatures(HeroData.home_town(data))
	SiegeRules.run_town = SiegeRules.pick_town(Rng.current_seed, SaveData.towns_unlocked(),
			SaveData.last_siege_town(), hero.town)
	if SiegeRules.run_town != SaveData.last_siege_town():
		SaveData.set_last_siege_town(SiegeRules.run_town)
		SaveData.save()
	map.generate(Rng.current_seed, ContentFilter.native_terrain(home[0]) if not home.is_empty() else "")
	hero.map = map
	_ground.show_map(map, Rng.current_seed)
	_puzzle_picture.setup(map, Rng.current_seed)
	add_child(_puzzle_picture)
	_siege.setup(map, _units, hero)
	_siege.catapults.announce = announce
	_siege.keep.announce = announce
	_siege.garrison.spawn = spawn_creature
	_siege.garrison.allies = allies
	_siege.garrison.shots = _shots
	_spawner.share = _siege.garrison.wave_share
	_siege.keep.taken.connect(_on_castle_taken)
	allies.setup(hero, _units)
	if not secondary.is_empty() and SaveData.secondary_hero_joins():
		companion = HeroCompanion.new()
		_units.add_child(companion)
		companion.setup(hero, secondary["id"])
	hero.spellbook.allies = allies
	hero.spellbook.leave_run = _open_town_portal
	hero.spellbook.click_first = func(spot: Vector2) -> bool:
		return Scouting.click(hero, spot, [resources, artifact_drops, chests], map_objects)
	experience.setup(hero, _units)
	resources.setup(hero, _units)
	chests.setup(hero, _units)
	map_objects.spawn = spawn_creature
	map_objects.give_artifact = give_artifact
	map_objects.spell_upgraded = effects.spell_upgraded
	map_objects.stat_changed = effects.stat_changed
	map_objects.reveal_map = reveal_map
	map_objects.drop_artifact = func(id: String, at: Vector2) -> void:
		_bought_drops += 1
		var ids: Array[String] = [id]
		artifact_drops.spawn(at, ids, hash([Rng.current_seed, "bought", _bought_drops]))
	map_objects.open_pandora = open_pandora
	map_objects.lay_pile = func(resource: String, amount: int, at: Vector2) -> void:
		resources.drop(resource, amount, at, true)
	map_objects.drop_piles = func(piles: Array[Dictionary], at: Vector2, number: int) -> void:
		artifact_drops.spawn_piles(at, piles, Rng.current_seed, str(number))
	map_objects.setup(hero, _units, allies, resources, experience)
	chests.blocked = map_objects.covers.bind(1)
	var hunt_kind := REVEAL_PUZZLE.hunt_kind(hero.town)
	grail_hunt.setup(hero, map, map_objects.obelisks().y > 0,
			hunt_kind == REVEAL_PUZZLE.ARTIFACT_HUNT)
	artifact_drops.setup(hero, _units, map.tile)
	_setup_victory_goal()
	effects.setup(hero)
	tactics.setup(hero, _ui, _announcement.offset_top + JsonFile.feel("skill_effects")["tactics"]["below"])
	scrolls.setup(hero, experience)
	ballista.setup(hero)
	ballista_2.setup(hero)
	ballista.partner = ballista_2
	ballista_2.partner = ballista
	field_catapult.ballista = ballista
	field_catapult.keep_clear_of = [ballista_2]
	ballista.keep_clear_of = [ballista_2, field_catapult]
	ballista_2.keep_clear_of = [ballista, field_catapult]
	field_catapult.setup(hero)
	diplomacy.setup(hero, allies)
	necromancy.setup(hero, allies)
	Calendar.start()
	_events.setup(_spawner, spawn_creature)
	_events.announced.connect(announce)
	_events.week_lines.assign([_study, tactics.begin_week,
			_goal_week_line])
	_spawner.map = map
	_spawner.setup(hero, spawn_creature)
	_events.begin()
	victory_days = TavernGoals.victory_days()
	_hud = HUD.instantiate()
	_hud.setup(hero, experience, allies)
	_hud.window_open = _is_window_open
	_hud.necromancy = necromancy
	_hud.resource_bar.gathered = func() -> Dictionary: return resources.collected
	_hud.hero_requested.connect(open_hero_screen)
	_hud.puzzle_requested.connect(open_puzzle)
	_hud.dig_requested.connect(dig)
	_hud.seer_requested.connect(open_seer_map)
	grail_hunt.changed.connect(_show_grail)
	_ui.add_child(_hud)
	_ui.move_child(_hud, 0)
	_show_obelisks()
	_show_grail()
	if grail_hunt.artifact_hunt and grail_hunt.has_hunt():
		_hud.name_artifact_hunt()
		announce("%s: %s." % [REVEAL_PUZZLE.ARTIFACT_HUNT_NAME,
				REVEAL_PUZZLE.ARTIFACT_HUNT_TEXT])
	if not ballista_refund.is_empty():
		announce(UIText.t("%s brings their own Ballista: the one bought is paid back, %d Gold.")
				% [data["name"], int(ballista_refund.get("gold", 0))])
	# The Hero rides in the middle of what the frame leaves of the map.
	var covered: Vector2 = _hud.covered()
	(hero.get_node("Camera2D") as Camera2D).position = covered / 2.0
	_hud.show_map(map, hero.get_node("Camera2D") as Camera2D, chests.positions, func() -> Array: return map_objects.sites)
	_hud.minimap.areas = func() -> Array:
		var shown: Array = JsonFile.feel("grail_puzzle")["seer_size"]
		return map_objects.seer_areas(Vector2(float(shown[0]), float(shown[1])))
	_announcement.offset_right = -covered.x
	_play_music_once_shown()
	if MageGuild.has(hero.town, "full_start"):
		hero.spellbook.fill_mana()
	_start_town_specials()
	add_child(log)
	log.setup(self)
	# Piles picked up are saved every few seconds, not each one.
	SaveData.hold_saves(true)
	Events.run_started.emit(hero_id, Settings.difficulty)
	# Full Hit Points once every start bonus is on: artifacts, buildings and
	# skills raise the most after Hero.setup() filled them.
	hero.hp = hero.max_hp()
	_sample(Calendar.day)
	_announce_goal()


## An enemy from EnemyFactory that goes after the Hero.
func spawn_creature(stats: Dictionary, at: Vector2) -> Creature:
	var creature := _take_creature(at)
	creature.launch(stats, hero, _shots)
	creature_spawned.emit(creature)
	return creature


## Shows a line of text at the top of the map for a few seconds.
func announce(text: String) -> void:
	var rules: Dictionary = JsonFile.feel("announcement")
	var now := GameClock.now()
	# Said within stack_seconds of the last, while that still shows, it goes on
	# a line under it instead of over it (the Warrior's Tomb's lost Morale and
	# its find), keeping the last max_lines.
	if now - _announced_at <= float(rules.get("stack_seconds", 0.0)) and now < _announced_until \
			and not _announcement.text.is_empty() and text != _announcement.text:
		var lines := Array(_announcement.text.split("\n"))
		lines.append(text)
		text = "\n".join(lines.slice(maxi(lines.size() - int(rules.get("max_lines", 3)), 0)))
	_announcement.text = text
	_announced_at = now
	_announced_until = now + float(rules["seconds"])


## Stops or restarts the arrival of creatures (debug).
func set_spawning(on: bool) -> void:
	_spawner.set_process(on)


## Enemies defeated so far this run.
func creatures_defeated() -> int:
	return _creatures_defeated


## Enemies out now.
func enemies_alive() -> int:
	return _creatures.in_use()


## Stationary targets scattered around the Hero.
func spawn_dummies(count: int) -> void:
	var rules: Variant = JsonFile.load_field(BALANCE_PATH, "dummy")
	if not rules is Dictionary or hero == null:
		return
	for i in count:
		var angle := Rng.randf() * TAU
		var distance := lerpf(rules["spawn_min"], rules["spawn_max"], Rng.randf())
		var creature := _take_creature(hero.position + Vector2.from_angle(angle) * distance)
		creature.setup(rules["creature"], rules["hit_points"], rules["radius"])


# A creature from the pool at a point, numbered, driven by the CreatureDriver,
# and wired to the run's listeners the first time it is used.
func _take_creature(at: Vector2) -> Creature:
	var creature: Creature = _creatures.take(_units)
	creature.driver = _driver
	creature.position = at
	creature.serial = _creatures_taken
	_creatures_taken += 1
	if not creature.finished.is_connected(_on_creature_finished):
		creature.finished.connect(_on_creature_finished)
		creature.hurt.connect(effects.creature_hit)
		creature.immune.connect(effects.creature_immune)
		creature.struck_around.connect(effects.creature_struck_around)
		creature.died.connect(func(dead: Creature) -> void: effects.creature_death(dead.position))
		creature.died.connect(_on_boss_died)
		creature.died.connect(scrolls.on_creature_died)
		creature.died.connect(necromancy.on_creature_died)
		creature.died.connect(func(dead: Creature) -> void:
			victory_goal.on_creature_died(dead.level, dead.flags, dead.elite == "boss"))
	return creature


## Takes a creature off the field without it dying (Diplomacy).
func dismiss_creature(creature: Creature) -> void:
	creature.vanish()


# Counts every defeat for the score.
func _on_creature_died(_creature_id: String, _position: Vector2, _xp: int) -> void:
	_creatures_defeated += 1


# Several levels at once wait their turn.
func _on_level_up(level: int) -> void:
	hero.skills.set_hero_level(level)
	var mana := MageGuild.total(hero.town, "mana_on_level_up")
	if mana > 0.0:
		hero.spellbook.add_mana(mana)
	_pending_levels.append(level)
	# Deferred: the signal arrives in the middle of collecting.
	_show_level_up.call_deferred()


# Shows the next waiting level-up, unless a window is open or nothing waits.
# The primary skill rises at once; the window offers the rest.
func _show_level_up() -> void:
	if _is_window_open() or _pending_levels.is_empty() or hero == null or not hero.is_alive():
		return
	GameClock.pause(LEVEL_SOURCE)
	var level: int = _pending_levels.pop_front()
	var primary := LevelUpPool.gain_primary(hero, level)
	_offers = LevelUpPool.offers(hero, level, banished)
	log.offered(_offers)
	_level_shown = level
	_rejected = []
	# Everything learned: only the primary skill rises, with no window. With one
	# choice only and its window skipped for this run, that choice is taken.
	var taken: Dictionary = _offers[0] if _offers.size() == 1 and skip_single_level_ups else {}
	if _offers.is_empty() or not taken.is_empty():
		GameClock.resume(LEVEL_SOURCE)
		var gained: String = InfoCards.PRIMARY[primary][0] + " +1" if InfoCards.PRIMARY.has(primary) else ""
		if not taken.is_empty():
			LevelUpPool.apply(taken, hero, experience)
			Events.upgrade_chosen.emit(taken["kind"], taken["id"])
			var to := int(taken.get("to", 0))
			var learned: String = String(taken["name"])
			if to > 0 and not taken.get("name_only", false):
				learned = "%s %s" % [LevelUpPool.LEVEL_NAMES[to - 1], learned]
			gained += (", " if not gained.is_empty() else "") + learned
		_offers = []
		announce("Level %d" % level + (": " + gained if not gained.is_empty() else ""))
		if _pending_levels.is_empty():
			_show_chest()
			_show_place()
		else:
			_show_level_up.call_deferred()
		return
	_level_screen = LEVEL_UP.instantiate()
	_level_screen.setup(hero, level, primary, _offers)
	_level_screen.set_charges(_level_charges())
	_level_screen.chosen.connect(_on_choice)
	_level_screen.reroll_requested.connect(reroll_level_up)
	_level_screen.banish_requested.connect(banish_level_up)
	_ui.add_child(_level_screen)


## The choices of the level-up now waiting, or [] when none is.
func level_up_offers() -> Array:
	return _offers if _level_screen != null else []


## The enemies' shots in flight.
func enemy_shots() -> EnemyShots:
	return _shots


## The enemy castle, its garrison and keep.
func siege_castle() -> SiegeCastle:
	return _siege


## Answers it with one of level_up_offers(), as the level-up window does.
func choose_level_up(offer: Dictionary) -> void:
	if _level_screen != null and offer in _offers:
		_on_choice(offer)


## Draws the waiting level-up's skill cards again for one of rerolls_left: all
## of them, or with the Careful Reroll research only the one at index. False
## when there is no reroll left or nothing to draw again.
func reroll_level_up(index := -1) -> bool:
	if _level_screen == null or rerolls_left <= 0:
		return false
	var which := _skill_cards()
	if MageGuild.has(hero.town, "single_reroll"):
		which = which.filter(func(i: int) -> bool: return i == index)
	if which.is_empty():
		return false
	rerolls_left -= 1
	_redraw(which, "reroll")
	return true


## Banishes the skill of the card at index for one of banishes_left: it isn't
## offered again in this run, and another takes its place. False when there is
## no banish left or the card is no skill.
func banish_level_up(index: int) -> bool:
	if _level_screen == null or banishes_left <= 0 or not index in _skill_cards():
		return false
	banishes_left -= 1
	banished.append(_offers[index]["id"])
	_redraw([index], "banish")
	return true


# Indexes of the waiting level-up's skill cards.
func _skill_cards() -> Array:
	return range(_offers.size()).filter(func(i: int) -> bool: return _offers[i]["kind"] == "skill")


# effect: what the level-up window shows over the cards drawn again.
func _redraw(which: Array, effect: String) -> void:
	for i: int in which:
		_rejected.append(_offers[i]["id"])
	_redraws += 1
	_offers = LevelUpPool.redraw(hero, _level_shown, _offers, which, _redraws, banished, _rejected)
	if _offers.is_empty():
		# The last card was banished with nothing to take its place.
		_close_level_up()
	else:
		log.offered(_offers)
		_level_screen.set_charges(_level_charges())
		_level_screen.show_offers(_offers, effect, which)


# What the level-up window's Reroll and Banish buttons show.
func _level_charges() -> Dictionary:
	return {"rerolls": rerolls_left, "banishes": banishes_left,
			"can_reroll": MageGuild.has(hero.town, "rerolls"), "can_banish": MageGuild.has(hero.town, "banishes"),
			"single": MageGuild.has(hero.town, "single_reroll")}


# The player took a card: it is applied and the window closes.
func _on_choice(offer: Dictionary) -> void:
	LevelUpPool.apply(offer, hero, experience)
	Events.upgrade_chosen.emit(offer["kind"], offer["id"])
	_close_level_up()


# Closes the level-up window, then shows the next level-up, or what waited.
func _close_level_up() -> void:
	_level_screen.queue_free()
	_ui.remove_child(_level_screen)
	_level_screen = null
	_offers = []
	if _pending_levels.is_empty():
		GameClock.resume(LEVEL_SOURCE)
		_show_chest()
		_show_place()
	else:
		_show_level_up()


## Finds an artifact of the class: it hops out at `at` (by the Hero when left
## out) and lies there, as the Artifact hunt's do, until picked up; then it goes
## to the Hero's Town's collection, kept between runs, and on the Hero if it is
## wanted. False when the class has none that work.
func give_artifact(artifact_class: String, at := Vector2.INF) -> bool:
	var id := hero.artifacts.pick(artifact_class)
	if id.is_empty():
		return false
	var ids: Array[String] = [id]
	_reward_drops += 1
	artifact_drops.spawn(hero.position if at == Vector2.INF else at, ids,
			hash([Rng.current_seed, "reward", _reward_drops]))
	return true


# The Grail hops out of its hole, and with it gold piles hopping on the ground:
# map.grail.gold in all, low to high, in gold_piles piles.
func _on_grail_dug_up(at: Vector2) -> void:
	artifact_drops.spawn_grail(at, Rng.current_seed)
	var rules: Dictionary = JsonFile.load_dict(BALANCE_PATH)["map"]["grail"]
	var range_: Array = rules.get("gold", [0, 0])
	var roll := posmod(hash([Rng.current_seed, "grail_gold"]), 1000000) / 1000000.0
	var total := int(range_[0]) + int(roll * (int(range_[1]) - int(range_[0]) + 1))
	var count := maxi(int(rules.get("gold_piles", 1)), 1)
	if total <= 0:
		return
	var piles: Array[Dictionary] = []
	for i in count:
		# Shared out whole, the first piles a Gold more where it doesn't divide.
		piles.append({"resource": "gold", "amount": total / count + (1 if i < total % count else 0)})
	artifact_drops.spawn_piles(at, piles, Rng.current_seed, "grail")


# The Artifact hunt's hoard: 2 to 5 artifacts, one rare at least, chosen now
# so each shows its own picture as it hops out.
func _on_artifacts_found(at: Vector2) -> void:
	var ids: Array[String] = []
	for artifact_class in ArtifactManager.hunt_classes(Rng.current_seed):
		var id := hero.artifacts.pick(artifact_class)
		if id != "":
			ids.append(id)
	artifact_drops.spawn(at, ids, Rng.current_seed)


# One picked up: to the Hero's Town's collection kept between runs, and on the
# Hero into an empty slot. One put on joins the preset the run started in, so
# the next run wears it too.
func _take_dug_artifact(id: String) -> void:
	hero.artifacts.take(id)
	SaveData.add_artifact(hero.town, id)
	if id in hero.artifacts.ids():
		var index := SaveData.chosen_artifact_preset(hero.town)
		var preset := SaveData.artifact_preset(hero.town, index)
		if not id in preset:
			preset.append(id)
			SaveData.set_artifact_preset(hero.town, index, preset)
	_announce_artifact(id)


func _announce_artifact(id: String) -> void:
	log.artifact_found(id)
	victory_goal.on_artifact_found(id)
	AudioDB.play_sfx("sfx/creature_bank")
	var artifact_name: String = ArtifactManager.find(id)["name"]
	if id in hero.artifacts.ids():
		announce(UIText.t("You found the %s") % artifact_name)
	else:
		announce(UIText.t("You found the %s. It goes to the %s collection")
				% [artifact_name, ArtifactManager.town_name(hero.town)])


# The boss of each Month leaves an artifact behind.
func _on_boss_died(creature: Creature) -> void:
	var classes: Variant = JsonFile.cached_field(ArtifactManager.PATH, "boss_classes")
	if creature.elite == "boss" and classes is Array and hero != null and hero.is_alive():
		give_artifact(classes[mini(Calendar.month, classes.size()) - 1], creature.position)


func _on_chest_opened(outcome: Dictionary) -> void:
	if outcome.has("artifact"):
		if give_artifact(JsonFile.cached_field(ArtifactManager.PATH, "chest_class")):
			return
		outcome = chests.plain_outcome()
	_pending_chests.append(outcome)
	# Deferred: the signal arrives in the middle of collecting.
	_show_chest.call_deferred()


# A chest's Experience counts in shares of the first level, and grows with the
# level being worked on, but slower than the levels do (experience_growth, as a
# power of how many times longer this level is than the first). Learning adds to it.
func _chest_experience(outcome: Dictionary) -> int:
	var rules: Variant = JsonFile.load_field(BALANCE_PATH, "chests")
	if not rules is Dictionary:
		return 0
	var first := experience.threshold(2) - experience.threshold(1)
	var span := experience.threshold(experience.level + 1) - experience.threshold(experience.level)
	var grown := first * pow(span / maxf(first, 0.001), float(rules["experience_growth"]))
	return roundi(outcome["experience"] / rules["experience_per_level"] * grown * hero.stats.get_stat("xp_mult"))


# Shows the next opened chest's choice, unless a window is open or none waits.
func _show_chest() -> void:
	if _is_window_open() or _pending_chests.is_empty() or hero == null or not hero.is_alive():
		return
	GameClock.pause(CHEST_SOURCE)
	_chest_window = CHEST_WINDOW.new()
	_chest_window.setup(resources.worth("gold", int(_pending_chests[0]["gold"])), _chest_experience(_pending_chests[0]))
	_chest_window.chosen.connect(choose_chest)
	_ui.add_child(_chest_window)


## Whether an opened chest is waiting to be chosen from.
func chest_waiting() -> bool:
	return _chest_window != null


## Answers it with "gold" or "experience", as its window does.
func choose_chest(kind: String) -> void:
	if _chest_window == null:
		return
	var outcome: Dictionary = _pending_chests.pop_front()
	_close_chest_window()
	log.chest_chosen(kind)
	if kind == "gold":
		resources.gain("gold", int(outcome["gold"]))
	else:
		# A level this brings is shown by the deferred call it makes.
		experience.gain(_chest_experience(outcome), "chest")
	_show_chest.call_deferred()
	_show_place.call_deferred()


# Closes the chest window and lets the game run again.
func _close_chest_window() -> void:
	_ui.remove_child(_chest_window)
	_chest_window.queue_free()
	_chest_window = null
	GameClock.resume(CHEST_SOURCE)


# Windows owed while another was open, in turn: level-ups, chests, then places.
func _show_waiting() -> void:
	_show_level_up()
	_show_chest()
	_show_place()


# A map place asks for a window: queued, or said in a line when the player
# ticked that window away.
func _on_place_window(site: MapSite, request: Dictionary) -> void:
	# A window ticked away with "Don't show again": a line says it instead.
	var shows: String = request.get("skip_setting", "")
	if not shows.is_empty() and not Settings.get(shows):
		announce("%s: %s" % [request["title"], request["caption"]])
		map_objects.answer(site, "")
		return
	_pending_places.append([site, request])
	# Deferred: the signal arrives in the middle of the managers' frame.
	_show_place.call_deferred()


# Scholar's Monday: a line for the Week's message, or Ultimate Scholar's window,
# which waits in turn with the map places' and says what rose once answered.
func _study(week: int) -> String:
	if not Scholar.asks(hero, week):
		return Scholar.study(hero, week)
	_pending_places.append([func(choice: String) -> void: announce(Scholar.answered(hero, choice)), Scholar.request(hero)])
	_show_place.call_deferred()
	return ""


# Shows the next waiting map place's window, of whatever kind it asks for: the
# Prison's show, a shop, the University, the puzzle map, a Seer's map, or the
# plain place window.
func _show_place() -> void:
	if _is_window_open() or _pending_places.is_empty() or hero == null or not hero.is_alive():
		return
	GameClock.pause(PLACE_SOURCE)
	if _pending_places[0][1].get("show") == "prison":
		_prison_show = PrisonShow.new()
		_prison_show.setup(_pending_places[0][1])
		_prison_show.chosen.connect(answer_place)
		_ui.add_child(_prison_show)
		return
	if _pending_places[0][1].get("show") == "blacksmith":
		_place_shop = Control.new()
		var center := UIKit.center_window(_place_shop)
		var request: Dictionary = _pending_places[0][1]
		var shop := BLACKSMITH_WINDOW.new(UIText.t("Return to the map"), hero, int(request.get("copies", 1)),
				String(request.get("title", "Blacksmith")))
		center.add_child(shop)
		shop.closed.connect(answer_place.bind(""))
		_ui.add_child(_place_shop)
		if not shop.picked.is_empty():
			shop.slots[shop.picked].grab_focus()
		return
	var shop_window := _shop_window(_pending_places[0][1])
	if shop_window != null:
		_place_shop = Control.new()
		UIKit.center_window(_place_shop).add_child(shop_window)
		shop_window.closed.connect(answer_place.bind(""))
		_ui.add_child(_place_shop)
		return
	if _pending_places[0][1].get("show") == "university":
		var university: Control = UNIVERSITY_WINDOW.new()
		university.setup(_pending_places[0][1])
		university.chosen.connect(answer_place)
		_place_shop = university
		_ui.add_child(university)
		return
	if _pending_places[0][1].get("show") == "puzzle":
		var request: Dictionary = _pending_places[0][1]
		_open_puzzle_window(int(request["visited"]), int(request["total"]), int(request["visited"]) - 1)
		_puzzle_for_place = true
		_show_obelisks()
		return
	if _pending_places[0][1].get("show") == "seer_map":
		var seer: Dictionary = _pending_places[0][1]
		var picture := _seer_picture(seer["spot"])
		seer["picture"] = picture.get_texture()
		seer["cross"] = picture.cross_at
		# A new quest: the HUD's dig and Seer's map buttons show.
		_show_grail.call_deferred()
		_seer_window = SeerMapWindow.new()
		_seer_window.setup(seer)
		_seer_window.chosen.connect(answer_place)
		_ui.add_child(_seer_window)
		return
	_place_window = MapObjectWindow.new()
	_place_window.setup(_pending_places[0][1])
	_place_window.chosen.connect(answer_place)
	_ui.add_child(_place_window)


# The window of a map place's shop that closes with closed: the Trading Post's
# Marketplace, the Black Market, the Freelancer's Guild; null for any other.
func _shop_window(request: Dictionary) -> Control:
	match request.get("show"):
		"market":
			var market := MARKET_WINDOW.new(String(request["title"]), "Return to the map", float(request["rate"]))
			market.give_slots[TownRules.RESOURCES[0]].grab_focus.call_deferred()
			return market
		"black_market":
			return ARTIFACT_MARKET_WINDOW.new(request)
		"recruit":
			return RECRUIT_WINDOW.new(request)
	return null


# The Seer's map for a dig spot: the land round it, the X in the middle.
func _seer_picture(spot: Vector2i) -> PuzzlePicture:
	if not _seer_pictures.has(spot):
		var picture := PuzzlePicture.new()
		var wanted: Array = JsonFile.feel("grail_puzzle")["seer_size"]
		picture.size = Vector2i(int(wanted[0]), int(wanted[1]))
		picture.draw_around(hero.map, Rng.current_seed, spot, Vector2(picture.size) / 2.0, true)
		add_child(picture)
		_seer_pictures[spot] = picture
	return _seer_pictures[spot]


## The HUD's Seer's map button: the map of the nearest Seer's treasure still
## buried, as its Hut shows it again.
func open_seer_map() -> void:
	if _is_window_open() or hero == null or not hero.is_alive():
		return
	var open := map_objects.dig_quests()
	if not open.is_empty():
		map_objects.show_seer_map(open[0])


## The place window now open, or null.
func place_window() -> MapObjectWindow:
	return _place_window


## The Seer's map now open, or null.
func seer_window() -> SeerMapWindow:
	return _seer_window


## The Prison's show now playing, or null.
func prison_show() -> PrisonShow:
	return _prison_show


## The War Machine Factory's shop now open (its holder), or null.
func place_shop() -> Control:
	return _place_shop


## The puzzle window now open, or null.
func puzzle_window() -> PuzzleWindow:
	return _puzzle_window


## Answers the open place window with a choice's id, or "" for OK or Decline.
## The Prison's show and an Obelisk's puzzle window answer "" when they close.
func answer_place(choice: String) -> void:
	if _place_window == null and _prison_show == null and _seer_window == null and _place_shop == null \
			and not (_puzzle_window != null and _puzzle_for_place):
		return
	var waiting: Array = _pending_places.pop_front()
	_close_place_window()
	if waiting[0] is Callable:
		(waiting[0] as Callable).call(choice)
	else:
		map_objects.answer(waiting[0], choice)
	_show_waiting.call_deferred()


# Closes whichever place window is open and lets the game run again.
func _close_place_window() -> void:
	var windows: Array[Control] = [_place_window, _prison_show, _seer_window, _place_shop]
	if _puzzle_for_place:
		windows.append(_puzzle_window)
		_puzzle_window = null
		_puzzle_for_place = false
	for window: Control in windows:
		if window != null:
			_ui.remove_child(window)
			window.queue_free()
	_place_window = null
	_prison_show = null
	_seer_window = null
	_place_shop = null
	GameClock.resume(PLACE_SOURCE)


## The puzzle map, paused, from its key or the HUD. In a run with no Grail to
## hunt it only says so.
func open_puzzle() -> void:
	if _is_window_open() or hero == null or not hero.is_alive():
		return
	var counts := map_objects.obelisks()
	if counts.y == 0:
		announce(UIText.t("There is no Grail to hunt in this run."))
		return
	GameClock.pause(PUZZLE_SOURCE)
	_open_puzzle_window(counts.x, counts.y, -1)
	_puzzle_window.closed.connect(_close_puzzle)


# Opening from an Obelisk: closing answers the place instead.
func _open_puzzle_window(visited: int, total: int, fade_from: int) -> void:
	_puzzle_window = PuzzleWindow.new()
	_puzzle_window.setup(_puzzle_picture.get_texture(), hero.town, visited, total, fade_from,
			_puzzle_picture.cross_at)
	_puzzle_window.closed.connect(func() -> void:
		if _puzzle_for_place:
			answer_place(""))
	_ui.add_child(_puzzle_window)


# Closes a puzzle map opened from its key (one from an Obelisk answers the place).
func _close_puzzle() -> void:
	if _puzzle_window == null or _puzzle_for_place:
		return
	_ui.remove_child(_puzzle_window)
	_puzzle_window.queue_free()
	_puzzle_window = null
	GameClock.resume(PUZZLE_SOURCE)
	_show_waiting()


## The dig key or button: starts digging for the Grail where the Hero stands.
func dig() -> void:
	if not _is_window_open() and hero != null and hero.is_alive():
		grail_hunt.start_dig()


# The HUD's dig button and the Grail carried.
func _show_grail() -> void:
	if _hud != null:
		_hud.show_grail(grail_hunt.has_hunt(), grail_hunt.can_dig_today(), grail_hunt.carried,
				not map_objects.dig_quests().is_empty())


# The HUD's puzzle button and its count of Obelisks.
func _show_obelisks() -> void:
	if _hud != null:
		var counts := map_objects.obelisks()
		_hud.show_obelisks(counts.x, counts.y)


## How often a Tome's cast with nothing to cast at is tried again, in seconds.
const TOME_RETRY_SECONDS := 0.5
## The Tomes' casts that are due (artifacts.json casts entries), and when they
## are next tried, on GameClock.
var _tome_casts: Array[Dictionary] = []
var _tome_retry_at := 0.0


# The worn Tomes whose Day it is have a cast due (artifacts.json casts).
func _start_tome_casts(day: int) -> void:
	if hero == null or not hero.is_alive():
		return
	for cast in hero.artifacts.casts():
		if day % maxi(int(cast["every_days"]), 1) == 0 and not cast in _tome_casts:
			_tome_casts.append(cast)
	_cast_tomes()


# Casts what the Tomes have due: a spell of the school at the level of the
# Hero's skill in it. One with nothing to cast at stays due and is tried again.
func _cast_tomes() -> void:
	if _tome_casts.is_empty() or hero == null or not hero.is_alive() or GameClock.now() < _tome_retry_at:
		return
	_tome_retry_at = GameClock.now() + TOME_RETRY_SECONDS
	for cast: Dictionary in _tome_casts.duplicate():
		var school: String = cast["school"]
		if not hero.spellbook.cast_school(school, hero.skills.level(school + "_magic"), float(cast["linger"])).is_empty():
			_tome_casts.erase(cast)


# Each Day: the statistics' sample, the dig button, the Monday sound, the
# Wizard's Well, and Victory (or a goal's Defeat) once the last Day has passed.
func _on_day_started(day: int) -> void:
	_sample(day)
	_show_grail()
	# HoMM3's new day sound, each Monday.
	if Settings.new_week_sound and day > 1 and Calendar.day_of_week() == 1:
		AudioDB.play_sfx("sfx/new_day")
	# Wizard's Well.
	if hero != null and hero.is_alive() and hero.artifacts.has_special("full_mana_each_day"):
		hero.spellbook.fill_mana()
	_start_tome_casts(day)
	if day > victory_days and hero != null and hero.is_alive():
		# A goal in place of surviving that wasn't met: the time ran out.
		if victory_goal.replaces_survival() and not victory_goal.is_met:
			_end_run("defeat")
		else:
			_win()


# One entry per Day; a later one for the same Day replaces it. Days past the
# given one (after Victory) are dropped.
func _sample(day: int) -> void:
	if hero == null:
		return
	while not _history.is_empty() and _history.back()["day"] >= day:
		_history.pop_back()
	_history.append({"day": day, "creatures": _creatures_defeated, "level": experience.level,
			"hit_points": 100.0 * hero.hp / hero.max_hp(), "gold": int(resources.collected.get("gold", 0))})


# The Hero's last moment: the blow that fells the Hero is
# watched in slow motion, the view closing in on the Hero, before the Defeat
# screen (feel.json hero_death). Not without a window to watch it in (tests,
# the autoplay bot), nor with seconds at 0: Defeat then comes at once.
func _on_hero_defeated() -> void:
	if _dying or _winning or _end_screen != null:
		return
	var scene: Dictionary = JsonFile.feel("hero_death")
	if float(scene["seconds"]) <= 0.0 or DisplayServer.get_name() == "headless":
		_end_run("defeat")
		return
	_dying = true
	# The Hero rides no further.
	hero.set_process(false)
	hero.hp_bar_hidden = true
	hero.hp_bar.visible = false
	var slow := float(scene["time_scale"])
	Engine.time_scale = slow
	# Tweens run on the slowed time.
	var length := float(scene["seconds"]) * slow
	var camera := hero.get_node("Camera2D") as Camera2D
	var closer := float(scene["zoom"])
	var tint: Array = scene["tint"]
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(camera, "zoom", camera.zoom * closer, length)
	# The Hero stays where it is on the screen: the camera looks a little aside
	# of it, for the panel.
	tween.tween_property(camera, "position", camera.position / closer, length)
	tween.tween_property(hero.sprite, "modulate", Color(tint[0], tint[1], tint[2]), length)
	tween.chain().tween_callback(_end_run.bind("defeat"))


# The winning moment: the run is won, and before the
# Victory screen the game slows while the view closes in on the Hero, who turns
# golden (feel.json hero_victory). Nothing can fell the Hero any more. Not
# without a window to watch it in (tests, the autoplay bot), nor with seconds
# at 0: Victory then comes at once.
func _win() -> void:
	if _winning or _dying or _end_screen != null or hero == null:
		return
	var scene: Dictionary = JsonFile.feel("hero_victory")
	# Gold, resources and artifacts on the screen are taken and fly in; the screen as it is now, before the view closes in.
	_sweep_view = _screen_rect().grow(float(scene.get("sweep_margin", 0.0)))
	var swept := _sweep()
	if float(scene["seconds"]) <= 0.0 or DisplayServer.get_name() == "headless":
		_end_run("victory")
		return
	_winning = true
	hero.invulnerable = true
	hero.hp_bar_hidden = true
	hero.hp_bar.visible = false
	var slow := float(scene["time_scale"])
	Engine.time_scale = slow
	# Tweens run on the slowed time.
	var length := float(scene["seconds"]) * slow
	var camera := hero.get_node("Camera2D") as Camera2D
	var closer := float(scene["zoom"])
	var tint: Array = scene["tint"]
	# With something flying in, the view waits for it to land before it closes
	# in, so the whole flight is seen; the moment is as long.
	var hold := minf(float(scene.get("sweep_hold", 0.0)), float(scene["seconds"])) * slow if swept > 0 else 0.0
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(camera, "zoom", camera.zoom * closer, length - hold).set_delay(hold)
	tween.tween_property(camera, "position", camera.position / closer, length - hold).set_delay(hold)
	tween.tween_property(hero.sprite, "modulate", Color(tint[0], tint[1], tint[2]), length)
	tween.chain().tween_callback(_end_run.bind("victory"))


# The winning moment's sweep: what lies in _sweep_view now, counted at once,
# with or without a window. Run each frame of the moment too, so what the
# winning kill drops after it began is taken as well.
# Returns how many were taken.
func _sweep() -> int:
	var flight := float(JsonFile.feel("hero_victory").get("sweep_seconds", 0.0))
	return resources.sweep(_sweep_view, flight) + artifact_drops.sweep(_sweep_view, flight)


# What the Hero's camera shows, in world coordinates.
func _screen_rect() -> Rect2:
	var camera := hero.get_node_or_null("Camera2D") as Camera2D
	if camera == null:
		return experience.view_rect()
	var size := get_viewport().get_visible_rect().size / camera.zoom
	return Rect2(camera.get_screen_center_position() - size / 2.0, size)


## Whether the winning moment is playing.
func is_winning() -> bool:
	return _winning


## Whether the Hero's last moment is playing.
func is_dying() -> bool:
	return _dying


# Setting up the run takes a while with the loading screen's last frame still
# showing; the music waits for the run's first frame to be drawn.
func _play_music_once_shown() -> void:
	await RenderingServer.frame_post_draw
	if is_inside_tree() and hero != null and hero.is_alive():
		var music: Variant = JsonFile.load_field("res://data/feel.json", "combat_music")
		_music_rules = music if music is Dictionary else {}
		_follow_run_music(true)


# Options' Run music, followed each frame: the combat playlist, or the track of
# the terrain under the Hero (combat_music.terrain), which takes over once the
# Hero has been on the new terrain for terrain_linger seconds and crossfades
# over terrain_fade. A switch in Options mid-run crossfades at once. at_once:
# the run's first music, with no fade and no wait.
func _follow_run_music(at_once := false) -> void:
	if _music_rules.is_empty() or _winning or _end_screen != null or hero == null or not hero.is_alive():
		return
	var fade := 0.0 if at_once else float(_music_rules.get("terrain_fade", 0.0))
	if Settings.run_music != "terrain":
		if _run_music != "combat":
			_run_music = "combat"
			_play_combat_music(fade)
		return
	var tracks: Dictionary = _music_rules.get("terrain", {})
	var terrain := map.terrain_of(map.cell_at(hero.position))
	if terrain == _run_music or not tracks.has(terrain):
		_terrain_seen = _run_music
		return
	if terrain != _terrain_seen:
		_terrain_seen = terrain
		_terrain_since = GameClock.now()
	# From the combat music (the run's start or Options) there is nothing to wait for.
	if not tracks.has(_run_music) or GameClock.now() - _terrain_since >= float(_music_rules.get("terrain_linger", 0.0)):
		_run_music = terrain
		AudioDB.play_playlist([tracks[terrain]], fade, hash([Rng.current_seed, "music", terrain]), fade)


# The combat tracks in a shuffled order of the run's own, crossfading. fade_in:
# seconds to crossfade from what plays now; a fresh order each time it comes back.
func _play_combat_music(fade_in := 0.0) -> void:
	var music: Variant = JsonFile.load_field("res://data/feel.json", "combat_music")
	if music is Dictionary:
		var seed := hash([Rng.current_seed, "music"]) if _music_returns == 0 \
				else hash([Rng.current_seed, "music", _music_returns])
		AudioDB.play_playlist(music.get("tracks", []), music.get("fade_seconds", 0.0), seed, fade_in)


# The siege music while the garrison is near the Hero (until the castle is
# taken), fading in over the combat playlist, which plays on, and out again. Riding in and out
# quickly doesn't keep switching: the siege music lingers for music.linger
# seconds after the Hero leaves, and once the combat music is back the siege
# music waits music.again_after seconds before it starts again.
func _follow_siege_music() -> void:
	var rules := _siege.rules()
	if rules.is_empty() or _end_screen != null:
		return
	var music: Dictionary = rules["music"]
	# By the walls, much nearer than where the garrison wakes.
	var near := _siege.garrison.near(float(music.get("near", -1.0)))
	var now := GameClock.now()
	if near or not _siege_music:
		_siege_left_at = INF
	if near == _siege_music:
		return
	if near:
		# Each time it has played, it waits longer before it starts again.
		var wait := float(music["again_after"]) * pow(float(music.get("again_growth", 1.0)), maxi(_siege_music_stops - 1, 0))
		if now - _siege_music_stopped_at < wait:
			return
	elif not _siege.garrison.has_fallen():
		if is_inf(_siege_left_at):
			_siege_left_at = now
		if now - _siege_left_at < float(music["linger"]):
			return
	_siege_music = near
	_siege_left_at = INF
	# Over the combat music, which plays on under it.
	if near:
		AudioDB.play_music_layer(music["siege"], float(music["fade"]))
	else:
		_siege_music_stopped_at = now
		_siege_music_stops += 1
		AudioDB.stop_music_layer(float(music["fade"]))


# What the Town's special buildings give as the run starts: a map place's boost
# (the Stables) and Experience (the Battle Scholar Academy).
func _start_town_specials() -> void:
	for boost: Dictionary in TownSpecials.start_boosts(hero.town):
		map_objects.boost(boost["source"], boost["stat"], boost["percent"], boost["seconds"], boost["fade_text"])
		announce(boost["text"])
	var start_experience := TownSpecials.total(hero.town, "start_experience")
	if start_experience > 0.0:
		experience.gain(experience.scaled(start_experience), "town")


# The Town's special buildings that fill mana as a Week starts (the Mana Vortex).
func _on_week_started_for_town(week: int) -> void:
	if hero != null and hero.is_alive() and TownSpecials.fills_mana(hero.town, week):
		hero.spellbook.fill_mana()


# The siege stats of the Town's special buildings (the Brotherhood of the Sword)
# are on while the Hero is near a castle that still stands or a Month's boss
# (elite "boss") is on screen; looked at as often as the boss music.
func _follow_town_siege() -> void:
	var now := GameClock.now()
	if now - _town_siege_checked_at < BOSS_CHECK_SECONDS or _end_screen != null or hero == null:
		return
	_town_siege_checked_at = now
	if not _town_siege and TownSpecials.effects(hero.town, "siege_effects").is_empty():
		return
	var on := _siege.garrison.near()
	if not on:
		var screen := _screen_rect()
		for creature in SpatialGrid.all():
			if creature.elite == "boss" and creature.is_alive() and screen.has_point(creature.position):
				on = true
				break
	TownSpecials.set_besieging(hero, on, _town_siege)
	_town_siege = on


# The boss tune (a short HoMM3 battle jingle) over the combat music, once, when
# a boss (elite "boss": only the end of a Month's, spawner.bosses_by_week_of_month;
# not mini-bosses or bank guards) comes on screen; again only after no boss has been on screen for
# combat_music.boss_linger seconds. The siege music goes first: while it plays,
# the boss tune waits.
func _follow_boss_music() -> void:
	var now := GameClock.now()
	if now - _boss_checked_at < BOSS_CHECK_SECONDS or _end_screen != null or hero == null:
		return
	_boss_checked_at = now
	var music: Variant = JsonFile.load_field("res://data/feel.json", "combat_music")
	if music is not Dictionary or not music.has("boss"):
		return
	if _siege_music:
		_boss_music = false
		return
	var screen := _screen_rect()
	for creature in SpatialGrid.all():
		if creature.elite == "boss" and creature.is_alive() and screen.has_point(creature.position):
			_boss_seen_at = now
			break
	var wanted := now - _boss_seen_at < float(music.get("boss_linger", 0.0))
	if wanted == _boss_music:
		return
	_boss_music = wanted
	if wanted:
		AudioDB.play_music_layer(music["boss"], float(music.get("boss_fade", 0.0)))


# The flag is up: the castle's message and HoMM3's Win Battle over a dip in the
# music, and the castle's Town is unlocked for New Game. The garrison falls on
# its own (SiegeCastle); no pause.
func _on_castle_taken() -> void:
	var rules := _siege.rules()
	var text := String(rules["keep"]["won_text"]) % _siege.town_name()
	if SaveData.unlock_town(String(rules["town"])):
		text += " " + String(rules["keep"]["unlocked_text"]) % _siege.town_name()
	announce(text)
	var music: Dictionary = rules["music"]
	AudioDB.play_jingle_over(music["won"], float(music["won_dip_db"]), float(music["won_dip_fade"]))
	_follow_siege_music()
	_drop_siege_reward()


# Stage 6: artifacts from the castle's treasury, ranked by the Week, hop out
# of the keep's door and land below it; any working ones the Hero doesn't already
# carry. How many, and how many Weeks ahead the rank is read, go by the
# difficulty (reward.by_difficulty). Their ids, or "" when every one is carried.
func _drop_siege_reward() -> String:
	var carried: Array = hero.artifacts.ids() + hero.artifacts.backpack()
	var reward := SiegeRules.reward_on(_siege.rules(), Settings.difficulty)
	var classes := SiegeRules.reward_classes(_siege.rules(), Calendar.week + int(reward["weeks_ahead"]))
	var ids: Array[String] = []
	for i in int(reward["artifacts"]):
		for artifact_class in classes:
			var id := hero.artifacts.pick(artifact_class, carried + ids)
			if id != "":
				ids.append(id)
				break
	if not ids.is_empty():
		artifact_drops.spawn(_siege.garrison.door, ids, Rng.current_seed, Vector2.DOWN)
	return ", ".join(ids)


# Town Portal: the Hero rides home, which ends the run as a Tactical retreat,
# neither Victory nor Defeat. Once Ultimate Spells are unlocked and there is
# another Town to go to, it asks which (docs/ULTIMATE-PLAN.md): the Hero rides
# there and belongs to that Town from then on. There is no backing out, unless
# Settings.town_portal_cancel adds Cancel: that stays in the run, and it doesn't
# ask again for a while.
func _open_town_portal() -> void:
	if _end_screen != null or portal_window != null:
		return
	var towns: Array = SaveData.towns_unlocked()
	if not Ultimate.is_unlocked("spells") or towns.size() < 2:
		_ride_through_portal(hero.town)
		return
	# Only where Cancel is allowed (Settings.town_portal_cancel) can it have been turned down.
	if GameClock.now() < _portal_asks_after:
		return
	var rules: Variant = JsonFile.cached_field(Ultimate.PATH, "town_portal")
	if Settings.town_portal_cancel:
		_portal_asks_after = GameClock.now() + float(rules.get("ask_again_seconds", 0.0) if rules is Dictionary else 0.0)
	GameClock.pause(PORTAL_SOURCE)
	portal_window = TownPortalWindow.new(towns, hero.town)
	portal_window.chosen.connect(func(town_id: String) -> void:
		portal_window = null
		GameClock.resume(PORTAL_SOURCE)
		_ride_through_portal(town_id))
	portal_window.cancelled.connect(func() -> void:
		portal_window = null
		GameClock.resume(PORTAL_SOURCE))
	_ui.add_child(portal_window)


# Town Portal taken: the Hero moves to that Town (or goes home) and the run ends
# as a Tactical retreat.
func _ride_through_portal(town_id: String) -> void:
	if town_id != hero.town:
		# Back in the Town they came from, a Hero is simply their own again.
		SaveData.set_hero_town(hero.hero_id, "" if town_id == HeroData.home_town(HeroData.find(hero.hero_id)) else town_id)
		announce(UIText.t("You Town Portal to %s.") % ArtifactManager.town_name(town_id))
	else:
		announce(UIText.t("You Town Portal home."))
	# After the spells' turn this frame.
	_end_run.call_deferred("retreat")


## What a high score keeps of a run's stats to show its end screen again: all
## but the run log, of which only the Hero's build at the end ("end").
static func high_score_review(stats: Dictionary) -> Dictionary:
	var review := stats.duplicate(true)
	var log: Variant = review.get("log")
	review.erase("log")
	if log is Dictionary and log.get("end") is Dictionary:
		review["end"] = log["end"]
	return review


## "defeat", "victory" or "retreat" (Town Portal's Tactical retreat, neither of
## the two): stops the game, records the run and shows how it went.
## Only the first ending counts.
func _end_run(result: String) -> void:
	if _end_screen != null:
		return
	_dying = false
	_winning = false
	Engine.time_scale = 1.0
	GameClock.pause(END_SOURCE)
	AudioDB.stop_music_layer()
	_pending_levels.clear()
	_pending_chests.clear()
	if _chest_window != null:
		_close_chest_window()
	_pending_places.clear()
	if _place_window != null or _prison_show != null or _seer_window != null or _place_shop != null:
		_close_place_window()
	if _level_screen != null:
		_ui.remove_child(_level_screen)
		_level_screen.queue_free()
		_level_screen = null
	if _options != null:
		_close_system_options()
	if _hero_screen != null:
		_close_hero_screen()
	if _spell_book != null:
		_close_spell_book()
	var won := result == "victory"
	var retreat := result == "retreat"
	# Mines held add to what was gathered, before it is counted.
	var bonus := map_objects.run_bonus(resources.collected)
	# What the end screen shows the bonus worked out from.
	var mines_held: Dictionary = map_objects.held_mines()
	for resource: String in mines_held:
		mines_held[resource]["found"] = int(resources.collected.get(resource, 0))
	for resource: String in bonus:
		if bonus[resource] > 0:
			resources.add_bonus(resource, bonus[resource])
	# A Tavern goal met on a Victory multiplies the Gold gathered and the score.
	# A Tactical retreat counts for the goal as a Victory does.
	var mult := victory_goal.reward_mult(won or retreat)
	var goal_gold := roundi(int(resources.collected.get("gold", 0)) * (mult - 1.0))
	if goal_gold > 0:
		resources.add_bonus("gold", goal_gold)
	# On Victory the last Day is over; on Defeat the Hero fell during this one.
	var days := Calendar.day - 1 if won else Calendar.day
	var stats := {"hero": hero.hero_id, "days": days, "creatures_defeated": _creatures_defeated,
			"level": experience.level, "seed": Rng.current_seed, "difficulty": Settings.difficulty_name(),
			"resources": resources.collected.duplicate(), "mines_captured": map_objects.owned_count(),
			"mine_bonus": bonus, "mines_held": mines_held, "scrolls_read": scrolls.read_count, "won_over": diplomacy.won_over,
			"raised": necromancy.raised_total, "damage": DamageTally.totals.duplicate(), "retreat": retreat,
			"excess_damage": DamageTally.excess.duplicate(), "secondary_hero": hero.secondary_id}
	_sample(maxi(days, 1))
	stats["history"] = _history.duplicate()
	# On Victory a Grail carried is taken home; on Defeat it is lost.
	stats["grail"] = grail_hunt.finish_run(won, hero.town)
	stats["goal"] = _goal_stats(won, mult, goal_gold)
	var siege_rules := _siege.rules()
	stats["log"] = log.finish({"siege": {"town": String(siege_rules.get("town", "")), "taken": _siege.is_taken()},
			"pandora": {"opened": pandora_day > 0, "day": pandora_day, "score_mult": pandora_mult if pandora_day > 0 else 1.0}})
	# A goal's Victory in place of surviving counts as lasting the whole game.
	# The Days since Pandora's Box was opened count pandora_mult times, and each
	# Impossible+ tier multiplies the whole by plus.score_mult.
	var score := -1
	var tier_mult := Settings.plus_mult("score_mult")
	# Taken before the Victory below opens Impossible+ or more of its tiers.
	var tier := Settings.plus_tier()
	var difficulty_name := Settings.difficulty_name()
	if victory_goal.is_active() or pandora_day > 0 or tier_mult != 1.0:
		var lasted := victory_days if won and victory_goal.replaces_survival() else days
		score = roundi(pandora_days(lasted) * mult * tier_mult)
	# A Victory on Impossible unlocks Impossible+, and one on any tier opens
	# the tiers above it; add_high_score saves it.
	if won:
		SaveData.add_difficulty_won(Settings.difficulty)
		if Settings.difficulty == "impossible":
			SaveData.add_plus_won(hero.hero_id, tier)
	# For the end screen's Damage taken.
	stats["damage_taken"] = HurtTally.taken.duplicate(true)
	stats["healed"] = HurtTally.healed.duplicate()
	var kept := stats.merged({"victory": won, "difficulty": difficulty_name})
	SaveData.add_high_score(hero.hero_id, days, _creatures_defeated, Rng.current_seed, won,
			victory_goal.goal.get("name", ""), score, retreat, hero.secondary_id, difficulty_name, high_score_review(kept))
	# Kept for the High Scores' Recent Runs, graphs and all.
	SaveData.add_recent_run(kept)
	TavernGoals.finish_run()
	Events.run_ended.emit(result, stats)
	_end_screen = (VICTORY if won else DEFEAT).instantiate()
	_end_screen.stats = stats
	_end_screen.new_game_requested.connect(func() -> void: new_game_requested.emit())
	_end_screen.main_menu_requested.connect(func() -> void: exit_requested.emit())
	_end_screen.towns_requested.connect(func() -> void: towns_requested.emit())
	_ui.add_child(_end_screen)
	if won:
		_play_victory_music()


## The Days lasted as the score counts them: those since Pandora's Box was
## opened (its Day included) count pandora_mult times.
func pandora_days(lasted: int) -> float:
	if pandora_day <= 0:
		return float(lasted)
	var before := mini(pandora_day - 1, lasted)
	return before + (lasted - before) * pandora_mult


## Shows the whole map on the minimap and the whole puzzle map (the
## Cartographer): every Obelisk counts as visited.
func reveal_map() -> void:
	if _hud == null or map == null:
		return
	_hud.minimap.explore(Rect2i(0, 0, map.size, map.size))
	_hud.minimap.refresh_all()
	for site: MapSite in map_objects.sites:
		if site.entry["effect"]["type"] == "reveal_puzzle" and not site.used:
			site.use_up()
	_show_obelisks()


## Pandora's Box: the spawner's horde for the rest of the run, and each Day from
## today counts score_mult times in the score.
func open_pandora(score_mult: float) -> void:
	if pandora_day > 0:
		return
	pandora_day = Calendar.day
	pandora_mult = score_mult
	_spawner.pandora = true


# The Tavern's goal, dropped when this map has nothing to meet it with.
func _setup_victory_goal() -> void:
	var has_bank := map_objects.sites.any(func(site: MapSite) -> bool:
		return site.entry["effect"]["type"] == "creature_bank")
	var has_prison := map_objects.sites.any(func(site: MapSite) -> bool:
		return site.entry["effect"]["type"] == "free_hero")
	victory_goal.setup(TavernGoals.for_hunt(TavernGoals.chosen(), grail_hunt.artifact_hunt), {"find_grail": grail_hunt.has_hunt(),
			"take_castle": map.has_siege(), "clear_bank": has_bank, "free_prison": has_prison})
	victory_goal.met.connect(_on_goal_met)


# Says the Tavern's goal as the run begins, or that it was dropped.
func _announce_goal() -> void:
	if victory_goal.is_active():
		var goal := victory_goal.goal
		announce(UIText.t("Victory goal: %s (%s)") % [TavernGoals.text(goal), TavernGoals.mode_name(goal["mode"]).to_lower()])
	elif not victory_goal.dropped.is_empty():
		announce(UIText.t("The Tavern's goal, %s, can't be met on this map. Survive instead") % victory_goal.dropped)


# A line for each Week's message: how far the goal has come.
func _goal_week_line(_week: int) -> String:
	if not victory_goal.is_active() or victory_goal.is_met or victory_goal.count() <= 1:
		return ""
	return UIText.t("Victory goal: %d of %d") % [victory_goal.progress, victory_goal.count()]


# Each frame, gives the goal what the map shows now (level, Grail, castle, bank).
func _check_victory_goal() -> void:
	if not victory_goal.is_active() or victory_goal.is_met or hero == null or _end_screen != null:
		return
	# With the Artifact hunt, digging up the artifacts finds the "Grail".
	victory_goal.check({"level": experience.level, "grail": grail_hunt.carried or grail_hunt.hoard_found,
			"castle": _siege.is_taken(), "bank": map_objects.sites.any(func(site: MapSite) -> bool:
				return site.state.get("beaten", false))})


# In place of surviving the run is won at once; otherwise it is only said.
func _on_goal_met() -> void:
	if hero == null or not hero.is_alive():
		return
	AudioDB.play_sfx("sfx/creature_bank")
	announce(UIText.t("Victory goal met: %s") % victory_goal.goal["name"])
	if victory_goal.replaces_survival():
		_win.call_deferred()


# A run left from System Options (how: "quit" to the main menu, or "restart")
# is kept with the Recent Runs once it has reached the Day balance.json
# left_runs_from_day names, so the run data also shows the runs given up. It
# brings no High Score and nothing home.
func _keep_left_run(how: String) -> void:
	var from: Variant = JsonFile.load_field(BALANCE_PATH, "left_runs_from_day")
	if _end_screen != null or hero == null or not hero.is_alive() or from == null or Calendar.day < int(from):
		return
	var stats := {"hero": hero.hero_id, "days": Calendar.day, "creatures_defeated": _creatures_defeated,
			"level": experience.level, "seed": Rng.current_seed, "difficulty": Settings.difficulty_name(),
			"resources": resources.collected.duplicate(), "mines_captured": map_objects.owned_count(),
			"mine_bonus": {}, "mines_held": {}, "scrolls_read": scrolls.read_count, "won_over": diplomacy.won_over,
			"raised": necromancy.raised_total, "damage": DamageTally.totals.duplicate(), "retreat": false,
			"excess_damage": DamageTally.excess.duplicate(), "left": how, "victory": false, "grail": "", "goal": _goal_stats(false, 1.0, 0),
			"secondary_hero": hero.secondary_id}
	_sample(Calendar.day)
	stats["history"] = _history.duplicate()
	var siege_rules := _siege.rules()
	stats["log"] = log.finish({"siege": {"town": String(siege_rules.get("town", "")), "taken": _siege.is_taken()},
			"left": how})
	stats["damage_taken"] = HurtTally.taken.duplicate(true)
	stats["healed"] = HurtTally.healed.duplicate()
	SaveData.add_recent_run(stats)


# The end screen's and the run log's account of the goal; {} without one.
func _goal_stats(won: bool, mult: float, gold: int) -> Dictionary:
	if not victory_goal.is_active():
		return {}
	return {"name": victory_goal.goal["name"], "text": TavernGoals.text(victory_goal.goal),
			"mode": victory_goal.goal["mode"], "met": victory_goal.is_met, "won": won,
			"mult": mult, "gold": gold, "progress": victory_goal.progress, "count": victory_goal.count()}


# The battle music stops and HoMM3's Win Scenario plays once.
func _play_victory_music() -> void:
	AudioDB.stop_jingle()
	AudioDB.play_music("")
	var music: Variant = JsonFile.load_field("res://data/feel.json", "combat_music")
	if music is Dictionary and music.has("victory"):
		AudioDB.play_jingle(music["victory"])


# Each frame: the winning sweep, the goal, the siege and boss music, and the
# announcement's time on screen.
func _process(_delta: float) -> void:
	if _winning:
		_sweep()
	_cast_tomes()
	_check_victory_goal()
	_follow_run_music()
	_follow_siege_music()
	_follow_town_siege()
	_follow_boss_music()
	_announcement.visible = GameClock.now() < _announced_until


# The run's own keys, when no window holds the run: Hero screen, spell book,
# puzzle map, dig, and System Options.
func _unhandled_input(event: InputEvent) -> void:
	if _is_window_open() or hero == null:
		return
	if event.is_action_pressed("hero_screen"):
		get_viewport().set_input_as_handled()
		open_hero_screen()
	elif event.is_action_pressed("spell_book"):
		get_viewport().set_input_as_handled()
		open_spell_book()
	elif event.is_action_pressed("puzzle"):
		get_viewport().set_input_as_handled()
		open_puzzle()
	elif event.is_action_pressed("dig"):
		get_viewport().set_input_as_handled()
		dig()
	elif event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		open_system_options()


# The game pauses when its window loses focus (Settings.pause_on_focus_loss),
# unless a window already holds it or the run is ending.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and Settings.pause_on_focus_loss and hero != null \
			and not _is_window_open() and not _dying and not _winning:
		open_system_options()


# Leaving the run, however it ends: normal speed and music again, every pause
# the run held released, the calendar stopped and the pooled creatures freed.
func _exit_tree() -> void:
	Engine.time_scale = 1.0
	# Leaving during the Victory tune: the next screen's music starts at once.
	AudioDB.stop_jingle()
	AudioDB.stop_music_layer()
	GameClock.resume(PAUSE_SOURCE)
	GameClock.resume(DEBUG_SOURCE)
	GameClock.resume(END_SOURCE)
	GameClock.resume(LEVEL_SOURCE)
	GameClock.resume(HERO_SOURCE)
	GameClock.resume(BOOK_SOURCE)
	GameClock.resume(CHEST_SOURCE)
	GameClock.resume(PLACE_SOURCE)
	GameClock.resume(PUZZLE_SOURCE)
	# Leaving while the Town Portal's choice is open (System Options over it).
	GameClock.resume(PORTAL_SOURCE)
	Calendar.stop()
	_creatures.clear()
	SaveData.hold_saves(false)


## The paused view of the Hero. Not over a level-up or another window.
func open_hero_screen() -> void:
	if _is_window_open() or hero == null or not hero.is_alive():
		return
	GameClock.pause(HERO_SOURCE)
	_hero_screen = HERO_SCREEN.new()
	_hero_screen.setup(hero, experience, allies)
	_hero_screen.closed.connect(_close_hero_screen)
	_ui.add_child(_hero_screen)


# Closes the Hero screen, then shows what waited.
func _close_hero_screen() -> void:
	_ui.remove_child(_hero_screen)
	_hero_screen.queue_free()
	_hero_screen = null
	GameClock.resume(HERO_SOURCE)
	_show_waiting()


## The paused spell book, by itself.
func open_spell_book() -> void:
	if _is_window_open() or hero == null or not hero.is_alive():
		return
	GameClock.pause(BOOK_SOURCE)
	_spell_book = SPELL_BOOK.new()
	_spell_book.setup(hero)
	_spell_book.closed.connect(_close_spell_book)
	_ui.add_child(_spell_book)


# Closes the spell book, then shows what waited.
func _close_spell_book() -> void:
	_ui.remove_child(_spell_book)
	_spell_book.queue_free()
	_spell_book = null
	GameClock.resume(BOOK_SOURCE)
	_show_waiting()


# Anything that holds the run and takes its input.
# Windows that come up by themselves hold riding keys back for a moment; those
# the player opens (the Hero screen, spell book, options) don't.
func _on_window_added(node: Node) -> void:
	if node != null and node in [_level_screen, _chest_window, _place_window, _prison_show, _seer_window, _place_shop,
			_puzzle_window, _end_screen]:
		_input_guard.arm()


# Whether a window holds the run now (the Town Portal's choice pauses it apart).
func _is_window_open() -> bool:
	return _level_screen != null or _options != null or _end_screen != null or _hero_screen != null \
			or _spell_book != null or _chest_window != null or _place_window != null or _prison_show != null \
			or _seer_window != null or _place_shop != null or _puzzle_window != null


## System Options, paused: resume, restart (the run is kept with the Recent
## Runs past a Day) or leave to the main menu.
func open_system_options() -> void:
	GameClock.pause(PAUSE_SOURCE)
	_options = SYSTEM_OPTIONS.instantiate()
	_options.quest = victory_goal
	_options.difficulty = Settings.difficulty_name()
	_options.resumed.connect(_close_system_options)
	_options.restart_requested.connect(func() -> void:
		_keep_left_run("restart")
		# The same Secondary Hero again, or none, even if New Game's choice says otherwise.
		SecondaryHero.next_run = hero.secondary_id
		restart_requested.emit(hero.hero_id))
	_options.main_menu_requested.connect(func() -> void:
		_keep_left_run("quit")
		exit_requested.emit())
	_ui.add_child(_options)


# Closes System Options and lets the game run again.
func _close_system_options() -> void:
	_ui.remove_child(_options)
	_options.queue_free()
	_options = null
	GameClock.resume(PAUSE_SOURCE)
	# A level gained while the window was open (debug) is still owed.
	_show_waiting()


# A creature's death animation ended (or it vanished): back to its pool.
func _on_creature_finished(creature: Creature) -> void:
	# Deferred: the signal comes from the node that is about to leave the tree.
	_creatures.release.call_deferred(creature)
