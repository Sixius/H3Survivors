extends SceneTree
## Screenshots of Ultimate Heroes (docs/ULTIMATE-PLAN.md): New Game before and
## after the unlock, the Secondary Hero's pick window and card, and a run with
## the Secondary Hero in the skill grid's last box and riding beside the Hero,
## and the Hero screen naming both specialties.
## Not run by the checks.
##     godot --path . --script tools/secondary_hero_shots.gd -- <out folder>
## Needs a window (not --headless). Uses its own save and settings files,
## removed at the end.

const SAVE_PATH := "user://secondary_hero_shots_save.json"
const SETTINGS_PATH := "user://secondary_hero_shots_settings.json"
const HERO := "orrin"
const SECONDARY := "rion"

var _out := ""


# Reads the command line, uses its own save and settings, takes the shots, cleans up and quits.
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if not args.is_empty() else OS.get_user_data_dir().path_join("secondary_hero_shots")
	DirAccess.make_dir_recursive_absolute(_out)
	await process_frame
	var save := root.get_node("SaveData")
	var console := root.get_node("DebugConsole")
	save.path = SAVE_PATH
	save.settings_path = SETTINGS_PATH
	_remove_files()
	save.load_save()
	save.unlock_town("castle")
	for id: String in [HERO, SECONDARY, "adelaide", "cuthbert", "valeska"]:
		save.free_hero(id)

	console.execute("grail_buildings 5")
	var lobby := await _lobby()
	await _shot("1_new_game_before_unlock")
	await _free(lobby)

	console.execute("grail_buildings 6")
	save.set_secondary_hero(HERO, "")
	lobby = await _lobby()
	await _shot("2_new_game_unlocked_none")
	lobby.open_secondary_picker()
	await _shot("3_secondary_picker")
	lobby.secondary_picker.close()
	lobby.choose_secondary(SECONDARY)
	lobby.toggle_joins()
	await _shot("4_new_game_rion_joins")
	var card: Control = load("res://ui/hero_pick.gd").pair_card(HERO, SECONDARY)
	await _centred(card)
	await _shot("5_pair_card")
	await _free(card)
	await _free(lobby)

	# The Tavern's random Hero: Random, as the last run had a Secondary Hero.
	save.add_recent_run({"hero": HERO, "secondary_hero": SECONDARY})
	lobby = await _lobby()
	lobby.random_hero = true
	lobby.select(HERO)
	await _shot("4b_random_hero_random_secondary")
	lobby.choose_secondary("")
	await _shot("4c_random_hero_no_secondary")
	lobby.open_picker()
	await _shot("4d_picker_random_chosen")
	lobby.picker.close()
	await _free(lobby)

	var run: Node = load("res://scenes/run.tscn").instantiate()
	root.add_child(run)
	run.start(HERO)
	run.set_spawning(false)
	run.hero.invulnerable = true
	await _frames(10)
	await _shot("6_run_hud_and_companion")
	Input.action_press("move_right")
	await _frames(40)
	Input.action_release("move_right")
	await _shot("7_companion_follows")
	card = load("res://ui/hero_pick.gd").pair_card(run.hero.hero_id, run.hero.secondary_id)
	await _centred(card)
	await _shot("8_hud_card")
	await _free(card)
	run.open_hero_screen()
	await _shot("9_hero_screen")
	await _free(run)
	_remove_files()
	quit()


# New Game with the Hero picked.
func _lobby() -> Control:
	var lobby: Control = load("res://ui/hero_select.tscn").instantiate()
	root.add_child(lobby)
	await _frames(4)
	lobby.select(HERO)
	return lobby


# Shows a card in the middle of the window.
func _centred(card: Control) -> void:
	var holder := CenterContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(holder)
	holder.add_child(card)
	card.tree_exited.connect(holder.queue_free)
	await _frames(2)


# Saves the window as <name>.png in the out folder, after a few frames.
func _shot(name: String) -> void:
	await _frames(8)
	root.get_texture().get_image().save_png(_out.path_join(name + ".png"))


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
	for path: String in [SAVE_PATH, SETTINGS_PATH]:
		for suffix: String in ["", ".bak", ".reset.bak"]:
			if FileAccess.file_exists(path + suffix):
				DirAccess.remove_absolute(path + suffix)
