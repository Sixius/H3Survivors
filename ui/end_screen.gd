extends Control
## Shared by the Defeat and Victory screens: how the run went, and where to next.
## Set stats before adding it.

signal new_game_requested
signal main_menu_requested
signal towns_requested
## Only when reviewing: Back was pressed.
signal closed

const STATISTICS := preload("res://ui/statistics.gd")
const TOWNS_SCRIPT := preload("res://ui/towns.gd")
const CREATURES_PATH := "res://data/creatures_h3.json"
## Boxes in each row of the Hero page.
const HERO_COLUMNS := 8
## Between its boxes, as in the run's panel.
const HERO_GAP := 2
## A primary skill's picture on its line.
const HERO_PRIMARY_ICON := Vector2(28, 28)
## Rows the Damage dealt table shows before it scrolls.
const DAMAGE_ROWS := 8
## Rows it keeps at the least when the window would be taller than its room.
const DAMAGE_ROWS_LEAST := 3
## The most the window grows to, however long the run was: the rest scrolls.
const WINDOW_HEIGHT_MOST := 560.0
## The widest a name in the tables gets before it is cut with "...".
const NAME_WIDTH := 160.0
## The widest a value beside its heading in the results gets before it wraps.
const VALUE_WIDTH := 190.0
## What a panel keeps free inside its frame, over the frame's own: beside its
## text, and above and below it.
const PANEL_ROOM := Vector2(6, 2)
## The least a tab is wide, so four stand over the tables without widening them.
const TAB_WIDTH := 90.0
## What the window leaves free of the height it has, above and below it together.
const SCREEN_MARGIN := 48.0
## A table this much of a row too tall for its page makes the page taller
## instead of getting a scroll bar.
const NEARLY_FITS := 0.5
## Bar colours in the damage table: the Hero's creatures, spells, the rest.
const CREATURE_BAR := Color(0.85, 0.68, 0.28)
const SPELL_BAR := Color(0.38, 0.55, 0.95)
const OTHER_BAR := Color(0.6, 0.6, 0.6)
## The excess damage beside a row's damage, dimmer than it.
const EXCESS_TINT := Color(0.75, 0.75, 0.75)
## Bar colours in the Damage taken table: damage taken, Hit Points
## healed, damage prevented.
const TAKEN_BAR := Color(0.8, 0.3, 0.25)
const HEALED_BAR := Color(0.35, 0.75, 0.35)
const PREVENTED_BAR := Color(0.45, 0.6, 0.8)
## The Damage taken table's names for how a creature's hits came (HurtTally.HOWS).
const HOW_NAMES := {"contact": "Blows", "shot": "Shots", "collision": "Pressing", "ability": "Abilities"}
## The same for one hit, and what a creature was, in the last hits.
const HIT_NAMES := {"contact": "Blow", "shot": "Shot", "ability": "Ability"}
const KIND_NAMES := {"blue": "Warband", "red": "Warhost", "boss": "Boss", "mini_boss": "Mini boss",
		"guard": "Guard", "garrison": "Garrison"}

## The tick or cross in front of the Tavern's goal: the Town Hall's marks.
const GOAL_MARKS := {true: "ui/town/mark_built", false: "ui/town/mark_locked"}

## The title of a run ended by Town Portal: neither Victory nor Defeat.
const RETREAT_TITLE := "Tactical Retreat"
const EXCESS_HINT := "Excess: dealt past the last Hit Point"

## {days, creatures_defeated, level, resources: {resource: amount}, history: Array,
## mines_captured, mine_bonus: {resource: amount}, mines_held: {resource: {mines, share,
## found}}, scrolls_read, won_over, raised, grail: "kept", "lost" or "", goal: {name,
## text, mode, met, won, mult, gold, progress, count} or {} (the Tavern's), damage: {source: damage}
## (DamageTally's totals), excess_damage: {source: damage} (DamageTally's excess), secondary_hero: the Secondary Hero's id or "",
## damage_taken: HurtTally's taken, healed: HurtTally's healed (runs kept before them have neither)}
var stats: Dictionary = {}
## Looking back at a past run (the High Scores' Recent Runs): only Statistics and
## Back, and Escape closes it. Set before adding it.
var review := false

var _title := ""
var _new_game := HommButton.new(UIText.t("New Game"))
var _main_menu := HommButton.new(UIText.t("Main Menu"))
var statistics_button := HommButton.new("Statistics")
var _towns := HommButton.new("Towns")
## The Towns button's glow, till Towns is first opened (feel.json towns_glow).
var towns_glow: Tween
var back_button := HommButton.new("Back")

## The tabs over the damage, Hero and mine pages, from the left.
var _tabs: Array[HommButton] = []


# The results with the tabs (damage, Hero, mine bonus) beside them, the
# resources and the buttons.
func _ready() -> void:
	# Town Portal's ending, neither Victory nor Defeat.
	if stats.get("retreat", false):
		_title = UIText.t(RETREAT_TITLE)
	# A run left from System Options, seen again from the Recent Runs.
	if stats.has("left"):
		_title = "Restarted" if stats["left"] == "restart" else "Quit"
	var center := UIKit.center_window(self)
	# In the run, the window stays over the map, clear of the HUD's panel and
	# bar, so their skills and spells can still be right-clicked.
	if not review:
		_clear_hud(center)
	var window := HommWindow.new(_title)
	center.add_child(window)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", UIKit.size("separation") * 2)
	top.add_child(_results_panel())
	var damage := damage_tabs()
	if damage != null:
		top.add_child(damage)
	window.add_content(top)
	_add_resources(window)
	window.add_content(_button_row())
	_link_buttons()
	if damage != null:
		_fit_pages(window, top, damage)
	(back_button if review else _new_game).grab_focus()


# Keeps a window's CenterContainer clear of the HUD's panel and bar.
func _clear_hud(center: CenterContainer) -> void:
	center.offset_right = -UIKit.size("hud_panel_width")
	center.offset_bottom = -UIKit.size("hud_bar_height")


# Fits each damage page in turn, then keeps the place for the tallest and
# widest, so switching tabs leaves the window as it is.
func _fit_pages(window: Control, top: Control, damage: Control) -> void:
	var pages: Array = damage.get_meta("pages", [])
	if pages.is_empty():
		_fit_height(window, top, damage)
		return
	var most := Vector2.ZERO
	var tallest := 0.0
	for page: Control in pages:
		for other: Control in pages:
			other.visible = other == page
		_fit_height(window, top, page, damage.get_combined_minimum_size().y - page.get_combined_minimum_size().y)
		most = most.max(page.get_combined_minimum_size())
		tallest = maxf(tallest, window.get_combined_minimum_size().y)
	most.y += _short_by(pages, most.y, _room() - tallest)
	for page: Control in pages:
		page.visible = page == pages[0]
		page.custom_minimum_size = most
		# A shorter page's table uses the room the tallest page gives it, and
		# scrolls only if it still doesn't fit.
		var scroll: ScrollContainer = page.find_child("Scroll", true, false)
		if scroll != null:
			scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
			if scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_SHOW_ALWAYS:
				scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO


