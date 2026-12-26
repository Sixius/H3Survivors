extends Node
## Entry point of the game. Shows one screen at a time.

const MAIN_MENU := preload("res://ui/main_menu.tscn")
const HERO_SELECT := preload("res://ui/hero_select.tscn")
const TOWN_PICK := preload("res://ui/town_pick.gd")
const HERO_PICK := preload("res://ui/hero_pick.gd")
const RUN := preload("res://scenes/run.tscn")
const FIRST_RUN := preload("res://ui/first_run.tscn")
const FIRST_RUN_SCRIPT := preload("res://ui/first_run.gd")
const INSTALL_PLACE := preload("res://ui/install_place.gd")
const LOADING := preload("res://ui/loading_screen.gd")
const UPDATE_FINISH := preload("res://ui/update_finish.gd")
## Also on the screens between the menu and a run: the last run's battle music
## would go on over them.
const MENU_MUSIC := "music/main_menu"

var _screen: Node
## Kept across screens, so the player can use the menus while it runs.
var _importer := BackgroundImport.new()
## Kept across screens, so the player can go on while the game is installed.
var _installer := BackgroundInstall.new()
## Why an import failed while another screen than the menu was up; told at the next menu.
var _import_error := ""


# Starts the bot, an update's installation, or the game. The order matters: nothing
# may read or write the save before this copy has claimed it.
func _ready() -> void:
	if OS.is_debug_build():
		var validator := DataValidator.new()
		validator.validate_all()
		validator.report()
	if (OS.is_debug_build() or OS.has_feature(AssetDB.BOT_BUILD)) and AutoplayBot.requested():
		add_child(AutoplayBot.new())
		return
	# A downloaded update installing itself: it neither claims nor reads the save.
	var finishing := GameUpdates.finish_args()
	if not finishing.is_empty() and OS.has_feature("template"):
		_show_update_finish(finishing)
		return
	# Before anything reads the settings: claiming reads the save again.
	var claimed := SaveData.claim_save()
	UIKit.apply_cursor()
	if not claimed:
		_show_already_running()
		return
	if _save_unusable():
		return
	GameLogs.point_here()
	GameFolder.note_moved()
	add_child(PadPointer.new())
	add_child(_importer)
	add_child(_installer)
	_importer.finished.connect(_on_import_finished)
	_importer.failed.connect(_on_import_failed)
	_register_commands()
	if GameFolder.should_offer():
		_show_install_place()
	else:
		_start()


# At the start, and again once an install has moved the save: true when another
# copy of the game holds the save or a newer game wrote it. Then this copy says so
# and closes, having written nothing.
func _save_unusable() -> bool:
	if SaveData.held_elsewhere():
		_show_already_running()
		return true
	if SaveData.newer_save_version() > 0:
		_show_closing(UIText.t("Your save is from a newer version of H3 Survivors, which this version can't read. " +
				"It is left as it is: start the newer version to go on. This copy will close."))
		return true
	return false


# A second copy of the game: it says so and closes on OK, having written nothing.
func _show_already_running() -> void:
	_show_closing(UIText.t("H3 Survivors is already open. Only one copy can run at a time, " +
			"so your progress is never overwritten. This copy will close."))


# A message whose OK closes the game.
func _show_closing(text: String) -> void:
	var dialog := HommDialog.new("", text, false)
	dialog.confirmed.connect(get_tree().quit)
	add_child(dialog)
	dialog.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


# After the install screen: its install may have moved this session to another save.
func _after_install_place() -> void:
	if not _save_unusable():
		_start()


# Imports first when the art is missing or out of date, else the main menu.
func _start() -> void:
	if ImporterRunner.is_needed() and _take_playtest_art():
		AssetDB.refresh_roots()
		AudioDB.refresh_roots()
		# The theme and cursor were made before the art was there.
		UIKit.reload()
		UIKit.apply_cursor()
	if not ImporterRunner.is_needed():
		_show_main_menu()
	elif _start_update():
		_show_main_menu()
	else:
		_show_first_run()


## Before an import: a finished playtest's newer art and sound (ArtPack.take_set),
## so the stable game that ends it needn't import them again. True when taken;
## an import then runs only if the asset map changed since, on top of them.
func _take_playtest_art() -> bool:
	if not PlaytestHandover.enabled or not ArtPack.is_used():
		return false
	var playtest := PlaytestHandover.finished_playtest()
	return not playtest.is_empty() and not ArtPack.take_set(playtest).is_empty()


