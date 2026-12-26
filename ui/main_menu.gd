extends Control
## Title screen, laid out like HoMM3's: the buttons run down the right side of
## the backdrop. Positions are the button centres on the stage, from
## the theme. With imported art the original buttons are used. Before anything
## is imported, only Import and Quit work. While an import runs, everything
## but New Game works.

signal new_game_requested
signal import_requested
## A screen the menu had open (Towns, Options, High Scores) has closed.
signal overlay_closed
## Towns' RUN: the New Game screen with that Town's Hero picked.
signal run_requested(hero_id: String)
## Towns' RUN in a Town with no Hero yet: the choice of its first Hero.
signal hero_pick_requested(town_id: String)

const HIGH_SCORES := preload("res://ui/high_scores.tscn")
const TOWNS := preload("res://ui/towns.tscn")
const TOWNS_SCRIPT := preload("res://ui/towns.gd")
const OPTIONS := preload("res://ui/options.tscn")
## The Ultimate Prestige's badge: the Badge of Courage, in the menu's top right corner.
const PRESTIGE_ART := "artifact/badge_of_courage"
const PRESTIGE_BADGE := Rect2(744, 12, 44, 44)
const OLD_SAVE_NOTE := "Saves from version 0.3 and before\ncan't be used by this version.\n\nA new game begins.\nThe old save is kept as it was."

## Whether the old save's message has been shown this session (once is enough).
static var _old_save_told := false
## Whether this session has offered to delete the downloaded game (once a start is enough).
static var _updates_told := false
## Whether this session has removed what was left of an update (once a start is enough).
static var _download_removed := false
## Whether this session has started to download an update, which then stays.
static var _downloading := false
## Whether this session has told the playtest that no playtest is currently ongoing.
static var _playtest_over_told := false

## The Ultimate Prestige's badge; null until it has been taken once.
var prestige_badge: ChoiceIcon

## The area that backdrop and buttons share, centred in the window.
var _stage := Control.new()
var _menu := Control.new()
var _buttons: Dictionary[String, HommButton] = {}
## Set before the menu enters the tree to override the check.
var needs_import := ImporterRunner.is_missing()
## Set before the menu enters the tree while an import runs in the background.
var importing := false


# The backdrop and buttons; then, once each, the notes on an old save, a
# leftover download and update checks.
func _ready() -> void:
	theme = UIKit.theme()

	var border := ColorRect.new()
	border.color = theme.get_color("menu_border", "UIKit")
	border.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(border)
	_build_stage()

	_add_button("new_game", UIText.t("New Game"), "", func() -> void: new_game_requested.emit())
	_add_button("towns", "Towns", "", _show_overlay.bind(TOWNS, "towns"))
	_add_button("high_score", UIText.t("High Scores"), "", _show_overlay.bind(HIGH_SCORES, "high_score"))
	_add_button("options", "Options", "", _show_overlay.bind(OPTIONS, "options"))
	_add_button("quit", "Quit", "", _ask_quit)
	_check_towns()
	_show_prestige()
	if importing:
		_buttons["new_game"].set_enabled(false)
	elif needs_import:
		_offer_import()
	_link_focus()

	var first := "towns" if importing else "import" if needs_import else "new_game"
	if _buttons[first].disabled:
		first = "quit"
	_buttons[first].grab_focus()
	if SaveData.old_save_left() and not _old_save_told:
		_tell_old_save()
	elif GameFolder.is_installed() and not _updates_told and not importing and not needs_import:
		_updates_told = true
		_offer_delete_download()
	if not importing and not needs_import and not _offer_playtest_handover():
		_ask_or_check_updates()
	AudioDB.play_music("music/main_menu")
	# Last, so the menu is known to work. After an update the art is often imported
	# again first, so this goes whatever runs.
	if GameFolder.is_installed() and not _download_removed:
		_download_removed = true
		GameUpdates.start_worked()
		_remove_download_soon(GameFolder.root())


