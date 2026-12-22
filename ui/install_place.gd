extends Control
## Asks where to install the game, at each start of an exported .exe that isn't
## run from an install: in the default place, in a new H3Survivors folder inside
## the HoMM3 folder, or elsewhere. An earlier install found on this computer is
## offered first, as Installed, and the button then says Update. Install starts
## it (BackgroundInstall) and turns into "Proceed While Installing"; Exit quits.
## A new install asks whether its saves go in its folder (gone with it) or in the
## user folder (GameFolder.outside); an update keeps them where they are. An
## older version never goes over a newer install or uses a newer save.
## The playtest (GameFolder.playtest) offers, when a stable install is found,
## Inside Your Install first: the Playtest folder inside it, with a copy of its
## save; its saves always stay in its own folder.

signal closed

const HERO_SELECT := preload("res://ui/hero_select.gd")
const WINDOW_TITLE := "Install H3 Survivors"
const UPDATE_TITLE := "Update H3 Survivors"
const PLAYTEST_TITLE := "Install H3 Survivors Playtest"
const PLAYTEST_UPDATE_TITLE := "Update H3 Survivors Playtest"
const PLACES: Dictionary[String, Array] = {
	"installed": ["Installed", "Update the game where it is installed"],
	"playtest": ["Inside Your Install", "Install the playtest in a Playtest folder inside your H3 Survivors install"],
	"default": ["Default", "Install in your own programs folder"],
	"homm": ["In Heroes III Folder", "Install in a new H3Survivors folder inside your Heroes III folder"],
	"elsewhere": ["Elsewhere", "Install in a folder you choose"],
}
const HOMM_SAFE := ("Inside your Heroes III folder, installing only adds the new folder %s. "
		+ "Nothing of Heroes III is changed, moved or deleted, and it plays exactly as before.")
const REMOVE_NOTE := "To remove H3 Survivors later, use Uninstall in its Options."
const REMOVE_INSIDE := "Deleting its folder yourself deletes its saves too."
const REMOVE_OUTSIDE := "Its saves stay in\n%s"
const SAVES_HINT := "Keep the saves in the game's folder. With No they are kept in your user folder, so deleting the game leaves them."
const SAVES_KEPT_HINT := "An update keeps the saves where they are."
const RUNNING_HINT := "H3 Survivors is running with the saves there. Close it and install again."
const RUNNING_EXE_HINT := "H3 Survivors is running from there. Close it and install again."
const SAVE_NEWER_HINT := "This save is from a newer version of the game, which this version can't read. Install the newer version instead."
const INSTALL_HINT := "Install the game in this folder"
const UPDATE_HINT := "Put this version of the game over the installed one"
const UPDATE_KEEPS := "Its saves, settings and imported art are kept."
const SAVE_FOUND := "Save found:"
const SAVE_OLD_HINT := "This save is from before version 0.4.0 and can't be used: it is left as it is and a new one is started."
const SAVE_GOOD_HINT := "This save will be used."
const SAVE_CRUMBLE_HINT := " It is from before version 0.5.0, so its Grail buildings crumble."
const PLAYTEST_TEXT := ("The playtest goes into its own folder inside your H3 Survivors install in %s. "
		+ "It plays with a copy of your save: the installed game and its saves are left as they are.")
const PLAYTEST_SAVE_HINT := "A copy of this save will be used; the original is left as it is."
const PROCEED := "Proceed While Installing"
const PROCEED_HINT := "Go on to the game while it is installed"

