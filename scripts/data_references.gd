class_name DataReferences
extends RefCounted
## What the schemas can't say: ids are unique, ids named in one file exist in
## another, spell behaviors are registered and the art behind each id can be read.
## Expects files that already pass their schemas.

const SPELL_MANAGER := "res://scripts/spells/spell_manager.gd"
const STAT_BLOCK := "res://scripts/stat_block.gd"
const TOWN_RULES := "res://scripts/town_rules.gd"
const MAP_OBJECTS := "res://scripts/map_objects/map_object_manager.gd"
const SKILL_ICON_SUFFIXES: Array[String] = ["", "_advanced", "_expert"]
## The stats a run reads; null (unverified) is no use there.
const CREATURE_STATS: Array[String] = ["att", "def", "dmg_min", "dmg_max", "hp", "speed", "ai_value"]
const FILES: Array[String] = [
	"towns", "creatures_h3", "spells", "skills", "heroes", "classes", "balance", "buildings",
	"abilities",
	"artifacts",
	"map_objects",
	"siege",
	"town_unlocks",
	"ultimate",
]

var errors: PackedStringArray = []
## Asset ids looked at, and those with no art, which get a plain square.
var assets_checked := 0
## Every asset id the data leads to, once each (tools/validate_data.gd --asset-ids writes them out).
var asset_ids: PackedStringArray = []
var assets_without_art: PackedStringArray = []

var _dir := ""
var _data: Dictionary = {}
var _towns: Dictionary = {}
var _creatures: Dictionary = {}
var _spells: Dictionary = {}
var _skills: Dictionary = {}
var _classes: Dictionary = {}
var _seen_art: Dictionary = {}


## False when a file can't be read; the schema check says why.
func load_data(data_dir: String) -> bool:
	_dir = data_dir
	for name in FILES:
		var path := data_dir.path_join(name + ".json")
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) \
				if FileAccess.file_exists(path) else null
		if not parsed is Dictionary:
			return false
		_data[name] = parsed
	return true


## Runs every check between the loaded files; problems go into errors.
func check() -> void:
	_towns = _index("towns", "towns")
	_creatures = _index("creatures_h3", "creatures")
	_spells = _index("spells", "spells")
	_skills = _index("skills", "skills")
	_classes = _index("classes", "classes")
	_check_towns()
	_check_creatures()
	_check_spells()
	_check_skills()
	_check_classes()
	_check_heroes()
	_check_buildings()
	_check_balance()
	_check_abilities()
	_check_artifacts()
	_check_map_objects()
	_check_town_unlocks()
	_check_ultimate()
	_check_gold_rewards()


# Unlock ids are unique, their counts never go down and no Town count is asked
# for that the game doesn't have.
func _check_ultimate() -> void:
	var seen := {}
	var last := 0
	var unlocks: Array = _data["ultimate"]["unlocks"]
	var grail_towns: int = _data["buildings"]["towns"].filter(func(town: Dictionary) -> bool:
		return town["buildings"].any(func(entry: Dictionary) -> bool: return entry["id"] == "grail")).size()
	for i in unlocks.size():
		var entry: Dictionary = unlocks[i]
		var field := "unlocks[%d]" % i
		if seen.has(entry["id"]):
			_fail("ultimate", field + ".id", "'%s' is used twice" % entry["id"])
		seen[entry["id"]] = true
		if int(entry["grails"]) < last:
			_fail("ultimate", field + ".grails", "comes after an unlock that needs more: keep them in order")
		last = int(entry["grails"])
		if int(entry["grails"]) > grail_towns:
			_fail("ultimate", field + ".grails", "only %d Towns have a Grail building" % grail_towns)


# Every gold number is a listed reward (scaled as it loads) or listed as not one,
# so a new reward isn't left at its HoMM3 size; and each listed reward exists.
func _check_gold_rewards() -> void:
	var rules: Dictionary = _data["balance"].get(GoldRewards.BLOCK, {})
	var found := {}
	for file in DirAccess.get_files_at(_dir):
		if not file.ends_with(".json"):
			continue
		var data: Variant = _data.get(file.get_basename())
		if data == null:
			data = JSON.parse_string(FileAccess.get_file_as_string(_dir.path_join(file)))
		if not data is Dictionary:
			continue
		found[file] = GoldRewards.find_gold(data).keys()
		for path in GoldRewards.unlisted(file, data, rules):
			_fail(file.get_basename(), path, "a gold number not in balance.json gold_rewards "
					+ "(a reward goes in fields, anything else in not_rewards)")
	for list: String in ["fields", "not_rewards"]:
		var entries: Array = rules.get(list, [])
		for i in entries.size():
			var pattern := String(entries[i]["path"]).split(".")
			if not found.get(entries[i]["file"], []).any(
					func(path: String) -> bool: return GoldRewards.matches(pattern, path)):
				_fail("balance", "%s.%s[%d]" % [GoldRewards.BLOCK, list, i],
						"no gold number at %s in %s" % [entries[i]["path"], entries[i]["file"]])