## After the asset map has changed, imports again from the folder of the last
## import without asking. False when that can't be done, so the player is asked.
func _start_update() -> bool:
	var game_dir: String = AssetDB.import_report().get("game_dir", "")
	if game_dir.is_empty() or not DirAccess.dir_exists_absolute(game_dir):
		return false
	var python := ImporterRunner.find_python()
	return not python.is_empty() and _importer.start(python, game_dir)


# After an update the menu stays as it is, with New Game on again; the new art
# shows from the next screen on. After a first import it is built again. Any
# other screen, a run above all, stays.
func _on_import_finished() -> void:
	_import_error = ""
	if not _is_menu_shown():
		return
	if _screen.has_method("import_finished") and not _screen.needs_import:
		_screen.import_finished()
	elif _screen.is_overlay_shown():
		# Towns or Options stays; the menu is made anew once it closes.
		_screen.overlay_closed.connect(_on_import_finished, CONNECT_ONE_SHOT)
	else:
		_show_main_menu()


# The import window says what went wrong and offers to try again; over any other
# screen than the main menu, or one the menu has open, it waits for the next menu.
func _on_import_failed(error: String) -> void:
	var message := UIText.t("Import failed: %s") % error
	if _is_menu_shown() and _screen.is_overlay_shown():
		_import_error = message
		_screen.overlay_closed.connect(_show_main_menu, CONNECT_ONE_SHOT)
	elif _is_menu_shown():
		_show_first_run(message)
	elif _screen == null or not _screen is FIRST_RUN_SCRIPT:
		_import_error = message


# Whether the main menu is the screen: only it asks for an import.
func _is_menu_shown() -> bool:
	return _screen != null and _screen.has_signal("import_requested")


# The update_check command: checks online now, whatever Settings.check_updates
# says; the answer comes in a note.
func _debug_update_check() -> String:
	if not UpdateCheck.can_check():
		return "No https address in data/updates.json: nothing to check."
	var check := UpdateCheck.new()
	add_child(check)
	var tell := func(text: String) -> void:
		add_child(HommDialog.new("", text, false))
		check.queue_free()
	check.found.connect(func(version: String, url: String) -> void:
		tell.call("Newer: %s (%s)" % [version, url if not url.is_empty() else "no page"]))
	check.nothing_found.connect(func(why: String) -> void:
		tell.call("Nothing newer than %s%s" % [GameUpdates.this_version(), "" if why.is_empty() else ": " + why]))
	check.start()
	return "Checking %s (check_updates %s, asked %s)..." % [UpdateCheck.version_url(),
			"on" if Settings.check_updates else "off", "yes" if Settings.check_updates_asked else "no"]


# Before anything else in a downloaded game: where to install it, if anywhere.
# Nothing imported here yet but an earlier install found, which the screen offers
# to update: its window, buttons and fonts come from that install's art.
func _show_install_place() -> void:
	var existing := GameFolder.find_install([], "") if AssetDB.import_report().is_empty() else ""
	# A first playtest borrows the look of the stable install it goes inside.
	var first_playtest := GameFolder.playtest and existing.is_empty() and AssetDB.import_report().is_empty()
	var looks := GameFolder.find_stable("") if first_playtest else existing
	var art := ArtPack.art_of(looks) if not looks.is_empty() else ""
	if not art.is_empty():
		AssetDB.add_stand_in_root(art)
		UIKit.reload()
		UIKit.apply_cursor()
	# Made after, as its buttons take the theme when made.
	var screen := INSTALL_PLACE.new()
	screen.existing = existing
	screen.installer = _installer
	screen.can_install = OS.has_feature("template") and not GameFolder.is_installed()
	_show(screen)
	_screen.closed.connect(_after_install_place, CONNECT_DEFERRED)


# The newly downloaded build installs itself over the install it was given,
# in that install's look when its art is there.
func _show_update_finish(finishing: Dictionary) -> void:
	var art := ArtPack.art_of(finishing["folder"])
	if not art.is_empty():
		AssetDB.add_stand_in_root(art)
		UIKit.reload()
	UIKit.apply_cursor()
	var screen := UPDATE_FINISH.new()
	screen.folder = finishing["folder"]
	screen.wait_for = finishing["wait_for"]
	screen.return_to = finishing["return_to"]
	add_child(screen)


