class_name LevelUpPool
extends RefCounted
## What a level-up gives, as in HoMM3: a primary skill by the class's odds, then a
## choice of secondary skills (weighted by the class) and, while
## Settings.level_up_spells is on, an extra: a rise of a spell already known,
## left out when no spell can rise. New spells come from elsewhere, such as
## shrines. Settings are in progression.json.
##
## Rolls come from the run's seed and the level, not from Rng's sequence, so when
## a level is reached can't change what the spawner sends.

const PATH := "res://data/progression.json"
const CLASSES_PATH := "res://data/classes.json"
const LEVEL_NAMES: Array[String] = ["Basic", "Advanced", "Expert", "Ultimate"]
## The schools of magic: a spell of all of them looks for the Hero's highest.
const SCHOOLS: Array[String] = ["air", "earth", "fire", "water"]
## How many drawn spells stand before one that is always offered.
const SURE_PLACE := 2
## The Ultimate one has no art of its own: AssetDB marks the Expert picture with a U.
const SKILL_ICON_SUFFIXES: Array[String] = ["", "_advanced", "_expert", "_ultimate"]


## The Hero class's entry in classes.json, or {} after an error.
static func class_of(hero: Hero) -> Dictionary:
	var classes: Variant = JsonFile.load_field(CLASSES_PATH, "classes")
	if classes is Array:
		for entry: Dictionary in classes:
			if entry["id"] == hero.hero_class:
				return entry
	push_error("%s: no class with id '%s'" % [CLASSES_PATH, hero.hero_class])
	return {}


# The chances, in percent, of each primary skill rising at a level by the class;
# {} after an error.
static func _primary_odds(hero: Hero, level: int) -> Dictionary:
	var entry := class_of(hero)
	if entry.is_empty():
		return {}
	return entry["primary_gain"]["to_level_9" if level <= 9 or Settings.class_odds_all_levels else "from_level_10"]


## Raises one primary skill by 1 and returns its id, or "".
static func gain_primary(hero: Hero, level: int) -> String:
	var odds := _primary_odds(hero, level)
	var names := odds.keys()
	var chosen := _pick(names.map(func(n: String) -> float: return odds[n]), _roll(level, "primary"))
	if chosen < 0:
		return ""
	var primary := hero.stats.base_primary_skills()
	primary[names[chosen]] += 1
	hero.stats.set_primary_skills(primary)
	return names[chosen]


## On Impossible+ from plus.primary_loss_from a level-up also lowers one primary
## skill by 1: never the one gained at it, nor one of the Hero's own at
## progression.json's primary_least. Each is as likely as its chance to rise is
## small, so those the class seldom gains go most often. Its id, or "" for none.
static func lose_primary(hero: Hero, level: int, gained: String) -> String:
	if not Settings.plus_rule("primary_loss_from"):
		return ""
	var weights := loss_weights(hero, level, gained)
	var names := weights.keys()
	var chosen := _pick(weights.values(), _roll(level, "primary_loss"))
	if chosen < 0:
		return ""
	var primary := hero.stats.base_primary_skills()
	primary[names[chosen]] -= 1
	hero.stats.set_primary_skills(primary)
	return names[chosen]


## How likely lose_primary() is to take each primary skill, against the others:
## 1 over its chance to rise, 0 for the one gained and those that can't fall.
static func loss_weights(hero: Hero, level: int, gained: String) -> Dictionary:
	var odds := _primary_odds(hero, level)
	var least: Dictionary = JsonFile.cached(PATH).get("primary_least", {})
	var own := hero.stats.base_primary_skills()
	var weights := {}
	for skill: String in odds:
		var falls: bool = skill != gained and int(own.get(skill, 0)) > int(least.get(skill, 0))
		weights[skill] = 1.0 / maxf(float(odds[skill]), 1.0) if falls else 0.0
	return weights


## The choices for one level: skills, then the extras. Never the same thing
## twice, nothing maxed or out of reach. A slot with nothing left for it is
## left out, so it is [] once everything is learned. Skills banished in this
## run (their ids) are never among them.
static func offers(hero: Hero, level: int, banished: Array = []) -> Array:
	var rules := JsonFile.load_dict(PATH)
	var pool := candidates(hero, rules)
	var skills := pool.filter(func(offer: Dictionary) -> bool:
		return offer["kind"] == "skill" and not offer["id"] in banished)
	var extras := pool.filter(func(offer: Dictionary) -> bool:
		return offer["kind"] == "spell" and int(offer["from"]) > 0)
	var result := _draw_skills(hero, skills, int(rules["skill_choices"]), rules,
			func(index: int) -> float: return _roll(level, "offer%d" % index),
			MageGuild.has(hero.town, "sure_upgrade"))
	var drawn_extras := _draw(hero, extras, extra_choices(rules), rules,
			func(index: int) -> float: return _roll(level, "extra%d" % index))
	result.append_array(drawn_extras)
	return result


