extends SceneTree
## Screenshots of windows and moments, to check by eye. Not run by the checks.
##     godot --path . --script tools/playtest_shots.gd -- <out folder> [part ...]
## Needs a window (not --headless). Uses its own save and settings files,
## removed at the end.

const SAVE_PATH := "user://playtest_shots_save.json"
const SETTINGS_PATH := "user://playtest_shots_settings.json"

var _out := ""
var _parts: Array = []


# Reads the command line, uses its own save and settings, takes the shots, cleans up and quits.
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if not args.is_empty() else OS.get_user_data_dir().path_join("playtest_shots")
	_parts = args.slice(1)
	DirAccess.make_dir_recursive_absolute(_out)
	await process_frame
	var save := root.get_node("SaveData")
	save.path = SAVE_PATH
	save.settings_path = SETTINGS_PATH
	_remove_files()
	save.load_save()
	var rules: Script = load("res://scripts/town_rules.gd")
	save.unlock_town("castle")
	save.free_hero("orrin")
	for part: String in ["lobby", "scrolls", "forge", "seer", "portal", "level", "victory", "guild", "quarter", "fold", "build", "cards", "prestige", "turn", "places"]:
		if _parts.is_empty() or part in _parts:
			await call("_" + part, save, rules)
	_remove_files()
	print("playtest_shots: done in %s" % _out)
	quit()


# Each part below sets up one shot with the save and
# TownRules, and saves its shots; _initialize calls those asked for.
func _lobby(_save: Node, _rules: Script) -> void:
	var lobby: Control = load("res://ui/hero_select.tscn").instantiate()
	root.add_child(lobby)
	await _frames(4)
	await _shot("lobby")
	lobby.open_picker()
	await _shot("lobby_picker")
	lobby.queue_free()
	await _frames(2)


func _scrolls(save: Node, rules: Script) -> void:
	for town: String in rules.town_ids():
		save.unlock_town(town)
		for building: Dictionary in rules.buildings(town):
			save.add_building(town, building["id"], {})
		save.set_grail_scroll_town(town)
		save.set_last_town(town)
		var screen: Control = load("res://ui/towns.tscn").instantiate()
		root.add_child(screen)
		await _frames(6)
		if screen.grail_question != null:
			screen.grail_question.cancel_button.pressed.emit()
		await _shot("scroll_" + town)
		screen.queue_free()
		await _frames(2)


func _forge(save: Node, rules: Script) -> void:
	save.add_building("castle", rules.GRAIL, {})
	save.unlock_town("tower")
	save.add_building("tower", rules.GRAIL, {})
	save.add_building("castle", "blacksmith", {})
	save.add_resource("gold", 20000)
	for id: String in ["skull_helmet", "helm_of_chaos", "centaurs_axe", "sword_of_hellfire", "armor_of_wonder",
			"charm_of_mana", "talisman_of_mana", "mystic_orb_of_mana", "crown_of_dragontooth", "necklace_of_dragonteeth"]:
		save.add_artifact("castle", id)
	save.forge_artifact("castle", "wizards_well")
	save.set_artifact_preset("castle", 0, ["skull_helmet", "centaurs_axe"])
	save.set_last_town("castle")
	var screen: Control = load("res://ui/towns.tscn").instantiate()
	root.add_child(screen)
	await _frames(6)
	if screen.grail_question != null:
		screen.grail_question.cancel_button.pressed.emit()
	await _frames(2)
	screen.open_blacksmith()
	await _shot("blacksmith")
	var forge: Control = screen.open_forge()
	await _shot("forge_from_town")
	forge.add_part("helm_of_chaos")
	forge.add_part("crown_of_dragontooth")
	await _frames(2)
	forge.next_filter()
	await _shot("forge_filter")
	screen.queue_free()
	await _frames(2)
	var artifacts: Control = load("res://ui/artifacts_screen.gd").new()
	artifacts.town_id = "castle"
	root.add_child(artifacts)
	await _frames(2)
	artifacts.next_filter()
	artifacts.next_filter()
	await _shot("artifacts_filter")
	artifacts.queue_free()
	await _frames(2)