# Removes an update's download once the build that installed it has closed too:
# it waits for this menu (ui/update_finish.gd).
func _remove_download_soon(folder: String) -> void:
	get_tree().create_timer(float(JsonFile.cached_field(UpdateCheck.PATH, "remove_download_sec"))).timeout.connect(
			_remove_download.bind(folder))


static func _remove_download(folder: String) -> void:
	if not _downloading:
		GameUpdates.remove_download(folder)


## The import running in the background has finished: New Game works again.
func import_finished() -> void:
	importing = false
	_buttons["new_game"].set_enabled(true)
	_link_focus()


# "Are you sure?" before leaving the game.
func _ask_quit() -> void:
	var dialog := HommDialog.new("", GameText.line(GameText.GENERAL, "quit", "Leave the game?"))
	dialog.confirmed.connect(func() -> void: get_tree().quit())
	add_child(dialog)


# Everything else stays in place, greyed out.
func _offer_import() -> void:
	for id: String in _buttons:
		if id != "quit":
			_buttons[id].set_enabled(false)
	_add_button("import", "Import", "",
			func() -> void: import_requested.emit())
	var note := Label.new()
	note.text = UIText.t("Import the art, sound and music\nfrom your Heroes III install to play.")
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.size = Vector2(UIKit.size("dialog_width"), UIKit.size("button_height") * 2)
	var button := _buttons["import"]
	note.position = Vector2(button.position.x + (button.size.x - note.size.x) / 2.0,
			button.position.y + button.size.y + UIKit.size("menu_import_note_gap"))
	_menu.add_child(note)


# Coming from 0.3: its save is kept but not used. Told once a session, until
# this version's first save is written.
func _tell_old_save() -> void:
	_old_save_told = true
	var dialog := HommDialog.new("", UIText.t(OLD_SAVE_NOTE), false)
	dialog.name = "old_save_note"
	add_child(dialog)


# An installed game whose downloaded game is still in Downloads: offers to move
# it to the Recycle Bin, once (GameUpdates.leftover_download()).
func _offer_delete_download() -> void:
	var file := GameUpdates.leftover_download()
	if file.is_empty():
		return
	var dialog := HommDialog.new("", UIText.t("%s installed this version\nand is still in your Downloads.\n\nMove it to the Recycle Bin?") % file.get_file())
	dialog.name = "leftover_download"
	GameFolder.set_last_value(GameUpdates.ASKED_DELETE_KEY, file)
	dialog.confirmed.connect(func() -> void: OS.move_to_trash(ProjectSettings.globalize_path(file)))
	add_child(dialog)


# Asks once whether the game may check online for updates; once allowed, checks
# once a session (UpdateCheck). Nothing happens without data/updates.json's address,
# or while another note waits.
func _ask_or_check_updates() -> void:
	if get_node_or_null("old_save_note") != null or get_node_or_null("leftover_download") != null:
		return
	if not UpdateCheck.can_check() or UpdateCheck.checked_this_session:
		_tell_playtest_over()
		return
	if Settings.check_updates:
		check_updates()
		return
	if Settings.check_updates_asked:
		_tell_playtest_over()
		return
	var dialog := HommDialog.new("", UIText.t("Check online for a newer version\neach time the game starts?\n\nNothing is downloaded unless you say so.\nYou can change this in Options."))
	dialog.name = "ask_check_updates"
	dialog.confirmed.connect(func() -> void:
		Settings.check_updates_asked = true
		Settings.check_updates = true
		check_updates())
	dialog.cancelled.connect(func() -> void:
		Settings.check_updates_asked = true
		_tell_playtest_over())
	add_child(dialog)


## Checks now; a newer version is told in a note that offers to update, but not
## one the player went back from (GameUpdates.gone_back_from). In the
## playtest, with none newer, a stable version that ends it is told
## (_tell_playtest_over), online or installed.
func check_updates() -> UpdateCheck:
	var check := _new_check(GameUpdates.gone_back_from())
	check.start()
	return check


