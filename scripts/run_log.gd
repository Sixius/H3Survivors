class_name RunLog
extends Node
## What happened in a run, gathered for balancing: what the Hero started and
## ended with, what was offered and taken, what hurt them, what they slew, and
## how the run stood each Day. Run keeps it with the run's stats under "log";
## RunExport writes it out from the High Scores.

## Raised when the log's shape changes.
## 2: each Day's lowest Hit Points, healing and Experience; more data files.
## 3: healing and Experience by source, spell casts, bosses, the offers passed
## by a reroll or banish, when artifacts and places came, damage dealt by
## source each Week.
## 4 (2026-12-03): "ultimate".
## 5: ultimate's secondary_hero and wishes; the town_portal_cancel setting.
## 6: pandora (whether Pandora's Box was opened, its Day and score_mult).
## 7: creatures named with their kind (Creature.log_name) in hurt and
## last_hits, collision by creature, spawned and slain by creature and kind,
## each Week's hurt_by.
## 8: enemy abilities: what hatred added, by creature, how often each effect
## landed on the Hero and their creatures, what every ability did (tally).
## 9: sieges and bank fights (when, how long, the defenders' AI value, the Hero
## hurt), the Hero slowed by enemies, enemies held by the Hero's creatures,
## enemies alive as each Week ends, mana lost on full meters (0.6 rebalance, step 1).
## 10: each Week's defend: by army stack, the creatures it had and how many the
## crowd in its Defend's reach asked for (0.6 rebalance, step 7).
## 11: days keeps every Day only in the first Week and the last Month before the
## end; between them each Week's last Day and the Day of the lowest Hit Points.
## 12: mini_bosses, each Week's mini bosses as bosses are (with their speed).
## 13: each boss and mini boss has "rule": what set its Hit Points
## (EnemyFactory.boss_life(): "life", "ai_value" or "elite").
## 14: console, the debug commands the player typed during the run.
const FORMAT := 14
## Days at the start and before the end of a run that keep a sample each.
const DAYS_ALL_FIRST := Calendar.DAYS_PER_WEEK
const DAYS_ALL_LAST := Calendar.DAYS_PER_WEEK * Calendar.WEEKS_PER_MONTH
## Seconds between counts of the enemies held and looks at sieges and banks.
const SAMPLE_SECONDS := 0.5
## Below this share of speed taken the Hero doesn't count as slowed.
const SLOW_FLOOR := 0.01
## The last hits on the Hero kept, to see what a Defeat came from: this many, every
## one of the last LAST_SECONDS before the latest, and the last LAST_LISTED that
## were more than enemies pressing on the Hero.
const LAST_HITS := 12
const LAST_SECONDS := 5.0
const LAST_LISTED := 5
const TIERS := 7
## Settings that change how a run plays.
const SETTINGS: Array[String] = ["difficulty", "impossible_plus", "grail_hunt",
		"level_up_spells", "enemy_morale_luck", "one_stack_target", "mass_spells_at", "cast_when_full",
		"attacks_hold_still", "mountain_hop", "held_no_contact", "castle_courtyard", "protection_on_creatures",
		"town_portal_cancel"]
## Data files whose numbers decide the balance: their checksums tell runs
## played with different tuning apart.
const DATA_FILES: Array[String] = ["balance", "spells", "abilities", "artifacts", "map_objects", "skills",
		"creatures_h3", "ultimate"]