func _seer(_save: Node, _rules: Script) -> void:
	var run := await _run()
	run.map_objects.place(run.map_objects.find("seers_hut"), run.hero.position)
	await _shot("seer_map")
	run.queue_free()
	await _frames(2)


func _portal(save: Node, _rules: Script) -> void:
	var portal: Control = load("res://ui/town_portal_window.gd").new(save.towns_unlocked(), "castle")
	root.add_child(portal)
	await _shot("town_portal")
	portal.queue_free()
	var cards: Script = load("res://ui/info_cards.gd")
	var holder := Control.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(holder)
	var card: Control = cards.spell_reference("town_portal")
	holder.add_child(card)
	card.position = Vector2(60, 60)
	var second: Control = cards.spell("town_portal", 1)
	holder.add_child(second)
	second.position = Vector2(660, 60)
	await _shot("town_portal_cards")
	holder.queue_free()
	await _frames(2)


func _level(_save: Node, _rules: Script) -> void:
	var run := await _run()
	run.experience.gain(run.experience.threshold(2))
	await _frames(8)
	var screen: Control = run.level_ups._level_screen
	var offers: Array = screen._offers.duplicate(true)
	offers[0]["to"] = 4
	offers[0]["from"] = 3
	screen.show_offers(offers)
	await _shot("level_up_ultimate")
	screen.show_offers(offers, "banish", [1])
	await create_timer(0.25).timeout
	await _shot("level_up_banish")
	await create_timer(0.6).timeout
	screen.show_offers(offers, "reroll", [0, 1])
	await create_timer(0.1).timeout
	await _shot("level_up_reroll")
	run.queue_free()
	await _frames(2)


func _guild(save: Node, rules: Script) -> void:
	save.add_building("castle", "mage_guild", {})
	save.add_building("castle", "mage_guild_2", {})
	for name: String in ["guild", "guild_ultimate"]:
		var guild: Control = load("res://ui/mage_guild_window.gd").new("castle")
		root.add_child(guild)
		guild.position = ((root.get_visible_rect().size - guild.size) / 2.0).floor()
		await _shot(name)
		guild.show_list("skills")
		await _shot(name + "_skills")
		guild.browser.closed.emit()
		guild.queue_free()
		await _frames(2)
		for town: String in rules.town_ids():
			save.add_building(town, rules.GRAIL, {})


func _quarter(save: Node, rules: Script) -> void:
	for town: String in rules.town_ids():
		save.add_building(town, rules.GRAIL, {})
	save.add_resource("gold", 999999)
	var parts := ["clover_of_fortune", "crest_of_valor", "bird_of_perception", "cards_of_prophecy"]
	for id: String in parts:
		save.add_artifact("castle", id)
	var forge: Control = load("res://ui/forge_window.gd").new()
	forge.town_id = "castle"
	root.add_child(forge)
	await _frames(2)
	forge.set_kind("quarter")
	for id: String in parts:
		forge.add_part(id)
	await _shot("forge_quarter")
	forge.set_kind("twin")
	forge.add_part(parts[0])
	forge.add_part(parts[1])
	await _shot("forge_twin")
	forge.queue_free()
	await _frames(2)


func _fold(save: Node, rules: Script) -> void:
	save.unlock_town("stronghold")
	save.add_artifact("stronghold", "centaurs_axe")
	for name: String in ["forge_narrow", "forge_wide"]:
		var forge: Control = load("res://ui/forge_window.gd").new()
		forge.town_id = "stronghold"
		root.add_child(forge)
		await _shot(name)
		forge.show_recipes(false)
		await _shot(name + "_folded")
		forge.queue_free()
		await _frames(2)
		save.add_building("castle", rules.GRAIL, {})
		save.add_building("stronghold", rules.GRAIL, {})


func _build(_save: Node, _rules: Script) -> void:
	for id: String in ["mage_guild", "blacksmith", "tavern", "marketplace", "dwelling_2", "city_hall", "griffin_bastion", "citadel"]:
		var window: Control = load("res://ui/build_window.gd").new("castle", id)
		root.add_child(window)
		await _shot("build_" + id)
		window.queue_free()
		await _frames(2)
		var card: Control = load("res://ui/info_cards.gd").building("castle", id)
		card.theme = load("res://ui/ui_kit.gd").theme()
		root.add_child(card)
		card.position = Vector2(40, 40)
		await _shot("card_" + id)
		card.queue_free()
		await _frames(2)