## Set before the screen enters the tree. It outlives the screen.
var installer: BackgroundInstall
## For tests and the console: installing is only possible in an exported game.
var can_install := OS.has_feature("template")
## An earlier install's folder, or "": found when the screen enters the tree,
## unless set before (tests).
var existing := ""
## In the playtest: the stable game's install, or "": found when the screen enters
## the tree, unless set before (tests).
var stable := ""
var look_for_install := true
var place := ""
## For tests.
var place_buttons: Dictionary[String, HommButton] = {}
var path_edit := LineEdit.new()
var status := Label.new()
var install_button := HommButton.new("Install", UIText.t(INSTALL_HINT))
var exit_button := HommButton.new("Exit", UIText.t("Leave the game"))
var shortcut_button := HommButton.new("", UIText.t("Put a shortcut to the installed game on the Desktop"))
## Pressed: the saves go in the game's folder. Only a new install can choose.
var saves_button := HommButton.new("", UIText.t(SAVES_HINT))
## "Save found:" with a check (it will be used) or a cross (from before game
## 0.4.0); hidden when the install will start without a save.
var save_row := HBoxContainer.new()
var save_mark := SaveMark.new()

var _note := Label.new()
var _browse := HommButton.new("Browse", UIText.t("Pick the folder"))
var _homm := ""
## Once the install is done, the button (now Continue) goes on instead of installing again.
var _installed := false
## Whether the install begun went over an earlier one.
var _updating := false
## The player's choice for a new install, kept while an update shows its own.
var _saves_inside := false
var _locked := false


# Finds HoMM3 and any earlier install, builds the window and picks the place.
func _ready() -> void:
	theme = UIKit.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var imported_from: String = AssetDB.import_report().get("game_dir", "")
	_homm = GameFolder.find_homm(imported_from)
	if look_for_install and existing.is_empty():
		existing = GameFolder.find_install([], imported_from)
	if look_for_install and stable.is_empty() and GameFolder.playtest:
		stable = GameFolder.find_stable(imported_from)
	_build()
	if installer != null:
		installer.progressed.connect(_show_progress)
		installer.finished.connect(_show_finished)
		installer.failed.connect(_show_failed)
		installer.show_progress = false
	choose("installed" if not existing.is_empty() else "playtest" if place_buttons.has("playtest") else "default")
	if not can_install:
		status.text = UIText.t("Only the exported game can be installed.")
	(install_button if can_install else exit_button).grab_focus()


## Picks a place (PLACES): its folder goes in the box, with what it means.
func choose(id: String) -> void:
	place = id
	for key: String in place_buttons:
		place_buttons[key].set_pressed_no_signal(key == id)
	match id:
		"default":
			path_edit.text = _shown(GameFolder.default_folder())
		"homm":
			path_edit.text = _shown(GameFolder.in_homm(_homm)) if not _homm.is_empty() else ""
		"elsewhere":
			path_edit.text = ""
		"installed":
			path_edit.text = _shown(existing)
		"playtest":
			path_edit.text = _shown(GameFolder.playtest_in(stable))
	path_edit.placeholder_text = (UIText.t("Your Heroes III folder (Browse to pick it)") if id == "homm"
			else UIText.t("Folder to install in"))
	status.text = UIText.t("No Heroes III folder was found. Browse to pick it.") if id == "homm" and _homm.is_empty() else ""
	if id == "installed":
		status.text = _update_text(existing)
	if id == "playtest":
		status.text = UIText.t(PLAYTEST_TEXT) % _shown(stable)
	path_edit.editable = not id in ["installed", "playtest"]
	_browse.set_enabled(not id in ["installed", "playtest"])
	_name_button()
	show_save()


## Starts installing into the folder in the box; while it runs, the button proceeds.
func install() -> void:
	if _installed or (installer != null and installer.is_running()):
		closed.emit()
		return
	var folder := _use(path_edit.text)
	if folder.is_empty():
		status.text = UIText.t("Pick your Heroes III folder: the one holding Heroes3.exe and the Data folder.")
		return
	var updating := GameFolder.is_install(folder)
	var why := GameFolder.problem(folder)
	if why.is_empty() and save_version(save_for(folder)) > SaveData.VERSION:
		why = UIText.t(SAVE_NEWER_HINT)
	# A running copy using those saves: installing would move and copy files under it.
	var saves := (folder + "/" if saves_inside(folder) else GameFolder.outside) + GameFolder.SAVE_FOLDER
	if why.is_empty() and SaveData.held_by_other(saves + SaveData.SAVE_FILE):
		why = UIText.t(RUNNING_HINT)
	# Checked before anything is written: the copy could only fail at its end.
	if why.is_empty() and GameFolder.exe_in_use(folder):
		why = UIText.t(RUNNING_EXE_HINT)
	if why.is_empty() and installer == null:
		why = UIText.t("Only the exported game can be installed.")
	if why.is_empty():
		why = installer.start(folder, shortcut_button.button_pressed, existing if not existing.is_empty() else stable,
				not saves_inside())
	if not why.is_empty():
		status.text = why
		return
	_updating = updating
	_lock()
	install_button.text = UIText.t(PROCEED)
	install_button.hint = UIText.t(PROCEED_HINT)
	status.text = "%s in %s..." % [_doing(), _shown(folder)]
	_show_hint(install_button)


