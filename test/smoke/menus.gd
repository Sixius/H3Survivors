# gdlint: disable=duplicated-load
extends "res://test/smoke/smoke_group.gd"
## Smoke checks: the main menu, New Game, Options, messages, High Scores, loading and credits.


# The menu itself, not main.tscn, which may open the importer first.
func _test_menu() -> void:
	# The update question and check stay out: smoke tests never go online.
	UpdateCheck.checked_this_session = true
	var menu: Control = load("res://ui/main_menu.tscn").instantiate()
	root.add_child(menu)
	await _frames(3)
	var focused := root.gui_get_focus_owner()
	# Without the art the menu offers only Import and Quit (_test_menu_before_import).
	if not _skip_without_art("the main menu's five buttons"):
		_check(focused != null and focused.name == "new_game", "main menu focuses New Game")
		_check(menu.find_children("*", "Button", true, false).map(func(b: Node) -> String: return b.name)
				== ["new_game", "towns", "high_score", "options", "quit"], "main menu has its five buttons")
	# A newer version found, its build downloadable: a game not run from its install
	# offers the page only (nothing goes online here).
	var check := UpdateCheck.new()
	check.download = {"name": "H3Survivors-beta-9.9.9.exe", "url": "https://github.com/x", "size": 1048576, "sha256": ""}
	menu.add_child(check)
	menu.call("_tell_update", "9.9.9", "https://example.com/page", check)
	var found: Node = menu.find_child("update_found", true, false)
	_check(found != null and found.find_children("*", "Label", true, false).any(
			func(label: Label) -> bool: return label.text.replace("\n", " ").contains("download page")),
			"an update found outside an install offers its download page")
	if found != null:
		found.free()
	# A version gone back from isn't told unasked; the next one is.
	for answer: Array in [["9.9.9", false], ["9.9.10", true]]:
		var quiet: Node = menu.call("_new_check", "9.9.9")
		quiet.found.emit(answer[0], "")
		var told: Node = menu.get_node_or_null("update_found")
		_check((told != null) == answer[1], "after going back from 9.9.9, %s is %s" % [answer[0], "told" if answer[1] else "not told"])
		if told != null:
			told.free()
		quiet.free()
	await _check_now_answers(menu)
	menu.queue_free()
	var save := _node("SaveData")
	var unlocked: Array = save.towns_unlocked()
	save.reset_towns_unlocked()
	menu = load("res://ui/main_menu.tscn").instantiate()
	root.add_child(menu)
	await _frames(2)
	_check(menu.find_child("towns", true, false).disabled, "Towns is greyed until a Town is unlocked")
	menu.queue_free()
	for id: String in unlocked:
		save.unlock_town(id)
	await _frames(2)

	# Coming from 0.3: an old save.json beside a 0.4 save not written yet. Here the
	# run's own save is named save.json, so it stands in for the old one.
	var real_path: String = save.path
	save.path = _folder + save.SAVE_FILE
	_check(save.old_save_left(), "an old save is noticed while this version's is missing")
	load("res://ui/main_menu.gd").set("_old_save_told", false)
	menu = load("res://ui/main_menu.tscn").instantiate()
	root.add_child(menu)
	await _frames(2)
	var note: Control = menu.find_child("old_save_note", true, false)
	var said: bool = note != null and note.find_children("*", "Label", true, false).any(
			func(label: Label) -> bool: return label.text.contains("0.3"))
	_check(said and note.cancel_button.get_parent() == null, "the main menu says old saves can't be used, with OK only")
	menu.queue_free()
	menu = load("res://ui/main_menu.tscn").instantiate()
	root.add_child(menu)
	await _frames(2)
	_check(menu.find_child("old_save_note", true, false) == null, "once a session")
	menu.queue_free()
	save.save()
	menu = load("res://ui/main_menu.tscn").instantiate()
	root.add_child(menu)
	await _frames(2)
	_check(not save.old_save_left() and menu.find_child("old_save_note", true, false) == null
			and FileAccess.file_exists(real_path), "not once this version has saved; the old one is still there")
	menu.queue_free()
	for file_path: String in [save.path, save.path + ".bak"]:
		if FileAccess.file_exists(file_path):
			DirAccess.remove_absolute(file_path)
	save.path = real_path
	await _frames(1)


