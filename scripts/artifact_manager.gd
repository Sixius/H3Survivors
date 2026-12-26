class_name ArtifactManager
extends RefCounted
## What the Hero wears during a run. Each artifact adds to the primary skills,
## to other stats (its effects), or gives resources each Day. One found in a run
## goes on only into an empty slot, else into the backpack. Copies never stack: one of each can be worn.
## As in HoMM3 and VCMI, a worn combination artifact locks the slots of its other
## parts. The Artifacts screen changes them between runs; the Hero screen only
## shows them during one. The run starts in the preset chosen in the Artifacts screen. Each Town keeps
## its own collection and presets: only its Heroes find and wear them. Data is in
## artifacts.json; only artifacts whose status is "working" can be found, less
## those switched off (not_offered).
## Ultimate's forged items (ArtifactForge: Twinfacts, Quarterfacts) are worn like
## any other and give what each of their parts gives. One rule limits them
## each artifact is worn only once in all, whether plain, in
## a combination artifact or in a forged item (members, clashes).

const PATH := "res://data/artifacts.json"
const SOURCE := "artifacts"
const WORKING := "working"

var _stats: StatBlock
var _worn: Array[String] = []
## Found in this run but not worn, in the order found. Kept in the collection.
var _backpack: Array[String] = []
## Artifacts rolled for so far in this run.
var _found := 0
## Ids chosen by pick() in this run, taken or still lying on the map.
var _picked: Dictionary = {}


## What the player is told of artifacts found together (their ids), a line for
## those put on and one for the rest, which names the Town's collection once.
static func found_lines(put_on_ids: Array, stored: Array, town_id: String) -> PackedStringArray:
	var lines := PackedStringArray()
	if not put_on_ids.is_empty():
		lines.append(UIText.t("You found the %s") % _listed(put_on_ids))
	if not stored.is_empty():
		var words := UIText.t("You found the %s. It goes to the %s collection") if stored.size() == 1 \
				else UIText.t("You found the %s. They go to the %s collection")
		lines.append(words % [_listed(stored), town_name(town_id)])
	return lines


# Their names after a "the": "Centaur's Axe, the Clover of Fortune and the Armor of Wonder".
static func _listed(artifact_ids: Array) -> String:
	var names := artifact_ids.map(func(id: String) -> String: return String(find(id)["name"]))
	var last: String = names.pop_back()
	return last if names.is_empty() else UIText.t("%s and the %s") % [", the ".join(names), last]


## Every artifact in artifacts.json, working or not (forged items aren't there).
static func all() -> Array:
	var artifacts: Variant = JsonFile.cached_field(PATH, "artifacts")
	return artifacts if artifacts is Array else []


## The artifact's entry, or {} when there is no such id.
static func find(artifact_id: String) -> Dictionary:
	if ArtifactForge.is_forged(artifact_id):
		return ArtifactForge.entry(artifact_id)
	for artifact: Dictionary in all():
		if artifact["id"] == artifact_id:
			return artifact
	return {}


## The Town's name, for saying whose collection it is.
static func town_name(town_id: String) -> String:
	for town: Dictionary in ContentFilter.towns():
		if town["id"] == town_id and town.get("name") != null:
			return town["name"]
	return town_id.capitalize()


## Whether its effect is built, so it can be found and worn.
static func is_working(artifact_id: String) -> bool:
	return find(artifact_id).get("status", "") == WORKING


## Whether the game may bring it by itself: found in a run or forged from its
## parts. Not one switched off (not_offered); copies already owned still work.
static func is_offered(artifact: Dictionary) -> bool:
	return not artifact.get("not_offered", false)


## How many of the slot can be worn.
static func room(slot: String) -> int:
	var slots: Variant = JsonFile.cached_field(PATH, "slots")
	return int(slots.get(slot, 0)) if slots is Dictionary else 0


## The artifact and, for a combination artifact, its parts (theirs too): every
## entry whose bonuses, effects, growth and income it gives.
static func contents(artifact_id: String) -> Array[Dictionary]:
	var data := find(artifact_id)
	var result: Array[Dictionary] = []
	if data.is_empty():
		return result
	result.append(data)
	for part: String in data.get("parts", []) + data.get("forged", []):
		result.append_array(contents(part))
	return result