## A level-up's cards (shown) with the skill cards at the indexes in which drawn
## again, as a reroll or banish does (MageGuild); the others stay where they
## are. A new card is never one still shown or banished, and one of rejected
## (ids turned down at this level-up) only when nothing else is left, the cards
## now drawn again last of all. A card
## with nothing to take its place is left out. attempt keeps one redraw's rolls
## from another's.
static func redraw(hero: Hero, level: int, shown: Array, which: Array, attempt: int,
		banished: Array = [], rejected: Array = []) -> Array:
	var rules := JsonFile.load_dict(PATH)
	var kept := shown.filter(func(offer: Dictionary) -> bool:
		return offer["kind"] == "skill" and not shown.find(offer) in which)
	var kept_ids := kept.map(func(offer: Dictionary) -> String: return offer["id"])
	var pool := candidates(hero, rules).filter(func(offer: Dictionary) -> bool:
		return offer["kind"] == "skill" and not offer["id"] in banished and not offer["id"] in kept_ids)
	var fresh := pool.filter(func(offer: Dictionary) -> bool: return not offer["id"] in rejected)
	var stale := pool.filter(func(offer: Dictionary) -> bool: return offer["id"] in rejected)
	var roll := func(index: int) -> float: return _roll(level, "redraw%d_%d" % [attempt, index])
	var rise_kept := kept.any(func(offer: Dictionary) -> bool: return int(offer["from"]) > 0)
	var drawn := _draw_skills(hero, fresh, which.size(), rules, roll,
			MageGuild.has(hero.town, "sure_upgrade") and not rise_kept)
	var now := which.map(func(i: int) -> String: return shown[i]["id"])
	for again: bool in [false, true]:
		var left := stale.filter(func(offer: Dictionary) -> bool: return (offer["id"] in now) == again)
		var so_far := drawn.size()
		drawn.append_array(_draw(hero, left, which.size() - so_far, rules,
				func(index: int) -> float: return roll.call(index + so_far)))
	var result: Array = []
	for i in shown.size():
		if not i in which:
			result.append(shown[i])
		elif not drawn.is_empty():
			result.append(drawn.pop_front())
	return result


## Whether a skill that isn't among the cards shown could be drawn: without one a
## reroll would only bring the same cards back.
static func has_others(hero: Hero, shown: Array, banished: Array = []) -> bool:
	var ids := shown.map(func(offer: Dictionary) -> String: return offer["id"])
	return candidates(hero, JsonFile.load_dict(PATH)).any(func(offer: Dictionary) -> bool:
		return offer["kind"] == "skill" and not offer["id"] in banished and not offer["id"] in ids)


## Whether the offers hold two or more skills and every one is new, to learn at
## Basic: then Careful Reroll draws them all again.
static func all_basic(offers: Array) -> bool:
	var skills := offers.filter(func(offer: Dictionary) -> bool: return offer["kind"] == "skill")
	return skills.size() >= 2 and skills.all(func(offer: Dictionary) -> bool: return int(offer["from"]) == 0)


## How many secondary skills the Hero can have: progression.json's skill_cap and
## the slots researched in the Hero's Town's Mage Guild.
static func skill_cap(hero: Hero) -> int:
	return int(JsonFile.cached(PATH).get("skill_cap", 0)) + int(MageGuild.total(hero.town, "skill_slots"))


## The picture of the magic skill the Hero has that a spell belongs to ("Earth
## Magic" for Slow), at the Hero's level of it; "" without one. A spell of all
## schools goes by the Hero's highest.
static func school_mark(spell_id: String, hero: Hero) -> String:
	var school := String(SpellData.find(spell_id).get("school", ""))
	if hero == null or school.is_empty():
		return ""
	var best := ""
	var level := 0
	for one: String in (SCHOOLS if school == "all" else [school]):
		var has := hero.skills.level(one + "_magic")
		if has > level:
			level = has
			best = one
	if level == 0:
		return ""
	return "skill/%s_magic%s" % [best, SKILL_ICON_SUFFIXES[mini(level, Ultimate.BASE_LEVELS) - 1]]


## How many cards a level-up shows at most: fewer when no spell can rise.
static func choice_count() -> int:
	var rules := JsonFile.load_dict(PATH)
	return int(rules["skill_choices"]) + extra_choices(rules)


## Spell cards a level-up may show: none while Settings.level_up_spells is off.
static func extra_choices(rules: Dictionary) -> int:
	return int(rules["extra_choices"]) if Settings.level_up_spells else 0


