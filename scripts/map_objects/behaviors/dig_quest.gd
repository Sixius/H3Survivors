extends MapObjectBehavior
## The Seer's Hut: a dig quest. The first touch (or the
## Cartographer, for every Hut at once: author, 2026-12-21) marks a
## spot some way off (dig_distance tiles from the Hut, on open ground) and opens
## the Seer's map: the land around the spot as a scrap of map with an X (show
## "seer_map"; the run draws the picture), which way it lies from the Hut, and
## the treasure, gold and `kinds` different resources, more the farther the spot. Digging
## within dig_reach tiles of the spot digs it up (manager.dig_up): the treasure
## springs out of the hole as many small piles (gold in piles_of_gold piles, the
## resource pile_size at a time) to be picked up, and the Hut is used up. The
## gold is a little more on harder difficulties (gold_by_difficulty and
## gold_per_plus, on top of the difficulty's own gold_mult). Touching the Hut again
## before then, or the HUD's Seer's map button, shows the map again. A Seer's
## dig never uses the Day's dig for the Grail.
##
## Two hints toward the spot, each a field of the effect: glint (the game's
## good luck animation plays on the spot now and then while the Hero is near)
## and trail (part of the treasure's gold lies as single piles along the way
## from the Hut, stopping short of the spot). A third is the player's choice,
## off by default: Settings.minimap_seer_area, the minimap outlining the land
## the Seer's map shows (MapObjectManager.seer_areas).

## Which way the spot lies from the Hut, by eighths of a turn from east (the
## map's y runs south).
const DIRECTIONS: Array[String] = ["east", "south-east", "south", "south-west", "west", "north-west", "north", "north-east"]
## Tries for a spot at dig_distance, then as many anywhere from 1 tile to the
## far end of it.
const TRIES := 80


static func problems(effect: Dictionary) -> PackedStringArray:
	var result := PackedStringArray()
	for field: String in ["text", "again_text", "found_text", "dig_distance", "dig_reach", "gold", "resources", "amount",
			"piles_of_gold", "pile_size", "kinds"]:
		if not effect.has(field):
			result.append("needs '%s'" % field)
	for field: String in ["dig_distance", "gold", "amount", "piles_of_gold"]:
		if effect.has(field) and float(effect[field][0]) > float(effect[field][1]):
			result.append(UIText.t("%s: the first number must not be above the second") % field)
	for field: String in ["text", "again_text"]:
		if effect.has(field) and String(effect[field]).count("%s") != 1:
			result.append(UIText.t("%s: needs one %%s, for the way to the spot") % field)
	return result


# The first touch buries the treasure, unless the Cartographer had it buried
# (bury); every touch shows the map.
func visit(site: MapSite) -> Dictionary:
	var effect: Dictionary = site.entry["effect"]
	if not bury(site):
		return {}
	var first := not site.state.has("told")
	site.state["told"] = true
	return seer_map(site, effect["text" if first else "again_text"])


## Makes a Hut's quest and lays its trail, if it has none yet. False when no
## ground near is open for it: nothing to send the Hero to, and the Hut is used up.
func bury(site: MapSite) -> bool:
	if site.state.has("quest"):
		return true
	var quest := make_quest(site)
	if quest.is_empty():
		site.use_up()
		return false
	site.state["quest"] = quest
	_lay_trail(quest)
	return true


## The Seer's map window for a Hut with its quest: text (with %s for the way)
## above the land around the spot, and the treasure under it.
func seer_map(site: MapSite, text: String) -> Dictionary:
	var quest: Dictionary = site.state["quest"]
	# A hint at the gold laid along the way, while a trail was laid; said once,
	# however the map is opened.
	if not (quest.get("trail", []) as Array).is_empty():
		text += String(site.entry["effect"].get("trail_text", ""))
	var request := message(site, text % quest["way"])
	request["show"] = "seer_map"
	request["spot"] = quest["cell"]
	# As it will be picked up, with the difficulty's share.
	var gold := int(quest["gold"])
	if manager.resources != null:
		gold = manager.resources.worth("gold", gold)
	var rewards: Array[Dictionary] = [{"icon": "ui/resource/gold", "caption": str(gold)}]
	for part: Dictionary in quest["resources"]:
		rewards.append({"icon": "ui/resource/" + String(part["resource"]), "caption": str(part["amount"])})
	request["rewards"] = rewards
	return request