## The plain artifacts an artifact is or holds: itself, a combination artifact's
## parts (theirs too), or a forged item's.
static func members(artifact_id: String) -> Array[String]:
	var data := find(artifact_id)
	var inside: Array = data.get("parts", []) + data.get("forged", [])
	var result: Array[String] = []
	if inside.is_empty():
		result.append(artifact_id)
	for part: String in inside:
		result.append_array(members(part))
	return result


## Whether two artifacts hold a plain artifact in common, so they can't be worn
## together: each artifact is worn only once in all.
static func clashes(artifact_id: String, other_id: String) -> bool:
	var theirs := members(other_id)
	return members(artifact_id).any(func(id: String) -> bool: return id in theirs)


## Whether every part of a combination artifact is in owned (id -> copies).
static func can_forge(artifact_id: String, owned: Dictionary) -> bool:
	var data := find(artifact_id)
	var parts: Array = data.get("parts", [])
	return not parts.is_empty() and is_working(artifact_id) and is_offered(data) \
			and parts.all(func(part: String) -> bool: return int(owned.get(part, 0)) > 0)


## The slots a worn combination artifact locks, as in HoMM3 and VCMI: one of
## each part's slot, less the one it is worn in itself. Empty for the rest.
static func locks(artifact_id: String) -> Array[String]:
	var data := find(artifact_id)
	var result: Array[String] = []
	for part: String in data.get("parts", []):
		result.append(String(find(part).get("slot", "")))
	result.erase(String(data.get("slot", "")))
	return result


## Every slot the artifact takes when worn: its own, then those it locks.
static func needs(artifact_id: String) -> Array[String]:
	var result: Array[String] = [String(find(artifact_id).get("slot", ""))]
	result.append_array(locks(artifact_id))
	return result


## How many of the slot the worn artifacts take, locks included.
static func used(worn: Array, slot: String) -> int:
	var count := 0
	for id: String in worn:
		count += needs(id).count(slot)
	return count


## Which box of each slot shows what, for drawing the figure: the worn ones
## first, in the order put on, then the slots locked by combination artifacts.
## Each is {id, slot, index (the box within the slot), lock (true for a slot
## the artifact id locks)}. Those beyond a slot's boxes are left out.
static func layout(worn: Array) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var taken := {}
	for lock: bool in [false, true]:
		for id: String in worn:
			var slots: Array[String] = [String(find(id).get("slot", ""))]
			if lock:
				slots = locks(id)
			for slot in slots:
				var index := int(taken.get(slot, 0))
				if index >= room(slot):
					continue
				taken[slot] = index + 1
				result.append({"id": id, "slot": slot, "index": index, "lock": lock})
	return result


## worn with the artifact put on: those holding an artifact it holds too come
## off, and where a slot it needs is full, the first put on of those taking that
## slot comes off. Unchanged when it is worn already, or can't be.
static func put_on(worn: Array, artifact_id: String) -> Array:
	var result := worn.duplicate()
	if artifact_id in result or not is_working(artifact_id):
		return result
	result = result.filter(func(id: String) -> bool: return not clashes(id, artifact_id))
	result.append(artifact_id)
	for slot in needs(artifact_id):
		while used(result, slot) > room(slot):
			var taking := result.filter(func(id: String) -> bool: return id != artifact_id and slot in needs(id))
			if taking.is_empty():
				result.erase(artifact_id)
				return result
			result.erase(taking[0])
	return result


## Goes up each time what is worn changes, so others can tell without looking through it.
var revision := 0


## Starts a run with nothing worn or carried, on the Hero's StatBlock.
func setup(stats: StatBlock) -> void:
	_stats = stats
	_worn.clear()
	_backpack.clear()
	_found = 0
	_picked = {}
	_apply()


## Ids of those found in this run and not worn, in the order found.
func backpack() -> Array[String]:
	return _backpack.duplicate()


## Worn artifacts' ids, in the order they were put on.
func ids() -> Array[String]:
	return _worn.duplicate()