# Nothing imported yet: only Import and Quit can be pressed.
func _test_menu_before_import() -> void:
	var menu: Control = load("res://ui/main_menu.tscn").instantiate()
	menu.needs_import = true
	var asked := [0]
	menu.import_requested.connect(func() -> void: asked[0] += 1)
	root.add_child(menu)
	await _frames(3)
	var enabled := menu.find_children("*", "Button", true, false) \
			.filter(func(b: Button) -> bool: return not b.disabled).map(func(b: Node) -> String: return b.name)
	_check(enabled == ["quit", "import"], "before an import only Quit and Import work")
	var focused := root.gui_get_focus_owner()
	_check(focused != null and focused.name == "import", "the menu focuses Import")
	(focused as Button).pressed.emit()
	_check(asked[0] == 1, "Import asks for the import screen")
	menu.queue_free()
	await _frames(2)


# An import running in the background: everything but New Game works.
func _test_menu_while_importing() -> void:
	var menu: Control = load("res://ui/main_menu.tscn").instantiate()
	menu.needs_import = true
	menu.importing = true
	root.add_child(menu)
	await _frames(3)
	var enabled := menu.find_children("*", "Button", true, false) \
			.filter(func(b: Button) -> bool: return not b.disabled).map(func(b: Node) -> String: return b.name)
	_check(enabled == ["towns", "high_score", "options", "quit"], "while importing all but New Game work")
	var focused := root.gui_get_focus_owner()
	_check(focused != null and focused.name == "towns", "the menu focuses Towns while importing")
	menu.queue_free()
	await _frames(2)


