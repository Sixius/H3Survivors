extends CenterContainer
## The Options window, laid out as VCMI's settings window: 600 by 480 inside the
## game's dialog frame, tabs along the top, the settings of the chosen tab on the
## left, and on the right the volumes and Mute over HoMM3's six System Options
## buttons (gold as the art's; words the art lacks are put together from its letters). On the main menu the buttons offer Reset Progress, the Credits and a way back; in a run they
## leave it, restart or quit. Both open the spell and skill browsers. An installed
## game's main menu adds Uninstall on the version line (Uninstall). Changes
## apply and are saved at once.

## Return to the game or the menu.
signal closed
## Only in a run.
signal restart_requested
signal main_menu_requested
signal quit_requested
## The main menu's Options: take a finished playtest's progress (PlaytestHandover).
signal playtest_progress_requested(playtest: String)
## The main menu's Options: look online for a newer version now, whatever the switch says.
signal update_check_requested

const CREDITS := preload("res://ui/credits.gd")
const SPELL_BROWSER := preload("res://ui/spell_browser.gd")
const SKILL_BROWSER := preload("res://ui/skill_browser.gd")
const KEYS_PAGE := preload("res://ui/key_bindings_page.gd")
## HoMM3's System Options: its buttons, boxes and two-box row are taken from it.
const ART := "ui/system_options"
## The game's dialog frame around VCMI's 600 wide settings window, made taller
## so the longest tab fits; INSIDE is where that starts, and the positions below
## are from there, as in VCMI's settings files.
const SIZE := Vector2(640, 564)
const INSIDE := Vector2(20, 20)
const TAB := Rect2(10, 6, 112, 36)
const TAB_STEP := 117.0
## VCMI's lines: under the tabs, between the columns, and over the buttons.
const LINE_TABS := Rect2(10, 45, 580, 2)
const LINE_COLUMNS := Rect2(370, 50, 2, 464)
const LINE_BUTTONS := Rect2(375, 333, 220, 2)
## The tabs, their rows and every setting's words, and which settings are
## shown, hidden, disabled or deleted, come from data/options.json (OptionsData).
## Options that belong to a part of Ultimate (docs/ULTIMATE-PLAN.md), with the
## unlock that part needs: hidden until then, so nothing tells of it early.
const ULTIMATE_OPTIONS := {"town_portal_cancel": "spells", "ultimate_procs_recoloured": "skills",
		"ultimate_procs_stacked": "skills"}
## How a disabled setting is drawn: faded.
const DISABLED_LOOK := Color(1, 1, 1, 0.45)
## The game's version (project.godot's config/version), under the settings column.
const VERSION_LINE := Rect2(10, 497, 355, 20)
## Uninstall, on the version line's right, only on the main menu of an installed game.
const UNINSTALL := "uninstall"
const UNINSTALL_SPOT := Rect2(245, 491, 120, 30)
## Check Now, at the right end of the check_updates row, only on the main menu.
const CHECK_NOW := "check_now"
const CHECK_NOW_SIZE := Vector2(120, 30)
## The settings column, as VCMI's: titles and boxes at the left, words after the box.
const LEFT := 10.0
const TOP := 55.0
const GROUP_HEIGHT := 28.0
const GROUP_GAP := 8.0
const ROW_STEP := 30.0
const ROW_WIDTH := 355.0
const LABEL_LEFT := 45.0
const LABEL_SIZE := Vector2(310, 24)
## A choice is one row: its title at the left, the two boxes at the column's right end.
const CHOICE_TITLE := Vector2(155, 37)
const CHOICE_LEFT := 170.0
const CHOICE_BOX := Vector2(97, 37)
const CHOICE_STEP := 98.0
const CHOICE_HEIGHT := 40.0
## On the art: an empty box, and the painted two-box row.
const BOX := Rect2(247, 55, 32, 24)
const TWO_BOXES := Rect2i(25, 273, 195, 37)
## The right column: the volumes, then the buttons along the bottom.
const RIGHT := 380.0
const VOLUMES := {
	"master_volume": ["Overall volume", 78.0],
	"music_volume": ["Music volume", 150.0],
	"effects_volume": ["Effects volume", 222.0],
}
## The Mute switch under the volumes, on every tab: ticked, everything is silent.
const SOUND_TOP := 294.0
const SOUND_WIDTH := 210.0
const VOLUME_SIZE := Vector2(190, 36)
const VOLUME_TITLE := 18.0
const BUTTON := Vector2(100, 46)
## The six places, from the top left; and where each painted button is on the art.
const SLOTS: Array[Vector2] = [Vector2(380, 350), Vector2(490, 350), Vector2(380, 408),
		Vector2(490, 408), Vector2(380, 466), Vector2(490, 466)]