## The plain artifacts the Hero has with them, worn or in the backpack, those
## inside a combination artifact or a forged item too.
func held() -> Array[String]:
	var result: Array[String] = []
	for id: String in _worn + _backpack:
		result.append_array(members(id))
	return result


## Puts on a preset's artifacts, after what is worn. Ones that aren't working,
## or don't fit, are left off.
func wear(artifact_ids: Array) -> void:
	var worn: Array = _worn.duplicate()
	for id: String in artifact_ids:
		worn = put_on(worn, id)
	_worn.assign(worn)
	_apply()


## Whether it would be worn: every slot it needs has room, or its slot holds
## something cheaper (not one locked by a combination artifact).
func wants(artifact_id: String) -> bool:
	if not is_working(artifact_id) or artifact_id in _worn or _clashes_with_worn(artifact_id):
		return false
	if has_room(artifact_id):
		return true
	var there := _in_slot(find(artifact_id)["slot"])
	return locks(artifact_id).is_empty() and not there.is_empty() and _cost(there[0]) < _cost(artifact_id)


## Whether every slot it needs has room for it, so a found one is put on.
func has_room(artifact_id: String) -> bool:
	if not is_working(artifact_id) or artifact_id in _worn or _clashes_with_worn(artifact_id):
		return false
	var worn: Array = _worn.duplicate()
	worn.append(artifact_id)
	return needs(artifact_id).all(func(slot: String) -> bool: return used(worn, slot) <= room(slot))


## Puts it on, taking off the cheapest in a full slot. False if not wanted.
func equip(artifact_id: String) -> bool:
	if not wants(artifact_id):
		return false
	if not has_room(artifact_id):
		_worn.erase(_in_slot(find(artifact_id)["slot"])[0])
	_worn.append(artifact_id)
	_apply()
	return true


## Takes a worn one off into the backpack.
func take_off(artifact_id: String) -> bool:
	if not artifact_id in _worn:
		return false
	_worn.erase(artifact_id)
	_backpack.append(artifact_id)
	_apply()
	return true


## Finds a working artifact of the class, chosen by the run's seed, and puts it
## on if its slot has room, else in the backpack. Returns its id, or "" when the
## class has none.
func find_one(artifact_class: String) -> String:
	var id := pick(artifact_class)
	if id != "":
		take(id)
	return id


## Chooses a working artifact of the class by the run's seed, without taking
## it yet, leaving out the ids in leave_out. One not worn, carried or chosen
## before in this run comes first (a part inside a combination artifact counts
## as carried); a repeat only once the class has no other.
## "" when the class has none. Combination artifacts are never found: they are
## only forged from their parts. One with a found_in comes
## only from that map place: place is the id of the one giving it, if any.
func pick(artifact_class: String, leave_out: Array = [], place := "") -> String:
	var choices := all().filter(func(a: Dictionary) -> bool:
		return a["class"] == artifact_class and a.get("status", "") == WORKING and not a["id"] in leave_out \
				and is_offered(a) and a.get("parts", []).is_empty() and a.get("found_in", place) == place)
	var number := _found
	_found += 1
	if choices.is_empty():
		return ""
	var with_hero := held()
	var fresh := choices.filter(func(a: Dictionary) -> bool:
		return not (_picked.has(a["id"]) or a["id"] in with_hero))
	if not fresh.is_empty():
		choices = fresh
	var id: String = choices[posmod(hash([Rng.current_seed, "artifact", number]), choices.size())]["id"]
	_picked[id] = true
	return id


## Takes a found artifact: on into an empty slot, else in the backpack.
func take(artifact_id: String) -> void:
	if not (has_room(artifact_id) and equip(artifact_id)):
		_backpack.append(artifact_id)