var _run: Run
var _started := ""
var _start: Dictionary = {}
## Ultimate as the run began: {prestige, grail_buildings, unlocked, secondary_hero}.
var _ultimate_start: Dictionary = {}
## The places the Market of Wishes became, in order.
var _wishes: Array[String] = []
## Creature id -> how many died.
var _kills: Dictionary = {}
## Week -> {kills, experience, hurt, hits}.
var _weeks: Dictionary = {}
## Source -> {damage, hits}.
var _hurt: Dictionary = {}
var _hurt_total := 0.0
var _last_hits: Array[Dictionary] = []
## Every skill or spell taken, with what else was offered.
var _picks: Array[Dictionary] = []
var _offered: Array = []
var _levels: Array[Dictionary] = []
## Place id -> visits.
var _places: Dictionary = {}
var _chests := {"opened": 0, "gold": 0, "experience": 0, "artifact": 0}
## Resource -> {piles, amount}.
var _piles: Dictionary = {}
var _days: Array[Dictionary] = []
var _peak_enemies := 0
var _day_peak := 0
var _day_fps_low := INF
## The Hero's lowest Hit Points in the Day so far.
var _day_hp_low := INF
## Hit Points won back, from anything: what they rose by beyond what was lost.
var _healed_total := 0.0
var _hp_seen := 0.0
var _hurt_unseen := 0.0
## Source -> Hit Points given back through Hero.heal.
var _healed_by: Dictionary = {}
## Source -> Experience.
var _experience_by: Dictionary = {}
## Spell id -> {casts, mana, full_seconds}.
var _casts: Dictionary = {}
## Spell id -> the last cast counted.
var _cast_seen: Dictionary = {}
## Each boss: what, when, how long it lived and what the Hero lost meanwhile.
var _bosses: Array[Dictionary] = []
## Each mini boss the same way, with its speed in pixels a second.
var _mini_bosses: Array[Dictionary] = []
## The level-up's offers drawn again or banished before the pick.
var _passed: Array = []
var _redraws := 0
var _artifacts: Array[Dictionary] = []
var _visits: Array[Dictionary] = []
## Week -> {source: damage dealt}.
var _week_dealt: Dictionary = {}
## DamageTally's totals as the last Week ended.
var _dealt_seen: Dictionary = {}
## Creature (Creature.log_name) -> how many came, and how many of them died.
var _spawned: Dictionary = {}
var _slain: Dictionary = {}
## Creature -> [kind, serial] of the life whose death would count as slain, and
## Creature -> [boss record, serial] for a boss. Creatures are pooled and may
## leave without dying (Diplomacy, a guard vanishing), so each keeps one lasting
## died connection (_on_watched_died) and a new life replaces the entry.
var _counting: Dictionary = {}
var _boss_of: Dictionary = {}
## Week -> {source: damage the Hero took}.
var _week_hurt: Dictionary = {}
## The Week the damage dealt now counts for. A run can end as a Day starts,
## before the new Week is announced.
var _open_week := 1
## Creature id -> AI value, to price sieges' and banks' defenders.
var _ai_values: Dictionary = {}
## The Hero slowed by enemies: "all", "molasses" (shoving through them) and
## "effects" (their abilities), each {seconds, share}: share is the share of
## speed taken added up over those seconds; "most" the most at once.
var _slowed := {"all": {"seconds": 0.0, "share": 0.0}, "molasses": {"seconds": 0.0, "share": 0.0},
		"effects": {"seconds": 0.0, "share": 0.0}, "most": 0.0}
## Week -> {seconds, share} of the Hero slowed, as _slowed's "all".
var _week_slowed: Dictionary = {}
## Week -> {sum, samples, peak} of enemies held by the Hero's creatures.
var _week_held: Dictionary = {}
## Week -> tier -> {id, count, need, samples, peak}: an army stack's creatures
## and the creatures it would need to stop the whole crowd in its Defend's reach
## (summed over the samples it met one), as each Week's "defend".
var _week_defend: Dictionary = {}
## Week -> {alive_at_end, heads_at_end} as it ended: bodies (a stack is one) and creatures.
var _week_end: Dictionary = {}
var _sample_in := 0.0
## The siege, once the garrison has woken: {day, seconds, garrison, garrison_value,
## top_level, near_seconds, hero_hurt, taken, took, taken_day}. {} before.
var _siege: Dictionary = {}
## Each bank fought: {bank, level, day, seconds, guards, guard_value, awake_seconds,
## hero_hurt, beaten, took}; MapSite -> its entry while being fought.
var _banks: Array[Dictionary] = []
var _bank_of: Dictionary = {}
## The debug commands the player typed, each once: tools/run_report.py leaves
## such a run out.
var _console: Array[String] = []


## Call once the run is set up, before its first Day goes by.
func setup(run: Run) -> void:
	_run = run
	_started = Time.get_datetime_string_from_system()
	_start = _build()
	_start["town"] = run.hero.town
	_start["hero_class"] = run.hero.hero_class
	_start["town_buildings"] = SaveData.built(run.hero.town)
	_hp_seen = run.hero.hp
	_open_week = Calendar.week
	_ultimate_start = {"prestige": SaveData.prestige(), "grail_buildings": Ultimate.grail_buildings(),
			"unlocked": Ultimate.unlocked().map(func(entry: Dictionary) -> String: return entry["id"]),
			"secondary_hero": run.hero.secondary_id}
	for raw: Dictionary in ContentFilter.all_creatures():
		_ai_values[raw["id"]] = float(raw["ai_value"])
	if run.siege_castle() != null:
		run.siege_castle().keep.taken.connect(_on_castle_taken)
	Events.creature_died.connect(_on_creature_died)
	Events.upgrade_chosen.connect(_on_upgrade_chosen)
	Events.level_up.connect(_on_level_up)
	Events.day_started.connect(_on_day_started)
	Events.week_started.connect(_on_week_started)
	Events.console_used.connect(_on_console_used)
	run.hero.hurt.connect(_on_hero_hurt)
	run.hero.healed.connect(_on_hero_healed)
	run.experience.gained.connect(_on_experience_gained)
	run.creature_spawned.connect(_on_creature_spawned)
	run.resources.picked_up.connect(_on_picked_up)
	run.chests.opened.connect(_on_chest_opened)
	run.map_objects.visited.connect(_on_place_visited)
	run.map_objects.wished.connect(_wishes.append)


