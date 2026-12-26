extends MapObjectBehavior
## A creature bank (HoMM3's Griffin Conservatory, Cyclops Stockpile, Dwarven
## Treasury, Dragon Fly Hive, Crypt, Dragon Utopia and the rest): guarded treasure.
##
## The bank's level is rolled as the run starts, with HoMM3's odds (CRBANKS.TXT).
## When the Hero first comes within sight, its guard appears in front of it: one
## stack of the level's creatures (times rules.bank.guard_scale, growing each
## Week by guard_growth_per_week), sometimes
## upgraded, drawn as one large creature with a red count box and leashed to the
## bank (BankGuardBehavior). While the guard stands, touching the bank only says
## it is guarded. Once the guard is beaten, touching the bank takes the reward,
## once: the level's reward creatures join as guests for a Week (7 Days), and
## its resources are added to what the Hero owns, as HoMM3 gives them, and its
## artifacts hop out by the bank to be picked up.
##
## A level with "stacks" (the Crypt, the Dragon Utopia) has a mixed guard: one
## such stack of each kind, standing around the bank, and the bank opens once
## all are beaten.
##
## No guard falls all at once: within a short window a stack loses at most a
## share of its Hit Points, smaller for higher creatures and bank levels
## (rules.bank.burst_guard, Creature.burst_share).

## Per place, in site.state: "level" (its entry in levels), "upgraded", "guards"
## (the Creatures still standing), "guard" (the first of them), "fought" (a guard
## has been out since the bank last grew) and "beaten".

## Guard -> [its MapSite, its serial]. Guards are pooled creatures, which may
## leave without dying and come back as others, so each keeps one lasting died
## connection (_on_guard_died) and a new guard life replaces its entry.
var _guarding: Dictionary = {}


static func problems(effect: Dictionary) -> PackedStringArray:
	var result := PackedStringArray()
	for field: String in ["levels", "text", "guarded_text"]:
		if not effect.has(field):
			result.append("needs '%s'" % field)
	if effect.has("levels"):
		if (effect["levels"] as Array).is_empty():
			result.append(UIText.t("levels: needs at least one"))
		for level: Dictionary in effect["levels"]:
			if not level.has("chance"):
				result.append(UIText.t("levels: each needs 'chance'"))
			if level.has("guards") == level.has("stacks"):
				result.append(UIText.t("levels: each needs 'guards' or 'stacks', not both"))
			if level.has("guards") and not effect.has("guard"):
				result.append(UIText.t("levels: 'guards' needs 'guard'"))
			if not level.has("reward") and not level.has("resources") and not level.has("artifacts"):
				result.append(UIText.t("levels: each needs 'reward', 'resources' or 'artifacts'"))
			if level.has("reward") and not effect.has("reward_creature"):
				result.append(UIText.t("levels: 'reward' needs 'reward_creature'"))
	if float(effect.get("upgrade_chance", 0.0)) > 0.0 and not effect.has("upgraded_guard"):
		result.append(UIText.t("upgrade_chance needs 'upgraded_guard'"))
	return result


## The level a place of this effect has, as an index in levels, for a roll from
## 0 up to 1: by the levels' chances.
static func level_for(effect: Dictionary, at: float) -> int:
	var chances: Array = (effect["levels"] as Array).map(func(level: Dictionary) -> float: return level["chance"])
	return MapObjectManager._pick(chances, at)


## How many creatures guard a level's bank in this game, when its guard first
## appears in that Week: each Week after the first adds guard_growth_per_week of
## the Week 1 count.
static func guard_count(level: Dictionary, bank_rules: Dictionary, week := 1) -> int:
	return _scaled(float(level["guards"]), bank_rules, week)