## The quest for a Hut: {cell, way, gold, resources: [{resource, amount}], trail},
## its resources `kinds` different ones of the effect's list, the same for the
## same seed; {} when no tile is open for it.
func make_quest(site: MapSite) -> Dictionary:
	var map := manager.hero.map if manager.hero != null else null
	if map == null:
		return {}
	var effect: Dictionary = site.entry["effect"]
	var home := map.cell_at(site.position)
	var cell := _spot(map, site, home, effect["dig_distance"])
	if cell == MapObjectManager.NO_CELL:
		cell = _spot(map, site, home, [1.0, float(effect["dig_distance"][1])], "anywhere")
	if cell == MapObjectManager.NO_CELL:
		return {}
	var offset := Vector2(cell - home)
	var low := float(effect["dig_distance"][0])
	var span := float(effect["dig_distance"][1]) - low
	# 0 at the near end of dig_distance, 1 at the far end.
	var far := clampf((offset.length() - low) / span, 0.0, 1.0) if span > 0.0 else 0.5
	var rolls: Array[float] = []
	for i in int(effect["kinds"]):
		rolls.append(manager.roll(site.number, "seer_resource%d" % i))
	var given: Array[Dictionary] = []
	for kind: String in wanted(effect, SaveData.resources(), rolls):
		given.append({"resource": kind,
				"amount": _between(effect["amount"], far, manager.roll(site.number, "seer_amount%d" % given.size()))})
	var quest := {
		"cell": cell,
		"way": way(offset),
		"gold": roundi(_between(effect["gold"], far, manager.roll(site.number, "seer_gold"))
				* gold_factor(effect, Settings.difficulty, Settings.plus_tier())),
		"resources": given,
	}
	quest["trail"] = _trail(site, map, quest)
	for pile: Dictionary in quest["trail"]:
		quest["gold"] -= int(pile["taken"])
	return quest


# The trail's piles for a quest, [{at, amount, taken}]: trail.share of its gold
# (taken), in equal piles every trail.spacing tiles along the way from the Hut,
# from trail.start tiles out to trail.stop tiles short of the spot, each up to
# trail.sway tiles to a side. Each pile holds trail.keep of its share
# (amount; the trail's gold cut by 30%), the rest is lost.
# [] without the field or the room.
func _trail(site: MapSite, map: WorldMap, quest: Dictionary) -> Array[Dictionary]:
	var piles: Array[Dictionary] = []
	var rules: Variant = site.entry["effect"].get("trail")
	if not rules is Dictionary:
		return piles
	var from := site.position
	var to := map.middle_of(quest["cell"])
	var along := (to - from).normalized()
	var length := from.distance_to(to) / map.tile
	var count := int((length - float(rules["start"]) - float(rules["stop"])) / float(rules["spacing"])) + 1
	var each := int(int(quest["gold"]) * float(rules["share"]) / maxi(count, 1))
	if length < float(rules["start"]) + float(rules["stop"]) or each < 1:
		return piles
	for i in count:
		var sway := (manager.roll(site.number, "seer_sway%d" % i) - 0.5) * 2.0 * float(rules["sway"])
		var far := float(rules["start"]) + i * float(rules["spacing"])
		piles.append({"at": from + (along * far + along.orthogonal() * sway) * map.tile,
				"amount": maxi(roundi(each * float(rules.get("keep", 1.0))), 1), "taken": each})
	return piles


# Lays a new quest's trail; with no way to lay it, its gold stays buried.
func _lay_trail(quest: Dictionary) -> void:
	for pile: Dictionary in quest["trail"]:
		if manager.lay_pile.is_valid():
			manager.lay_pile.call("gold", pile["amount"], pile["at"])
		else:
			quest["gold"] += int(pile["taken"])