# Each Town marked to be won can be: unlockable needs a Hero in the game,
# siegable a castle in siege.json and the unlockable mark (an unlocked Town is
# only offered on New Game when it is unlockable).
func _check_town_unlocks() -> void:
	var with_heroes := {}
	for hero: Dictionary in _data["heroes"]["heroes"]:
		if hero.get("status") == "enabled":
			with_heroes[hero["town"]] = true
	var siege: Dictionary = _data["siege"]
	var castles: Array = [siege["town"]] + siege.get("towns", {}).keys()
	var towns: Dictionary = _data["town_unlocks"]["towns"]
	for id: String in towns:
		var field := "towns.%s" % id
		if not _towns.has(id):
			_fail("town_unlocks", field, "no Town with id '%s'" % id)
			continue
		var flags: Dictionary = towns[id]
		if flags["unlockable"] and not with_heroes.has(id):
			_fail("town_unlocks", field + ".unlockable", "no Hero of %s has status enabled in heroes.json" % id)
		if flags["siegable"] and not id in castles:
			_fail("town_unlocks", field + ".siegable", "siege.json has no castle for %s" % id)
		if flags["siegable"] and not flags["unlockable"]:
			_fail("town_unlocks", field + ".siegable", "taking it would unlock a Town New Game doesn't offer: mark it unlockable too")


# Each place's behavior is registered and has the fields it needs, and its
# placement has what it needs.
func _check_map_objects() -> void:
	var rows: Array = _data["map_objects"]["objects"]
	var ids := _index("map_objects", "objects")
	var behaviors: Dictionary = load(MAP_OBJECTS).BEHAVIORS
	var terrains: Array = _data["balance"]["map"]["terrains"]
	var difficulties: Dictionary = _data["balance"]["difficulties"]
	for i in rows.size():
		var entry: Dictionary = rows[i]
		var field := "objects[%d]" % i
		var type: String = entry["effect"]["type"]
		if not behaviors.has(type):
			_fail("map_objects", field + ".effect.type", "'%s' is not registered in MapObjectManager" % type)
		else:
			for problem: String in behaviors[type].problems(entry["effect"]):
				_fail("map_objects", field + ".effect", problem)
		# What a wish turns the place into: one place or several (wish_shop).
		for wish: Dictionary in entry["effect"].get("wishes", []):
			var becomes: Variant = wish.get("becomes", [])
			for id: Variant in becomes if becomes is Array else [becomes]:
				if not ids.has(id):
					_fail("map_objects", field + ".effect.wishes", "no place with id '%s'" % id)
		# Every stat a place changes for a time: timed_boost's own, its list or
		# its Days', and loot's boost.
		var boosted: Array = [entry["effect"]["stat"]] if entry["effect"].has("stat") else []
		boosted.append_array(entry["effect"].get("stats", []))
		for day: Array in entry["effect"].get("stats_by_weekday", []):
			boosted.append_array(day)
		if entry["effect"].has("boost"):
			boosted.append(entry["effect"]["boost"].get("stat", ""))
		for stat: String in boosted:
			if type in ["timed_boost", "loot"] and stat != "invulnerable" \
					and not _data["balance"]["stats"]["base"].has(stat):
				_fail("map_objects", field + ".effect.stat", "no stat '%s' in balance.stats.base" % stat)
		if int(entry.get("count_min", 0)) > int(entry.get("count", 0)):
			_fail("map_objects", field + ".count_min", "must not be above count")
		if entry["placement"] == "map":
			for needed: String in ["count", "distance"]:
				if not entry.has(needed):
					_fail("map_objects", field, "a place laid with the map needs '%s'" % needed)
			if entry.has("distance") and entry["distance"][0] > entry["distance"][1]:
				_fail("map_objects", field + ".distance", "the first share must not be above the second")
		elif entry.has("weight") == entry.has("every_weeks"):
			_fail("map_objects", field, "a drifting place needs 'weight' or 'every_weeks', not both")
		for difficulty: String in entry.get("difficulties", []):
			# The balance.json of the folder checked, not the game's own.
			if not difficulties.has(difficulty):
				_fail("map_objects", field + ".difficulties", "'%s' is not a difficulty in balance.difficulties" % difficulty)
		for creature_field: String in ["guard", "upgraded_guard", "reward_creature"]:
			var creature: Variant = entry["effect"].get(creature_field)
			if creature is String and not _creatures.has(creature):
				_fail("map_objects", field + ".effect." + creature_field, "no creature with id '%s'" % creature)
		for level: Variant in entry["effect"].get("levels", []):
			if level is Dictionary and level.get("stacks") is Dictionary:
				for creature: String in level["stacks"]:
					if not _creatures.has(creature):
						_fail("map_objects", field + ".effect.levels.stacks", "no creature with id '%s'" % creature)
		for terrain: String in entry.get("terrain_art", {}):
			if not terrain in terrains:
				_fail("map_objects", field + ".terrain_art", "'%s' is not a terrain in balance.map.terrains" % terrain)