# Each unpaused frame: counts spell casts and time spent full, the Day's most
# enemies and lowest frame rate, and the Hit Points healed.
func _process(delta: float) -> void:
	if _run == null or GameClock.is_paused():
		return
	_see_spells(delta)
	_day_peak = maxi(_day_peak, _run.enemies_alive())
	_day_fps_low = minf(_day_fps_low, Engine.get_frames_per_second())
	_see_hit_points()
	_see_slowing(delta)
	_sample_in -= delta
	if _sample_in <= 0.0:
		_sample_in += SAMPLE_SECONDS
		_count_held()
		_see_siege()
		_see_banks()


# How much of the Hero's speed enemies take this frame: shoving through them
# and their abilities' slowing, together as the Hero rides.
func _see_slowing(delta: float) -> void:
	var hero := _run.hero
	if not hero.is_alive():
		return
	var molasses := 1.0 - hero.shove_now
	var effects := hero.effects.slow()
	var all := hero.slow_now
	for part: Array in [["molasses", molasses], ["effects", effects], ["all", all]]:
		if part[1] >= SLOW_FLOOR:
			_slowed[part[0]]["seconds"] += delta
			_slowed[part[0]]["share"] += part[1] * delta
	_slowed["most"] = maxf(_slowed["most"], all)
	if all >= SLOW_FLOOR:
		var week: Dictionary = _week_slowed.get_or_add(Calendar.week, {"seconds": 0.0, "share": 0.0})
		week["seconds"] += delta
		week["share"] += all * delta


# Counts the enemies the Hero's creatures have stopped now (Defend), for the Week.
func _count_held() -> void:
	var held := 0
	for creature in SpatialGrid.all():
		if creature.is_alive() and creature.held_by_allies():
			held += 1
	var week: Dictionary = _week_held.get_or_add(Calendar.week, {"sum": 0, "samples": 0, "peak": 0})
	week["sum"] += held
	week["samples"] += 1
	week["peak"] = maxi(week["peak"], held)
	_count_defend()


# For each army stack that holds and has enemies in its reach: how many of its
# creatures it would take to stop them all, beside how many it has.
func _count_defend() -> void:
	var tiers: Dictionary = _week_defend.get_or_add(Calendar.week, {})
	for ally in _run.allies.all():
		var full := ally.defend()
		if ally.pressing <= 0.0 or full <= 0.0:
			continue
		var need := ally.pressing / (full / maxi(ally.count(), 1))
		var tier := int(ally.raw["level"])
		var entry: Dictionary = tiers.get_or_add(tier, {"id": ally.creature_id, "count": 0.0, "need": 0.0,
				"samples": 0, "peak": 0.0})
		entry["id"] = ally.creature_id
		entry["count"] += ally.count()
		entry["need"] += need
		entry["samples"] += 1
		entry["peak"] = maxf(entry["peak"], need)


# A Week's defend: tier (as text) -> {id, count, need, peak, samples}, count and
# need the averages over the samples a crowd was in reach.
func _defend_entry(tiers: Dictionary) -> Dictionary:
	var result := {}
	for tier: int in tiers:
		var entry: Dictionary = tiers[tier]
		var samples := maxi(entry["samples"], 1)
		result[str(tier)] = {"id": entry["id"], "count": snappedf(entry["count"] / samples, 0.1),
				"need": snappedf(entry["need"] / samples, 0.1), "peak": snappedf(entry["peak"], 0.1),
				"samples": entry["samples"]}
	return result


# The AI value of creatures on the field: each creature's, times a stack's count.
func _value_of(creatures: Array) -> float:
	var total := 0.0
	for creature: Variant in creatures:
		if creature is Creature and is_instance_valid(creature) and (creature as Creature).is_alive():
			total += float(_ai_values.get(creature.creature_id, 0.0)) * maxi(creature.stack_count(), 1)
	return total


# Opens the siege's entry once the garrison wakes, and adds up the seconds and
# Hit Points lost near the castle until it falls.
func _see_siege() -> void:
	var castle := _run.siege_castle()
	if castle == null or not castle.garrison.is_awake():
		return
	if _siege.is_empty():
		var members := castle.garrison.members()
		_siege = {"day": Calendar.day, "seconds": snappedf(GameClock.now(), 0.1), "garrison": members.size(),
				"garrison_value": roundi(_value_of(members)), "top_level": castle.garrison.top_level(),
				"near_seconds": 0.0, "hero_hurt": 0.0, "taken": false, "hurt_seen": _hurt_total}
	if _siege["taken"]:
		return
	if castle.garrison.near():
		_siege["near_seconds"] += SAMPLE_SECONDS
		_siege["hero_hurt"] += _hurt_total - float(_siege["hurt_seen"])
	_siege["hurt_seen"] = _hurt_total


