extends SceneTree
## Opens the game's windows one by one, saves a screenshot of each and lists
## every label in it: text, place, size, and the height its font needs. Run on
## two versions and diff the lists to see which text moved; look at the
## screenshots to judge it against the art. Not run by the checks.
##     godot --path . --script tools/window_shots.gd -- <out folder>
## Needs a window (not --headless): screenshots need the renderer. Uses its own
## save and settings files, removed at the end.

# One of its own for each process: picture runs of several worktrees share user://.
var _save_path := "user://window_shots_save_%d.json" % OS.get_process_id()
var _settings_path := "user://window_shots_settings_%d.json" % OS.get_process_id()
const SETTLE_FRAMES := 8

var _out := ""
var _report := PackedStringArray()


# Reads the command line, uses its own save and settings, takes the shots, cleans up and quits.
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if not args.is_empty() else OS.get_user_data_dir().path_join("window_shots")
	DirAccess.make_dir_recursive_absolute(_out)
	await _prepare()
	await _windows()

	var file := FileAccess.open(_out.path_join("labels.txt"), FileAccess.WRITE)
	file.store_string("\n".join(_report) + "\n")
	file.close()
	print("window_shots: %d windows, %d labels in %s" % [
			DirAccess.get_files_at(_out).size() - 1, _report.size(), _out])
	_remove_files()
	quit()


# Its own save and settings, with a Town built far enough to open every Town window.
func _prepare() -> void:
	await process_frame
	var save := root.get_node("SaveData")
	save.path = _save_path
	save.settings_path = _settings_path
	_remove_files()
	save.load_save()
	# Loaded, not named: a script run this way can't name the game's classes.
	var rules: Script = load("res://scripts/town_rules.gd")
	for resource: String in rules.RESOURCES:
		save.add_resource(resource, 100000)
	# A new save has no Town open; the Towns screen shows only open ones.
	var town: String = rules.town_ids()[0]
	save.unlock_town(town)
	for building: String in ["dwelling_2", "dwelling_3", "citadel", "marketplace", "blacksmith"]:
		rules.build(town, building)


# Opens each window in turn and captures it (tools/text_check.gd opens the same ones).
func _windows() -> void:
	for scene: String in ["main_menu", "hero_select", "high_scores", "options", "system_options"]:
		await _show(scene, load("res://ui/%s.tscn" % scene).instantiate())
	await _towns()
	await _show("creature_window", load("res://ui/creature_window.gd").new("necropolis", "lich"))
	for table: String in ["skills", "spells"]:
		await _show("chances_" + table, load("res://ui/chances_window.gd").new("necropolis", table))
	await _runs()


func _towns() -> void:
	var screen: Control = load("res://ui/towns.tscn").instantiate()
	root.add_child(screen)
	await _frames(SETTLE_FRAMES)
	_capture("towns", screen)
	screen.open_hall()
	await _capture_later("town_hall", screen)
	screen.close_hall()
	screen.show_building("dwelling_5")
	await _capture_later("build_window", screen)
	for child: Node in screen._stage.get_children():
		if child.get("ok_button") != null:
			child.queue_free()
	screen.open_fort()
	await _capture_later("fort", screen)
	screen.close_fort()
	screen.open_market()
	await _capture_later("market", screen)
	screen.close_market()
	screen.open_blacksmith()
	await _capture_later("blacksmith", screen)
	screen.queue_free()
	await _frames(2)


# A fresh run for each, so one window doesn't wait behind another.
func _runs() -> void:
	var run := await _run()
	_capture("hud", run)
	run.open_hero_screen()
	await _capture_later("hero_screen", run)
	await _free(run)

	# The Hero screen with every war machine in its box.
	run = await _run()
	run.debug._command_war_machine("ballista")
	for id: String in ["ammo_cart", "first_aid_tent", "catapult"]:
		run.debug._command_war_machine(id)
	run.open_hero_screen()
	await _capture_later("hero_screen_war_machines", run)
	await _free(run)

	run = await _run()
	run.open_spell_book()
	await _capture_later("spell_book", run)
	await _free(run)

	run = await _run()
	run.experience.gain(run.experience.threshold(2))
	await _capture_later("level_up", run)
	await _free(run)

	run = await _run()
	run._pending_chests.append({"gold": 1000, "experience": 1000})
	run._show_chest()
	await _capture_later("chest", run)
	await _free(run)

	for place: String in ["windmill", "shrine_of_magic_incantation"]:
		run = await _run()
		run.map_objects.place(run.map_objects.find(place), run.hero.position)
		await _capture_later(place, run)
		await _free(run)

	run = await _run()
	run.open_puzzle()
	await _capture_later("puzzle", run)
	await _free(run)

	for result: String in ["defeat", "victory"]:
		run = await _run()
		run._end_run(result)
		await _capture_later(result, run)
		if result == "defeat":
			run._end_screen.show_statistics()
			await _capture_later("statistics", run)
		await _free(run)


func _run() -> Node:
	var run: Node = load("res://scenes/run.tscn").instantiate()
	root.add_child(run)
	run.start("sandro")
	run.set_spawning(false)
	run.hero.invulnerable = true
	await _frames(SETTLE_FRAMES)
	return run


# Adds a window and saves its picture.
func _show(name: String, node: Node) -> void:
	root.add_child(node)
	await _capture_later(name, node)
	await _free(node)


# Captures once the window has settled.
func _capture_later(name: String, under: Node) -> void:
	await _frames(SETTLE_FRAMES)
	_capture(name, under)


# Saves the window's picture and writes where each visible label of it is.
func _capture(name: String, under: Node) -> void:
	root.get_texture().get_image().save_png(_out.path_join(name + ".png"))
	var labels: Array = under.find_children("*", "Label", true, false).filter(
			func(label: Label) -> bool: return label.is_visible_in_tree())
	labels.sort_custom(func(a: Label, b: Label) -> bool:
		var pa := a.global_position
		var pb := b.global_position
		return pa.y < pb.y or (pa.y == pb.y and pa.x < pb.x))
	for label: Label in labels:
		var box := label.get_global_rect()
		_report.append("%s | %s | at %d,%d size %dx%d | font needs %d" % [name, label.text.replace("\n", " / "),
				box.position.x, box.position.y, box.size.x, box.size.y, label.get_minimum_size().y])


# Frees a node and lets it go.
func _free(node: Node) -> void:
	node.queue_free()
	await _frames(2)


# Waits that many frames.
func _frames(count: int) -> void:
	for i in count:
		await process_frame


# Deletes this script's own save and settings files and their copies.
func _remove_files() -> void:
	for path: String in [_save_path, _save_path + ".bak", _settings_path, _settings_path + ".bak"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
