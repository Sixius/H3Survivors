class_name SiegeCastle
extends Node2D
## The enemy castle on the map, from data/siege.json. Stages 2 and 3 of
## the siege plan: walls block, the moat slows, and catapults (SiegeCatapults)
## break the gates and sections. Stage 4: the garrison and the towers'
## arrows (SiegeGarrison). Stage 5: the flag on the keep (SiegeKeep); once it is
## up the castle is taken, the garrison falls and the catapults stop.
## A town without a moat may have land mines in front of its walls instead
## (SiegeMines). In the courtyard stand the dwellings of the creatures defending
## it: the adventure map's own, one for each creature level the garrison fields,
## more of them as the Weeks bring higher levels (a look to judge; they block
## nobody). The garrison's trickle comes out of them, each on its own timer,
## shown as a small bar under it (SiegeGarrison).
##
## What it does to movement is SiegeGround's, kept as WorldMap.siege_ground. Each
## gate and section has hit points: hit, it shows its damaged picture and still
## blocks; broken, its destroyed picture, and its ground opens.
##
## The battle shows only the castle's front. Every piece is drawn again mirrored
## across the keep's cut edge, so the castle has a gate on both sides and the two
## halves of the keep join into one. A mirrored piece keeps its group, so the keep
## is joined and cut as one picture.
##
## The moat lies flat on the ground, drawn by this node. Walls, towers and the
## keep are cut into upright strips that sort with the units, each by its own
## foot, so a unit can stand in front of one end of a slanted wall and behind the
## other. Where the strips of two pieces overlap, the one drawn later in the
## battle stays in front.
##
## A gate opening or shutting shows its drawbridge half raised for a moment
## (siege.json, bridges); the ground opens at once. Over an open one hangs its
## front chain, in front of whoever stands on it.

const PATH := "res://data/siege.json"
## How far a strip is pushed below one it must cover, in battlefield pixels. Half
## of it must still count at the map's edge: Godot sorts two positions as equal
## when they differ by less than a 100,000th of their distance from the middle.
const IN_FRONT := 0.1
## Above units and effects.
const CELLS_Z := 100
## A gate's or section's look, from its hit points.
const INTACT := 0
const DAMAGED := 1
const DESTROYED := 2
## The piece's key holding the picture for each look.
const STATE_ART: Array[String] = ["intact", "damaged", "destroyed"]

## The catapults outside the walls.
var catapults := SiegeCatapults.new()
## The defenders inside and the towers' arrows.
var garrison := SiegeGarrison.new()
## The flag on the keep, which takes the castle.
var keep := SiegeKeep.new()
## Land mines in front of the walls, for a town that has them (Tower).
var mines := SiegeMines.new()

## Of {"art", "at": Vector2, "mirrored"}: lying on the ground.
var _flat: Array[Dictionary] = []
var _map: WorldMap
var _scale := 1.0
## The upright strips, kept together under the units so they sort with them.
var _strips := Node2D.new()
## Draws the ground cells on top of everything (debug).
var _cells_view := Node2D.new()
## Points each gate and section has left, by section name.
var _hit_points: Dictionary[String, int] = {}
var _toughness := 1
## Of [piece]: pieces joined and cut as one, in the battle's order.
var _groups: Array[Array] = []
## Per group: its strips' sprites, and its strips as laid (see _cut).
var _group_sprites: Array[Array] = []
var _group_laid: Array[Array] = []
## Section name to the index of its group.
var _section_group: Dictionary[String, int] = {}
## The keep's group, -1 without one.
var _keep_group := -1
## Where each section's picture lies on the battlefield, by section name.
var _section_boxes: Dictionary[String, Rect2] = {}
var _strip_width := 8
var _rules: Dictionary = {}
## Gates whose drawbridge is on its way, with the time it gets there.
var _swinging: Dictionary[String, float] = {}
## Each gate's chain, shown while its bridge is down.
var _chains: Dictionary[String, Sprite2D] = {}
## When a drawbridge was last heard, so two moving together sound once.
var _bridge_heard := -INF
## The ground inside the walls, over the frame, drawn while
## Settings.castle_courtyard is on; null without its art.
var _courtyard: Texture2D
## The dwellings standing in the courtyard, by creature level.
var _dwellings: Dictionary[int, AnimatedSprite2D] = {}
## Where defenders come out of each, on the map, by creature level.
var _dwelling_doors: Dictionary[int, Vector2] = {}
## The bar under each, filling until its next defender, by creature level.
var _dwelling_bars: Dictionary[int, WorldBar] = {}