const ART_RESTART := Vector2(246, 357)
const ART_MAIN_MENU := Vector2(357, 357)
const ART_QUIT := Vector2(246, 415)
const ART_RETURN := Vector2(357, 415)
## Within the painted Restart button: its gold inside the edge, the rows with
## words on them, and for each of those a row of bare gold laid there instead
## (in no order, so no pattern repeats); the first word, and how far down it
## moves to stand alone.
const GOLD_LEFT := 4
const GOLD_WIDTH := 92
const BARE_ROWS := {
	9: [6, 8, 5, 7, 23, 25, 6, 24, 8, 26, 7, 23, 25, 24],
	27: [25, 23, 26, 24, 41, 25, 40, 23, 26, 41, 24, 40, 26],
}
const FIRST_WORD := Rect2i(8, 9, 84, 14)
const WORD_DROP := 8
## The art's other painted buttons, for their letters.
const ART_LOAD := Vector2(246, 299)
## The art's painted letters, for the gold buttons whose words it doesn't have:
## letter -> [its button on the art, its first and last column and its top row
## within that button]. A letter is LETTER_HEIGHT high; its light edge reaches one
## pixel further right and down.
const LETTERS := {
	"R": [ART_RESTART, 13, 22, 10], "E": [ART_RESTART, 25, 34, 10], "S": [ART_RESTART, 37, 44, 10],
	"T": [ART_QUIT, 47, 56, 9], "A": [ART_RETURN, 51, 61, 27], "C": [ART_RESTART, 18, 27, 28],
	"P": [ART_QUIT, 79, 89, 27], "O": [ART_QUIT, 67, 77, 27], "D": [ART_QUIT, 10, 20, 27],
	"G": [ART_RETURN, 39, 49, 27], "N": [ART_RETURN, 74, 84, 9], "I": [ART_MAIN_MENU, 55, 59, 10],
	"U": [ART_MAIN_MENU, 64, 75, 28], "M": [ART_MAIN_MENU, 26, 38, 28], "L": [ART_LOAD, 28, 36, 9],
}
const LETTER_HEIGHT := 11
const LETTER_GAP := 1
## Where the art's words start, down from a button's top: two lines, and one alone.
const LINE_TOPS := [10, 28]
const LINE_ALONE := 19
## A painted letter's dark is darker than this, its light edge lighter than that (0 to 1).
const LETTER_DARK := 0.36
const LETTER_LIGHT := 0.8
## The arrow in a cycle setting's box.
const CYCLE_ARROW := "ui/market/right_normal"

## Reset Progress asks these in turn, then says the last.
const RESET_QUESTIONS: Array[String] = [
	"Reset all progress?\n\nYour Towns' buildings and resources, the Towns and Heroes unlocked, Grails, artifacts " +
			"and high scores will be forgotten.\n\nSettings are kept.",
	"Are you sure? This can't be undone.",
]
const RESET_DONE := "All progress is reset. New Game will ask you to choose a starting Town and Hero."
## The Ultimate Prestige (docs/ULTIMATE-PLAN.md), once it is unlocked: asked
## twice as Reset Progress is, then told.
const PRESTIGE := "prestige"
const PLAYTEST_PROGRESS := "playtest_progress"
const PRESTIGE_QUESTIONS: Array[String] = [
	"Take the Ultimate Prestige?\n\nYou give up everything you have unlocked: your Towns' buildings and resources, " +
			"the Towns and Heroes unlocked, Grails, artifacts, research and all of Ultimate.\n" +
			"High scores and settings are kept.\n\nThe main menu will wear a badge with how many times you have done it. " +
			"The badge is the only reward: the Ultimate Prestige gives nothing else.\n\n" +
			"This can't be undone.",
	"Are you sure? Everything you have unlocked is lost for good, for nothing but the badge: the Ultimate Prestige can never be undone.",
]
const PRESTIGE_DONE := "Ultimate Prestige %d. You start over: New Game will ask you to choose a starting Town and Hero."

## The tab shown last, shown again when the window opens next.
static var last_tab := "general"

## Set before adding it, for the window shown during a run.
var in_run := false
## While the check asked for with Check Now runs: its button says so.
var checking := false:
	set(value):
		checking = value
		if buttons.has(CHECK_NOW):
			buttons[CHECK_NOW].text = _check_now_text()

var volume_bars: Dictionary[String, VolumeBar] = {}
var switch_spots: Dictionary[String, ChoiceIcon] = {}
var cycle_spots: Dictionary[String, ChoiceIcon] = {}
## Setting -> its two boxes, in its choices' order.
var choice_spots: Dictionary[String, Array] = {}
## What each button of the window is, by its name; for tests too.
var buttons: Dictionary[String, HommButton] = {}
## Tab id -> its button along the top.
var tab_buttons: Dictionary[String, HommButton] = {}
## The Keys tab's table; null when it isn't drawn.
var keys_page: Control
## The spell or skill browser while it is up.
var browser: Control
## "Version 0.3.6" under the settings; null when the project names no version.
var version_label: Label
## The message box last shown (Reset Progress), for tests too.
var dialog: HommDialog

