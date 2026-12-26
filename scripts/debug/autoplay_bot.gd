class_name AutoplayBot
extends Node
## Plays a run by itself and prints a balance report, or fills the map with
## creatures and times the frames. Only in debug builds and the bot's own release
## build (tools/bot-build.ps1); main.gd starts it from the launch arguments, which
## go after "--":
##
##   --autoplay[=<Months>]  play until Defeat, or until that many Months are over
##   --stress=<creatures>   that many at once around a Hero who can't die
##   --seconds=<n>          how long the stress test lasts
##   --spread=<n>           the stress test's creatures scattered over n screens' width and height
##                          round the Hero (1 unless given), so most start off screen as in a run
##   --difficulty=<id>      normal unless given
##   --plus=<n>             Impossible+ tier, with --difficulty=impossible
##   --god                  the autoplay Hero can't die
##   --seed=<n>             play the same game again (tools/autoplay-repeat.ps1 checks it)
##   --hero=<id>            the Hero to play; the first in heroes.json unless given
##   --slot=<name>          a save folder of its own, for several bots at once in one folder
##   --pandora=<Day>        Pandora's Box opens on that Day, as if visited, for its horde
##   --grails=<n>           that many Towns have their Grail building, so Ultimate's parts are unlocked
##   --trace=<seconds>      print the game's state every that many seconds of game time, to compare two runs
##   --abilities-off=<ids>  enemy creatures' abilities switched off (abilities.json enemy_abilities),
##                          with commas between; "all" for every one
##   --town=<profile>       the Hero's Town starts as one of autoplay.towns in balance.json: its
##                          buildings built, its artifacts worn and other Towns unlocked (new,
##                          half, built, built_finds)
##   --tune=<key:n,...>     the bot's own numbers (balance.json autoplay) for this run only, with
##                          commas between, e.g. --tune=goal_weight:1.2,sight:400
##   --export=<folder>      as the run ends, writes it with its log as an export (RunExport's shape)
##                          into that folder, for tools/run_report.py
##   --hitches=<ms>         in a window, prints each frame slower than that, with the Day, the script
##                          time and the render pipelines prepared in it and the frame before
##   --art-loads            prints every art load on the main thread and the frames they held up
##                          (ArtLoads); in a window with --fixed-fps 60 in front of "--"
##
## It rides through the movement actions, as a player would. It starts from an
## empty save of its own, so your scores, resources and Towns are left alone.
##
## Frame times mean something only in a window. With "--headless --fixed-fps 60"
## in front of "--" a run goes as fast as the PC can and they are left out.

const BALANCE_PATH := "res://data/balance.json"
## Each folder (main or a task's worktree) gets its own files, so bots run in
## parallel sessions don't overwrite each other's save.
var _folder := "user://autoplay/%s/" % ProjectSettings.globalize_path("res://").md5_text().left(8)
var _save_path := _folder + "save.json"
var _settings_path := _folder + "settings.json"
const RUN := preload("res://scenes/run.tscn")
const ACTIONS: Array[String] = ["move_left", "move_right", "move_up", "move_down"]
## How far from a bank with a sleeping guard the bot keeps, times the guard's
## wake distance, and how strongly.
const BANK := preload("res://scripts/map_objects/behaviors/creature_bank.gd")
const BANK_BERTH := 1.15
const BANK_AVOID := 10.0
## Seconds of play each frame-time measurement covers.
const WINDOW_SECONDS := 1.0
## How far under the target a window must be, so rounding alone doesn't count.
const FPS_SLACK := 0.5
## How much farther than a creature's reach still counts as a touch, in the report.
const TOUCH_SLACK := 6.0
## The fastest road's speed, for weighing routes: no tile may weigh less than 1.
const ROUTE_BEST_SPEED := 1.5
## Pixels past the edge of the Hero's clearance at which an enemy counts as
## dragging the Hero, for riding away from the crowd (Hero.molasses's margin and a
## little more).
const MOLASSES_REACH := 8.0

var _rules: Dictionary = {}
var _options: Dictionary = {}
var _run: Run
var _timed := false
var _direction := Vector2.ZERO
var _think_in := 0.0
## Frames still to leave out of the timing.
var _skip := 0
var _warmup := 0.0
var _done := false

## --hitches: the slowest frame not printed, in seconds (0 for off); render
## pipelines prepared so far at the last frame and the one before.
var _hitch := 0.0
var _pipelines := [0, 0]
## --art-loads: what times them, null without it.
var _art_loads: ArtLoads = null
## The window being filled: {day, seconds, frames, worst, alive, draws}, draws
## the draw calls added up over its frames.
var _window: Dictionary = {}
var _windows: Array[Dictionary] = []
## Week -> {spawned, defeated, alive, samples, peak, level}.
var _weeks: Dictionary = {}
## Day -> {alive, samples, level, hit_points}.
var _days: Dictionary = {}
var _choices: PackedStringArray = []
## Places ridden up to, and when: MapSite -> GameClock time.
var _tried: Dictionary = {}
## Week -> {touch, shot, hits}: Hit Points lost to creatures touching the Hero
## and to everything else.
var _hurt: Dictionary = {}
## Places visited, by id.
var _visits: PackedStringArray = []
## --trace: the game time of the next state line.
var _trace_next := 0.0
## Creature id -> [spawned, defeated].
var _by_creature: Dictionary = {}
## Enemies that came in Month 3 by log name (a stack's tier after its creature):
## the level 6s and 7s among them are printed, for judging the late crowd.
var _month_three: Dictionary = {}
## What the bot rode for at its last think (INF for nothing), and the place when
## it was one: it stays with them unless another is clearly nearer.
var _goal_at := Vector2.INF
var _goal_site: MapSite = null
## When it set out for that place: one it can't get to is given up.
var _site_since := 0.0
## How near it has got to what it rides for, and when it last got nearer.
var _goal_nearest := INF
var _goal_nearer_at := 0.0
## Loot and places it couldn't get nearer to and leaves alone for now: {at, until}.
var _given_up: Array[Dictionary] = []
## It rode for the enemy castle at its last think; seconds spent besieging it, and
## when at the last think; the time before which it leaves the castle alone.
var _besieges := false
var _siege_spent := 0.0
var _siege_thought := 0.0
var _siege_after := 0.0
## The map as a grid of tiles for finding routes, each weighed by how slowly the Hero
## rides there; the tiles kept clear of round guarded banks, by bank; the route now
## ridden, the goal it leads to and when it is found anew.
var _routes: AStarGrid2D = null
var _bank_tiles: Dictionary = {}
var _route := PackedVector2Array()
var _route_goal := Vector2.INF
var _route_until := 0.0
## Where banks stood at the last think whose guards sleep.
var _asleep: Array[Vector2] = []
## How near such a bank its guard wakes, on this difficulty.
var _wake := 0.0
## Whether the Hero had no room for another secondary skill at the last think.
var _skills_full := false
## The way it last rode round a crowd to its goal, ZERO before any.
var _way := Vector2.ZERO
## Experience the defeated enemies dropped in the run.
var _xp_dropped := 0


## The launch options meant for the bot, as {name: value}.
static func options() -> Dictionary:
	var result := {}
	for argument in OS.get_cmdline_user_args():
		var name := argument.trim_prefix("--").get_slice("=", 0)
		if name in ["autoplay", "stress", "seconds", "spread", "difficulty", "plus", "god", "slot", "hero", "grails", "trace", "pandora", "abilities-off", "town", "export", "tune", "hitches", "art-loads"]:
			result[name] = argument.get_slice("=", 1) if "=" in argument else ""
	return result


## Whether the launch asks for the bot (--autoplay or --stress).
static func requested() -> bool:
	var given := options()
	return given.has("autoplay") or given.has("stress")