## hero: works the catapults; null leaves them out (tools and tests).
func setup(map: WorldMap, units: Node2D, hero: Hero = null) -> void:
	_map = map
	if not map.has_siege():
		return
	var rules := SiegeRules.read()
	if rules.is_empty():
		return
	_rules = rules
	_scale = rules["scale"]
	_strip_width = int(rules["strip"])
	_toughness = int(rules["catapult"]["toughness"])
	var named: Dictionary = {}
	var pieces := _with_mirrored(rules["pieces"], rules["mirror_x"])
	var ground := SiegeGround.new()
	ground.clock = GameClock.now
	for piece in pieces:
		piece["image"] = AssetDB.get_texture(piece["art"]).get_image()
	ground.build(map, rules, pieces)
	map.siege_ground = ground
	if not _cells_view.is_inside_tree():
		_cells_view.z_as_relative = false
		_cells_view.z_index = CELLS_Z
		_cells_view.visible = false
		_cells_view.draw.connect(_draw_cells)
		add_child(_cells_view)
	for piece in pieces:
		if piece["flat"]:
			_flat.append(piece)
			continue
		var group: String = piece["group"]
		if group.is_empty() or not named.has(group):
			_groups.append([])
			if not group.is_empty():
				named[group] = _groups.size() - 1
		var index: int = named.get(group, _groups.size() - 1)
		_groups[index].append(piece)
		if group == "keep":
			_keep_group = index
		if piece.has("section"):
			var section := _section_name(piece)
			_section_group[section] = index
			_section_boxes[section] = Rect2(piece["at"], Vector2(AssetDB.get_texture(piece["art"]).get_size()))
	_courtyard = _make_courtyard(ground, rules)
	if _courtyard != null and not Settings.changed.is_connected(queue_redraw):
		Settings.changed.connect(queue_redraw)
	for section in ground.sections:
		_hit_points[section] = _toughness
	_strips.y_sort_enabled = true
	units.add_child(_strips)
	for index in _groups.size():
		_group_sprites.append([])
		_group_laid.append([])
		_recut(index)
	_hang_chains()
	if hero != null:
		add_child(catapults)
		catapults.setup(self, map, hero, units, rules["catapult"])
		add_child(garrison)
		garrison.setup(self, map, hero, rules)
		add_child(keep)
		keep.setup(self, map, hero, rules)
		garrison.keep = keep
		raise_dwellings()
		if not Events.week_started.is_connected(_on_week_started):
			Events.week_started.connect(_on_week_started)
		keep.taken.connect(garrison.fall)
		keep.taken.connect(_open_gates)
		add_child(mines)
		mines.setup(map, hero, rules)
	queue_redraw()


## Whether the flag is up on the keep.
func is_taken() -> bool:
	return keep.is_taken()


# The castle is taken: every gate still standing opens, for the rest of the run.
func _open_gates() -> void:
	for side: String in ["west", "east"]:
		for section in sections_of(side):
			if section.begins_with("gate_") and not is_destroyed(section):
				set_open(section, true)


## siege.json for the castle drawn (SiegeRules.read); empty without one.
func rules() -> Dictionary:
	return _rules


## The castle's town as the game names it, such as "Castle".
func town_name() -> String:
	var town := String(_rules.get("town", ""))
	for entry: Dictionary in ContentFilter.towns():
		if entry["id"] == town:
			return entry["name"]
	return town.capitalize()