# A check whose answer is told, not started yet; version unsaid isn't told.
func _new_check(unsaid := "") -> UpdateCheck:
	var check := UpdateCheck.new()
	check.name = "update_check"
	add_child(check)
	check.found.connect(func(version: String, url: String) -> void:
		if version != unsaid:
			_tell_update(version, url, check))
	check.nothing_found.connect(func(_why: String) -> void: _tell_playtest_over())
	check.playtest_over.connect(_tell_playtest_over.bind(check))
	return check


# Options' Check Now: checks whatever the switch says, and tells the answer also
# when nothing is newer or none came. options says "Checking..." meanwhile.
func _check_now(options: Control) -> void:
	if options.checking:
		return
	if importing:
		_tell_checked(UIText.t("The art is still being imported.\nCheck for updates once it is done."))
		return
	_new_check_now(options).start()


# Check Now's check, not started yet.
func _new_check_now(options: Control) -> UpdateCheck:
	options.checking = true
	_playtest_over_told = false
	var check := _new_check()
	var done := func() -> void:
		if is_instance_valid(options):
			options.checking = false
	check.found.connect(func(_version: String, _url: String) -> void: done.call())
	check.playtest_over.connect(func(_version: String, _url: String) -> void: done.call())
	check.nothing_found.connect(func(why: String) -> void:
		done.call()
		check.queue_free()
		# A playtest that is over has been told so instead.
		if get_node_or_null("playtest_over") == null:
			_tell_checked(UIText.t("You have the newest version, %s.") % GameUpdates.this_version() if why.is_empty() \
					else UIText.t("No answer came, so it isn't known whether a newer version is out.\nAre you online?")))
	return check


# What Options' Check Now found, when there is nothing to install.
func _tell_checked(text: String) -> void:
	var dialog := HommDialog.new("", text, false)
	dialog.name = "update_checked"
	add_child(dialog)


# A newer version is out. An installed game offers to update itself (OK
# downloads it and restarts); any other, or a release without its build, offers
# its download page. One gone back from (gone_back) says so.
func _tell_update(version: String, url: String, check: UpdateCheck, gone_back := GameUpdates.gone_back_from()) -> void:
	# Check Now while the start's own check is still out: told once.
	if get_node_or_null("update_found") != null:
		return
	var told := UIText.t("Playtest %s is out; you have %s.") if GameFolder.playtest else UIText.t("Version %s is out; you have %s.")
	var text := told % [version, GameUpdates.this_version()]
	if version == gone_back:
		text += "\n" + UIText.t("It closed before its main menu last time.")
	var itself := GameUpdates.can_update_itself() and not check.download.is_empty()
	var ask := ""
	if itself:
		ask = UIText.t("Update now?\nOK downloads it (%d MB), installs it and restarts the game.\nYour save is kept.\nCancel goes on with this version.") % \
				ceili(check.download["size"] / 1048576.0)
	elif not url.is_empty():
		ask = UIText.t("Update now?\nOK opens its download page.\nCancel goes on with this version.")
	var dialog := HommDialog.new("", text + ("\n\n" + ask if not ask.is_empty() else ""), not ask.is_empty())
	dialog.name = "update_found"
	if itself:
		dialog.confirmed.connect(_download_update.bind(check, version, url, GameUpdates.start_finishing))
	elif not url.is_empty():
		dialog.confirmed.connect(func() -> void: OS.shell_open(url))
	add_child(dialog)