# --hitches: prints the frame when it took longer than asked, with the render
# pipelines (all kinds Performance counts, which count up from the start)
# prepared in this frame and the one before.
func _print_hitch(delta: float) -> void:
	var total := 0
	for monitor: Performance.Monitor in [Performance.PIPELINE_COMPILATIONS_CANVAS,
			Performance.PIPELINE_COMPILATIONS_MESH, Performance.PIPELINE_COMPILATIONS_SURFACE,
			Performance.PIPELINE_COMPILATIONS_DRAW, Performance.PIPELINE_COMPILATIONS_SPECIALIZATION]:
		total += int(Performance.get_monitor(monitor))
	if delta > _hitch:
		print("Hitch: Day %d, %.1f s, frame %.1f ms, script %.1f ms, pipelines prepared %d (frame before %d, %d so far)%s" % [
				Calendar.day, GameClock.now(), 1000.0 * delta,
				1000.0 * Performance.get_monitor(Performance.TIME_PROCESS), total - _pipelines[0],
				_pipelines[0] - _pipelines[1], total, ", paused" if get_tree().paused else ""])
	_pipelines = [total, _pipelines[0]]


# Checks the options, moves to the bot's own save, sets the difficulty and
# turns the sound off, then starts the run once the main scene is ready.
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var rules: Variant = JsonFile.load_field(BALANCE_PATH, "autoplay")
	if not rules is Dictionary:
		_quit(1)
		return
	_rules = rules
	_options = options()
	for pair: String in str(_options.get("tune", "")).split(",", false):
		var key := pair.get_slice(":", 0)
		if not (_rules.get(key) is float or _rules.get(key) is int) or not pair.get_slice(":", 1).is_valid_float():
			printerr("autoplay: --tune: '%s' is not one of the bot's numbers with a number" % pair)
			_quit(1)
			return
		_rules[key] = pair.get_slice(":", 1).to_float()
	var slot := str(_options.get("slot", "")).validate_filename()
	if slot != "":
		_folder += slot + "/"
		_save_path = _folder + "save.json"
		_settings_path = _folder + "settings.json"
	var difficulty: String = _options.get("difficulty", "normal")
	if not difficulty in Settings.difficulty_ids():
		printerr("autoplay: --difficulty must be one of %s" % [Settings.difficulty_ids()])
		_quit(1)
		return
	var profiles: Dictionary = _rules.get("towns", {})
	if _options.has("town") and not profiles.has(str(_options["town"])):
		printerr("autoplay: --town must be one of %s" % [profiles.keys()])
		_quit(1)
		return
	if _options.has("stress") and int(_options["stress"]) < 1:
		printerr("autoplay: --stress needs a number of creatures")
		_quit(1)
		return
	_use_own_save()
	for ability: String in str(_options.get("abilities-off", "")).split(",", false):
		if ability == "all":
			EnemyAbilities.switch_all(false)
		elif EnemyAbilities.entry(ability).is_empty():
			printerr("autoplay: --abilities-off: no enemy ability '%s'" % ability)
			_quit(1)
			return
		else:
			EnemyAbilities.override(ability, "off", true)
	# In the bot's own save: Grail buildings unlock Ultimate (docs/ULTIMATE-PLAN.md).
	var towns := TownRules.town_ids()
	for i in clampi(int(_options.get("grails", "0")), 0, towns.size()):
		SaveData.add_building(towns[i], TownRules.GRAIL, {})
	Settings.difficulty = difficulty
	if int(_options.get("plus", "0")) > 0:
		SaveData.add_difficulty_won("impossible")
		# Every tier open, as if won just below it.
		SaveData.add_plus_won("autoplay", Settings.impossible_plus_max())
	Settings.impossible_plus = int(_options.get("plus", "0"))
	Settings.faction = "castle"
	_hitch = maxf(0.0, float(_options.get("hitches", "0"))) / 1000.0
	Settings.muted = true
	# Nobody watches the window: losing its focus mustn't pause the run for good.
	Settings.pause_on_focus_loss = false
	# Without a window frame times mean nothing; see also _report_time().
	_timed = DisplayServer.get_name() != "headless"
	if _timed:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
	# Deferred, so the main scene has finished setting up.
	_begin.call_deferred()


# Nothing the bot does may reach the player's save.
func _use_own_save() -> void:
	DirAccess.make_dir_recursive_absolute(_folder)
	SaveData.path = _save_path
	SaveData.settings_path = _settings_path
	# The copies too, or the save would be taken back from them.
	for file in DirAccess.get_files_at(_folder):
		if file.begins_with(_save_path.get_file()) or file.begins_with(_settings_path.get_file()):
			DirAccess.remove_absolute(_folder.path_join(file))
	for file_path: String in SaveData.backups():
		DirAccess.remove_absolute(file_path)
	# The player's own settings are still on from the start: a seed must play the
	# same game whatever they are.
	for key in SaveData.SAVED_SETTINGS:
		Settings.set(key, Settings.default_value(key))
	SaveData.load_save()


# Starts the run with the chosen Hero, listening for what the report needs.
func _begin() -> void:
	_run = RUN.instantiate()
	_run.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_run)
	DamageTally.reset()
	DamageTally.enabled = true
	_run.creature_spawned.connect(_on_spawned)
	Events.creature_died.connect(_on_died)
	Events.run_ended.connect(_on_run_ended)
	# Once a Day, what should always hold; a problem is an error, which fails
	# tools/autoplay-seeds.ps1.
	Events.day_started.connect(func(_day: int) -> void:
		if not _done:
			for problem in Invariants.check(_run):
				push_error("Invariants: " + problem))
	Events.hero_damaged.connect(_on_hero_damaged)
	_run.map_objects.window_requested.connect(func(site: MapSite, _request: Dictionary) -> void:
		_visits.append(site.entry["id"]))
	Events.upgrade_chosen.connect(func(kind: String, id: String) -> void:
		_choices.append(id if kind == id else "%s %s" % [kind, id]))
	var hero_id: String = _options.get("hero", HeroData.all()[0]["id"])
	if HeroData.find(hero_id).is_empty():
		printerr("autoplay: no Hero '%s'" % hero_id)
		_quit(1)
		return
	if _options.has("town"):
		_build_town(HeroData.home_town(HeroData.find(hero_id)), str(_options["town"]))
	_run.start(hero_id)
	if _run.hero == null:
		_quit(1)
		return
	_run.hero.invulnerable = _options.has("god") or _options.has("stress")
	var army: PackedStringArray = []
	for tier in range(1, RunLog.TIERS + 1):
		if _run.allies.in_tier(tier) != null:
			army.append("%s %d" % [_run.allies.in_tier(tier).creature_id, _run.allies.count(tier)])
	print("Start: primary skills %s, %d artifacts worn, army %s" % [_run.hero.stats.primary_skills().values(),
			_run.hero.artifacts.ids().size(), ", ".join(army) if not army.is_empty() else "none"])
	var months := str(_options.get("autoplay", ""))
	if months.is_valid_int() and months.to_int() > 0:
		_run.victory_days = months.to_int() * Calendar.DAYS_PER_WEEK * Calendar.WEEKS_PER_MONTH
	_warmup = _rules["warmup_seconds"]
	if _options.has("art-loads"):
		_art_loads = ArtLoads.new()
		add_child(_art_loads)
		_art_loads.start()
	if _options.has("stress"):
		_fill(int(_options["stress"]))


# The Town as the profile has it (autoplay.towns), in the bot's own save: its
# buildings, its artifacts found and worn as the chosen preset, its war machines
# bought for the run, and the Towns unlocked. Buildings the Town doesn't have
# (another Town's own) are left out, and said so.
func _build_town(town: String, profile: String) -> void:
	var entry: Dictionary = _rules["towns"][profile]
	var skipped: Array = []
	for building: String in entry["buildings"]:
		if TownRules.building(town, building).is_empty():
			skipped.append(building)
		else:
			SaveData.add_building(town, building, {})
	for artifact: String in entry["artifacts"]:
		SaveData.add_artifact(town, artifact)
	var preset := SaveData.chosen_artifact_preset(town)
	SaveData.set_artifact_preset(town, preset, entry["artifacts"])
	for machine: String in entry["war_machines"]:
		SaveData.add_war_machine(machine, {})
	for unlocked in towns_to_unlock(town, int(entry["towns_unlocked"]), Rng.current_seed):
		SaveData.unlock_town(unlocked)
	print("Town %s as '%s': %d buildings, %d artifacts, %d Towns unlocked%s" % [town, profile,
			SaveData.built(town).size(), SaveData.artifact_preset(town, preset).size(), SaveData.towns_unlocked().size(),
			"; not this Town's: %s" % ", ".join(skipped) if not skipped.is_empty() else ""])


