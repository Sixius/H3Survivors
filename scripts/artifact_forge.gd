class_name ArtifactForge
## Ultimate Artifacts (docs/ULTIMATE-PLAN.md): the Forge joins plain artifacts of
## one slot into one item worn in that slot, each part working in full. A
## Twinfact (twinfacting) holds two, a Quarterfact (quarterfacting) four. Forging
## uses up one copy of each part and Gold (data/ultimate.json, forge); there is
## no unforging, only trashing. A forged item has no entry in artifacts.json: its
## id names its kind and parts ("twin:<a>+<b>"), and ArtifactManager.find gives
## the entry made here. Its picture is cut from its parts' pictures.

const PATH := "res://data/ultimate.json"
const ART := "artifact/"
const TWIN := "twin"
const QUARTER := "quarter"
## Kind -> how many artifacts it holds.
const PARTS := {TWIN: 2, QUARTER: 4}
## Kind -> the Ultimate unlock that opens it.
const UNLOCKS := {TWIN: "forge", QUARTER: "quarterfacts"}
const NAMES := {TWIN: "Twinfact", QUARTER: "Quarterfact"}
const KIND_END := ":"
const PART_JOIN := "+"
## A pixel this see-through or more counts as not drawn.
const DRAWN_ALPHA := 0.5

## Forged id -> its picture, and -> its parts in the order of the picture's pieces.
static var _pictures: Dictionary = {}
static var _layouts: Dictionary = {}


## The id of the item forged from these parts, whatever their order; "" when
## they are not two or four.
static func forged_id(part_ids: Array) -> String:
	var sorted := part_ids.duplicate()
	sorted.sort()
	for kind: String in PARTS:
		if int(PARTS[kind]) == sorted.size():
			return kind + KIND_END + PART_JOIN.join(sorted)
	return ""


## Whether the id is a Twinfact's or Quarterfact's.
static func is_forged(artifact_id: String) -> bool:
	return not kind(artifact_id).is_empty()


## TWIN or QUARTER, or "" for any other artifact.
static func kind(artifact_id: String) -> String:
	for name: String in PARTS:
		if artifact_id.begins_with(name + KIND_END):
			return name
	return ""


## The ids of the artifacts a forged item holds, sorted; none for any other.
static func parts(artifact_id: String) -> Array[String]:
	var result: Array[String] = []
	var of := kind(artifact_id)
	if not of.is_empty():
		result.assign(artifact_id.trim_prefix(of + KIND_END).split(PART_JOIN, false))
	return result


## "Twinfact of X and Y", from the parts in the order of its picture.
static func item_name(artifact_id: String) -> String:
	var names: Array = layout(artifact_id).map(func(part: String) -> String:
		return String(ArtifactManager.find(part).get("name", part)))
	if names.is_empty():
		return ""
	var last: String = names.pop_back()
	return UIText.t("%s of %s and %s") % [NAMES[kind(artifact_id)], ", ".join(names), last]


## A forged item's entry, shaped as artifacts.json's: worn in its parts' slot,
## working when they all are, its cost theirs together. "forged" lists the
## parts; it has no "parts", which are a combination artifact's. {} if a part
## is unknown or the id isn't a forged item's.
static func entry(artifact_id: String) -> Dictionary:
	var ids := parts(artifact_id)
	if ids.size() != int(PARTS.get(kind(artifact_id), 0)):
		return {}
	var cost := 0
	var working := true
	var classes: Array[String] = []
	for part in ids:
		var data := ArtifactManager.find(part)
		if data.is_empty() or is_forged(part):
			return {}
		cost += int(data["cost"]) if data.get("cost") != null else 0
		working = working and data.get("status", "") == ArtifactManager.WORKING
		classes.append(String(data.get("class", "")))
	return {"id": artifact_id, "name": item_name(artifact_id), "slot": ArtifactManager.find(ids[0])["slot"],
			"class": classes[0], "cost": cost, "forged": ids,
			"status": ArtifactManager.WORKING if working else "planned"}


## Whether an artifact may go into a forged item: plain (not a combination
## artifact, not forged itself) and working.
static func can_be_part(artifact_id: String) -> bool:
	if is_forged(artifact_id):
		return false
	var data := ArtifactManager.find(artifact_id)
	return not data.is_empty() and data.get("parts", []).is_empty() \
			and data.get("status", "") == ArtifactManager.WORKING


## Whether the Town's players may forge this kind yet.
static func is_open(of: String) -> bool:
	return UNLOCKS.has(of) and Ultimate.is_unlocked(UNLOCKS[of])


## What forging that many parts costs, by resource.
static func cost(part_count: int) -> Dictionary:
	var rules: Variant = JsonFile.load_field(PATH, "forge")
	var result := {}
	if rules is Dictionary:
		for resource: String in rules.get("cost_per_part", {}):
			result[resource] = int(rules["cost_per_part"][resource]) * part_count
	return result


## Why these parts can't be forged in the Town now, as a line for the player;
## "" when they can.
static func problem(town_id: String, part_ids: Array) -> String:
	var of := kind(forged_id(part_ids))
	if of.is_empty():
		return UIText.t("Choose two artifacts for a Twinfact, or four for a Quarterfact")
	if not is_open(of):
		return UIText.t("%ss can't be forged yet") % NAMES[of]
	var owned := SaveData.artifacts(town_id)
	var slot := ""
	var seen := {}
	for part: String in part_ids:
		if not can_be_part(part):
			return UIText.t("Only plain, working artifacts can be forged together")
		if seen.has(part):
			return UIText.t("Each artifact can go in only once")
		seen[part] = true
		if int(owned.get(part, 0)) < 1:
			return UIText.t("No copy of the %s is left") % ArtifactManager.find(part)["name"]
		var part_slot: String = ArtifactManager.find(part)["slot"]
		if not slot.is_empty() and part_slot != slot:
			return UIText.t("All parts must be worn in the same slot")
		slot = part_slot
	if not TownRules.missing_resources(cost(part_ids.size())).is_empty():
		return UIText.t("Not enough Gold")
	return ""