## The save the install in the box will use: its own (where an install keeps it,
## or where the new install's saves go), else the earlier install's, else the
## user folder's (GameFolder.begin_install), in each its GameFolder.SAVE_FOLDER
## first, then loose as up to game 0.5.7; for a playtest without one of its own, an
## uninstalled playtest's when that has more progress. Where none has one, the first save of
## game 0.3 or before (SaveData.OLD_SAVE_FILE), which isn't used. "" for none at all.
func save_for(folder: String) -> String:
	var places: Array[String] = []
	folder = GameFolder.clean(folder)
	var own := "" if folder.is_empty() else folder + "/" if saves_inside(folder) else GameFolder.outside
	if not own.is_empty():
		places.append(own)
	for earlier in [existing, stable]:
		if GameFolder.is_install(earlier):
			places.append(GameFolder.save_root_of(earlier))
			places.append(earlier + "/")
	places.append(GameFolder.outside)
	for place in places:
		for file: String in [GameFolder.SAVE_FOLDER + SaveData.SAVE_FILE, SaveData.SAVE_FILE]:
			if FileAccess.file_exists(place + file):
				var kept := PlaytestHandover.kept_save_over(place + file) if place != own else ""
				return kept if not kept.is_empty() else place + file
	var left := PlaytestHandover.kept_save_over("")
	if not left.is_empty():
		return left
	for place in places:
		if FileAccess.file_exists(place + SaveData.OLD_SAVE_FILE):
			return place + SaveData.OLD_SAVE_FILE
	return ""


## The save's version (above SaveData.VERSION for a newer game's, which isn't
## used), or -1 for one of game 0.3 or before, or one it can't read.
static func save_version(file: String) -> int:
	if file.get_file() != SaveData.SAVE_FILE:
		return -1
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(file))
	if not data is Dictionary or not (data.get("version") is float or data.get("version") is int):
		return -1
	var version := int(data["version"])
	return version if SaveData.MIGRATES_FROM <= version else -1


## Whether the saves of the install into the folder (by default the one in the
## box) go in its own folder: an install's as its MARKER says, a new one's as chosen.
func saves_inside(folder := "") -> bool:
	if GameFolder.playtest:
		return true
	folder = GameFolder.clean(folder) if not folder.is_empty() else _target(path_edit.text)
	if not folder.is_empty() and FileAccess.file_exists(folder.path_join(GameFolder.MARKER)):
		return not GameFolder.keeps_saves_outside(folder)
	return _saves_inside


## Shows whether a save was found for the folder in the box, and if it is usable.
func show_save() -> void:
	var file := save_for(_target(path_edit.text))
	save_row.visible = not file.is_empty()
	if file.is_empty():
		return
	var version := save_version(file)
	save_mark.good = version >= 0 and version <= SaveData.VERSION
	save_row.tooltip_text = UIText.t(SAVE_NEWER_HINT) if version > SaveData.VERSION else UIText.t(SAVE_OLD_HINT)
	if save_mark.good:
		# Version 14 is game 0.5.0, the first with Ultimate.
		var target := _target(path_edit.text)
		var copied := GameFolder.playtest and (target.is_empty() or not file.begins_with(target + "/"))
		save_row.tooltip_text = (UIText.t(PLAYTEST_SAVE_HINT) if copied else UIText.t(SAVE_GOOD_HINT)) \
				+ (UIText.t(SAVE_CRUMBLE_HINT) if version < 14 else "")