## Of TextureRect with the art, of Label without it.
var _marks: Dictionary[String, Control] = {}
## A cycle setting -> the line naming its title and value.
var _cycle_labels: Dictionary[String, Label] = {}
## Tab id -> the settings shown under it.
var _pages: Dictionary[String, Control] = {}
var _window: ArtWindow
## Everything placed from INSIDE.
var _inside: Control
## Holds the Mute switch.
var _mute: Control


# Lays out the frame, the lines, the tabs, the volumes, the version and the
# buttons, then shows the tab shown last.
func _ready() -> void:
	theme = UIKit.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_window = ArtWindow.new("", SIZE)
	add_child(_window)
	var frame := Panel.new()
	frame.add_theme_stylebox_override("panel", theme.get_stylebox("panel", "HommWindow"))
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.size = SIZE
	_window.add_child(frame)
	_inside = Control.new()
	_inside.position = INSIDE
	_inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_window.add_child(_inside)
	for line: Rect2 in [LINE_TABS, LINE_COLUMNS, LINE_BUTTONS]:
		_line(line)
	_build_tabs()
	_build_volumes()
	_build_settings()
	_build_version()
	if in_run:
		_build_run_buttons()
	else:
		_build_menu_buttons()
	show_tab(last_tab if _pages.has(last_tab) else (_pages.keys()[0] if not _pages.is_empty() else ""))
	_refresh()
	# Keys change settings under the window too (Settings._unhandled_input).
	Settings.changed.connect(_refresh)
	(buttons["return"] as Control).grab_focus()


## A tab's id (data/options.json).
func show_tab(tab: String) -> void:
	last_tab = tab
	for id: String in _pages:
		_pages[id].visible = id == tab
		tab_buttons[id].set_pressed_no_signal(id == tab)


## direction is -1 or 1.
func step(setting: String, direction: int) -> void:
	Settings.set(setting, VolumeBar.stepped(Settings.get(setting), direction))
	_refresh()


## Switches Mute.
func toggle_mute() -> void:
	toggle("sound")


## A choice setting's value. A disabled or deleted setting stays as it is.
func choose(setting: String, value: Variant) -> void:
	if OptionsData.locked(setting):
		return
	Settings.set(setting, value)
	_refresh()


## A cycle setting: its next value, after the last the first.
func cycle(setting: String) -> void:
	if OptionsData.locked(setting):
		return
	var choices: Array = _choices(setting).map(func(option: Dictionary) -> Variant: return _value(setting, option["value"]))
	Settings.set(setting, choices[(choices.find(Settings.get(setting)) + 1) % choices.size()])
	_refresh()


## Switches a setting on or off; a disabled or deleted one stays as it is.
func toggle(switch: String) -> void:
	if OptionsData.locked(switch):
		return
	if switch == "sound":
		Settings.muted = not Settings.muted
	else:
		Settings.set(switch, not Settings.get(switch))
	if switch == OptionsData.DEBUG:
		_build_settings()
		if switch_spots.has(switch):
			switch_spots[switch].grab_focus()
	_refresh()


# Escape closes.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()


# VCMI's line: light over dark, faint, so the leather shows through.
func _line(rect: Rect2) -> void:
	var across := rect.size.x >= rect.size.y
	for i in 2:
		var part := ColorRect.new()
		part.color = Color(1, 1, 1, 0.25) if i == 0 else Color(0, 0, 0, 0.25)
		part.mouse_filter = Control.MOUSE_FILTER_IGNORE
		part.position = rect.position + (Vector2(0, i) if across else Vector2(i, 0))
		part.size = Vector2(rect.size.x, 1) if across else Vector2(1, rect.size.y)
		_inside.add_child(part)


# A button along the top and an empty page for each tab.
func _build_tabs() -> void:
	var group := ButtonGroup.new()
	var i := 0
	for entry: Dictionary in OptionsData.tabs():
		var tab := String(entry["id"])
		var button := HommButton.new(String(entry["title"]), String(entry["hint"]))
		button.toggle_mode = true
		button.button_group = group
		button.custom_minimum_size = TAB.size
		button.position = TAB.position + Vector2(i * TAB_STEP, 0)
		button.size = TAB.size
		button.pressed.connect(show_tab.bind(tab))
		_inside.add_child(button)
		tab_buttons[tab] = button
		var page := Control.new()
		page.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_inside.add_child(page)
		_pages[tab] = page
		i += 1


# Every tab's settings and Mute, in place of those there: Debug changes which are drawn.
func _build_settings() -> void:
	for built: Dictionary in [switch_spots, cycle_spots, choice_spots, _marks, _cycle_labels]:
		built.clear()
	for holder: Control in _pages.values() + [_mute]:
		for child: Node in holder.get_children():
			holder.remove_child(child)
			child.queue_free()
	for entry: Dictionary in OptionsData.tabs():
		var page := _pages[String(entry["id"])]
		_build_page(page, _drawn_rows(entry["rows"]))
		UIKit.link_focus(page.find_children("*", "BaseButton", true, false))
	if is_drawn("sound"):
		_switch(_mute, Vector2(RIGHT, SOUND_TOP), SOUND_WIDTH, "sound")