func _test_hero_select() -> void:
	var save := _node("SaveData")
	save.reset_towns_unlocked()
	var pick: Control = load("res://ui/town_pick.gd").new()
	root.add_child(pick)
	await _frames(3)
	var picked: Array = []
	pick.town_chosen.connect(func(id: String) -> void: picked.append(id))
	# Every Town has a starting Hero since 2026-12-01; one without would be greyed.
	_check(pick.town_spots.size() == 9 and pick.chosen_id == "castle"
			and pick.town_spots.values().all(func(spot: Control) -> bool: return not spot.disabled),
			"the first New Game shows every Town, each with a starting Hero")
	_check(pick.find_children("*", "Label", true, false).any(func(label: Label) -> bool:
		return label.text.contains("unlocked later")), "the Town pick says the others are unlocked later")
	pick.town_spots["necropolis"].pressed.emit()
	pick.choose_button.pressed.emit()
	_check(picked == ["necropolis"], "Choose picks the Town clicked")
	pick.queue_free()

	var hero_pick: Control = load("res://ui/hero_pick.gd").new()
	hero_pick.town_id = "castle"
	root.add_child(hero_pick)
	await _frames(3)
	var chosen: Array = []
	hero_pick.hero_chosen.connect(func(id: String) -> void: chosen.append(id))
	var spots: Dictionary = hero_pick.hero_spots
	# The Town's whole roster, greyed ones too, comes from HoMM3's imported Hero lists.
	if not _skip_without_art("the Hero pick's greyed Heroes"):
		_check(spots.has("adelaide") and not spots["adelaide"].disabled and not spots["orrin"].disabled
				and spots.values().any(func(spot: Control) -> bool: return spot.disabled),
				"the Hero pick shows the Town's Heroes, greying those not in the game")
	_check(hero_pick.find_children("*", "Label", true, false).any(func(label: Label) -> bool:
		return label.text.contains("unlocked later")), "the Hero pick says the others are unlocked later")
	_check(not hero_pick.specialty_text.is_empty() and hero_pick.find_children("*", "Label", true, false).any(
			func(label: Label) -> bool: return label.text == hero_pick.specialty_text),
			"the first Hero pick tells the chosen Hero's specialty without a right-click")
	var card: Control = hero_pick.hero_card("orrin")
	_check(card.find_children("*", "Label", true, false).any(
			func(label: Label) -> bool: return label.text.contains("Archery")), "a Hero's card tells who they are")
	card.free()
	spots["orrin"].pressed.emit()
	hero_pick.choose_button.pressed.emit()
	_check(chosen == ["orrin"], "Choose picks the Hero clicked")
	hero_pick.queue_free()
	save.unlock_town("necropolis")
	save.free_hero("sandro")

	var screen: Control = load("res://ui/hero_select.tscn").instantiate()
	root.add_child(screen)
	await _frames(3)
	_check(screen.selected_id == "sandro", "a Hero is preselected")
	screen.town_spot.pressed.emit()
	await _frames(1)
	var castle: Control = screen.picker.town_spots["castle"]
	_check(castle.disabled and castle.has_node("lock") and castle.hint.contains("Take its castle"),
			"a Town not unlocked is greyed with a lock and says how to open it")
	screen.picker.close()
	screen.queue_free()
	save.unlock_town("castle")
	save.free_hero("adelaide")
	var tower_was_unlocked: bool = "tower" in save.towns_unlocked()
	var tower_freed: Array = save.heroes_freed().filter(func(id: String) -> bool:
		return HeroData.find(id).get("town", "") == "tower")
	save._heroes_freed = save._heroes_freed.filter(func(id: String) -> bool: return not id in tower_freed)
	save.unlock_town("tower")
	screen = load("res://ui/hero_select.tscn").instantiate()
	root.add_child(screen)
	await _frames(3)
	var settings := _node("Settings")
	var previous_difficulty: String = settings.difficulty
	var previous_plus: int = settings.impossible_plus
	var locks_shown := true
	for id: String in screen.difficulty_spots:
		var spot: ChoiceIcon = screen.difficulty_spots[id]
		var open: bool = settings.difficulty_unlocked(id)
		locks_shown = locks_shown and spot.disabled != open and (spot.get_node_or_null("lock") == null) == open \
				and spot.hint.contains("to unlock") != open
	_check(locks_shown and settings.difficulty_unlocked(settings.difficulty),
			"locked difficulties are greyed with a hint, and never the one chosen")
	settings.impossible_plus = 0
	screen.difficulty_spots["impossible"].pressed.emit()
	var details: Label = screen.find_child("difficulty_details", true, false)
	_check(settings.difficulty == "impossible" and not screen.plus_up.visible and not screen.plus_down.visible
			and not details.text.contains("Impossible+") and screen.plus_label.text.is_empty(),
			"nothing tells of Impossible+ before a Victory on Impossible")
	save.add_difficulty_won("impossible")
	screen.difficulty_spots["expert"].pressed.emit()
	_check(screen.plus_up.disabled, "Impossible+ waits for Impossible to be chosen")
	screen.difficulty_spots["impossible"].pressed.emit()
	_check(screen.plus_up.visible and not screen.plus_up.disabled and screen.plus_down.disabled
			and details.text.contains("Impossible"),
			"after a Victory on Impossible, Impossible+ can be raised")
	screen.plus_up.pressed.emit()
	screen.plus_up.pressed.emit()
	screen.plus_down.pressed.emit()
	_check(settings.impossible_plus == 1 and screen.plus_label.text == "+1 / %d" % settings.impossible_plus_open()
			and (screen.find_child("difficulty", true, false) as Label).text == "Impossible"
			and details.text.begins_with("Difficulty: Impossible+1\n")
			and settings.difficulty == "impossible", "+ raises Impossible+ and - lowers it")
	screen.step_impossible_plus(-5)
	_check(settings.impossible_plus == 0 and screen.plus_label.text == "+0 / %d" % settings.impossible_plus_open(),
			"Impossible+ stops at Impossible")
	settings.impossible_plus = settings.impossible_plus_open() + 7
	screen.step_impossible_plus(-1)
	_check(settings.impossible_plus == settings.impossible_plus_open() - 1,
			"a tier left from before a reset steps down from the one shown")
	settings.impossible_plus = previous_plus
	settings.difficulty = previous_difficulty
	save._difficulties_won.erase("impossible")
	var begun: Array = []
	screen.begin_requested.connect(func(id: String) -> void: begun.append(id))
	_check(screen.start_spots.size() == 3, "New Game shows the starting spell and skills")
	_check(screen.specialty_spot != null and screen.specialty_spot.hint.begins_with("Specialty: ")
			and not screen.specialty_text.text.is_empty(), "and the Hero's specialty with what it does, at a glance")
	screen.town_spot.pressed.emit()
	await _frames(1)
	var picker: Control = screen.picker
	_check(picker.town_spots.size() == 9 and picker.town_spots["inferno"].disabled,
			"the pick window shows the Towns, greying those without a Hero")
	picker.town_spots["castle"].pressed.emit()
	await _frames(1)
	_check(screen.selected_id == "adelaide", "picking a Town picks its Hero")
	_check(picker.card_id == "adelaide", "the pick window shows the chosen Hero's card beside the Heroes")
	picker.hero_spots["orrin"].mouse_entered.emit()
	_check(picker.card_id == "orrin" and screen.selected_id == "adelaide",
			"pointing at a Hero shows their card without picking them, a locked one too")
	picker.hero_spots["orrin"].mouse_exited.emit()
	_check(picker.card_id == "adelaide", "and the chosen Hero's again when the mouse leaves")
	picker.show_choice("castle", "")
	_check(picker.card_id == "" and picker._card == null, "with Random no Hero's card stays")
	picker.show_choice("castle", "adelaide")
	var orrin: Control = picker.hero_spots.get("orrin")
	_check(orrin != null and orrin.disabled and orrin.has_node("lock") and orrin.hint.contains("Prison"),
			"a locked Hero is greyed with a lock: freed from a Prison")
	await _right_click(picker.hero_spots["adelaide"])
	_check(_popups().size() == 1 and screen.selected_id == "adelaide" and is_instance_valid(picker),
			"right-clicking a Hero in the pick window shows their card without picking them")
	root.get_tree().call_group("homm_info_popup", "close")
	await _frames(1)
	var asked: Array = []
	screen.hero_pick_requested.connect(func(id: String) -> void: asked.append(id))
	_check("tower" in screen.new_towns and not picker.town_spots["tower"].disabled
			and picker.town_spots["tower"].hint.contains("first Hero"),
			"a Town unlocked with no Hero yet can be chosen in the pick window")
	picker.town_spots["tower"].pressed.emit()
	await _frames(2)
	_check(asked == ["tower"] and not is_instance_valid(picker) and screen.selected_id == "adelaide",
			"choosing it asks for its first Hero, and only then")
	screen.town_spot.pressed.emit()
	await _frames(1)
	picker = screen.picker
	picker.town_spots["necropolis"].pressed.emit()
	await _frames(1)
	picker.hero_spots["sandro"].pressed.emit()
	await _frames(2)
	_check(screen.selected_id == "sandro" and not is_instance_valid(picker), "picking a Hero closes the pick window")
	screen.begin_button.pressed.emit()
	_check(begun == ["sandro"], "Begin asks for a run with that Hero")
	screen.queue_free()
	if not tower_was_unlocked:
		save._towns_unlocked.erase("tower")
	save._heroes_freed.append_array(tower_freed)
	save.save()
	await _frames(2)


