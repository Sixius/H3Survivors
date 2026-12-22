extends "res://tools/window_shots.gd"
## Pictures of the game's screens in set states, for a before and after of a UI
## change: the HUD, the level-up window, the Hero screen, the end screen, New
## Game, the Town's windows, every map place's window and the Spell Book. Run it
## on two versions (tools\ui-shots.ps1) and lay the pictures side by side
## (tools/compare_shots.py). Not run by the checks.
##     godot --path . --script tools/ui_shots.gd -- <out folder> [--seed=7] [set ...]
## Sets: hud level_up hero end new_game town places spell_book skills spells artifacts options creatures browsers chances scores menu ground arrows siege_won shroud; none named is
## all of them. A picture is named <set>_<what>.png. Needs a window (not
## --headless). With --seed the map under the windows is the same every time,
## so two versions differ only where the change is. Uses window_shots' own save
## and settings files, removed at the end. The mouse is never moved: a hover is
## an input event of the script's own.

const SETS := ["hud", "level_up", "hero", "end", "new_game", "town", "places", "spell_book", "skills", "spells", "artifacts", "options", "creatures", "browsers", "chances", "scores", "menu", "ground", "arrows", "siege_won", "shroud"]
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
	var image := root.get_texture().get_image()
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
		_save(root.get_texture().get_image().get_region(wide), "%s_%d" % [name, time])
		if screen._cards.size() > 1:
			screen._cards[1].pressed.emit()
			await _frames(6)
			_save(root.get_texture().get_image().get_region(wide), "%s_%d_second" % [name, time])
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
	var ended: Dictionary = run._end_screen.stats.duplicate(true)
	await _free(run)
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
				_save(root.get_texture().get_image(), "%s_tab_%d" % [length, i])
		screen.show_statistics()
		await _shot(length + "_statistics")
		await _free(screen)
	# A Tactical retreat with the Tavern's goal met, which pays.
	var retreat: Node = load("res://ui/defeat_screen.tscn").instantiate()
	retreat.stats = _end_stats(ended.duplicate(true), true)
	retreat.stats.merge({"retreat": true, "goal": {"name": "Slayer", "text": "Defeat 2500 creatures", "mode": "also",
			"met": true, "won": false, "mult": 1.25, "gold": 1200, "progress": 2500, "count": 2500}}, true)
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
		"creature/black_dragon": {"taken": 212.0, "hits": 6, "blocked": 3.0, "prevented": 40.0, "blocked_by": {},
				"prevented_by": {}},
		"creature/archer": {"taken": 96.0, "hits": 31, "blocked": 12.0, "prevented": 22.0, "blocked_by": {},
				"prevented_by": {}},
		"creature/imp": {"taken": 0.3, "hits": 1, "blocked": 0.0, "prevented": 0.0, "blocked_by": {}, "prevented_by": {}}}
	stats["healed"] = {"creature/vampire": 140.0, "first_aid": 61.0, "necromancy": 0.4}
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


# New Game with two Towns' Heroes free, and each of its longer hints in the status bar.
func _set_new_game() -> void:
	var save := root.get_node("SaveData")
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
			_save(root.get_texture().get_image(), "hint_%02d" % count)
			count += 1
	await _free(screen)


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
			_save(root.get_texture().get_image(), "market_picked")
			screen._market.slider.set_value(2)
			screen._market.make_trade()
			await _frames(4)
			_save(root.get_texture().get_image(), "market_traded")
			screen._market.slider.set_value(1)
			await _frames(4)
			_save(root.get_texture().get_image(), "market_moved")
		screen.call("close_" + window)
		await _frames(3)
	await _free(screen)


# Every map place's window (or the line it says instead), each in a run of its own.
func _set_places() -> void:
	root.get_node("Settings").skill_place_windows = true
	var places: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/map_objects.json"))["objects"]
	for entry: Dictionary in places:
		await _place(entry["id"], false)
	for id: String in PLACES_GIVEN:
		await _place(id, true)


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


# The Artifacts screen with a few artifacts and with many, its slot filter, a
# card, and the Artifact Forge before and after Ultimate's Forge is unlocked.
func _set_artifacts() -> void:
	var save := root.get_node("SaveData")
	var rules: Script = load("res://scripts/town_rules.gd")
	var town: String = rules.town_ids()[0]
	var working: Array = (JSON.parse_string(FileAccess.get_file_as_string("res://data/artifacts.json"))["artifacts"] as Array) \
			.filter(func(entry: Dictionary) -> bool:
				return entry.get("status", "working") == "working" and not entry.has("parts"))
	for entry: Dictionary in working.slice(0, 6):
		save.add_artifact(town, entry["id"])
	var screen := await _artifacts_screen(town)
	for entry: Dictionary in working.slice(0, 3):
		screen.put_on(entry["id"])
	await _shot("few")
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


# The Artifacts screen of that Town, as New Game opens it.
func _artifacts_screen(town: String) -> Control:
	var screen: Control = load("res://ui/artifacts_screen.gd").new()
	screen.town_id = town
	root.add_child(screen)
	await _frames(4)
	return screen


# Options from the main menu: every tab, each setting's right-click card and hover
# box, Reset Progress' question; then System Options in a run with a Tavern quest,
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
	options.show_tab("general")
	for id: String in options.buttons:
		await _hover(options.buttons[id], "hover_button_" + id, 420)
	options.ask_reset()
	await _shot("reset_ask")
	await _free(options)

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
			_save(root.get_texture().get_image().get_region(around.intersection(VIEW)), "%s_%s" % [town, creature["id"]])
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
				_save(root.get_texture().get_image().get_region(both.intersection(VIEW)), "tip_%03d_%s" % [tips, creature["id"]])
				tips += 1
				text.point_at(Vector2.INF)
				await _frames(1)
			holder.remove_child(card)
			card.queue_free()
	backdrop.queue_free()
	holder.queue_free()
	await _frames(2)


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
		_save(root.get_texture().get_image().get_region(Rect2i(card.get_global_rect()).grow(4).intersection(VIEW)), "spell_card_" + id)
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
# cell pointed at, and each spell level.
func _set_chances() -> void:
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
		_save(root.get_texture().get_image(), "hover_" + id)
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
	check.free()
	await _free(menu)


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
		_save(root.get_texture().get_image(), spot)
	_move_mouse(Vector2(300, 300))
	await _frames(2)
	recent = screen.open_recent_runs()
	await _shot("recent_filled")
	recent.close()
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
			levels.append(root.get_texture().get_image().get_region(Rect2i(window.get_global_rect()).intersection(VIEW)))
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
	_save(root.get_texture().get_image(), name)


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
		root.get_texture().get_image().save_png(folder.path_join("town_hall_%02d.png" % index))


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
	_save(root.get_texture().get_image().get_region(Rect2i(content.get_global_rect().grow(6)).intersection(VIEW)), name)
	popup.close()
	await _frames(3)


# A card just made, shown over a screen, cut to the card.
func _made_card(over: Control, card: Control, name: String) -> void:
	over.add_child(card)
	card.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	await _frames(4)
	_save(root.get_texture().get_image().get_region(Rect2i(card.get_global_rect()).grow(4).intersection(VIEW)), name)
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
	_save(root.get_texture().get_image().get_region(near), name)
	_move_mouse(Vector2(300, 300))
	await _frames(2)


# Tells the game the mouse is there, without moving the real one.
func _move_mouse(at: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	motion.relative = Vector2(1, 0)
	root.push_input(motion, true)