## Forges the parts into one item in the Town's collection: one copy of each is
## used up and the cost paid. Returns the new item's id, or "" if it can't be.
static func forge(town_id: String, part_ids: Array) -> String:
	if not problem(town_id, part_ids).is_empty():
		return ""
	var id := forged_id(part_ids)
	return id if SaveData.forge_ultimate_artifact(town_id, part_ids, id, cost(part_ids.size())) else ""


## Destroys one of the Town's Ultimate Artifacts, parts and all. Only forged
## items can be trashed. False if it isn't one or the Town has none.
static func trash(town_id: String, artifact_id: String) -> bool:
	return is_forged(artifact_id) and SaveData.trash_artifact(town_id, artifact_id)


## The Town's Ultimate Artifacts: forged id -> copies.
static func owned(town_id: String) -> Dictionary:
	var result := {}
	var all := SaveData.artifacts(town_id)
	for id: String in all:
		if is_forged(id) and not entry(id).is_empty():
			result[id] = all[id]
	return result


## The parts in the order of the picture's pieces: a Twinfact's two halves of
## the square cut corner to corner, a Quarterfact's four triangles of the X cut
## (top, right, bottom, left). Of every way to lay the parts out, the one where
## the worst-shown part shows the most of its own drawn pixels is taken; ties go
## to the most shown in all. Without the art, sorted order.
static func layout(artifact_id: String) -> Array[String]:
	if not _layouts.has(artifact_id):
		_compose(artifact_id)
	var result: Array[String] = []
	result.assign(_layouts.get(artifact_id, []))
	return result


## The forged item's picture, cut from its parts' by layout().
static func picture(artifact_id: String) -> Texture2D:
	if not _pictures.has(artifact_id):
		_compose(artifact_id)
	return _pictures.get(artifact_id)


## Forgets the pictures made, so replaced art is used.
static func clear_cache() -> void:
	_pictures.clear()
	_layouts.clear()


# The pieces a square of that size is cut into, each as the cut's name and a
# test of a pixel. A Twinfact tries both diagonals; a Quarterfact has one cut.
static func _cuts(of: String, size: int) -> Array:
	var last := size - 1
	if of == QUARTER:
		return [[
			func(x: int, y: int) -> bool: return y < x and y < last - x,
			func(x: int, y: int) -> bool: return y <= x and y >= last - x,
			func(x: int, y: int) -> bool: return y > x and y > last - x,
			func(x: int, y: int) -> bool: return y >= x and y <= last - x,
		]]
	return [
		[func(x: int, y: int) -> bool: return x + y < size, func(x: int, y: int) -> bool: return x + y >= size],
		[func(x: int, y: int) -> bool: return x > y, func(x: int, y: int) -> bool: return x <= y],
	]


# Works out the forged item's layout and picture: every cut and every order of
# the parts is scored by how much of each part's own drawing it shows, and the
# best is drawn. Parts of different sizes fall back to the first part's picture.
static func _compose(artifact_id: String) -> void:
	var ids := parts(artifact_id)
	_layouts[artifact_id] = ids
	if ids.is_empty():
		return
	var images: Array[Image] = []
	for part in ids:
		var image := AssetDB.get_texture(ART + part).get_image()
		if image.is_compressed():
			image.decompress()
		image.convert(Image.FORMAT_RGBA8)
		images.append(image)
	var size := images[0].get_width()
	if images.any(func(image: Image) -> bool: return image.get_size() != Vector2i(size, size)):
		_pictures[artifact_id] = AssetDB.get_texture(ART + ids[0])
		return
	var best_cut: Array = []
	var best_order: Array = []
	var best_worst := -1.0
	var best_total := -1.0
	for cut: Array in _cuts(kind(artifact_id), size):
		# shown[part][piece]: the share of the part's drawn pixels inside the piece.
		var shown: Array = []
		for image in images:
			var counts: Array[float] = []
			counts.resize(cut.size())
			counts.fill(0.0)
			var drawn := 0.0
			for y in size:
				for x in size:
					if image.get_pixel(x, y).a < DRAWN_ALPHA:
						continue
					drawn += 1.0
					for piece in cut.size():
						if cut[piece].call(x, y):
							counts[piece] += 1.0
			shown.append(counts.map(func(count: float) -> float: return count / maxf(drawn, 1.0)))
		for order: Array in _orders(ids.size()):
			var worst := 1.0
			var total := 0.0
			for piece in order.size():
				var share: float = shown[order[piece]][piece]
				worst = minf(worst, share)
				total += share
			if worst > best_worst or (is_equal_approx(worst, best_worst) and total > best_total + 0.000001):
				best_worst = worst
				best_total = total
				best_cut = cut
				best_order = order
	var result := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	for piece in best_order.size():
		var image := images[best_order[piece]]
		for y in size:
			for x in size:
				if best_cut[piece].call(x, y):
					result.set_pixel(x, y, image.get_pixel(x, y))
	_layouts[artifact_id] = best_order.map(func(index: int) -> String: return ids[index])
	_pictures[artifact_id] = ImageTexture.create_from_image(result)


# Every order of 0..count-1: order[piece] is the part shown in that piece.
static func _orders(count: int) -> Array:
	if count <= 1:
		return [[0]] if count == 1 else [[]]
	var result := []
	for shorter: Array in _orders(count - 1):
		for at in count:
			var order := shorter.duplicate()
			order.insert(at, count - 1)
			result.append(order)
	return result
