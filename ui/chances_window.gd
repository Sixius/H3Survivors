extends Control
## The odds of what a level-up and a shrine offer, as one table each: every
## secondary skill by class, and every spell by Town, a spell level at a time
## (LevelUpChances), over the whole screen. Opened from the Mage Guild, whose
## Town's rows are framed, and from the lists of every skill and spell.
## The golden frame goes to the Town, row or column whose heading is pointed at.
## Picking a row orders the table by it. Right-click a picture for its card.

signal closed

## The Thieves' Guild's engraved slot: its edge goes round each cell. Its leather is
## the windows' (LEATHER) darkened by SHADE, so that is laid whole under the table
## and the status bar, running on from the window's: the slot's own piece repeats badly.
const SLOT_ART := "ui/chances/slot"
const SLOT_EDGE := 2
const LEATHER := "ui/leather"
const SHADE := Color(0.683, 0.664, 0.623)
const NEVER_ART := "ui/town/mark_locked"
const ALWAYS_ART := "ui/town/mark_built"
const TOWN_ART := "ui/lobby/town/"
## The table: its least size, the row headings' width (the Town's picture and a
## name) and the height of the pictures along the top, by table.
const TABLE := Vector2(1041, 486)
const HEADING := 176.0
const TOWN_WIDTH := 54.0
const TOP := {"skills": 36.0, "spells": 92.0}
## A spell's picture is its card's, a skill's the small one: the columns are narrower.
const PICTURE := {"skills": Vector2(32, 32), "spells": Vector2(78, 65)}
const NAME_HEIGHT := 24.0
## The narrowest a column may be, room for its picture and a spell's name; what
## doesn't fit so goes on further pages.
const NARROWEST := {"skills": 33.0, "spells": 80.0}
## The Hero screen's arrows of the backpack, in the corner over the rows' names.
const PAGE_ART := {-1: "ui/chances/left", 1: "ui/chances/right"}
const ARROW := Vector2(22, 46)
const ARROW_GAP := 10.0
const LINE := 30.0
const BUTTON := Vector2(96, 30)
const LEVEL_BUTTON := Vector2(76, 26)
const TEXTS := {
	"skills": "Chance of each new skill at a level-up. Red cross: never offered.",
	"spells": "Chance of each new spell. Red cross: never offered.",
}
## A share this many times an even one is written in gold, below the second in grey.
const OFTEN := 1.5
const SELDOM := 0.5
## How gold a cell is at FULL times an even share or more, and how light the pointed row and column are.
const TINT := 0.34
const FULL := 3.0
const POINTED := 0.09

## "skills" or "spells".
var table := ""
var spell_level := 1
## The row the table is ordered by, or -1.
var ordered_by := -1
## The rows, {id, name, town, town_name}, and the ids of the columns on this page.
var rows: Array[Dictionary] = []
var columns: Array = []
## The page of columns shown, from 0.
var page := 0
## Turns the pages, by direction (-1 or 1); hidden while all fits on one.
var page_buttons: Dictionary[int, HommButton] = {}
var table_buttons: Dictionary[String, HommButton] = {}
var level_buttons: Dictionary[int, HommButton] = {}
var column_spots: Dictionary[String, ChoiceIcon] = {}
var row_spots: Array[ChoiceIcon] = []
var close_button: HommButton

var _town_id := ""
var _window: HommWindow
var _intro := Label.new()
var _board := Control.new()
## The table's size now: all the screen leaves it.
var _extent := TABLE
var _bar := StatusBar.new()
var _slot: StyleBox
## Every column's id, in order.
var _all: Array = []
## By row: column id -> share.
var _shares: Array[Dictionary] = []
var _pointed := Vector2i(-1, -1)
## Over the pictures and names, for the golden frame.
var _frame := Control.new()
## The box of the heading pointed at, or an empty one.
var _heading := Rect2()


func _init(town_id := "", first := "skills") -> void:
	_town_id = town_id
	table = first