## How far down a tab's rows reach, from the top of the window's inside; they
## must end above VERSION_LINE.
func page_bottom(tab: String) -> float:
	var bottom := 0.0
	for child: Node in _pages[tab].get_children():
		if child is Control:
			bottom = maxf(bottom, (child as Control).position.y + (child as Control).size.y)
	return bottom


## Whether a setting is drawn: shown or disabled in data/options.json (with Debug
## on, if it is only for debugging), and an option of Ultimate's only once what it is about is unlocked.
func is_drawn(id: String) -> bool:
	if not OptionsData.in_window(id) or OptionsData.setting(id).is_empty():
		return false
	return not ULTIMATE_OPTIONS.has(id) or Ultimate.is_unlocked(ULTIMATE_OPTIONS[id])


# The rows to draw as [kind, id]: the drawn settings, and the group titles that
# still have one under them.
func _drawn_rows(rows: Array) -> Array:
	var drawn: Array = []
	var title: Variant = null
	for row: Dictionary in rows:
		if row.has("group"):
			title = row["group"]
			continue
		var id := String(row.get("setting", ""))
		if not is_drawn(id):
			continue
		if title != null:
			drawn.append(["group", title])
			title = null
		drawn.append([String(OptionsData.setting(id)["kind"]), id])
	return drawn


# A tab's settings down the left column: group titles, switches, cycles, choices, the keys.
func _build_page(page: Control, rows: Array) -> void:
	var y := TOP
	for row: Array in rows:
		var id: String = row[1]
		match row[0]:
			"group":
				if y > TOP:
					y += GROUP_GAP
				_label(page, Rect2(LEFT, y, ROW_WIDTH, 20), id, &"HommHeading")
				y += GROUP_HEIGHT
			"switch":
				var with_check := id == "check_updates" and not in_run and UpdateCheck.can_check()
				_switch(page, Vector2(LEFT, y), ROW_WIDTH - (CHECK_NOW_SIZE.x + LEFT if with_check else 0.0), id)
				if with_check:
					_build_check_now(page, y)
				y += ROW_STEP
			"cycle":
				# The art's own empty box, since a tick or a cross would say on or off.
				var box := _box(page, Vector2(LEFT, y), "")
				var arrow := _cycle_arrow(page, Vector2(LEFT, y))
				_cycle_labels[id] = _label(page, Rect2(Vector2(LABEL_LEFT, y), LABEL_SIZE), "")
				cycle_spots[id] = _row_spot(page, Vector2(LEFT, y), ROW_WIDTH, _title(id), cycle.bind(id))
				_grey(id, [box, arrow, _cycle_labels[id], cycle_spots[id]])
				y += ROW_STEP
			"choice":
				_choice(page, y, id)
				y += CHOICE_HEIGHT
			"keys":
				keys_page = KEYS_PAGE.new()
				keys_page.position = Vector2(LEFT, y)
				page.add_child(keys_page)
				y += keys_page.size.y


# Check Now, level with the switch it belongs to.
func _build_check_now(page: Control, y: float) -> void:
	_button(CHECK_NOW, _check_now_text(), UIText.t("Look online for a newer version now"),
			Vector2(LEFT + ROW_WIDTH - CHECK_NOW_SIZE.x, y + (BOX.size.y - CHECK_NOW_SIZE.y) / 2.0),
			func() -> void: update_check_requested.emit(), page, CHECK_NOW_SIZE)


func _check_now_text() -> String:
	return UIText.t("Checking...") if checking else UIText.t("Check Now")


# A label in a rect.
func _label(parent: Control, rect: Rect2, text: String, variation := &"") -> Label:
	var line := Label.new()
	line.text = text
	line.theme_type_variation = variation
	line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.clip_text = true
	line.position = rect.position
	line.size = rect.size
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(line)
	return line


# A copy of part of the art, or null without it.
func _art(region: Rect2i, at: Vector2, parent: Control) -> TextureRect:
	if not AssetDB.has_texture(ART):
		return null
	var piece := TextureRect.new()
	piece.texture = ImageTexture.create_from_image(AssetDB.get_texture(ART).get_image().get_region(region))
	piece.mouse_filter = Control.MOUSE_FILTER_IGNORE
	piece.position = at
	parent.add_child(piece)
	return piece


# A tick box and its words, at the start of a row this wide.
func _switch(parent: Control, at: Vector2, width: float, id: String) -> void:
	_marks[id] = _box(parent, at, "ui/check_off")
	var words := _label(parent, Rect2(at + Vector2(LABEL_LEFT - LEFT, 0), Vector2(width - LABEL_LEFT + LEFT, LABEL_SIZE.y)),
			_title(id))
	switch_spots[id] = _row_spot(parent, at, width, _title(id), toggle.bind(id))
	InfoPopup.attach(switch_spots[id], switch_card.bind(id))
	_grey(id, [_marks[id], words, switch_spots[id]])