# How much taller the pages must be for the tables that nearly fit (NEARLY_FITS)
# to show whole; 0 when there are none or the window hasn't that much room.
func _short_by(pages: Array, height: float, room: float) -> float:
	var most := 0.0
	var row := UIKit.size("separation") * 4.0
	for page: Control in pages:
		var scroll: ScrollContainer = page.find_child("Scroll", true, false)
		if scroll == null:
			continue
		var given := height - page.get_combined_minimum_size().y + scroll.get_combined_minimum_size().y
		var short := (scroll.get_child(0) as Control).get_combined_minimum_size().y - given
		if short <= minf(row * NEARLY_FITS, room):
			most = maxf(most, short)
	return most


# The most the window may be tall.
func _room() -> float:
	var room := get_viewport_rect().size.y - SCREEN_MARGIN - (0.0 if review else float(UIKit.size("hud_bar_height")))
	return minf(room, WINDOW_HEIGHT_MOST)


# Keeps the window within the screen (above the HUD's bar in a run) and no
# higher than WINDOW_HEIGHT_MOST: the damage
# table gives up the height that is too much, in whole rows, and scrolls.
func _fit_height(window: Control, top: Control, damage: Control, above := 0.0) -> void:
	var over := window.get_combined_minimum_size().y - _room()
	if over <= 0.0:
		return
	var scroll: ScrollContainer = damage.find_child("Scroll", true, false)
	# What the table may be: the top row's height less the excess and what is above it (the tabs).
	var spare := damage.get_combined_minimum_size().y + above - (top.get_combined_minimum_size().y - over)
	var gap := UIKit.size("separation")
	var row := gap * 4
	var rows := maxi(floori((scroll.get_combined_minimum_size().y - spare + gap) / row), DAMAGE_ROWS_LEAST)
	# Short enough already: something else makes the window this tall.
	if scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED \
			and rows * row - gap >= scroll.get_combined_minimum_size().y:
		return
	scroll.custom_minimum_size.y = rows * row - gap
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS


# How the run went: a name and what it came to on each row.
func _results_panel() -> PanelContainer:
	var table := GridContainer.new()
	table.columns = 2
	table.add_theme_constant_override("h_separation", UIKit.size("separation") * 4)
	var rows: Array = [[UIText.t("Days survived"), "days"], [UIText.t("Creatures defeated"), "creatures_defeated"],
			[UIText.t("Hero level"), "level"]]
	# Only for a Hero whose skills brought some.
	for row: Array in [[UIText.t("Spell Scrolls read"), "scrolls_read"], [UIText.t("Creatures won over"), "won_over"], [UIText.t("Raised by Necromancy"), "raised"]]:
		if int(stats.get(row[1], 0)) > 0:
			rows.append(row)
	# The Hero, then the Secondary Hero only when the run had one (Ultimate Heroes).
	var hero := str(stats.get("hero", ""))
	if not hero.is_empty():
		_add_row(table, UIText.t("Hero"), str(HeroData.find(hero).get("name", hero.capitalize())))
		_add_portrait(table, hero)
	var secondary := str(stats.get("secondary_hero", ""))
	if not secondary.is_empty():
		_add_row(table, UIText.t("Secondary Hero"), str(HeroData.find(secondary).get("name", secondary.capitalize())))
		_add_portrait(table, secondary)
	# The difficulty the run was played on, "Impossible+3" and all.
	if str(stats.get("difficulty", "")) != "":
		_add_row(table, "Difficulty", str(stats["difficulty"]))
	# A run read back from a file has its whole numbers as 60.0.
	for row: Array in rows:
		_add_row(table, row[0], str(int(stats.get(row[1], 0))))
	# Mines held, and what they added to the run's resources.
	_add_row(table, UIText.t("Mines captured"), str(int(stats.get("mines_captured", 0))))
	# A Grail dug up: taken home on Victory, lost on Defeat.
	if stats.get("grail", "") != "":
		var town_id := run_town(stats)
		var home := UIText.t("the Town") if town_id.is_empty() else ArtifactManager.town_name(town_id)
		_add_row(table, UIText.t("The Grail"), UIText.t("Taken to %s") % home if stats["grail"] == "kept"
				else UIText.t("Lost with the run"))
	# The Tavern's goal: met or not, and what it paid.
	var goal: Dictionary = stats.get("goal", {})
	if not goal.is_empty():
		_add_row(table, UIText.t("Victory goal"), goal_text(goal))
		_mark_goal(table, goal.get("met", false))
	return _panel(table)


# A dark panel round content, which stands clear of its frame (PANEL_ROOM).
func _panel(content: Control) -> PanelContainer:
	var room := MarginContainer.new()
	for side: String in ["left", "right"]:
		room.add_theme_constant_override("margin_" + side, int(PANEL_ROOM.x))
	for side: String in ["top", "bottom"]:
		room.add_theme_constant_override("margin_" + side, int(PANEL_ROOM.y))
	room.add_child(content)
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"HommPanel"
	panel.add_child(room)
	return panel


# A table that scrolls when it must, as wide as its page and clear of the bar.
func _scrolled(table: GridContainer) -> ScrollContainer:
	table.name = "Table"
	table.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var room := MarginContainer.new()
	room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	room.add_theme_constant_override("margin_right", UIKit.size("separation"))
	room.add_child(table)
	var scroll := ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(room)
	return scroll


## The Hero's Town in that run, as its log has it, or a High Score's "town" (none
## in older ones); without either, the Town they belong to today.
static func run_town(run: Dictionary) -> String:
	var log: Variant = run.get("log")
	var start: Variant = log.get("start") if log is Dictionary else null
	var town := str(start.get("town", "")) if start is Dictionary else str(run.get("town", ""))
	return town if not town.is_empty() else str(HeroData.find(str(run.get("hero", ""))).get("town", ""))


# A heading and its value, as a row of the table.
func _add_row(table: GridContainer, heading: String, value: String) -> void:
	var title := Label.new()
	title.text = heading
	title.theme_type_variation = &"HommHeading"
	table.add_child(title)
	var number := Label.new()
	number.text = value
	_keep_width(number, VALUE_WIDTH, TextServer.AUTOWRAP_WORD_SMART)
	table.add_child(number)