# Options' Check Now: its button says so while it runs, and every answer is told
# (given by hand here: nothing goes online).
func _check_now_answers(menu: Control) -> void:
	menu.call("_show_overlay", load("res://ui/options.tscn"), "options")
	await _frames(2)
	var options: Control = menu.get_children().filter(func(child: Node) -> bool: return child.has_signal("update_check_requested"))[0]
	_check(options.buttons.has("check_now"), "the main menu's Options have Check Now")
	var row: Control = options.switch_spots["check_updates"]
	_check(not row.get_global_rect().intersects(options.buttons["check_now"].get_global_rect()),
			"Check Now lies beside its switch, not over it")
	for answer: Array in [["", "newest version"], ["no answer (result 2, HTTP 0)", "No answer came"]]:
		var check: Node = menu.call("_new_check_now", options)
		_check(options.checking and options.buttons["check_now"].text == "Checking...", "Check Now says that it checks")
		check.nothing_found.emit(answer[0])
		var told: Node = menu.get_node_or_null("update_checked")
		_check(not options.checking and told != null and told.find_children("*", "Label", true, false).any(
				func(label: Label) -> bool: return label.text.replace("\n", " ").contains(answer[1])),
				"Check Now tells the answer: %s" % answer[1])
		if told != null:
			told.free()
	var newer: Node = menu.call("_new_check_now", options)
	newer.found.emit("9.9.9", "")
	_check(menu.get_node_or_null("update_found") != null and menu.get_node_or_null("update_checked") == null,
			"Check Now tells a newer version once")
	menu.importing = true
	options.update_check_requested.emit()
	_check(not options.checking and menu.get_node_or_null("update_checked") != null, "Check Now waits for an import")
	menu.importing = false