## True when the folder in the box holds an install, which installing updates.
func is_update() -> bool:
	return GameFolder.is_install(_target(path_edit.text))


# The folder installing goes into, for one typed or picked: an install (MARKER) as
# it is; in or inside HoMM3, its H3Survivors folder; a folder holding other files,
# a new folder inside it. Under In HoMM3 Folder, "" when no HoMM3 holds it.
func _target(text: String) -> String:
	var folder := GameFolder.clean(text)
	if place == "playtest":
		return folder
	if folder.is_empty() or not folder.is_absolute_path():
		return "" if place == "homm" else folder
	var homm := GameFolder.homm_above(folder)
	if place == "homm" and homm.is_empty():
		return ""
	if FileAccess.file_exists(folder.path_join(GameFolder.MARKER)):
		return folder
	if not homm.is_empty():
		return GameFolder.in_homm(homm)
	if (DirAccess.dir_exists_absolute(folder) and (not DirAccess.get_files_at(folder).is_empty()
			or not DirAccess.get_directories_at(folder).is_empty())):
		return folder.path_join(GameFolder.PLAYTEST_NAME if GameFolder.playtest else GameFolder.FOLDER_NAME)
	return folder


# Puts _target() in the box, switching to In HoMM3 Folder for a HoMM3 folder's
# H3Survivors, and to Elsewhere from Default for another folder. Returns it.
func _use(text: String) -> String:
	var folder := _target(text)
	if folder.is_empty():
		return ""
	var homm := GameFolder.homm_above(folder.get_base_dir())
	if not homm.is_empty() and folder == GameFolder.in_homm(homm):
		_homm = homm
		choose("homm")
		return folder
	if place == "default" and folder != GameFolder.default_folder():
		choose("elsewhere")
	path_edit.text = _shown(folder)
	_name_button()
	show_save()
	return folder


# How far the copy has got.
func _show_progress(done: float) -> void:
	status.text = "%s in %s: %d%%" % [_doing(), _shown(installer.folder), int(done * 100.0)]


# Done: where it went, and the button goes on to the game.
func _show_finished() -> void:
	_installed = true
	status.text = UIText.t("%s in %s.%s Next time, start the game from there.") % [
			"Updated" if _updating else "Installed", _shown(installer.folder),
			UIText.t(" A shortcut is on the Desktop.") if shortcut_button.button_pressed else ""]
	install_button.text = "Continue"
	install_button.hint = UIText.t("Go on to the game")
	_show_hint(install_button)


# Why it failed; the button installs again.
func _show_failed(error: String) -> void:
	status.text = "%s failed: %s" % ["Update" if _updating else "Install", error]
	_name_button()
	_show_hint(install_button)


# Install, or Update when the folder in the box holds an install.
func _name_button() -> void:
	var update := is_update()
	install_button.text = "Update" if update else "Install"
	install_button.hint = UIText.t(UPDATE_HINT) if update else UIText.t(INSTALL_HINT)
	# An install, even one cut short before its game was copied, shows where it
	# keeps the saves, and can't change it.
	var target := _target(path_edit.text)
	var marked := not target.is_empty() and FileAccess.file_exists(target.path_join(GameFolder.MARKER))
	saves_button.set_pressed_no_signal(saves_inside())
	_label_saves()
	saves_button.hint = UIText.t(SAVES_KEPT_HINT) if marked else UIText.t(SAVES_HINT)
	if not _locked:
		saves_button.set_enabled(not marked)
	_show_note()


# The removal note, with what deleting the folder does to the saves.
func _show_note() -> void:
	var saves := UIText.t(REMOVE_INSIDE) if saves_inside() else UIText.t(REMOVE_OUTSIDE) % _shown(
			ProjectSettings.globalize_path(GameFolder.outside + GameFolder.SAVE_FOLDER).trim_suffix("/"))
	_note.text = ((HOMM_SAFE % GameFolder.homm_folder_name() + " ") if place == "homm" else "") + \
			UIText.t(REMOVE_NOTE) + "\n" + saves