## Opens it over a list of skills or spells, at that table; closing it gives the
## focus back to what had it.
static func open_over(list: Control, town_id: String, first: String) -> Control:
	var from := list.get_viewport().gui_get_focus_owner()
	var window := new(town_id, first)
	window.closed.connect(func() -> void:
		list.remove_child(window)
		window.queue_free()
		if is_instance_valid(from):
			from.grab_focus())
	UIKit.open_over(list, window)
	return window


# Lays out the line of words, the table and the buttons under it.
func _ready() -> void:
	var center := UIKit.center_window(self)
	_window = HommWindow.new("Skill Odds by Class")
	center.add_child(_window)
	_slot = _slot_box()
	var top := HBoxContainer.new()
	top.custom_minimum_size.y = LINE
	_intro.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_intro)
	_add_level_buttons(top)
	_window.add_content(top)
	_board.custom_minimum_size = TABLE
	_board.draw.connect(_draw_table)
	_board.gui_input.connect(_on_board_input)
	_board.mouse_exited.connect(_point.bind(Vector2i(-1, -1)))
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frame.draw.connect(_draw_frame)
	_board.add_child(_frame)
	_add_page_buttons()
	_window.add_content(_board)
	_window.add_content(_footer())
	_fit()
	get_viewport().size_changed.connect(_fit)
	show_table(table)
	table_buttons[table].grab_focus()


# Gives the table all the room the screen leaves beside the frame, the title and
# the lines of buttons.
func _fit() -> void:
	var rest := _window.get_combined_minimum_size() - _board.custom_minimum_size
	_extent = (get_viewport_rect().size - rest).floor().max(TABLE)
	_board.custom_minimum_size = _extent
	if not rows.is_empty():
		_fill()


## Shows the "skills" or the "spells" table.
func show_table(which: String) -> void:
	table = which
	ordered_by = -1
	page = 0
	rows = LevelUpChances.classes()
	if table == "spells":
		rows.assign(ContentFilter.towns().map(func(town: Dictionary) -> Dictionary:
			return {"id": town["id"], "name": town["name"], "town": town["id"], "town_name": town["name"]}))
	_window.title = UIText.t("Skill Odds by Class" if table == "skills" else "Spell Odds by Town")
	for id: String in table_buttons:
		_mark(table_buttons[id], id == table)
	for level: int in level_buttons:
		level_buttons[level].visible = table == "spells"
	_fill()


## Shows the spells of a level.
func show_level(level: int) -> void:
	spell_level = level
	page = 0
	_fill()


## Orders the columns by a row, its likeliest first; the same row again puts
## them back.
func order_by(row: int) -> void:
	ordered_by = -1 if row == ordered_by else row
	page = 0
	_fill()


## Turns to the next page of columns (1) or the one before (-1).
func turn(direction: int) -> void:
	page += direction
	_show_page()
	# At the last page its arrow turns off: the other gets the keyboard.
	UIKit.refocus(self, [page_buttons[direction], page_buttons[-direction]])


## How many pages the columns fill at the table's size now.
func page_count() -> int:
	var room := maxi(floori((_extent.x - HEADING) / float(NARROWEST[table])), 1)
	return maxi(ceili(float(_all.size()) / room), 1)


## What a cell says: "9%", "" for never and always, which have a mark.
func cell_text(row: int, column: int) -> String:
	var share: float = _shares[row][columns[column]]
	if share <= 0.0 or is_always(columns[column]):
		return ""
	return "%d%%" % maxi(roundi(share * 100.0), 1)


## Whether a column's spell is offered every time (Town Portal).
func is_always(id: String) -> bool:
	return table == "spells" and SpellData.is_always_offered(SpellData.find(id))


## A cell in words, for the status bar.
func cell_hint(row: int, column: int) -> String:
	var who: String = rows[row]["name"]
	var what := _name(columns[column])
	if is_always(columns[column]):
		return UIText.t("%s: %s is always offered") % [who, what]
	if _shares[row][columns[column]] <= 0.0:
		return UIText.t("%s: never offered %s") % [who, what]
	return "%s: %s %s" % [who, what, cell_text(row, column)]


