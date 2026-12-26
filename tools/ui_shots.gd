extends "res://tools/window_shots.gd"
## Pictures of the game's screens in set states, for a before and after of a UI
## change: the HUD, the level-up window, the Hero screen, the end screen, New
## Game, the Town's windows, every map place's window and the Spell Book. Run it
## on two versions (tools\ui-shots.ps1) and lay the pictures side by side
## (tools/compare_shots.py). Not run by the checks.
##     godot --path . --script tools/ui_shots.gd -- <out folder> [--seed=7] [set ...]
## Sets: hud level_up hero end new_game town places spell_book skills spells artifacts options creatures browsers chances scores menu ground arrows siege_won siege_walls siege_gates shroud market; none named is
## all of them. A picture is named <set>_<what>.png. Needs a window (not
## --headless). With --seed the map under the windows is the same every time,
## so two versions differ only where the change is. Uses window_shots' own save
## and settings files, removed at the end. The mouse is never moved: a hover is
## an input event of the script's own.

const SETS := ["hud", "level_up", "hero", "end", "new_game", "town", "places", "spell_book", "skills", "spells", "artifacts", "options", "creatures", "browsers", "chances", "scores", "menu", "ground", "arrows", "siege_won", "siege_walls", "siege_gates", "shroud", "market"]
const VIEW := Rect2i(0, 0, 1280, 720)
## How wide the HUD's panel is, cut out and doubled as <name>_panel.png.
const PANEL_WIDTH := 198
const HUD_SPELLS := ["magic_arrow", "lightning_bolt", "slow", "cure", "bless", "fireball", "ice_bolt", "stone_skin"]
const HUD_SKILLS := ["offense", "archery", "wisdom", "logistics", "leadership", "luck", "armorer", "tactics", "estates"]
const HUD_ALLIES := ["pikeman", "archer", "griffin", "swordsman", "monk", "cavalier", "angel"]
## Places whose window shows only once their guards are beaten or they give at once.
const PLACES_GIVEN := ["naga_bank", "dragon_utopia", "crypt", "star_axis", "arena", "mercenary_camp"]

var _console: Node
var _set := ""


# Takes the named sets' pictures (all without a name), each from a new save.
func _initialize() -> void:
	var args := Array(OS.get_cmdline_user_args()).filter(func(arg: String) -> bool: return not arg.begins_with("--"))
	_out = args[0] if not args.is_empty() else OS.get_user_data_dir().path_join("ui_shots")
	DirAccess.make_dir_recursive_absolute(_out)
	var wanted: Array = args.slice(1)
	for name: String in wanted:
		if not name in SETS:
			print("ui_shots: no set '%s'; the sets are %s" % [name, " ".join(SETS)])
			quit(1)
			return
	for name: String in SETS:
		if wanted.is_empty() or name in wanted:
			_set = name
			await _prepare()
			_try_art()
			_console = root.get_node("DebugConsole")
			# Seeded anew, so a set shows the same whether or not others ran before it.
			root.get_node("Rng").start_run()
			# The window is often not the one in front: no System Options over the pictures.
			root.get_node("Settings").pause_on_focus_loss = false
			await call("_set_" + name)
	_remove_files()
	var pictures := Array(DirAccess.get_files_at(_out)).filter(func(file: String) -> bool: return file.ends_with(".png"))
	print("ui_shots: %d pictures in %s" % [pictures.size(), _out])
	quit()


# --art=<folder>: its pictures stand in for the imported ones of the same id,
# to see new art before it is imported into the folder every checkout shares.
func _try_art() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--art="):
			_try_folder(arg.trim_prefix("--art=").replace(char(92), "/"), "ui")
			load("res://ui/ui_kit.gd").reload()


func _try_folder(folder: String, inside: String) -> void:
	var assets := root.get_node("AssetDB")
	for file: String in DirAccess.get_files_at(folder.path_join(inside)):
		if file.ends_with(".png"):
			var id := inside.path_join(file.get_basename())
			assets._textures[id] = ImageTexture.create_from_image(Image.load_from_file(folder.path_join(id + ".png")))
			assets._has_art[id] = true
	for name: String in DirAccess.get_directories_at(folder.path_join(inside)):
		_try_folder(folder, inside.path_join(name))


# The Black Market at three moments of its Relics' glints, with one of them
# picked, and with that one and another sold.
func _set_market() -> void:
	root.get_node("SaveData").add_resource("gold", 999999)
	var run := await _run()
	run.map_objects.place(run.map_objects.find("black_market"), run.hero.position)
	await _frames(SETTLE_FRAMES)
	for moment: String in ["a", "b", "c"]:
		await _shot(moment)
		await _frames(30)
	var market: Control = run.places.place_shop().get_child(1).get_child(0)
	market.pick_wanted(7)
	await _frames(3)
	await _shot("picked")
	market.buy()
	market.pick_wanted(1)
	market.buy()
	await _frames(3)
	await _shot("sold")
	await _free(run)


# Snowy ground as drawn, and with Less white snow.
func _set_ground() -> void:
	var settings := root.get_node("Settings")
	settings.less_white_snow = false
	var run := await _run()
	_do("snow go")
	await _frames(SETTLE_FRAMES)
	await _shot("snow")
	settings.less_white_snow = true
	await _frames(12)
	await _shot("snow_less_white")
	# An icy river, and a snowy mountain whose middle stands on other ground, where the map has them.
	for river: Dictionary in run.map.rivers:
		if river["kind"] == "icy":
			run.hero.position = run.map.middle_of(river["cells"][river["cells"].size() / 2])
			await _frames(SETTLE_FRAMES)
			await _shot("snow_river")
			break
	for piece: Dictionary in run.map.scenery:
		var middle: Vector2i = piece["rect"].position + piece["rect"].size / 2
		if (piece["id"] as String).contains("avlmtsn") and run.map.terrain_of(middle) != "snow":
			run.hero.position = run.map.middle_of(middle) + Vector2(0, 100)
			await _frames(SETTLE_FRAMES)
			await _shot("snow_mountain")
			break
	settings.less_white_snow = false
	await _free(run)


# A castle taken: the treasure on its way, and lying there.
func _set_siege_won() -> void:
	var run := await _run()
	run.hero.invulnerable = true
	_do("siege_flag keep")
	_do("garrison wake")
	await _frames(SETTLE_FRAMES)
	_do("siege_flag raise")
	await _frames(75)
	await _shot("hop")
	await _frames(75)
	await _shot("lies")
	await _free(run)


# Each Town's castle from inside its west gate and by its bottom corner, whole
# and with every wall broken, so gaps in its ground show.
func _set_siege_walls() -> void:
	var rules: GDScript = load("res://scripts/siege/siege_rules.gd")
	for town: String in rules.towns():
		rules.town_choice = town
		var run := await _run()
		var castle: Node = run.siege_castle()
		_do("garrison clear")
		for look: Array in [["whole", 0], ["broken", 2]]:
			for section: String in run.map.siege_ground.sections:
				castle.set_state(section, look[1])
			run.hero.position = run.map.siege_point(Vector2(700, 400))
			await _frames(SETTLE_FRAMES)
			await _shot("%s_%s" % [town, look[0]])
		await _free(run)
	rules.town_choice = ""


# Each Town's gates with their drawbridges half raised, then down with the Hero on
# the west one and before the east one, for the chain in front.
func _set_siege_gates() -> void:
	var rules: GDScript = load("res://scripts/siege/siege_rules.gd")
	for town: String in rules.towns():
		rules.town_choice = town
		var run := await _run()
		var castle: Node = run.siege_castle()
		_do("garrison clear")
		var bridge: Dictionary = rules.read()["pieces"].filter(func(piece: Dictionary) -> bool: return piece.has("bridge"))[0]
		var at := Vector2(bridge["at"][0], bridge["at"][1])
		run.hero.position = run.map.siege_point(at + Vector2(52, 78))
		castle.set_open("gate_west", true)
		castle.set_open("gate_east", true)
		var swinging: Dictionary = castle.get("_swinging") if "_swinging" in castle else {}
		for gate: String in swinging:
			swinging[gate] = INF
		await _frames(SETTLE_FRAMES)
		await _shot("%s_half" % town)
		for gate: String in swinging:
			swinging[gate] = 0.0
		await _frames(SETTLE_FRAMES)
		await _shot("%s_open" % town)
		await _free(run)
	rules.town_choice = ""


# Looking with the minimap at the edge of the seen land, at unseen land, and at
# seen land with a ragged border and single tiles, for every kind of edge.
func _set_shroud() -> void:
	var run := await _run()
	var minimap: Control = run._hud.minimap
	var hero_at: Vector2 = minimap.to_minimap(run.hero.position)
	for at: Array in [["edge", Vector2(16, 6)], ["unseen", Vector2(45, 30)]]:
		minimap._start_peek(hero_at + (at[1] as Vector2))
		await _frames(SETTLE_FRAMES)
		await _shot(at[0])
		minimap._end_peek()
	# Away from the Hero, round whom all is seen again at once.
	var away := hero_at + Vector2(-35, 25)
	var middle: Vector2i = run.map.cell_at(minimap.to_world(away))
	for y in range(-14, 14):
		for x in range(-20, 20):
			var cell := middle + Vector2i(x, y)
			if run.map.has_cell(cell):
				var seen: bool = hash([x, y]) % 5 < 2 if absi(x) > 5 else x * x + y * y < 90
				minimap._explored[cell.y * run.map.size + cell.x] = 1 if seen else 0
	minimap._start_peek(away)
	await _frames(SETTLE_FRAMES)
	await _shot("ragged")
	minimap._end_peek()
	await _free(run)


# The Cartographer's window, then its arrows to the Grail and three Seer's
# treasures, and the X beside the Hero.
func _set_arrows() -> void:
	var run := await _run()
	run.map_objects.place(run.map_objects.find("cartographer"), run.hero.position)
	await _frames(6)
	await _shot("cartographer")
	run.answer_place("map")
	await _frames(12)
	await _shot("all")
	var spots: Array = run.buried_treasures()
	print("ui_shots: arrows to %d treasures" % spots.size())
	run.hero.position = spots[-1] + Vector2(70, 30)
	await _shot("cross")
	await _free(run)


# The HUD at the start, half filled, full, with a third row and with a secondary Hero;
# its right-click cards and hover boxes.
func _set_hud() -> void:
	var save := root.get_node("SaveData")
	save.unlock_town("castle")
	for id: String in ["orrin", "rion"]:
		save.free_hero(id)
	var run := await _run("orrin")
	await _hud_shot("start")
	_hud_fill(3, 4, 3)
	run.experience.gain(run.experience.threshold(2) * 0.6)
	_do("hurt 37")
	await _hud_shot("mid")
	_hud_fill(6, 6, 7)
	await _hud_shot("full")
	await _hud_cards(run)
	await _hud_hovers(run)
	await _wear_ironfist()
	await _hud_shot("ten_spells")
	await _hud_gamepad(run)
	await _free(run)

	_do("research castle all")
	run = await _run("orrin")
	_hud_fill(6, 8, 7)
	_do("hurt 60")
	await _hud_shot("third_row")
	await _free(run)

	_do("grail_buildings 6")
	_do("secondary_hero orrin rion")
	run = await _run("orrin")
	_hud_fill(5, 5, 5)
	await _hud_shot("secondary")
	await _hover(run._hud.secondary_box, "hover_secondary")
	_hud_fill(6, 5, 7)
	await _wear_ironfist()
	await _hud_shot("secondary_ten_spells")
	await _free(run)
	await _hud_late()
	await _hud_finds()
	await _hud_windows()


# The keys the panel names while a gamepad is in use.
func _hud_gamepad(run: Node) -> void:
	if not ResourceLoader.exists("res://scripts/input_bindings.gd"):
		return
	var bindings: Script = load("res://scripts/input_bindings.gd")
	bindings.pad_in_use = true
	bindings.revision += 1
	await _hud_shot("gamepad")
	await _hover(run._hud.dig_button, "gamepad_hover_dig")
	bindings.pad_in_use = false
	bindings.revision += 1