# Closes the siege's entry: how long it took and on which Day.
func _on_castle_taken() -> void:
	_see_siege()
	if _siege.is_empty():
		return
	_siege["taken"] = true
	_siege["took"] = snappedf(GameClock.now() - float(_siege["seconds"]), 0.1)
	_siege["taken_day"] = Calendar.day


# Opens an entry for each bank whose guards wake, and adds up the seconds they
# are awake and the Hit Points lost meanwhile, until they are beaten.
func _see_banks() -> void:
	for site in _run.map_objects.sites:
		var guards: Variant = site.state.get("guards")
		if not guards is Array:
			continue
		var entry: Dictionary = _bank_of.get(site, {})
		var awake := false
		for guard: Variant in guards:
			if guard is Creature and (guard as Creature).is_alive() and guard.behavior is BankGuardBehavior \
					and (guard.behavior as BankGuardBehavior).awake:
				awake = true
				break
		if entry.is_empty():
			if not awake:
				continue
			entry = {"bank": site.entry["id"], "level": int(site.state.get("level", 0)) + 1, "day": Calendar.day,
					"seconds": snappedf(GameClock.now(), 0.1), "guards": (guards as Array).size(),
					"guard_value": roundi(_value_of(guards)), "awake_seconds": 0.0, "hero_hurt": 0.0,
					"beaten": false, "hurt_seen": _hurt_total}
			_banks.append(entry)
			_bank_of[site] = entry
		if awake:
			entry["awake_seconds"] += SAMPLE_SECONDS
			entry["hero_hurt"] += _hurt_total - float(entry["hurt_seen"])
		entry["hurt_seen"] = _hurt_total
		if site.state.get("beaten", false):
			entry["beaten"] = true
			entry["took"] = snappedf(GameClock.now() - float(entry["seconds"]), 0.1)
			_bank_of.erase(site)


# Hit Points only go down through hurt, so the rest of a change is healing.
func _see_hit_points() -> void:
	var hit_points := _run.hero.hp
	_healed_total += maxf(hit_points - _hp_seen + _hurt_unseen, 0.0)
	_hp_seen = hit_points
	_hurt_unseen = 0.0
	_day_hp_low = minf(_day_hp_low, hit_points)


# A cast shows in the spell's last_cast. A spell holding its whole cost and
# not cast is waiting (for a target, or for its last cast to end).
func _see_spells(delta: float) -> void:
	var book := _run.hero.spellbook
	for id: String in book.ids():
		var spell := book.get_spell(id)
		var entry: Dictionary = _casts.get_or_add(id, {"casts": 0, "mana": 0.0, "full_seconds": 0.0})
		if spell.last_cast > float(_cast_seen.get(id, -INF)):
			_cast_seen[id] = spell.last_cast
			entry["casts"] += 1
			entry["mana"] += spell.mana_cost()
		elif book.charge(id) >= 1.0:
			entry["full_seconds"] += delta


## A level-up's choices, before one is taken. Called again when they are drawn
## again (a reroll or a banish): the earlier ones are kept as passed.
func offered(offers: Array) -> void:
	if not _offered.is_empty():
		_passed.append(_offered)
		_redraws += 1
	_offered = offers.map(func(offer: Dictionary) -> String: return "%s/%s" % [offer["kind"], offer["id"]])


## A level-up closed with nothing taken (its last card banished).
func none_taken() -> void:
	_offered = []
	_passed = []


## An artifact came to the Hero or their Town's collection.
func artifact_found(id: String) -> void:
	_artifacts.append({"day": Calendar.day, "seconds": snappedf(GameClock.now(), 0.1), "id": id})


func _on_console_used(command: String) -> void:
	if command not in _console:
		_console.append(command)


## A chest's choice: "gold" or "experience".
func chest_chosen(kind: String) -> void:
	_chests[kind] = int(_chests.get(kind, 0)) + 1