# Downloads the update in a window that shows how far it is; Cancel stops it.
# Once it is whole and checked, finish starts it (with the file; "" or why not)
# and this game closes. A failed download offers the download page instead.
func _download_update(check: UpdateCheck, version: String, url: String, finish: Callable) -> void:
	var why := check.start_download(GameUpdates.download_path(check.download["name"]))
	if not why.is_empty():
		_tell_update_failed(why, url)
		return
	_downloading = true
	var dialog := HommDialog.new("", UIText.t("Downloading version %s...") % version)
	dialog.name = "update_download"
	dialog.ok_button.disabled = true
	var progress := Label.new()
	progress.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dialog.add_content(progress)
	var show_progress := func() -> void:
		progress.text = "%d%%" % int(check.download_progress() * 100.0)
	var timer := Timer.new()
	timer.wait_time = 0.2
	timer.autostart = true
	timer.timeout.connect(show_progress)
	dialog.add_child(timer)
	show_progress.call()
	dialog.cancelled.connect(check.cancel_download)
	check.download_failed.connect(func(failed: String) -> void:
		dialog.queue_free()
		_tell_update_failed(failed, url), CONNECT_ONE_SHOT)
	check.downloaded.connect(func(file: String) -> void:
		dialog.queue_free()
		var started: String = finish.call(file)
		if started.is_empty():
			get_tree().quit()
		else:
			_tell_update_failed(started, url), CONNECT_ONE_SHOT)
	add_child(dialog)


# The update could not be downloaded or started: OK opens the download page.
func _tell_update_failed(why: String, url: String) -> void:
	var text := UIText.t("The update could not be downloaded: %s.") % why
	if not url.is_empty():
		text += "\n\n" + UIText.t("OK opens its download page.\nCancel goes on with this version.")
	var dialog := HommDialog.new("", text, not url.is_empty())
	dialog.name = "update_failed"
	if not url.is_empty():
		dialog.confirmed.connect(func() -> void: OS.shell_open(url))
	add_child(dialog)


# In the playtest, once a session: when a stable version that ends this playtest
# is installed (PlaytestHandover.stable_install_after) or out (version and url,
# from check), says no playtest is currently ongoing and offers to back up
# both saves and start the stable game, or to install it (over the stable
# install when there is one) and start it.
func _tell_playtest_over(version := "", url := "", check: UpdateCheck = null) -> void:
	if not GameFolder.playtest or _playtest_over_told or get_node_or_null("playtest_over") != null:
		return
	var installed := PlaytestHandover.stable_install_after()
	if installed.is_empty() and version.is_empty():
		return
	_playtest_over_told = true
	var text := UIText.t("No playtest is currently ongoing.") + "\n\n"
	var start := ""
	var action := Callable()
	if not installed.is_empty():
		text += UIText.t("The stable game (version %s) is installed.\nStart it instead?") % GameFolder.install_version(installed)
		text += "\n\n" + UIText.t("Both saves are backed up first.\nThe stable game then lets you pick which save to keep.")
		start = UIText.t("Start stable")
		action = _start_stable.bind(installed)
	else:
		var older := GameFolder.find_stable()
		if GameUpdates.can_update_itself() and check != null and not check.download.is_empty():
			text += UIText.t("The stable game (version %s) is out.\nDownload and start it instead? (%d MB)") % [
					version, ceili(check.download["size"] / 1048576.0)]
			text += "\n\n" + (UIText.t("It is installed over your stable game:\n%s") % older.replace("/", "\\") \
					if not older.is_empty() else UIText.t("It asks where to install itself."))
			text += "\n\n" + UIText.t("Both saves are backed up first.\nThe stable game then lets you pick which save to keep.")
			start = UIText.t("Get stable")
			action = _install_stable.bind(check, version, url, older)
		elif not url.is_empty():
			text += UIText.t("The stable game (version %s) is out.\nOpen its download page?") % version
			start = UIText.t("Open page")
			action = func() -> void: OS.shell_open(url)
		else:
			text += UIText.t("The stable game (version %s) is out.") % version
	var dialog := HommDialog.new("", text, action.is_valid())
	dialog.name = "playtest_over"
	if action.is_valid():
		dialog.use_words(start, UIText.t("Keep playing"))
		dialog.confirmed.connect(action)
	add_child(dialog)