## Spells of one level the Hero could take now, by the level-up's rules (new
## ones within Wisdom and the spell cap, known ones that can still rise), up to
## count of them, drawn by the Town's chances. A new spell that is always
## offered (Town Portal) takes the third place (SURE_PLACE), or the last with
## fewer, and the rest are drawn. key keeps one draw from another's. [] when
## there is nothing.
static func spell_offers(hero: Hero, spell_level: int, count: int, key: String) -> Array:
	var rules := JsonFile.load_dict(PATH)
	var pool := candidates(hero, rules).filter(func(offer: Dictionary) -> bool:
		return offer["kind"] == "spell" and int(SpellData.find(offer["id"])["spell_level"]) == spell_level)
	var sure := pool.filter(func(offer: Dictionary) -> bool:
		return int(offer["from"]) == 0 and SpellData.is_always_offered(SpellData.find(offer["id"])))
	sure = sure.slice(0, mini(sure.size(), count))
	for offer: Dictionary in sure:
		pool.erase(offer)
	var drawn := _draw(hero, pool, count - sure.size(), rules, func(index: int) -> float:
		return posmod(hash([Rng.current_seed, "spell_offers", key, index]), 1000000) / 1000000.0)
	return drawn.slice(0, SURE_PLACE) + sure + drawn.slice(SURE_PLACE)


## Secondary skills the Hero doesn't have and could learn now, by the level-up's
## rules (the class's chances, room for one more), up to count of them (below
## 0: all), each as its Basic level, without the banished ones. key keeps one
## draw from another's. [] when there is nothing.
static func skill_offers(hero: Hero, count: int, key: String, banished: Array = []) -> Array:
	var rules := JsonFile.load_dict(PATH)
	var pool := candidates(hero, rules).filter(func(offer: Dictionary) -> bool:
		return offer["kind"] == "skill" and int(offer["from"]) == 0 and not offer["id"] in banished)
	return _draw(hero, pool, count if count >= 0 else pool.size(), rules, func(index: int) -> float:
		return posmod(hash([Rng.current_seed, "skill_offers", key, index]), 1000000) / 1000000.0)


# Up to count from the pool, each chosen by weight with roll(how many so far).
static func _draw(hero: Hero, pool: Array, count: int, rules: Dictionary, roll: Callable) -> Array:
	var luck := hero.stats.get_stat("luck")
	var result: Array = []
	while result.size() < count and not pool.is_empty():
		# Luck evens out the weights, so rare things turn up more often.
		var weights := pool.map(func(offer: Dictionary) -> float:
			return pow(offer["weight"], 1.0 / (1.0 + luck * rules["luck_flatten"])))
		var index := _pick(weights, roll.call(result.size()))
		if index < 0:
			break
		result.append(pool[index])
		pool.remove_at(index)
	return result


# Skill cards: as _draw, but with sure_upgrade the first is a rise of a skill the
# Hero has, while one can rise (the Mage Guild's research, HoMM3's own rule).
static func _draw_skills(hero: Hero, pool: Array, count: int, rules: Dictionary, roll: Callable,
		sure_upgrade: bool) -> Array:
	var result: Array = []
	if sure_upgrade and count > 0:
		var rises := pool.filter(func(offer: Dictionary) -> bool: return int(offer["from"]) > 0)
		result = _draw(hero, rises, 1, rules, roll)
		for offer: Dictionary in result:
			pool.erase(offer)
	var first := result.size()
	result.append_array(_draw(hero, pool, count - first, rules,
			func(index: int) -> float: return roll.call(index + first)))
	return result


## Everything that could be offered now, each with its weight.
static func candidates(hero: Hero, rules: Dictionary) -> Array:
	var result: Array = []
	var known := hero.spellbook.ids()
	var guild_top := ContentFilter.guild_top_level(hero.town)
	for spell: Dictionary in SpellData.all():
		if spell["status"] != "enabled" or SpellData.is_artifact_only(spell):
			continue
		var id: String = spell["id"]
		# A spell held back is never taught; one already had can still rise.
		if not SpellData.is_offered(spell) and not id in known:
			continue
		var chance := spell_chance(spell, hero.town, rules, guild_top)
		if id in known:
			var level: int = hero.spellbook.get_spell(id).level
			# A spell known only by its name (Town Portal) does the same at every
			# level, so it is learned once and never offered again.
			if level < SpellBase.top_level(spell) and not SpellData.is_name_only(spell):
				result.append(_offer("spell", spell, level, maxf(chance, 1.0) * rules["owned_weight"]))
		elif (chance > 0 or SpellData.is_always_offered(spell)) and hero.spellbook.learned_count() < int(rules["spell_cap"]) \
				and int(spell["spell_level"]) <= hero.stats.get_stat("max_spell_level"):
			result.append(_offer("spell", spell, 0, maxf(chance, 1.0)))

	var entry := class_of(hero)
	var weights: Dictionary = entry.get("skill_weights", {})
	# From the Hero's Town's Mage Guild: more room, and a skill offered more often.
	var cap := int(rules["skill_cap"]) + int(MageGuild.total(hero.town, "skill_slots"))
	var favored := MageGuild.favored(hero.town)
	var favored_weight := MageGuild.total(hero.town, "favored_weight")
	for skill: Dictionary in SkillManager.all():
		if skill["status"] != "enabled":
			continue
		var id: String = skill["id"]
		var weight: float = weights.get(id, 0)
		var more := favored_weight if id == favored else 1.0
		var level := hero.skills.level(id)
		if level > 0:
			if level < SkillManager.top_level(skill) and not ultimate_held_back(hero, level):
				result.append(_offer("skill", skill, level, maxf(weight, 1.0) * rules["owned_weight"] * more))
		elif weight > 0 and hero.skills.ids().size() < cap:
			result.append(_offer("skill", skill, 0, weight * more))
	return result