## The whole log, as the run ends. extra: what only Run knows, added as it is.
func finish(extra: Dictionary = {}) -> Dictionary:
	_sample(Calendar.day)
	_close_week(_open_week)
	for boss in _bosses + _mini_bosses:
		if boss.has("hurt_before"):
			_close_boss(boss)
	_see_siege()
	_see_banks()
	var healed_by := _rounded(_healed_by)
	var known := 0.0
	for source: String in _healed_by:
		known += _healed_by[source]
	# Regeneration, and anything else that raised the Hit Points.
	healed_by["regeneration"] = snappedf(maxf(_healed_total - known, 0.0), 0.1)
	var settings := {}
	for key in SETTINGS:
		settings[key] = Settings.get(key)
	var data := {}
	for file in DATA_FILES:
		data[file] = FileAccess.get_md5("res://data/%s.json" % file)
	var weeks: Array[Dictionary] = []
	var numbers := _weeks.keys()
	for week: int in DamageTally.by_week:
		if not week in numbers:
			numbers.append(week)
	numbers.sort()
	for week: int in numbers:
		var entry: Dictionary = {"week": week, "kills": 0, "experience": 0, "hurt": 0.0, "hits": 0}
		entry.merge(_weeks.get(week, {}), true)
		entry["hurt"] = snappedf(entry["hurt"], 0.1)
		entry["dealt"] = _rounded(DamageTally.by_week.get(week, {}))
		entry["dealt_by"] = _rounded(_week_dealt.get(week, {}))
		entry["hurt_by"] = _rounded(_week_hurt.get(week, {}))
		var slowed: Dictionary = _week_slowed.get(week, {"seconds": 0.0, "share": 0.0})
		entry["slowed_seconds"] = snappedf(slowed["seconds"], 0.1)
		entry["slowed_average"] = snappedf(slowed["share"] / maxf(slowed["seconds"], 0.001), 0.01)
		var held: Dictionary = _week_held.get(week, {"sum": 0, "samples": 0, "peak": 0})
		entry["held_average"] = snappedf(float(held["sum"]) / maxi(held["samples"], 1), 0.1)
		entry["held_peak"] = held["peak"]
		entry["defend"] = _defend_entry(_week_defend.get(week, {}))
		entry.merge(_week_end.get(week, {}), true)
		weeks.append(entry)
	var result := {"format": FORMAT,
			"game_version": String(ProjectSettings.get_setting("application/config/version", "")),
			"started": _started, "seconds": snappedf(GameClock.now(), 0.1),
			"day_seconds": Calendar.day_seconds(), "victory_days": _run.victory_days,
			"settings": settings, "mana_mode": _run.hero.spellbook.mana_mode, "data_md5": data,
			"start": _start, "end": _build(), "ultimate": _ultimate(), "picks": _picks, "levels": _levels,
			"kills": _kills, "hurt": _rounded(_hurt), "healed": snappedf(_healed_total, 0.1),
			"healed_by": healed_by, "experience_by": _rounded(_experience_by), "casts": _rounded(_casts),
			"bosses": _bosses, "mini_bosses": _mini_bosses, "redraws": _redraws, "banished": Array(_run.banished),
			"artifacts_found": _artifacts, "visits": _visits,
			"last_hits": _last_hits, "weeks": weeks,
			"enemy_abilities": {"hatred": _rounded(EnemyAbilities.hatred), "landed": EnemyAbilities.landed.duplicate(),
					"landed_creatures": EnemyAbilities.landed_creatures.duplicate(),
					"tally": _rounded(EnemyAbilities.tally), "off": _abilities_off()},
			"places": _places, "chests": _chests, "piles": _piles,
			"peak_enemies": _peak_enemies, "days": _kept_days(), "spawned": _spawned, "slain": _slain,
			"siege_fight": _closed(_siege), "bank_fights": _banks.map(_closed), "slowed": _slowed_summary(),
			"mana": _mana(), "console": _console}
	result.merge(extra, true)
	return result


# Which parts of Ultimate (docs/ULTIMATE-PLAN.md) the run was played with: how
# many Grail buildings stood and what they had unlocked as it began, the
# Secondary Hero ("" for none), and what of it the Hero used by the end:
# Twinfacts and Quarterfacts worn, skills and spells at their Ultimate level,
# the Town's Ultimate Upgrades, the places the Market of Wishes became, and the
# Town the Hero rode from when a Town Portal had moved them ("" at home).
func _ultimate() -> Dictionary:
	var hero := _run.hero
	var worn := Array(hero.artifacts.ids())
	var of_kind := func(kind: String) -> Array:
		return worn.filter(func(id: String) -> bool: return ArtifactForge.kind(id) == kind)
	var skills: Array = Array(hero.skills.ids()).filter(func(id: String) -> bool:
		return hero.skills.level(id) > Ultimate.BASE_LEVELS)
	var spells: Array = Array(hero.spellbook.ids()).filter(func(id: String) -> bool:
		return hero.spellbook.get_spell(id).level > Ultimate.BASE_LEVELS)
	var home := HeroData.home_town(HeroData.find(hero.hero_id))
	var result := _ultimate_start.duplicate(true)
	result.merge({"twinfacts": of_kind.call(ArtifactForge.TWIN), "quarterfacts": of_kind.call(ArtifactForge.QUARTER),
			"skills": skills, "spells": spells, "upgrades": UltimateUpgrades.bonus(hero.town), "wishes": _wishes.duplicate(),
			"moved_from": home if home != hero.town else ""})
	return result