## The keep's picture on the battlefield, from its top down to its foot (where
## its solid wall meets the ground); a small box at the courtyard's middle
## without a keep.
func keep_box() -> Rect2:
	if _keep_group < 0 or _group_laid[_keep_group].is_empty():
		return Rect2(Vector2(_rules["mirror_x"], _rules["inside"][1]), Vector2.ONE)
	var box := Rect2()
	for strip: Dictionary in _group_laid[_keep_group]:
		var part := Rect2(strip["x"].x, strip["y"].x, strip["x"].y - strip["x"].x, strip["foot"] - strip["y"].x)
		box = part if box.size == Vector2.ZERO else box.merge(part)
	return box


# Frees the parts that were never added to the tree, so nothing leaks.
func _notification(what: int) -> void:
	# Made without a Hero (tools, tests), the catapults, garrison, keep and mines never joined.
	if what == NOTIFICATION_PREDELETE:
		for node: Node in [catapults, garrison, keep, mines]:
			if is_instance_valid(node) and node.get_parent() == null:
				node.free()


## Stands a dwelling in the courtyard for each creature level up to top (the
## garrison's highest this Week when below 1) that has none yet: the town's own,
## at its spot in siege.json (dwellings). A town without the art gets none.
func raise_dwellings(top := 0) -> void:
	var settings: Dictionary = _rules.get("dwellings", {})
	if settings.is_empty() or _map == null:
		return
	if top < 1:
		top = garrison.top_level()
	var spots: Array = settings["spots"]
	for creature: Dictionary in ContentFilter.creatures(_rules["town"]):
		var level := int(creature["level"])
		var art_id := String(settings["art"]) % [creature["id"]]
		if creature["upgraded"] or level > top or level > spots.size() or _dwellings.has(level) \
				or not AssetDB.has_texture(art_id):
			continue
		# Mirrored where its front would face the wall, not the keep: the importer's
		# own mirrored picture, whose flag still flies to the left.
		var flipped := level in (settings.get("flipped", []) as Array).map(func(each: Variant) -> int: return int(each))
		var whole_flip := flipped and not AssetDB.has_texture(art_id + "_mirrored")
		var shown := art_id + "_mirrored" if flipped and not whole_flip else art_id
		var art := AssetDB.get_texture(shown)
		# Sorted with the walls and units by its picture's bottom edge.
		var foot := float(spots[level - 1][1]) + art.get_height()
		# Moving as on HoMM3's map where it does there; each a frame further on,
		# so they don't move in step.
		var sprite := AnimatedSprite2D.new()
		sprite.sprite_frames = AssetDB.get_frames(shown)
		sprite.centered = false
		sprite.play("idle")
		sprite.frame = level % maxi(sprite.sprite_frames.get_frame_count("idle"), 1)
		sprite.flip_h = whole_flip
		sprite.scale = Vector2.ONE * _scale
		sprite.position = _map.siege_point(Vector2(spots[level - 1][0], foot))
		sprite.offset = Vector2(0.0, -art.get_height())
		add_upright(sprite)
		_dwellings[level] = sprite
		var middle := _foot_middle(art.get_image())
		if sprite.flip_h:
			middle = art.get_width() - middle
		var door := Vector2(float(spots[level - 1][0]) + middle, foot + float(settings["door_below"]))
		var bar := WorldBar.new("dwelling")
		bar.position = Vector2(middle, float(JsonFile.feel("world_bars")["dwelling"]["below"]))
		bar.visible = false
		sprite.add_child(bar)
		_dwelling_bars[level] = bar
		_dwelling_doors[level] = _map.siege_ground.nearest_open(_map.siege_point(door))


## Where a defender of a creature level comes out of its dwelling, on the map;
## Vector2.INF when none stands for it.
func dwelling_door(level: int) -> Vector2:
	return _dwelling_doors.get(level, Vector2.INF)


## Shows how far a dwelling's timer has run towards its next defender (0 to 1)
## on the bar under it; below 0 hides the bar.
func dwelling_timer(level: int, fraction: float) -> void:
	if not _dwelling_bars.has(level):
		return
	var bar := _dwelling_bars[level]
	bar.visible = fraction >= 0.0
	if bar.visible:
		bar.fraction = fraction


