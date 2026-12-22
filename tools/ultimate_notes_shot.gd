extends SceneTree
## Saves pictures of the Artifacts screen and the Artifact Forge as the game draws
## them, for the editors' Ultimate notes tab (tools/ultimate_notes_page.py):
##     godot --path . --script tools/ultimate_notes_shot.gd -- <out folder>
## Writes artifacts.png (a Town's collection, some of it worn), forge_twin.png
## (two parts on the anvil) and forge_quarter.png (four). The Town has five Grail
## buildings, so Twinfacts and Quarterfacts are both open. Needs a window (not
## --headless): pictures need the renderer. Uses its own save and settings files,
## removed at the end.

const SAVE_PATH := "user://ultimate_notes_shot_save.json"
const SETTINGS_PATH := "user://ultimate_notes_shot_settings.json"
const TOWN := "castle"
const GRAIL_TOWNS := ["castle", "rampart", "tower", "necropolis", "inferno"]
const SETTLE_FRAMES := 6
const COLLECTION := ["centaurs_axe", "blackshard_of_the_dead_knight", "greater_gnolls_flail", "sword_of_hellfire",
		"skull_helmet", "helm_of_chaos", "clover_of_fortune", "cards_of_prophecy", "ladybird_of_luck",
		"badge_of_courage", "charm_of_mana", "talisman_of_mana", "mystic_orb_of_mana", "shield_of_the_dwarven_lords",
		"breastplate_of_petrified_wood", "boots_of_speed", "centaurs_axe"]
## Worn artifacts can't go on the anvil, so the Forge's parts are left off.
const WORN := ["breastplate_of_petrified_wood", "shield_of_the_dwarven_lords", "boots_of_speed"]
const TWIN := ["skull_helmet", "helm_of_chaos"]
const QUARTER := ["centaurs_axe", "blackshard_of_the_dead_knight", "greater_gnolls_flail", "sword_of_hellfire"]

var _out := ""


# Reads the command line, uses its own save and settings, takes the shots, cleans up and quits.
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("ultimate_notes_shot: give the out folder")
		quit(1)
		return
	_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	await process_frame
	var save := root.get_node("SaveData")
	save.path = SAVE_PATH
	save.settings_path = SETTINGS_PATH
	_remove_files()
	save.load_save()
	var rules: Script = load("res://scripts/town_rules.gd")
	for town: String in GRAIL_TOWNS:
		save.unlock_town(town)
		save.add_building(town, rules.GRAIL, {})
	save.add_resource("gold", 20000)
	for id: String in COLLECTION:
		save.add_artifact(TOWN, id)

	var screen: Control = load("res://ui/artifacts_screen.gd").new()
	screen.town_id = TOWN
	root.add_child(screen)
	await _frames(2)
	for id: String in WORN:
		screen.put_on(id)
	await _shot("artifacts", screen)

	for kind: String in ["twin", "quarter"]:
		var forge: Control = load("res://ui/forge_window.gd").new()
		forge.town_id = TOWN
		root.add_child(forge)
		await _frames(2)
		forge.set_kind(kind)
		for id: String in (TWIN if kind == "twin" else QUARTER):
			forge.add_part(id)
		await _shot("forge_" + kind, forge)
	_remove_files()
	quit()


# Waits that many frames.
func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _shot(name: String, node: Control) -> void:
	await _frames(SETTLE_FRAMES)
	var whole := root.get_texture().get_image()
	whole.get_region(_drawn(whole)).save_png(_out.path_join(name + ".png"))
	node.queue_free()
	await _frames(2)


## The part of the picture with something drawn on it: what differs from the
## background in the top left corner, with a few pixels' margin.
func _drawn(image: Image) -> Rect2i:
	var back := image.get_pixel(0, 0)
	var size := image.get_size()
	var low := size
	var high := Vector2i(-1, -1)
	for y in range(0, size.y, 2):
		for x in range(0, size.x, 2):
			var c := image.get_pixel(x, y)
			if absf(c.r - back.r) + absf(c.g - back.g) + absf(c.b - back.b) > 0.06:
				low = Vector2i(mini(low.x, x), mini(low.y, y))
				high = Vector2i(maxi(high.x, x), maxi(high.y, y))
	if high.x < 0:
		return Rect2i(Vector2i.ZERO, size)
	var margin := Vector2i(4, 4)
	return Rect2i(low - margin, high - low + margin * 2 + Vector2i.ONE * 2).intersection(Rect2i(Vector2i.ZERO, size))


# Deletes this script's own save and settings files and their copies.
func _remove_files() -> void:
	for path: String in [SAVE_PATH, SAVE_PATH + ".bak", SETTINGS_PATH, SETTINGS_PATH + ".bak"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