## A new spell's weight for a Town's Heroes among those of its level; 0 for one
## the Town bans. guild_top is ContentFilter.guild_top_level() of the Town.
static func spell_chance(spell: Dictionary, town_id: String, rules: Dictionary, guild_top: int) -> float:
	var chance: float = spell["chance"].get(town_id, 0)
	# A chance of 0: the Town bans the spell, unless its Mage Guild can't hold
	# that level at all (Stronghold's and Fortress's 4th). Those are always
	# offered at this weight, banned ones only with Settings.town_spell_bans off.
	if chance <= 0.0 and (int(spell["spell_level"]) > guild_top or not Settings.town_spell_bans):
		chance = rules["banned_spell_weight"]
	return chance


## Whether a Secondary skill at level stays below its Ultimate level for now:
## on Impossible+ from plus.ultimate_skills_from, before Hero level
## plus.ultimate_skills_level.
static func ultimate_held_back(hero: Hero, level: int) -> bool:
	return level >= Ultimate.BASE_LEVELS and Settings.plus_rule("ultimate_skills_from") \
			and hero.skills.hero_level() < int(Settings.plus_value("ultimate_skills_level"))


## Gives the Hero what was chosen. The spell and skill managers do the work.
static func apply(offer: Dictionary, hero: Hero, _experience: ExperienceManager) -> void:
	match offer["kind"]:
		"spell":
			if offer["from"] == 0:
				hero.spellbook.acquire(offer["id"])
			else:
				hero.spellbook.level_up(offer["id"])
		"skill":
			if offer["from"] == 0:
				hero.skills.acquire(offer["id"])
			else:
				hero.skills.level_up(offer["id"])


# One card: a skill or spell going from level (0 for a new one) to the next,
# with its picture, the words for the change and what it does at that level.
static func _offer(kind: String, data: Dictionary, level: int, weight: float) -> Dictionary:
	var next := level + 1
	var icon: String = "%s/%s" % [kind, data["id"]]
	if kind == "skill":
		icon += SKILL_ICON_SUFFIXES[next - 1]
	var change: String = "New: " + LEVEL_NAMES[0] if level == 0 \
			else "%s to %s" % [LEVEL_NAMES[level - 1], LEVEL_NAMES[next - 1]]
	# What it does at the level offered, as the right-click card says.
	var description: String = data.get("description", "")
	if kind == "skill":
		description = SkillManager.level_text(data, next)
	elif SpellData.is_name_only(data):
		description = ""
	elif SpellData.level_texts(data).size() >= next:
		description = SpellData.level_texts(data)[next - 1]
	var offer := {"kind": kind, "id": data["id"], "name": SpellData.shown_name(data) if kind == "spell" else data["name"], "from": level, "to": next,
			"change": change, "icon": icon, "weight": weight, "description": description}
	if kind == "spell" and SpellData.is_name_only(data):
		# Only its name is shown, with no level.
		offer["name_only"] = true
		offer["change"] = "New"
	return offer


# 0 up to 1, the same for the same seed, level and key.
static func _roll(level: int, key: String) -> float:
	return posmod(hash([Rng.current_seed, "level_up", level, key]), 1000000) / 1000000.0


# Index chosen in proportion to the weights, or -1 if they are all zero.
static func _pick(weights: Array, roll: float) -> int:
	var total := 0.0
	for weight: float in weights:
		total += maxf(weight, 0.0)
	if total <= 0.0:
		return -1
	var left := roll * total
	var last := -1
	for i in weights.size():
		if weights[i] <= 0.0:
			continue
		last = i
		if left < weights[i]:
			break
		left -= weights[i]
	return last