## The right-click window about a switch: what on and off do.
func switch_card(id: String) -> Control:
	var info: Array = OptionsData.setting(id).get("info", [])
	return InfoCards.card(_title(id), null, [InputBindings.fill("\n\n".join(info))])


# A setting's title from options.json.
func _title(id: String) -> String:
	return String(OptionsData.setting(id).get("title", id))


# A setting's choices from options.json.
func _choices(id: String) -> Array:
	var choices: Variant = OptionsData.setting(id).get("choices", [])
	return choices if choices is Array else []


# A choice's value as Settings holds it: JSON has no whole numbers.
func _value(id: String, value: Variant) -> Variant:
	return int(value) if value is float and Settings.get(id) is int else value


# A disabled setting is drawn faded and can't be clicked.
func _grey(id: String, parts: Array) -> void:
	if OptionsData.state(id) != OptionsData.DISABLED:
		return
	for part: Variant in parts:
		if part is Control:
			(part as Control).modulate = DISABLED_LOOK
		if part is BaseButton:
			(part as BaseButton).disabled = true


# The box at the start of a row: the tick box id, or the art's empty one for "".
func _box(page: Control, at: Vector2, id: String) -> Control:
	if id.is_empty():
		return _art(Rect2i(BOX), at, page)
	if AssetDB.has_texture(id):
		var mark := TextureRect.new()
		mark.texture = AssetDB.get_texture(id)
		mark.position = at
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		page.add_child(mark)
		return mark
	return _label(page, Rect2(at, BOX.size), "", &"HommHeading")


# HoMM3's small arrow in the middle of a cycle's box: a click steps on. Null without the art.
func _cycle_arrow(page: Control, at: Vector2) -> TextureRect:
	if not AssetDB.has_texture(CYCLE_ARROW):
		return null
	var arrow := TextureRect.new()
	arrow.texture = AssetDB.get_texture(CYCLE_ARROW)
	arrow.position = at + ((BOX.size - arrow.texture.get_size()) / 2.0).floor()
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(arrow)
	return arrow


# A row to press, framed while it has the keyboard.
func _row_spot(page: Control, at: Vector2, width: float, hint: String, action: Callable) -> ChoiceIcon:
	var spot := ChoiceIcon.new(null, Vector2(width, BOX.size.y), hint)
	spot.position = at
	spot.focus_entered.connect(spot.set_chosen.bind(true))
	spot.focus_exited.connect(spot.set_chosen.bind(false))
	spot.pressed.connect(action)
	page.add_child(spot)
	return spot


# A choice setting: its title, then the art's two boxes with a word in each.
func _choice(page: Control, y: float, setting: String) -> void:
	var parts: Array = [_label(page, Rect2(Vector2(LEFT, y), CHOICE_TITLE), _title(setting))]
	parts.append(_art(TWO_BOXES, Vector2(CHOICE_LEFT, y), page))
	var spots: Array[ChoiceIcon] = []
	var j := 0
	# The art has two boxes.
	for option: Dictionary in _choices(setting).slice(0, 2):
		var at := Rect2(Vector2(CHOICE_LEFT + j * CHOICE_STEP, y), CHOICE_BOX)
		var word := _label(page, at, String(option["word"]), &"HommOutlinedLabel")
		word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var spot := ChoiceIcon.new(null, CHOICE_BOX, String(option["hint"]))
		spot.position = at.position
		spot.pressed.connect(choose.bind(setting, _value(setting, option["value"])))
		page.add_child(spot)
		spots.append(spot)
		parts.append_array([word, spot])
		j += 1
	choice_spots[setting] = spots
	_grey(setting, parts)


# The three volume bars, and the place for Mute.
func _build_volumes() -> void:
	_label(_inside, Rect2(RIGHT, TOP, 210, 20), "Audio", &"HommHeading")
	for setting: String in VOLUMES:
		var title: String = VOLUMES[setting][0]
		var top: float = VOLUMES[setting][1] + VOLUME_TITLE
		_label(_inside, Rect2(RIGHT, top - VOLUME_TITLE, VOLUME_SIZE.x, VOLUME_TITLE), title)
		if AssetDB.has_texture("ui/volume/track"):
			var track := TextureRect.new()
			track.texture = AssetDB.get_texture("ui/volume/track")
			track.position = Vector2(RIGHT, top)
			track.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_inside.add_child(track)
		var bar := VolumeBar.new(VOLUME_SIZE, title)
		bar.position = Vector2(RIGHT, top)
		bar.picked.connect(func(percent: float) -> void:
			Settings.set(setting, percent)
			_refresh())
		_inside.add_child(bar)
		volume_bars[setting] = bar
	_mute = Control.new()
	_mute.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_inside.add_child(_mute)


# The game's version under the settings.
func _build_version() -> void:
	var version := String(ProjectSettings.get_setting("application/config/version", ""))
	if not version.is_empty():
		version_label = _label(_inside, VERSION_LINE, "Version " + version)


