class_name Necromancy
extends Node
## Necromancy: as in HoMM3, the slain rise as Skeletons. Each living creature
## defeated adds its HoMM3 Hit Points x raise_percent / a Skeleton's Hit Points,
## times skills.necromancy.scale (by design: the plain formula would swamp the
## army). At the end of each Day the whole creatures owed rise and join the
## Hero's tier of that creature; the rest waits for the next Day. The undead and
## the non-living leave nothing to raise. Each such creature also heals the Hero
## at once: its HoMM3 Hit Points x raise_percent x skills.necromancy.heal_scale.

const BALANCE_PATH := "res://data/balance.json"
const SOUND := "sfx/necromancy"
## The healing's source, for Hero.heal.
const HEAL_SOURCE := "necromancy"

## Creatures raised this run, for the end screen.
var raised_total := 0
## Shows a message, such as Run.announce.
var announce: Callable = func(_text: String) -> void: pass

var _hero: Hero
var _allies: AllyManager
var _rules: Dictionary = {}
## Creature id -> its HoMM3 entry.
var _entries: Dictionary = {}
## Creatures owed, parts included.
var _owed := 0.0


## Starts a run with nothing raised or owed.
func setup(hero: Hero, allies: AllyManager) -> void:
	_hero = hero
	_allies = allies
	raised_total = 0
	_owed = 0.0
	_entries.clear()
	for entry: Dictionary in ContentFilter.all_creatures():
		_entries[entry["id"]] = entry
	var rules: Variant = JsonFile.load_field(BALANCE_PATH, "skills")
	_rules = rules["necromancy"] if rules is Dictionary else {}
	if not Events.day_started.is_connected(_on_day_started):
		Events.day_started.connect(_on_day_started)


## The creature that rises: the raised kind, or its upgrade when that stands in
## the Hero's army. {} when the Hero's Town has no such tier (another Town's
## Hero who learned Necromancy).
func raised_creature() -> Dictionary:
	var base: Dictionary = _entries.get(_rules.get("raises", ""), {})
	if base.is_empty():
		return {}
	var tier := int(base["level"])
	var present := _allies.in_tier(tier)
	if present != null and int(present.raw["level"]) == tier and present.raw["town"] == base["town"]:
		return present.raw
	if _hero.town != base["town"]:
		return {}
	return base


## What one defeated creature adds to the creatures owed.
func owed_for(creature_id: String, flags: Array) -> float:
	var percent := power()
	var entry: Dictionary = _entries.get(creature_id, {})
	var raised := raised_creature()
	if percent <= 0.0 or entry.is_empty() or raised.is_empty() \
			or "undead" in flags or "non_living" in flags:
		return 0.0
	return float(entry["hp"]) * percent * float(_rules["scale"]) / maxf(float(raised["hp"]), 1.0)


## The raising power: raise_percent, but only with the skill, so artifacts add
## to Necromancy and never give it.
func power() -> float:
	if _hero == null or _hero.skills.level("necromancy") <= 0:
		return 0.0
	return _hero.stats.get_stat("raise_percent")


## What one defeated creature heals the Hero: 0 for the undead and the
## non-living, and without the skill.
func heal_for(creature_id: String, flags: Array) -> float:
	var percent := power()
	var entry: Dictionary = _entries.get(creature_id, {})
	if percent <= 0.0 or entry.is_empty() or "undead" in flags or "non_living" in flags:
		return 0.0
	return float(entry["hp"]) * percent * float(_rules.get("heal_scale", 0.0))


## HoMM3 Hit Points of living creatures defeated per Hit Point healed, at the
## power now; 0 without the skill.
func hp_per_healed() -> float:
	var share := power() * float(_rules.get("heal_scale", 0.0))
	return 1.0 / share if share > 0.0 else 0.0


## Connect to each creature's died signal.
func on_creature_died(creature: Creature) -> void:
	_owed += owed_for(creature.creature_id, creature.flags)
	var heal := heal_for(creature.creature_id, creature.flags)
	if heal > 0.0 and _hero.is_alive():
		_hero.heal(heal, HEAL_SOURCE)


## Creatures owed so far, parts included.
func owed() -> float:
	return _owed


## Adds creatures owed (debug and tests).
func add_owed(amount: float) -> void:
	_owed += amount


## The lines for the army slot's card, or "" without Necromancy.
func tally_text() -> String:
	if power() <= 0.0:
		return ""
	var lines := [UIText.t("Raised this run: %d.") % raised_total]
	var per := hp_per_raised()
	if per > 0.0:
		var name: String = raised_creature()["name"]
		lines.append(UIText.t("1 %s for every %s Hit Points defeated.") % [name, _grouped(roundi(per))])
		lines.append(UIText.t("Next %s: %d%% there, rises at the end of the Day.") % [name, floori(fmod(_owed, 1.0) * 100.0)])
	var per_heal := hp_per_healed()
	if per_heal > 0.0:
		lines.append(UIText.t("Heals you 1 Hit Point for every %s Hit Points defeated.") % _grouped(roundi(per_heal)))
	return "\n".join(lines)


## HoMM3 Hit Points of living creatures defeated per creature raised, at the
## power now; 0 when none can rise.
func hp_per_raised() -> float:
	var raised := raised_creature()
	var share := power() * float(_rules.get("scale", 0.0))
	if raised.is_empty() or share <= 0.0:
		return 0.0
	return maxf(float(raised["hp"]), 1.0) / share


# 1200 -> "1,200".
static func _grouped(value: int) -> String:
	var text := str(value)
	var i := text.length() - 3
	while i > 0:
		text = text.insert(i, ",")
		i -= 3
	return text


## Raises the whole creatures owed now. Returns how many rose.
func raise() -> int:
	var count := floori(_owed + 0.0001)
	var raised := raised_creature()
	if count <= 0 or raised.is_empty():
		return 0
	var tier := int(raised["level"])
	if _allies.in_tier(tier) == null and not _allies.add(raised["id"]).is_empty():
		return 0
	_owed -= count
	_allies.add_creatures(tier, count)
	raised_total += count
	AudioDB.play_sfx(SOUND)
	announce.call(UIText.t("%d %s rise from the fallen") % [count,
			_allies.in_tier(tier).raw["name"] + ("s" if count != 1 else "")])
	return count


# At each Day's start, those owed rise.
func _on_day_started(_day: int) -> void:
	if _hero != null and _hero.is_alive():
		raise()