## The Towns a profile has unlocked: the Hero's own and others, count in all (every one that
## can be unlocked when there are fewer). The seed picks the others, without drawing from Rng,
## so the castles left to lay differ from seed to seed.
static func towns_to_unlock(own: String, count: int, run_seed: int) -> Array[String]:
	var others := TownUnlocks.unlockable().filter(func(town: String) -> bool: return town != own)
	var place := func(town: String) -> int: return hash([run_seed, "towns_unlocked", town])
	others.sort_custom(func(a: String, b: String) -> bool: return place.call(a) < place.call(b))
	var towns: Array[String] = [own]
	towns.append_array(others.slice(0, maxi(count - 1, 0)))
	return towns


# Creatures of every level, scattered over the view at once.
func _fill(count: int) -> void:
	_run.set_spawning(false)
	var pool := ContentFilter.creatures(Settings.faction)
	var half := get_viewport().get_visible_rect().size / 2.0 * maxf(float(_options.get("spread", "1")), 0.1)
	for i in count:
		var raw: Dictionary = pool[Rng.randi_range(0, pool.size() - 1)]
		var offset := Vector2(Rng.randf() * 2.0 - 1.0, Rng.randf() * 2.0 - 1.0) * half
		_run.spawn_creature(EnemyFactory.create(raw), _run.hero.position + offset)


# Each frame: answers whatever window is up as a player would, steers every
# think_interval, samples the numbers, and ends a stress test on time.
func _process(delta: float) -> void:
	if _done or _run == null or _run.hero == null:
		return
	if _options.has("trace") and GameClock.now() >= _trace_next:
		_trace_next += maxf(float(_options["trace"]), 0.01)
		var hero: Node2D = _run.hero
		# Sums of every creature's place and Hit Points: one moved differently, and they differ.
		var places := Vector2.ZERO
		var health := 0.0
		for creature in SpatialGrid.all():
			places += creature.position
			health += creature.hp
		var stick := Input.get_vector("move_left", "move_right", "move_up", "move_down")
		print("trace %.3f hero %.2f,%.2f hp %.3f enemies %d at %.2f,%.2f hp %.2f rng %d steer %.3f,%.3f stick %.3f,%.3f think %.3f" % [
				GameClock.now(), hero.position.x, hero.position.y, hero.hp, SpatialGrid.count(), places.x, places.y,
				health, Rng.state(), _direction.x, _direction.y, stick.x, stick.y, _think_in])
	if _options.has("pandora") and _run.pandora_day == 0 and Calendar.day >= int(_options["pandora"]):
		var box: Dictionary = MapObjectManager.find("pandoras_box").get("effect", {})
		_run.open_pandora(float(box.get("score_mult", 1.0)))
	if _run.chest_waiting():
		_run.choose_chest("experience")
	# The Prison's show is skipped; a place on the map: its first card, or OK.
	var show: PrisonShow = _run.prison_show()
	if show != null:
		show.skip()
	# The puzzle map is closed at once.
	var puzzle: PuzzleWindow = _run.puzzle_window()
	if puzzle != null:
		puzzle.closed.emit()
	# The Seer's map is closed at once.
	if _run.seer_window() != null:
		_run.answer_place("")
	var place: MapObjectWindow = _run.place_window()
	if place != null:
		_run.answer_place(_best_card(place.cards.keys()))
	if _run.place_shop() != null:
		# A University: the first skill it can pay for, as a player would, then leave.
		var shop: Control = _run.place_shop()
		if shop.has_method("first_affordable") and not shop.first_affordable().is_empty():
			shop.buy(shop.first_affordable())
		_run.answer_place("")
	var offers := _run.level_up_offers()
	if not offers.is_empty():
		_run.choose_level_up(_pick(offers))
	if GameClock.is_paused():
		# The frames around a window opening aren't play.
		_skip = 2
		return
	_think_in -= delta
	if _think_in <= 0.0 and not _options.has("stress"):
		_think_in = _rules["think_interval"]
		_steer(_best_direction())
	_sample(delta)
	if _options.has("stress"):
		var seconds := float(_options.get("seconds", _rules["stress_seconds"]))
		if GameClock.now() >= seconds:
			_report("%.0f seconds done" % seconds)


# What a player would take: the level-up card worth most by the settings' picks.
func _pick(offers: Array) -> Dictionary:
	var best: Dictionary = offers[0]
	for offer: Dictionary in offers:
		if _worth(offer) > _worth(best):
			best = offer
	return best


# The card to take in a place's window, "" for none: the spell worth most (never
# Town Portal: a shrine always offers it, and it ends the run), or the first card.
func _best_card(ids: Array) -> String:
	var best := ""
	var best_worth := -1.0
	for id: String in ids:
		var worth := 0.0 if SpellData.find(id).is_empty() else _spell_worth(id)
		if worth > best_worth:
			best = id
			best_worth = worth
	return best


# How much the bot wants a spell, or a level more of one it knows: by its place
# among the settings' spells, and more for one it knows (a few spells raised high
# beat many at Basic).
func _spell_worth(id: String) -> float:
	# Town Portal ends the run at once.
	if id == "town_portal":
		return -1.0
	var picks: Dictionary = _rules["picks"]
	var place: int = (picks["spells"] as Array).find(id)
	var worth: float = picks["unlisted_spell"]
	if place >= 0:
		worth = float(picks["first_spell"]) - float(picks["spell_step"]) * place
	return worth + (float(picks["known_spell"]) if id in _run.hero.spellbook.ids() else 0.0)


# How much the bot wants a level-up card, by the settings' picks.
func _worth(offer: Dictionary) -> float:
	var picks: Dictionary = _rules["picks"]
	if offer["kind"] == "spell":
		return _spell_worth(offer["id"])
	var place: int = (picks["skills"] as Array).find(offer["id"])
	if place < 0:
		return picks["unlisted_skill"]
	return float(picks["first_skill"]) - float(picks["skill_step"]) * place