# The update_from_file command: updates this install from a build in Downloads
# (its file name, or with none the newest of this kind there), as from a
# download, so the hand-over can be tried without a release.
func _debug_update_from_file(name := "") -> String:
	if not GameUpdates.can_update_itself():
		return "Only an exported game run from its install can update itself."
	if name.is_empty():
		var builds: Array = Array(DirAccess.get_files_at(GameUpdates.downloads())).filter(func(file: String) -> bool:
			return file == GameUpdates.build_name(file.get_basename().get_slice("-", 2)))
		builds.sort_custom(func(a: String, b: String) -> bool:
			return GameFolder.version_newer(a.get_basename().get_slice("-", 2), b.get_basename().get_slice("-", 2)))
		name = builds[0] if not builds.is_empty() else ""
	var file := GameUpdates.downloads().path_join(name)
	if name.is_empty() or not FileAccess.file_exists(file):
		return "No build in Downloads: update_from_file %s" % GameUpdates.build_name("<version>")
	var copy := GameUpdates.download_path(file.get_file())
	DirAccess.make_dir_recursive_absolute(copy.get_base_dir())
	if DirAccess.copy_absolute(file, copy) != OK:
		return "Could not copy it to %s" % copy
	var why := GameUpdates.start_finishing(copy)
	if not why.is_empty():
		return why
	get_tree().quit.call_deferred()
	return "Started %s to finish the update; closing." % copy


# The playtest_handover command: where the hand-over from a finished playtest
# stands (PlaytestHandover.describe); "again" forgets the answers to its offers,
# so the next main menu asks them again.
func _debug_playtest_handover(again := "") -> String:
	if again == "again":
		GameFolder.set_last_value(PlaytestHandover.SAVE_ASKED_KEY, "")
		GameFolder.set_last_value(PlaytestHandover.SHORTCUTS_ASKED_KEY, "")
		GameFolder.set_last_value(PlaytestHandover.REMOVE_ASKED_KEY, "")
	return PlaytestHandover.describe()


# Debug console commands about the install, the save and updates.
func _register_commands() -> void:
	DebugConsole.register_command("game_folder", func() -> String:
		var last := GameFolder.last_install()
		return "%s (%s); saves in %s; last install: %s" % [ProjectSettings.globalize_path(GameFolder.root()),
				"installed" if GameFolder.is_installed() else "not installed",
				ProjectSettings.globalize_path(SaveData.path.get_base_dir()),
				last if not last.is_empty() else "none"])
	DebugConsole.register_command("save_version", func() -> String:
		var newer := SaveData.newer_save_version()
		return "This game writes save version %d; %s" % [SaveData.VERSION,
				"the save is from a newer game (version %d): nothing is written" % newer if newer > 0
				else "the save is read and written"])
	DebugConsole.register_command("logs", func(open := "") -> String:
		var here := GameLogs.current_folder()
		if open == "open":
			OS.shell_open(here)
		var next := GameLogs.folder()
		return "Logs this session: %s; from the next start: %s (logs open shows the folder)" % [here,
				ProjectSettings.globalize_path(next) if not next.is_empty() else "the same (not an install)"], 1)
	DebugConsole.register_command("save_files", func() -> String: return SaveData.files_text())
	DebugConsole.register_command("save_lock", func() -> String: return SaveData.lock_text())
	DebugConsole.register_command("art_pack", func() -> String:
		return ArtPack.describe() if ArtPack.is_used() else "Not used: this build reads %s" % AssetDB.PROJECT_IMPORTED)
	DebugConsole.register_command("updates", func() -> String: return GameUpdates.describe())
	DebugConsole.register_command("uninstall_check", func() -> String: return Uninstall.describe())
	DebugConsole.register_command("update_check", _debug_update_check)
	DebugConsole.register_command("update_from_file", _debug_update_from_file)
	DebugConsole.register_command("playtest_handover", _debug_playtest_handover)
	DebugConsole.register_command("install_screen", func() -> String:
		_show_install_place()
		return "Install screen shown; Install works only in the exported game")


# The import screen, with an error message when the last import failed.
func _show_first_run(message := "") -> void:
	var screen := FIRST_RUN.instantiate()
	screen.importer = _importer
	screen.message = message
	_show(screen)
	_importer.show_progress = false
	_screen.closed.connect(_show_main_menu, CONNECT_DEFERRED)


# The main menu, wired to the screens it can open.
func _show_main_menu() -> void:
	if not _import_error.is_empty():
		var message := _import_error
		_import_error = ""
		_show_first_run(message)
		return
	var menu := MAIN_MENU.instantiate()
	menu.importing = _importer.is_running()
	_show(menu)
	_screen.new_game_requested.connect(_show_hero_select, CONNECT_DEFERRED)
	_screen.import_requested.connect(_show_first_run, CONNECT_DEFERRED)
	_screen.run_requested.connect(_show_new_game_with, CONNECT_DEFERRED)
	_screen.hero_pick_requested.connect(_show_hero_pick, CONNECT_DEFERRED)


