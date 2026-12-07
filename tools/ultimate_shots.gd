extends SceneTree
## Screenshots of Ultimate's first step (docs/ULTIMATE-PLAN.md): the scroll that
## floats over a new Grail building, the scroll read, the scrolls kept in the
## Grail building's window and the notice that the Grail buildings crumbled.
## Not run by the checks.
##     godot --path . --script tools/ultimate_shots.gd -- <out folder>
## Needs a window (not --headless). Uses its own save and settings files,
## removed at the end.

const SAVE_PATH := "user://ultimate_shots_save.json"
const SETTINGS_PATH := "user://ultimate_shots_settings.json"
const TOWN := "castle"

var _out := ""


# Reads the command line, uses its own save and settings, takes the shots, cleans up and quits.
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if not args.is_empty() else OS.get_user_data_dir().path_join("ultimate_shots")
	DirAccess.make_dir_recursive_absolute(_out)
	await process_frame
	var save := root.get_node("SaveData")
	save.path = SAVE_PATH
	save.settings_path = SETTINGS_PATH
	_remove_files()
	save.load_save()
	save.unlock_town(TOWN)
	save.add_grail(TOWN)

	var screen: Control = load("res://ui/towns.tscn").instantiate()
	root.add_child(screen)
	await _frames(4)
	screen.grail_question.ok_button.pressed.emit()
	# The new building has appeared and its outline has gone.
	await create_timer(2.6).timeout
	await _shot("1_floating_scroll")
	screen.floating_scroll.pressed.emit()
	await _shot("2_scroll_read")
	screen.scroll_reader.close()
	await _frames(2)
	var window: Control = screen.show_building("grail")
	await _shot("3_grail_window_scrolls")
	window.cancel_button.pressed.emit()
	screen.queue_free()
	await _frames(2)
	# Before the Forge is unlocked it only forges combination artifacts: nothing else shows.
	for part: String in ["charm_of_mana", "talisman_of_mana", "mystic_orb_of_mana"]:
		save.add_artifact(TOWN, part)
	var early_forge: Control = load("res://ui/forge_window.gd").new()
	early_forge.town_id = TOWN
	root.add_child(early_forge)
	await _shot("5_0_forge_before_unlock")
	early_forge.queue_free()
	await _frames(2)
	# Before Ultimate Skills are unlocked the skill browser has no row for them.
	var early: Control = load("res://ui/skill_browser.gd").new()
	root.add_child(early)
	await _frames(2)
	early.select("artillery")
	await _shot("9a_skill_browser_before")
	early.queue_free()
	await _frames(2)

	save.crumble_grails()
	screen = load("res://ui/towns.tscn").instantiate()
	root.add_child(screen)
	await _shot("4_crumbled_notice")
	save.mark_grails_crumbled_told()
	screen.queue_free()
	await _frames(2)
	await _forge_shots(save)
	await _skill_and_upgrade_shots(save)
	_remove_files()
	print("ultimate_shots: %d screenshots in %s" % [DirAccess.get_files_at(_out).size(), _out])
	quit()