# "Saves inside Game Folder: Yes" or No.
func _label_saves() -> void:
	saves_button.text = UIText.t("Saves inside Game Folder: %s") % ("Yes" if saves_button.button_pressed else "No")


# "Updating" or "Installing".
func _doing() -> String:
	return "Updating" if _updating else "Installing"


# What updating the install in that folder does, and which version it has.
func _update_text(folder: String) -> String:
	var version := GameFolder.install_version(folder)
	var this: String = ProjectSettings.get_setting("application/config/version", "")
	if not version.is_empty() and version == this:
		return UIText.t("This version (%s) is already installed in %s.\nUpdate copies it there again.\n%s") % [
				this, _shown(folder), UIText.t(UPDATE_KEEPS)]
	var found := "H3 Survivors %s" % version if not version.is_empty() else UIText.t("An earlier H3 Survivors")
	return UIText.t("%s is installed in %s.\nUpdate puts this version (%s) there.\n%s") % [
			found, _shown(folder), this, UIText.t(UPDATE_KEEPS)]


# The window: the places, the folder box with Browse, the notes, the toggles,
# the status and the buttons.
func _build() -> void:
	HERO_SELECT.add_border(self)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var titles := [PLAYTEST_UPDATE_TITLE, PLAYTEST_TITLE] if GameFolder.playtest else [UPDATE_TITLE, WINDOW_TITLE]
	var window := HommWindow.new(UIText.t(titles[0]) if not existing.is_empty() else UIText.t(titles[1]))
	center.add_child(window)

	window.add_content(_text(UIText.t("Choose where to install the game. ")
			+ UIText.t("Its imported art is kept there too.")))

	var places := _row()
	var group := ButtonGroup.new()
	for id: String in PLACES:
		if id == "installed" and existing.is_empty():
			continue
		# Only the playtest, with a stable install to go inside and none of its own yet.
		if id == "playtest" and (not GameFolder.playtest or stable.is_empty() or not existing.is_empty()):
			continue
		var button := HommButton.new(PLACES[id][0], PLACES[id][1])
		button.toggle_mode = true
		button.button_group = group
		button.pressed.connect(choose.bind(id))
		places.add_child(button)
		place_buttons[id] = button
	window.add_content(places)

	var row := HBoxContainer.new()
	path_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	path_edit.text_changed.connect(func(_line: String) -> void:
		status.text = ""
		_name_button()
		show_save())
	_browse.custom_minimum_size.x /= 2.0
	_browse.visible = DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE)
	_browse.pressed.connect(_choose_folder)
	row.add_child(path_edit)
	row.add_child(_browse)
	window.add_content(row)

	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.custom_minimum_size.x = UIKit.size("dialog_width")
	window.add_content(_note)

	save_row.alignment = BoxContainer.ALIGNMENT_CENTER
	var save_label := Label.new()
	save_label.text = UIText.t(SAVE_FOUND)
	save_row.add_child(save_label)
	save_row.add_child(save_mark)
	window.add_content(save_row)
	save_mark.custom_minimum_size = Vector2.ONE * save_label.get_combined_minimum_size().y

	var toggles := _row()
	shortcut_button.toggle_mode = true
	shortcut_button.custom_minimum_size.x *= 1.5
	var relabel := func(pressed: bool) -> void:
		shortcut_button.text = UIText.t("Desktop Shortcut: %s") % ("Yes" if pressed else "No")
	relabel.call(false)
	shortcut_button.toggled.connect(relabel)
	toggles.add_child(shortcut_button)
	saves_button.toggle_mode = true
	saves_button.custom_minimum_size.x *= 1.5
	saves_button.toggled.connect(func(pressed: bool) -> void:
		_saves_inside = pressed
		_label_saves()
		_show_note()
		show_save())
	_label_saves()
	# The playtest's saves always stay in its own folder.
	saves_button.visible = not GameFolder.playtest
	toggles.add_child(saves_button)
	window.add_content(toggles)

	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.custom_minimum_size = Vector2(UIKit.size("dialog_width"), UIKit.size("button_height") * 2)
	window.add_content(status)

	var buttons := _row()
	install_button.custom_minimum_size.x *= 1.5
	buttons.add_child(install_button)
	buttons.add_child(exit_button)
	window.add_content(buttons)
	add_child(StatusBar.new())

	install_button.set_enabled(can_install)
	install_button.pressed.connect(install)
	exit_button.pressed.connect(func() -> void: get_tree().quit())