# The middle column of a picture's solid pixels in its lowest rows: the
# building's foot, leaving its shadow out.
func _foot_middle(source: Image) -> float:
	var picture := source.duplicate() as Image
	picture.convert(Image.FORMAT_RGBA8)
	var left := picture.get_width()
	var right := -1
	for y in range(maxi(picture.get_height() - 8, 0), picture.get_height()):
		for x in picture.get_width():
			if picture.get_pixel(x, y).a >= SiegeGround.SOLID_ALPHA:
				left = mini(left, x)
				right = maxi(right, x)
	return picture.get_width() / 2.0 if right < 0 else (left + right + 1) / 2.0


## The creature levels whose dwelling stands in the courtyard, lowest first.
func dwelling_levels() -> Array[int]:
	var levels: Array[int] = _dwellings.keys()
	levels.sort()
	return levels


# A new Week may bring the garrison a higher level, and so its dwelling; not
# once the castle is taken.
func _on_week_started(_week: int) -> void:
	if not is_taken():
		raise_dwellings()


## Adds something upright that sorts with the castle's strips and the units,
## such as a tower's shooter. Its position is its foot on the map.
func add_upright(node: Node2D) -> void:
	_strips.add_child(node)


## The battlefield y at which something covering box (battlefield pixels) sorts
## in front of every strip it overlaps, as a piece drawn later in the battle.
func front_foot(box: Rect2) -> float:
	var foot := box.end.y
	for laid in _group_laid:
		for strip: Dictionary in laid:
			if strip["x"].x < box.end.x and box.position.x < strip["x"].y \
					and strip["y"].x < box.end.y and box.position.y < strip["y"].y:
				foot = maxf(foot, strip["foot"] + IN_FRONT)
	return foot


## How many upright strips the castle is drawn with.
func strip_count() -> int:
	return _strips.get_child_count()


## Opens or shuts a gate, or opens or closes a section's ground, by its name in
## SiegeGround, without changing how it looks (see set_state). A gate's
## drawbridge swings.
func set_open(section: String, open: bool) -> void:
	if _map == null or _map.siege_ground == null:
		return
	if _chains.has(section) and _map.siege_ground.is_open(section) != open and not is_destroyed(section):
		_swing(section)
	_map.siege_ground.set_open(section, open)
	_show_chains()
	queue_redraw()
	_cells_view.queue_redraw()


# Hangs each bridge's front chain where the picture has it, hidden. It sorts by
# the bridge's front edge: over whoever stands on the bridge, under whoever
# stands before it.
func _hang_chains() -> void:
	for piece in _flat:
		if not piece.has("chain"):
			continue
		var chain := Sprite2D.new()
		chain.texture = AssetDB.get_texture(piece["chain"])
		chain.flip_h = piece["mirrored"]
		chain.centered = false
		chain.scale = Vector2.ONE * _scale
		var bridge := AssetDB.get_texture(piece["art"]).get_image()
		var foot := _rows(bridge, 0, bridge.get_width())[2] + 1
		chain.position = _map.siege_point(piece["at"] + Vector2(0.0, foot))
		chain.offset = Vector2(0.0, -foot)
		chain.visible = false
		add_upright(chain)
		_chains[_gate_of(piece)] = chain


# The gate a bridge belongs to: "gate_west" or "gate_east".
func _gate_of(piece: Dictionary) -> String:
	return piece["bridge"] + ("_east" if piece["mirrored"] else "_west")


# Shows a gate's bridge half raised for a moment.
func _swing(gate: String) -> void:
	var settings: Dictionary = _rules.get("bridges", {})
	if settings.is_empty():
		return
	var now := GameClock.now()
	_swinging[gate] = now + float(settings["seconds"])
	set_process(true)
	if _bridge_heard != now:
		_bridge_heard = now
		AudioDB.play_sfx(settings["sound"])