# The Artifact Forge: a Twinfact on the anvil, a Quarterfact, and the Artifacts
# screen wearing what was forged.
func _forge_shots(save: Node) -> void:
	var rules: Script = load("res://scripts/town_rules.gd")
	save.add_building("castle", rules.GRAIL, {})
	save.add_building("tower", rules.GRAIL, {})
	save.add_resource("gold", 20000)
	save.add_artifact(TOWN, "skull_helmet")
	# With two Grail buildings only Twinfacts can be forged: one button, centred.
	var first: Control = load("res://ui/forge_window.gd").new()
	first.town_id = TOWN
	root.add_child(first)
	await _shot("5a_forge_twinfact_only")
	first.queue_free()
	await _frames(2)
	for town: String in ["rampart", "necropolis", "inferno"]:
		save.add_building(town, rules.GRAIL, {})
	for id: String in ["centaurs_axe", "blackshard_of_the_dead_knight", "greater_gnolls_flail",
			"ogres_club_of_havoc", "sword_of_hellfire", "titans_gladius", "skull_helmet", "helm_of_chaos",
			"clover_of_fortune", "cards_of_prophecy", "ladybird_of_luck", "badge_of_courage",
			"charm_of_mana", "talisman_of_mana", "mystic_orb_of_mana", "centaurs_axe"].slice(0, 6) + ["helm_of_chaos",
			"clover_of_fortune", "cards_of_prophecy", "ladybird_of_luck", "badge_of_courage",
			"charm_of_mana", "talisman_of_mana", "mystic_orb_of_mana", "centaurs_axe"]:
		save.add_artifact(TOWN, id)
	var forge: Control = load("res://ui/forge_window.gd").new()
	forge.town_id = TOWN
	root.add_child(forge)
	await _frames(2)
	forge.add_part("skull_helmet")
	forge.add_part("helm_of_chaos")
	await _shot("5_forge_twinfact")
	forge.forge()
	await create_timer(0.25).timeout
	await _shot("5b_twinfact_parts_flying")
	await create_timer(0.3).timeout
	await _shot("5c_twinfact_forged")
	await create_timer(1.5).timeout
	forge.set_kind("quarter")
	for id: String in ["centaurs_axe", "blackshard_of_the_dead_knight", "greater_gnolls_flail", "sword_of_hellfire"]:
		forge.add_part(id)
	await _shot("6_forge_quarterfact")
	var quarter: String = forge.forge()
	await create_timer(0.2).timeout
	await _shot("6b_quarterfact_parts_flying")
	await create_timer(0.3).timeout
	await _shot("6c_quarterfact_forged")
	await create_timer(1.5).timeout
	forge.set_kind("quarter")
	for id: String in ["clover_of_fortune", "cards_of_prophecy", "ladybird_of_luck", "badge_of_courage"]:
		forge.add_part(id)
	forge.forge()
	await create_timer(2.2).timeout
	forge.select(quarter)
	await _shot("7_forge_trash")
	# Each Town's own two Heroes cast: three more Towns' side by side.
	var stage := Control.new()
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(stage)
	var places := {"necropolis": Vector2(220, 520), "tower": Vector2(640, 520), "conflux": Vector2(1060, 520)}
	for town: String in places:
		var at: Vector2 = places[town]
		stage.add_child(load("res://ui/forge_animation.gd").new(
				["centaurs_axe", "skull_helmet"], [at + Vector2(-70, -150), at + Vector2(30, -150)], at,
				"twin:centaurs_axe+skull_helmet", town))
	await create_timer(0.25).timeout
	await _shot("6d_casters_of_other_towns")
	stage.queue_free()
	await _frames(2)
	forge.queue_free()
	await _frames(2)
	var screen: Control = load("res://ui/artifacts_screen.gd").new()
	screen.town_id = TOWN
	root.add_child(screen)
	await _frames(2)
	for id: String in save.artifacts(TOWN):
		if id.begins_with("twin:") or id.begins_with("quarter:"):
			screen.put_on(id)
	await _shot("8_artifacts_screen_forged")
	# The Blacksmith's Forge button, with Pandora's Box now that Quarterfacts are unlocked.
	var smith: Control = load("res://ui/blacksmith_window.gd").new()
	root.add_child(smith)
	smith.position = ((root.get_visible_rect().size - smith.size) / 2.0).floor()
	load("res://ui/forge_window.gd").mark_button(smith.add_forge_button())
	await _shot("8c_blacksmith_forge_button")
	smith.queue_free()
	await _frames(2)
	screen.next_filter()
	await _shot("8b_artifacts_screen_filter")
	screen.queue_free()
	await _frames(2)


