extends SceneTree
## How far a creature's blow reaches the Hero, as the game draws it, for the
## main editor's Creatures tab (tools/range_preview.py):
##     godot --path . --script tools/range_shot.gd -- <creature id> <out folder> [<changes.json>]
## changes.json may hold entry: the creature's whole entry as the editor has it.
## Writes range.png: the creature standing where its blow just reaches the
## Hero, beside, below and above them, with the hitboxes debug view's circles
## (body orange, reach red); and stats.json: the numbers behind it, as
## CreatureBehavior works them out. Needs a window (not --headless). Uses its
## own save and settings files, removed at the end.

const SETTLE_FRAMES := 8
## Each picture: so much round the Hero's feet, in screen pixels.
const VIEW := Vector2i(360, 320)
## Where the creature stands from the Hero, one picture each.
const SIDES := {"beside": Vector2.RIGHT, "below": Vector2.DOWN, "above": Vector2.UP}
const HERO := "orrin"

var _changes: Dictionary = {}
# Named by process, so two pictures at once don't share them.
var _save_path := "user://range_shot_save_%d.json" % OS.get_process_id()
var _settings_path := "user://range_shot_settings_%d.json" % OS.get_process_id()


func _initialize() -> void:
	var args: Array = Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return not a.begins_with("--"))
	if args.size() < 2:
		push_error("range_shot: give a creature id and a folder")
		quit(1)
		return
	if args.size() > 2:
		var read: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[2]))
		_changes = read if read is Dictionary else {}
	await process_frame
	var save := root.get_node("SaveData")
	save.path = _save_path
	save.settings_path = _settings_path
	_remove_files()
	save.load_save()
	root.get_node("Settings").pause_on_focus_loss = false
	var done := await _draw(args[0], args[1])
	await _frames(2)
	_remove_files()
	quit(0 if done else 1)


func _draw(id: String, folder: String) -> bool:
	var run: Node = load("res://scenes/run.tscn").instantiate()
	root.add_child(run)
	run.start(HERO)
	run.set_spawning(false)
	run.hero.invulnerable = true
	run.hero.set_process(false)
	await _frames(SETTLE_FRAMES)
	var raw := _entry(id)
	if raw.is_empty():
		return false
	for ally: Node in run.allies.all():
		run.allies.remove(ally.creature_id)
	for child in run.get_children():
		if child is CanvasLayer:
			child.visible = false
	root.get_node("DebugConsole").execute("hitboxes")
	var rules: Dictionary = load("res://scripts/creature_behaviors/creature_behavior.gd").rules()
	var sheet := Image.create(VIEW.x * SIDES.size(), VIEW.y, false, Image.FORMAT_RGB8)
	var stats := {}
	var column := 0
	for side: String in SIDES:
		var creature: Node = run.spawn_creature(load("res://scripts/enemy_factory.gd").create(raw), run.hero.position + Vector2(2000, 0))
		creature.set_process(false)
		creature.set_airborne(false)
		creature.sprite.position.y = 0.0
		# As CreatureBehavior._reach, landed: flyers land to strike.
		var reach: float = creature.radius + float(rules["hero_clearance"]) + creature.ability_reach
		var at: Vector2 = creature.contact_spot(run.hero) + SIDES[side] * reach
		creature.move_to(at)
		creature.sprite.face(run.hero.position.x - at.x + (0.0 if side == "beside" else -1.0), true)
		await _frames(SETTLE_FRAMES)
		var whole := root.get_texture().get_image()
		var middle := Vector2i(run.hero.get_global_transform_with_canvas().origin)
		var corner := (middle - VIEW / 2).clamp(Vector2i.ZERO, whole.get_size() - VIEW)
		var picture := whole.get_region(Rect2i(corner, VIEW))
		picture.convert(Image.FORMAT_RGB8)
		sheet.blit_rect(picture, Rect2i(Vector2i.ZERO, VIEW), Vector2i(column * VIEW.x, 0))
		column += 1
		if stats.is_empty():
			stats = {"radius": creature.radius, "clearance": float(rules["hero_clearance"]),
					"ability_reach": creature.ability_reach, "reach": reach,
					"shift": (creature.contact_spot(run.hero) - run.hero.position).y,
					"body_height": creature.body_height, "hero_middle": run.hero.body_middle(),
					"flying": "flying" in raw.get("flags", []), "sides": SIDES.keys(), "width": VIEW.x, "height": VIEW.y}
		creature.vanish()
		await _frames(2)
	sheet.save_png(folder.path_join("range.png"))
	var out := FileAccess.open(folder.path_join("stats.json"), FileAccess.WRITE)
	out.store_string(JSON.stringify(stats))
	out.close()
	run.queue_free()
	return true


# The creature's entry: the editor's, else the file's.
func _entry(id: String) -> Dictionary:
	var entry: Variant = _changes.get("entry")
	if entry is Dictionary and entry.get("id") == id:
		return entry
	for creature: Dictionary in load("res://scripts/json_file.gd").cached("res://data/creatures_h3.json")["creatures"]:
		if creature["id"] == id:
			return creature
	return {}


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _remove_files() -> void:
	for path: String in [_save_path, _settings_path]:
		for suffix: String in ["", ".bak", ".reset.bak"]:
			if FileAccess.file_exists(path + suffix):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
