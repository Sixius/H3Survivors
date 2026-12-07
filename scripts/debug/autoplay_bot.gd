class_name AutoplayBot
extends Node
## Plays a run by itself and prints a balance report, or fills the map with
## creatures and times the frames. Debug builds only; main.gd starts it from the
## launch arguments, which go after "--":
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
const BANK_BERTH := 1.5
const BANK_AVOID := 10.0
## Seconds of play each frame-time measurement covers.
const WINDOW_SECONDS := 1.0
## How far under the target a window must be, so rounding alone doesn't count.
const FPS_SLACK := 0.5
## How much farther than a creature's reach still counts as a touch, in the report.
const TOUCH_SLACK := 6.0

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


## The launch options meant for the bot, as {name: value}.
static func options() -> Dictionary:
	var result := {}
	for argument in OS.get_cmdline_user_args():
		var name := argument.trim_prefix("--").get_slice("=", 0)
		if name in ["autoplay", "stress", "seconds", "spread", "difficulty", "plus", "god", "slot", "hero", "grails", "trace", "pandora"]:
			result[name] = argument.get_slice("=", 1) if "=" in argument else ""
	return result


## Whether the launch asks for the bot (--autoplay or --stress).
static func requested() -> bool:
	var given := options()
	return given.has("autoplay") or given.has("stress")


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
	if _options.has("stress") and int(_options["stress"]) < 1:
		printerr("autoplay: --stress needs a number of creatures")
		_quit(1)
		return
	_use_own_save()
	# In the bot's own save: Grail buildings unlock Ultimate (docs/ULTIMATE-PLAN.md).
	var towns := TownRules.town_ids()
	for i in clampi(int(_options.get("grails", "0")), 0, towns.size()):
		SaveData.add_building(towns[i], TownRules.GRAIL, {})
	Settings.difficulty = difficulty
	if int(_options.get("plus", "0")) > 0:
		SaveData.add_difficulty_won("impossible")
	Settings.impossible_plus = int(_options.get("plus", "0"))
	Settings.faction = "castle"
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
	_run.start(hero_id)
	if _run.hero == null:
		_quit(1)
		return
	_run.hero.invulnerable = _options.has("god") or _options.has("stress")
	var months := str(_options.get("autoplay", ""))
	if months.is_valid_int() and months.to_int() > 0:
		_run.victory_days = months.to_int() * Calendar.DAYS_PER_WEEK * Calendar.WEEKS_PER_MONTH
	_warmup = _rules["warmup_seconds"]
	if _options.has("stress"):
		_fill(int(_options["stress"]))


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
		# The first card, never Town Portal (a shrine always offers it; it ends the run).
		var cards := place.cards.keys().filter(func(id: String) -> bool: return id != "town_portal")
		_run.answer_place(cards[0] if not cards.is_empty() else "")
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


# What a player would take: a spell that deals damage, then the skills in the
# order the settings give, then the other spells.
func _pick(offers: Array) -> Dictionary:
	var best: Dictionary = offers[0]
	for offer: Dictionary in offers:
		if _worth(offer) > _worth(best):
			best = offer
	return best