## A level's guard in this game, as [creature id, count] pairs: its one stack
## of the bank's guard (upgraded or not), or one of each kind in its "stacks".
## The effect's own guard_scale goes before rules.bank's. HoMM3's counts are
## the floor and the make-up: all of them are raised alike until the guard is
## worth least_worth() in AI value, and at least least_start().
static func guard_stacks(effect: Dictionary, level: Dictionary, upgraded: bool, bank_rules: Dictionary, week := 1) -> Array:
	var rules := bank_rules
	if effect.has("guard_scale"):
		rules = bank_rules.merged({"guard_scale": effect["guard_scale"]}, true)
	var result := []
	if not level.has("stacks"):
		result.append([effect["upgraded_guard"] if upgraded else effect["guard"], guard_count(level, rules, week)])
	else:
		for id: String in level["stacks"]:
			result.append([id, _scaled(float(level["stacks"][id]), rules, week)])
	var worth := 0.0
	for pair: Array in result:
		var raw := _creature(pair[0])
		if not raw.is_empty():
			worth += EnemyFactory.stack_cost(raw, int(pair[1]))
	var bank_level := (effect["levels"] as Array).find(level)
	var least := maxf(least_worth(effect, bank_level, bank_rules, week), least_start(bank_level, bank_rules, week))
	if worth > 0.0 and least > worth:
		for pair: Array in result:
			pair[1] = maxi(ceili(int(pair[1]) * least / worth), int(pair[1]))
	return result


## The least AI value a bank's guard is worth in this Week, at a bank level
## counted from 0: its effect's least_waves of the Week's waves
## (Spawner.wave_worth), and least_waves_per_level more of them for each level
## above the first (rules.bank). 0 for a bank without least_waves.
static func least_worth(effect: Dictionary, bank_level: int, bank_rules: Dictionary, week: int) -> float:
	var waves := float(effect.get("least_waves", 0.0))
	if waves <= 0.0:
		return 0.0
	waves *= 1.0 + float(bank_rules.get("least_waves_per_level", 0.0)) * maxi(bank_level, 0)
	return waves * Spawner.wave_worth(week)


## The least AI value any bank's guard is worth on this difficulty (its
## by_difficulty entry's least_start, at the first bank level in Week 1): more
## for each bank level above the first, by least_waves_per_level, and growing
## each Week as the guards do. 0 for a difficulty without one.
static func least_start(bank_level: int, bank_rules: Dictionary, week: int) -> float:
	return float(bank_rules.get("least_start", 0.0)) \
			* (1.0 + float(bank_rules.get("least_waves_per_level", 0.0)) * maxi(bank_level, 0)) \
			* (1.0 + float(bank_rules.get("guard_growth_per_week", 0.0)) * maxi(week - 1, 0))


## The least share of every slowing a bank's guards shrug off (the Dragon
## Utopia's): its slow_resist, plus slow_resist_per_plus for each Impossible+
## tier, up to slow_resist_max. 0 for a bank without one, whose guards resist
## by their level alone.
static func slow_resist(effect: Dictionary, plus_tier: int) -> float:
	if not effect.has("slow_resist"):
		return 0.0
	return minf(float(effect["slow_resist"]) + float(effect.get("slow_resist_per_plus", 0.0)) * plus_tier,
			float(effect.get("slow_resist_max", 1.0)))


## The most of its Hit Points, as a share, a guard of this creature level can
## lose within rules.bank.burst_guard's window, at a bank level counted from 0:
## less for higher creatures and higher bank levels, never below least.
static func burst_share(burst: Dictionary, creature_level: int, bank_level: int) -> float:
	var shares: Array = burst["share"]
	var share := float(shares[clampi(creature_level, 1, shares.size()) - 1])
	return maxf(share - float(burst["bank_level_cut"]) * maxi(bank_level, 0), float(burst["least"]))


# A guard count times guard_scale and the growth of the Weeks since the first.
static func _scaled(count: float, bank_rules: Dictionary, week: int) -> int:
	var growth := 1.0 + float(bank_rules.get("guard_growth_per_week", 0.0)) * maxi(week - 1, 0)
	return maxi(roundi(count * float(bank_rules["guard_scale"]) * growth), 1)