## The classes of the artifacts the Artifact hunt's dig spawns (hunt_find in
## artifacts.json): min to max of them and one more for each plus_every tiers of
## Impossible+, the first of a rare class, the rest by the class weights. From the run's seed; Rng's sequence is left alone.
static func hunt_classes(run_seed: int) -> Array[String]:
	var rules: Variant = JsonFile.cached_field(PATH, "hunt_find")
	var result: Array[String] = []
	if not rules is Dictionary:
		return result
	var low := int(rules["min"])
	var count := low + posmod(hash([run_seed, "hunt", "count"]), maxi(int(rules["max"]) - low + 1, 1))
	var plus_every := int(rules.get("plus_every", 0))
	if plus_every > 0:
		count += floori(float(Settings.plus_tier()) / plus_every)
	var rare: Array = rules["rare"]
	result.append(rare[posmod(hash([run_seed, "hunt", "rare"]), rare.size())])
	var weights: Dictionary = rules["weights"]
	var total := 0.0
	for weight: Variant in weights.values():
		total += float(weight)
	for i in range(1, count):
		var roll := posmod(hash([run_seed, "hunt", i]), 1000000) / 1000000.0 * total
		var chosen: String = weights.keys()[0]
		for artifact_class: String in weights:
			roll -= float(weights[artifact_class])
			if roll < 0.0:
				chosen = artifact_class
				break
		result.append(chosen)
	return result


## What the worn artifacts give each Day ("income_per_day") or each Week
## ("income_per_week"), by resource.
func income(field := "income_per_day") -> Dictionary:
	var total := {}
	for data in _worn_contents():
		var gives: Dictionary = data.get(field, {})
		for resource: String in gives:
			total[resource] = int(total.get(resource, 0)) + int(gives[resource])
	return total


## A tier's weekly growth with the worn artifacts: Legion pieces add creatures,
## the Statue of Legion a share.
func growth(tier: int, weekly: float) -> float:
	var added := 0.0
	var percent := 0.0
	for data in _worn_contents():
		added += float(data.get("growth", {}).get(str(tier), 0))
		percent += float(data.get("growth_percent", 0))
	return weekly * (1.0 + percent / 100.0) + added


## What the worn Tomes cast (artifacts.json casts), an entry each:
## {school, every_days, linger}.
func casts() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for data in _worn_contents():
		if data.has("casts"):
			result.append(data["casts"])
	return result


## The spells the worn artifacts cast for the Hero (casts_spells: Titan's
## Thunder's Titan's Lightning Bolt, Ironfist of the Ogre's four), each with the
## level it is cast at (casts_level, Basic without one; the highest when two give it).
func cast_spells() -> Dictionary[String, int]:
	var result: Dictionary[String, int] = {}
	for data in _worn_contents():
		for spell: String in data.get("casts_spells", []):
			result[spell] = maxi(int(result.get(spell, 0)), int(data.get("casts_level", 1)))
	return result


## Whether a worn artifact has the special, e.g. "full_mana_each_day".
func has_special(special: String) -> bool:
	return _worn_contents().any(func(data: Dictionary) -> bool: return special in data.get("specials", []))


# Whether something worn already holds a plain artifact this one holds.
func _clashes_with_worn(artifact_id: String) -> bool:
	return _worn.any(func(id: String) -> bool: return clashes(id, artifact_id))


# Every entry that gives something: the worn artifacts and all their parts.
func _worn_contents() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for id in _worn:
		result.append_array(contents(id))
	return result


# Cheapest first.
func _in_slot(slot: String) -> Array:
	var result := _worn.filter(func(id: String) -> bool: return find(id)["slot"] == slot)
	result.sort_custom(func(a: String, b: String) -> bool: return _cost(a) < _cost(b))
	return result


# The artifact's Gold value, 0 when it has none; the cheapest gives way first.
func _cost(artifact_id: String) -> int:
	var cost: Variant = find(artifact_id).get("cost")
	return int(cost) if cost != null else 0


# Puts what the worn artifacts give on the StatBlock again: primary skill
# points as one bonus, other effects as modifiers.
func _apply() -> void:
	var total := {}
	revision += 1
	_stats.remove_modifiers(SOURCE)
	for data in _worn_contents():
		var bonuses: Dictionary = data.get("bonuses", {})
		for skill: String in bonuses:
			total[skill] = total.get(skill, 0) + int(bonuses[skill])
		for effect: Dictionary in data.get("effects", []):
			_stats.add_modifier(SOURCE, effect["stat"], effect["kind"], effect["value"],
					effect.get("filter", {}))
	_stats.set_primary_bonus(total)