func _cards(save: Node, rules: Script) -> void:
	for building: Dictionary in rules.buildings("castle"):
		save.add_building("castle", building["id"], {})
	save.set_last_town("castle")
	var screen: Control = load("res://ui/towns.tscn").instantiate()
	root.add_child(screen)
	await _frames(6)
	if screen.grail_question != null:
		screen.grail_question.cancel_button.pressed.emit()
	await _frames(2)
	var window: Control = screen.show_creature("griffin")
	await _shot("creature_window")
	var role: Control = load("res://ui/components/creature_card.gd").role_card(
			load("res://ui/components/creature_card.gd").find("castle", "griffin"))
	role.theme = load("res://ui/ui_kit.gd").theme()
	root.add_child(role)
	role.position = Vector2(40, 40)
	var growth: Control = load("res://ui/components/creature_card.gd").growth_card("castle",
			load("res://ui/components/creature_card.gd").find("castle", "griffin"),
			load("res://scripts/allies/ally_growth.gd").weekly("castle", 3))
	growth.theme = role.theme
	root.add_child(growth)
	growth.position = Vector2(40, 240)
	await _shot("creature_role_growth")
	role.queue_free()
	growth.queue_free()
	window.close()
	await _frames(2)
	for id: String in ["archer", "swordsman"]:
		var other: Control = screen.show_creature(id)
		await _shot("creature_" + id)
		other.close()
		await _frames(2)
	screen.show_hero("orrin")
	await _shot("town_hero")
	screen.card_window.close()
	screen.queue_free()
	await _frames(2)


func _prestige(save: Node, rules: Script) -> void:
	for town: String in rules.town_ids():
		save.unlock_town(town)
		save.add_building(town, rules.GRAIL, {})
	var options: Control = load("res://ui/options.tscn").instantiate()
	root.add_child(options)
	await _shot("prestige_options")
	options.ask_prestige()
	await _shot("prestige_question")
	options.queue_free()
	await _frames(2)
	save.set_prestige(3)
	var menu: Control = load("res://ui/main_menu.tscn").instantiate()
	root.add_child(menu)
	await _shot("prestige_badge")
	menu.queue_free()
	await _frames(2)
	save.set_prestige(0)


func _turn(_save: Node, _rules: Script) -> void:
	var guild: Control = load("res://ui/mage_guild_window.gd").new("castle")
	root.add_child(guild)
	guild.show_list("spells")
	await _frames(2)
	guild.browser.turn(1)
	await create_timer(0.3).timeout
	await _shot("turn_page", 1)
	await create_timer(0.6).timeout
	await _shot("turn_done", 1)
	guild.queue_free()
	await _frames(2)


# The seven places of 2026-12-03 in two rows by the Hero, then the University's window.
func _places(_save: Node, _rules: Script) -> void:
	var run := await _run()
	var ids := ["witch_hut", "idol_of_fortune", "mystical_garden", "campfire", "skeleton", "warriors_tomb", "university"]
	for i in ids.size():
		var at: Vector2 = run.hero.position + Vector2(-330.0 + 165.0 * (i % 4), -150.0 if i < 4 else 170.0)
		run.map_objects.place(run.map_objects.find(ids[i]), at)
	await _shot("places")
	run.queue_free()
	await _frames(2)


func _victory(_save: Node, _rules: Script) -> void:
	var run := await _run()
	run._win()
	for i in 6:
		await create_timer(0.5).timeout
		await _shot("victory_%d" % i, 1)
	run.queue_free()
	await _frames(2)


# A run with Orrin, no creatures coming and the Hero unhurt.
func _run() -> Node:
	var run: Node = load("res://scenes/run.tscn").instantiate()
	root.add_child(run)
	run.start("orrin")
	run.set_spawning(false)
	run.hero.invulnerable = true
	await _frames(8)
	return run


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