func _test_options() -> void:
	var settings := _node("Settings")
	var save := _node("SaveData")
	var previous := [settings.master_volume, settings.music_volume, settings.effects_volume, settings.muted]
	var options: Control = load("res://ui/options.tscn").instantiate()
	root.add_child(options)
	await _frames(2)
	settings.music_volume = 100.0
	var music := AudioServer.get_bus_index("Music")
	options.step("music_volume", -1)
	_check(is_equal_approx(settings.music_volume, 800.0 / 9.0) and AudioServer.get_bus_volume_db(music) < 0.0, "a volume step is applied")
	options.toggle_mute()
	_check(settings.muted and AudioServer.is_bus_mute(0), "mute silences everything")
	save.load_save()
	_check(is_equal_approx(settings.music_volume, 800.0 / 9.0) and settings.muted, "sound settings are saved")
	settings.master_volume = previous[0]
	settings.music_volume = previous[1]
	settings.effects_volume = previous[2]
	settings.muted = previous[3]
	_check(options.buttons.has("credits") and not options.buttons.has("restart"),
			"the main menu's Options have the Credits")
	var shake: bool = settings.camera_shake
	options.toggle("camera_shake")
	_check(settings.camera_shake != shake, "a switch flips its setting")
	settings.camera_shake = shake
	_check(not settings.debug_options and not options.switch_spots.has("castle_courtyard")
			and not options.switch_spots.has("hero_directions"), "the options for testing are left out while Debug is off")
	options.toggle("debug_options")
	options.toggle("castle_courtyard")
	_check(not settings.castle_courtyard and options.switch_spots.has("castle_courtyard"),
			"the castle courtyard has its own switch, on by default")
	settings.castle_courtyard = true
	_check(options.version_label != null and options.version_label.text == "Version %s"
			% ProjectSettings.get_setting("application/config/version"), "Options show the game's version")
	for tab: String in options.tab_buttons:
		_check(options.page_bottom(tab) <= options.VERSION_LINE.position.y,
				"the %s tab's rows end above the version line" % tab)
	_check(settings.grail_hunt and not settings.level_up_spells
			and options.switch_spots.has("grail_hunt") and options.switch_spots.has("level_up_spells"),
			"Grail hunt and level-up spells have switches: on and off by default")
	var options_data: GDScript = load("res://scripts/options_data.gd")
	var explained := true
	for id: String in options.switch_spots:
		if (options_data.setting(id).get("info", []) as Array).is_empty():
			explained = false
			continue
		var info: Control = options.switch_card(id)
		explained = explained and info != null
		info.free()
	# Ultimate's options aren't listed before what they are about is unlocked.
	var switches := 0
	for id: String in options_data.data()["settings"]:
		if options_data.setting(id)["kind"] == "switch" and options_data.in_window(id):
			switches += 1
	_check(explained and options.switch_spots.size() == switches - options.ULTIMATE_OPTIONS.size(),
			"every switch has a right-click window saying what it does")
	_check(not options.ULTIMATE_OPTIONS.keys().any(func(id: String) -> bool: return options.switch_spots.has(id)),
			"an option of Ultimate's is hidden until its part is unlocked")
	_check(settings.scaling == "sharp" and options.cycle_spots.has("scaling"),
			"Scaling has its own row, sharp by default")
	options.cycle("scaling")
	_check(settings.scaling == "xbr", "the Scaling row steps through its choices")
	options.cycle("scaling")
	options.cycle("scaling")
	save.load_save()
	_check(settings.scaling == "nearest", "the scaling is saved")
	options.cycle("scaling")
	_check(settings.scaling == "sharp", "after the last choice comes the first")
	var scaler := _node("ScreenScaler")
	_check(scaler.prescale(Vector2i(1920, 1080), Vector2i(1280, 720), "sharp") == Vector2(2, 2)
			and scaler.prescale(Vector2i(2560, 1440), Vector2i(1280, 720), "sharp") == Vector2(2, 2)
			and scaler.prescale(Vector2i(1280, 720), Vector2i(1280, 720), "sharp") == Vector2.ONE
			and scaler.prescale(Vector2i(1920, 1080), Vector2i(1280, 720), "smooth") == Vector2.ONE,
			"sharp scaling enlarges by the next whole number up")
	var mark: TextureRect = options._marks["hero_directions"] as TextureRect
	var shown: Texture2D = mark.texture if mark != null else null
	settings.hero_directions = not settings.hero_directions
	_check(mark == null or mark.texture != shown, "a setting changed by its key shows in the open window")
	settings.hero_directions = not settings.hero_directions
	options.toggle("debug_options")
	options.show_tab("spells")
	_check(options.choice_spots["mass_spells_at"][0].is_visible_in_tree()
			and not options.cycle_spots["screen_mode"].is_visible_in_tree()
			and options.tab_buttons["spells"].button_pressed and not options.tab_buttons["general"].button_pressed,
			"the Options tabs show one page at a time")
	options.tab_buttons["adventure"].pressed.emit()
	_check(options.switch_spots["skill_place_windows"].is_visible_in_tree(), "a tab button opens its page")
	_check(settings.screen_mode == "window" and not settings.fullscreen and settings.max_fps == 0 and settings.vsync
			and settings.damage_numbers and settings.pause_on_focus_loss and not settings.spell_charge_percent
			and settings.excess_damage_shown,
			"the screen, frame limit, vertical sync, damage numbers, pause when away, spell charge and excess damage start as before")
	options.cycle("max_fps")
	options.cycle("screen_mode")
	save.load_save()
	_check(settings.max_fps == 30 and settings.screen_mode == "borderless" and settings.fullscreen,
			"the frame limit and the screen are saved")
	settings.fullscreen = false
	settings.screen_mode = "full_screen"
	settings.fullscreen = false
	settings.fullscreen = true
	_check(settings.screen_mode == "full_screen", "F11 goes back to the way of covering the screen used last")
	settings.screen_mode = "window"
	settings.max_fps = 0
	options.show_tab("general")
	await _test_browsers(options)
	await _test_reset_progress(options, save)
	options.queue_free()
	var fresh: Node = load("res://scripts/autoload/settings.gd").new()
	_check(fresh.master_volume == 50.0 and fresh.music_volume == 50.0 and fresh.effects_volume == 50.0,
			"the volumes start at the middle bar")
	fresh.free()
	var system: Control = load("res://ui/system_options.tscn").instantiate()
	root.add_child(system)
	await _frames(2)
	var in_run: Control = system.options
	_check(in_run.volume_bars.size() == 3 and in_run.buttons.has("restart") and not in_run.buttons.has("credits"),
			"System Options has the sound settings and the run's buttons")
	var resumes := [0]
	system.resumed.connect(func() -> void: resumes[0] += 1)
	in_run.buttons["spells"].pressed.emit()
	await _frames(2)
	await _action("ui_cancel")
	_check(in_run.browser == null and resumes[0] == 0, "in a run, Escape closes only the browser")
	var volume: float = settings.music_volume
	settings.music_volume = 50.0
	in_run._refresh()
	in_run.volume_bars["music_volume"].grab_focus()
	await _action("ui_right")
	_check(is_equal_approx(settings.music_volume, 600.0 / 9.0), "left and right move a volume")
	settings.music_volume = volume
	system.queue_free()
	await _frames(2)