# Each artifact's slot, stats, income resources and growth tiers exist, and a
# working combination artifact has only working parts.
func _check_artifacts() -> void:
	_index("artifacts", "artifacts")
	var slots: Dictionary = _data["artifacts"]["slots"]
	var rows: Array = _data["artifacts"]["artifacts"]
	var ids := rows.map(func(row: Dictionary) -> String: return row["id"])
	var stats: Dictionary = _data["balance"]["stats"]["base"]
	var resources: Dictionary = _data["balance"]["resources"]["weights"]
	for i in rows.size():
		if not slots.has(rows[i]["slot"]):
			_fail("artifacts", "artifacts[%d].slot" % i, "no slot '%s' in slots" % rows[i]["slot"])
		for effect: Dictionary in rows[i].get("effects", []):
			if not stats.has(effect["stat"]):
				_fail("artifacts", "artifacts[%d].effects" % i, "no stat '%s' in stats.base" % effect["stat"])
		for field: String in ["income_per_day", "income_per_week"]:
			for resource: String in rows[i].get(field, {}):
				if not resources.has(resource):
					_fail("artifacts", "artifacts[%d].%s" % [i, field], "no resource '%s'" % resource)
		for tier: String in rows[i].get("growth", {}):
			if not tier in ["1", "2", "3", "4", "5", "6", "7"]:
				_fail("artifacts", "artifacts[%d].growth" % i, "no creature level '%s'" % tier)
		for cast: String in rows[i].get("casts_spells", []):
			if not _spells.has(cast):
				_fail("artifacts", "artifacts[%d].casts_spells" % i, "no spell with id '%s'" % cast)
			elif rows[i]["status"] == "working" and _spells[cast]["status"] != "enabled":
				_fail("artifacts", "artifacts[%d].casts_spells" % i, "working, but its spell '%s' isn't enabled" % cast)
		for part: String in rows[i].get("parts", []):
			if not part in ids:
				_fail("artifacts", "artifacts[%d].parts" % i, "no artifact '%s'" % part)
			elif rows[i]["status"] == "working" and rows[ids.find(part)]["status"] != "working":
				_fail("artifacts", "artifacts[%d].parts" % i, "working, but its part '%s' isn't" % part)