# Keeps a label no wider than most: longer words wrap, or without wrap are cut
# with "...", the whole of them in its tooltip.
func _keep_width(label: Label, most: float, wrap := TextServer.AUTOWRAP_OFF) -> void:
	var font := UIKit.theme().get_font("font", label.theme_type_variation if label.theme_type_variation != &"" else &"Label")
	var font_size := UIKit.theme().get_font_size("font_size", label.theme_type_variation if label.theme_type_variation != &"" else &"Label")
	if font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= most:
		return
	label.custom_minimum_size.x = most
	label.autowrap_mode = wrap
	if wrap != TextServer.AUTOWRAP_OFF:
		label.text = UIKit.balanced(label.text, most, label.theme_type_variation)
	if wrap == TextServer.AUTOWRAP_OFF:
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.tooltip_text = label.text
		label.mouse_filter = Control.MOUSE_FILTER_PASS


# The Hero's small portrait in front of the name in the table's last row.
func _add_portrait(table: GridContainer, hero_id: String) -> void:
	var art := "hero/%s/portrait_small" % hero_id
	if not AssetDB.has_texture(art):
		return
	var name_label: Label = table.get_child(table.get_child_count() - 1)
	(table.get_child(table.get_child_count() - 2) as Label).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var cell := HBoxContainer.new()
	cell.add_theme_constant_override("separation", UIKit.size("separation"))
	table.remove_child(name_label)
	table.add_child(cell)
	var picture := TextureRect.new()
	picture.texture = AssetDB.get_texture(art)
	picture.stretch_mode = TextureRect.STRETCH_KEEP
	cell.add_child(picture)
	name_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cell.add_child(name_label)


# What was picked up is already saved, in victory and defeat alike.
func _add_resources(window: HommWindow) -> void:
	var gathered: Dictionary = stats.get("resources", {})
	var heading := Label.new()
	heading.text = UIText.t("Resources gathered") if not gathered.is_empty() else UIText.t("No resources gathered")
	if not stats.get("mines_held", {}).is_empty() and not gathered.is_empty():
		heading.text += UIText.t(", with the mine bonus")
	heading.theme_type_variation = &"HommHeading"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	window.add_content(heading)
	if not gathered.is_empty():
		var bar := ResourceBar.new()
		bar.show_amounts(gathered, true)
		window.add_content(bar)


# New Game, Statistics, Towns and Main Menu; looking back, Statistics and Back.
func _button_row() -> HBoxContainer:
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	if review:
		statistics_button.pressed.connect(show_statistics)
		buttons.add_child(statistics_button)
		back_button.hint = UIText.t("Return to the runs")
		back_button.pressed.connect(func() -> void: closed.emit())
		buttons.add_child(back_button)
		return buttons
	_new_game.pressed.connect(func() -> void: new_game_requested.emit())
	_main_menu.pressed.connect(func() -> void: main_menu_requested.emit())
	buttons.add_child(_new_game)
	statistics_button.pressed.connect(show_statistics)
	buttons.add_child(statistics_button)
	_towns.hint = UIText.t("Build and upgrade your Towns")
	_towns.pressed.connect(func() -> void: towns_requested.emit())
	buttons.add_child(_towns)
	if not SaveData.notice_seen(TOWNS_SCRIPT.OPENED_NOTICE):
		_glow(_towns)
	buttons.add_child(_main_menu)
	return buttons


# Until Towns is first opened its button glows, so the player finds where the
# run's Gold goes: a halo round it and its own look added over it, coming and going.
func _glow(button: HommButton) -> void:
	var feel: Dictionary = JsonFile.load_dict("res://data/feel.json").get("towns_glow", {})
	var half := float(feel.get("pulse_seconds", 1.4)) / 2.0
	var ring := StyleBoxFlat.new()
	ring.draw_center = false
	ring.shadow_color = Color.html(String(feel.get("color", "#ffd860")))
	ring.shadow_size = int(feel.get("halo", 10))
	var halo := Panel.new()
	halo.add_theme_stylebox_override("panel", ring)
	halo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	halo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	halo.show_behind_parent = true
	halo.modulate.a = 0.0
	button.add_child(halo)
	var light := Panel.new()
	light.add_theme_stylebox_override("panel", button.get_theme_stylebox("normal"))
	light.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	light.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var adding := CanvasItemMaterial.new()
	adding.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	light.material = adding
	light.modulate.a = 0.0
	button.add_child(light)
	towns_glow = light.create_tween().set_loops()
	towns_glow.tween_property(light, "modulate:a", float(feel.get("strength", 0.6)), half).set_trans(Tween.TRANS_SINE)
	towns_glow.parallel().tween_property(halo, "modulate:a", 1.0, half).set_trans(Tween.TRANS_SINE)
	towns_glow.tween_property(light, "modulate:a", 0.0, half).set_trans(Tween.TRANS_SINE)
	towns_glow.parallel().tween_property(halo, "modulate:a", 0.0, half).set_trans(Tween.TRANS_SINE)


# Left and right step along the row; up goes to the tabs, if there are any.
func _link_buttons() -> void:
	var row: Array[HommButton] = [_new_game, statistics_button, _towns, _main_menu]
	if review:
		row = [statistics_button, back_button]
	for i in row.size():
		var button := row[i]
		button.custom_minimum_size.x = UIKit.size("button_min_width") * 0.7
		button.focus_neighbor_left = button.get_path_to(row[maxi(i - 1, 0)])
		button.focus_neighbor_right = button.get_path_to(row[mini(i + 1, row.size() - 1)])
		button.focus_neighbor_top = NodePath(".")
		button.focus_neighbor_bottom = NodePath(".")
	for i in _tabs.size():
		var tab := _tabs[i]
		tab.focus_neighbor_left = tab.get_path_to(_tabs[maxi(i - 1, 0)])
		tab.focus_neighbor_right = tab.get_path_to(_tabs[mini(i + 1, _tabs.size() - 1)])
		tab.focus_neighbor_top = NodePath(".")
		tab.focus_neighbor_bottom = tab.get_path_to(row[0])
	_link_shown_tab()


# Up from the buttons goes to the tab whose page shows.
func _link_shown_tab() -> void:
	for tab in _tabs:
		if tab.button_pressed:
			for button: HommButton in [_new_game, statistics_button, _towns, _main_menu, back_button]:
				if button.is_inside_tree():
					button.focus_neighbor_top = button.get_path_to(tab)