# Reset Progress asks twice; only the second OK forgets anything. The save is
# put back afterwards.
func _test_reset_progress(options: Control, save: Node) -> void:
	var kept := FileAccess.get_file_as_string(_save_path) if FileAccess.file_exists(_save_path) else ""
	save.add_resource("gold", 100)
	save.unlock_town("castle")
	options.buttons["reset"].pressed.emit()
	await _frames(2)
	var first: Control = options.dialog
	first.ok_button.pressed.emit()
	await _frames(2)
	_check(is_instance_valid(options.dialog) and options.dialog != first and save.towns_unlocked().has("castle"),
			"Reset Progress asks a second time before forgetting anything")
	options.dialog.cancel_button.pressed.emit()
	await _frames(2)
	_check(save.towns_unlocked().has("castle") and int(save.resources().get("gold", 0)) >= 100,
			"Cancel the second time keeps everything")
	# As when the Prestige was open as the window was built.
	options.buttons[options.PRESTIGE] = load("res://ui/components/homm_button.gd").new("Prestige")
	options.add_child(options.buttons[options.PRESTIGE])
	options.ask_reset()
	await _frames(2)
	options.dialog.ok_button.pressed.emit()
	await _frames(2)
	options.dialog.ok_button.pressed.emit()
	await _frames(2)
	_check(not options.buttons.has(options.PRESTIGE), "the Prestige goes with the unlocks")
	_check(save.towns_unlocked().is_empty() and save.heroes_freed().is_empty() and save.resources().is_empty()
			and save.high_scores().is_empty() and save.artifacts("castle").is_empty()
			and is_instance_valid(options.dialog) and not options.dialog.cancel_button.is_inside_tree(),
			"after both OKs all progress is gone, and a message says so")
	options.dialog.ok_button.pressed.emit()
	_check(root.gui_get_focus_owner() == options.buttons["return"], "the keyboard goes back to Return")
	await _frames(2)
	if kept.is_empty():
		DirAccess.remove_absolute(_save_path)
		_remove_save_copies()
	else:
		_write_text(_save_path, kept)
	save.load_save()