# Far into a run: full stacks of thousands, a full purse, a boss and its mini
# boss near, blows landing, the texts at the top of the map, what enemies'
# abilities left on everyone, a siege, and the Hero falling.
func _hud_late() -> void:
	_do("secondary_hero orrin none")
	var run := await _run("orrin")
	run.hero.invulnerable = true
	_hud_fill(6, 6, 7)
	for tier in range(1, 8):
		run.allies._stacks[tier] = [23456.0, 9876.0, 4321.0, 2468.0, 1234.0, 987.0, 321.0][tier - 1]
	for resource: String in run._hud._amounts:
		root.get_node("SaveData").add_resource(resource, 1234567 if resource == "gold" else 4321)
		run.resources.collected[resource] = 234567 if resource == "gold" else 1321
	var Factory: Script = load("res://scripts/enemy_factory.gd")
	var content := root.get_node("ContentFilter")
	var find := func(id: String) -> Dictionary:
		return content.all_creatures().filter(func(raw: Dictionary) -> bool: return raw["id"] == id)[0]
	_do("set_day 59")
	await _hud_shot("late_week")
	_do("kill_all")
	run.announce("Week of the Ogre Mage\nAn Ancient Behemoth boss approaches\nVictory goal: 1840 of 2500")
	await _hud_shot("week_lines")
	await create_timer(1.0).timeout
	run._announced_at = -INF
	run.announce("You found the Pendant of Dispassion. It goes to the Necropolis collection")
	await _hud_shot("long_line")
	run._announced_at = -INF
	run.announce("Victory goal: Defeat 150 creatures of level 5 or higher (in place of surviving to the last Day)")
	await _hud_shot("longest_line")
	run._announced_until = 0.0
	var boss: Node2D = run.spawn_creature(Factory.create_boss(find.call("black_dragon"), 3, true, 9), run.hero.position + Vector2(230, -60))
	var mini: Node2D = run.spawn_creature(Factory.create_mini_boss(find.call("ogre_mage"), 9), run.hero.position + Vector2(-240, 40))
	await _frames(20)
	boss.take_damage(boss.max_hp * 0.38, true)
	mini.take_damage(mini.max_hp * 0.69, true)
	run.effects.creature_hit(boss, 12345)
	run.effects.creature_hit(mini, 987)
	run.resources.pick_up("gold", 1250)
	run.resources.pick_up("crystal", 5)
	for ability: String in ["curse", "poison", "disease", "weakness"]:
		_do("afflict " + ability)
	_do("afflict aging creatures")
	_do("afflict curse creatures")
	run.announce("A mighty Ogre Mage approaches")
	await _hud_shot("fight")
	_do("kill_all")
	run.hero.effects.clear()
	run._announced_until = 0.0
	_do("snow go")
	await _frames(SETTLE_FRAMES)
	run.announce("Week of the Ogre Mage\nAn Ancient Behemoth boss approaches\nVictory goal: 1840 of 2500")
	run.tactics.freeze(8.0)
	run.effects.stat_changed("morale", 1)
	run.hero_note.show_text("No creatures to upgrade")
	await _hud_shot("snow_week")
	_do("kill_all")
	run.hero.effects.clear()
	run._announced_until = 0.0
	_do("siege")
	await _frames(SETTLE_FRAMES)
	_do("garrison wake")
	await _hud_shot("siege")
	run.hero.hp = run.hero.max_hp() * 0.12
	await _hud_shot("low_life")
	_do("death_scene")
	await _frames(40)
	_save(_view(), "falls")
	await _free(run)


# Several artifacts picked up at once, some with no slot left for them, and the
# helpful spells on the Hero and their creatures, beside what enemies left on them.
func _hud_finds() -> void:
	var run := await _run("orrin")
	run.hero.invulnerable = true
	_hud_fill(0, 6, 7)
	for id: String in ["bless", "stone_skin", "fire_shield", "haste", "prayer"]:
		_do("give_spell " + id)
	for i in 2:
		_do("level_spell bless")
	for id: String in run.hero.spellbook.ids():
		run.hero.spellbook.get_spell(id).cast()
	for ability: String in ["curse", "poison"]:
		_do("afflict " + ability)
	run._announced_until = 0.0
	for id: String in ["centaurs_axe", "blackshard_of_the_dead_knight", "greater_gnolls_flail", "sword_of_hellfire"]:
		run._take_dug_artifact(id)
	await _hud_shot("finds")
	run._announced_until = 0.0
	run._take_dug_artifact("titans_gladius")
	await _hud_shot("find")
	await _free(run)


# The windows opened from the run itself: System Options with a Tavern's victory goal and
# its question, the puzzle map untouched, half and whole, and the Seer's map.
func _hud_windows() -> void:
	root.get_node("SaveData").set_tavern_goal("defeat_high_level", "also")
	var run := await _run("orrin")
	run.hero.invulnerable = true
	print("ui_shots: the quest is %s" % [run.victory_goal.goal])
	run.open_system_options()
	await _shot("system_options")
	run._options.options.main_menu_requested.emit()
	await _shot("system_options_ask")
	run._close_system_options()
	_do("tavern clear")
	for visited: int in [0, 3, 99]:
		_do("puzzle %d" % visited)
		await create_timer(2.5).timeout
		await _shot("puzzle_%d" % visited)
		run.places._close_puzzle()
		await _frames(4)
	run.map_objects.place(run.map_objects.find("seers_hut"), run.hero.position)
	await create_timer(1.0).timeout
	await _shot("seer_map")
	run.answer_place("")
	await _frames(12)
	await _hud_shot("seer_buried")
	await _free(run)


# That many spells, secondary skills (at mixed levels) and creatures for the Hero.
func _hud_fill(spells: int, skills: int, allies: int) -> void:
	for id: String in HUD_SPELLS.slice(0, spells):
		_do("give_spell " + id)
	for i in skills:
		for times in 1 + i % 4:
			_do("give_skill " + HUD_SKILLS[i])
	for id: String in HUD_ALLIES.slice(0, allies):
		_do("give_ally " + id)


# Puts on the Ironfist of the Ogre, whose four spells come beside the Hero's six.
func _wear_ironfist() -> void:
	_do("give_artifact ironfist_of_the_ogre")
	await _frames(4)


# The whole view, and the HUD's panel alone at twice its size.
func _hud_shot(name: String) -> void:
	await _frames(12)
	var image := _view()
	_save(image, name)
	var panel := image.get_region(Rect2i(image.get_width() - PANEL_WIDTH, 0, PANEL_WIDTH, image.get_height()))
	panel.resize(panel.get_width() * 2, panel.get_height() * 2, Image.INTERPOLATE_NEAREST)
	_save(panel, name + "_panel")


# Each kind of right-click card on the HUD, cut to the card.
func _hud_cards(run: Node) -> void:
	var hud: Control = run._hud
	var wanted := {
		"spell_0": hud.spell_row.get_child(0), "spell_2": hud.spell_row.get_child(2),
		"skill_0": hud.skill_row.get_child(0), "skill_1": hud.skill_row.get_child(1),
		"minimap": hud.minimap, "bar_xp": hud.experience_bar, "bar_hp": hud.health_bar, "mana": hud.mana_area,
		"morale": hud._morale_icon, "luck": hud._luck_icon, "army_0": hud._army[0], "army_6": hud._army[6],
		"resource_0": hud.resource_bar.spots[0], "resource_6": hud.resource_bar.spots[6]}
	var others := 0
	for control: Control in hud.find_children("*", "Control", true, false):
		if control.has_meta(&"info_content") and not control in wanted.values() \
				and not control.get_parent() in [hud.spell_row, hud.skill_row] \
				and not hud._army.any(func(box: Control) -> bool: return box == control) \
				and not control in hud.resource_bar.spots:
			wanted["other_%d" % others] = control
			others += 1
	for name: String in wanted:
		await _card(hud, wanted[name], "card_" + name)


# The mouse over the HUD's buttons that say something.
func _hud_hovers(run: Node) -> void:
	var hud: Control = run._hud
	await _hover(hud.puzzle_button, "hover_puzzle")
	await _hover(hud.dig_button, "hover_dig")
	hud.show_grail(true, false, true)
	await _frames(3)
	await _hover(hud.grail_icon, "hover_grail")


# The level-up window of a new Hero and of one far on, with each offer's card.
func _set_level_up() -> void:
	var save := root.get_node("SaveData")
	save.unlock_town("castle")
	save.unlock_town("tower")
	for id: String in ["orrin", "solmyr"]:
		save.free_hero(id)
	await _level_ups("orrin", "orrin", 1, [])
	_do("research castle all")
	_do("research tower all")
	_do("grail_buildings 6")
	await _level_ups("solmyr", "solmyr", 2, ["wisdom", "wisdom", "wisdom", "sorcery", "sorcery", "sorcery"])
	# Two spells learned beside the Ironfist's four.
	root.get_node("Settings").level_up_spells = true
	await _level_ups("ironfist", "orrin", 2, ["wisdom"], true)
	await _level_offers()
	await _chest_shots()
	await _favored_shots()


# The level-up window with offers set by hand: long names, Ultimate levels, one
# choice, a spell as the extra, and Reroll and Banish used up.
func _level_offers() -> void:
	root.get_node("Settings").level_up_spells = false
	var run := await _run("solmyr")
	_do("level_up")
	await _frames(40)
	var screen: Control = run.level_ups._level_screen
	var skill := func(id: String, title: String, to: int) -> Dictionary:
		return {"kind": "skill", "id": id, "name": title, "from": to - 1, "to": to,
				"icon": "skill/" + id + ["", "_advanced", "_expert", "_ultimate"][to - 1]}
	var bolt := {"kind": "spell", "id": "chain_lightning", "name": "Chain Lightning", "from": 1, "to": 2,
			"icon": "spell/chain_lightning"}
	for entry: Array in [
			["ultimate", [skill.call("ballistics", "Ballistics", 4), skill.call("diplomacy", "Diplomacy", 4)]],
			["three", [skill.call("intelligence", "Intelligence", 2), skill.call("necromancy", "Necromancy", 4), bolt]],
			["two_and_spell", [skill.call("pathfinding", "Pathfinding", 2), bolt]],
			["one", [skill.call("resistance", "Resistance", 3)]]]:
		screen.show_offers(entry[1])
		await _shot("offers_" + entry[0])
	screen.show_offers([skill.call("wisdom", "Wisdom", 1), skill.call("archery", "Archery", 1)])
	await _hover(screen.reroll_button, "reroll_hover", 300)
	screen.set_charges({"rerolls": 0, "banishes": 0, "can_reroll": true, "can_banish": true, "single": false})
	await _shot("offers_none_left")
	screen.set_charges({"rerolls": 3, "banishes": 0, "can_reroll": true, "can_banish": false, "single": false})
	await _shot("offers_only_reroll")
	await _free(run)
	# Impossible+35: a primary skill lost beside the one gained.
	run = await _run("solmyr")
	_do("impossible_plus 35")
	_do("level_up")
	await _frames(40)
	await _shot("primary_lost")
	await _free(run)
	_do("impossible_plus 0")
	root.get_node("Settings").difficulty = "normal"


# A treasure chest's window: an early one, a late one with the Experience picked, and the check mark next.
func _chest_shots() -> void:
	var run := await _run("orrin")
	for entry: Array in [["chest", 1000, 500], ["chest_late", 20000, 1234567]]:
		var window: Control = load("res://ui/chest_window.gd").new()
		window.setup(entry[1], entry[2])
		run._ui.add_child(window)
		if entry[0] == "chest_late":
			window.cards["experience"].pressed.emit()
		await _shot(entry[0])
		run._ui.remove_child(window)
		window.queue_free()
	await _free(run)