# Tries each direction a short way ahead, and standing still. Only creatures
# about to reach the Hero count as danger, so the Hero's creatures get to fight
# beside them. Shots in flight are stepped out of; a crowd farther ahead, slow
# ground and the map's edge are steered round; whatever is worth fetching pulls.
func _best_direction() -> Vector2:
	var hero := _run.hero
	var threats := SpatialGrid.in_radius(hero.position, _rules["sight"])
	var banks := _guarded_banks()
	_asleep = banks
	# Both once a think, as every place asks: the first copies the banks' rules, the
	# second goes through the Town's buildings.
	_wake = float(BANK.for_difficulty(_run.map_objects.rules()["bank"], Settings.difficulty)["wake"])
	_skills_full = hero.skills.ids().size() >= LevelUpPool.skill_cap(hero)
	var keep_off := _wake * BANK_BERTH
	var goal := _goal(threats)
	var count := int(_rules["directions"])
	# Towards the goal, or round the creatures standing in the way of it.
	# How far each way is open before a wall of the enemy castle.
	var wall_reach := maxf(float(_rules["wall_reach"]), float(_rules["look_ahead"]))
	var open := PackedFloat32Array()
	for i in count:
		open.append(_open_way(Vector2.from_angle(TAU * i / count), wall_reach))
	_way = _way_round(_next_on_route(goal, banks, keep_off), threats, open) if goal != Vector2.INF else Vector2.ZERO
	var ahead: float = _rules["look_ahead"]
	var far: float = _rules["far_ahead"]
	var crowd_radius: float = _rules["crowd_radius"]
	# How near each creature strikes from; a flyer lands to strike, so on the
	# ground or in the air alike.
	var clearance := float(CreatureBehavior.rules()["hero_clearance"])
	var speed := maxf(hero.speed_now(), 1.0)
	# Dragged by a crowd: away from where it presses.
	var drag := hero.molasses() / maxf(hero.slow_limit(), 0.01)
	var away := Vector2.ZERO
	if drag > 0.0:
		for creature in threats:
			if creature.position.distance_to(hero.position) <= clearance + creature.radius + MOLASSES_REACH:
				away += hero.position - creature.position
		away = away.normalized()
	var seconds := ahead / speed
	var cut := hero.stats.get_stat("scenery_cut")
	var shots := _run.enemy_shots().flying()
	var shot_seconds: float = _rules["shot_seconds"]
	var shot_gap: float = _rules["shot_gap"]
	var inside := Rect2()
	if hero.map != null:
		inside = hero.map.bounds.grow(-float(_rules["edge_margin"]))
	var safe: float = _rules["safe_gap"]
	# Its defenders' middle: their Defend holds the crowd off while it stays by them.
	var guard := _defenders_at() if not threats.is_empty() else Vector2.INF
	var near := float(_rules["defender_near"])
	# How near each creature strikes from; a flyer lands to strike, so on the
	# ground or in the air alike.
	# How hard each creature's blow is on the Hit Points left, 0 to 1 (hard_share and
	# above): the harder, the wider the berth (hard_berth) and the more it counts (hard_more).
	var hard := PackedFloat32Array()
	for creature in threats:
		var share := creature.damage_dealt() * hero.defense_mult(creature.attack) / maxf(hero.hp, 1.0)
		hard.append(clampf(share / float(_rules["hard_share"]), 0.0, 1.0))
	var hard_berth: float = _rules["hard_berth"]
	var hard_more: float = _rules["hard_more"]
	# Land mines before the enemy castle's walls near enough to ride onto.
	var mine_gap: float = _rules["mine_gap"]
	var mines: Array[Vector2] = []
	if _run.siege_castle() != null:
		for spot in _run.siege_castle().mines.points():
			if spot.distance_to(hero.position) < ahead + mine_gap:
				mines.append(spot)
	# The moat too, unless it is on its way in through a breach.
	var moat := hero.map.siege_ground if hero.map != null else null
	if moat != null and _besieges and moat.is_breached():
		moat = null
	var best := Vector2.ZERO
	var best_score := -INF
	for i in count + 1:
		var direction := Vector2.ZERO if i == count else Vector2.from_angle(TAU * i / count)
		# Slow ground shortens the step, while most creatures cross it freely.
		var pace := 1.0
		if hero.map != null and direction != Vector2.ZERO:
			pace = minf(hero.map.speed_factor(hero.position + direction * ahead * 0.5, cut),
					hero.map.speed_factor(hero.position + direction * ahead, cut))
		# A wall ends the step: pressing into it is standing still in the crowd.
		var probe := hero.position + direction * (ahead * pace if i == count else minf(ahead * pace, open[i]))
		var far_probe := hero.position + direction * far * pace
		var danger := 0.0
		var crowd := 0
		for j in threats.size():
			var creature := threats[j]
			# Where it will be once the Hero has made the step.
			var theirs := creature.position.move_toward(probe, creature.speed * creature.speed_mult() * seconds)
			var gap := probe.distance_to(theirs) - creature.radius - clearance
			var berth := safe + hard_berth * hard[j]
			if gap < berth:
				danger += pow(minf((berth - gap) / berth, 1.5), 2.0) * (1.0 + hard_more * hard[j])
			if direction != Vector2.ZERO and far_probe.distance_to(creature.position) < crowd_radius:
				crowd += 1
		var score: float = -float(_rules["danger_weight"]) * danger - float(_rules["crowd_weight"]) * crowd
		# A shot flies straight: riding this way, how near does each one pass, and
		# how soon? Sooner is worse.
		var mine := direction * speed * pace
		for j in range(0, shots.size(), 2):
			var apart := shots[j] - hero.position
			var closing := shots[j + 1] - mine
			var when := clampf(-apart.dot(closing) / maxf(closing.length_squared(), 1.0), 0.0, shot_seconds)
			if (apart + closing * when).length() < shot_gap:
				score -= float(_rules["shot_weight"]) * (1.0 - 0.5 * when / shot_seconds)
		score += float(_rules["keep_weight"]) * direction.dot(_direction)
		score += float(_rules["slowed_weight"]) * drag * direction.dot(away)
		score -= float(_rules["slow_weight"]) * (1.0 - pace)
		if i < count and open[i] < ahead:
			score -= float(_rules["wall_weight"]) * (1.0 - open[i] / ahead)
		if guard != Vector2.INF:
			score -= float(_rules["defender_weight"]) * clampf((probe.distance_to(guard) - near) / near, 0.0, 2.0)
		# The edge is a trap: creatures close in from every other side.
		if hero.map != null and not inside.has_point(probe):
			score -= float(_rules["edge_weight"])
		for spot in mines:
			if Geometry2D.get_closest_point_to_segment(spot, hero.position, probe).distance_to(spot) < mine_gap:
				score -= float(_rules["mine_weight"])
		if moat != null and moat.is_moat(probe):
			score -= float(_rules["moat_weight"])
		# A guard asleep by its bank is out of SpatialGrid, but a player sees it
		# and keeps clear; the nearer its bank, the worse.
		for bank in banks:
			score -= BANK_AVOID * maxf(1.0 - probe.distance_to(bank) / keep_off, 0.0)
		if goal != Vector2.INF:
			score += float(_rules["goal_weight"]) * direction.dot(_way)
		elif direction == Vector2.ZERO and not threats.is_empty():
			# Nothing to fetch: stand by the Hero's creatures while they fight.
			score += float(_rules["hold_weight"])
		if score > best_score:
			best = direction
			best_score = score
	if _options.has("trace"):
		var shot_sum := Vector2.ZERO
		for shot in shots:
			shot_sum += shot
		print("think %.3f goal %s shots %d %.2f,%.2f banks %d threats %d best %.4f" % [GameClock.now(), goal,
				shots.size(), shot_sum.x, shot_sum.y, banks.size(), threats.size(), best_score])
	return best


# The point to make for on the way to goal: route_ahead pixels along the fastest route
# there, which goes round mountains, lakes, the enemy castle and guarded banks, and
# along roads. The goal itself when it is near or no route is found.
func _next_on_route(goal: Vector2, banks: Array[Vector2], keep_off: float) -> Vector2:
	var hero := _run.hero
	var map := hero.map
	var reach: float = _rules["route_ahead"]
	if map == null or reach <= 0.0 or hero.position.distance_to(goal) <= float(map.tile) * 1.5:
		return goal
	if _routes == null:
		_lay_routes()
	_mark_banks(banks, keep_off)
	if GameClock.now() >= _route_until or _route_goal.distance_to(goal) > float(map.tile):
		_route_until = GameClock.now() + float(_rules["route_seconds"])
		_route_goal = goal
		var from := map.cell_at(hero.position)
		var to := map.cell_at(map.clamp_inside(goal, map.tile))
		_route = _routes.get_point_path(from, to, true) if _routes.is_in_boundsv(from) and _routes.is_in_boundsv(to) \
				else PackedVector2Array()
	if _route.size() < 2:
		return goal
	# From the point of the route nearest the Hero, on by reach.
	var nearest := 0
	for i in _route.size():
		if hero.position.distance_squared_to(_route[i]) < hero.position.distance_squared_to(_route[nearest]):
			nearest = i
	var ahead := nearest
	while ahead < _route.size() - 1 and hero.position.distance_to(_route[ahead]) < reach:
		ahead += 1
	return goal if ahead == _route.size() - 1 and hero.position.distance_to(_route[ahead]) < reach else _route[ahead]