# A siege's or bank's entry as written out: rounded, without its bookkeeping;
# {} stays {}.
func _closed(entry: Dictionary) -> Dictionary:
	var result := _rounded(entry)
	result.erase("hurt_seen")
	return result


# The Hero slowed by enemies over the run: seconds slowed and the average share
# of speed taken over them, in all, by shoving through them and by their abilities.
func _slowed_summary() -> Dictionary:
	var result := {"most": snappedf(_slowed["most"], 0.01)}
	for part: String in ["all", "molasses", "effects"]:
		var entry: Dictionary = _slowed[part]
		result[part] = {"seconds": snappedf(entry["seconds"], 0.1),
				"average": snappedf(entry["share"] / maxf(entry["seconds"], 0.001), 0.01)}
	return result


# Mana over the run: what came in at mana_regen (each spell's meter fills by it
# in separate mode) and what was lost on full meters, by spell.
func _mana() -> Dictionary:
	var book := _run.hero.spellbook
	var wasted := 0.0
	for id: String in book.mana_wasted:
		wasted += float(book.mana_wasted[id])
	return {"regenerated": snappedf(book.mana_in, 0.1), "wasted": snappedf(wasted, 0.1),
			"wasted_by": _rounded(book.mana_wasted)}


# What the Hero has now.
func _build() -> Dictionary:
	var hero := _run.hero
	var skills := {}
	for id: String in hero.skills.ids():
		skills[id] = hero.skills.level(id)
	var spells := {}
	for id: String in hero.spellbook.ids():
		spells[id] = hero.spellbook.get_spell(id).level
	var stats := {}
	for stat: String in hero.stats.stat_names():
		stats[stat] = snappedf(hero.stats.get_stat(stat), 0.001)
	return {"level": _run.experience.level, "primary_skills": hero.stats.primary_skills(),
			"base_primary_skills": hero.stats.base_primary_skills(), "skills": skills, "spells": spells,
			"artifacts": Array(hero.artifacts.ids()), "backpack": Array(hero.artifacts.backpack()),
			"war_machines": Array(hero.war_machines), "army": _army(),
			"max_hit_points": snappedf(hero.max_hp(), 0.1), "stats": stats}


# The Hero's own creatures, by tier.
func _army() -> Array:
	var result := []
	for tier in range(1, TIERS + 1):
		var ally := _run.allies.in_tier(tier)
		if ally != null:
			result.append({"tier": tier, "id": ally.creature_id, "count": _run.allies.count(tier)})
	return result


# How many creatures the Hero's army holds in all.
func _army_size() -> int:
	var total := 0
	for stack: Dictionary in _army():
		total += int(stack["count"])
	return total


# The Day samples the log keeps: every Day of the first Week and of the last
# Month before the end; between them each Week's last Day and the Day the Hit
# Points fell lowest (by share), so the export stays small.
func _kept_days() -> Array[Dictionary]:
	if _days.is_empty():
		return _days
	var last_day: int = _days.back()["day"]
	var lowest: Dictionary = _days[0]
	for sample in _days:
		if sample["hit_points_low"] / maxf(sample["max_hit_points"], 1.0) \
				< lowest["hit_points_low"] / maxf(lowest["max_hit_points"], 1.0):
			lowest = sample
	var kept: Array[Dictionary] = []
	for sample in _days:
		var day: int = sample["day"]
		if day <= DAYS_ALL_FIRST or day > last_day - DAYS_ALL_LAST or day % Calendar.DAYS_PER_WEEK == 0 \
				or day == lowest["day"]:
			kept.append(sample)
	return kept


# One entry per Day, as that Day ends (a later one for the same Day replaces it).
func _sample(day: int) -> void:
	var hero := _run.hero
	while not _days.is_empty() and _days.back()["day"] >= day:
		_days.pop_back()
	_see_hit_points()
	var dealt := 0.0
	for source: String in DamageTally.totals:
		dealt += DamageTally.totals[source]
	_peak_enemies = maxi(_peak_enemies, _day_peak)
	_days.append({"day": day, "seconds": snappedf(GameClock.now(), 0.1), "level": _run.experience.level,
			"hit_points": snappedf(hero.hp, 0.1), "hit_points_low": snappedf(_day_hp_low, 0.1),
			"max_hit_points": snappedf(hero.max_hp(), 0.1), "healed": snappedf(_healed_total, 0.1),
			"experience": roundi(_run.experience.experience),
			"enemies": _run.enemies_alive(), "enemies_peak": _day_peak, "army": _army_size(),
			"kills": _run.creatures_defeated(), "dealt": roundi(dealt), "hurt": snappedf(_hurt_total, 0.1),
			"gold": int(_run.resources.collected.get("gold", 0)),
			"fps_low": 0 if is_inf(_day_fps_low) else roundi(_day_fps_low)})
	_day_peak = 0
	_day_fps_low = INF
	_day_hp_low = hero.hp