# Visits as any place does, and plays the glint on the buried spot.
func update(site: MapSite, near: bool, delta: float) -> void:
	super(site, near, delta)
	_glint(site)


# The glint on a buried treasure's spot: glint.art plays once every
# glint.every seconds while the Hero is within glint.within tiles.
func _glint(site: MapSite) -> void:
	var rules: Variant = site.entry["effect"].get("glint")
	if not rules is Dictionary or not site.state.has("quest") or manager.hero.map == null:
		return
	var map := manager.hero.map
	var at := map.middle_of(site.state["quest"]["cell"])
	if GameClock.now() < float(site.state.get("glint_at", 0.0)) \
			or manager.hero.position.distance_to(at) > float(rules["within"]) * map.tile:
		return
	site.state["glint_at"] = GameClock.now() + float(rules["every"])
	var sprite: AnimatedSprite2D = site.state.get("glint")
	if sprite == null:
		# One for the quest, played again each time and freed with the dig.
		sprite = AnimatedSprite2D.new()
		sprite.sprite_frames = AssetDB.get_frames(rules["art"])
		sprite.scale = Vector2.ONE * float(rules["scale"])
		var first := sprite.sprite_frames.get_frame_texture("idle", 0) if sprite.sprite_frames.has_animation("idle") else null
		sprite.position = at - Vector2(0.0, (first.get_height() if first != null else 0.0) * sprite.scale.y / 2.0)
		sprite.z_index = 3
		# "idle" loops in the shared frames: the first wrap means it has played once.
		sprite.animation_looped.connect(sprite.hide)
		site.get_parent().add_child(sprite)
		site.state["glint"] = sprite
	sprite.show()
	sprite.frame = 0
	sprite.play("idle")


## What a Seer's gold is multiplied by on a difficulty: its number in the
## effect's gold_by_difficulty (1 where it has none), and gold_per_plus more for
## each Impossible+ tier.
static func gold_factor(effect: Dictionary, difficulty: String, plus_tier: int) -> float:
	return float(effect.get("gold_by_difficulty", {}).get(difficulty, 1.0)) \
			+ float(effect.get("gold_per_plus", 0.0)) * plus_tier


## The resources a treasure holds, `kinds` different ones of the effect's list,
## one for each roll (0 to 1). With purse_bottom the first
## is the one the purse (the Towns' stock, {resource: amount}) holds least of,
## and each other is rolled among the purse_bottom lowest of the list that are
## still left; the list's order settles ties. Without it each is rolled from
## all that are left.
static func wanted(effect: Dictionary, purse: Dictionary, rolls: Array[float]) -> Array[String]:
	var left: Array = (effect["resources"] as Array).duplicate()
	var bottom := int(effect.get("purse_bottom", 0))
	if bottom > 0:
		var order := left.duplicate()
		left.sort_custom(func(a: String, b: String) -> bool:
			var has_a := int(purse.get(a, 0))
			var has_b := int(purse.get(b, 0))
			return has_a < has_b or (has_a == has_b and order.find(a) < order.find(b)))
		left = left.slice(0, bottom)
	var result: Array[String] = []
	for i in mini(mini(int(effect["kinds"]), rolls.size()), left.size()):
		var pick := 0 if bottom > 0 and i == 0 else mini(int(rolls[i] * left.size()), left.size() - 1)
		result.append(String(left.pop_at(pick)))
	return result


## Which way an offset in tiles points, as DIRECTIONS names it.
static func way(offset: Vector2) -> String:
	return DIRECTIONS[posmod(roundi(offset.angle() / (TAU / 8.0)), 8)]


## A whole number in range, the farther the spot the higher: half by far
## (0 to 1), half by roll.
static func _between(range_: Array, far: float, roll: float) -> int:
	return roundi(lerpf(float(range_[0]), float(range_[1]), (far + roll) / 2.0))