func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		closed.emit()


# Works out the shares and lays the pictures and the rows' places over the table.
func _fill() -> void:
	for level: int in level_buttons:
		_mark(level_buttons[level], level == spell_level)
	_shares.clear()
	var entries := LevelUpChances.skills() if table == "skills" else LevelUpChances.spells(spell_level)
	_all = entries.map(func(entry: Dictionary) -> String: return entry["id"])
	_all.sort_custom(func(a: String, b: String) -> bool: return _name(a) < _name(b))
	for row in rows:
		_shares.append(LevelUpChances.skill_shares(row["id"], row["town"]) if table == "skills"
				else LevelUpChances.spell_shares(spell_level, row["id"]))
	if ordered_by >= 0:
		var by := _shares[ordered_by]
		_all.sort_custom(func(a: String, b: String) -> bool:
			return by[a] > by[b] if by[a] != by[b] else _name(a) < _name(b))
	_intro.text = UIText.t(TEXTS[table])
	if _all.any(is_always):
		_intro.text += UIText.t(" Check mark: always.")
	_show_page()


# The columns of the page, shared out so every page's are about as wide.
func _show_page() -> void:
	var pages := page_count()
	page = clampi(page, 0, pages - 1)
	var each := ceili(float(_all.size()) / pages)
	columns = _all.slice(page * each, (page + 1) * each)
	for direction: int in page_buttons:
		page_buttons[direction].visible = pages > 1
		page_buttons[direction].set_enabled(page + direction >= 0 and page + direction < pages)
		page_buttons[direction].position = Vector2(HEADING / 2.0 + (ARROW_GAP / 2.0 if direction > 0 else -ARROW_GAP / 2.0 - ARROW.x),
				TOP[table] - ARROW.y - 6.0)
	_place_spots()
	_point(Vector2i(-1, -1))


# The columns' pictures, with a spell's name under it, and the rows' headings to press.
func _place_spots() -> void:
	# By hand: a typed list's find() takes nothing but its own kind.
	var focused := -1
	for i in row_spots.size():
		if row_spots[i].has_focus():
			focused = i
	for child in _board.get_children():
		if child != _frame and child != page_buttons[-1] and child != page_buttons[1]:
			_board.remove_child(child)
			child.queue_free()
	column_spots.clear()
	row_spots.clear()
	for i in columns.size():
		var id: String = columns[i]
		var box := _cell(-1, i)
		var spell := table == "spells"
		var art := "spell/" + id if spell else "skill/%s/small" % id
		if not AssetDB.has_texture(art):
			art = art.trim_suffix("/small")
		var picture: Vector2 = PICTURE[table]
		var spot := ChoiceIcon.new(AssetDB.get_texture(art), picture, _name(id))
		spot.position = Vector2(box.position.x + floorf((box.size.x - picture.x) / 2.0), 1)
		_let_choose(spot)
		InfoPopup.attach(spot, InfoCards.spell_reference.bind(id) if spell else InfoCards.skill.bind(id, 1))
		spot.mouse_entered.connect(point_at.bind(-1, i))
		spot.mouse_exited.connect(_point.bind(Vector2i(-1, -1)))
		_board.add_child(spot)
		column_spots[id] = spot
		if spell:
			_add_words(Rect2(box.position.x, picture.y + 1, box.size.x, NAME_HEIGHT), _two_lines(_name(id)), &"HommSpellLine")
	for i in rows.size():
		var box := _cell(i, -1)
		var spot := ChoiceIcon.new(null, box.size, UIText.t("Order the table by %s") % rows[i]["name"])
		spot.position = box.position
		_let_choose(spot)
		spot.pressed.connect(order_by.bind(i))
		spot.mouse_entered.connect(point_at.bind(i, -1))
		spot.mouse_exited.connect(_point.bind(Vector2i(-1, -1)))
		_board.add_child(spot)
		row_spots.append(spot)
		var words := _add_words(box, rows[i]["name"], &"")
		if i == ordered_by:
			words.add_theme_color_override("font_color", theme.get_color("font_color", "HommHeading"))
	_frame.move_to_front()
	if focused >= 0 and focused < row_spots.size():
		row_spots[focused].grab_focus()