# New Game's favored skill window: none favored, one, and one the class can't learn.
func _favored_shots() -> void:
	var save := root.get_node("SaveData")
	for entry: Array in [["none", ""], ["one", "logistics"], ["other_class", "necromancy"]]:
		save.set_favored_skill("castle", entry[1])
		var window: Control = load("res://ui/favored_skill_window.gd").new("castle", "knight")
		root.add_child(window)
		window.first_spot().grab_focus()
		await _shot("favored_" + entry[0])
		await _free(window)


# Levels that Hero up that many times: the window, the second offer picked, the cards.
func _level_ups(name: String, hero: String, times: int, skills: Array, ironfist := false) -> void:
	var run := await _run(hero)
	if ironfist:
		_hud_fill(2, 0, 0)
		await _wear_ironfist()
	for skill: String in skills:
		_do("give_skill " + skill)
	for time in times:
		_do("level_up")
		await _frames(40)
		var screens: Array = root.find_children("*", "Control", true, false).filter(func(node: Node) -> bool:
			return node.get_script() != null and String(node.get_script().resource_path).ends_with("level_up_screen.gd"))
		if screens.is_empty():
			print("ui_shots: no level-up window for ", name)
			continue
		var screen: Control = screens[0]
		var window: Control = screen._window_art
		var wide := Rect2i(0, int(window.get_global_rect().position.y) - 26, VIEW.size.x,
				int(window.get_global_rect().size.y) + 52).intersection(VIEW)
		_save(_view().get_region(wide), "%s_%d" % [name, time])
		if screen._cards.size() > 1:
			screen._cards[1].pressed.emit()
			await _frames(6)
			_save(_view().get_region(wide), "%s_%d_second" % [name, time])
			screen._cards[0].pressed.emit()
			await _frames(4)
		for i in screen._cards.size():
			await _card(screen, screen._cards[i], "%s_%d_card_%d" % [name, time, i])
		screen.chosen.emit(screen._offers[0])
		await _frames(20)
	await _free(run)


# The Hero screen of a new Hero and of one with skills, creatures, artifacts and war machines.
func _set_hero() -> void:
	var run := await _run()
	run.open_hero_screen()
	await _shot("start")
	await _free(run)

	run = await _run()
	for skill: String in ["offense", "offense", "archery", "armorer", "armorer", "armorer", "logistics", "luck", "luck",
			"first_aid"]:
		_do("give_skill " + skill)
	for id: String in ["lich", "vampire", "black_knight", "bone_dragon"]:
		_do("give_ally " + id)
	for id: String in ["centaurs_axe", "shield_of_the_dwarven_lords", "helm_of_the_alabaster_unicorn", "ring_of_vitality",
			"cape_of_conjuring", "boots_of_speed", "clover_of_fortune", "badge_of_courage", "crest_of_valor",
			"glyph_of_gallantry", "speculum", "spyglass"]:
		_do("give_artifact " + id)
	for id: String in ["ballista", "ammo_cart", "first_aid_tent"]:
		run.debug._command_war_machine(id)
	_do("hurt 37")
	run.experience.experience = 12345
	await _frames(4)
	run.open_hero_screen()
	await _shot("full")
	# A stack's window, and Luck with a Devil on the map.
	run.allies.army_ally("skeleton").add_buff("shots", {"attack": 3.0, "slow_bonus": 0.15}, 60.0)
	var stack: Control = run._hero_screen.open_creature("skeleton")
	await _shot("creature")
	stack.close()
	await _frames(2)
	var abilities: Script = load("res://scripts/enemy_abilities.gd")
	abilities._living["lowers_luck"] = 1
	await _made_card(run._hero_screen, load("res://ui/info_cards.gd").morale_luck("luck", run.hero, run.allies), "luck_devils")
	abilities._living.erase("lowers_luck")
	run._hero_screen.closed.emit()
	# What enemies left on the Hero, under the backpack; too many for the seconds.
	run.hero.effects.apply("curse", "Cursed", 3.0)
	run.hero.effects.apply("poison", "Poisoned", 5.0, [], 3)
	run.hero.effects.apply("poison", "Poisoned", 5.0, [], 3)
	run.open_hero_screen()
	await _shot("effects")
	run._hero_screen.closed.emit()
	for pair: Array in [["disease", "Diseased"], ["weakness", "Weakened"], ["slow", "Slowed"], ["binding", "Bound"]]:
		run.hero.effects.apply(pair[0], pair[1], 8.0)
	run.open_hero_screen()
	await _shot("effects_many")
	await _free(run)

	run = await _run()
	_hud_fill(6, 0, 0)
	await _wear_ironfist()
	run.open_hero_screen()
	await _shot("ten_spells")
	await _free(run)
	await _hero_late()


# The Hero screen late in a long run: every number big, every box full, the
# backpack scrolled, a combination artifact's locks, Town upgrades and two specialties.
func _hero_late() -> void:
	var save := root.get_node("SaveData")
	_do("grail_buildings 9")
	# Two upgrades first, named in full.
	for skill: String in ["attack", "knowledge"]:
		save.add_ultimate_upgrade("necropolis", skill, {})
	var early := await _run()
	early.open_hero_screen()
	await _shot("two_upgrades")
	await _free(early)
	for skill: String in ["attack", "defense", "spell_power", "knowledge"]:
		for time in 11:
			save.add_ultimate_upgrade("necropolis", skill, {})
	save.free_hero("isra")
	save.set_secondary_hero("sandro", "isra")
	var run := await _run()
	for skill: String in ["pathfinding", "intelligence", "leadership", "leadership", "leadership", "luck", "luck", "luck", "ballistics"]:
		_do("give_skill " + skill)
	for id: String in ["lich", "vampire", "black_knight", "bone_dragon"]:
		_do("give_ally " + id)
	for id: String in ["power_of_the_dragon_father", "angelic_alliance", "clover_of_fortune", "cards_of_prophecy",
			"ladybird_of_luck", "spyglass", "boots_of_speed"]:
		_do("give_artifact " + id)
	for id: String in ["speculum", "speculum", "speculum", "ring_of_life", "bowstring_of_the_unicorns_mane", "rib_cage",
			"helm_of_chaos", "sword_of_hellfire", "boots_of_levitation"]:
		run.hero.artifacts._backpack.append(id)
	run.experience.experience = 123456789
	run.experience.level = 74
	await _frames(4)
	run.open_hero_screen()
	await _shot("late")
	var screen: Control = run._hero_screen
	screen._backpack_from = 3
	screen._build_backpack()
	await _shot("late_backpack")
	await _card(screen, screen.specialty_spot, "late_specialties")
	for i in 4:
		await _card(screen, screen.primary_spots[i], "late_primary_%d" % i)
	await _free(run)


# The end screen's pages and its statistics, for a long run and a short one. A run
# is ended for the shape of its numbers, which are then set by hand, so two
# versions show the same run.
func _set_end() -> void:
	var save := root.get_node("SaveData")
	var seen_before: Array = save._notices_seen.duplicate()
	# Towns opened before: no glow, so the pictures stay alike.
	save.mark_notice_seen("towns_opened")
	var run := await _run()
	run._end_run("defeat")
	await _frames(SETTLE_FRAMES)
	# Day 1, over the run itself, with next to nothing to show.
	await _shot("day_one")
	var ended: Dictionary = run._end_screen.stats.duplicate(true)
	await _free(run)
	await _end_more(ended)
	for length: String in ["long", "short"]:
		var screen: Node = load("res://ui/defeat_screen.tscn").instantiate()
		screen.stats = _end_stats(ended.duplicate(true), length == "short")
		root.add_child(screen)
		await _shot(length + "_dealt")
		for i in range(1, 4):
			var tab: Node = screen.find_child("Tab%d" % i, true, false)
			if tab != null:
				tab.button_pressed = true
				tab.pressed.emit()
				await _frames(4)
				_save(_view(), "%s_tab_%d" % [length, i])
				if i == 1:
					for scroll: ScrollContainer in screen.find_children("Scroll", "ScrollContainer", true, false):
						scroll.scroll_vertical = 224
					await _frames(4)
					_save(_view(), "%s_tab_1_down" % length)
		screen.show_statistics()
		await _shot(length + "_statistics")
		await _free(screen)
	# A Tactical retreat with the Tavern's goal met, which pays.
	var retreat: Node = load("res://ui/defeat_screen.tscn").instantiate()
	retreat.stats = _end_stats(ended.duplicate(true), true)
	retreat.stats.merge({"retreat": true, "goal": {"name": "Slayer", "text": "Defeat 750 creatures", "mode": "also",
			"met": true, "won": false, "mult": 1.05, "gold": 240, "progress": 750, "count": 750}}, true)
	root.add_child(retreat)
	await _shot("retreat_goal")
	await _free(retreat)
	# Before Towns is first opened its button glows, here at its brightest.
	save._notices_seen.erase("towns_opened")
	var glowing: Node = load("res://ui/defeat_screen.tscn").instantiate()
	glowing.stats = _end_stats(ended.duplicate(true), true)
	root.add_child(glowing)
	await _frames(2)
	if glowing.towns_glow != null:
		var half := float(JSON.parse_string(FileAccess.get_file_as_string("res://data/feel.json"))["towns_glow"]["pulse_seconds"]) / 2.0
		glowing.towns_glow.custom_step(half * 0.99)
		glowing.towns_glow.pause()
	await _shot("towns_glow")
	await _free(glowing)
	save._notices_seen = seen_before


# A run's numbers set by hand: big and tiny amounts, many sources; few of each when short.
func _end_stats(stats: Dictionary, short: bool) -> Dictionary:
	stats["creatures_defeated"] = 1840
	stats["days"] = 24
	stats["damage"] = {"creature/lich": 41200.0, "spell/fireball": 28800.0, "creature/vampire": 17350.0, "ballista": 9400.0,
			"spell/magic_arrow": 5210.0, "creature/skeleton": 3900.0, "creature/black_knight": 310.0, "spell/slow": 0.3}
	stats["excess_damage"] = {"creature/lich": 5900.0, "spell/fireball": 12600.0, "creature/vampire": 800.0,
			"ballista": 1700.0, "creature/skeleton": 180.0}
	stats["damage_taken"] = {
		"creature/black_dragon": {"taken": 212.0, "hits": 6, "blocked": 3.0, "prevented": 40.0,
				"blocked_by": {"defense": 3.0}, "prevented_by": {"skill_resistance": 40.0}},
		"creature/archer": {"taken": 96.0, "hits": 31, "blocked": 12.0, "prevented": 22.0,
				"blocked_by": {"defense": 8.0, "skill_armorer": 4.0}, "prevented_by": {"map_object/sanctuary": 22.0}},
		"creature/imp": {"taken": 0.3, "hits": 1, "blocked": 0.0, "prevented": 0.0, "blocked_by": {}, "prevented_by": {}}}
	stats["healed"] = {"creature/vampire": 140.0, "first_aid_tent": 74.0, "first_aid": 61.0, "necromancy": 0.4}
	var hits: Array[Dictionary] = []
	for hit: Array in [[88.1, "shot/archer/blue", 4.1], [91.2, "contact/imp", 0.3], [92.4, "collision", 1.6], [93.0, "contact/black_dragon/boss", 35.0],
			[93.4, "shot/archer/blue", 6.2], [93.9, "collision", 2.2], [94.6, "contact/dendroid_soldier/red", 21.4]]:
		hits.append({"seconds": hit[0], "day": 24, "source": hit[1], "damage": hit[2], "hit_points_left": 0.0 if hit[0] == 94.6 else 20.0})
	if stats.has("log"):
		stats["log"]["last_hits"] = hits
	var history: Array[Dictionary] = []
	for day in range(1, 25):
		history.append({"day": day, "creatures": int(pow(day, 2.3)), "level": 1 + day / 2,
				"hit_points": 100.0 - 3.0 * (day % 7), "gold": day * 130})
	stats["history"] = history
	var build: Dictionary = stats["end"] if stats.has("end") else stats["log"]["end"]
	build["skills"] = {"necromancy": 3, "sorcery": 2, "offense": 2, "archery": 1, "armorer": 3, "logistics": 1, "luck": 2,
			"first_aid": 1}
	build["spells"] = {"slow": 2, "magic_arrow": 3, "fireball": 2, "bless": 1, "lightning_bolt": 2, "stone_skin": 1,
			"haste": 2, "curse": 1, "shield": 3, "ice_bolt": 1}
	build["artifacts"] = ["centaurs_axe", "shield_of_the_dwarven_lords", "helm_of_the_alabaster_unicorn",
			"ring_of_vitality", "cape_of_conjuring", "boots_of_speed", "clover_of_fortune", "badge_of_courage",
			"crest_of_valor", "glyph_of_gallantry", "speculum"]
	build["primary_skills"] = {"attack": 7, "defense": 4, "spell_power": 12, "knowledge": 9}
	if short:
		stats["damage"] = {"creature/lich": 412.0, "spell/fireball": 288.0, "creature/vampire": 173.0}
		stats["excess_damage"] = {}
		stats["damage_taken"].erase("creature/imp")
		build["spells"] = {"slow": 2, "magic_arrow": 3, "fireball": 2}
		build["artifacts"] = ["centaurs_axe", "ring_of_vitality"]
		build["skills"] = {"necromancy": 1, "sorcery": 1, "offense": 1}
	return stats


