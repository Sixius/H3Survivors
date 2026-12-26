class_name HeroData
extends RefCounted
## Reads heroes.json afresh each time, so edits apply to the next run.

const PATH := "res://data/heroes.json"


## The Heroes in the game: those marked unused are left out.
static func all() -> Array:
	return _entries().filter(func(hero: Dictionary) -> bool: return hero.get("status") == "enabled")


## The Hero's entry, an unused one too, or {} after an error.
static func find(hero_id: String) -> Dictionary:
	for hero: Dictionary in _entries():
		if hero.get("id") == hero_id:
			return hero
	push_error("%s: no hero with id '%s'" % [PATH, hero_id])
	return {}


## Whether the Hero can be picked: chosen as the first game's Hero, or freed
## from a Prison.
static func is_unlocked(hero: Dictionary) -> bool:
	return hero.get("id") in SaveData.heroes_freed()


## The Heroes that can be picked now.
static func unlocked() -> Array:
	return all().filter(is_unlocked)


## The Heroes a save from before the starting choice could pick: those not
## marked locked in heroes.json.
static func first_free() -> Array:
	var free := all().filter(func(hero: Dictionary) -> bool: return hero.get("locked", false) != true)
	return free.map(func(hero: Dictionary) -> String: return hero["id"])


## The Towns a first game can start in, in towns.json's order: those
## town_unlocks.json marks unlockable that have a Hero in the game. The others
## are unlocked later.
static func starting_towns() -> Array:
	var open: Array = []
	for hero: Dictionary in all():
		if not hero["town"] in open:
			open.append(hero["town"])
	var flagged := TownUnlocks.unlockable()
	return ContentFilter.towns().map(func(town: Dictionary) -> String: return town["id"]).filter(
			func(id: String) -> bool: return id in open and id in flagged)


## Whether the Town has been unlocked, so its Heroes can be picked.
static func is_town_unlocked(town_id: String) -> bool:
	return town_id in SaveData.towns_unlocked()


## Whether an unlocked Hero of the Town belongs to another now (the Ultimate Town
## Portal): without a Hero left, it is no new Town whose first one is picked.
static func was_left(town_id: String) -> bool:
	return unlocked().any(func(hero: Dictionary) -> bool: return hero["town"] != town_id and home_town(hero) == town_id)


## The Town's Heroes still locked: what a Prison can free.
static func locked_of_town(town_id: String) -> Array:
	return all().filter(func(hero: Dictionary) -> bool: return hero["town"] == town_id and not is_unlocked(hero))


## The Town a Hero came from (heroes.json), wherever they belong now.
static func home_town(hero: Dictionary) -> String:
	return String(hero.get("home_town", hero.get("town", "")))


## A Hero's class and Town, a line each: "Necromancer of Necropolis", and for a
## Hero who went to another Town by Town Portal, where they belong now.
static func belonging(hero: Dictionary) -> Array:
	var home := home_town(hero)
	var lines: Array = ["%s of %s" % [String(hero["class"]).capitalize(), ArtifactManager.town_name(home)]]
	if hero["town"] != home:
		lines.append(UIText.t("Belongs to %s now") % ArtifactManager.town_name(hero["town"]))
	return lines


# heroes.json's entries. A Hero moved by the Ultimate Town Portal belongs to the
# Town they rode to: "town" is that Town, and "home_town" the one they came from.
static func _entries() -> Array:
	var heroes: Variant = JsonFile.load_field(PATH, "heroes")
	if not heroes is Array:
		return []
	var result: Array = []
	for hero: Dictionary in heroes:
		var moved := SaveData.hero_town(String(hero.get("id", "")))
		if moved.is_empty() or moved == hero.get("town"):
			result.append(hero)
			continue
		var entry := hero.duplicate()
		entry["home_town"] = hero.get("town", "")
		entry["town"] = moved
		result.append(entry)
	return result