# Every creature and ability abilities.json names exists.
func _check_abilities() -> void:
	var abilities: Dictionary = _data["abilities"]["abilities"]
	for creature: String in _data["abilities"]["creatures"]:
		if not _creatures.has(creature):
			_fail("abilities", "creatures.%s" % creature, "no creature with id '%s'" % creature)
		for id: String in _data["abilities"]["creatures"][creature]:
			if not abilities.has(id):
				_fail("abilities", "creatures.%s" % creature, "no ability '%s'" % id)
	for ability: String in abilities:
		for field: String in ["immune", "ids"]:
			for creature: String in abilities[ability].get(field, []):
				if not _creatures.has(creature):
					_fail("abilities", "abilities.%s.%s" % [ability, field], "no creature with id '%s'" % creature)
	var enemy: Dictionary = _data["abilities"].get("enemy_abilities", {})
	var known: Array = _data["spells"]["spells"].map(func(spell: Dictionary) -> String: return spell["id"])
	for ability: String in abilities:
		if abilities[ability].has("creature") and not _creatures.has(abilities[ability]["creature"]):
			_fail("abilities", "abilities.%s.creature" % ability, "no creature with id '%s'" % abilities[ability]["creature"])
		for id: String in abilities[ability].get("immune_to", []):
			if not enemy.has(id):
				_fail("abilities", "abilities.%s.immune_to" % ability, "no enemy ability '%s'" % id)
		for id: String in abilities[ability].get("spells", []):
			if not id in known:
				_fail("abilities", "abilities.%s.spells" % ability, "no spell with id '%s'" % id)
		for id: String in abilities[ability].get("odds", {}):
			if not id in known:
				_fail("abilities", "abilities.%s.odds" % ability, "no spell with id '%s'" % id)
	for creature: String in _data["abilities"].get("enemy_creatures", {}):
		if not _creatures.has(creature):
			_fail("abilities", "enemy_creatures.%s" % creature, "no creature with id '%s'" % creature)
		for id: String in _data["abilities"]["enemy_creatures"][creature]:
			if not enemy.has(id):
				_fail("abilities", "enemy_creatures.%s" % creature, "no enemy ability '%s'" % id)
	var spells: Array = _data["spells"]["spells"].map(func(spell: Dictionary) -> String: return spell["id"])
	for ability: String in enemy:
		for creature: String in enemy[ability].get("immune", []) + enemy[ability].get("ids", []) \
				+ ([enemy[ability]["creature"]] if enemy[ability].has("creature") else []):
			if not _creatures.has(creature):
				_fail("abilities", "enemy_abilities.%s" % ability, "no creature with id '%s'" % creature)
		for field: String in ["immune_spells", "vulnerable_spells", "spells"]:
			for spell: String in enemy[ability].get(field, []):
				if not spell in spells:
					_fail("abilities", "enemy_abilities.%s.%s" % [ability, field], "no spell with id '%s'" % spell)
	# A family's rules read these keys of every ability in it.
	var needs := {"hold": ["slow", "rounds"], "caster": ["every_rounds"], "resistance": ["chance"]}
	for side: String in ["abilities", "enemy_abilities"]:
		var entries: Dictionary = _data["abilities"].get(side, {})
		for ability: String in entries:
			for key: String in needs.get(entries[ability].get("kind", ""), []):
				if not entries[ability].has(key):
					_fail("abilities", "%s.%s" % [side, ability], "kind '%s' needs '%s'" % [entries[ability]["kind"], key])
	for creature: String in _data["abilities"].get("spell_immunity", {}):
		if not _creatures.has(creature):
			_fail("abilities", "spell_immunity.%s" % creature, "no creature with id '%s'" % creature)


## Every asset id the data leads to must give a texture: readable art, or none at
## all, in which case AssetDB draws a square.
func check_assets() -> void:
	var rows: Array = _data["creatures_h3"]["creatures"]
	for i in rows.size():
		_art("creature/%s" % rows[i]["id"], "creatures_h3", "creatures[%d].id" % i)
	rows = _data["spells"]["spells"]
	for i in rows.size():
		_art("spell/%s" % rows[i]["id"], "spells", "spells[%d].id" % i)
	rows = _data["skills"]["skills"]
	for i in rows.size():
		for suffix in SKILL_ICON_SUFFIXES:
			_art("skill/%s%s" % [rows[i]["id"], suffix], "skills", "skills[%d].id" % i)
	rows = _data["artifacts"]["artifacts"]
	for i in rows.size():
		_art("artifact/%s" % rows[i]["id"], "artifacts", "artifacts[%d].id" % i)
	rows = _data["heroes"]["heroes"]
	for i in rows.size():
		_art("hero/%s" % rows[i]["id"], "heroes", "heroes[%d].id" % i)
		_art("hero/%s/portrait" % rows[i]["id"], "heroes", "heroes[%d].id" % i)
	rows = _data["towns"]["towns"]
	for i in rows.size():
		_art("town/%s" % rows[i]["id"], "towns", "towns[%d].id" % i)
	rows = _data["buildings"]["towns"]
	for i in rows.size():
		var town: Dictionary = rows[i]
		for j: int in town["buildings"].size():
			var field := "towns[%d].buildings[%d].id" % [i, j]
			_art("town/%s/%s" % [town["id"], town["buildings"][j]["id"]], "buildings", field)
			_art("town/%s/icon/%s" % [town["id"], town["buildings"][j]["id"]], "buildings", field)
	rows = _data["map_objects"]["objects"]
	for i in rows.size():
		_art(rows[i]["art"], "map_objects", "objects[%d].art" % i)
		for terrain: String in rows[i].get("terrain_art", {}):
			_art(rows[i]["terrain_art"][terrain], "map_objects", "objects[%d].terrain_art.%s" % [i, terrain])
		if rows[i].has("rare_art"):
			_art(rows[i]["rare_art"]["art"], "map_objects", "objects[%d].rare_art.art" % i)
	for resource: String in load(TOWN_RULES).RESOURCES:
		for kind: String in ["resource", "resource_small", "resource_pile"]:
			_art("ui/%s/%s" % [kind, resource], "balance", "resources.weights.%s" % resource)