# Only while a drawbridge is on its way.
func _process(_delta: float) -> void:
	for gate: String in _swinging.keys():
		if GameClock.now() >= _swinging[gate]:
			_swinging.erase(gate)
			queue_redraw()
	_show_chains()
	if _swinging.is_empty():
		set_process(false)


func _show_chains() -> void:
	for gate in _chains:
		_chains[gate].visible = _map.siege_ground.is_open(gate) and not is_destroyed(gate) and not _swinging.has(gate)


## A gate's or section's look: INTACT, DAMAGED or DESTROYED.
func state_of(section: String) -> int:
	if not _hit_points.has(section):
		return INTACT
	var left := _hit_points[section]
	if left <= 0:
		return DESTROYED
	return INTACT if left >= _toughness else DAMAGED


## Whether a gate or section is broken.
func is_destroyed(section: String) -> bool:
	return state_of(section) == DESTROYED


## Points a gate or section has left before it breaks (0 when broken or unknown).
func points_left(section: String) -> int:
	return maxi(_hit_points.get(section, 0), 0)


## Takes points off a gate or section. Broken, its ground opens.
func damage(section: String, points: int) -> void:
	if _hit_points.has(section) and points > 0:
		_set_points(section, maxi(_hit_points[section] - points, 0))


## Sets a gate's or section's look straight away (console): its points become
## full, one, or none.
func set_state(section: String, state: int) -> void:
	if _hit_points.has(section):
		var points: Array[int] = [_toughness, 1, 0]
		_set_points(section, points[clampi(state, INTACT, DESTROYED)])


## The gate and sections of one side ("west" or "east"), the gate first.
func sections_of(side: String) -> Array[String]:
	var found: Array[String] = []
	if _map == null or _map.siege_ground == null:
		return found
	for section in _map.siege_ground.sections:
		if not section.ends_with("_" + side):
			continue
		if section.begins_with("gate_"):
			found.push_front(section)
		else:
			found.append(section)
	return found


## Where a stone aims at a gate or section, on the map: the middle of its
## picture, or of its passage for a gate.
func target_point(section: String) -> Vector2:
	if _section_boxes.has(section):
		return _map.siege_point(_section_boxes[section].get_center())
	for gate: Dictionary in _rules["ground"]["gates"]:
		var box: Array = gate["box"]
		var x: float = box[0]
		if section == gate["section"] + "_east":
			x = float(_rules["mirror_x"]) * 2.0 - box[0] - box[2]
		elif section != gate["section"] + "_west":
			continue
		return _map.siege_point(Vector2(x + box[2] / 2.0, box[1] + box[3] / 2.0))
	return _map.siege_point(Vector2(_rules["mirror_x"], _rules["inside"][1]))


## Shows or hides the ground cells: blocked red, moat blue, open gates and
## breaches green (debug).
func show_cells(on: bool) -> void:
	_cells_view.visible = on
	_cells_view.queue_redraw()


## Whether the ground cells are shown (debug).
func cells_shown() -> bool:
	return _cells_view.visible


# The courtyard (when shown) and the flat pieces: the moat, and each bridge
# while its gate is open (its broken picture once destroyed, half raised on its way).
func _draw() -> void:
	var ground := _map.siege_ground if _map != null else null
	if _courtyard != null and Settings.castle_courtyard:
		var frame: Array = _rules["frame"]
		draw_set_transform(_map.siege_point(Vector2(frame[0], frame[1])), 0.0, Vector2.ONE * _scale)
		draw_texture(_courtyard, Vector2.ZERO)
	for piece in _flat:
		var art_id: String = piece["art"]
		if piece.has("bridge"):
			var gate := _gate_of(piece)
			if is_destroyed(gate) and piece.has("destroyed"):
				art_id = piece["destroyed"]
			elif _swinging.has(gate) and piece.has("swing"):
				art_id = piece["swing"]
			elif ground == null or not ground.is_open(gate):
				continue
		var art := AssetDB.get_texture(art_id)
		var at: Vector2 = piece["at"]
		if piece["mirrored"]:
			# Flipped about its right edge, which then lies where its left edge is.
			draw_set_transform(_map.siege_point(at + Vector2(art.get_width(), 0.0)), 0.0, Vector2(-_scale, _scale))
		else:
			draw_set_transform(_map.siege_point(at), 0.0, Vector2.ONE * _scale)
		draw_texture(art, Vector2.ZERO)
	draw_set_transform(Vector2.ZERO)


