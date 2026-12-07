extends SceneTree
## Screenshots of where the Hero touches map places, the rule before and after
## (2026-12-04). Not run by the checks.
##     godot --path . --script tools/hitbox_shots.gd -- <out folder>
## Needs a window (not --headless). Uses its own save and settings files,
## removed at the end.
##   before: the Hero's feet (white dot) within 16 px of a place's body (red).
##   after: the Hero's body less its top 20% (blue, green when touching) on a
##   place's body (yellow), the hitboxes debug command's view.

const SAVE_PATH := "user://hitbox_shots_save.json"
const SETTINGS_PATH := "user://hitbox_shots_settings.json"
## The rule before: pixels from the Hero's feet to a place's body.
const OLD_REACH := 16.0

var _out := ""


# Reads the command line, uses its own save and settings, takes the shots, cleans up and quits.
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if not args.is_empty() else OS.get_user_data_dir().path_join("hitbox_shots")
	DirAccess.make_dir_recursive_absolute(_out)
	await process_frame
	var save := root.get_node("SaveData")
	save.path = SAVE_PATH
	save.settings_path = SETTINGS_PATH
	_remove_files()
	save.load_save()
	save.unlock_town("castle")
	save.free_hero("orrin")
	var run: Node = load("res://scenes/run.tscn").instantiate()
	root.add_child(run)
	run.start("orrin")
	run.set_spawning(false)
	run.hero.invulnerable = true
	await _frames(8)
	run.debug._command_zoom("1.6")
	var places: Node = run.map_objects
	for site: Node in places.sites.duplicate():
		places._remove(site)
	var home: Vector2 = run.hero.position
	var ids := ["university", "temple", "shrine_of_magic_incantation", "gold_mine"]
	var sites: Array = []
	for i in ids.size():
		sites.append(places.place(places.find(ids[i]), home + Vector2(-270.0 + 180.0 * i, -40.0)))
	# Each place is answered at once, so a window doesn't cover the view.
	for site: Node in sites:
		site.leave_first = true
	# The Hero just below the Temple, its head on the Temple's body, its feet
	# farther off than the old 16 px.
	var temple: Node = sites[1]
	var box: Rect2 = run.map_objects.hero_touch_box(Vector2.ZERO)
	var bottom: float = temple.position.y + temple.body().end.y
	run.hero.position = Vector2(temple.position.x + temple.body().get_center().x, bottom - 10.0 - box.position.y)
	await _frames(4)
	var view := Node2D.new()
	view.z_index = 100
	run.add_child(view)
	view.draw.connect(func() -> void: _draw_before(view, run, sites))
	view.queue_redraw()
	await _shot("hitbox_before")
	view.queue_free()
	run.debug._command_hitboxes()
	await _shot("hitbox_after")
	# On open ground, so the cut top (the faint box above) shows.
	run.hero.position = home + Vector2(0.0, 160.0)
	await _shot("hitbox_cut")
	await _facings(run)
	run.queue_free()
	await _frames(2)
	_remove_files()
	print("hitbox_shots: done in %s" % _out)
	quit()


# The Hero's touch box at each of the 8 facings, the way riding turns it, on one
# picture: hitbox_facings.png, 4 by 2, east first and on clockwise.
func _facings(run: Node) -> void:
	var names := ["E", "SE", "S", "SW", "W", "NW", "N", "NE"]
	var unit_sprite: Node = run.hero.sprite
	var cell := Vector2i(200, 220)
	var grid := Image.create(cell.x * 4, cell.y * 2, false, Image.FORMAT_RGBA8)
	var label := Label.new()
	label.add_theme_font_size_override("font_size", 22)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	var layer := CanvasLayer.new()
	layer.add_child(label)
	run.add_child(layer)
	for sector in names.size():
		unit_sprite._turn(unit_sprite.SECTOR_DIRECTIONS[sector], sector in unit_sprite.MIRRORED_SECTORS, true)
		unit_sprite._face_direction()
		var feet: Vector2 = run.hero.get_global_transform_with_canvas().origin
		var corner := Vector2i(feet) - Vector2i(cell.x / 2, cell.y - 40)
		label.text = names[sector]
		label.position = Vector2(corner) + Vector2(8, 4)
		await _frames(6)
		var image := root.get_texture().get_image()
		image.convert(Image.FORMAT_RGBA8)
		grid.blit_rect(image, Rect2i(corner, cell), Vector2i(sector % 4 * cell.x, sector / 4 * cell.y))
	layer.queue_free()
	grid.save_png(_out.path_join("hitbox_facings.png"))


# Each place's old reach round it, green where the Hero's feet touch it.
func _draw_before(view: Node2D, run: Node, sites: Array) -> void:
	var feet: Vector2 = run.hero.position
	for site: Node in sites:
		var area: Rect2 = Rect2(site.position + site.body().position, site.body().size).grow(OLD_REACH)
		var touching := _distance(area.grow(-OLD_REACH), feet) <= OLD_REACH
		var color := Color.LIME if touching else Color(1.0, 0.3, 0.3)
		view.draw_rect(area, Color(color, 0.2))
		view.draw_rect(area, color, false, 1.0)
	view.draw_circle(feet, 3.0, Color.WHITE)


# How far a point is from a box, 0 inside it.
func _distance(box: Rect2, at: Vector2) -> float:
	var dx := maxf(maxf(box.position.x - at.x, at.x - box.end.x), 0.0)
	var dy := maxf(maxf(box.position.y - at.y, at.y - box.end.y), 0.0)
	return Vector2(dx, dy).length()


# Saves the window as <name>.png in the out folder, after `wait` frames.
func _shot(name: String, wait := 8) -> void:
	await _frames(wait)
	root.get_texture().get_image().save_png(_out.path_join(name + ".png"))


# Waits that many frames.
func _frames(count: int) -> void:
	for i in count:
		await process_frame


# Deletes this script's own save and settings files and their copies.
func _remove_files() -> void:
	for path: String in [SAVE_PATH, SETTINGS_PATH]:
		for suffix: String in ["", ".bak", ".reset.bak"]:
			if FileAccess.file_exists(path + suffix):
				DirAccess.remove_absolute(path + suffix)