# A spell's name in two lines at its middle space: the columns are narrow.
static func _two_lines(text: String) -> String:
	var words := text.split(" ")
	if words.size() < 2:
		return text
	var half := ceili(words.size() / 2.0)
	return " ".join(words.slice(0, half)) + "\n" + " ".join(words.slice(half))


func _let_choose(spot: ChoiceIcon) -> void:
	spot.focus_entered.connect(spot.set_chosen.bind(true))
	spot.focus_exited.connect(spot.set_chosen.bind(false))


# Words in the middle of a box on the board, which the mouse passes through.
func _add_words(box: Rect2, text: String, variation: StringName) -> Label:
	var words := Label.new()
	words.theme_type_variation = variation
	words.text = text
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board.add_child(words)
	words.position = box.position
	words.size = box.size
	return words


func _name(id: String) -> String:
	return SkillManager.find(id)["name"] if table == "skills" else SpellData.shown_name(SpellData.find(id))


# A cell's box: row -1 is the pictures along the top, column -1 the row's name.
func _cell(row: int, column: int) -> Rect2:
	# Each edge on a whole pixel, the last on the table's own.
	var high: float = (_extent.y - TOP[table]) / rows.size()
	var wide: float = (_extent.x - HEADING) / maxi(columns.size(), 1)
	var box := Rect2(0, 0, HEADING - TOWN_WIDTH, TOP[table])
	if row >= 0:
		box.position.y = TOP[table] + floorf(row * high)
		box.end.y = TOP[table] + floorf((row + 1) * high)
	box.position.x = TOWN_WIDTH
	if column >= 0:
		box.position.x = HEADING + floorf(column * wide)
		box.end.x = HEADING + floorf((column + 1) * wide)
	return box


# The slots, each cell gilded by how likely it is, its number or mark; the
# Towns' pictures.
func _draw_table() -> void:
	_draw_leather(_board, Rect2(0, TOP[table], _extent.x, _extent.y - TOP[table]))
	var font := theme.get_font("font", "Label")
	var font_size := theme.get_font_size("font_size", "Label")
	var plain := theme.get_color("font_color", "Label")
	var gold := theme.get_color("font_color", "HommHeading")
	var bright := theme.get_color("town_focus", "UIKit")
	var grey := theme.get_color("font_disabled_color", "HommButton")
	var never := AssetDB.get_texture(NEVER_ART)
	var always := AssetDB.get_texture(ALWAYS_ART)
	var drawn := _all.filter(func(id: String) -> bool: return not is_always(id)).size()
	for row in rows.size():
		_draw_slot(_cell(row, -1), row == _pointed.y)
		for column in columns.size():
			var box := _cell(row, column)
			_draw_slot(box, row == _pointed.y or column == _pointed.x)
			var share: float = _shares[row][columns[column]]
			var sure := is_always(columns[column])
			if sure or share <= 0.0:
				var mark := always if sure else never
				if mark != null:
					_board.draw_texture(mark, (box.get_center() - mark.get_size() / 2.0).floor())
				continue
			var even := share * drawn
			_board.draw_rect(box.grow(-2), Color(gold, TINT * minf(even / FULL, 1.0)))
			var text := cell_text(row, column)
			var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			var at := box.get_center() + Vector2(-wide, font.get_ascent(font_size) - font.get_descent(font_size)) / 2.0
			_board.draw_string(font, at.round(), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
					bright if even >= OFTEN else grey if even < SELDOM else plain)
	for i in rows.size():
		if i > 0 and rows[i]["town"] == rows[i - 1]["town"]:
			continue
		var box := _town_box(rows[i]["town"])
		box.size.x = TOWN_WIDTH
		_draw_slot(box, false)
		var picture := AssetDB.get_texture(TOWN_ART + rows[i]["town"])
		if picture != null:
			_board.draw_texture(picture, (box.get_center() - picture.get_size() / 2.0).floor())


