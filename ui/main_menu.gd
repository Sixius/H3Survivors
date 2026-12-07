extends Control
## Title screen, laid out like HoMM3's: the buttons run down the right side of
## the backdrop. Positions are the button centres on the stage, from
## the theme. With imported art the original buttons are used. Before anything
## is imported, only Import and Quit work. While an import runs, everything
## but New Game works.

signal new_game_requested
signal import_requested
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
const OLD_SAVE_NOTE := "Saves from version 0.3 and before can't be used by this version, so a new game begins. The old save is kept as it was."

## Whether the old save's message has been shown this session (once is enough).
static var _old_save_told := false
## Whether this session has offered to delete the downloaded game (once a start is enough).
static var _updates_told := false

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

	_add_button("new_game", UIText.t("New Game"), UIText.t("Start a new run"), func() -> void: new_game_requested.emit())
	_add_button("towns", "Towns", UIText.t("Build and upgrade your towns"), _show_overlay.bind(TOWNS, "towns"))
	_add_button("high_score", UIText.t("High Scores"), UIText.t("See your best runs"), _show_overlay.bind(HIGH_SCORES, "high_score"))
	_add_button("options", "Options", UIText.t("Sound and camera settings"), _show_overlay.bind(OPTIONS, "options"))
	_add_button("quit", "Quit", UIText.t("Leave the game"), _ask_quit)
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
	if not importing and not needs_import:
		_ask_or_check_updates()
	AudioDB.play_music("music/main_menu")


## The import running in the background has finished: New Game works again.
func import_finished() -> void:
	importing = false
	_buttons["new_game"].set_enabled(true)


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
	_add_button("import", "Import", UIText.t("Convert your HoMM3 art, sound and music to play"),
			func() -> void: import_requested.emit())
	var note := Label.new()
	note.text = UIText.t("Import the art, sound and music\nfrom your HoMM3 install to play.")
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
	var dialog := HommDialog.new("", UIText.t("%s, which installed this version, is still in your Downloads. Move it to the Recycle Bin?") % file.get_file())
	dialog.name = "leftover_download"
	GameFolder.set_last_value(GameUpdates.ASKED_DELETE_KEY, file)
	dialog.confirmed.connect(func() -> void: OS.move_to_trash(ProjectSettings.globalize_path(file)))
	add_child(dialog)


# Asks once whether the game may check online for updates; once allowed, checks
# once a session (UpdateCheck). Nothing happens without data/updates.json's address,
# or while another note waits.
func _ask_or_check_updates() -> void:
	if not UpdateCheck.can_check() or UpdateCheck.checked_this_session \
			or get_node_or_null("old_save_note") != null or get_node_or_null("leftover_download") != null:
		return
	if Settings.check_updates:
		check_updates()
		return
	if Settings.check_updates_asked:
		return
	var dialog := HommDialog.new("", UIText.t("Check online for a newer version each time the game starts? Nothing is downloaded; you can change this in Options."))
	dialog.name = "ask_check_updates"
	dialog.confirmed.connect(func() -> void:
		Settings.check_updates_asked = true
		Settings.check_updates = true
		check_updates())
	dialog.cancelled.connect(func() -> void: Settings.check_updates_asked = true)
	add_child(dialog)


## Checks now; a newer version is told in a note that can open its page.
func check_updates() -> UpdateCheck:
	var check := UpdateCheck.new()
	check.name = "update_check"
	add_child(check)
	check.found.connect(_tell_update)
	check.start()
	return check


# A newer version is out: OK opens its page when there is one.
func _tell_update(version: String, url: String) -> void:
	var text := UIText.t("Version %s is out; you have %s.") % [version, GameUpdates.this_version()]
	var ask := UIText.t("Update now? OK opens its download page; Cancel goes on with this version.")
	var dialog := HommDialog.new("", text + ("\n\n" + ask if not url.is_empty() else ""), not url.is_empty())
	dialog.name = "update_found"
	if not url.is_empty():
		dialog.confirmed.connect(func() -> void: OS.shell_open(url))
	add_child(dialog)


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
# Reset Progress.
func _check_towns() -> void:
	if TOWNS_SCRIPT.open_ids().is_empty():
		_buttons["towns"].set_enabled(false)
		_buttons["towns"].hint = UIText.t("Your Towns: choose one in New Game first")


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
		_buttons[button_id].grab_focus())
	if screen.has_signal("run_requested"):
		screen.run_requested.connect(func(hero_id: String) -> void: run_requested.emit(hero_id))
	if screen.has_signal("hero_pick_requested"):
		screen.hero_pick_requested.connect(func(town_id: String) -> void: hero_pick_requested.emit(town_id))