# A Victory on the last Day with everything a run can have, then a goal missed,
# a goal met in a lost run and a run quit on Day 3.
func _end_more(ended: Dictionary) -> void:
	var full := _end_stats(ended.duplicate(true), false)
	full.merge({"hero": "sephinroth", "secondary_hero": "crag_hack", "days": 84, "level": 31, "creatures_defeated": 20314,
			"difficulty": "Impossible+3", "mines_captured": 9, "scrolls_read": 6, "won_over": 41, "raised": 1204, "grail": "kept",
			"resources": {"gold": 191250, "wood": 214, "ore": 188, "mercury": 61, "sulfur": 57, "crystal": 73, "gems": 66},
			"mine_bonus": {"gold": 31875, "wood": 36, "ore": 31, "mercury": 6, "sulfur": 5, "crystal": 12, "gems": 6},
			"mines_held": {"gold": {"mines": 2, "share": 0.2, "found": 159375}, "wood": {"mines": 2, "share": 0.2, "found": 178},
					"ore": {"mines": 2, "share": 0.2, "found": 157}, "mercury": {"mines": 1, "share": 0.1, "found": 55},
					"sulfur": {"mines": 1, "share": 0.1, "found": 52}, "crystal": {"mines": 2, "share": 0.2, "found": 61},
					"gems": {"mines": 1, "share": 0.1, "found": 60}},
			"goal": {"name": "Giant Killer", "text": "Defeat 150 creatures of level 5 or higher", "mode": "also", "met": true,
					"won": true, "mult": 1.1, "gold": 17386, "progress": 150, "count": 150}}, true)
	full["damage"] = {"creature/obsidian_gargoyle": 1284150.0, "spell/chain_lightning": 962400.0, "creature/titan": 648300.0,
			"creature/master_genie": 210480.0, "ballista": 131900.0, "spell/meteor_shower": 98450.0, "creature/arch_mage": 77120.0,
			"creature/naga_queen": 40210.0, "creature/iron_golem": 21400.0, "spell/magic_arrow": 9120.0,
			"spell/protection_from_earth": 640.0, "catapult": 212.0}
	full["excess_damage"] = {"creature/obsidian_gargoyle": 301200.0, "spell/chain_lightning": 412600.0, "creature/titan": 188800.0,
			"creature/master_genie": 20300.0, "ballista": 11700.0, "spell/meteor_shower": 60180.0}
	var taken := {}
	for row: Array in [["creature/infernal_troglodyte", 1912.0, 146, 2210.0], ["creature/ancient_behemoth", 1204.0, 9, 860.0],
			["creature/greater_basilisk", 640.0, 21, 512.0], ["creature/psychic_elemental", 588.0, 18, 402.0],
			["creature/archer", 210.0, 88, 300.0], ["moat", 120.0, 4, 0.0], ["mine", 60.0, 2, 0.0], ["collision", 44.0, 0, 12.0]]:
		taken[row[0]] = {"taken": row[1], "hits": row[2], "blocked": row[3], "prevented": 40.0, "contact": row[1],
				"blocked_by": {"defense": row[3] * 0.6, "skill_armorer": row[3] * 0.25, "spell_shield": row[3] * 0.1,
						"spell_stone_skin": row[3] * 0.05}, "prevented_by": {"skill_resistance": 40.0}}
	full["damage_taken"] = taken
	full["healed"] = {"regeneration": 1190.0, "first_aid_tent": 1020.0, "spell/cure": 1480.0, "level_up": 610.0, "first_aid": 304.0}
	var history: Array[Dictionary] = []
	for day in range(1, 85):
		history.append({"day": day, "creatures": int(pow(day, 2.239)), "level": 1 + int(pow(day, 0.768)),
				"hit_points": 100.0 - 7.0 * (day % 11), "gold": int(pow(day, 2.745))})
	full["history"] = history
	var build: Dictionary = full["end"] if full.has("end") else full["log"]["end"]
	build["primary_skills"] = {"attack": 24, "defense": 21, "spell_power": 32, "knowledge": 19}
	var screen: Node = load("res://ui/victory_screen.tscn").instantiate()
	screen.stats = full
	root.add_child(screen)
	await _end_pages(screen, "victory")
	var graphs: Node = screen.show_statistics()
	for measure: String in graphs.measure_buttons:
		graphs.measure_buttons[measure].grab_focus()
		await _shot("victory_graph_" + measure)
	graphs.close()
	await _free(screen)
	# Lost with the goal missed; lost with it met; quit on Day 3.
	var missed := _end_stats(ended.duplicate(true), true)
	missed.merge({"days": 61, "grail": "lost", "goal": {"name": "Acquire an Artifact", "text": "", "mode": "instead", "met": false,
			"won": false, "mult": 1.0, "gold": 0, "progress": 1, "count": 3}, "resources": {"gold": 30120, "wood": 12}}, true)
	var met := missed.duplicate(true)
	met["goal"].merge({"met": true, "progress": 3}, true)
	met["grail"] = ""
	var left := ended.duplicate(true)
	left.merge({"left": "quit", "days": 3, "level": 2, "creatures_defeated": 14, "damage": {"creature/skeleton": 212.0}}, true)
	left["history"] = history.slice(0, 1)
	for state: Array in [["goal_missed", missed, false], ["goal_met_lost", met, false], ["left", left, true]]:
		var lost: Node = load("res://ui/defeat_screen.tscn").instantiate()
		lost.stats = state[1]
		lost.review = state[2]
		root.add_child(lost)
		await _end_pages(lost, state[0])
		if state[2]:
			lost.show_statistics()
			await _shot("left_graph")
		await _free(lost)


# The end screen's tabs, each one a picture.
func _end_pages(screen: Node, name: String) -> void:
	await _shot(name)
	for i in range(1, 4):
		var tab: Node = screen.find_child("Tab%d" % i, true, false)
		if tab != null:
			tab.button_pressed = true
			tab.pressed.emit()
			await _frames(4)
			_save(_view(), "%s_tab_%d" % [name, i])


# New Game with two Towns' Heroes free, and each of its longer hints in the status bar.
func _set_new_game() -> void:
	var save := root.get_node("SaveData")
	await _first_picks()
	_do("unlock_all")
	var heroes: Script = load("res://scripts/hero_data.gd")
	for hero: Dictionary in heroes.all():
		if hero["town"] in ["necropolis", "castle"]:
			save.free_hero(hero["id"])
	root.get_node("Settings").last_hero = "sandro"
	var screen: Node = load("res://ui/hero_select.tscn").instantiate()
	root.add_child(screen)
	await _shot("screen")
	# Impossible+ with its tier beside the highest open.
	var settings := root.get_node("Settings")
	var difficulty: String = settings.difficulty
	_do("impossible_plus 20")
	screen.call("_show_difficulty")
	await _shot("impossible_plus")
	# Its card while another is chosen, whose name has the tier.
	settings.difficulty = "expert"
	await _made_card(screen, screen.difficulty_card("impossible"), "impossible_card")
	settings.impossible_plus = 0
	settings.difficulty = difficulty
	screen.call("_show_difficulty")
	# The windows over it, and the pick window with Random.
	save.set_tavern_goal("find_grail", "instead")
	for id: String in ["artifacts", "tavern", "blacksmith", "mage_guild", "favored_skill"]:
		var window: Control = screen.call("open_" + id)
		if window != null:
			await _shot("over_" + id)
			window.closed.emit()
			await _frames(2)
	await _shot("grail_goal")
	save.set_tavern_goal("", "instead")
	screen.random_hero = true
	screen.open_picker()
	screen.picker.town_spots["castle"].pressed.emit()
	await _shot("picker_random")
	screen.picker.show_card("orrin")
	screen.picker.show_choice("necropolis", "")
	await _shot("picker_random_after_a_card")
	screen.picker.close()
	screen.random_hero = false
	await _frames(2)
	var count := 0
	for control: Node in screen.find_children("*", "HommButton", true, false):
		var hint: String = control.get("hint")
		if (control as Control).is_visible_in_tree() and hint.length() > 38:
			control._show_hint()
			await _frames(2)
			_save(_view(), "hint_%02d" % count)
			count += 1
	await _free(screen)
	await _new_game_chosen()


# A new player's choices: the starting Town, its Hero, and New Game with one
# Hero open: the pick window with Heroes and Towns still locked.
func _first_picks() -> void:
	var pick: Control = load("res://ui/town_pick.gd").new()
	root.add_child(pick)
	await _shot("first_town")
	await _free(pick)
	pick = load("res://ui/hero_pick.gd").new()
	pick.town_id = "castle"
	root.add_child(pick)
	await _shot("first_hero")
	await _free(pick)
	var save := root.get_node("SaveData")
	save.unlock_town("necropolis")
	save.free_hero("sandro")
	var screen: Node = load("res://ui/hero_select.tscn").instantiate()
	root.add_child(screen)
	await _shot("new_player")
	screen.difficulty_spots["impossible"]._show_hint()
	await _shot("new_player_locked_difficulty")
	screen.open_picker()
	await _shot("picker_locked")
	screen.picker.hero_spots["vidomina"]._show_hint()
	screen.picker.show_card("vidomina")
	await _shot("picker_locked_hero")
	screen.picker.town_spots["castle"]._show_hint()
	await _shot("picker_locked_town")
	await _free(screen)