# The ground cells over everything: blocked red, moat blue, open green (debug).
func _draw_cells() -> void:
	if _map == null or _map.siege_ground == null:
		return
	var colors := [Color(1.0, 0.1, 0.1, 0.35), Color(0.1, 0.4, 1.0, 0.35), Color(0.1, 1.0, 0.2, 0.35)]
	var kinds := _map.siege_ground.debug_cells()
	for kind in kinds.size():
		for box: Rect2 in kinds[kind]:
			_cells_view.draw_rect(box, colors[kind])


# The pieces that have art, each as {"art", "intact", "at": Vector2, "flat",
# "group", "mirrored"} plus any "section", "static", "moat", "bridge", "damaged",
# "destroyed", "swing" and "chain", each followed by its mirror image across the line at mirror_x
# unless it is "whole".
func _with_mirrored(listed: Array, mirror_x: float) -> Array[Dictionary]:
	var pieces: Array[Dictionary] = []
	for piece: Dictionary in listed:
		if AssetDB.has_texture(piece["art"]):
			var copy := {"art": piece["art"], "intact": piece["art"], "at": Vector2(piece["at"][0], piece["at"][1]),
					"flat": piece.get("flat", false), "group": piece.get("group", ""), "mirrored": false}
			for key: String in ["section", "static", "moat", "bridge", "whole"]:
				if piece.has(key):
					copy[key] = piece[key]
			for key: String in ["damaged", "destroyed", "swing", "chain"]:
				if piece.has(key) and AssetDB.has_texture(piece[key]):
					copy[key] = piece[key]
			pieces.append(copy)
	# Each mirror image comes right after its piece, so both halves keep the
	# battle's order: a piece listed later is drawn in front on both sides.
	var both: Array[Dictionary] = []
	for piece in pieces:
		if piece.get("whole", false):
			both.append(piece)
			continue
		var copy := piece.duplicate()
		var width := AssetDB.get_texture(copy["art"]).get_width()
		copy["at"] = Vector2(mirror_x * 2.0 - copy["at"].x - width, copy["at"].y)
		copy["mirrored"] = true
		both.append_array([piece, copy])
	return both