# Backs up both saves, then starts the installed stable game and closes the playtest.
func _start_stable(stable: String) -> void:
	if PlaytestHandover.back_up_for_stable(stable).is_empty():
		_tell_handover_failed(UIText.t("The saves could not be backed up, so the stable game wasn't started."))
		return
	if OS.create_process(stable.path_join(GameFolder.EXE_NAME), PackedStringArray()) <= 0:
		_tell_handover_failed(UIText.t("The stable game could not be started."))
		return
	get_tree().quit()


# Backs up both saves, then downloads the stable game: it installs itself over
# the stable install (older), or with none starts with its install screen.
func _install_stable(check: UpdateCheck, version: String, url: String, older: String) -> void:
	if PlaytestHandover.back_up_for_stable(older).is_empty():
		_tell_handover_failed(UIText.t("The saves could not be backed up, so nothing was downloaded."))
		return
	var finish := func(file: String) -> String:
		return GameUpdates.start_finishing(file, older, OS.get_executable_path()) \
				if not older.is_empty() else GameUpdates.start_build(file)
	_download_update(check, version, url, finish)


# Why the stable game could not be fetched from the finished playtest.
func _tell_handover_failed(text: String) -> void:
	var dialog := HommDialog.new("", text, false)
	dialog.name = "handover_failed"
	add_child(dialog)


# In the stable game: a finished playtest's save, then the shortcuts that still
# start it, then its folder's removal, each offered once (PlaytestHandover).
# True when something is asked.
func _offer_playtest_handover() -> bool:
	if not PlaytestHandover.enabled or GameFolder.playtest \
			or get_node_or_null("old_save_note") != null or get_node_or_null("leftover_download") != null:
		return false
	var playtest := PlaytestHandover.finished_playtest()
	if playtest.is_empty():
		return false
	# The stable build the playtest downloaded to install this game.
	_remove_download_soon(playtest)
	if PlaytestHandover.should_offer_save(playtest):
		_offer_playtest_save(playtest)
		return true
	return _offer_shortcut_fix(playtest) or _offer_playtest_removal(playtest)


# Which save to go on with after a playtest. It counts as asked at once, so closing
# the game here doesn't bring the question back.
func _offer_playtest_save(playtest: String) -> void:
	var file := PlaytestHandover.save_of(playtest)
	GameFolder.set_last_value(PlaytestHandover.SAVE_ASKED_KEY, PlaytestHandover.asked_value(file))
	var playtest_first := PlaytestHandover.suggests_playtest(file, SaveData.path)
	var text := UIText.t("The playtest is over.\nWhich save do you want to keep playing?")
	text += "\n\n" + UIText.t("Playtest save (version %s):") % GameFolder.install_version(playtest) + "\n" + PlaytestHandover.summary(file)
	text += "\n\n" + UIText.t("Stable save:") + "\n" + PlaytestHandover.summary(SaveData.path)
	text += "\n\n" + (UIText.t("Suggested: the playtest save.") if playtest_first else UIText.t("Suggested: the stable save."))
	text += "\n" + UIText.t("The other save is not deleted.")
	var dialog := HommDialog.new("", text)
	dialog.name = "playtest_save"
	dialog.use_words(UIText.t("Playtest save"), UIText.t("Stable save"))
	dialog.start_on_cancel = not playtest_first
	dialog.confirmed.connect(_choose_playtest_save.bind(playtest, true, playtest_first))
	dialog.cancelled.connect(_choose_playtest_save.bind(playtest, false, playtest_first))
	add_child(dialog)