# id -> entry, recording ids used twice.
func _index(file: String, list: String, entries: Array = [], where := "") -> Dictionary:
	var result := {}
	var rows: Array = entries if not entries.is_empty() else _data[file].get(list, [])
	var field := where if not where.is_empty() else list
	for i in rows.size():
		var id: String = rows[i]["id"]
		if result.has(id):
			_fail(file, "%s[%d].id" % [field, i], "'%s' is used twice" % id)
		result[id] = rows[i]
	return result


# A Town's roster and the creatures must agree.
func _check_towns() -> void:
	var rows: Array = _data["towns"]["towns"]
	var with_creatures := {}
	for creature: Dictionary in _creatures.values():
		with_creatures[creature["town"]] = true
	var class_names := _classes.values().map(func(c: Dictionary) -> String: return c["name"])
	for i in rows.size():
		var town: Dictionary = rows[i]
		# The schema lets it be null, as not known yet.
		var known: Variant = town.get("hero_classes")
		var classes: Dictionary = known if known is Dictionary else {}
		for kind: String in classes:
			if classes[kind] != null and not classes[kind] in class_names:
				_fail("towns", "towns[%d].hero_classes.%s" % [i, kind],
						"no class named '%s'" % classes[kind])
		var roster: Variant = town.get("creatures")
		if not with_creatures.has(town["id"]) or not roster is Array:
			continue
		for j: int in roster.size():
			for key: String in ["base", "upgraded"]:
				var id: Variant = roster[j].get(key)
				if id != null and not _creatures.has(id):
					_fail("towns", "towns[%d].creatures[%d].%s" % [i, j, key], "no creature with id '%s'" % id)


# Each creature has the stats a run needs, and stands in its Town's roster at
# its level, as plain or upgraded.
func _check_creatures() -> void:
	var rows: Array = _data["creatures_h3"]["creatures"]
	for i in rows.size():
		var creature: Dictionary = rows[i]
		var field := "creatures[%d]" % i
		for stat: String in CREATURE_STATS:
			if creature[stat] == null:
				_fail("creatures_h3", "%s.%s" % [field, stat],
						"can't be played without it; leave the creature out until it is known")
		# Creatures of no Town have no roster to agree with.
		if creature["town"] == "neutral":
			continue
		var town: Variant = _towns.get(creature["town"])
		if town == null:
			_fail("creatures_h3", field + ".town", "no town with id '%s'" % creature["town"])
			continue
		var roster: Variant = town.get("creatures")
		if not roster is Array:
			_fail("creatures_h3", field + ".town", "%s has no creature roster in towns.json" % creature["town"])
			continue
		var key := "upgraded" if creature["upgraded"] else "base"
		var listed: bool = roster.any(func(tier: Dictionary) -> bool:
			return tier.get(key) == creature["id"] and int(tier["tier"]) == int(creature["level"]))
		if not listed:
			_fail("creatures_h3", field, "'%s' is not the %s level %d creature of %s in towns.json"
					% [creature["id"], key, creature["level"], creature["town"]])