# Shows the guard once the Hero comes within sight, grows it each Week while it
# sleeps at its post, says the bank is guarded while it does, and once beaten lets the
# Hero take the reward.
func update(site: MapSite, near: bool, _delta: float) -> void:
	var effect: Dictionary = site.entry["effect"]
	var state := site.state
	state_defaults(site)
	if state.get("beaten", false):
		if near:
			manager.visit(site)
		return
	if not state.has("guard") and manager.hero != null \
			and site.position.distance_to(manager.hero.position) <= float(_bank_rules()["show"]):
		spawn_guard(site)
	elif state.has("guard"):
		_note_fight(site)
		if int(state.get("guard_week", Calendar.week)) < Calendar.week and _at_rest(site):
			_grow_guards(site)
	if near:
		manager.announce.call(effect["guarded_text"])
		site.leave_first = true


# Remembers that a guard has been out to fight, until the bank next grows.
func _note_fight(site: MapSite) -> void:
	if site.state.get("fought", false):
		return
	for guard: Variant in site.state.get("guards", []):
		if _stands(guard):
			var behavior := (guard as Creature).behavior as BankGuardBehavior
			if behavior != null and behavior.awake:
				site.state["fought"] = true
				return


# Whether the guards may grow: every one still standing sleeps at its post and,
# once they have fought, the Hero has gone out of sight (rules.bank.show). A
# lull in a fight, with the guards home for a moment, is no rest.
func _at_rest(site: MapSite) -> bool:
	if site.state.get("fought", false) and manager.hero != null and manager.hero.is_alive() \
			and site.position.distance_to(manager.hero.position) <= float(_bank_rules()["show"]):
		return false
	for guard: Variant in site.state.get("guards", []):
		if not _stands(guard):
			continue
		var behavior := (guard as Creature).behavior as BankGuardBehavior
		if behavior != null and (behavior.awake or not behavior.at_post(guard)):
			return false
	return true


# Whether a guard is still this bank's: alive or dying, not used again by the pool.
func _stands(guard: Variant) -> bool:
	return is_instance_valid(guard) and _guarding.get(guard, [null, -1])[1] == (guard as Creature).serial


# A guard still standing when a Week starts grows to that Week's count, as if
# it had first appeared then: the new creatures join at full Hit Points.
func _grow_guards(site: MapSite) -> void:
	site.state["guard_week"] = Calendar.week
	site.state["fought"] = false
	var effect: Dictionary = site.entry["effect"]
	var level: Dictionary = effect["levels"][site.state["level"]]
	var stacks := guard_stacks(effect, level, site.state["upgraded"], _bank_rules(), Calendar.curve_week())
	for guard: Variant in site.state.get("guards", []):
		if not _stands(guard):
			continue
		for pair: Array in stacks:
			if (guard as Creature).creature_id == pair[0]:
				var behavior := (guard as Creature).behavior as BankGuardBehavior
				if behavior != null:
					behavior.grow(guard, int(pair[1]))


## Where the index-th of count stacks of a mixed guard waits: evenly around the
## bank's ground (its size above its foot), post_gap past its edge plus the
## stack's own radius. Left and right mirror each other, and no stack stands
## straight behind the bank, where its picture would hide it.
func ring_post(site: MapSite, index: int, count: int, radius: float) -> Vector2:
	var tile := 32.0
	if manager.hero != null and manager.hero.map != null:
		tile = float(manager.hero.map.tile)
	var size: Array = site.entry.get("size", [1, 1])
	var ground := Vector2(float(size[0]), float(size[1])) * tile
	var reach := ground / 2.0 + Vector2.ONE * (float(_bank_rules().get("post_gap", 0.0)) + radius)
	var start := PI / 2.0 if count % 2 == 1 else PI / 2.0 + PI / count
	var angle := start + TAU * index / count
	return site.position - Vector2(0.0, ground.y / 2.0) + Vector2(cos(angle), sin(angle)) * reach