# The save chosen (take: the playtest's). The one not suggested is asked about
# twice, saying whose progress is left behind; Go back makes the choice again.
func _choose_playtest_save(playtest: String, take: bool, playtest_first: bool) -> void:
	var left := SaveData.path if take else PlaytestHandover.save_of(playtest)
	if take == playtest_first or PlaytestHandover.progress(left) == 0:
		_use_playtest_save(playtest, take)
		return
	var left_name := UIText.t("stable save") if take else UIText.t("playtest save")
	var text := UIText.t("This is not the suggested save.\n\nYou will lose the progress of the %s:\n%s") % [
			left_name, PlaytestHandover.summary(left)]
	text += "\n\n" + UIText.t("A copy is kept, but this game won't use it.")
	var warning := _go_back_dialog("playtest_save_warning", text, UIText.t("Continue"))
	warning.confirmed.connect(func() -> void:
		var sure := _go_back_dialog("playtest_save_sure",
				UIText.t("Are you sure?\n\nThe progress of the %s will be lost.") % left_name, UIText.t("Yes, I'm sure"))
		sure.confirmed.connect(_use_playtest_save.bind(playtest, take))
		sure.cancelled.connect(_offer_playtest_save.bind(playtest)))
	warning.cancelled.connect(_offer_playtest_save.bind(playtest))


# A question answered with go_on or Go back, which has the focus.
func _go_back_dialog(dialog_name: String, text: String, go_on: String) -> HommDialog:
	var dialog := HommDialog.new("", text)
	dialog.name = dialog_name
	dialog.use_words(go_on, UIText.t("Go back"))
	dialog.start_on_cancel = true
	add_child(dialog)
	return dialog


# Goes on with the save chosen: the playtest's is taken first.
func _use_playtest_save(playtest: String, take: bool) -> void:
	if not take:
		_after_playtest_save(playtest)
		return
	var note := _take_playtest_save(playtest)
	note.confirmed.connect(_after_playtest_save.bind(playtest))
	note.cancelled.connect(_after_playtest_save.bind(playtest))


# Takes the playtest's save and settings and reads them; the note it returns says where both
# were backed up.
func _take_playtest_save(playtest: String) -> HommDialog:
	SaveData.flush_saves()
	var backups := PlaytestHandover.take_save(playtest, SaveData.path.get_base_dir() + "/")
	var text := UIText.t("The playtest save could not be copied.\nYou keep playing with the stable save.")
	if not backups.is_empty():
		SaveData.load_save()
		_check_towns()
		_show_prestige()
		text = UIText.t("You now play with the playtest save.\n\nBackups of both saves are in:\n%s") % \
				ProjectSettings.globalize_path(backups).replace("/", "\\")
	var note := HommDialog.new("", text, false)
	note.name = "playtest_save_taken"
	add_child(note)
	return note


func _after_playtest_save(playtest: String) -> void:
	if not _offer_shortcut_fix(playtest):
		_offer_playtest_removal(playtest)


# Once for each finished playtest: the shortcuts that still start it may be
# pointed at this game, then its folder removed. True when asked.
func _offer_shortcut_fix(playtest: String) -> bool:
	var asked := PlaytestHandover.asked_playtest(playtest)
	if not GameFolder.is_installed() or str(GameFolder.last_value(PlaytestHandover.SHORTCUTS_ASKED_KEY, "")) == asked:
		return false
	GameFolder.set_last_value(PlaytestHandover.SHORTCUTS_ASKED_KEY, asked)
	var links := PlaytestHandover.find_shortcuts(playtest)
	if links.is_empty():
		return false
	var names := ", ".join(links.map(func(link: String) -> String: return link.get_file().get_basename()))
	var text := UIText.t("A shortcut still opens the old playtest:\n%s\n\nChange it to open this game?") % names if links.size() == 1 \
			else UIText.t("%d shortcuts still open the old playtest:\n%s\n\nChange them to open this game?") % [links.size(), names]
	var dialog := HommDialog.new("", text)
	dialog.name = "playtest_shortcuts"
	dialog.confirmed.connect(func() -> void:
		var fixed := PlaytestHandover.fix_shortcuts(playtest)
		if fixed.size() < links.size():
			var note := HommDialog.new("", UIText.t("%d of %d shortcuts now open this game.\nWindows didn't allow changing the others.") % [
					fixed.size(), links.size()], false)
			note.name = "playtest_shortcuts_fixed"
			note.confirmed.connect(_offer_playtest_removal.bind(playtest))
			add_child(note)
		else:
			_offer_playtest_removal(playtest))
	dialog.cancelled.connect(func() -> void: _offer_playtest_removal(playtest))
	add_child(dialog)
	return true