# This Week's totals, made on first use.
func _week() -> Dictionary:
	return _weeks.get_or_add(Calendar.week, {"kills": 0, "experience": 0, "hurt": 0.0, "hits": 0})


# What was dealt since the last Week ended, by source, and the enemies alive on
# the field (bank guards asleep at their posts left out): bodies and creatures.
func _close_week(week: int) -> void:
	var bodies := 0
	var heads := 0
	for creature in SpatialGrid.all():
		if creature.is_alive():
			bodies += 1
			heads += maxi(creature.stack_count(), 1)
	_week_end[week] = {"alive_at_end": bodies, "heads_at_end": heads}
	var dealt: Dictionary = _week_dealt.get_or_add(week, {})
	for source: String in DamageTally.totals:
		var more: float = DamageTally.totals[source] - float(_dealt_seen.get(source, 0.0))
		if more > 0.0:
			dealt[source] = float(dealt.get(source, 0.0)) + more
	_dealt_seen = DamageTally.totals.duplicate()


# Closes the Week that ended (its damage dealt by source) and opens the new one.
func _on_week_started(week: int) -> void:
	_close_week(_open_week)
	_open_week = week


# Counts each creature that came by kind, and starts a record for each boss and
# mini boss.
func _on_creature_spawned(creature: Creature) -> void:
	# Counted once the spawn is done: a bank's guard becomes a stack, and a
	# defender gets its behavior, just after.
	_count_spawn.call_deferred(creature, creature.serial)
	if creature.elite != "boss" and creature.elite != "mini_boss":
		return
	var boss := {"id": creature.creature_id, "day": Calendar.day, "seconds": snappedf(GameClock.now(), 0.1),
			"hit_points": snappedf(creature.max_hp, 0.1), "rule": creature.life_rule, "slain": false,
			"hurt_before": _hurt_total}
	if creature.elite == "boss":
		_bosses.append(boss)
	else:
		boss["speed"] = snappedf(creature.speed, 0.1)
		_mini_bosses.append(boss)
	_boss_of[creature] = [boss, creature.serial]
	_watch(creature)


# Counts a creature that came, once it is set up, unless it already left.
func _count_spawn(creature: Creature, serial: int) -> void:
	if not is_instance_valid(creature) or creature.serial != serial or not creature.is_alive():
		return
	var kind := creature.log_name()
	_spawned[kind] = int(_spawned.get(kind, 0)) + 1
	_counting[creature] = [kind, serial]
	_watch(creature)


# Listens for the creature's death once; the connection outlasts its pooled lives.
func _watch(creature: Creature) -> void:
	if not creature.died.is_connected(_on_watched_died):
		creature.died.connect(_on_watched_died)


# Pooled creatures come back as others: only the life watched counts.
func _on_watched_died(dead: Creature) -> void:
	var counting: Variant = _counting.get(dead)
	if counting != null:
		_counting.erase(dead)
		if dead.serial == counting[1]:
			_slain[counting[0]] = int(_slain.get(counting[0], 0)) + 1
	var watched: Variant = _boss_of.get(dead)
	if watched != null:
		_boss_of.erase(dead)
		var boss: Dictionary = watched[0]
		if dead.serial == watched[1] and not boss["slain"]:
			boss["slain"] = true
			_close_boss(boss)


# How long the boss lived (until now) and what the Hero lost in that time, from
# anything.
func _close_boss(boss: Dictionary) -> void:
	boss["lived"] = snappedf(GameClock.now() - float(boss["seconds"]), 0.1)
	boss["hero_hurt"] = snappedf(_hurt_total - float(boss["hurt_before"]), 0.1)
	boss.erase("hurt_before")


# Adds healing to its source's total.
func _on_hero_healed(amount: float, source: String) -> void:
	_healed_by[source] = float(_healed_by.get(source, 0.0)) + amount


# Adds Experience to its source's total.
func _on_experience_gained(amount: float, source: String) -> void:
	_experience_by[source] = float(_experience_by.get(source, 0.0)) + amount


func _on_day_started(day: int) -> void:
	# The Day that just ended.
	_sample(day - 1)


# Counts a kill, by creature and in the Week's totals.
func _on_creature_died(creature_id: String, _position: Vector2, xp: int) -> void:
	_kills[creature_id] = int(_kills.get(creature_id, 0)) + 1
	var week := _week()
	week["kills"] += 1
	week["experience"] += xp