# The whole map's tiles, each weighed by the best speed anywhere over its own.
func _lay_routes() -> void:
	var map := _run.hero.map
	_routes = AStarGrid2D.new()
	_routes.region = Rect2i(map.cell_at(map.bounds.position + Vector2.ONE), Vector2i(map.size, map.size))
	_routes.cell_size = Vector2(map.tile, map.tile)
	_routes.offset = map.middle_of(Vector2i.ZERO)
	_routes.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_routes.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_routes.update()
	_bank_tiles = {}
	for cell in _route_cells(_routes.region):
		_routes.set_point_weight_scale(cell, _tile_weight(cell))
		if map.siege_ground != null:
			var at := map.middle_of(cell)
			_routes.set_point_solid(cell, map.siege_ground.is_blocked(at) or map.siege_ground.is_inside(at))


# How much slower than on the best road the Hero rides over a tile, the moat more.
func _tile_weight(cell: Vector2i) -> float:
	var map := _run.hero.map
	var at := map.middle_of(cell)
	var slow := 10.0 if map.siege_ground != null and map.siege_ground.is_moat(at) else 1.0
	return slow * ROUTE_BEST_SPEED / maxf(map.speed_factor(at), 0.05)


# Every tile of an area, row by row.
func _route_cells(area: Rect2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			cells.append(Vector2i(x, y))
	return cells


# Tiles round a bank whose guard sleeps cost route_bank times as much, until it wakes.
func _mark_banks(banks: Array[Vector2], keep_off: float) -> void:
	var changed := false
	for bank: Vector2 in _bank_tiles.keys():
		if not bank in banks:
			for cell: Vector2i in _bank_tiles[bank]:
				_routes.set_point_weight_scale(cell, _tile_weight(cell))
			_bank_tiles.erase(bank)
			changed = true
	var map := _run.hero.map
	for bank in banks:
		# One whose tiles were freed with another's gets them back.
		if _bank_tiles.has(bank) and not changed:
			continue
		var corner := map.cell_at(bank - Vector2(keep_off, keep_off))
		var end := map.cell_at(bank + Vector2(keep_off, keep_off)) + Vector2i.ONE
		var cells: Array[Vector2i] = []
		for cell in _route_cells(Rect2i(corner, end - corner).intersection(_routes.region)):
			if map.middle_of(cell).distance_to(bank) < keep_off:
				cells.append(cell)
				_routes.set_point_weight_scale(cell, _tile_weight(cell) * float(_rules["route_bank"]))
		_bank_tiles[bank] = cells


# Whether a point lies too near a bank whose guard sleeps to ride there.
func _by_guarded_bank(at: Vector2) -> bool:
	for bank in _asleep:
		if at.distance_to(bank) < _wake:
			return true
	return false


# Whether a point lies behind the enemy castle's walls or in its moat while the Hero is
# outside: Experience there keeps coming, and none of it can be had.
func _behind_walls(at: Vector2) -> bool:
	var ground := _run.hero.map.siege_ground if _run.hero.map != null else null
	return ground != null and not ground.is_inside(_run.hero.position) \
			and (ground.is_inside(at) or ground.is_blocked(at) or ground.is_moat(at))


# The way to ride for the goal: straight at it, or the nearest way to that with
# fewer creatures in it. Each creature within round_reach (and no farther than
# the goal) blocks the ways that pass within round_width of it, and counts as
# round_block radians of turning; turning from the way ridden last counts
# round_keep times as much, so the bot doesn't waver between left and right.
func _way_round(goal: Vector2, threats: Array[Creature], open: PackedFloat32Array) -> Vector2:
	var count := open.size()
	var hero_at := _run.hero.position
	var straight := hero_at.angle_to_point(goal)
	var reach := minf(hero_at.distance_to(goal), float(_rules["round_reach"]))
	var width: float = _rules["round_width"]
	var blocked := PackedFloat32Array()
	blocked.resize(count)
	for creature in threats:
		var to := creature.position - hero_at
		var away := to.length()
		if away > reach + creature.radius:
			continue
		var bearing := to.angle()
		var half := asin(clampf((creature.radius + width) / maxf(away, 1.0), 0.0, 1.0))
		for i in count:
			if absf(angle_difference(TAU * i / count, bearing)) <= half:
				blocked[i] += 1.0
	var last := _way.angle()
	var best := straight
	var best_cost := INF
	for i in count + 1:
		# The straight way too, which the ways tried seldom match.
		var angle := straight if i == count else TAU * i / count
		var block := 0.0
		# A wall nearer than the goal shuts the way, as wall_block radians of turning.
		var free := _open_way(Vector2.from_angle(angle), float(_rules["wall_reach"])) if i == count else open[i]
		var walled := float(_rules["wall_block"]) if free < minf(float(_rules["wall_reach"]), hero_at.distance_to(goal)) else 0.0
		if i == count:
			for creature in threats:
				var to := creature.position - hero_at
				if to.length() <= reach + creature.radius and absf(angle_difference(angle, to.angle())) \
						<= asin(clampf((creature.radius + width) / maxf(to.length(), 1.0), 0.0, 1.0)):
					block += 1.0
		else:
			block = blocked[i]
		var cost := absf(angle_difference(angle, straight)) + float(_rules["round_block"]) * block + walled
		if _way != Vector2.ZERO:
			cost += float(_rules["round_keep"]) * absf(angle_difference(angle, last))
		if cost < best_cost:
			best = angle
			best_cost = cost
	return Vector2.from_angle(best)


# How many pixels the Hero can ride that way from where they stand before a
# wall of the enemy castle (SiegeGround), reach at most.
func _open_way(direction: Vector2, reach: float) -> float:
	var hero := _run.hero
	var ground := hero.map.siege_ground if hero.map != null else null
	if ground == null:
		return reach
	var step := maxf(ground.cell, 4.0)
	var done := step
	while done <= reach:
		if ground.is_blocked(hero.position + direction * done):
			return done - step
		done += step
	return reach


# The middle of the army's defenders, INF with none.
func _defenders_at() -> Vector2:
	var sum := Vector2.ZERO
	var count := 0
	for ally in _run.allies.all():
		if ally.role == "defender":
			sum += ally.position
			count += 1
	return sum / count if count > 0 else Vector2.INF


# How near the Hero a creature strikes from (CreatureBehavior's reach): its body
# and the Hero's clearance, and further off while it flies.
func _reach(creature: Creature) -> float:
	var rules := CreatureBehavior.rules()
	var reach: float = creature.radius + float(rules["hero_clearance"])
	return reach + float(rules["fly_height"]) if creature.airborne else reach


# Where banks stand whose guards are still asleep at their posts.
func _guarded_banks() -> Array[Vector2]:
	var result: Array[Vector2] = []
	for site in _run.map_objects.sites:
		var guard: Variant = site.state.get("guard")
		if guard is Creature and (guard as Creature).is_alive() and guard.behavior is BankGuardBehavior \
				and not (guard.behavior as BankGuardBehavior).awake:
			result.append(site.position)
	return result


# What to ride for: Experience, a chest or a resource pile with few creatures
# on it, or a place, whichever is nearest for its worth. INF for nothing.
# Experience counts as nearer the more levels its heap brings, and what
# the bot already rides for as nearer too, so it doesn't turn at every step.
func _goal(threats: Array[Creature]) -> Vector2:
	var hero_at := _run.hero.position
	var places := _run.experience.pickup_positions()
	var worths := _run.experience.pickup_values()
	places.append_array(_run.chests.positions())
	for pile in _run.resources.piles():
		places.append(pile["node"].position)
	var clear: float = _rules["goal_clear"]
	var sight: float = _rules["sight"]
	var keep: float = _rules["goal_keep"]
	var need := maxf(_run.experience.threshold(_run.experience.level + 1) - _run.experience.experience, 1.0)
	# Experience lying together is worth riding for as one heap.
	var heap: float = _rules["heap_size"]
	var heaps: Dictionary[Vector2i, float] = {}
	for i in worths.size():
		var cell := Vector2i((places[i] / heap).floor())
		heaps[cell] = heaps.get(cell, 0.0) + worths[i]
	var best := Vector2.INF
	var best_cost := INF
	_given_up = _given_up.filter(func(entry: Dictionary) -> bool: return GameClock.now() < entry["until"])
	for i in places.size():
		var place := places[i]
		var away := hero_at.distance_to(place)
		var cost := away
		if i < worths.size():
			cost /= float(_rules["crumb_worth"]) + float(_rules["worth_pull"]) * minf(heaps[Vector2i((place / heap).floor())] / need, float(_rules["stone_most"]))
		# Lying Experience is dragged along with the view, so the same piece has moved a little.
		if _goal_site == null and place.distance_to(_goal_at) < float(_rules["goal_same"]):
			cost *= keep
		# The tests that cost most last: few places are nearer than the best so far.
		if cost >= best_cost or _is_given_up(place) or _by_guarded_bank(place) or _behind_walls(place):
			continue
		# Creatures standing on it make it a longer way; out of sight, who knows.
		if away < sight:
			for creature in threats:
				if creature.position.distance_to(place) < clear:
					cost += float(_rules["crowd_cost"])
		if cost < best_cost:
			best = place
			best_cost = cost
	var siege := _siege_goal()
	if siege != Vector2.INF:
		var cost := hero_at.distance_to(siege) / float(_rules["siege_worth"]) * (keep if _besieges else 1.0)
		if cost < best_cost:
			if _besieges:
				_siege_spent += GameClock.now() - _siege_thought
			_siege_thought = GameClock.now()
			_besieges = true
			_goal_site = null
			_goal_at = siege
			return siege if hero_at.distance_to(siege) > float(_rules["siege_near"]) else Vector2.INF
	_besieges = false
	var site := _site_goal(threats)
	if site != null:
		if site != _goal_site:
			_site_since = GameClock.now()
		if site.touches(_run.map_objects.hero_touch_box(hero_at)) \
				or (site == _goal_site and GameClock.now() - _site_since > float(_rules["site_patience"])):
			_tried[site] = GameClock.now()
		elif best_cost > _site_cost(site, threats):
			_watch_progress(_site_at(site), site == _goal_site)
			_goal_site = site
			_goal_at = _site_at(site)
			return _goal_at
	_watch_progress(best, _goal_site == null and best.distance_to(_goal_at) < float(_rules["goal_same"]))
	_goal_site = null
	_goal_at = best
	return best


# Where to ride to besiege the enemy castle: a catapult's place (to set one up, or to
# have it throw), and the keep once there is a way in. INF when it is taken, the Hero
# isn't up to it (siege_level, siege_health), has no catapult, or the siege has gone
# on for siege_patience seconds this time (then it rests for retry_seconds).
func _siege_goal() -> Vector2:
	var castle := _run.siege_castle()
	var hero := _run.hero
	if float(_rules["siege_worth"]) <= 0.0 or castle == null or castle.is_taken() or hero.map.siege_ground == null \
			or GameClock.now() < _siege_after or _run.experience.level < int(_rules["siege_level"]):
		return Vector2.INF
	if hero.hp < hero.max_hp() * float(_rules["siege_health"]) or _siege_spent > float(_rules["siege_patience"]):
		if _siege_spent > 0.0:
			_siege_after = GameClock.now() + float(_rules["retry_seconds"])
			_siege_spent = 0.0
		return Vector2.INF
	var ground := hero.map.siege_ground
	var door := castle.garrison.door
	if ground.is_breached() and (ground.is_inside(hero.position) or ground.can_reach(hero.position, door)):
		if castle.keep.at_keep():
			return hero.position
		var to := hero.position.direction_to(door)
		return hero.position + ground.steer(hero.position, door, to, true) * minf(hero.position.distance_to(door), 100.0)
	var catapults := castle.catapults
	if not catapults.in_season() or catapults.allowed() <= 0:
		return Vector2.INF
	var points := catapults.site_points()
	var best := Vector2.INF
	for i in points.size():
		# One set up already, or a place for one more.
		if (catapults.has_catapult(i) or catapults.placed() < catapults.allowed()) \
				and hero.position.distance_squared_to(points[i]) < hero.position.distance_squared_to(best):
			best = points[i]
	return best


# Where to ride for a place: its body, where touching counts, not its foot under
# the shadow's middle.
func _site_at(site: MapSite) -> Vector2:
	return site.position + site.body().get_center()


# Gives up the loot or place at goal, for goal_retry seconds, once the Hero has got no
# goal_progress pixels nearer to it for goal_patience seconds: a rock, a wall or
# a bank it keeps clear of can be worse to ride into than standing still. same:
# it rode for this at its last think too.
func _watch_progress(goal: Vector2, same: bool) -> void:
	var now := GameClock.now()
	var away := _run.hero.position.distance_to(goal)
	if not same or away <= _goal_nearest - float(_rules["goal_progress"]):
		_goal_nearest = away
		_goal_nearer_at = now
	elif now - _goal_nearer_at >= float(_rules["goal_patience"]):
		_given_up.append({"at": goal, "until": now + float(_rules["goal_retry"])})


# Whether this is where something was given up a moment ago.
func _is_given_up(place: Vector2) -> bool:
	for entry in _given_up:
		if place.distance_to(entry["at"]) < float(_rules["goal_same"]):
			return true
	return false


# The place cheapest to ride for (_site_cost), not used up and not tried a moment
# ago (a School the Hero can't pay stays as it is); null for none.
func _site_goal(threats: Array[Creature]) -> MapSite:
	var best: MapSite = null
	var best_cost := INF
	for site in _run.map_objects.sites:
		if site.used or site.waiting:
			continue
		if GameClock.now() - float(_tried.get(site, -INF)) < float(_rules["retry_seconds"]):
			continue
		var cost := _site_cost(site, threats)
		if cost < best_cost and not _is_given_up(_site_at(site)) and not _by_guarded_bank(_site_at(site)):
			best = site
			best_cost = cost
	return best


# The pixels to a place divided by its worth, so it can be set beside loot; more
# with creatures on it, less when the bot rides for it already. INF for a place
# too far away or of no use now.
func _site_cost(site: MapSite, threats: Array[Creature]) -> float:
	var at := _site_at(site)
	var away := _run.hero.position.distance_to(at)
	if away > float(_rules["place_range"]):
		return INF
	var worth := _site_worth(site)
	if worth <= 0.0:
		return INF
	var cost := away / worth
	if site == _goal_site:
		cost *= float(_rules["goal_keep"])
	if away < float(_rules["sight"]):
		for creature in threats:
			if creature.position.distance_to(at) < float(_rules["goal_clear"]):
				cost += float(_rules["crowd_cost"])
	return cost


# What a place is worth to the Hero now, by the kind of thing it does
# (place_worth): 0 when it would do nothing.
func _site_worth(site: MapSite) -> float:
	var hero := _run.hero
	var effect: Dictionary = site.entry["effect"]
	var worth := float((_rules["place_worth"] as Dictionary).get(effect["type"], 0.0))
	if worth <= 0.0:
		return 0.0
	match effect["type"]:
		"learn_spell":
			return worth if _can_learn(int(effect["spell_level"])) else 0.0
		"raise_spell":
			return worth if hero.spellbook.ids().any(func(id: String) -> bool: return _can_rise(id)) else 0.0
		"raise_primary":
			var behavior := _run.map_objects.behavior_of(site)
			if _run.experience.level < int(behavior.required_level(effect)) or not behavior.can_pay(effect.get("cost", {})):
				return 0.0
			var gain: Dictionary = effect["primary"] if effect.has("primary") else effect["choose"][0]
			var points := 0
			for skill: String in gain:
				points += int(gain[skill])
			return worth * points
		"learn_skill":
			if _skills_full:
				return 0.0
			var cost: Dictionary = effect.get("cost", {})
			return worth if cost.is_empty() or MapObjectManager.BEHAVIORS["raise_primary"].can_pay(cost) else 0.0
		"pull_experience":
			var lying := 0
			for value in _run.experience.pickup_values():
				lying += value
			var need := maxf(_run.experience.threshold(_run.experience.level + 1) - _run.experience.experience, 1.0)
			return worth * minf(lying / need, float(_rules["stone_most"]))
		"timed_boost":
			if effect.get("stat", "") == "invulnerable" or effect.has("regen"):
				if hero.hp < hero.max_hp() * float(_rules["low_health"]):
					return worth * float(_rules["low_health_mult"])
	return worth


# Whether a shrine of that level has a spell to teach or raise.
func _can_learn(spell_level: int) -> bool:
	var hero := _run.hero
	if hero.spellbook.ids().any(func(id: String) -> bool:
			return int(SpellData.find(id).get("spell_level", 0)) == spell_level and _can_rise(id)):
		return true
	return spell_level <= int(hero.stats.get_stat("max_spell_level")) \
			and hero.spellbook.learned_count() < int(JsonFile.cached(LevelUpPool.PATH)["spell_cap"])


# Whether a spell the Hero knows can still rise a level.
func _can_rise(id: String) -> bool:
	var spell := _run.hero.spellbook.get_spell(id)
	return spell.level < SpellBase.top_level(spell.data) and not SpellData.is_name_only(spell.data) \
			and not SpellData.is_artifact_only(spell.data)


# Holds the movement actions as a stick pushed that way would.
func _steer(direction: Vector2) -> void:
	_direction = direction
	var strengths := [-direction.x, direction.x, -direction.y, direction.y]
	for i in ACTIONS.size():
		if strengths[i] > 0.0:
			Input.action_press(ACTIONS[i], strengths[i])
		else:
			Input.action_release(ACTIONS[i])


# Notes the creature count, level and Hit Points for the Week and the Day, and
# frame times in one-second windows once warmed up.
func _sample(delta: float) -> void:
	var alive := SpatialGrid.count()
	var week := _week(Calendar.week)
	week["alive"] += alive
	week["samples"] += 1
	week["peak"] = maxi(week["peak"], alive)
	week["level"] = _run.experience.level
	if not _days.has(Calendar.day):
		_days[Calendar.day] = {"alive": 0, "samples": 0, "level": 1, "hit_points": 0.0}
	var day: Dictionary = _days[Calendar.day]
	day["alive"] += alive
	day["samples"] += 1
	day["level"] = _run.experience.level
	day["hit_points"] = 100.0 * _run.hero.hp / _run.hero.max_hp()
	_warmup -= delta
	if _hitch > 0.0:
		_print_hitch(delta)
	if _skip > 0:
		_skip -= 1
		return
	if not _timed or _warmup > 0.0:
		return
	if _window.is_empty():
		_window = {"day": Calendar.day, "at": GameClock.now(), "seconds": 0.0, "frames": 0, "worst": 0.0,
				"least": INF, "alive": 0, "draws": 0}
	_window["seconds"] += delta
	_window["draws"] += int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	_window["frames"] += 1
	_window["worst"] = maxf(_window["worst"], delta)
	_window["least"] = minf(_window["least"], delta)
	_window["alive"] = maxi(_window["alive"], alive)
	if _window["seconds"] >= WINDOW_SECONDS:
		_windows.append(_window)
		_window = {}


# A Week's totals, made on first use.
func _week(number: int) -> Dictionary:
	if not _weeks.has(number):
		_weeks[number] = {"spawned": 0, "defeated": 0, "alive": 0, "samples": 0, "peak": 0, "level": 1}
	return _weeks[number]


# Counts each enemy that came, for its Week and by creature.
func _on_spawned(creature: Creature) -> void:
	_week(Calendar.week)["spawned"] += 1
	_by_creature.get_or_add(creature.creature_id, [0, 0])[0] += 1
	if Calendar.month == 3:
		_count_month_three.call_deferred(creature, creature.serial)


# Counts a Month 3 enemy once its spawn is done (its stack tier set by then).
func _count_month_three(creature: Creature, serial: int) -> void:
	if not is_instance_valid(creature) or creature.serial != serial or creature.level < 6:
		return
	var kind := "L%d %s" % [creature.level, creature.log_name()]
	_month_three[kind] = int(_month_three.get(kind, 0)) + 1


# Counts each enemy defeated, for its Week and by creature.
func _on_died(creature_id: String, _position: Vector2, xp: int) -> void:
	_xp_dropped += xp
	_week(Calendar.week)["defeated"] += 1
	_by_creature.get_or_add(creature_id, [0, 0])[1] += 1


# A creature against the Hero as the blow lands means it touched; otherwise a
# shot or a spell did it.
func _on_hero_damaged(amount: float) -> void:
	if not _hurt.has(Calendar.week):
		_hurt[Calendar.week] = {"touch": 0.0, "shot": 0.0, "hits": 0}
	var week: Dictionary = _hurt[Calendar.week]
	var touching := false
	for creature in SpatialGrid.in_radius(_run.hero.position, 120.0):
		if creature.position.distance_to(creature.contact_spot(_run.hero)) <= _reach(creature) + TOUCH_SLACK:
			touching = true
			break
	week["touch" if touching else "shot"] += amount
	week["hits"] += 1


# The run is over: the report says how it ended.
func _on_run_ended(result: String, stats: Dictionary) -> void:
	if _options.has("export"):
		_export()
	_report("Defeat on Day %d" % stats["days"] if result == "defeat" else
			"survived all %d Days" % stats["days"])


# Writes the run just ended (the bot's save holds only it) as an export, named by
# difficulty, Town profile and seed, so bots at once don't meet in one file.
# player is "bot"; bot says how it was played.
func _export() -> void:
	var folder := str(_options["export"])
	DirAccess.make_dir_recursive_absolute(folder)
	# The player id file goes in the bot's own folder, not the exports.
	RunExport.folder_override = ProjectSettings.globalize_path(_folder)
	var data := RunExport.data()
	RunExport.folder_override = ""
	data["player"] = "bot"
	data["bot"] = {"town": str(_options.get("town", "")), "seed": Rng.current_seed, "hero": _run.hero.hero_id,
			"difficulty": Settings.difficulty, "plus": Settings.impossible_plus}
	var path := folder.path_join("bot-%s-%s-seed%d.json" % [Settings.difficulty, _options.get("town", "save"),
			Rng.current_seed])
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("autoplay: cannot write %s" % path)
		return
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	print("Exported: %s" % path)


# Prints the report and quits, once.
func _report(ending: String) -> void:
	if _done:
		return
	_done = true
	_steer(Vector2.ZERO)
	var stressed := _options.has("stress")
	print("")
	print("=== %s report ===" % ("Stress test" if stressed else "Balance"))
	print("Hero %s, %s, seed %d%s" % [_run.hero.hero_id, Settings.difficulty_name(), Rng.current_seed,
			", can't die" if _run.hero.invulnerable else ""])
	if stressed:
		print("Creatures asked for: %s" % _options["stress"])
	var seconds := GameClock.now()
	print("Ended: %s, after %d:%02d of play" % [ending, int(seconds) / 60, int(seconds) % 60])
	print("Level reached: %d.  Creatures defeated: %d.  Alive at the end: %d" % [_run.experience.level,
			_run.creatures_defeated(), SpatialGrid.count()])
	var lying := 0
	for worth in _run.experience.pickup_values():
		lying += worth
	print("Experience dropped by enemies: %d, of it left lying: %d (%.0f%%)" % [_xp_dropped, lying,
			100.0 * lying / maxi(_xp_dropped, 1)])
	print("Resources gathered: %s" % (_resource_text() if not _run.resources.collected.is_empty() else "none"))
	print("Chosen: %s" % (", ".join(_choices) if not _choices.is_empty() else "nothing"))
	print("Places visited: %s" % (", ".join(_visits) if not _visits.is_empty() else "none"))
	print("")
	print("Week  spawned  defeated  alive avg  alive peak  level")
	var numbers := _weeks.keys()
	numbers.sort()
	for number: int in numbers:
		var week: Dictionary = _weeks[number]
		print("%4d  %7d  %8d  %9d  %10d  %5d" % [number, week["spawned"], week["defeated"],
				week["alive"] / maxi(week["samples"], 1), week["peak"], week["level"]])
	_report_damage()
	_report_hurt()
	_report_time()
	if _art_loads != null:
		print("")
		print("\n".join(_art_loads.report()))
	_quit(0)


# Damage dealt to enemies each Week by DamageTally's groups, and the spells' share of it all.
func _report_damage() -> void:
	print("")
	print("Week   spells  creatures  ballista  spells %  catapult  offense")
	var numbers := DamageTally.by_week.keys()
	numbers.sort()
	for number: int in numbers:
		var week: Dictionary = DamageTally.by_week[number]
		var spells: float = week.get("spells", 0.0)
		var all := 0.0
		for amount: float in week.values():
			all += amount
		print("%4d  %7.0f  %9.0f  %8.0f  %8.0f  %8.0f  %7.0f" % [number, spells, week.get("creatures", 0.0),
				week.get("ballista", 0.0), 100.0 * spells / maxf(all, 1.0), week.get("catapult", 0.0),
				week.get("offense", 0.0)])
	var sources := DamageTally.totals.keys()
	sources.sort_custom(func(a: String, b: String) -> bool:
		return DamageTally.totals[a] > DamageTally.totals[b])
	print("Damage in the run: %s" % ", ".join(sources.map(func(source: String) -> String:
		return "%s %.0f" % [source.trim_prefix("spell/").trim_prefix("creature/"), DamageTally.totals[source]])))


# Hit Points the Hero lost, by Week: to creatures touching, and to shots.
func _report_hurt() -> void:
	print("")
	print("Week  hits  touching  shots")
	var numbers := _hurt.keys()
	numbers.sort()
	for number: int in numbers:
		var week: Dictionary = _hurt[number]
		print("%4d  %4d  %8.0f  %5.0f" % [number, week["hits"], week["touch"], week["shot"]])
	# What enemy creatures' abilities did (EnemyAbilities), hatred above all.
	var ids := _by_creature.keys()
	ids.sort_custom(func(a: String, b: String) -> bool: return _by_creature[a][0] > _by_creature[b][0])
	print("Enemies (defeated/spawned): %s" % ", ".join(ids.map(func(id: String) -> String:
		return "%s %d/%d" % [id, _by_creature[id][1], _by_creature[id][0]])))
	var kinds := _month_three.keys()
	kinds.sort_custom(func(a: String, b: String) -> bool: return _month_three[a] > _month_three[b])
	print("Month 3 level 6-7 (spawned): %s" % ", ".join(kinds.map(func(kind: String) -> String:
		return "%s %d" % [kind, _month_three[kind]])))
	var landed := EnemyAbilities.landed.keys()
	landed.sort()
	print("Enemy abilities landed on the Hero: %s" % (", ".join(landed.map(func(id: String) -> String:
		return "%s %d" % [id, EnemyAbilities.landed[id]])) if not landed.is_empty() else "none"))
	var on_creatures := EnemyAbilities.landed_creatures.keys()
	on_creatures.sort()
	print("Enemy abilities landed on the Hero's creatures: %s" % (", ".join(on_creatures.map(func(id: String) -> String:
		return "%s %d" % [id, EnemyAbilities.landed_creatures[id]])) if not on_creatures.is_empty() else "none"))
	var counted := EnemyAbilities.tally.keys()
	counted.sort()
	print("Enemy abilities (creatures with it / times it did something / how much): %s" % (
			", ".join(counted.map(func(id: String) -> String:
		var row: Dictionary = EnemyAbilities.tally[id]
		return "%s %d/%d/%.0f" % [id, row["creatures"], row["times"], row["amount"]])) if not counted.is_empty() else "none"))
	var hated := EnemyAbilities.hatred.keys()
	hated.sort()
	print("Hatred (creature x multiplier: damage added in blows): %s" % (", ".join(hated.map(func(id: String) -> String:
		var tally: Dictionary = EnemyAbilities.hatred[id]
		return "%s x%s: %.0f in %d" % [id, tally["mult"], tally["damage"], tally["blows"]])) if not hated.is_empty() else "none"))


# Creature count and frame time by Day, then every stretch below the target.
func _report_time() -> void:
	# Real frames never all last the same. If they did, --fixed-fps made them up.
	var measured := _total(_windows)
	if not _windows.is_empty() and measured["worst"] - measured["least"] < 0.000001:
		_timed = false
	var by_day := {}
	for window in _windows:
		if not by_day.has(window["day"]):
			by_day[window["day"]] = []
		by_day[window["day"]].append(window)
	print("")
	print(" Day  creatures  level  HP %" + ("  frame ms avg  worst" if _timed else ""))
	var days := _days.keys()
	days.sort()
	for number: int in days:
		var day: Dictionary = _days[number]
		var line := "%4d  %9d  %5d  %4.0f" % [number, day["alive"] / maxi(day["samples"], 1), day["level"],
				day["hit_points"]]
		if _timed and by_day.has(number):
			var total := _total(by_day[number])
			line += "  %12.1f  %5.1f" % [1000.0 * total["seconds"] / total["frames"], 1000.0 * total["worst"]]
		print(line)
	print("")
	if not _timed:
		print("Frame times: not measured. Run in a window, without --headless or --fixed-fps.")
		return
	if _windows.is_empty():
		print("Frame times: the run was too short to measure.")
		return
	var all := _total(_windows)
	print("Frames: %d, average %.1f ms (%.0f FPS), worst %.1f ms" % [all["frames"],
			1000.0 * all["seconds"] / all["frames"], all["frames"] / all["seconds"], 1000.0 * all["worst"]])
	print("Draw calls: %d a frame on average" % (all["draws"] / all["frames"]))
	var stretches := _slow_stretches()
	if stretches.is_empty():
		print("No stretch below %d FPS." % _rules["target_fps"])
		return
	for stretch: Array in stretches:
		var total := _total(stretch)
		print("BELOW %d FPS: Day %d, at %.0f s, for %.0f s: %.0f FPS average, up to %d creatures" % [
				_rules["target_fps"], stretch[0]["day"], stretch[0]["at"], total["seconds"],
				total["frames"] / total["seconds"], total["alive"]])


# Runs of windows that came in under the target, joined where they touch.
func _slow_stretches() -> Array:
	var result: Array = []
	var current: Array = []
	for window in _windows:
		if window["frames"] / window["seconds"] < _rules["target_fps"] - FPS_SLACK:
			current.append(window)
		elif not current.is_empty():
			result.append(current)
			current = []
	if not current.is_empty():
		result.append(current)
	return result


# Frame-time windows added up: seconds, frames and draws summed, the worst and
# least frame, and the most creatures.
func _total(windows: Array) -> Dictionary:
	var result := {"seconds": 0.0, "frames": 0, "worst": 0.0, "least": INF, "alive": 0, "draws": 0}
	for window: Dictionary in windows:
		result["seconds"] += window["seconds"]
		result["frames"] += window["frames"]
		result["draws"] += window["draws"]
		result["worst"] = maxf(result["worst"], window["worst"])
		result["least"] = minf(result["least"], window["least"])
		result["alive"] = maxi(result["alive"], window["alive"])
	return result


# The run's gathered resources as one line, in the game's order.
func _resource_text() -> String:
	var parts: PackedStringArray = []
	for resource: String in TownRules.RESOURCES:
		if _run.resources.collected.has(resource):
			parts.append("%d %s" % [_run.resources.collected[resource], resource])
	return ", ".join(parts)


# Ends the bot; the files are cleaned up and the game quits at the frame's end.
func _quit(code: int) -> void:
	_done = true
	# At the frame's end: a Victory comes inside Events.day_started, whose other
	# listeners (the day's gold) still save after this.
	_clean_up_and_quit.call_deferred(code)


# Deletes the bot's save (and a slot's whole folder) and quits.
func _clean_up_and_quit(code: int) -> void:
	if FileAccess.file_exists(_save_path):
		DirAccess.remove_absolute(_save_path)
	if _options.has("slot"):
		# A slot's folder is for this run only: its files and their backups go.
		for file_name in DirAccess.get_files_at(_folder):
			DirAccess.remove_absolute(_folder + file_name)
		DirAccess.remove_absolute(_folder)
	get_tree().quit(code)