# Everything open and chosen: every Hero free, a Secondary Hero, all war machines
# shown and some bought, the highest Impossible+ tier; then the loading screen.
func _new_game_chosen() -> void:
	var save := root.get_node("SaveData")
	var settings := root.get_node("Settings")
	var heroes: Script = load("res://scripts/hero_data.gd")
	for hero: Dictionary in heroes.all():
		save.free_hero(hero["id"])
	for id: String in ["ballista", "ammo_cart", "first_aid_tent", "catapult"]:
		save.set_war_machine_option(id, "in_new_run", true)
	save.add_war_machine("ballista", {})
	save.add_war_machine("first_aid_tent", {})
	settings.difficulty = "normal"
	save.mark_notice_seen("impossible_plus")
	var screen: Node = load("res://ui/hero_select.tscn").instantiate()
	root.add_child(screen)
	await _shot("machines")
	screen.machine_spots["ammo_cart"]._show_hint()
	await _shot("machines_hint")
	screen.open_picker()
	await _shot("picker_every_hero")
	screen.picker.close()
	screen._begin()
	await _shot("begin_without_goal")
	await _free(screen)
	_do("grail_buildings 6")
	screen = load("res://ui/hero_select.tscn").instantiate()
	root.add_child(screen)
	await _shot("secondary_none")
	var choices: Array = screen.secondary_choices()
	screen.open_secondary_picker()
	await _shot("secondary_picker")
	screen.secondary_picker.close()
	screen.choose_secondary(choices[0])
	screen.toggle_joins()
	await _shot("secondary_chosen")
	await _made_card(screen, screen._secondary_card(), "secondary_card")
	_do("impossible_plus 20")
	screen._show_difficulty()
	await _shot("everything")
	screen.random_hero = true
	screen.select(screen.selected_id)
	await _shot("random")
	await _free(screen)
	for tier: int in [5, 10, 35]:
		_do("impossible_plus %d" % tier)
		screen = load("res://ui/hero_select.tscn").instantiate()
		root.add_child(screen)
		await _shot("everything_plus_%d" % tier)
		await _free(screen)
	settings.impossible_plus = 0
	settings.difficulty = "normal"
	# The Town's upgrades and a preset's artifacts, which the run starts with.
	_do("grail_buildings 9")
	for skill: String in ["attack", "attack", "knowledge"]:
		save.add_ultimate_upgrade("necropolis", skill, {})
	save.add_artifact("necropolis", "centaurs_axe")
	save.set_artifact_preset("necropolis", save.chosen_artifact_preset("necropolis"), ["centaurs_axe"])
	screen = load("res://ui/hero_select.tscn").instantiate()
	root.add_child(screen)
	await _shot("upgraded")
	await _free(screen)
	_do("grail_buildings 0")
	var loading: Control = load("res://ui/loading_screen.gd").new()
	loading.hero_id = "sandro"
	root.add_child(loading)
	loading.set_process(false)
	for part: int in [0, 11, 20]:
		for i in loading._blocks.size():
			loading._blocks[i].visible = i < part
		await _shot("loading_%02d" % part)
	await _free(loading)


# The Town screen and each of its windows, the Marketplace also with a trade picked.
func _set_town() -> void:
	var save := root.get_node("SaveData")
	var rules: Script = load("res://scripts/town_rules.gd")
	var town: String = rules.town_ids()[0]
	save.free_hero("sandro")
	for building: String in ["tavern", "town_hall", "dwelling_4", "resource_silo"]:
		rules.build(town, building)
	var screen: Control = load("res://ui/towns.tscn").instantiate()
	root.add_child(screen)
	await _shot("screen")
	# A Town with no Hero freed yet shows none.
	var shown: String = screen._town_id
	save.unlock_town("castle")
	screen.select_town("castle")
	await _shot("screen_no_hero")
	screen.select_town(shown)
	screen.open_hall()
	await _shot("town_hall")
	await _hall_frames()
	screen.close_hall()
	screen.show_building("dwelling_5")
	await _shot("build_window")
	for child: Node in screen._stage.get_children():
		if child.get("ok_button") != null:
			child.queue_free()
	for window: String in ["fort", "market", "blacksmith", "tavern", "mage_guild"]:
		screen.call("open_" + window)
		await _shot(window)
		if window == "market":
			for spot: Node in screen._market.find_children("*", "ChoiceIcon", true, false):
				if spot.get("hint") in ["Give Wood", "Get Gold"]:
					spot.pressed.emit()
			await _frames(4)
			_save(_view(), "market_picked")
			screen._market.slider.set_value(2)
			screen._market.make_trade()
			await _frames(4)
			_save(_view(), "market_traded")
			screen._market.slider.set_value(1)
			await _frames(4)
			_save(_view(), "market_moved")
		screen.call("close_" + window)
		await _frames(3)
	await _free(screen)
	await _towns_bare()
	await _towns_full()
	await _town_shops()


# The Town screen on that Town, over whatever the save holds.
func _town_screen(town: String) -> Control:
	root.get_node("SaveData").set_last_town(town)
	var screen: Control = load("res://ui/towns.tscn").instantiate()
	root.add_child(screen)
	await _frames(3)
	return screen


# Opens one of the Town screen's windows (open_<window>), its picture, and closes it.
func _town_window(screen: Control, window: String, name: String) -> void:
	screen.call("open_" + window)
	await _shot(name)
	screen.call("close_" + window)
	await _frames(2)


# Every building of the Towns, paid for by nobody; with their Grail buildings or without.
func _town_buildings(grail: bool) -> void:
	var save := root.get_node("SaveData")
	var rules: Script = load("res://scripts/town_rules.gd")
	save.hold_saves(true)
	for town: String in rules.town_ids():
		for building: Dictionary in rules.buildings(town):
			if grail or building["id"] != "grail":
				save.add_building(town, building["id"], {})
	save.hold_saves(false)


# Every Town with nothing built and little to pay with: its picture and Town
# Hall; one Town's Fort, Tavern, and build windows that wait or can't be paid.
func _towns_bare() -> void:
	var save := root.get_node("SaveData")
	var rules: Script = load("res://scripts/town_rules.gd")
	save.reset_progress()
	for town: String in rules.town_ids():
		save.unlock_town(town)
	for resource: String in rules.RESOURCES:
		save.add_resource(resource, -999999)
	save.add_resource("gold", 1200)
	save.add_resource("wood", 5)
	for town: String in rules.town_ids():
		var screen := await _town_screen(town)
		await _shot("bare_" + town)
		await _town_window(screen, "hall", "bare_hall_" + town)
		if town == "castle":
			await _town_window(screen, "fort", "bare_fort")
			await _town_window(screen, "market", "bare_market")
			await _town_window(screen, "blacksmith", "bare_blacksmith")
			await _town_window(screen, "tavern", "bare_tavern")
			for building: String in ["capitol", "dwelling_7", "city_hall", "grail", "mage_guild"]:
				var window: Control = screen.show_building(building)
				await _shot("bare_build_" + building)
				window.queue_free()
				await _frames(2)
		await _free(screen)


# Every Town fully built but for the Grail building, with as much of everything
# as can be held: its picture, Town Hall, Fort and Mage Guild. Then with all the
# Grail buildings, and so every Ultimate part.
func _towns_full() -> void:
	var save := root.get_node("SaveData")
	var rules: Script = load("res://scripts/town_rules.gd")
	for resource: String in rules.RESOURCES:
		save.add_resource(resource, 999999)
	for hero: Dictionary in load("res://scripts/hero_data.gd").all():
		save.free_hero(hero["id"])
	_town_buildings(false)
	for town: String in rules.town_ids():
		var screen := await _town_screen(town)
		await _shot("full_" + town)
		for window: String in ["hall", "fort", "mage_guild"]:
			await _town_window(screen, window, "full_%s_%s" % [window, town])
		await _free(screen)
	_town_buildings(true)
	for town: String in ["castle", "conflux"]:
		var screen := await _town_screen(town)
		await _shot("grail_" + town)
		var window: Control = screen.show_building("grail")
		await _shot("grail_build_" + town)
		window.queue_free()
		await _frames(2)
		await _town_window(screen, "blacksmith", "grail_blacksmith_" + town)
		screen.open_blacksmith()
		for machine: String in screen._blacksmith.slots:
			screen._blacksmith.pick(machine)
			screen._blacksmith.buy()
		await _shot("blacksmith_bought_" + town)
		screen.close_blacksmith()
		var goals: Array = ["take_castle", "find_grail", "clear_bank"] if town == "castle" \
				else ["find_artifacts", "defeat_high_level", "take_castle"]
		save.set_tavern_offers(goals)
		screen.open_tavern()
		screen._tavern.pick("take_castle")
		await _shot("tavern_goals_" + town)
		screen._tavern.choose()
		await _shot("tavern_chosen_" + town)
		screen.close_tavern()
		await _shot_new_goals(screen, town)
		var guild: Control = screen.open_mage_guild()
		for skill: String in ["attack", "defense", "growth"]:
			for point in 12:
				guild.buy_upgrade(skill)
		for research: String in ["reroll_1", "reroll_2", "banish_1"]:
			guild.research(research)
		await _shot("grail_guild_" + town)
		# Bought as a player does: picked, then Buy in its window.
		guild.research_buttons["scholar_start"].grab_focus()
		guild.pick("scholar_start").ok_button.pressed.emit()
		await _shot("guild_bought_" + town)
		screen.close_mage_guild()
		await _free(screen)


# The Tavern's goals of places, on Impossible and in place of surviving: the longest words.
func _shot_new_goals(screen: Control, town: String) -> void:
	var save := root.get_node("SaveData")
	var settings := root.get_node("Settings")
	var before: String = settings.difficulty
	settings.difficulty = "impossible"
	save.set_tavern_offers(["flag_mines", "dig_treasures", "clear_utopia"])
	screen.open_tavern()
	screen._tavern.pick_mode("instead")
	await _shot("tavern_places_" + town)
	screen._tavern.pick("flag_mines")
	await _shot("tavern_mines_" + town)
	screen.close_tavern()
	settings.difficulty = before


# The windows that open during a run, on their own: the Artifact Merchants, the
# recruit window, the University and Town Portal with every Town.
func _town_shops() -> void:
	var save := root.get_node("SaveData")
	for resource: String in ["wood", "mercury", "ore", "sulfur", "crystal", "gems"]:
		save.add_resource(resource, -999990)
	var portal: Control = load("res://ui/town_portal_window.gd").new(save.towns_unlocked(), "necropolis")
	root.add_child(portal)
	await _shot("portal")
	await _free(portal)
	for place: String in ["freelancers_guild", "black_market", "university", "war_machine_factory", "trading_post"]:
		for state: String in ["", "_poor"]:
			save.add_resource("gold", 999999 if state.is_empty() else -999999)
			save.add_resource("gold", 0 if state.is_empty() else 2500 if place == "black_market" else 50)
			var run := await _run()
			run.map_objects.place(run.map_objects.find(place), run.hero.position)
			await _frames(6)
			await _shot("shop_%s%s" % [place, state])
			var shop: Node = run.places.place_shop()
			if shop != null and place == "black_market":
				var market: Control = shop.get_child(1).get_child(0)
				market.pick_wanted(1)
				await _shot("shop_%s%s_picked" % [place, state])
			await _free(run)


# Every map place's window (or the line it says instead), each in a run of its own.
func _set_places() -> void:
	root.get_node("Settings").skill_place_windows = true
	var places: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/map_objects.json"))["objects"]
	for entry: Dictionary in places:
		await _place(entry["id"], false)
	for id: String in PLACES_GIVEN:
		await _place(id, true)
	await _place_states()


# Stands the Hero on that place; given: its guards count as beaten.
func _place(id: String, given: bool) -> void:
	var run := await _run()
	_do("give_spell magic_arrow")
	var site: Variant = run.map_objects.place(run.map_objects.find(id), run.hero.position)
	if given:
		site.state["beaten"] = true
	await _frames(6)
	await _shot(("given_" if given else "") + id)
	await _free(run)


# Places in states a first visit doesn't show: too little Gold, sold out, a full
# army at the Hill Fort, some wishes granted, the "Don't show again" box ticked.
func _place_states() -> void:
	var save := root.get_node("SaveData")
	var gold := int(save.resources().get("gold", 0))
	save.add_resource("gold", -gold)
	for id: String in ["school_of_war", "university"]:
		await _place_in(id, "poor_" + id, func(_run_now: Node, _site: Variant) -> void: pass)
	save.add_resource("gold", gold)
	await _place_in("school_of_war", "trained_school_of_war", func(run_now: Node, _site: Variant) -> void:
		await _frames(6)
		run_now.places.place_shop().buy("1"))
	var month: int = root.get_node("Calendar").month
	await _place_in("black_market", "sold_out_black_market", func(_run_now: Node, site: Variant) -> void:
		site.state.merge({"month": month, "stock": []}, true))
	await _place_in("freelancers_guild", "sold_out_freelancers_guild", func(_run_now: Node, site: Variant) -> void:
		site.state["offers"] = [])
	await _place_in("hill_fort", "full_hill_fort", func(_run_now: Node, _site: Variant) -> void:
		for id: String in ["vampire", "lich", "black_knight", "bone_dragon"]:
			_do("give_ally " + id))
	await _place_in("market_of_wishes", "granted_market_of_wishes", func(run_now: Node, _site: Variant) -> void:
		run_now.map_objects.wishes_granted.append_array(["weaponsmith", "university", "cartographer"]))
	await _place_in("library_of_enlightenment", "level_library_of_enlightenment", func(run_now: Node, _site: Variant) -> void:
		run_now.experience.level = 12)
	var run := await _run()
	run.map_objects.place(run.map_objects.find("mercenary_camp"), run.hero.position)
	await _frames(6)
	run.place_window().skip_button.button_pressed = true
	await _shot("ticked_mercenary_camp")
	await _free(run)
	root.get_node("Settings").skill_place_windows = true