# Each spell's behavior is registered, an enabled spell has everything that
# behavior reads, and the Towns, creatures and stats it names exist.
func _check_spells() -> void:
	var behaviors: Dictionary = load(SPELL_MANAGER).BEHAVIORS
	var creatures := {}
	for creature: Dictionary in _data["creatures_h3"]["creatures"]:
		creatures[creature["id"]] = true
	var rows: Array = _data["spells"]["spells"]
	for i in rows.size():
		var spell: Dictionary = rows[i]
		var field := "spells[%d]" % i
		if spell.has("behavior") and not behaviors.has(spell["behavior"]):
			_fail("spells", field + ".behavior", "'%s' is not registered in SpellManager" % spell["behavior"])
		if spell["status"] == "enabled":
			for required: String in ["description", "behavior", "base", "levels"]:
				if not spell.has(required):
					_fail("spells", "%s.%s" % [field, required], "an enabled spell needs it")
			# A value left out would read as 0 and the spell would quietly do nothing.
			# The on_creatures block stands in for the entry while its option is on.
			var blocks := {field: spell}
			if spell.has("on_creatures"):
				blocks[field + ".on_creatures"] = spell["on_creatures"]
			for at: String in blocks:
				var block: Dictionary = blocks[at]
				if block.has("levels") and block["levels"]["advanced"].has("all") \
						and not block.has("advanced_one_target"):
					_fail("spells", at + ".advanced_one_target",
							"needed for the Advanced line when every target comes at Expert")
				if block.has("base") and behaviors.has(spell.get("behavior")):
					for value: String in behaviors[spell["behavior"]].needs(block):
						if value == "duration" and block["base"].has("duration_days"):
							continue
						if not block["base"].has(value):
							_fail("spells", "%s.base.%s" % [at, value],
									"the '%s' behavior needs it" % spell["behavior"])
		for town: String in spell["chance"]:
			if not _towns.has(town):
				_fail("spells", "%s.chance.%s" % [field, town], "no town with id '%s'" % town)
		for kinds: Array in spell.get("slayer_kinds", []):
			for creature_id: String in kinds:
				if not creatures.has(creature_id):
					_fail("spells", field + ".slayer_kinds", "no creature with id '%s'" % creature_id)
		for summoned: String in ["summons", "summons_upgraded"]:
			if spell.has(summoned) and not creatures.has(spell[summoned]):
				_fail("spells", "%s.%s" % [field, summoned], "no creature with id '%s'" % spell[summoned])
		if spell.get("guest_source") == "summon" and not spell.has("summons"):
			_fail("spells", field + ".summons", "a summon spell needs it")
		if spell.has("hero_stat") and not _data["balance"]["stats"]["base"].has(spell["hero_stat"]["stat"]):
			_fail("spells", field + ".hero_stat.stat", "no stat '%s' in balance.json" % spell["hero_stat"]["stat"])
	# A Town's banned spells (towns.json) are spells of the game.
	var spell_ids := rows.map(func(spell: Dictionary) -> String: return spell["id"])
	var towns: Array = _data["towns"]["towns"]
	for t in towns.size():
		var banned: Variant = towns[t].get("banned_spells")
		for spell_id: String in (banned if banned is Array else []):
			if not spell_id in spell_ids:
				_fail("towns", "towns[%d].banned_spells" % t, "no spell with id '%s'" % spell_id)


# Each skill has a level for each up to max_level, and its modifiers name real
# stats, kinds and filters.
func _check_skills() -> void:
	var stats: Dictionary = _data["balance"]["stats"]["base"]
	var rules := load(STAT_BLOCK)
	var rows: Array = _data["skills"]["skills"]
	for i in rows.size():
		var skill: Dictionary = rows[i]
		var levels: Array = skill["levels"]
		if levels.size() < int(skill["max_level"]):
			_fail("skills", "skills[%d].levels" % i, "max_level %d needs as many levels" % skill["max_level"])
		for level in levels.size():
			for j: int in levels[level].size():
				var modifier: Dictionary = levels[level][j]
				var field := "skills[%d].levels[%d][%d]" % [i, level, j]
				if not stats.has(modifier["stat"]):
					_fail("skills", field + ".stat", "no stat '%s' in balance.json" % modifier["stat"])
				if not modifier["kind"] in rules.KINDS:
					_fail("skills", field + ".kind", "must be one of %s" % [rules.KINDS])
				for key: String in modifier.get("filter", {}):
					if not key in rules.FILTER_KEYS:
						_fail("skills", "%s.filter.%s" % [field, key], "filters are %s" % [rules.FILTER_KEYS])


# Classes weigh more skills than skills.json holds yet, so the check runs this way
# round: every skill needs a weight, which also catches a mistyped one.
func _check_classes() -> void:
	var rows: Array = _data["classes"]["classes"]
	for i in rows.size():
		for id: String in _skills:
			if not rows[i]["skill_weights"].has(id):
				_fail("classes", "classes[%d].skill_weights.%s" % [i, id], "no weight for this skill")