## "Slayer 2500/2500, +1,200 Gold (x1.25)", "Slayer 640/2500"; the tick or
## cross in front says met or not (_mark_goal). Runs kept from before progress
## was kept show no numbers.
static func goal_text(goal: Dictionary) -> String:
	var text: String = goal["name"]
	if goal.has("progress") and goal.has("count"):
		text += " %d/%d" % [mini(int(goal["progress"]), int(goal["count"])), int(goal["count"])]
	if not goal.get("met", false):
		return text
	# Paid on a Victory and on a Tactical retreat; "won" says only the first.
	if not goal.get("won", false) and float(goal.get("mult", 1.0)) <= 1.0:
		return UIText.t("%s, but the run was lost") % text
	return UIText.t("%s, +%d Gold (x%s)") % [text, int(goal.get("gold", 0)),
			String.num(float(goal.get("mult", 1.0)), 2)]


# A tick (met) or red cross (not met) in front of the table's last value.
func _mark_goal(table: GridContainer, met: bool) -> void:
	var value: Label = table.get_child(table.get_child_count() - 1)
	var cell := HBoxContainer.new()
	cell.add_theme_constant_override("separation", UIKit.size("separation"))
	table.remove_child(value)
	table.add_child(cell)
	var mark := TextureRect.new()
	mark.texture = AssetDB.get_texture(GOAL_MARKS[met])
	mark.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cell.add_child(mark)
	cell.add_child(value)


## How the mines held added to the run's resources, a resource a row: its
## picture and name, what was found, its mines, their bonus and what it came to.
## Null when no mine was held.
func mine_bonus_table() -> PanelContainer:
	var held: Dictionary = stats.get("mines_held", {})
	if held.is_empty():
		return null
	var bonus: Dictionary = stats.get("mine_bonus", {})
	var table := GridContainer.new()
	table.columns = 6
	table.add_theme_constant_override("h_separation", UIKit.size("separation"))
	table.add_theme_constant_override("v_separation", UIKit.size("separation"))
	var title := Label.new()
	title.name = "Title"
	title.text = UIText.t("Mine bonus")
	title.theme_type_variation = &"HommHeading"
	var row_height := UIKit.size("separation") * 3
	table.add_child(_picture("", row_height))
	for heading: String in ["", UIText.t("Found"), UIText.t("Mines"), UIText.t("Bonus"), UIText.t("In all")]:
		_mine_cell(table, heading, &"HommHeading")
	# In the resource bar's order.
	for resource: String in TownRules.RESOURCES:
		if not held.has(resource):
			continue
		var row: Dictionary = held[resource]
		var found := int(row.get("found", 0))
		table.add_child(_picture(ResourceBar.ART + resource, row_height))
		var label := Label.new()
		label.text = resource.capitalize()
		label.theme_type_variation = &"HommHeading"
		table.add_child(label)
		for text: String in [str(found), str(int(row["mines"])), "+%d%%" % roundi(float(row["share"]) * 100.0),
				str(found + int(bonus.get(resource, 0)))]:
			_mine_cell(table, text)
	var scroll := _scrolled(table)
	var column := VBoxContainer.new()
	column.add_child(title)
	column.add_child(scroll)
	return _panel(column)


# A number (or its heading) of the mines' table, its column's share of the width.
func _mine_cell(table: GridContainer, text: String, variation := &"") -> void:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = variation
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL if not text.is_empty() else Control.SIZE_FILL
	table.add_child(label)


# The picture at the start of a table's row, as tall as the row; "" for none.
func _picture(art: String, row_height: float) -> TextureRect:
	var picture := TextureRect.new()
	picture.custom_minimum_size = Vector2(row_height, row_height)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	if not art.is_empty() and AssetDB.has_texture(art):
		picture.texture = AssetDB.get_texture(art)
	return picture


## The Damage dealt and Damage taken tables, the Hero's page and the mine bonus,
## with a tab for each above them when more than one has something to show (the "pages" meta lists them then). Null
## when neither does.
func damage_tabs() -> Control:
	_tabs.clear()
	var pages: Array[Control] = []
	var titles: Array[String] = []
	for page: Array in [[damage_table(), UIText.t("Damage dealt")], [taken_table(), UIText.t("Damage taken/prevented")],
			[hero_page(), UIText.t("Hero")], [mine_bonus_table(), UIText.t("Mines")]]:
		if page[0] != null:
			pages.append(page[0])
			titles.append(page[1])
	if pages.size() < 2:
		return null if pages.is_empty() else pages[0]
	var column := VBoxContainer.new()
	var row := HBoxContainer.new()
	column.add_child(row)
	var group := ButtonGroup.new()
	for i in pages.size():
		# The tab says what the page is: its own title goes.
		(pages[i].find_child("Title", true, false) as Control).visible = false
		var tab := HommButton.new(titles[i])
		tab.name = "Tab%d" % i
		tab.toggle_mode = true
		tab.custom_minimum_size.x = TAB_WIDTH
		tab.button_group = group
		tab.set_pressed_no_signal(i == 0)
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.pressed.connect(func() -> void:
			for page: Control in pages:
				page.visible = page == pages[i]
			_link_shown_tab())
		row.add_child(tab)
		_tabs.append(tab)
		pages[i].size_flags_vertical = Control.SIZE_EXPAND_FILL
		column.add_child(pages[i])
	column.set_meta("pages", pages)
	return column