# That place's window with the run or the place changed first (change takes the
# run and the MapSite).
func _place_in(id: String, name: String, change: Callable) -> void:
	var run := await _run()
	var site: Variant = run.map_objects.place(run.map_objects.find(id), run.hero.position)
	await change.call(run, site)
	await _frames(6)
	await _shot(name)
	await _free(run)


# The Spell Book with ten spells in it.
func _set_spell_book() -> void:
	var run := await _run()
	for spell: String in ["magic_arrow", "haste", "bless", "lightning_bolt", "fireball", "slow", "stone_skin", "ice_bolt",
			"cure", "shield"]:
		_do("give_spell " + spell)
	run.open_spell_book()
	await _frames(20)
	await _shot("book")
	await _free(run)
	run = await _run()
	_hud_fill(6, 0, 0)
	await _wear_ironfist()
	run.open_spell_book()
	await _frames(20)
	await _shot("ironfist")
	await _free(run)
	await _many_spells()
	# A shrine for a Hero with two learned beside the Ironfist's four, and with six.
	for learned: int in [2, 6]:
		run = await _run()
		_hud_fill(learned, 0, 0)
		await _wear_ironfist()
		run.map_objects.place(run.map_objects.find("shrine_of_magic_incantation"), run.hero.position)
		await _frames(6)
		await _shot("shrine_%d_learned" % learned)
		await _free(run)
	# Town Portal's choice for a Hero whose Town isn't the first.
	var portal: Control = load("res://ui/town_portal_window.gd").new(["castle", "rampart", "necropolis"], "necropolis")
	root.add_child(portal)
	await _shot("portal")
	await _free(portal)


# The book over two pairs of pages, one school's bookmark, and a school with nothing in it.
func _many_spells() -> void:
	var run := await _run()
	for spell: String in ["magic_arrow", "haste", "bless", "lightning_bolt", "fireball", "slow", "stone_skin", "ice_bolt",
			"cure", "shield", "titans_lightning_bolt", "protection_from_water", "destroy_undead", "chain_lightning",
			"disrupting_ray", "town_portal", "earth_elemental", "water_elemental", "meteor_shower"]:
		_do("give_spell " + spell)
	run.open_spell_book()
	await _frames(20)
	await _shot("many")
	var book: Control = run._spell_book
	book.turn(1)
	await create_timer(1.5, true, false, true).timeout
	await _shot("many_second")
	book.select("air")
	await _shot("many_air")
	await _card(book, book.spell_spots[0], "many_card")
	# The pointer on the flag with the Spell Points.
	_move_mouse(book._window.global_position + Vector2(435, 425))
	await _shot("mana_flag")
	_move_mouse(Vector2(20, 300))
	await _free(run)
	run = await _run()
	run.open_spell_book()
	await _frames(20)
	run._spell_book.select("water")
	await _shot("empty_school")
	await _free(run)


# The Artifacts screen with a few artifacts and with many, its slot filter, a
# card, and the Artifact Forge before and after Ultimate's Forge is unlocked.
func _set_artifacts() -> void:
	var save := root.get_node("SaveData")
	var rules: Script = load("res://scripts/town_rules.gd")
	var town: String = rules.town_ids()[0]
	var bare := await _artifacts_screen(town)
	await _shot("none")
	await _free(bare)
	var working: Array = (JSON.parse_string(FileAccess.get_file_as_string("res://data/artifacts.json"))["artifacts"] as Array) \
			.filter(func(entry: Dictionary) -> bool:
				return entry.get("status", "working") == "working" and not entry.has("parts"))
	for entry: Dictionary in working.slice(0, 6):
		save.add_artifact(town, entry["id"])
	var screen := await _artifacts_screen(town)
	for entry: Dictionary in working.slice(0, 3):
		screen.put_on(entry["id"])
	await _shot("few")
	# A click on an empty box shows that slot's artifacts.
	if "empty_spots" in screen:
		screen.empty_spots["head"][0].pressed.emit()
		await _shot("empty_slot")
	await _free(screen)

	for i in working.size():
		save.add_artifact(town, working[i]["id"])
		if i % 5 == 0:
			save.add_artifact(town, working[i]["id"])
	screen = await _artifacts_screen(town)
	for entry: Dictionary in working:
		screen.put_on(entry["id"])
	await _shot("many")
	screen.turn_page(1)
	await _shot("many_page_2")
	screen.turn_page(-1)
	screen.next_filter()
	await _shot("filter")
	screen.next_filter()
	for spot: Control in screen.find_children("*", "ChoiceIcon", true, false):
		if spot.is_visible_in_tree() and spot.has_meta(&"info_content"):
			await _card(screen, spot, "card")
			break
	var forge: Control = screen.open_forge()
	if forge != null:
		await _shot("forge_early")
		screen.close_forge()
	await _free(screen)

	for id: String in rules.town_ids():
		save.add_building(id, rules.GRAIL, {})
	forge = load("res://ui/forge_window.gd").new()
	forge.town_id = town
	root.add_child(forge)
	await _shot("forge")
	var same_slot: Array = working.filter(func(entry: Dictionary) -> bool: return entry["slot"] == "misc")
	forge.add_part(same_slot[0]["id"])
	forge.add_part(same_slot[1]["id"])
	await _shot("forge_twin")
	forge.set_kind("quarter")
	for entry: Dictionary in same_slot.slice(0, 4):
		forge.add_part(entry["id"])
	await _shot("forge_quarter")
	forge.show_recipes(false)
	await _shot("forge_folded")
	# The Quarterfact with the longest list of effects: past its box, the cost
	# and the lines under it make way.
	for entry: Dictionary in same_slot.slice(0, 4):
		forge.remove_part(entry["id"])
	var cards: GDScript = load("res://ui/info_cards.gd")
	var forging: GDScript = load("res://scripts/artifact_forge.gd")
	var by_slot := {}
	for entry: Dictionary in working:
		if by_slot.get(entry["slot"], []).size() < 10:
			by_slot[entry["slot"]] = by_slot.get(entry["slot"], []) + [entry["id"]]
	var tried: Array = []
	for ids_of_slot: Array in by_slot.values():
		var n := ids_of_slot.size()
		for a in n:
			for b in range(a + 1, n):
				for c in range(b + 1, n):
					for d in range(c + 1, n):
						var ids: Array = [ids_of_slot[a], ids_of_slot[b], ids_of_slot[c], ids_of_slot[d]]
						tried.append([cards.artifact_lines(forging.forged_id(ids)).size(), ids])
	tried.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
	for pair: Array in tried:
		for id: String in pair[1]:
			forge.add_part(id)
		if forge.chosen.size() == 4:
			break
		for id: String in pair[1]:
			forge.remove_part(id)
	await _shot("forge_quarter_long")
	await _free(forge)
	await _artifact_cards(working, tried[0][1])

	# The Forge of a Town with no artifacts yet.
	forge = load("res://ui/forge_window.gd").new()
	forge.town_id = rules.town_ids()[1]
	root.add_child(forge)
	await _shot("forge_none")
	await _free(forge)


# The artifacts' right-click cards that say most: the ones with the most lines
# and the longest name, a combination artifact's, and a Quarterfact's.
func _artifact_cards(working: Array, quarter: Array) -> void:
	var cards: GDScript = load("res://ui/info_cards.gd")
	var over := Control.new()
	over.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(over)
	var by_text := working.duplicate()
	by_text.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return "".join(cards.artifact_lines(a["id"])).length() > "".join(cards.artifact_lines(b["id"])).length())
	var by_name := working.duplicate()
	by_name.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["name"].length() > b["name"].length())
	for entry: Dictionary in by_text.slice(0, 5) + by_name.slice(0, 2):
		await _made_card(over, cards.artifact(entry["id"]), "card_" + entry["id"])
	for id: String in ["angelic_alliance", "power_of_the_dragon_father"]:
		await _made_card(over, cards.artifact(id), "card_" + id)
	await _made_card(over, cards.artifact(load("res://scripts/artifact_forge.gd").forged_id(quarter)), "card_quarterfact")
	await _free(over)


# The Artifacts screen of that Town, as New Game opens it.
func _artifacts_screen(town: String) -> Control:
	var screen: Control = load("res://ui/artifacts_screen.gd").new()
	screen.town_id = town
	root.add_child(screen)
	await _frames(4)
	return screen


# Options from the main menu: every tab, each setting's right-click card and hover
# box, Reset Progress' question; then System Options in a run with a Tavern's victory goal,
# and its Restart question.
func _set_options() -> void:
	var settings := root.get_node("Settings")
	settings.debug_options = false
	var options: Control = load("res://ui/options.tscn").instantiate()
	root.add_child(options)
	for entry: Dictionary in load("res://scripts/options_data.gd").tabs():
		var tab: String = entry["id"]
		options.show_tab(tab)
		await _shot("tab_" + tab)
		for id: String in options.switch_spots:
			if (options.switch_spots[id] as Control).is_visible_in_tree() and id != "sound":
				await _card(options, options.switch_spots[id], "card_" + id)
		for id: String in options.cycle_spots:
			if (options.cycle_spots[id] as Control).is_visible_in_tree():
				await _hover(options.cycle_spots[id], "hover_" + id, 420)
		for id: String in options.choice_spots:
			if (options.choice_spots[id][0] as Control).is_visible_in_tree():
				for j in options.choice_spots[id].size():
					await _hover(options.choice_spots[id][j], "hover_%s_%d" % [id, j], 420)
		await _hover(options.tab_buttons[tab], "hover_tab_" + tab, 420)
	await _card(options, options.switch_spots["sound"], "card_sound")
	if options.get("keys_page") != null:
		await _keys(options)
	options.show_tab("general")
	for id: String in options.buttons:
		await _hover(options.buttons[id], "hover_button_" + id, 420)
	options.ask_reset()
	await _shot("reset_ask")
	await _free(options)
	_do("grail_buildings 9")
	options = load("res://ui/options.tscn").instantiate()
	root.add_child(options)
	await _shot("prestige_button")
	options._button("uninstall", "Uninstall", "", options.UNINSTALL_SPOT.position, func() -> void: pass, options._inside,
			options.UNINSTALL_SPOT.size)
	await _shot("installed")
	options.ask_prestige()
	await _shot("prestige_ask")
	await _free(options)
	options = load("res://ui/options.tscn").instantiate()
	root.add_child(options)
	options._ask("Uninstall H3 Survivors?\n\nWhen the game closes, its files go to the Recycle Bin, with the art imported from HoMM3 and the Desktop shortcut:\nC:\\Games\\H3Survivors", Callable())
	options.dialog.use_words("Uninstall", "Cancel")
	await _shot("uninstall_ask")
	await _free(options)
	_do("grail_buildings 0")

	root.get_node("SaveData").set_tavern_goal("defeat_creatures", "also")
	var run := await _run()
	run.victory_goal.progress = 640
	run.open_system_options()
	await _shot("system")
	for id: String in run._options.options.buttons:
		await _hover(run._options.options.buttons[id], "hover_system_" + id, 420)
	run._options.options.restart_requested.emit()
	await _shot("system_restart_ask")
	await _free(run)


# The Keys tab: asking for a key, one refused, and one taken from another action.
func _keys(options: Control) -> void:
	options.show_tab("keys")
	var page: Control = options.keys_page
	page.spots["keys"]["dig"].grab_focus()
	page.ask("dig", "keys")
	await _shot("keys_ask")
	for code: Key in [KEY_ENTER, KEY_I]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = true
		root.push_input(event)
		await _shot("keys_after_" + OS.get_keycode_string(code).to_lower())
	page.reset_button.pressed.emit()