# How much the bot wants a level-up card, by the settings' picks.
func _worth(offer: Dictionary) -> float:
	var picks: Dictionary = _rules["picks"]
	if offer["kind"] == "spell":
		# Town Portal ends the run at once.
		if offer["id"] == "town_portal":
			return -1.0
		var base: Dictionary = SpellData.find(offer["id"]).get("base", {})
		var worth: float = picks["damage_spell"] if base.has("damage") else picks["other_spell"]
		return worth + (float(picks["new_spell"]) if offer["from"] == 0 else 0.0)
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
	var keep_off := float(BANK.for_difficulty(_run.map_objects.rules()["bank"], Settings.difficulty)["wake"]) * BANK_BERTH
	var goal := _goal(threats)
	var count := int(_rules["directions"])
	var ahead: float = _rules["look_ahead"]
	var far: float = _rules["far_ahead"]
	var crowd_radius: float = _rules["crowd_radius"]
	var speed := maxf(hero.stats.get_stat("move_speed"), 1.0)
	var seconds := ahead / speed
	var cut := hero.stats.get_stat("scenery_cut")
	var shots := _run.enemy_shots().flying()
	var shot_seconds: float = _rules["shot_seconds"]
	var shot_gap: float = _rules["shot_gap"]
	var inside := Rect2()
	if hero.map != null:
		inside = hero.map.bounds.grow(-float(_rules["edge_margin"]))
	var safe: float = _rules["safe_gap"]
	# How near each creature strikes from; a flyer lands to strike, so on the
	# ground or in the air alike.
	var clearance := float(CreatureBehavior.rules()["hero_clearance"])
	var best := Vector2.ZERO
	var best_score := -INF
	for i in count + 1:
		var direction := Vector2.ZERO if i == count else Vector2.from_angle(TAU * i / count)
		# Slow ground shortens the step, while most creatures cross it freely.
		var pace := 1.0
		if hero.map != null and direction != Vector2.ZERO:
			pace = minf(hero.map.speed_factor(hero.position + direction * ahead * 0.5, cut),
					hero.map.speed_factor(hero.position + direction * ahead, cut))
		var probe := hero.position + direction * ahead * pace
		var far_probe := hero.position + direction * far * pace
		var danger := 0.0
		var crowd := 0
		for creature in threats:
			# Where it will be once the Hero has made the step.
			var theirs := creature.position.move_toward(probe, creature.speed * creature.speed_mult() * seconds)
			var gap := probe.distance_to(theirs) - creature.radius - clearance
			if gap < safe:
				danger += pow(minf((safe - gap) / safe, 1.5), 2.0)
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
		score -= float(_rules["slow_weight"]) * (1.0 - pace)
		# The edge is a trap: creatures close in from every other side.
		if hero.map != null and not inside.has_point(probe):
			score -= float(_rules["edge_weight"])
		# A guard asleep by its bank is out of SpatialGrid, but a player sees it
		# and keeps clear; the nearer its bank, the worse.
		for bank in banks:
			score -= BANK_AVOID * maxf(1.0 - probe.distance_to(bank) / keep_off, 0.0)
		if goal != Vector2.INF:
			score += float(_rules["goal_weight"]) * direction.dot(hero.position.direction_to(goal))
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
# on it, or a place worth a visit when nothing lies near. INF for nothing.
func _goal(threats: Array[Creature]) -> Vector2:
	var hero_at := _run.hero.position
	var places := _run.experience.pickup_positions()
	places.append_array(_run.chests.positions())
	for pile in _run.resources.piles():
		places.append(pile["node"].position)
	var clear: float = _rules["goal_clear"]
	var sight: float = _rules["sight"]
	var best := Vector2.INF
	var best_cost := INF
	for place in places:
		var cost := hero_at.distance_to(place)
		if cost >= best_cost:
			continue
		# Creatures standing on it make it a longer way; out of sight, who knows.
		if cost < sight:
			for creature in threats:
				if creature.position.distance_to(place) < clear:
					cost += float(_rules["crowd_cost"])
		if cost < best_cost:
			best = place
			best_cost = cost
	var site := _site_goal()
	if site != null:
		if site.touches(_run.map_objects.hero_touch_box(hero_at)):
			_tried[site] = GameClock.now()
		elif best_cost > float(_rules["pickup_first"]):
			# Its body, where touching counts, not its foot under the shadow's middle.
			return site.position + site.body().get_center()
	return best


# The nearest place the settings say is worth a visit, not used up and not
# tried a moment ago (a School the Hero can't pay stays as it is).
func _site_goal() -> MapSite:
	var types: Array = _rules["visit"]
	var best: MapSite = null
	var best_away: float = _rules["place_range"]
	for site in _run.map_objects.sites:
		if site.used or site.waiting or not site.entry["effect"]["type"] in types:
			continue
		if GameClock.now() - float(_tried.get(site, -INF)) < float(_rules["retry_seconds"]):
			continue
		var away := _run.hero.position.distance_to(site.position)
		if away < best_away:
			best = site
			best_away = away
	return best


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


# Counts each enemy that came, for its Week.
func _on_spawned(_creature: Creature) -> void:
	_week(Calendar.week)["spawned"] += 1


# Counts each enemy defeated, for its Week.
func _on_died(_creature_id: String, _position: Vector2, _xp: int) -> void:
	_week(Calendar.week)["defeated"] += 1


# A creature against the Hero as the blow lands means it touched; otherwise a
# shot or a spell did it.
func _on_hero_damaged(amount: float) -> void:
	if not _hurt.has(Calendar.week):
		_hurt[Calendar.week] = {"touch": 0.0, "shot": 0.0, "hits": 0}
	var week: Dictionary = _hurt[Calendar.week]
	var touching := false
	for creature in SpatialGrid.in_radius(_run.hero.position, 120.0):
		if creature.position.distance_to(_run.hero.position) <= _reach(creature) + TOUCH_SLACK:
			touching = true
			break
	week["touch" if touching else "shot"] += amount
	week["hits"] += 1


# The run is over: the report says how it ended.
func _on_run_ended(result: String, stats: Dictionary) -> void:
	_report("Defeat on Day %d" % stats["days"] if result == "defeat" else
			"survived all %d Days" % stats["days"])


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
	_quit(0)


# Damage dealt to enemies by spells, the Hero's creatures and the Ballista.
func _report_damage() -> void:
	print("")
	print("Week   spells  creatures  ballista  spells %")
	var numbers := DamageTally.by_week.keys()
	numbers.sort()
	for number: int in numbers:
		var week: Dictionary = DamageTally.by_week[number]
		var spells: float = week.get("spells", 0.0)
		var all: float = spells + week.get("creatures", 0.0) + week.get("ballista", 0.0)
		print("%4d  %7.0f  %9.0f  %8.0f  %8.0f" % [number, spells, week.get("creatures", 0.0),
				week.get("ballista", 0.0), 100.0 * spells / maxf(all, 1.0)])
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