# Once for each finished playtest: its folder may go to the Recycle Bin, its
# save backed up first. True when asked.
func _offer_playtest_removal(playtest: String) -> bool:
	var asked := PlaytestHandover.asked_playtest(playtest)
	if str(GameFolder.last_value(PlaytestHandover.REMOVE_ASKED_KEY, "")) == asked or not PlaytestHandover.can_remove(playtest):
		return false
	var saves := SaveData.path.get_base_dir() + "/"
	var text := UIText.t("The old playtest folder is no longer needed:\n%s\n\nMove it to the Recycle Bin?\nIts save is backed up first.") % \
			ProjectSettings.globalize_path(playtest).replace("/", "\\")
	var others := Uninstall.foreign_text(playtest)
	if not others.is_empty():
		text += "\n\n" + UIText.t("These aren't the game's, but go too: %s") % others
	var dialog := HommDialog.new("", text)
	dialog.name = "playtest_removal"
	dialog.confirmed.connect(func() -> void:
		var why := PlaytestHandover.remove(playtest, saves)
		if why.is_empty():
			GameFolder.set_last_value(PlaytestHandover.REMOVE_ASKED_KEY, asked)
		else:
			var note := HommDialog.new("", UIText.t("The playtest folder was kept:\n%s") % why, false)
			note.name = "playtest_removal_failed"
			add_child(note))
	# Settled only by a no or once it is gone: a removal that failed is offered again at the next start.
	dialog.cancelled.connect(GameFolder.set_last_value.bind(PlaytestHandover.REMOVE_ASKED_KEY, asked))
	add_child(dialog)
	return true


# The stage, its backdrop, and the title when the art has none.
func _build_stage() -> void:
	# HoMM3's screen size, which its art is drawn for. It stays centred and unscaled.
	var base := Vector2(UIKit.size("stage_width"), UIKit.size("stage_height"))
	_stage.set_anchors_preset(Control.PRESET_CENTER)
	_stage.offset_left = -base.x / 2.0
	_stage.offset_top = -base.y / 2.0
	_stage.offset_right = base.x / 2.0
	_stage.offset_bottom = base.y / 2.0
	add_child(_stage)

	var backdrop := TextureRect.new()
	backdrop.texture = AssetDB.get_texture("ui/main_menu_bg")
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.add_child(backdrop)
	# The import and install lines sit just above the art.
	backdrop.add_to_group(BackgroundImport.ART_GROUP)

	_menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_menu)

	# The original backdrop carries its own logo.
	if not _has_original_art():
		var title := Label.new()
		title.text = "H3 Survivors"
		title.theme_type_variation = &"HommTitle"
		title.position = Vector2(UIKit.size("menu_title_x"), UIKit.size("menu_title_y"))
		_menu.add_child(title)


## The Ultimate Prestige's badge: an artifact's picture with how many times it
## has been taken, in a corner of the menu. Nothing at all before the first.
func _show_prestige() -> void:
	if prestige_badge != null:
		prestige_badge.queue_free()
		prestige_badge = null
	var count := SaveData.prestige()
	if count <= 0:
		return
	var text := UIText.t("Ultimate Prestige %d: you gave up every unlock and started over, %d time%s.") % [
			count, count, "" if count == 1 else "s"]
	prestige_badge = ChoiceIcon.new(AssetDB.get_texture(PRESTIGE_ART) if AssetDB.has_texture(PRESTIGE_ART) else null,
			PRESTIGE_BADGE.size, text)
	prestige_badge.position = PRESTIGE_BADGE.position
	prestige_badge.focus_mode = Control.FOCUS_NONE
	var number := Label.new()
	number.text = str(count)
	number.theme_type_variation = &"HommHeading"
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	number.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	number.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	number.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prestige_badge.add_child(number)
	InfoPopup.attach(prestige_badge, func() -> Control:
		return InfoCards.card(UIText.t("Ultimate Prestige %d") % count, AssetDB.get_texture(PRESTIGE_ART), [text]))
	_menu.add_child(prestige_badge)