# Every Town's creatures: each one's card as a Town shows it, and each ability's
# tooltip once (the first card that has it).
func _set_creatures() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.09, 0.09, 0.09)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(backdrop)
	var holder := CenterContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(holder)
	var seen := {}
	var tips := 0
	for town: String in load("res://scripts/town_rules.gd").town_ids():
		for creature: Dictionary in root.get_node("ContentFilter").creatures(town):
			var card: Control = load("res://ui/components/creature_card.gd").new(town, creature["id"])
			holder.add_child(card)
			await _frames(4)
			var around := Rect2i(card.get_global_rect()).grow(4)
			_save(_view().get_region(around.intersection(VIEW)), "%s_%s" % [town, creature["id"]])
			var text: Control = card._text
			for rect: Rect2 in text.term_rects():
				var tip: String = text.tip_at(rect.get_center())
				if tip.is_empty() or seen.has(tip):
					continue
				seen[tip] = true
				# The text reads the real pointer each frame: it is told where to look instead.
				text.set_process(false)
				text.point_at(rect.get_center())
				await _frames(2)
				text._place_tip()
				await _frames(2)
				var shown: Control = text.shown_tip()
				if shown == null:
					print("ui_shots: no tooltip on ", creature["id"])
					continue
				var both := Rect2i(Rect2(card.get_global_rect()).merge(shown.get_global_rect())).grow(4)
				_save(_view().get_region(both.intersection(VIEW)), "tip_%03d_%s" % [tips, creature["id"]])
				tips += 1
				text.point_at(Vector2.INF)
				await _frames(1)
			holder.remove_child(card)
			card.queue_free()
	backdrop.queue_free()
	holder.queue_free()
	await _frames(2)
	await _creature_stacks()


# The card of stacks late in a run: thousands strong, well raised, with spells
# and enemy effects on them; and the same card as a window.
func _creature_stacks() -> void:
	var run := await _run()
	for id: String in ["vampire", "lich", "black_knight", "bone_dragon"]:
		_do("give_ally " + id)
	for id: String in ["bless", "haste", "stone_skin", "bloodlust", "prayer"]:
		_do("give_spell " + id)
	run.hero.stats.set_primary_skills({"attack": 47, "defense": 38, "spell_power": 20, "knowledge": 20})
	run.allies.add_creatures(1, 4321.0)
	run.allies.add_creatures(7, 1234.0)
	await _frames(6)
	var hud: Control = run._hud
	for index in hud._army.size():
		await _card(hud, hud._army[index], "stack_%d" % index)
	var ally: Object = run.allies.army_ally("bone_dragon")
	var window: Control = load("res://ui/creature_window.gd").new("necropolis", "bone_dragon", run.hero.stats, ally)
	hud.add_child(window)
	await _shot("window_bone_dragon")
	await _free(window)
	await _free(run)


# The spell browser's pages and the card of each kind of spell, and the skill
# browser with a few skills chosen (Options' Spells and Skills buttons).
func _set_browsers() -> void:
	var spells: Control = load("res://ui/spell_browser.gd").new()
	root.add_child(spells)
	await _shot("spells_0")
	for page in range(1, spells.spread_count()):
		spells.spread = page
		spells._show_pages()
		await _shot("spells_%d" % page)
	for id: String in ["magic_arrow", "haste", "slow", "fireball", "blind", "chain_lightning", "cure", "teleport",
			"dispel", "earthquake", "summon_boat"]:
		var card: Control = spells._card(id)
		spells.add_child(card)
		card.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		await _frames(4)
		_save(_view().get_region(Rect2i(card.get_global_rect()).grow(4).intersection(VIEW)), "spell_card_" + id)
		spells.remove_child(card)
		card.queue_free()
	spells.odds_button.pressed.emit()
	await _shot("spells_odds")
	await _free(spells)

	var skills: Control = load("res://ui/skill_browser.gd").new()
	root.add_child(skills)
	for id: String in ["pathfinding", "necromancy", "air_magic", "luck", "intelligence", "artillery", "navigation", "diplomacy"]:
		skills.select(id)
		await _shot("skills_" + id)
	await _free(skills)


# The Mage Guild's tables of odds: the skills, ordered by a class and with a
# cell pointed at, and each spell level. The guild's tome that opens them comes
# first: as it lies there, pointed at and with the keyboard's focus.
func _set_chances() -> void:
	var guild: Control = load("res://ui/mage_guild_window.gd").new("necropolis")
	root.add_child(guild)
	await _shot("guild")
	guild.list_buttons["chances"].mouse_entered.emit()
	await _shot("guild_pointed")
	guild.list_buttons["chances"].mouse_exited.emit()
	guild.list_buttons["chances"].grab_focus()
	await _shot("guild_focused")
	await _free(guild)
	var window: Control = load("res://ui/chances_window.gd").new("necropolis")
	root.add_child(window)
	await _shot("skills")
	window._point(Vector2i(4, 6))
	await _shot("skills_pointed")
	window.point_at_town("rampart")
	await _shot("skills_town")
	window.point_at(3, -1)
	await _shot("skills_class")
	window.point_at(-1, window.columns.find("archery"))
	await _shot("skills_column")
	window._point(Vector2i(-1, -1))
	window.order_by(8)
	await _shot("skills_ordered")
	window.show_table("spells")
	for level: int in window.level_buttons:
		window.show_level(level)
		await _shot("spells_%d" % level)
	window.order_by(4)
	await _shot("spells_ordered")
	# Town Portal is offered from Hard up.
	root.get_node("Settings").difficulty = "hard"
	window.show_table("spells")
	window.show_level(4)
	await _shot("spells_4_hard")
	# As if the level had both levels' spells: more than one page holds.
	for i in window.rows.size():
		window._shares[i].merge(load("res://scripts/level_up_chances.gd").spell_shares(3, window.rows[i]["id"]))
	window._all.append_array(load("res://scripts/level_up_chances.gd").spells(3).map(func(spell: Dictionary) -> String: return spell["id"]))
	window._show_page()
	await _shot("spells_many")
	root.get_node("Settings").difficulty = "normal"
	await _free(window)


# The main menu as a new player first sees it, each button's hint, and its notes:
# the update question, leaving the game, an old save. HommDialog is not named
# here: a script named on the command line is read before the autoloads are.
func _set_menu() -> void:
	var menu: Control = load("res://ui/main_menu.tscn").instantiate()
	root.add_child(menu)
	await _shot("first")
	for child in menu.get_children():
		if child.has_method("use_words"):
			child.queue_free()
	await _shot("plain")
	for id: String in menu._buttons:
		var at: Vector2 = menu._buttons[id].get_global_rect().get_center()
		for step in 3:
			_move_mouse(at + Vector2(step, 0))
			await _frames(2)
		await create_timer(_hover_wait(), true, false, true).timeout
		await _frames(2)
		_save(_view(), "hover_" + id)
	_move_mouse(Vector2(300, 300))
	await _frames(2)
	menu._ask_quit()
	await _shot("quit")
	for child in menu.get_children():
		if child.has_method("use_words"):
			child.queue_free()
	menu._tell_old_save()
	await _shot("old_save")
	# A check that never goes online: only what its notes read.
	var check: Node = load("res://scripts/update_check.gd").new()
	for note: Callable in [menu._tell_update.bind("9.9.9", "https://example.invalid", check),
			menu._tell_update_failed.bind("the file is not whole", "https://example.invalid")]:
		for child in menu.get_children():
			if child.has_method("use_words"):
				child.queue_free()
		await _frames(2)
		note.call()
		await _shot("update_" + str(note.get_method()).trim_prefix("_tell_update").trim_prefix("_").rstrip("_") + "note")
	await _close_notes(menu)
	check.download = {"name": "none.exe", "size": 1048576}
	menu._tell_update("9.9.9", "https://example.invalid", check, "9.9.9")
	await _shot("update_gone_back_from")
	check.free()
	await _free(menu)
	await _menu_updates()
	await _menu_credits()
	await _menu_install()
	await _menu_without_art()


# The menu while an update downloads and while art is imported, and with the
# Ultimate Prestige's badge. Nothing goes online: the check is a stand-in.
func _menu_updates() -> void:
	var menu: Control = load("res://ui/main_menu.tscn").instantiate()
	root.add_child(menu)
	await _close_notes(menu)
	var stand_in := GDScript.new()
	stand_in.source_code = "extends \"res://scripts/update_check.gd\"\nfunc start_download(_file: String) -> String:\n\treturn \"\"\n" \
			+ "func download_progress() -> float:\n\treturn 0.42\nfunc cancel_download() -> void:\n\tpass\n"
	stand_in.reload()
	var check: Node = stand_in.new()
	check.download = {"name": "none.exe", "size": 1048576}
	menu._download_update(check, "9.9.9", "https://example.invalid", func(_file: String) -> String: return "")
	await _shot("update_downloading")
	await _close_notes(menu)
	menu._tell_checked("You have the newest version, %s." % ProjectSettings.get_setting("application/config/version", ""))
	await _shot("update_newest")
	await _close_notes(menu)
	check.free()
	root.get_node("SaveData").set_prestige(3)
	menu._show_prestige()
	await _shot("prestige")
	root.get_node("SaveData").set_prestige(0)
	await _free(menu)
	menu = load("res://ui/main_menu.tscn").instantiate()
	menu.importing = true
	root.add_child(menu)
	var importer: Node = load("res://scripts/background_import.gd").new()
	root.add_child(importer)
	importer.set_process(false)
	importer._label.text = "Importing art: 1204 of 3187"
	importer._label.show()
	await _frames(2)
	importer.place_line(importer._label, 0)
	await _shot("importing")
	await _free(importer)
	await _free(menu)


# Closes the menu's message boxes.
func _close_notes(menu: Control) -> void:
	for child in menu.get_children():
		if child.has_method("use_words"):
			child.queue_free()
	await _frames(2)


# The Credits: as they come up, the game's own, a licence, and the last line.
func _menu_credits() -> void:
	var credits: Control = load("res://ui/credits.gd").new()
	root.add_child(credits)
	credits.set_process(false)
	await _frames(4)
	var tall: float = credits.column.size.y
	for place: Array in [["start", 420.0], ["ours", 0.0], ["game", -900.0], ["licences", -tall * 0.5], ["end", 300.0 - tall]]:
		credits.column.position.y = roundf(place[1])
		await _shot("credits_" + place[0])
	await _free(credits)


# The install screen's places and the window of an update installing itself.
# Neither is ever let to install: no installer is given, and the update's window stands still.
func _menu_install() -> void:
	for existing: String in ["", "C:/Games/H3Survivors"]:
		var install: Control = load("res://ui/install_place.gd").new()
		install.look_for_install = false
		install.existing = existing
		install.can_install = true
		root.add_child(install)
		await _shot("install_new" if existing.is_empty() else "install_update")
		if existing.is_empty():
			for id: String in ["homm", "elsewhere"]:
				install.choose(id)
				await _shot("install_" + id)
		await _free(install)
	var update: Control = load("res://ui/update_finish.gd").new()
	update.set_process(false)
	root.add_child(update)
	update.set_process(false)
	await _shot("finish_waiting")
	update._label.text = "Installing version 9.9.9: 42%"
	await _shot("finish_installing")
	update._fail("The old version is still running. Close it, then start the game again.")
	await _shot("finish_failed")
	await _close_notes(update)
	update._label.text = "Starting version 9.9.9..."
	update._marker = "{\"version\": \"9.9.8\"}"
	update._offer_way_back()
	await _shot("finish_way_back")
	await _free(update)