# A Town's RUN: the New Game screen with that Town's Hero picked.
func _show_new_game_with(hero_id: String) -> void:
	_show_hero_select()
	if _screen.has_method("pick_hero"):
		_screen.pick_hero(hero_id)


# The main menu with Towns open over it, as its own Towns button opens it.
func _show_towns() -> void:
	_show_main_menu()
	# A failed import may have to be told first.
	if _is_menu_shown():
		_screen.open_towns()


# The first New Game asks for the starting Town, then its starting Hero; both
# are saved once the Hero is chosen. An unlocked Town with no Hero unlocked yet
# (taken in a siege, or after lock_heroes) asks for its Hero only when it is
# chosen on the New Game screen, or first when no Town has a Hero to play.
func _show_hero_select() -> void:
	var open_towns := SaveData.towns_unlocked().filter(func(id: String) -> bool:
		return id in HeroData.starting_towns())
	if open_towns.is_empty() and not HeroData.starting_towns().is_empty():
		_show_town_pick()
		return
	var unlocked := HeroData.unlocked()
	var heroless := open_towns.filter(func(id: String) -> bool:
		return not unlocked.any(func(hero: Dictionary) -> bool: return hero["town"] == id))
	if not heroless.is_empty() and heroless.size() == open_towns.size():
		_show_hero_pick(heroless[0])
		return
	_show_lobby()


# The New Game screen itself. The music after the screen, here and in the two
# below: a run left for it silences its own as it goes (RunMusic.stop).
func _show_lobby() -> void:
	_show(HERO_SELECT.instantiate())
	AudioDB.play_music(MENU_MUSIC)
	_screen.closed.connect(_show_main_menu, CONNECT_DEFERRED)
	_screen.begin_requested.connect(_start_run, CONNECT_DEFERRED)
	_screen.hero_pick_requested.connect(_show_hero_pick, CONNECT_DEFERRED)


# The first New Game's choice of starting Town.
func _show_town_pick() -> void:
	_show(TOWN_PICK.new())
	AudioDB.play_music(MENU_MUSIC)
	_screen.closed.connect(_show_main_menu, CONNECT_DEFERRED)
	_screen.town_chosen.connect(_show_hero_pick, CONNECT_DEFERRED)


# Back goes to the Town pick while the Town isn't saved yet; else to the New
# Game screen when another Town has a Hero, or the menu. It asks again next time.
func _show_hero_pick(town_id: String) -> void:
	var screen := HERO_PICK.new()
	screen.town_id = town_id
	_show(screen)
	AudioDB.play_music(MENU_MUSIC)
	_screen.closed.connect(func() -> void:
		if not HeroData.is_town_unlocked(town_id):
			_show_town_pick()
		elif HeroData.unlocked().any(func(hero: Dictionary) -> bool:
				return HeroData.is_town_unlocked(hero["town"])):
			_show_lobby()
		else:
			_show_main_menu(), CONNECT_DEFERRED)
	_screen.hero_chosen.connect(func(hero_id: String) -> void:
		SaveData.unlock_town(town_id)
		SaveData.free_hero(hero_id)
		_show_new_game_with(hero_id), CONNECT_DEFERRED)


# The loading screen first, then the run.
func _start_run(hero_id: String) -> void:
	var loading := LOADING.new()
	loading.hero_id = hero_id
	_show(loading)
	_screen.finished.connect(_begin_run.bind(hero_id), CONNECT_DEFERRED)


# Swaps the loading screen for the run, wired to where its end screen can lead.
func _begin_run(hero_id: String) -> void:
	_show(RUN.instantiate())
	_screen.exit_requested.connect(_show_main_menu, CONNECT_DEFERRED)
	_screen.towns_requested.connect(_show_towns, CONNECT_DEFERRED)
	_screen.new_game_requested.connect(_show_hero_select, CONNECT_DEFERRED)
	_screen.restart_requested.connect(_start_run, CONNECT_DEFERRED)
	_screen.start(hero_id)


# Replaces the screen shown with another.
func _show(screen: Node) -> void:
	if _screen != null:
		_screen.queue_free()
		remove_child(_screen)
	_screen = screen
	_importer.show_progress = true
	_installer.show_progress = true
	_installer.screen_changed()
	# Menus stay usable while the game clock is paused.
	screen.process_mode = Node.PROCESS_MODE_ALWAYS if screen is Control else Node.PROCESS_MODE_PAUSABLE
	add_child(screen)