# Adds a hit to its source's and the Week's totals, and keeps the last hits
# (one collision tick from many creatures counts as one hit).
func _on_hero_hurt(amount: float, source: String) -> void:
	var from := source if not source.is_empty() else "other"
	var entry: Dictionary = _hurt.get_or_add(from, {"damage": 0.0, "hits": 0})
	entry["damage"] += amount
	entry["hits"] += 1
	_hurt_total += amount
	_hurt_unseen += amount
	# The blow that fells takes only what was left: the rest is no healing.
	if _run.hero.hp <= 0.0:
		_hp_seen = 0.0
		_hurt_unseen = 0.0
	_day_hp_low = minf(_day_hp_low, _run.hero.hp)
	var week := _week()
	week["hurt"] += amount
	week["hits"] += 1
	var by: Dictionary = _week_hurt.get_or_add(Calendar.week, {})
	by[from] = float(by.get(from, 0.0)) + amount
	var seconds := snappedf(GameClock.now(), 0.01)
	# One collision tick, from every creature pressing, is one last hit.
	var last: Dictionary = _last_hits.back() if not _last_hits.is_empty() else {}
	if from.begins_with("collision") and str(last.get("source", "")).begins_with("collision") \
			and is_equal_approx(float(last["seconds"]), seconds):
		if last["source"] != from:
			last["source"] = "collision"
		last["damage"] = snappedf(float(last["damage"]) + amount, 0.1)
		last["hit_points_left"] = snappedf(_run.hero.hp, 0.1)
		return
	_last_hits.append({"seconds": seconds, "day": Calendar.day, "source": from,
			"damage": snappedf(amount, 0.1), "hit_points_left": snappedf(_run.hero.hp, 0.1)})
	_forget_hits(seconds - LAST_SECONDS)


# Drops the oldest of the last hits, those from before a second that needn't be kept.
func _forget_hits(before: float) -> void:
	if _last_hits.size() <= LAST_HITS:
		return
	var listed := _last_hits.filter(is_listed).size()
	var i := 0
	while _last_hits.size() > LAST_HITS and i < _last_hits.size() and float(_last_hits[i]["seconds"]) < before:
		if not is_listed(_last_hits[i]):
			_last_hits.remove_at(i)
		elif listed > LAST_LISTED:
			_last_hits.remove_at(i)
			listed -= 1
		else:
			i += 1


## Whether one of the last hits is more than enemies pressing on the Hero.
static func is_listed(hit: Dictionary) -> bool:
	return not String(hit["source"]).begins_with("collision")


# Records a level-up pick with what was offered and passed over.
func _on_upgrade_chosen(kind: String, id: String) -> void:
	var pick := {"day": Calendar.day, "seconds": snappedf(GameClock.now(), 0.1),
			"level": _run.experience.level, "taken": "%s/%s" % [kind, id], "offered": _offered}
	if not _passed.is_empty():
		pick["passed"] = _passed
	_picks.append(pick)
	_offered = []
	_passed = []


# Records when each level was reached.
func _on_level_up(level: int) -> void:
	_levels.append({"level": level, "day": Calendar.day, "seconds": snappedf(GameClock.now(), 0.1)})


# Counts resource piles picked up, and their amounts.
func _on_picked_up(resource: String, amount: int) -> void:
	var entry: Dictionary = _piles.get_or_add(resource, {"piles": 0, "amount": 0})
	entry["piles"] += 1
	entry["amount"] += amount


# Counts chests opened, and those that held an artifact.
func _on_chest_opened(outcome: Dictionary) -> void:
	_chests["opened"] += 1
	if outcome.has("artifact"):
		_chests["artifact"] += 1


# Counts visits to each map place, and when each happened.
func _on_place_visited(place_id: String) -> void:
	_places[place_id] = int(_places.get(place_id, 0)) + 1
	_visits.append({"day": Calendar.day, "seconds": snappedf(GameClock.now(), 0.1), "place": place_id})


# The enemy abilities switched off for this run, in the data or for the session.
static func _abilities_off() -> Array:
	var abilities: Variant = JsonFile.cached_field(EnemyAbilities.PATH, "enemy_abilities")
	if not abilities is Dictionary:
		return []
	return (abilities as Dictionary).keys().filter(func(id: String) -> bool: return not EnemyAbilities.is_on(id))


# A copy with every fraction to one decimal, in the dictionaries inside it too.
static func _rounded(values: Dictionary) -> Dictionary:
	var result := {}
	for key: Variant in values:
		var value: Variant = values[key]
		if value is Dictionary:
			result[key] = _rounded(value)
		elif value is float:
			result[key] = snappedf(value, 0.1)
		else:
			result[key] = value
	return result
