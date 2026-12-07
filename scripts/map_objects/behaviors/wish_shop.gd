extends MapObjectBehavior
## A place that becomes the shop the Hero wishes for: the Market of Wishes (the art of HoMM3's cut Market of Time). It appears only once
## the Ultimate unlock "market" is open (8 Grail buildings).
## Its window offers "wishes", each {name, icon, description, becomes}: becomes
## is another entry's id, which the place turns into for the rest of the run,
## opening at once, or a list of ids ("id" names that wish): the place becomes
## the first and the rest stand around the Hero, around_tiles away (the Shrines
## of Magic, one of each). The places only wished for (the Cartographer,
## Pandora's Box, Black Market, Forest of Knowledge, Trading Post, Freelancer's
## Guild, Weaponsmith) have a count of 0. The place keeps its own ground (size,
## reach) and takes the new one's picture, name and doings; a University drawn
## here holds its own skills. Declining leaves it for later.
## Each wish is granted once a run (the manager's wishes_granted).
## "return_days" after a wish a new Market of Wishes stands elsewhere on the
## map (owner: a Week), while wishes are left.


## The Ultimate unlock that brings it (data/ultimate.json).
const UNLOCK := "market"
## Wishes a row in its window.
const PER_ROW := 5


static func problems(effect: Dictionary) -> PackedStringArray:
	var result := PackedStringArray()
	for field: String in ["text", "wishes", "empty_text"]:
		if not effect.has(field):
			result.append("needs '%s'" % field)
	for wish: Dictionary in effect.get("wishes", []):
		for field: String in ["name", "icon", "becomes"]:
			if not wish.has(field):
				result.append(UIText.t("wishes: each needs '%s'") % field)
		var becomes: Variant = wish.get("becomes", "")
		if becomes is Array:
			if not wish.has("id"):
				result.append(UIText.t("wishes: one that becomes several needs 'id'"))
			if not effect.has("around_tiles"):
				result.append(UIText.t("needs 'around_tiles' for a wish of several"))
			for id: Variant in becomes:
				if MapObjectManager.find(String(id)).is_empty():
					result.append(UIText.t("wishes: no place '%s'") % id)
		elif MapObjectManager.find(String(becomes)).is_empty():
			result.append(UIText.t("wishes: no place '%s'") % becomes)
	return result


## Only once its Ultimate unlock is open, as nothing may hint at one before.
func can_appear(_entry: Dictionary) -> bool:
	return Ultimate.is_unlocked(UNLOCK)


# Offers the wishes left, or says none are left.
func visit(site: MapSite) -> Dictionary:
	var effect: Dictionary = site.entry["effect"]
	var left := wishes_left(effect)
	if left.is_empty():
		site.use_up()
		var empty := message(site, effect["empty_text"])
		empty["decline"] = "Leave"
		return empty
	var request := message(site, effect["text"])
	request["choices"] = left.map(func(wish: Dictionary) -> Dictionary:
		return {"id": wish_id(wish), "icon": wish["icon"], "name": wish["name"], "detail": "",
				"description": wish.get("description", "")})
	request["decline"] = "Decline"
	request["per_row"] = PER_ROW
	return request


# A wish taken: the place becomes it (and a wish of several lays the rest round
# the Hero).
func answered(site: MapSite, choice: String) -> void:
	if choice.is_empty():
		return
	var effect: Dictionary = site.entry["effect"]
	for wish: Dictionary in wishes_left(effect):
		if wish_id(wish) != choice:
			continue
		manager.wishes_granted.append(choice)
		var becomes: Variant = wish["becomes"]
		if becomes is Array:
			var around: Array = effect["around_tiles"]
			for id: Variant in becomes.slice(1):
				if manager.hero != null:
					manager.lay_near(MapObjectManager.find(String(id)), manager.hero.position, around)
			become(site, String(becomes[0]))
		else:
			become(site, String(becomes), wish["name"])
		return


## The wishes not granted yet in this run.
func wishes_left(effect: Dictionary) -> Array:
	return (effect["wishes"] as Array).filter(func(wish: Dictionary) -> bool:
		return not wish_id(wish) in manager.wishes_granted)


## A wish's id: its own, or the place it becomes.
static func wish_id(wish: Dictionary) -> String:
	return String(wish["id"]) if wish.has("id") else String(wish["becomes"])


## Turns the place into the entry of that id, keeping its ground, and opens it.
## name, when given, replaces the new place's name. A Market of Wishes with
## wishes left comes back elsewhere return_days later.
func become(site: MapSite, entry_id: String, name := "") -> void:
	var entry := MapObjectManager.find(entry_id).duplicate(true)
	if entry.is_empty():
		return
	for kept: String in ["size", "reach"]:
		if site.entry.has(kept):
			entry[kept] = site.entry[kept]
	if not name.is_empty():
		entry["name"] = name
	var effect: Dictionary = site.entry["effect"]
	if effect["type"] == "wish_shop" and effect.has("return_days") and not wishes_left(effect).is_empty():
		manager.return_later(MapObjectManager.find(site.entry["id"]), Calendar.day + int(effect["return_days"]))
	entry["wished_from"] = site.entry["id"]
	site.state = {}
	var tile := float(manager.hero.map.tile) if manager.hero != null and manager.hero.map != null else 32.0
	site.setup(entry, entry["art"], manager.rules(), site.number, tile)
	manager.wished.emit(entry_id)
	manager.visit(site)