# Each Hero's class, Town, starting spell, specialty and starting skills exist
# and fit together.
func _check_heroes() -> void:
	var rows: Array = _data["heroes"]["heroes"]
	for i in rows.size():
		var hero: Dictionary = rows[i]
		var field := "heroes[%d]" % i
		if not _classes.has(hero["class"]):
			_fail("heroes", field + ".class", "no class with id '%s'" % hero["class"])
		if not _towns.has(hero["town"]):
			_fail("heroes", field + ".town", "no town with id '%s'" % hero["town"])
		# An unused Hero is only recorded, so may hold what isn't built yet.
		var playable: bool = hero["status"] == "enabled"
		var spell: Variant = hero["starting_spell"]
		if spell != null:
			if not _spells.has(spell):
				_fail("heroes", field + ".starting_spell", "no spell with id '%s'" % spell)
			elif playable and _spells[spell]["status"] != "enabled":
				_fail("heroes", field + ".starting_spell", "'%s' is not enabled" % spell)
		var specialty: Variant = hero.get("specialty")
		if specialty != null:
			var kinds := ["skill", "spell", "stat", "war_machine", "resource", "creature"].filter(
					func(key: String) -> bool: return specialty.has(key))
			if kinds.size() != 1:
				_fail("heroes", field + ".specialty",
						"needs one of a skill, a spell, a stat, a creature, a war_machine or a resource")
			elif kinds[0] in ["skill", "spell"] and not specialty.has("per_level"):
				_fail("heroes", field + ".specialty.per_level", "a %s specialty needs it" % kinds[0])
			elif kinds[0] == "stat" and specialty.has("per_level") == specialty.has("value"):
				_fail("heroes", field + ".specialty", "a stat specialty needs per_level or value, not both")
			elif specialty.has("value") and kinds[0] != "stat":
				_fail("heroes", field + ".specialty.value", "only a stat specialty has it")
			elif specialty.has("creature") and not _creatures.has(specialty["creature"]):
				_fail("heroes", field + ".specialty.creature", "no creature with id '%s'" % specialty["creature"])
			elif specialty.has("creature") and _creatures[specialty["creature"]]["town"] != hero["town"]:
				_fail("heroes", field + ".specialty.creature", "'%s' is not a creature of the Hero's Town"
						% specialty["creature"])
			elif specialty.has("stat") and not _data["balance"]["stats"]["base"].has(specialty["stat"]):
				_fail("heroes", field + ".specialty.stat", "no stat '%s' in balance.json" % specialty["stat"])
			elif specialty.has("stat") and not (specialty.has("name") and specialty.has("icon")):
				_fail("heroes", field + ".specialty", "a stat specialty needs a name and an icon")
			elif specialty.has("skill") and not _skills.has(specialty["skill"]):
				_fail("heroes", field + ".specialty.skill", "no skill with id '%s'" % specialty["skill"])
			elif specialty.has("spell") and not _spells.has(specialty["spell"]):
				_fail("heroes", field + ".specialty.spell", "no spell with id '%s'" % specialty["spell"])
			elif specialty.has("war_machine") and not (_data["buildings"]["war_machines"] as Array).any(
					func(machine: Dictionary) -> bool: return machine["id"] == specialty["war_machine"]):
				_fail("heroes", field + ".specialty.war_machine", "no war machine '%s' in buildings.json"
						% specialty["war_machine"])
			elif specialty.has("resource") and not specialty["resource"] in TownRules.RESOURCES:
				_fail("heroes", field + ".specialty.resource", "no resource '%s'" % specialty["resource"])
		var skills: Array = hero["starting_skills"] if hero["starting_skills"] != null else []
		for j in skills.size():
			var id: String = skills[j]["id"]
			var where := "%s.starting_skills[%d]" % [field, j]
			if not _skills.has(id):
				_fail("heroes", where + ".id", "no skill with id '%s'" % id)
			elif int(skills[j]["level"]) > int(_skills[id]["max_level"]):
				_fail("heroes", where + ".level", "%s stops at level %d" % [id, _skills[id]["max_level"]])