# Whether HoMM3's own menu buttons were imported.
func _has_original_art() -> bool:
	return AssetDB.has_texture("ui/menu/new_game_normal")


# A menu button at its place from the theme: HoMM3's art if imported, else words.
func _add_button(id: String, label: String, hint: String, action: Callable) -> HommButton:
	var button: HommButton
	if _has_original_art() and AssetDB.has_texture("ui/menu/%s_normal" % id):
		button = HommImageButton.new("ui/menu/" + id, hint)
	else:
		button = HommButton.new(label, hint)
	button.name = id
	if action.is_valid():
		button.pressed.connect(action)
	_menu.add_child(button)
	var centre := Vector2(UIKit.size("menu_%s_x" % id), UIKit.size("menu_%s_y" % id))
	button.size = button.get_combined_minimum_size()
	button.position = centre - (button.size / 2.0).floor()
	_buttons[id] = button
	return button


# The buttons aren't in a container, so say what is above and below each one.
func _link_focus() -> void:
	var enabled: Array = _buttons.values().filter(func(b: HommButton) -> bool: return not b.disabled)
	for i in enabled.size():
		var button: HommButton = enabled[i]
		var above: HommButton = enabled[maxi(i - 1, 0)]
		var below: HommButton = enabled[mini(i + 1, enabled.size() - 1)]
		button.focus_neighbor_top = button.get_path_to(above)
		button.focus_neighbor_bottom = button.get_path_to(below)
		button.focus_neighbor_left = NodePath(".")
		button.focus_neighbor_right = NodePath(".")
		button.focus_previous = button.get_path_to(above)
		button.focus_next = button.get_path_to(below)


## Opens Towns, as its button does (the end screen's Towns).
func open_towns() -> void:
	_show_overlay(TOWNS, "towns")


# Towns is greyed out until a Town is chosen in New Game, also after Options'
# Reset Progress, and works again once a save taken over has one.
func _check_towns() -> void:
	var open := not TOWNS_SCRIPT.open_ids().is_empty()
	_buttons["towns"].set_enabled(open and (importing or not needs_import))
	_buttons["towns"].hint = "" if open else UIText.t("Your Towns: choose one in New Game first")
	_link_focus()


## Whether a screen is open in place of the buttons.
func is_overlay_shown() -> bool:
	return not _menu.visible


# A screen shown over the backdrop in place of the buttons, until it closes.
func _show_overlay(scene: PackedScene, button_id: String) -> void:
	var screen := scene.instantiate()
	_menu.hide()
	add_child(screen)
	screen.closed.connect(func() -> void:
		screen.queue_free()
		_menu.show()
		_check_towns()
		_show_prestige()
		# A Prestige in Towns leaves no Town to open.
		var back := button_id
		if _buttons[back].disabled:
			back = "quit" if _buttons["new_game"].disabled else "new_game"
		_buttons[back].grab_focus()
		overlay_closed.emit())
	if screen.has_signal("run_requested"):
		screen.run_requested.connect(func(hero_id: String) -> void: run_requested.emit(hero_id))
	if screen.has_signal("playtest_progress_requested"):
		screen.playtest_progress_requested.connect(_offer_playtest_save)
	if screen.has_signal("update_check_requested"):
		screen.update_check_requested.connect(_check_now.bind(screen))
	if screen.has_signal("hero_pick_requested"):
		screen.hero_pick_requested.connect(func(town_id: String) -> void: hero_pick_requested.emit(town_id))