# The battle background's courtyard over the frame, with its mirror image
# beyond mirror_x, kept only on the ground cells inside the walls (see
# SiegeGround.courtyard_cells) and in the patches siege.json gives, where the
# cells leave ground bare beside gates and broken walls. Null when the art is missing.
func _make_courtyard(ground: SiegeGround, rules: Dictionary) -> Texture2D:
	var settings: Dictionary = rules.get("courtyard", {})
	if settings.is_empty() or not AssetDB.has_texture(settings["art"]):
		return null
	var source := AssetDB.get_texture(settings["art"]).get_image().duplicate() as Image
	source.convert(Image.FORMAT_RGBA8)
	var frame: Array = rules["frame"]
	var corner := Vector2i(int(frame[0]), int(frame[1]))
	var size := Vector2i(ceili(frame[2]), ceili(frame[3]))
	var mirror_x := int(rules["mirror_x"])
	# The frame reaches a little below the background: its last rows, turned over,
	# carry the ground on to the foot of the bottom corners.
	var below := corner.y + size.y - source.get_height()
	if below > 0:
		var turned := source.get_region(Rect2i(0, source.get_height() - below, source.get_width(), below))
		turned.flip_y()
		source.crop(source.get_width(), source.get_height() + below)
		source.blit_rect(turned, Rect2i(Vector2i.ZERO, turned.get_size()), Vector2i(0, source.get_height() - below))
	var whole := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	# The front half as drawn in the battle, then the back half flipped, so a
	# point x beyond mirror_x takes the background's 2 * mirror_x - 1 - x.
	whole.blit_rect(source, Rect2i(corner, Vector2i(mirror_x - corner.x, size.y)), Vector2i.ZERO)
	var flipped := source.duplicate() as Image
	flipped.flip_x()
	var from_x := source.get_width() - mirror_x
	whole.blit_rect(flipped, Rect2i(Vector2i(from_x, corner.y), Vector2i(size.x - (mirror_x - corner.x), size.y)),
			Vector2i(mirror_x - corner.x, 0))
	var mask := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	var origin := _map.siege_point(Vector2(corner))
	for box: Rect2 in ground.courtyard_cells(int(settings["grow"])):
		var at := Vector2i(((box.position - origin) / _scale).floor())
		var span := Vector2i((box.size / _scale).ceil())
		mask.fill_rect(Rect2i(at, span).intersection(Rect2i(Vector2i.ZERO, size)), Color.WHITE)
	for patch: Array in settings.get("patches", []):
		var box := Rect2i(int(patch[0]), int(patch[1]), int(patch[2]), int(patch[3]))
		var across := Rect2i(mirror_x * 2 - box.end.x, box.position.y, box.size.x, box.size.y)
		for side: Rect2i in [box, across]:
			mask.fill_rect(Rect2i(side.position - corner, side.size).intersection(Rect2i(Vector2i.ZERO, size)), Color.WHITE)
	var result := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	result.blit_rect_mask(whole, mask, Rect2i(Vector2i.ZERO, size), Vector2i.ZERO)
	return ImageTexture.create_from_image(result)


# A piece's section with its side: "wall_1_west", "gate_east".
func _section_name(piece: Dictionary) -> String:
	return piece["section"] + ("_east" if piece["mirrored"] else "_west")


# Sets a gate's or section's points; when its look changes, its group is cut
# again with the new picture and its ground opens or shuts.
func _set_points(section: String, points: int) -> void:
	var before := state_of(section)
	_hit_points[section] = points
	var state := state_of(section)
	if state == before:
		return
	if _section_group.has(section):
		var index := _section_group[section]
		for piece: Dictionary in _groups[index]:
			if piece.has("section") and _section_name(piece) == section:
				piece["art"] = piece.get(STATE_ART[state], piece["intact"])
		_recut(index)
	if _map.siege_ground != null:
		if state == DESTROYED:
			_map.siege_ground.set_open(section, true)
		elif before == DESTROYED:
			_map.siege_ground.set_open(section, false)
		_show_chains()
	queue_redraw()
	_cells_view.queue_redraw()


# Cuts a group again, as its pictures changed. Its strips sort against those of
# the groups before it.
func _recut(index: int) -> void:
	for sprite: Sprite2D in _group_sprites[index]:
		sprite.queue_free()
	var before: Array[Dictionary] = []
	for earlier in index:
		before.append_array(_group_laid[earlier])
	var result := _cut(_groups[index], _strip_width, before)
	_group_laid[index] = result[0]
	_group_sprites[index] = result[1]