# In a run: Spells, Skills, Restart, Main Menu, Quit and Return.
func _build_run_buttons() -> void:
	# Saving and loading a run are not made, so the browsers take their places.
	_button("spells", "Spells", UIText.t("Every spell"), SLOTS[0], _show_browser.bind(SPELL_BROWSER))
	_button("skills", "Skills", UIText.t("Every secondary skill"), SLOTS[1], _show_browser.bind(SKILL_BROWSER))
	_painted("restart", "Restart", UIText.t("Start this run again"), ART_RESTART, SLOTS[2],
			func() -> void: restart_requested.emit())
	_shorten_restart()
	_painted("main_menu", UIText.t("Main Menu"), UIText.t("Leave this run"), ART_MAIN_MENU, SLOTS[3],
			func() -> void: main_menu_requested.emit())
	_painted("quit", UIText.t("Quit Game"), "", ART_QUIT, SLOTS[4], func() -> void: quit_requested.emit())
	_painted("return", UIText.t("Return to Game"), "", ART_RETURN, SLOTS[5], func() -> void: closed.emit())


# On the main menu: Spells, Skills, Reset Progress, Ultimate Prestige once
# unlocked, Credits and Back; while a finished playtest's progress can be taken,
# its button in Ultimate Prestige's place, or Credits' when that is taken.
func _build_menu_buttons() -> void:
	_button("spells", "Spells", UIText.t("Every spell"), SLOTS[0], _show_browser.bind(SPELL_BROWSER))
	_button("skills", "Skills", UIText.t("Every secondary skill"), SLOTS[1], _show_browser.bind(SKILL_BROWSER))
	_gold("reset", "Reset\nProgress", UIText.t("Forget all progress and start over"), SLOTS[2], ask_reset)
	# Not a word of it before it is unlocked, nor once taken: the reset locks it again.
	if Ultimate.is_unlocked(PRESTIGE):
		_gold(PRESTIGE, "Ultimate\nPrestige", UIText.t("Give up every unlock for a badge on the main menu, and no other reward"), SLOTS[3],
				ask_prestige)
	var playtest := PlaytestHandover.progress_to_take()
	if not playtest.is_empty():
		_gold(PLAYTEST_PROGRESS, "Playtest\nProgress", UIText.t("Go on with your progress and settings from the playtest, which is over"),
				SLOTS[4] if buttons.has(PRESTIGE) else SLOTS[3], func() -> void:
					closed.emit()
					playtest_progress_requested.emit(playtest))
	if not buttons.has(PLAYTEST_PROGRESS) or not buttons.has(PRESTIGE):
		_gold("credits", "Credits", UIText.t("Who made this"), SLOTS[4], _show_credits)
	_gold("return", "Return", "", SLOTS[5], func() -> void: closed.emit())
	if GameFolder.is_installed():
		_button(UNINSTALL, "Uninstall", UIText.t("Take the game off this computer"), UNINSTALL_SPOT.position, ask_uninstall,
				_inside, UNINSTALL_SPOT.size)


# A plain button, in one of the six places unless told where and how large.
func _button(id: String, text: String, hint: String, at: Vector2, action: Callable, parent: Control = _inside,
		button_size := BUTTON) -> void:
	var button := HommButton.new(text, hint)
	button.custom_minimum_size = button_size
	button.position = at
	button.size = button_size
	button.pressed.connect(action)
	parent.add_child(button)
	buttons[id] = button


# The art's painted button, moved to its place; without the art a plain one.
func _painted(id: String, text: String, hint: String, from: Vector2, at: Vector2, action: Callable) -> void:
	if not AssetDB.has_texture(ART):
		_button(id, text, hint, at, action)
		return
	_art(Rect2i(Rect2(from, BUTTON)), at, _inside)
	var spot := ChoiceIcon.new(null, BUTTON, hint)
	spot.position = at
	spot.focus_entered.connect(spot.set_chosen.bind(true))
	spot.focus_exited.connect(spot.set_chosen.bind(false))
	spot.pressed.connect(action)
	_inside.add_child(spot)
	buttons[id] = spot


# A gold button as the art's painted ones, for words the art doesn't have: the
# art's button with its words painted out and these put together from the art's
# own letters. Without the art, or with a letter the art lacks, a plain one.
func _gold(id: String, text: String, hint: String, at: Vector2, action: Callable) -> void:
	var face := gold_face(text) if AssetDB.has_texture(ART) else null
	if face == null:
		_button(id, text, hint, at, action)
		return
	var picture := TextureRect.new()
	picture.texture = ImageTexture.create_from_image(face)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var spot := ChoiceIcon.new(null, BUTTON, hint)
	spot.position = at
	# Under the frame that shows it has the keyboard.
	spot.add_child(picture)
	spot.move_child(picture, 0)
	spot.focus_entered.connect(spot.set_chosen.bind(true))
	spot.focus_exited.connect(spot.set_chosen.bind(false))
	spot.pressed.connect(action)
	_inside.add_child(spot)
	buttons[id] = spot