# Ultimate Skills in the skill browser, and Ultimate Upgrades in the Mage Guild.
func _skill_and_upgrade_shots(save: Node) -> void:
	var rules: Script = load("res://scripts/town_rules.gd")
	var browser: Control = load("res://ui/skill_browser.gd").new()
	root.add_child(browser)
	await _frames(2)
	browser.select("artillery")
	# Not yet had at Ultimate in a run: what it does there stays hidden.
	await _shot("9b_ultimate_skill_unseen")
	browser.queue_free()
	await _frames(2)
	save.mark_ultimate_seen("skills", "artillery")
	browser = load("res://ui/skill_browser.gd").new()
	root.add_child(browser)
	await _frames(2)
	browser.select("artillery")
	await _shot("9_ultimate_skill_browser")
	browser.queue_free()
	await _frames(2)
	# The Mage Guild before Ultimate Upgrades: the game's layout, rolled scrolls unnamed.
	save.add_building(TOWN, "mage_guild", {})
	var before: Control = load("res://ui/mage_guild_window.gd").new(TOWN)
	root.add_child(before)
	before.position = ((root.get_visible_rect().size - before.size) / 2.0).floor()
	await _shot("10a_mage_guild_before")
	before.queue_free()
	await _frames(2)
	for town: String in rules.town_ids():
		save.add_building(town, rules.GRAIL, {})
	save.add_resource("gold", 20000)
	var guild: Control = load("res://ui/mage_guild_window.gd").new(TOWN)
	root.add_child(guild)
	guild.position = ((root.get_visible_rect().size - guild.size) / 2.0).floor()
	await _frames(2)
	guild.buy_upgrade("attack")
	guild.buy_upgrade("attack")
	guild.buy_upgrade("knowledge")
	await _shot("10_ultimate_upgrades")
	guild.pick_upgrade("attack")
	await _shot("11_ultimate_upgrade_question")
	guild.queue_free()
	await _frames(2)
	# An Ultimate spell's card, and every scroll in a Grail building's window:
	# Bloodlust not yet had at Ultimate in a run, Slow had.
	save.mark_ultimate_seen("spells", "slow")
	var cards: Script = load("res://ui/info_cards.gd")
	var holder := Control.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(holder)
	var card: Control = cards.spell_reference("bloodlust")
	holder.add_child(card)
	card.position = Vector2(60, 60)
	var second: Control = cards.spell_reference("slow")
	holder.add_child(second)
	second.position = Vector2(660, 60)
	await _shot("12_ultimate_spell_cards")
	holder.queue_free()
	await _frames(2)
	for town: String in ["tower", "rampart", "necropolis"]:
		save.unlock_town(town)
	var portal: Control = load("res://ui/town_portal_window.gd").new(save.towns_unlocked(), "necropolis")
	root.add_child(portal)
	await _shot("14_town_portal")
	portal.queue_free()
	await _frames(2)
	# New Game's Hero list once a Hero has ridden to another Town: one more row.
	save.free_hero("sandro")
	save.free_hero("orrin")
	save.set_hero_town("sandro", "castle")
	var lobby: Control = load("res://ui/hero_select.tscn").instantiate()
	root.add_child(lobby)
	await _frames(3)
	lobby.select("sandro")
	lobby.open_picker()
	await _shot("16_moved_hero_in_list")
	lobby.queue_free()
	await _frames(2)
	var moved_card: Control = load("res://ui/hero_pick.gd").hero_card("sandro")
	var card_holder := Control.new()
	card_holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(card_holder)
	card_holder.add_child(moved_card)
	moved_card.position = Vector2(380, 120)
	await _shot("16b_moved_hero_card")
	card_holder.queue_free()
	save.set_hero_town("sandro", "")
	await _frames(2)
	holder = Control.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(holder)
	var spots: Array[Vector2] = [Vector2(40, 10), Vector2(660, 10), Vector2(40, 370), Vector2(660, 370)]
	var shown: Array[String] = ["fireball", "destroy_undead", "teleport", "clone"]
	for id in shown:
		save.mark_ultimate_seen("spells", id)
	for i in shown.size():
		var one: Control = cards.spell_reference(shown[i])
		holder.add_child(one)
		one.position = spots[i]
	await _shot("15_more_spell_cards")
	holder.queue_free()
	await _frames(2)
	var screen: Control = load("res://ui/towns.tscn").instantiate()
	root.add_child(screen)
	await _frames(4)
	screen.show_building("grail")
	await _shot("13_all_scrolls")
	screen.queue_free()
	await _frames(2)


# Saves the window as <name>.png in the out folder, after a few frames.
func _shot(name: String) -> void:
	await _frames(8)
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