# Joins a group's pieces into one picture and cuts it into strips. laid holds the
# strips cut before, as {"x": [from, to], "y": [top, bottom], "foot"}, all in
# battlefield pixels. Returns [its own strips as laid, their sprites].
func _cut(pieces: Array, width: int, laid: Array[Dictionary]) -> Array:
	var corner := Vector2i.MAX
	var end := Vector2i.MIN
	for piece: Dictionary in pieces:
		var at := _corner_of(piece)
		corner = corner.min(at)
		end = end.max(at + Vector2i(AssetDB.get_texture(piece["art"]).get_size()))
	var picture := Image.create_empty(end.x - corner.x, end.y - corner.y, false, Image.FORMAT_RGBA8)
	for piece: Dictionary in pieces:
		# A copy: without a renderer (headless tests) get_image() hands out the
		# texture's own picture, and flipping that would turn the piece round for
		# every castle built after this one.
		var art := AssetDB.get_texture(piece["art"]).get_image().duplicate() as Image
		art.convert(Image.FORMAT_RGBA8)
		if piece["mirrored"]:
			art.flip_x()
		var at := _corner_of(piece) - corner
		picture.blend_rect(art, Rect2i(Vector2i.ZERO, art.get_size()), at)
	var texture := ImageTexture.create_from_image(picture)
	var mine: Array[Dictionary] = []
	var sprites: Array[Sprite2D] = []
	var cuts: Array[Array] = []
	for left in range(0, picture.get_width(), width):
		cuts.append(_rows(picture, left, mini(left + width, picture.get_width())))
	_stand_overhangs(cuts, String(pieces[0].get("group", "")))
	for left in range(0, picture.get_width(), width):
		var right := mini(left + width, picture.get_width())
		var rows: Array = cuts[left / width]
		if rows.is_empty():
			continue
		var x := Vector2(corner.x + left, corner.x + right)
		var y := Vector2(corner.y + rows[0], corner.y + rows[1] + 1)
		var foot: float = corner.y + rows[2] + 1
		for other in laid:
			if other["x"].x < x.y and x.x < other["x"].y and other["y"].x < y.y and y.x < other["y"].y:
				foot = maxf(foot, other["foot"] + IN_FRONT)
		mine.append({"x": x, "y": y, "foot": foot})
		var sprite := Sprite2D.new()
		var region := AtlasTexture.new()
		region.atlas = texture
		region.region = Rect2(left, rows[0], right - left, rows[1] - rows[0] + 1)
		sprite.texture = region
		sprite.centered = false
		sprite.scale = Vector2.ONE * _scale
		sprite.position = _map.siege_point(Vector2(x.x, foot))
		sprite.offset = Vector2(0.0, y.x - foot)
		_strips.add_child(sprite)
		sprites.append(sprite)
	return [mine, sprites]


# Where a piece's picture, as it looks now, has its top left corner on the
# battlefield. A broken section's picture may be narrower than the intact one
# its place is measured by, and begins at the same outer edge: the left one, so
# the right one in the mirror.
func _corner_of(piece: Dictionary) -> Vector2i:
	var corner := Vector2i(piece["at"])
	if piece["mirrored"]:
		corner.x += AssetDB.get_texture(piece["intact"]).get_width() - AssetDB.get_texture(piece["art"]).get_width()
	return corner


# A strip of a tower's battlement hanging out over open ground (SiegeGround's
# base_only.overhang) sorts by the foot of the nearest strip that stands on the
# ground, or a unit behind the tower would be drawn over it and under the next.
func _stand_overhangs(cuts: Array[Array], group: String) -> void:
	var base: Dictionary = _rules["ground"].get("base_only", {})
	if not group in base.get("groups", []) or not base.has("overhang"):
		return
	var feet := cuts.map(func(rows: Array) -> int: return -1 if rows.is_empty() else int(rows[2]))
	var least: float = feet.max() - float(base["overhang"])
	for i in cuts.size():
		if cuts[i].is_empty() or feet[i] >= least:
			continue
		for away in range(1, cuts.size()):
			var near := maxi(feet[i - away] if i >= away else -1, feet[i + away] if i + away < feet.size() else -1)
			if near >= least:
				cuts[i][2] = near
				break


# [first row, last row, foot row] with anything drawn between the columns, the
# foot being the lowest row of wall rather than shadow; [] when empty.
func _rows(picture: Image, left: int, right: int) -> Array[int]:
	var top := -1
	var bottom := -1
	var foot := -1
	for y in picture.get_height():
		for x in range(left, right):
			var alpha := picture.get_pixel(x, y).a
			if alpha <= 0.0:
				continue
			if top < 0:
				top = y
			bottom = y
			if alpha >= SiegeGround.SOLID_ALPHA:
				foot = y
	if top < 0:
		return []
	return [top, bottom, foot if foot >= 0 else bottom]