func _test_browsers(options: Control) -> void:
	options.buttons["spells"].pressed.emit()
	await _frames(2)
	var book: Control = options.browser
	_check(book != null and book.spell_spots.size() == 12 and book.spread_count() == 6
			and not book.previous_corner.visible, "the spell browser has every spell, 12 to a pair of pages")
	var seen: int = book.spell_spots.size()
	while book.next_corner.visible:
		book.next_corner.pressed.emit()
		seen += book.spell_spots.size()
	_check(seen == 70 and book.previous_corner.visible, "the page corners reach all of them")
	book.select("fire")
	_check(book.spread == 0 and book.spell_spots.size() > 0, "a bookmark starts from the first page")
	book.spell_spots[0].pressed.emit()
	await _frames(2)
	_check(_popups().size() == 1, "a click tells about a spell")
	await _action("ui_cancel")
	_check(_popups().is_empty() and options.browser != null, "the next press closes only that")
	await _action("ui_cancel")
	_check(options.browser == null, "then Escape closes the book")
	options.buttons["skills"].pressed.emit()
	await _frames(2)
	var skills: Control = options.browser
	_check(skills != null and skills.skill_spots.size() == 28 and skills.chosen == "offense",
			"the skill browser has every skill")
	skills.skill_spots["diplomacy"].pressed.emit()
	_check(skills.chosen == "diplomacy", "picking a skill shows it")
	skills.close_button.pressed.emit()
	await _frames(1)
	_check(options.browser == null, "and its button closes it")