## The Hero's build when the run ended (the run log's "end", or a high score's
## review's): primary skills, secondary skills, spells and the artifacts worn,
## each right-clickable for its card. Null for a run kept before the log had it.
func hero_page() -> PanelContainer:
	var log: Variant = stats.get("log")
	var build: Variant = stats.get("end", log.get("end") if log is Dictionary else null)
	if not build is Dictionary or (build as Dictionary).is_empty():
		return null
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", UIKit.size("separation"))
	var title := Label.new()
	title.name = "Title"
	title.text = UIText.t("Hero")
	title.theme_type_variation = &"HommHeading"
	column.add_child(title)
	# The primary skills on one line: picture, name and value.
	var primary: Dictionary = build.get("primary_skills", {})
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", UIKit.size("separation") * 2)
	for id: String in InfoCards.PRIMARY:
		if not primary.has(id):
			continue
		var value := int(primary[id])
		var cell := HBoxContainer.new()
		cell.mouse_filter = Control.MOUSE_FILTER_STOP
		var picture := TextureRect.new()
		picture.custom_minimum_size = HERO_PRIMARY_ICON
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if AssetDB.has_texture("ui/primary/" + id):
			picture.texture = AssetDB.get_texture("ui/primary/" + id)
		cell.add_child(picture)
		var words := Label.new()
		# As on the Hero screen, "Power" for short.
		words.text = "%s %d" % ["Power" if id == "spell_power" else InfoCards.PRIMARY[id][0], value]
		words.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(words)
		InfoPopup.attach(cell, func() -> Control: return InfoCards.primary(id, value))
		line.add_child(cell)
	column.add_child(line)
	var entries: Array = []
	var skills: Dictionary = build.get("skills", {})
	for id: String in skills:
		var level := clampi(int(skills[id]), 1, LevelUpPool.LEVEL_NAMES.size())
		entries.append(["skill/" + id + LevelUpPool.SKILL_ICON_SUFFIXES[level - 1], level,
				"%s %s" % [LevelUpPool.LEVEL_NAMES[level - 1], SkillManager.find(id).get("name", id.capitalize())],
				func() -> Control: return InfoCards.skill(id, level)])
	_hero_section(column, entries)
	entries = []
	var spells: Dictionary = build.get("spells", {})
	for id: String in spells:
		var level := clampi(int(spells[id]), 1, LevelUpPool.LEVEL_NAMES.size())
		# The panel's small spell picture, where the import has it.
		var art := "spell/%s/small" % id
		var data := SpellData.find(id)
		# A spell known by its name only (Town Portal) has no level.
		var leveled := not SpellData.is_name_only(data)
		entries.append([art if AssetDB.has_texture(art) else "spell/" + id, level if leveled else 0,
				"%s %s" % [LevelUpPool.LEVEL_NAMES[level - 1], data.get("name", id.capitalize())] if leveled
						else SpellData.shown_name(data),
				func() -> Control: return InfoCards.spell(id, level)])
	_hero_section(column, entries)
	entries = []
	for id: String in build.get("artifacts", []):
		entries.append(["artifact/" + id, 0, InfoCards.artifact_title(id), func() -> Control: return InfoCards.artifact(id)])
	_hero_section(column, entries)
	# Many spells make it long: it scrolls as the damage tables do (_fit_height).
	var scroll := ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(column)
	return _panel(scroll)


# One kind's boxes in rows, as the run's panel shows skills and spells: a
# picture with its level's letter, its name on hover and its card on
# right-click; entries are [art id, level (0 for none), name, card]. Nothing
# for none. No heading: with one over each kind a full Hero's page would scroll.
func _hero_section(column: VBoxContainer, entries: Array) -> void:
	if entries.is_empty():
		return
	var grid := GridContainer.new()
	grid.columns = HERO_COLUMNS
	grid.add_theme_constant_override("h_separation", HERO_GAP)
	grid.add_theme_constant_override("v_separation", HERO_GAP)
	for entry: Array in entries:
		var box := SpellSlot.new(Vector2(UIKit.size("hud_slot_width"), UIKit.size("hud_slot_height")))
		box.show_picture(AssetDB.get_texture(entry[0]) if AssetDB.has_texture(entry[0]) else null, entry[1])
		box.mouse_filter = Control.MOUSE_FILTER_STOP
		box.tooltip_text = entry[2]
		InfoPopup.attach(box, entry[3])
		grid.add_child(box)
	column.add_child(grid)


## Damage the Hero took, one row per enemy creature (or the moat, mines and the
## like), most first: picture, name (its blows, shots and the rest as a
## tooltip), a bar for its share, the damage, its share, its hits and what was blocked
## (HurtTally's blocked and prevented together); a Total row; then what blocked it, one row per
## cause, and the Hit Points healed, one row per source. Above them all, the run's
## last seconds and last hits (_last_rows). Scrolls past DAMAGE_ROWS rows. Null when nothing was taken, stopped
## or healed.
func taken_table() -> PanelContainer:
	var rows: Dictionary = stats.get("damage_taken", {})
	var healed: Dictionary = stats.get("healed", {})
	var sums := {"taken": 0.0, "blocked": 0.0, "prevented": 0.0, "hits": 0.0}
	for source: String in rows:
		for key: String in sums:
			sums[key] += float(rows[source].get(key, 0.0))
	var healed_total := 0.0
	for source: String in healed:
		healed_total += float(healed[source])
	if sums["taken"] + sums["blocked"] + sums["prevented"] + healed_total <= 0.0:
		return null
	var sources := rows.keys()
	sources.sort_custom(func(a: String, b: String) -> bool:
		var first := [float(rows[a]["taken"]), float(rows[a]["blocked"]) + float(rows[a]["prevented"])]
		var second := [float(rows[b]["taken"]), float(rows[b]["blocked"]) + float(rows[b]["prevented"])]
		return first[0] > second[0] or (first[0] == second[0] and first[1] > second[1]))
	var table := GridContainer.new()
	table.columns = 7
	table.add_theme_constant_override("h_separation", UIKit.size("separation"))
	table.add_theme_constant_override("v_separation", UIKit.size("separation"))
	var row_height := UIKit.size("separation") * 3
	var count := _last_rows(table, row_height)
	if not sources.is_empty():
		_taken_heading(table, row_height, [UIText.t("Whole run") if count > 0 else "", UIText.t("Taken"), "", UIText.t("Hits"), UIText.t("Prevented")], ["", "", "",
				UIText.t("Blows, shots and the like that took Hit Points; enemies pressing on the Hero are not counted"),
				UIText.t("Damage the Hero did not take: cut by Defense, Armorer, artifacts and spells, or whole hits stopped by Resistance, Shield, Air Shield or the Sanctuary. Right-click a number to see by what")])
		var all_by := {}
		for source: String in sources:
			var row: Dictionary = rows[source]
			var name_label := _taken_row(table, row_height, source, float(row["taken"]), float(sums["taken"]),
					TAKEN_BAR, [int(row.get("hits", 0)), roundi(float(row["blocked"]) + float(row["prevented"]))])
			_attach_causes(table, name_label.text, row)
			_add_causes(all_by, row)
			var hows: Array[String] = []
			for how: String in HOW_NAMES:
				if roundi(float(row.get(how, 0.0))) > 0:
					hows.append("%s %d" % [UIText.t(HOW_NAMES[how]), roundi(float(row[how]))])
			if hows.size() > 1:
				name_label.tooltip_text = ", ".join(hows)
				name_label.mouse_filter = Control.MOUSE_FILTER_PASS
		_taken_row(table, row_height, "", sums["taken"], 0.0, TAKEN_BAR,
				[roundi(float(sums["hits"])), roundi(float(sums["blocked"]) + float(sums["prevented"]))], UIText.t("Total"))
		_attach_causes(table, UIText.t("Total"), {"prevented_by": all_by})
		count += sources.size() + 2
		count += _prevented_rows(table, row_height, all_by)
	if healed_total > 0.0:
		_taken_heading(table, row_height, [UIText.t("Healed"), "", "", "", ""], [])
		var heals := healed.keys()
		heals.sort_custom(func(a: String, b: String) -> bool: return float(healed[a]) > float(healed[b]))
		for source: String in heals:
			_taken_row(table, row_height, source, float(healed[source]), healed_total, HEALED_BAR, [])
		count += heals.size() + 1
	var title := Label.new()
	title.name = "Title"
	title.text = UIText.t("Damage taken/prevented")
	title.theme_type_variation = &"HommHeading"
	var scroll := _scrolled(table)
	if count > DAMAGE_ROWS:
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
		scroll.custom_minimum_size.y = DAMAGE_ROWS * row_height + (DAMAGE_ROWS - 1) * UIKit.size("separation")
	var column := VBoxContainer.new()
	column.add_child(title)
	column.add_child(scroll)
	return _panel(column)