# Building ids are unique per Town; what they require, upgrade, house and cost
# exists, and the Town Hall's layout names real buildings.
func _check_buildings() -> void:
	var resources: Array = load(TOWN_RULES).RESOURCES
	var rows: Array = _data["buildings"]["towns"]
	_index("buildings", "towns")
	for i in rows.size():
		var town: Dictionary = rows[i]
		var field := "towns[%d]" % i
		if not _towns.has(town["id"]):
			_fail("buildings", field + ".id", "no town with id '%s'" % town["id"])
		var buildings := _index("buildings", "", town["buildings"], field + ".buildings")
		var unused := _index("buildings", "", town.get("unused", []), field + ".unused")
		for j: int in town.get("decorations", []).size():
			var comes_with: String = town["decorations"][j].get("with", "")
			if comes_with != "" and not buildings.has(comes_with):
				_fail("buildings", "%s.decorations[%d].with" % [field, j], "no building with id '%s'" % comes_with)
		for j: int in town["buildings"].size():
			var building: Dictionary = town["buildings"][j]
			var where := "%s.buildings[%d]" % [field, j]
			for required: String in building.get("requires", []):
				if not buildings.has(required):
					_fail("buildings", where + ".requires", "no building with id '%s'" % required)
			if building.has("upgrades") and not buildings.has(building["upgrades"]):
				_fail("buildings", where + ".upgrades", "no building with id '%s'" % building["upgrades"])
			if building.has("creature"):
				var creature: Variant = _creatures.get(building["creature"])
				if creature == null:
					_fail("buildings", where + ".creature", "no creature with id '%s'" % building["creature"])
				elif creature["town"] != town["id"]:
					_fail("buildings", where + ".creature", "'%s' belongs to %s"
							% [building["creature"], creature["town"]])
			for resource: String in building.get("cost", {}):
				if not resource in resources:
					_fail("buildings", "%s.cost.%s" % [where, resource], "no such resource")
		# The held-back ones are ready to be built: what they name exists too.
		for j: int in town.get("unused", []).size():
			var held: Dictionary = town["unused"][j]
			var where := "%s.unused[%d]" % [field, j]
			for required: String in held.get("requires", []):
				if not buildings.has(required) and not unused.has(required):
					_fail("buildings", where + ".requires", "no building with id '%s'" % required)
			if held.has("upgrades") and not buildings.has(held["upgrades"]) and not unused.has(held["upgrades"]):
				_fail("buildings", where + ".upgrades", "no building with id '%s'" % held["upgrades"])
			for resource: String in held.get("cost", {}):
				if not resource in resources:
					_fail("buildings", "%s.cost.%s" % [where, resource], "no such resource")
			if not held.has("cost"):
				for gives: String in load(TOWN_RULES).SPECIAL_GIVES:
					if held.has(gives):
						_fail("buildings", "%s.%s" % [where, gives], "a building that gives something needs a cost")
			if held.has("start_boost"):
				var boosts: Array = _data["map_objects"]["objects"].filter(func(place: Dictionary) -> bool:
					return place["id"] == held["start_boost"]["place"] and place.get("effect", {}).has("stat") \
							and place["effect"].has("percent"))
				if boosts.is_empty():
					_fail("buildings", where + ".start_boost.place", "no map place with a stat and percent boost: '%s'"
							% held["start_boost"]["place"])
			for list: String in ["start_effects", "siege_effects"]:
				for effect: Dictionary in held.get(list, []):
					if not _data["balance"]["stats"]["base"].has(effect["stat"]):
						_fail("buildings", "%s.%s" % [where, list], "no stat '%s'" % effect["stat"])
		var hall: Array = town.get("hall", [])
		for row in hall.size():
			for id: String in hall[row]:
				if not buildings.has(id) and not unused.has(id):
					_fail("buildings", "%s.hall[%d]" % [field, row], "no building with id '%s'" % id)


# The creatures, stats and resources balance.json names exist.
func _check_balance() -> void:
	var balance: Dictionary = _data["balance"]
	var stats: Dictionary = balance["stats"]["base"]
	var primary: Dictionary = balance["stats"]["primary_skills"]
	for creature: String in balance["spawner"].get("rare_creatures", {}).get("ids", []):
		if not _creatures.has(creature):
			_fail("balance", "spawner.rare_creatures.ids", "no creature with id '%s'" % creature)
	var terrains: Array = balance.get("map", {}).get("terrains", [])
	var by_terrain: Dictionary = balance["spawner"].get("terrain_creatures", {})
	for terrain: String in by_terrain:
		if not terrain in terrains:
			_fail("balance", "spawner.terrain_creatures", "no terrain '%s' in map.terrains" % terrain)
		for creature: String in by_terrain[terrain]:
			if not _creatures.has(creature):
				_fail("balance", "spawner.terrain_creatures.%s" % terrain, "no creature with id '%s'" % creature)
	for skill: String in primary:
		for i: int in primary[skill].size():
			if not stats.has(primary[skill][i]["stat"]):
				_fail("balance", "stats.primary_skills.%s[%d].stat" % [skill, i],
						"no stat '%s' in stats.base" % primary[skill][i]["stat"])
	for stat: String in balance["stats"].get("limits", {}):
		if not stats.has(stat):
			_fail("balance", "stats.limits.%s" % stat, "no stat '%s' in stats.base" % stat)
	var dummy: String = balance["dummy"]["creature"]
	if not _creatures.has(dummy):
		_fail("balance", "dummy.creature", "no creature with id '%s'" % dummy)
	var resources: Array = load(TOWN_RULES).RESOURCES
	for table: String in ["weights", "amounts"]:
		for resource: String in balance["resources"][table]:
			if not resource in resources:
				_fail("balance", "resources.%s.%s" % [table, resource], "no such resource")


# Each id once.
func _art(id: String, file: String, field: String) -> void:
	if _seen_art.has(id):
		return
	_seen_art[id] = true
	assets_checked += 1
	asset_ids.append(id)
	var art := AssetDB.inspect_art(id)
	for problem: String in art["problems"]:
		_fail(file, field, "asset '%s': %s" % [id, problem])
	if not art["found"]:
		assets_without_art.append(id)


# Records an error as "<file>: <field>: <message>".
func _fail(file: String, field: String, message: String) -> void:
	var path := _dir.path_join(file + ".json").trim_prefix("res://")
	errors.append("%s: %s: %s" % [path, field, message])