# The message boxes under a node.
func _dialogs(under: Node) -> Array:
	return under.get_children().filter(func(n: Node) -> bool:
		return n.get("ok_button") != null and not n.is_queued_for_deletion())


func _test_messages() -> void:
	var system: Control = load("res://ui/system_options.tscn").instantiate()
	root.add_child(system)
	var left := [0, 0]
	system.main_menu_requested.connect(func() -> void: left[0] += 1)
	system.resumed.connect(func() -> void: left[1] += 1)
	await _frames(2)
	var menu: Button = system.options.buttons["main_menu"]
	menu.pressed.emit()
	await _frames(2)
	_check(left[0] == 0 and _dialogs(system).size() == 1, "leaving a run asks first")
	await _action("ui_cancel")
	_check(_dialogs(system).is_empty() and left == [0, 0], "Escape answers no, and only that")
	menu.pressed.emit()
	await _frames(1)
	_dialogs(system)[0].ok_button.pressed.emit()
	_check(left[0] == 1, "the check mark answers yes")
	system.queue_free()
	await _frames(1)


func _test_high_scores() -> void:
	var save := _node("SaveData")
	_remove_save()
	save.load_save()
	save.add_high_score("sandro", 9, 40, 1)
	save.add_high_score("sandro", 84, 900, 2, true, "", -1, false, "gunnar")
	save.add_recent_run({"hero": "sandro", "secondary_hero": "gunnar", "days": 9, "level": 3})
	var screen: Control = load("res://ui/high_scores.tscn").instantiate()
	root.add_child(screen)
	var closed := [false]
	screen.closed.connect(func() -> void: closed[0] = true)
	await _frames(2)
	_check(screen.rows.size() == 2 and screen.rows[0]["Result"] == "Victory" and screen.rows[1]["Days"] == "9",
			"the high score screen lists the best runs first")
	_check(screen.rows[0]["Secondary"] == "Gunnar" and screen.rows[1]["Secondary"] == ""
			and "Sandro with Gunnar" in load("res://ui/recent_runs.gd").line(save.recent_runs()[0]),
			"they and Recent Runs name the Secondary Hero: " + str(screen.rows[0]))
	var past: Control = screen.open_recent_runs().open_run(0)
	await _frames(1)
	var named := past.find_children("*", "Label", true, false).any(func(label: Label) -> bool:
		return label.text == "Gunnar")
	_check(named, "and so does the run's end screen")
	screen.recent_runs.close()
	screen.back_button.pressed.emit()
	_check(closed[0], "and its exit button leaves it")
	screen.queue_free()
	await _frames(1)


func _test_loading_and_credits() -> void:
	var loading: Control = load("res://ui/loading_screen.gd").new()
	loading.hero_id = "sandro"
	var done := [false]
	loading.finished.connect(func() -> void: done[0] = true)
	root.add_child(loading)
	await _frames(2)
	_check(not done[0] and loading.progress() < 1.0, "the loading screen takes its time")
	await create_timer(1.5, true).timeout
	_check(done[0], "and finishes")
	loading.queue_free()

	var options: Control = load("res://ui/options.tscn").instantiate()
	root.add_child(options)
	await _frames(1)
	options.buttons["credits"].grab_focus()
	options.buttons["credits"].pressed.emit()
	await _frames(2)
	var credits: Control = options.get_child(options.get_child_count() - 1)
	_check(credits.get("column") != null and credits.column.get_child_count() >= 5, "Credits scroll")
	var credit_text := "\n".join(credits.column.get_children().map(func(label: Label) -> String: return label.text))
	_check("General Public License" in credit_text and "Godot Engine contributors" in credit_text
			and "FreeType" in credit_text, "the Credits carry our licence and Godot's notices")
	await _action("ui_cancel")
	_check(not is_instance_valid(credits) and root.gui_get_focus_owner() == options.buttons["credits"],
			"any press closes them")
	options.queue_free()
	await _frames(1)