# What every source took in the run's last RunLog.LAST_SECONDS, most first, with a
# Total; then the last RunLog.LAST_LISTED hits, the latest first, each with what it
# was and what it took. From the run log's last_hits; nothing for a run without
# them (a high score's review keeps no log). Returns the rows added.
func _last_rows(table: GridContainer, row_height: float) -> int:
	var log: Dictionary = stats.get("log", {})
	var count := 0
	var recent := last_seconds(log)
	if not recent.is_empty():
		var whole := 0.0
		var landed := 0
		for row: String in recent:
			whole += float(recent[row]["taken"])
			landed += int(recent[row]["hits"])
		var order := recent.keys()
		order.sort_custom(func(a: String, b: String) -> bool: return float(recent[a]["taken"]) > float(recent[b]["taken"]))
		_taken_heading(table, row_height, [UIText.t("Last %d seconds") % roundi(RunLog.LAST_SECONDS), UIText.t("Taken"), "",
				UIText.t("Hits"), ""], [])
		for row: String in order:
			_taken_row(table, row_height, row, float(recent[row]["taken"]), whole, TAKEN_BAR, [int(recent[row]["hits"])], hit_name(row))
		_taken_row(table, row_height, "", whole, 0.0, TAKEN_BAR, [landed], UIText.t("Total"))
		count += order.size() + 2
	var latest: Array = log.get("last_hits", []).filter(RunLog.is_listed).slice(-RunLog.LAST_LISTED)
	if not latest.is_empty():
		latest.reverse()
		_taken_heading(table, row_height, [UIText.t("Last %d hits") % RunLog.LAST_LISTED, UIText.t("Taken"), "", "", ""], [])
		for hit: Dictionary in latest:
			var source := String(hit["source"])
			_taken_row(table, row_height, HurtTally.row_of(source), float(hit["damage"]), 0.0, TAKEN_BAR, [])
			_say_how(table, hit_text(source))
		count += latest.size() + 1
	return count


# Writes how the last row's hit came where its bar would be.
func _say_how(table: GridContainer, text: String) -> void:
	var track: Control = table.get_child(table.get_child_count() - table.columns + 2)
	var label := Label.new()
	label.text = text
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	track.add_child(label)
	track.custom_minimum_size.x = maxf(track.custom_minimum_size.x, label.get_combined_minimum_size().x)


## What each source took in the last RunLog.LAST_SECONDS of a run, from its log:
## HurtTally's row -> {taken, hits}; enemies pressing on the Hero aren't hits. A
## fallen Hero's seconds go back from the last hit, as the fall itself takes a while.
static func last_seconds(log: Dictionary) -> Dictionary:
	var result := {}
	var hits: Array = log.get("last_hits", [])
	if hits.is_empty():
		return result
	var last: Dictionary = hits.back()
	var end := float(last["seconds"]) if float(last.get("hit_points_left", 1.0)) <= 0.0 \
			else float(log.get("seconds", last["seconds"]))
	for hit: Dictionary in hits:
		if float(hit["seconds"]) < end - RunLog.LAST_SECONDS:
			continue
		var source := String(hit["source"])
		var row: Dictionary = result.get_or_add(HurtTally.row_of(source), {"taken": 0.0, "hits": 0})
		row["taken"] += float(hit["damage"])
		row["hits"] += int(RunLog.is_listed(hit))
	return result


## A source's name in the last seconds: "" for its row's own name, "Pressing crowd"
## for several kinds of creatures pressing at once.
static func hit_name(source: String) -> String:
	return UIText.t("Pressing crowd") if source == "collision" else ""


## What one of the last hits was: "Warhost, blow", "Shot"; "" for a
## moat, a mine and the like, which say it by name.
static func hit_text(source: String) -> String:
	var parts := source.split("/")
	if not HIT_NAMES.has(parts[0]):
		return ""
	var how := UIText.t(HIT_NAMES[parts[0]])
	var kind := String(KIND_NAMES.get(parts[2], "")) if parts.size() > 2 else ""
	return how if kind.is_empty() else "%s, %s" % [UIText.t(kind), how.to_lower()]


# Adds what blocked and what prevented a row's damage to by, cause -> damage.
static func _add_causes(by: Dictionary, row: Dictionary) -> void:
	for key: String in ["blocked_by", "prevented_by"]:
		for cause: String in row.get(key, {}):
			by[cause] = float(by.get(cause, 0.0)) + float(row[key][cause])


# "Prevented by" and a row for each cause that stopped a point or more, most
# first. Returns the rows added.
func _prevented_rows(table: GridContainer, row_height: float, by: Dictionary) -> int:
	var causes := by.keys().filter(func(cause: String) -> bool: return roundi(float(by[cause])) > 0)
	if causes.is_empty():
		return 0
	causes.sort_custom(func(a: String, b: String) -> bool: return float(by[a]) > float(by[b]))
	var whole := 0.0
	for cause: String in causes:
		whole += float(by[cause])
	_taken_heading(table, row_height, [UIText.t("Prevented by"), "", "", "", ""], [])
	for cause: String in causes:
		_taken_row(table, row_height, "", float(by[cause]), whole, PREVENTED_BAR, [], cause_name(cause), cause_art(cause))
	return causes.size() + 1


# Right-clicking the last row's Prevented number shows by what (causes_card),
# what was blocked and what was prevented together. row: a HurtTally.taken row,
# or {blocked_by, prevented_by}.
func _attach_causes(table: GridContainer, shown: String, row: Dictionary) -> void:
	var by := {}
	_add_causes(by, row)
	if by.is_empty():
		return
	var label: Label = table.get_child(table.get_child_count() - 1)
	InfoPopup.attach(label, func() -> Control: return causes_card(UIText.t("Prevented: %s") % shown, by))


