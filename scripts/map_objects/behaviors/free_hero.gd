extends MapObjectBehavior
## The Prison: frees one, two or three of the Hero's Town's locked Heroes for
## later runs (the jingle rolled says how many; fewer when fewer are locked),
## with the "faces behind bars" show (ui/prison_show.gd). Only laid while that
## Town has a locked Hero. The first Hero freed is of the Town's other class
## than the playing Hero's, when one is locked. The Heroes and the jingle are rolled before the show
## starts, and the Heroes are saved at once, so leaving mid-show keeps them.


static func problems(effect: Dictionary) -> PackedStringArray:
	var result := PackedStringArray()
	for field: String in ["text", "jingles", "line"]:
		if not effect.has(field):
			result.append("needs '%s'" % field)
	return result


func can_appear(_entry: Dictionary) -> bool:
	return manager.hero != null and not _locked().is_empty()


# Frees the Heroes the rolled jingle gives (saved at once) and asks for the
# Prison's show.
func visit(site: MapSite) -> Dictionary:
	var effect: Dictionary = site.entry["effect"]
	var locked := _locked()
	site.use_up()
	if locked.is_empty():
		return {}
	var jingle: Dictionary = pick_jingle(effect["jingles"], manager.roll(site.number, "jingle"))
	var heroes: Array[Dictionary] = []
	for i in mini(int(jingle["heroes"]), locked.size()):
		var key := "hero" if i == 0 else "hero_%d" % (i + 1)
		# The first is of the Town's other class than the playing Hero's while
		# one is locked (nothing says so).
		var pool := locked
		if i == 0:
			var other := locked.filter(func(entry: Dictionary) -> bool:
				return entry.get("class", "") != manager.hero.hero_class)
			if not other.is_empty():
				pool = other
		var hero: Dictionary = pool[mini(int(manager.roll(site.number, key) * pool.size()), pool.size() - 1)]
		locked.erase(hero)
		SaveData.free_hero(hero["id"])
		heroes.append({"id": hero["id"], "name": hero["name"],
				"line": effect.get("lines", {}).get(hero["id"], effect["line"])})
	var request := message(site, effect["text"], "hero/%s/portrait" % heroes[0]["id"], PrisonShow.title_of(heroes))
	request["show"] = "prison"
	request["heroes"] = heroes
	request["music"] = jingle["music"]
	request["flash"] = jingle["show"]
	return request


# The Town's locked Heroes, never the one playing (locked when a run is started
# without the menus, as by tests and autoplay).
func _locked() -> Array:
	return HeroData.locked_of_town(manager.hero.town).filter(func(hero: Dictionary) -> bool:
		return hero["id"] != manager.hero.hero_id)


## The jingle at a roll from 0 up to 1, in proportion to the weights.
static func pick_jingle(jingles: Array, at: float) -> Dictionary:
	return jingles[MapObjectManager._pick(jingles.map(func(jingle: Dictionary) -> float: return jingle["weight"]), at)]