# The golden frame: round the heading pointed at, or else the row the table is
# ordered by, or else this Town's rows.
func _draw_frame() -> void:
	var box := framed()
	if box.has_area():
		_frame.draw_rect(box, theme.get_color("town_focus", "UIKit"), false, 2.0)


## The box the golden frame is round now; empty with none.
func framed() -> Rect2:
	if _heading.has_area():
		return _heading
	return _row_box(ordered_by) if ordered_by >= 0 else _town_box(_town_id).grow(-1)


# A row from its name to its last cell.
func _row_box(row: int) -> Rect2:
	return _cell(row, -1).merge(_cell(row, columns.size() - 1)).grow(-1)


# All of a Town's rows, its picture included; empty for a Town not in the table.
func _town_box(town_id: String) -> Rect2:
	var box := Rect2()
	for i in rows.size():
		if rows[i]["town"] == town_id:
			var row := _cell(i, -1).merge(_cell(i, columns.size() - 1))
			row.position.x = 0
			row.end.x = _cell(i, columns.size() - 1).end.x
			box = box.merge(row) if box.has_area() else row
	return box


## Frames a whole row (column -1), column (row -1), or with neither nothing.
func point_at(row: int, column: int) -> void:
	_point(Vector2i(-1, -1))
	if row >= 0:
		_heading = _row_box(row)
	elif column >= 0:
		# Outside the pictures, which fill the narrow columns.
		_heading = _cell(-1, column).merge(_cell(rows.size() - 1, column)).grow(1)
	_frame.queue_redraw()


## Frames all of a Town's rows, and names it.
func point_at_town(town_id: String) -> void:
	_point(Vector2i(-1, -1))
	_heading = _town_box(town_id).grow(-1)
	for row in rows:
		if row["town"] == town_id:
			_bar.show_hint(row["town_name"], self)
	_frame.queue_redraw()


# A cell's sunken box, lighter when pointed at.
func _draw_slot(box: Rect2, pointed: bool) -> void:
	_board.draw_style_box(_slot, box)
	if pointed:
		_board.draw_rect(box.grow(-1), Color(1, 1, 1, POINTED))


# The windows' leather, darkened, over a part of a control: each pixel where the
# window's own has it, whose frame starts with the leather's first.
func _draw_leather(on: Control, box: Rect2) -> void:
	if not _has_leather():
		return
	var leather := AssetDB.get_texture(LEATHER)
	var tile := leather.get_size()
	var from := (on.global_position - _window.global_position).round()
	var end := box.end
	var y := box.position.y
	while y < end.y:
		var high := minf(tile.y - fposmod(from.y + y, tile.y), end.y - y)
		var x := box.position.x
		while x < end.x:
			var at := Vector2(x, y)
			var part := Vector2(minf(tile.x - fposmod(from.x + x, tile.x), end.x - x), high)
			on.draw_texture_rect_region(leather, Rect2(at, part), Rect2((from + at).posmodv(tile), part), SHADE)
			x += part.x
		y += high


func _has_leather() -> bool:
	return AssetDB.has_texture(SLOT_ART) and AssetDB.has_texture(LEATHER)


# The slot's thin edge alone; without the art a plain dark box.
func _slot_box() -> StyleBox:
	if not _has_leather():
		var plain := StyleBoxFlat.new()
		plain.bg_color = Color(0, 0, 0, 0.35)
		plain.border_color = theme.get_color("graph_axis", "UIKit")
		plain.set_border_width_all(1)
		return plain
	var box := StyleBoxTexture.new()
	box.texture = AssetDB.get_texture(SLOT_ART)
	box.set_texture_margin_all(SLOT_EDGE)
	box.draw_center = false
	box.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	box.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	return box