## A card of what blocked damage: one row per cause, most first, with its
## damage and share. by: cause -> damage (HurtTally's blocked_by and
## prevented_by, alone or together).
static func causes_card(title: String, by: Dictionary) -> HommWindow:
	var whole := 0.0
	for cause: String in by:
		whole += float(by[cause])
	var causes := by.keys()
	causes.sort_custom(func(a: String, b: String) -> bool: return float(by[a]) > float(by[b]))
	var lines: Array = []
	for cause: String in causes:
		if roundi(float(by[cause])) <= 0:
			continue
		lines.append([cause_name(cause), "%d  (%s)" % [roundi(float(by[cause])), share_text(float(by[cause]) / whole)]])
	return InfoCards.card(title, null, lines)


## What blocked or prevented damage, by name: a skill's, spell's or map place's,
## "Defense", "Artifacts" and the like.
static func cause_name(cause: String) -> String:
	if cause.begins_with("skill_"):
		var id := cause.trim_prefix("skill_")
		return String(SkillManager.find(id).get("name", id.capitalize()))
	if cause.begins_with("spell_"):
		var id := cause.trim_prefix("spell_")
		return String(SpellData.find(id).get("name", id.capitalize()))
	if cause.begins_with("map_object/"):
		var id := cause.get_slice("/", 1)
		return String(MapObjectManager.find(id).get("name", id.capitalize()))
	if cause.begins_with("effect_"):
		return cause.trim_prefix("effect_").capitalize()
	if cause.begins_with("town_building"):
		return UIText.t("Town buildings")
	var names := {"defense": UIText.t("Defense"),
			"artifacts": UIText.t("Artifacts"), "specialty": UIText.t("Specialty"),
			"secondary_specialty": UIText.t("Secondary Hero's specialty"), "war_machine": UIText.t("War machines"),
			"rebirth": UIText.t("Rebirth"), "other": UIText.t("Other")}
	return String(names.get(cause, cause.capitalize()))


## The picture beside what blocked damage, or "" for none.
static func cause_art(cause: String) -> String:
	var art := ""
	if cause == "defense":
		art = "ui/primary/defense"
	elif cause.begins_with("skill_"):
		art = "skill/" + cause.trim_prefix("skill_")
	elif cause.begins_with("spell_"):
		art = "spell/" + cause.trim_prefix("spell_")
	elif cause.begins_with("map_object/"):
		art = String(MapObjectManager.find(cause.get_slice("/", 1)).get("art", ""))
	elif cause == "rebirth":
		art = "ui/creature_small/phoenix"
	return art if not art.is_empty() and AssetDB.has_texture(art) else ""


# A row of headings in the Damage taken table, as tall as its other rows: the
# name's column, then the numbers' (hints: their tooltips, "" for none).
func _taken_heading(table: GridContainer, row_height: float, headings: Array, hints: Array) -> void:
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(row_height, row_height)
	table.add_child(spacer)
	for i in headings.size():
		var label := Label.new()
		label.text = headings[i]
		label.theme_type_variation = &"HommHeading"
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if i > 0 else HORIZONTAL_ALIGNMENT_LEFT
		label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		if i < hints.size() and not str(hints[i]).is_empty():
			label.tooltip_text = hints[i]
			label.mouse_filter = Control.MOUSE_FILTER_PASS
		table.add_child(label)
		# The bar's column sits between the name and the numbers.
		if i == 0:
			table.add_child(Control.new())


# One row of the Damage taken table: picture, name, a bar for amount's share of
# whole (none when whole is 0), the amount, its share, then the numbers in more
# (blanks for none). shown and art: the name and picture in place of the
# source's. Returns the name's label.
func _taken_row(table: GridContainer, row_height: float, source: String, amount: float, whole: float,
		color: Color, more: Array, shown := "", art := "") -> Label:
	var picture := _picture(art if not art.is_empty() else source_art(source), row_height)
	table.add_child(picture)
	var name_label := Label.new()
	name_label.text = shown if not shown.is_empty() else source_name(source)
	name_label.theme_type_variation = &"HommHeading"
	_keep_width(name_label, NAME_WIDTH)
	table.add_child(name_label)
	var card := source_card(source)
	if card.is_valid():
		InfoPopup.attach(picture, card)
	var track := Control.new()
	track.custom_minimum_size = Vector2(UIKit.size("separation") * 12, row_height)
	track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if whole > 0.0:
		var bar := ColorRect.new()
		bar.color = color
		bar.anchor_top = 0.25
		bar.anchor_bottom = 0.75
		bar.anchor_right = maxf(amount / whole, 0.01)
		track.add_child(bar)
	table.add_child(track)
	var numbers := [amount_text(amount), share_text(amount / whole) if whole > 0.0 else ""]
	for number: int in more:
		numbers.append(str(number) if number > 0 else "")
	while numbers.size() < table.columns - 3:
		numbers.append("")
	for text: String in numbers:
		var label := Label.new()
		label.text = text
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		table.add_child(label)
	return name_label