## A gold button's face with these words (one or two lines) in the art's painted
## letters; null when a letter isn't among LETTERS.
func gold_face(text: String) -> Image:
	var lines := text.to_upper().split("\n")
	for line: String in lines:
		for letter: String in line:
			if not LETTERS.has(letter):
				return null
	var art := AssetDB.get_texture(ART).get_image()
	var face := _bare_gold()
	for i in lines.size():
		var width := -LETTER_GAP
		for letter: String in lines[i]:
			width += int(LETTERS[letter][2]) - int(LETTERS[letter][1]) + 1 + LETTER_GAP
		var x := int((BUTTON.x - width) / 2.0)
		var y: int = LINE_ALONE if lines.size() == 1 else LINE_TOPS[i]
		for letter: String in lines[i]:
			var from: Array = LETTERS[letter]
			var corner := Vector2i(from[0]) + Vector2i(from[1], from[3])
			var wide: int = int(from[2]) - int(from[1]) + 1
			for dy in LETTER_HEIGHT + 1:
				for dx in wide + 1:
					var spot := corner + Vector2i(dx, dy)
					if _is_letter(art, spot, Rect2i(corner, Vector2i(wide, LETTER_HEIGHT))):
						face.set_pixel(x + dx, y + dy, art.get_pixelv(spot))
			x += wide + LETTER_GAP
	return face


# Whether that pixel of the art is part of the painted letter in that box: its
# dark, or the light edge right of or under its dark. The next letter's is not.
func _is_letter(art: Image, at: Vector2i, box: Rect2i) -> bool:
	if _shade(art, at) < LETTER_DARK:
		return box.has_point(at)
	if _shade(art, at) < LETTER_LIGHT:
		return false
	for back: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
		if box.has_point(at - back) and _shade(art, at - back) < LETTER_DARK:
			return true
	return false


# How light a pixel of the art is, 0 to 1.
func _shade(art: Image, at: Vector2i) -> float:
	var colour := art.get_pixelv(at)
	return (colour.r + colour.g + colour.b) / 3.0


# The art's Restart button with its words painted out in its own bare rows.
func _bare_gold() -> Image:
	var art := AssetDB.get_texture(ART).get_image().get_region(Rect2i(Vector2i(ART_RESTART), Vector2i(BUTTON)))
	var face := art.duplicate() as Image
	for top: int in BARE_ROWS:
		for i in BARE_ROWS[top].size():
			face.blit_rect(art, Rect2i(GOLD_LEFT, BARE_ROWS[top][i], GOLD_WIDTH, 1), Vector2i(GOLD_LEFT, top + i))
	return face


# The art says "Restart Scenario": both are painted out, and the first word's
# letters set down in the middle.
func _shorten_restart() -> void:
	if not AssetDB.has_texture(ART):
		return
	var art := AssetDB.get_texture(ART).get_image().get_region(Rect2i(Vector2i(ART_RESTART), Vector2i(BUTTON)))
	var face := _bare_gold()
	for y in range(FIRST_WORD.position.y, FIRST_WORD.end.y):
		for x in range(FIRST_WORD.position.x, FIRST_WORD.end.x):
			var shade := _shade(art, Vector2i(x, y))
			if shade < LETTER_DARK or shade > LETTER_LIGHT:
				face.set_pixel(x, y + WORD_DROP, art.get_pixel(x, y))
	var cover := TextureRect.new()
	cover.texture = ImageTexture.create_from_image(face)
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cover.position = SLOTS[2]
	# Under the button's hotspot, over the copied art.
	_inside.add_child(cover)
	_inside.move_child(cover, buttons["restart"].get_index())


## Reset Progress: asks twice, then forgets all progress (SaveData.reset_progress).
func ask_reset() -> void:
	_ask(RESET_QUESTIONS[0], func() -> void:
		_ask(RESET_QUESTIONS[1], func() -> void:
			SaveData.reset_progress()
			_after_reset()
			_ask(UIText.t(RESET_DONE), Callable(), false)))


## Ultimate Prestige: asks twice, then gives up every unlock for the badge
## (SaveData.take_prestige). Its button goes with the unlocks.
func ask_prestige() -> void:
	_ask(PRESTIGE_QUESTIONS[0], func() -> void:
		_ask(PRESTIGE_QUESTIONS[1], func() -> void:
			SaveData.take_prestige()
			_after_reset()
			_ask(UIText.t(PRESTIGE_DONE) % SaveData.prestige(), Callable(), false)))


# The unlocks are gone: so are the Prestige button and Ultimate's settings.
func _after_reset() -> void:
	if buttons.has(PRESTIGE):
		buttons[PRESTIGE].queue_free()
		buttons.erase(PRESTIGE)
	_build_settings()
	_refresh()
	# The next message gives the focus back here.
	buttons["return"].grab_focus()