# Open ground for a 1-tile hole (as places stand), distance tiles from home, off
# every place and every other Seer's spot by dig_reach and a tile.
func _spot(map: WorldMap, site: MapSite, home: Vector2i, distance: Array, key := "") -> Vector2i:
	var apart := float(site.entry["effect"]["dig_reach"]) + 1.0
	var others := open_quests().map(func(other: MapSite) -> Vector2i: return other.state["quest"]["cell"])
	for attempt in TRIES:
		var angle := manager.roll(site.number, "seer_angle%s%d" % [key, attempt]) * TAU
		var reach := lerpf(float(distance[0]), float(distance[1]), manager.roll(site.number, "seer_far%s%d" % [key, attempt]))
		var cell := home + Vector2i((Vector2.from_angle(angle) * reach).round())
		if not MapObjectManager._fits(map, cell, [1, 1]):
			continue
		if others.any(func(other: Vector2i) -> bool: return Vector2(other - cell).length() < apart):
			continue
		var middle := map.middle_of(cell)
		if manager.sites.any(func(other: MapSite) -> bool:
				return other.position.distance_to(middle) < apart * map.tile):
			continue
		return cell
	return MapObjectManager.NO_CELL


## The Huts whose treasure is still buried, quest given.
func open_quests() -> Array[MapSite]:
	var open: Array[MapSite] = []
	open.assign(manager.sites.filter(func(site: MapSite) -> bool:
		return site.entry["effect"]["type"] == "dig_quest" and not site.used and site.state.has("quest")))
	return open


## A dig at cell: digs up the treasure of a Hut whose spot is within its
## dig_reach, springing out of the hole as piles (manager.drop_piles; unset,
## they are picked up at once). Returns whether one was found.
func dig_up(cell: Vector2i) -> bool:
	for site in open_quests():
		var quest: Dictionary = site.state["quest"]
		if Vector2(cell - (quest["cell"] as Vector2i)).length() > float(site.entry["effect"]["dig_reach"]):
			continue
		site.use_up()
		if site.state.has("glint"):
			(site.state["glint"] as Node).queue_free()
			site.state.erase("glint")
		var piles := treasure_piles(site)
		if manager.drop_piles.is_valid() and manager.hero != null and manager.hero.map != null:
			manager.drop_piles.call(piles, manager.hero.map.middle_of(cell), site.number)
		else:
			for pile: Dictionary in piles:
				manager.resources.pick_up(pile["resource"], pile["amount"])
		manager.announce.call(site.entry["effect"]["found_text"])
		return true
	return false


## A Hut's treasure as small piles, [{resource, amount}], mixed: its gold
## shared evenly among a number of piles from piles_of_gold (never below 1 gold
## each), each resource pile_size at a time (the last pile what is left).
func treasure_piles(site: MapSite) -> Array[Dictionary]:
	var quest: Dictionary = site.state["quest"]
	var effect: Dictionary = site.entry["effect"]
	var piles: Array[Dictionary] = []
	var gold := int(quest["gold"])
	var low := int(effect["piles_of_gold"][0])
	var span := int(effect["piles_of_gold"][1]) - low
	var count := clampi(low + mini(int(manager.roll(site.number, "seer_piles") * (span + 1)), span), 1, maxi(gold, 1))
	for i in count:
		var share := gold * (i + 1) / count - gold * i / count
		if share > 0:
			piles.append({"resource": "gold", "amount": share})
	var size := maxi(int(effect["pile_size"]), 1)
	for part: Dictionary in quest["resources"]:
		var left := int(part["amount"])
		while left > 0:
			piles.append({"resource": part["resource"], "amount": mini(size, left)})
			left -= size
	var order: Array[float] = []
	for i in piles.size():
		order.append(manager.roll(site.number, "seer_order%d" % i))
	var mixed: Array[Dictionary] = []
	var indexes := range(piles.size())
	indexes.sort_custom(func(a: int, b: int) -> bool: return order[a] < order[b])
	for i: int in indexes:
		mixed.append(piles[i])
	return mixed