# Default and Elsewhere pick the folder that will hold the game's own folder;
# In HoMM3 Folder picks the HoMM3 folder.
func _choose_folder() -> void:
	var start := GameFolder.clean(path_edit.text).get_base_dir() if not path_edit.text.is_empty() else _homm
	DisplayServer.file_dialog_show(UIText.t(WINDOW_TITLE), start, "", false,
			DisplayServer.FILE_DIALOG_MODE_OPEN_DIR, PackedStringArray(),
			func(picked: bool, paths: PackedStringArray, _filter: int) -> void:
				if picked and not paths.is_empty() and is_inside_tree():
					_picked(GameFolder.clean(paths[0])))


# A folder picked with Browse, put in the box; one with no HoMM3 is refused
# under In HoMM3 Folder.
func _picked(folder: String) -> void:
	var target := _use(folder)
	if target.is_empty():
		status.text = UIText.t("That folder has no Heroes III in it. Pick the one holding Heroes3.exe and the Data folder.")
		return
	status.text = _update_text(target) if GameFolder.is_install(target) else ""
	if not install_button.disabled:
		install_button.grab_focus()


# Once installing has begun, only the install button (now proceeding) and Exit work.
func _lock() -> void:
	_locked = true
	for button: HommButton in [_browse, shortcut_button, saves_button]:
		button.set_enabled(false)
	for id: String in place_buttons:
		place_buttons[id].set_enabled(false)
	path_edit.editable = false


# The button already had focus, so the bar wouldn't pick up its new hint.
func _show_hint(button: HommButton) -> void:
	if button.has_focus():
		get_tree().call_group(StatusBar.GROUP, "show_hint", button.hint, button)


# Folders are shown the Windows way.
func _shown(folder: String) -> String:
	return folder.replace("/", "\\") if OS.get_name() == "Windows" else folder


# A centred row.
func _row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	return row


# A centred label that wraps at the dialog's width.
func _text(line: String) -> Label:
	var label := Label.new()
	label.text = line
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.custom_minimum_size.x = UIKit.size("dialog_width")
	return label


## A check or a cross, drawn: the install screen comes before any art is imported.
class SaveMark extends Control:
	const GOOD := Color(0.35, 0.85, 0.3)
	const BAD := Color(0.9, 0.25, 0.2)
	const OUTLINE := Color(0.0, 0.0, 0.0, 0.8)

	var good := true:
		set(value):
			good = value
			queue_redraw()

	func _draw() -> void:
		var side := minf(size.x, size.y)
		var box := Rect2((size - Vector2.ONE * side) / 2.0, Vector2.ONE * side).grow(-side * 0.15)
		var width := maxf(2.0, side * 0.14)
		var lines: Array[PackedVector2Array] = []
		if good:
			lines.append(PackedVector2Array([box.position + box.size * Vector2(0.0, 0.55),
					box.position + box.size * Vector2(0.38, 0.9), box.position + box.size * Vector2(1.0, 0.1)]))
		else:
			lines.append(PackedVector2Array([box.position, box.end]))
			lines.append(PackedVector2Array([Vector2(box.end.x, box.position.y), Vector2(box.position.x, box.end.y)]))
		for line in lines:
			draw_polyline(line, OUTLINE, width + 2.0, true)
		for line in lines:
			draw_polyline(line, GOOD if good else BAD, width, true)
