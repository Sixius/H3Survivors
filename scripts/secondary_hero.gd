class_name SecondaryHero
extends RefCounted
## Ultimate Heroes (docs/ULTIMATE-PLAN.md): once unlocked, New Game may pair the
## Hero with a Secondary Hero of the other kind (a Might Hero with a Magic one)
## from the same Town. The run gets both Heroes' primary skills, starting skills,
## spells and specialties.

## Ultimate's unlock (data/ultimate.json).
const UNLOCK := "heroes"

## The Secondary Hero the next run starts with in place of the one chosen for
## its Hero: an id, "" for none; null to take the chosen one. Set by New Game's
## random Hero and by a restart, taken (and cleared) by the run.
static var next_run: Variant = null


## Whether Ultimate Heroes is unlocked.
static func is_open() -> bool:
	return Ultimate.is_unlocked(UNLOCK)


## "might" or "magic": what the Hero's class is in their home Town
## (towns.json's hero_classes), or "" when it is neither.
static func kind_of(hero: Dictionary) -> String:
	var home := HeroData.home_town(hero)
	for town: Dictionary in ContentFilter.towns():
		if town["id"] != home:
			continue
		for kind: String in ["might", "magic"]:
			var title: Variant = town["hero_classes"].get(kind)
			if title is String and title.to_lower().replace(" ", "_") == hero.get("class", ""):
				return kind
	return ""


## The Heroes who may join the Hero: unlocked, of the Hero's Town, and of the
## other kind. Never the same class.
static func choices(hero: Dictionary) -> Array:
	var kind := kind_of(hero)
	if kind.is_empty():
		return []
	return HeroData.unlocked().filter(func(other: Dictionary) -> bool:
		var other_kind := kind_of(other)
		return other["town"] == hero["town"] and not other_kind.is_empty() and other_kind != kind)


## The Secondary Hero chosen for this Hero on New Game, when Ultimate Heroes is
## unlocked and they may still join; else {}.
static func chosen(hero_id: String) -> Dictionary:
	if not is_open():
		return {}
	var id := SaveData.secondary_hero(hero_id)
	if id.is_empty():
		return {}
	var hero := HeroData.find(hero_id)
	for other: Dictionary in choices(hero):
		if other["id"] == id:
			return other
	return {}


## The Secondary Hero for a run of this Hero: next_run if set (cleared now),
## else the one chosen on New Game.
static func for_run(hero_id: String) -> Dictionary:
	var given: Variant = next_run
	next_run = null
	if given == null:
		return chosen(hero_id)
	if not is_open() or String(given).is_empty():
		return {}
	for other: Dictionary in choices(HeroData.find(hero_id)):
		if other["id"] == given:
			return other
	return {}


## One of the Heroes who may join this Hero, drawn with Rng; "" with none.
static func draw(hero_id: String) -> String:
	var found := choices(HeroData.find(hero_id))
	return "" if found.is_empty() else String(found[Rng.randi_range(0, found.size() - 1)]["id"])


## Whether the last run kept in the Recent Runs had a Secondary Hero.
static func last_run_had_one() -> bool:
	var runs := SaveData.recent_runs()
	return not runs.is_empty() and not String(runs[0].get("secondary_hero", "")).is_empty()


## What the two Heroes bring together: primary_skills added up; starting_skills
## [{id, level}], a skill both have one level higher than the better of the two
## (up to the highest level open, Ultimate once Ultimate Skills is unlocked);
## spells, each once; specialties, the Hero's first.
static func combined(hero: Dictionary, secondary: Dictionary) -> Dictionary:
	var primary: Dictionary = (hero.get("primary_skills", {}) as Dictionary).duplicate()
	if not secondary.is_empty():
		var more: Dictionary = secondary.get("primary_skills", {})
		for skill: String in more:
			primary[skill] = int(primary.get(skill, 0)) + int(more[skill])
	var levels: Dictionary = {}
	var order: Array = []
	for entry: Dictionary in _starting_skills(hero):
		levels[entry["id"]] = int(entry["level"])
		order.append(entry["id"])
	for entry: Dictionary in _starting_skills(secondary):
		var id: String = entry["id"]
		if levels.has(id):
			var top := SkillManager.top_level(SkillManager.find(id))
			levels[id] = mini(maxi(levels[id], int(entry["level"])) + 1, maxi(top, levels[id]))
		else:
			levels[id] = int(entry["level"])
			order.append(id)
	var spells: Array = []
	for entry: Dictionary in [hero, secondary]:
		var spell: Variant = entry.get("starting_spell")
		if spell is String and not spell in spells:
			spells.append(spell)
	var specialties: Array = []
	for entry: Dictionary in [hero, secondary]:
		if entry.get("specialty") is Dictionary:
			specialties.append(entry["specialty"])
	# A war machine specialty (Torosar's Ballista) brings its skill too.
	for entry: Dictionary in specialties:
		var skill := String(WarMachines.find(entry.get("war_machine", "")).get("skill", ""))
		if not skill.is_empty() and not levels.has(skill):
			levels[skill] = 1
			order.append(skill)
	return {"primary_skills": primary,
			"starting_skills": order.map(func(id: String) -> Dictionary: return {"id": id, "level": levels[id]}),
			"spells": spells, "specialties": specialties}


# heroes.json's starting_skills, or [] when a Hero (or no Hero, {}) has none.
static func _starting_skills(hero: Dictionary) -> Array:
	var skills: Variant = hero.get("starting_skills")
	return skills if skills is Array else []