## Sets the guard at its post now, each stack of a mixed guard at its own.
## Returns the first; null when the run can't spawn creatures.
func spawn_guard(site: MapSite) -> Creature:
	var effect: Dictionary = site.entry["effect"]
	var rules := _bank_rules()
	state_defaults(site)
	var level: Dictionary = effect["levels"][site.state["level"]]
	var stacks := guard_stacks(effect, level, site.state["upgraded"], rules, Calendar.curve_week())
	var guards: Array = []
	for i in stacks.size():
		var guard := _spawn_stack(site, stacks[i][0], stacks[i][1], i, stacks.size())
		if guard != null:
			guards.append(guard)
	site.state["guards"] = guards
	site.state["guard_week"] = Calendar.week
	site.state["guard"] = null if guards.is_empty() else guards[0]
	return site.state["guard"]


# One stack of the guard, the index-th of count, at its post.
func _spawn_stack(site: MapSite, id: String, size: int, index: int, count: int) -> Creature:
	var rules := _bank_rules()
	var raw := _creature(id)
	if raw.is_empty() or manager.spawn.is_null():
		return null
	# Experience of one creature only: the bank is the reward.
	var stats := EnemyFactory.create_guard(raw, size, float(rules["scale"]))
	if stats.is_empty():
		return null
	var offset: Array = rules["post"]
	var post := site.position + Vector2(offset[0], offset[1])
	if count > 1:
		post = ring_post(site, index, count, float(stats["radius"]))
	# On the map, whole, even for a bank by the edge.
	if manager.hero != null and manager.hero.map != null and manager.hero.map.bounds.has_area():
		var room := Vector2.ONE * float(stats["radius"])
		var bounds: Rect2 = manager.hero.map.bounds
		post = post.clamp(bounds.position + room, bounds.end - room)
	var guard: Creature = manager.spawn.call(stats, post)
	if guard == null:
		return null
	guard.make_stack(size)
	if guard.airborne:
		guard.set_airborne(false)
		guard.sprite.position.y = 0.0
	# The bank's own leashes go before the shared ones.
	var guard_rules := rules
	for field: String in ["tight_leash", "hurt_leash", "tight_leash_hold"]:
		if site.entry["effect"].has(field):
			guard_rules = guard_rules.merged({field: site.entry["effect"][field]}, true)
	guard.slow_resist_floor = slow_resist(site.entry["effect"], Settings.plus_tier())
	var burst: Dictionary = rules.get("burst_guard", {})
	if not burst.is_empty():
		guard.burst_share = burst_share(burst, guard.level, int(site.state["level"]))
		guard.burst_window = float(burst["window"])
	guard.behavior = BankGuardBehavior.new(guard, post, site.position, guard_rules)
	_guarding[guard] = [site, guard.serial]
	if not guard.died.is_connected(_on_guard_died):
		guard.died.connect(_on_guard_died)
	return guard


## Rolls the place's level and upgrade if they aren't yet.
func state_defaults(site: MapSite) -> void:
	if not site.state.has("level"):
		var effect: Dictionary = site.entry["effect"]
		site.state["level"] = level_for(effect, manager.roll(site.number, "bank_level"))
		site.state["upgraded"] = manager.roll(site.number, "bank_upgrade") < float(effect.get("upgrade_chance", 0.0))


# Once the guard is beaten: the reward creatures join for a Week, the resources
# are gained and the artifacts hop out; the window tells of it.
func visit(site: MapSite) -> Dictionary:
	var effect: Dictionary = site.entry["effect"]
	if not site.state.get("beaten", false):
		return {}
	state_defaults(site)
	var level: Dictionary = effect["levels"][site.state["level"]]
	var request := message(site, effect["text"])
	var count := int(level.get("reward", 0))
	var raw := _creature(effect.get("reward_creature", ""))
	if count > 0 and not raw.is_empty():
		if manager.allies != null:
			var leave := float(_bank_rules()["guest_leave_seconds"])
			for i in count:
				var at := site.position + Vector2.from_angle(TAU * i / count) * float(_bank_rules()["guest_spread"])
				manager.allies.add_week_guest(raw, at, leave)
		var name: String = raw["name"] if count == 1 else effect.get("reward_plural", raw["name"])
		request["icon"] = "ui/creature_small/" + raw["id"]
		request["caption"] = "%d %s" % [count, name]
	var rewards := take_reward(site, site.position)
	if not rewards.is_empty():
		request["rewards"] = rewards
	return request