## Uninstall: says what goes, with a choice to keep the save and settings (Yes at
## first), then closes the game so Uninstall's step can remove it.
func ask_uninstall() -> void:
	var why := Uninstall.problem()
	if not why.is_empty():
		_ask(why, Callable(), false)
		return
	var folder := Uninstall.install_folder()
	var text := UIText.t("Uninstall H3 Survivors?\n\nWhen the game closes, its files go to the Recycle Bin, with the art imported from Heroes III and the Desktop shortcut:\n%s") \
			% folder.replace("/", "\\")
	if not Uninstall.playtest_inside(folder).is_empty():
		text += "\n" + UIText.t("The playtest installed inside it goes too.")
	var others := Uninstall.foreign_text(folder)
	if not others.is_empty():
		text += "\n\n" + UIText.t("These aren't the game's, so they stay, with the folder: %s") % others
	var keep := HommButton.new("", UIText.t("Keep your progress and settings for a later install; No sends them to the Recycle Bin too"))
	keep.toggle_mode = true
	keep.custom_minimum_size.x *= 1.5
	# Read once the dialog has gone, so not from the button.
	var keeping := [true]
	var relabel := func(pressed: bool) -> void:
		keeping[0] = pressed
		keep.text = UIText.t("Keep My Saves: %s") % ("Yes" if pressed else "No")
	keep.toggled.connect(relabel)
	keep.button_pressed = true
	relabel.call(true)
	_ask(text, func() -> void:
		if keeping[0] and Uninstall.replaces_saves(folder):
			_ask_replace_save()
		else:
			_uninstall(keeping[0]))
	dialog.add_content(keep)
	dialog.use_words(UIText.t("Uninstall"), UIText.t("Cancel"))


# Where the save is to be kept lies another already, maybe of another copy of the
# game: replaced only on a yes, else nothing is uninstalled.
func _ask_replace_save() -> void:
	_ask(UIText.t("There is already a save where yours is kept, and another copy of H3 Survivors may use it. Replace it with yours?")
			+ "\n\n" + UIText.t("The old one stays beside it, in the folder %s.") % Uninstall.BEFORE_FOLDER.trim_suffix("/"),
			_uninstall.bind(true))
	dialog.use_words(UIText.t("Replace"), UIText.t("Cancel"))


# Removes the game and closes it, or says why it can't be.
func _uninstall(keep_save: bool) -> void:
	var failed := Uninstall.start(keep_save)
	if failed.is_empty():
		get_tree().quit()
	else:
		_ask(failed, Callable(), false)


# A message box over everything, like the Credits; action runs on OK.
func _ask(message: String, action: Callable, with_cancel := true) -> void:
	dialog = HommDialog.new("", message, with_cancel)
	dialog.top_level = true
	if action.is_valid():
		dialog.confirmed.connect(action, CONNECT_DEFERRED)
	add_child(dialog)
	dialog.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


# The Credits, over the whole screen.
func _show_credits() -> void:
	# Over everything, since a CenterContainer would shrink them.
	var credits := CREDITS.new()
	credits.top_level = true
	add_child(credits)
	credits.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


# Over everything, like the Credits. Focus goes back to its button afterwards.
func _show_browser(kind: GDScript) -> void:
	var from := get_viewport().gui_get_focus_owner()
	browser = kind.new()
	browser.top_level = true
	browser.closed.connect(_close_browser.bind(from))
	add_child(browser)
	browser.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


# Closes the browser; the keyboard goes back where it was.
func _close_browser(from: Control) -> void:
	remove_child(browser)
	browser.queue_free()
	browser = null
	if is_instance_valid(from):
		from.grab_focus()


# Shows every setting as it is now.
func _refresh() -> void:
	for setting: String in volume_bars:
		volume_bars[setting].percent = Settings.get(setting)
	for switch: String in _marks:
		var on: bool = Settings.muted if switch == "sound" else Settings.get(switch)
		if _marks[switch] is TextureRect:
			(_marks[switch] as TextureRect).texture = AssetDB.get_texture("ui/check_on" if on else "ui/check_off")
		else:
			(_marks[switch] as Label).text = "X" if on else ""
		# The box and its label say the rest; the right-click card explains the switch.
		switch_spots[switch].hint = UIText.t("%s (can't be changed)") % _title(switch) if OptionsData.locked(switch) else ""
	for setting: String in _cycle_labels:
		var shown := {"word": "?", "hint": ""}
		for option: Dictionary in _choices(setting):
			if _value(setting, option["value"]) == Settings.get(setting):
				shown = option
		_cycle_labels[setting].text = "%s: %s" % [_title(setting), shown["word"]]
		var hint := InputBindings.fill(String(shown["hint"]))
		cycle_spots[setting].hint = UIText.t("%s. Click to change") % hint
		if OptionsData.locked(setting):
			cycle_spots[setting].hint = UIText.t("%s (can't be changed)") % hint
	for setting: String in choice_spots:
		var options: Array = _choices(setting)
		for j in choice_spots[setting].size():
			(choice_spots[setting][j] as ChoiceIcon).set_chosen(Settings.get(setting) == _value(setting, options[j]["value"]))