# What a player sees before any art is imported: the import window, as found and
# at work, the menu with only Import and Quit, and the install screen.
func _menu_without_art() -> void:
	var assets := root.get_node("AssetDB")
	var kit: Script = load("res://ui/ui_kit.gd")
	var usual: String = assets._roots[0]
	assets._roots[0] = "res://assets/none/"
	_drop_look(assets, kit)
	var importer: Node = load("res://scripts/background_import.gd").new()
	root.add_child(importer)
	importer.set_process(false)
	var first: Control = load("res://ui/first_run.tscn").instantiate()
	first.importer = importer
	root.add_child(first)
	first._path.text = "C:\\GOG Games\\HoMM 3 Complete"
	first._status.text = "Found an install. Your game files are only read, never changed."
	await _shot("first_run")
	first._path.text = ""
	first._status.text = "Choose the folder of your HoMM3 Complete install."
	await _shot("first_run_not_found")
	first._path.text = "C:\\GOG Games\\HoMM 3 Complete"
	first._set_busy(true)
	first._show_progress({"done": 1204, "total": 3187, "current": "creature/necropolis/skeleton_warrior"})
	await _shot("first_run_importing")
	first._show_error("Heroes3.exe was not found in that folder")
	await _shot("first_run_failed")
	await _free(first)
	await _free(importer)
	var menu: Control = load("res://ui/main_menu.tscn").instantiate()
	menu.needs_import = true
	root.add_child(menu)
	await _close_notes(menu)
	await _shot("without_art")
	await _free(menu)
	var install: Control = load("res://ui/install_place.gd").new()
	install.look_for_install = false
	install.can_install = true
	root.add_child(install)
	await _shot("install_without_art")
	await _free(install)
	assets._roots[0] = usual
	_drop_look(assets, kit)


# Has the art looked up again and the theme made anew, as UIKit.reload() does. Not
# called by that name on a loaded script: that would be the script's own reload.
func _drop_look(assets: Node, kit: Script) -> void:
	assets.clear_cache()
	kit._theme = null
	kit._share_fonts(null)


# The High Scores and Recent Runs, empty and with runs of every kind: Victory
# with a Tavern goal, an Impossible+ tier, a Tactical retreat, a Secondary Hero,
# a run of an older game, runs left from System Options.
func _set_scores() -> void:
	var save := root.get_node("SaveData")
	var screen: Control = load("res://ui/high_scores.tscn").instantiate()
	root.add_child(screen)
	await _shot("empty")
	var recent: Control = screen.open_recent_runs()
	await _shot("recent_empty")
	recent.close()
	await _free(screen)

	save.add_high_score("sandro", 84, 20314, 7, true, "Slayer", 91250, false, "", "Impossible+3",
			{"hero": "sandro", "days": 84})
	save.add_high_score("orrin", 84, 15120, 7, true, "", 60480, false, "rion", "Hard")
	save.add_high_score("solmyr", 61, 9980, 7, false, "Acquire an Artifact", 30120, false, "", "Normal")
	save.add_high_score("gunnar", 40, 4012, 7, false, "", 12003, true, "", "Easy")
	save.add_high_score("crag_hack", 12, 311, 7, false, "", 950, false, "", "Normal")
	save.add_high_score("sandro", 9, 120, 7, false, "", 400, false, "", "Normal")
	save._high_scores[-1]["game_version"] = "0.5.17"
	save.add_high_score("vidomina", 3, 14, 7, false, "", 40, false, "", "Normal")
	save._high_scores[-1].erase("game_version")
	for run: Dictionary in [
			{"hero": "sandro", "victory": true, "days": 84, "level": 31, "difficulty": "Impossible+3"},
			{"hero": "orrin", "secondary_hero": "rion", "victory": false, "days": 24, "level": 10, "difficulty": "Hard"},
			{"hero": "gunnar", "retreat": true, "victory": false, "days": 40, "level": 17, "difficulty": "Easy"},
			{"hero": "solmyr", "left": "restart", "victory": false, "days": 2, "level": 3, "difficulty": "Normal"},
			{"hero": "crag_hack", "left": "quit", "victory": false, "days": 12, "level": 8, "difficulty": "Normal"}]:
		var kept := run.duplicate()
		kept["log"] = {"game_version": String(ProjectSettings.get_setting("application/config/version", ""))}
		save.add_recent_run(kept)
	save.add_recent_run({"hero": "vidomina", "victory": false, "days": 3, "level": 2, "difficulty": "Normal"})
	save.add_recent_run({"hero": "orrin", "secondary_hero": "rion", "left": "restart", "victory": false, "days": 84,
			"level": 31, "difficulty": "Impossible+3", "log": {"game_version": "0.5.17"}})
	screen = load("res://ui/high_scores.tscn").instantiate()
	root.add_child(screen)
	await _shot("filled")
	# The two side buttons are turned, so the pointer is put on them by hand.
	var spots := {"hint_recent": Vector2(291, 273), "hint_export": Vector2(291, 505),
			"hint_exit": screen.back_button.get_global_rect().get_center(),
			"hint_row": screen.row_spots[0].get_global_rect().get_center()}
	for spot: String in spots:
		for step in 3:
			_move_mouse(spots[spot] + Vector2(step, 0))
			await _frames(2)
		await create_timer(_hover_wait(), true, false, true).timeout
		await _frames(2)
		_save(_view(), spot)
	_move_mouse(Vector2(300, 300))
	await _frames(2)
	recent = screen.open_recent_runs()
	await _shot("recent_filled")
	recent.close()
	await _free(screen)
	await _scores_more(save)


# Every row filled, long names and long goals; Recent Runs past its ten rows; the
# note after an export.
func _scores_more(save: Node) -> void:
	save._high_scores.clear()
	save._recent_runs.clear()
	var goals := ["Giant Killer", "", "Acquire an Artifact", "Slayer", "", "Clear the Skies", "", "", "Slayer", ""]
	var heroes := ["sephinroth", "crag_hack", "lord_haart", "gurnisson", "theodorus", "darkstorn", "piquedram", "josephine", "sandro", "solmyr"]
	for i in heroes.size():
		var days: int = [84, 84, 84, 84, 77, 61, 40, 24, 9, 1][i]
		var second: String = ["crag_hack", "", "", "rion", "", "", "", "", "", ""][i]
		save.add_high_score(heroes[i], days, [120480, 20314, 15120, 9980, 7002, 4012, 2100, 940, 120, 3][i], 7, i < 4,
				goals[i], (10 - i) * 9000, i == 5, second, "Impossible+12" if i == 0 else "Hard", {"hero": heroes[i], "days": days})
	for i in 15:
		save.add_recent_run({"hero": heroes[i % 10], "secondary_hero": "crag_hack" if i % 7 == 0 else "", "victory": i % 4 == 0,
				"retreat": i % 5 == 1, "days": 84 if i % 4 == 0 else 5 * i, "level": 2 * i + 1,
				"difficulty": ["Easy", "Normal", "Hard", "Expert", "Impossible+12"][i % 5],
				"log": {"game_version": String(ProjectSettings.get_setting("application/config/version", ""))}})
	var screen: Control = load("res://ui/high_scores.tscn").instantiate()
	root.add_child(screen)
	await _shot("full")
	var recent: Control = screen.open_recent_runs()
	await _shot("recent_full")
	recent.close()
	load("res://scripts/run_export.gd").folder_override = _out.path_join("exports")
	screen.export_runs()
	await _shot("export_note")
	await _free(screen)


# Every secondary skill's card, its levels side by side in one picture.
func _set_skills() -> void:
	await _level_cards("skills", func(id: String, level: int) -> Control:
		return load("res://ui/info_cards.gd").skill(id, level))


# Every working spell's card, its levels side by side in one picture.
func _set_spells() -> void:
	await _level_cards("spells", func(id: String, level: int) -> Control:
		return load("res://ui/info_cards.gd").spell(id, level))


# One picture for each entry of that data file that is in the game: its card at each level, in a row.
func _level_cards(file: String, card: Callable) -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.09, 0.09, 0.09)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(backdrop)
	var holder := CenterContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(holder)
	var entries: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/%s.json" % file))[file]
	for entry: Dictionary in entries:
		if entry.get("status", "enabled") != "enabled":
			continue
		var levels: Array[Image] = []
		for level in int(entry.get("max_level", 3)):
			var window: Control = card.call(entry["id"], level + 1)
			if window == null:
				continue
			holder.add_child(window)
			await _frames(4)
			levels.append(_view().get_region(Rect2i(window.get_global_rect()).intersection(VIEW)))
			holder.remove_child(window)
			window.queue_free()
		var row := Image.create_empty(levels.reduce(func(sum: int, image: Image) -> int: return sum + image.get_width() + 6, 6),
				levels.reduce(func(most: int, image: Image) -> int: return maxi(most, image.get_height()), 0) + 12,
				false, Image.FORMAT_RGBA8)
		row.fill(backdrop.color)
		var x := 6
		for image: Image in levels:
			image.convert(Image.FORMAT_RGBA8)
			row.blit_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), Vector2i(x, 6))
			x += image.get_width() + 6
		_save(row, entry["id"])
	backdrop.queue_free()
	holder.queue_free()
	await _frames(2)


# A run of that Hero with nothing spawning, seeded as the command line asks.
func _run(hero := "sandro") -> Node:
	root.get_node("Rng").start_run()
	var run: Node = load("res://scenes/run.tscn").instantiate()
	root.add_child(run)
	run.start(hero)
	run.set_spawning(false)
	run.hero.invulnerable = _set != "hud" and _set != "hero"
	await _frames(SETTLE_FRAMES)
	return run


# Runs a debug command.
func _do(command: String) -> void:
	_console.execute(command)


# The whole view once it has settled.
func _shot(name: String) -> void:
	await _frames(SETTLE_FRAMES)
	_save(_view(), name)


# How long the pointer rests before a hover box is up: the game's own delay and a second.
func _hover_wait() -> float:
	return float(ProjectSettings.get_setting("gui/timers/tooltip_delay_sec", 0.5)) + 1.0


# The Town Hall's moving name shine (hall_glimmer), one picture every 0.05 s for
# about 3 s, into <out>/frames/ (compare_shots leaves that folder alone).
func _hall_frames() -> void:
	var folder := _out.path_join("frames")
	DirAccess.make_dir_recursive_absolute(folder)
	for index in 60:
		await create_timer(0.05).timeout
		_view().save_png(folder.path_join("town_hall_%02d.png" % index))


# The whole view as it is now.
func _view() -> Image:
	return root.get_texture().get_image()


# Saves a picture under this set's name.
func _save(image: Image, name: String) -> void:
	image.save_png(_out.path_join("%s_%s.png" % [_set, name]))


# A control's right-click card, cut to the card.
func _card(under: Node, control: Control, name: String) -> void:
	var popup: Node = load("res://ui/components/info_popup.gd").open_under(under, control.get_global_rect().get_center())
	if popup == null:
		print("ui_shots: no card for ", name)
		return
	await _frames(6)
	var content: Control = popup.get_child(0).get_child(0)
	_save(_view().get_region(Rect2i(content.get_global_rect().grow(6)).intersection(VIEW)), name)
	popup.close()
	await _frames(3)


# A card just made, shown over a screen, cut to the card.
func _made_card(over: Control, card: Control, name: String) -> void:
	over.add_child(card)
	card.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	await _frames(4)
	_save(_view().get_region(Rect2i(card.get_global_rect()).grow(4).intersection(VIEW)), name)
	over.remove_child(card)
	card.queue_free()


# The mouse over a control long enough for its hover box, by an input event of
# the script's own; the picture is the part of the view round it, that far to the right.
func _hover(control: Control, name: String, right := 100) -> void:
	var at := control.get_global_rect().get_center()
	for step in 3:
		_move_mouse(at + Vector2(step, 0))
		await _frames(2)
	await create_timer(_hover_wait(), true, false, true).timeout
	await _frames(2)
	var near := Rect2i(Rect2(at - Vector2(420, 60), Vector2(420 + right, 130))).intersection(VIEW)
	_save(_view().get_region(near), name)
	_move_mouse(Vector2(300, 300))
	await _frames(2)


# Tells the game the mouse is there, without moving the real one.
func _move_mouse(at: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	motion.relative = Vector2(1, 0)
	root.push_input(motion, true)