## Uses the bank up and gives its level's resources and artifacts, which hop out
## at `at`; a class with none that work gives none. Returns the resources gained,
## as a window's rewards.
func take_reward(site: MapSite, at: Vector2) -> Array[Dictionary]:
	state_defaults(site)
	var level: Dictionary = site.entry["effect"]["levels"][site.state["level"]]
	site.use_up()
	var rewards: Array[Dictionary] = []
	for resource: String in level.get("resources", {}):
		var amount := int(level["resources"][resource])
		if manager.resources != null:
			amount = manager.resources.worth(resource, amount)
			manager.resources.gain(resource, int(level["resources"][resource]))
		rewards.append({"icon": "ui/resource/" + resource, "caption": str(amount)})
	for artifact_class: String in level.get("artifacts", {}):
		for i in int(level["artifacts"][artifact_class]):
			if manager.give_artifact.is_valid():
				manager.give_artifact.call(artifact_class, at, site.entry["id"])
	return rewards


# A guard fell: the next stack becomes the guard, or with none left the bank is
# beaten.
func _on_guard_died(_guard: Creature) -> void:
	var guarding: Variant = _guarding.get(_guard)
	_guarding.erase(_guard)
	# A pooled creature reused after leaving some other way isn't the guard: it
	# was taken from the pool again since, under another serial. The place may
	# be gone (untyped, as a freed one can't be passed as a MapSite).
	if guarding == null or not is_instance_valid(guarding[0]) or _guard.serial != guarding[1]:
		return
	var site: MapSite = guarding[0]
	var guards: Array = site.state.get("guards", [])
	if not _guard in guards:
		return
	guards.erase(_guard)
	if not guards.is_empty():
		site.state["guard"] = guards[0]
		return
	site.state["beaten"] = true
	site.state["guard"] = null
	# Ready to be taken at once, even with the Hero standing at it.
	site.leave_first = false
	manager.announce.call(site.entry["effect"].get("beaten_text", ""))


# rules.bank for the run's difficulty.
func _bank_rules() -> Dictionary:
	return for_difficulty(manager.rules()["bank"], Settings.difficulty)


## rules.bank as the difficulty makes it: its by_difficulty
## entry multiplies how fast guards grow each Week (growth), how far they wake
## and chase (reach: wake and leash) and how their blows grow with the stack
## (damage: damage_per_guard), and may set the least a guard is worth
## (least_start). A difficulty not listed changes nothing.
static func for_difficulty(bank_rules: Dictionary, difficulty: String) -> Dictionary:
	var mults: Dictionary = bank_rules.get("by_difficulty", {}).get(difficulty, {})
	if mults.is_empty():
		return bank_rules
	var result := bank_rules.duplicate()
	var growth := float(mults.get("growth", 1.0))
	result["guard_growth_per_week"] = float(bank_rules.get("guard_growth_per_week", 0.0)) * growth
	for field: String in ["wake", "leash"]:
		result[field] = float(bank_rules[field]) * float(mults.get("reach", 1.0))
	result["least_start"] = float(mults.get("least_start", 0.0))
	result["damage_per_guard"] = float(bank_rules["damage_per_guard"]) * float(mults.get("damage", 1.0))
	return result


# A creature's entry by id, or {} for none.
static func _creature(id: String) -> Dictionary:
	for raw: Dictionary in ContentFilter.all_creatures():
		if raw["id"] == id:
			return raw
	return {}