# The cell under the mouse is told in the status bar, its row and column lit;
# a heading under it is framed with all that is its own.
func _on_board_input(event: InputEvent) -> void:
	if event is not InputEventMouseMotion:
		return
	for row in rows.size():
		for column in columns.size():
			if _cell(row, column).has_point(event.position):
				_point(Vector2i(column, row))
				return
		if event.position.x < TOWN_WIDTH and _town_box(rows[row]["town"]).has_point(event.position):
			point_at_town(rows[row]["town"])
			return
	# A spell's name under its picture belongs to the column too.
	for column in columns.size():
		if _cell(-1, column).has_point(event.position):
			point_at(-1, column)
			return
	_point(Vector2i(-1, -1))


# Points at a cell (column, row), or at none with -1: its hint shows in the bar.
func _point(cell: Vector2i) -> void:
	if cell.x >= 0:
		_bar.show_hint(cell_hint(cell.y, cell.x), self)
	else:
		_bar.clear_hint(self)
	_pointed = cell
	_heading = Rect2()
	_board.queue_redraw()
	_frame.queue_redraw()


# The arrows that turn the pages.
func _add_page_buttons() -> void:
	for direction: int in PAGE_ART:
		var hint := UIText.t("The next columns") if direction > 0 else UIText.t("The columns before")
		var button: HommButton
		if AssetDB.has_texture(PAGE_ART[direction] + "_normal"):
			button = HommImageButton.new(PAGE_ART[direction], hint)
		else:
			button = _small_button(">" if direction > 0 else "<", hint, ARROW)
		button.pressed.connect(turn.bind(direction))
		_board.add_child(button)
		page_buttons[direction] = button


# One button for each spell level, right of the words.
func _add_level_buttons(holder: Control) -> void:
	var levels := LevelUpChances.spell_levels()
	for i in levels.size():
		var button := _small_button("Level %d" % levels[i], UIText.t("Spells of level %d") % levels[i], LEVEL_BUTTON)
		button.pressed.connect(show_level.bind(levels[i]))
		holder.add_child(button)
		level_buttons[levels[i]] = button


# The two tables' buttons, the status bar and the check mark, in one row.
func _footer() -> Control:
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", UIKit.size("separation"))
	for entry: Array in [["skills", "Skills", "Skill odds by class"], ["spells", "Spells", "Spell odds by Town"]]:
		var button := _small_button(entry[1], UIText.t(entry[2]), BUTTON)
		button.pressed.connect(show_table.bind(entry[0]))
		footer.add_child(button)
		table_buttons[entry[0]] = button
	_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bar.add_theme_stylebox_override("panel", _slot)
	# Under the edge and the words, which the bar draws itself.
	var leather := Control.new()
	leather.show_behind_parent = true
	leather.mouse_filter = Control.MOUSE_FILTER_IGNORE
	leather.draw.connect(func() -> void: _draw_leather(leather, Rect2(Vector2.ZERO, leather.size)))
	_bar.add_child(leather)
	footer.add_child(_bar)
	if AssetDB.has_texture("ui/ok_normal"):
		close_button = HommImageButton.new("ui/ok", UIText.t("Close the odds"))
	else:
		close_button = _small_button("OK", UIText.t("Close the odds"), BUTTON)
	close_button.pressed.connect(func() -> void: closed.emit())
	footer.add_child(close_button)
	return footer


# A button of the size asked for, not the usual one.
func _small_button(text: String, hint: String, extent: Vector2) -> HommButton:
	var button := HommButton.new(text, hint)
	button.custom_minimum_size = extent
	return button


# The button of what is shown now has gold words.
func _mark(button: HommButton, on: bool) -> void:
	if on:
		button.add_theme_color_override("font_color", theme.get_color("font_color", "HommHeading"))
	else:
		button.remove_theme_color_override("font_color")