## Damage dealt to enemies, one row per creature of the Hero's (its upgrade on
## the same row) and per spell, most first: picture, name, a bar for its share,
## the damage, its excess (with Settings.excess_damage_shown, when the stats
## have it) and its share. Past DAMAGE_ROWS rows the table scrolls. Null when
## nothing was dealt.
func damage_table() -> PanelContainer:
	var damage := merge_upgrades(stats.get("damage", {}))
	var excess := excess_by_row(stats.get("excess_damage", {}), damage) \
			if Settings.excess_damage_shown else {}
	var total := 0.0
	for source: String in damage:
		total += float(damage[source])
	if total <= 0.0:
		return null
	var sources := damage.keys()
	sources.sort_custom(func(a: String, b: String) -> bool: return float(damage[a]) > float(damage[b]))
	var table := GridContainer.new()
	table.columns = 6 if not excess.is_empty() else 5
	table.add_theme_constant_override("h_separation", UIKit.size("separation"))
	table.add_theme_constant_override("v_separation", UIKit.size("separation"))
	var title := Label.new()
	title.name = "Title"
	title.text = UIText.t("Damage dealt")
	title.theme_type_variation = &"HommHeading"
	var row_height := UIKit.size("separation") * 3
	_taken_heading(table, row_height, ["", UIText.t("Dealt")] + ([UIText.t("Excess")] if not excess.is_empty() else []),
			["", "", UIText.t(EXCESS_HINT)])
	table.add_child(Control.new())
	for source: String in sources:
		var share := float(damage[source]) / total
		var picture := _picture(source_art(source), row_height)
		table.add_child(picture)
		var name_label := Label.new()
		name_label.text = source_name(source)
		name_label.theme_type_variation = &"HommHeading"
		_keep_width(name_label, NAME_WIDTH)
		table.add_child(name_label)
		# A spell's or war machine's card while right-clicked.
		var card := source_card(source)
		if card.is_valid():
			InfoPopup.attach(picture, card)
			name_label.mouse_filter = Control.MOUSE_FILTER_STOP
			InfoPopup.attach(name_label, card)
		var track := Control.new()
		track.custom_minimum_size = Vector2(UIKit.size("separation") * 12, row_height)
		track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var bar := ColorRect.new()
		bar.color = OTHER_BAR
		if source.begins_with("creature/"):
			bar.color = CREATURE_BAR
		elif source.begins_with("spell/"):
			bar.color = SPELL_BAR
		bar.anchor_top = 0.25
		bar.anchor_bottom = 0.75
		bar.anchor_right = maxf(share, 0.01)
		track.add_child(bar)
		table.add_child(track)
		var amount := Label.new()
		amount.text = amount_text(float(damage[source]))
		amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		table.add_child(amount)
		if not excess.is_empty():
			var past := Label.new()
			var extra := roundi(float(excess.get(source, 0.0)))
			past.text = "+%d" % extra if extra > 0 else ""
			past.modulate = EXCESS_TINT
			past.tooltip_text = UIText.t(EXCESS_HINT)
			past.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			past.mouse_filter = Control.MOUSE_FILTER_PASS
			table.add_child(past)
		var percent := Label.new()
		percent.text = share_text(share)
		percent.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		table.add_child(percent)
	var scroll := _scrolled(table)
	# The heading is one of the rows shown.
	if sources.size() + 1 > DAMAGE_ROWS:
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
		scroll.custom_minimum_size.y = DAMAGE_ROWS * row_height + (DAMAGE_ROWS - 1) * UIKit.size("separation")
	var column := VBoxContainer.new()
	column.add_child(title)
	column.add_child(scroll)
	return _panel(column)


## The excess (excess_damage) on the rows merge_upgrades made: each source's
## added to the row its damage went to. {} when there is none.
static func excess_by_row(excess: Dictionary, rows: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for source: String in excess:
		var row := source
		if source.begins_with("creature/"):
			var plain := plain_form(source.get_slice("/", 1))
			for shown: String in rows:
				if shown.begins_with("creature/") and plain_form(shown.get_slice("/", 1)) == plain:
					row = shown
		if rows.has(row):
			result[row] = float(result.get(row, 0.0)) + float(excess[source])
	return result


## The run's damage with each upgraded creature's added to its plain form's, as
## one source: the form that dealt more names the row. Spells and the rest are
## kept as they are.
static func merge_upgrades(damage: Dictionary) -> Dictionary:
	var groups: Dictionary = {}
	for source: String in damage:
		var key := source
		if source.begins_with("creature/"):
			key = "creature/" + plain_form(source.get_slice("/", 1))
		groups.get_or_add(key, {})[source] = float(damage[source])
	var result: Dictionary = {}
	for key: String in groups:
		var group: Dictionary = groups[key]
		var shown: String = group.keys()[0]
		var sum := 0.0
		for source: String in group:
			sum += group[source]
			if group[source] > group[shown]:
				shown = source
		result[shown] = sum
	return result


## The plain form of an upgraded creature (same Town and level), else its own id.
static func plain_form(creature_id: String) -> String:
	var creatures: Variant = JsonFile.cached_field(CREATURES_PATH, "creatures")
	if not creatures is Array:
		return creature_id
	var upgraded: Dictionary = {}
	for creature: Dictionary in creatures:
		if creature["id"] == creature_id:
			upgraded = creature
			break
	if upgraded.is_empty() or not upgraded["upgraded"]:
		return creature_id
	for creature: Dictionary in creatures:
		if not creature["upgraded"] and creature["town"] == upgraded["town"] \
				and int(creature["level"]) == int(upgraded["level"]):
			return creature["id"]
	return creature_id


## A damage source's name: the spell's or creature's, or "Ballista"; also the
## Damage taken table's sources ("Moat", "First Aid").
static func source_name(source: String) -> String:
	var id := source.get_slice("/", 1)
	if source.begins_with("spell/"):
		return String(SpellData.find(id).get("name", id.capitalize()))
	if source.begins_with("creature/"):
		var creatures: Variant = JsonFile.cached_field(CREATURES_PATH, "creatures")
		for creature: Dictionary in (creatures if creatures is Array else []):
			if creature["id"] == id:
				return creature["name"]
		return id.capitalize()
	return source.capitalize()


## What right-clicking a damage source shows: a spell's card, or the Ballista's,
## Catapult's or First Aid Tent's. Not valid for the rest.
static func source_card(source: String) -> Callable:
	var id := source.get_slice("/", 1)
	if source.begins_with("spell/"):
		return func() -> Control: return InfoCards.spell_reference(id)
	if source in ["ballista", "catapult", "first_aid_tent"]:
		return func() -> Control: return InfoCards.war_machine(source)
	return Callable()


## The picture beside a damage source, or "" for none.
static func source_art(source: String) -> String:
	var id := source.get_slice("/", 1)
	if source.begins_with("spell/"):
		return "spell/" + id
	if source.begins_with("creature/"):
		return "ui/creature_small/" + id
	# First Aid's and Necromancy's healing, in the Damage taken table.
	if source in ["first_aid", "necromancy"]:
		return "skill/" + source
	# A war machine has its artifact picture.
	return "artifact/" + source if not source.contains("/") and AssetDB.has_texture("artifact/" + source) else ""


## An amount as a table shows it: whole, and "<1" for what rounds to nothing.
static func amount_text(amount: float) -> String:
	return "<1" if amount > 0.0 and amount < 0.5 else str(roundi(amount))


## A share of a whole (0 to 1) in percent, likewise.
static func share_text(share: float) -> String:
	return "<1%" if share > 0.0 and share < 0.005 else "%d%%" % roundi(share * 100.0)


## The graphs of the run, over this screen.
func show_statistics() -> STATISTICS:
	var window := STATISTICS.new(stats.get("history", []))
	# Over this screen's window, not half beside it.
	if not review:
		_clear_hud(window.center)
	add_child(window)
	return window


# Nothing to go back to, and the run's System Options must not open over this.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		if review:
			closed.emit()
