extends Control
## Every secondary skill in a grid, with the chosen one's three levels below,
## opened from the options. Skills that don't work yet are faded. Right-click a
## skill for its Basic card, or a level below for that level's. What a skill
## does at Ultimate stays hidden until the player has had it there in a run.

signal closed

const CHANCES := preload("res://ui/chances_window.gd")
const COLUMNS := 7
## How much of a faded skill's picture shows.
const FADED := 0.4
const ODDS := Vector2(120, 30)

## The skill shown below the grid.
var chosen := ""
var skill_spots: Dictionary[String, ChoiceIcon] = {}
var close_button: HommButton
## Opens the table of each class's odds (chances_window.gd).
var odds_button: HommButton
## The Town whose rows that table frames, or "".
var town_id := ""

var _name := Label.new()
var _status := Label.new()
## One for each level: its picture and what it does.
var _icons: Array[TextureRect] = []
var _texts: Array[Label] = []


# Builds the grid, the detail rows and Close, and starts on the first skill.
func _ready() -> void:
	var center := UIKit.center_window(self)
	var window := HommWindow.new(UIText.t("Secondary Skills"))
	center.add_child(window)
	window.add_content(_grid())
	window.add_content(HSeparator.new())
	_build_detail(window)
	_build_close(window)
	_fix_row_heights()
	var first: String = SkillManager.all()[0]["id"]
	select(first)
	skill_spots[first].grab_focus()


## Shows one skill's levels.
func select(id: String) -> void:
	if skill_spots.has(chosen):
		skill_spots[chosen].set_chosen(false)
	chosen = id
	skill_spots[id].set_chosen(true)
	var data := SkillManager.find(id)
	_name.text = data["name"]
	# A space keeps the line, so the window doesn't change height.
	_status.text = " " if data["status"] == "enabled" else UIText.t("Not in the game yet: it does nothing for now.")
	for i in _icons.size():
		# A skill without that level (Wisdom has no Ultimate one) leaves its row empty.
		var has := i < int(data["max_level"])
		_icons[i].texture = AssetDB.get_texture("skill/" + id + LevelUpPool.SKILL_ICON_SUFFIXES[i]) if has else null
		# Even lines, so none ends in a word or two alone.
		_texts[i].text = UIKit.balanced(_level_line(data, i), _text_width()) if has else ""


# A skill with two rules has them on one line here, or the window gets too tall;
# a line that ends in a colon runs on into the next.
static func _level_line(data: Dictionary, index: int) -> String:
	if InfoCards.ultimate_hidden("skills", data["id"], index + 1):
		return "%s: %s" % [LevelUpPool.LEVEL_NAMES[index], UIText.t(InfoCards.ULTIMATE_UNSEEN)]
	return "%s: %s" % [LevelUpPool.LEVEL_NAMES[index], SkillManager.level_text(data, index + 1).replace(":\n", ": ").replace("\n", ". ")]


# A level's right-click card; an Ultimate level not yet had in a run says only that.
func _level_card(level: int) -> Control:
	if not InfoCards.ultimate_hidden("skills", chosen, level):
		return InfoCards.skill(chosen, level)
	var data := SkillManager.find(chosen)
	return InfoCards.card("%s %s" % [LevelUpPool.LEVEL_NAMES[level - 1], data["name"]],
			AssetDB.get_texture("skill/" + chosen + LevelUpPool.SKILL_ICON_SUFFIXES[level - 1]),
			[UIText.t(InfoCards.ULTIMATE_UNSEEN)])


## How many levels the browser shows: Ultimate's only once Ultimate Skills are
## unlocked. Before, there is no row for it at all.
static func levels_shown() -> int:
	return Ultimate.top_level(LevelUpPool.LEVEL_NAMES.size(), "skills")


# How wide a level's text is, beside its picture.
static func _text_width() -> float:
	return float(UIKit.size("skill_browser_width") - UIKit.size("browser_row") - UIKit.size("separation"))


# Every row is as tall as the longest text any skill has at any level, so the
# rows stand evenly apart and the window keeps one size whichever skill is read.
func _fix_row_heights() -> void:
	var width := _text_width()
	var tallest := float(UIKit.size("browser_row"))
	for i in _texts.size():
		var font := _texts[i].get_theme_font("font")
		var font_size := _texts[i].get_theme_font_size("font_size")
		for data: Dictionary in SkillManager.all():
			if i < int(data["max_level"]):
				tallest = maxf(tallest, font.get_multiline_string_size(UIKit.balanced(_level_line(data, i), width),
						HORIZONTAL_ALIGNMENT_LEFT, width, font_size).y)
	for text: Control in _texts:
		text.custom_minimum_size.y = ceilf(tallest)


func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		closed.emit()


# Every skill's picture in a grid, the ones not working faded.
func _grid() -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	for data: Dictionary in SkillManager.all():
		var id: String = data["id"]
		var spot := ChoiceIcon.new(AssetDB.get_texture("skill/" + id),
				Vector2.ONE * UIKit.size("browser_icon"), data["name"])
		if data["status"] != "enabled":
			# The picture only, so the frame around the chosen one stays bright.
			(spot.get_child(0) as CanvasItem).modulate.a = FADED
		spot.pressed.connect(select.bind(id))
		spot.focus_entered.connect(select.bind(id))
		InfoPopup.attach(spot, InfoCards.skill.bind(id, 1))
		grid.add_child(spot)
		skill_spots[id] = spot
	return grid


# The chosen skill's name and state, then a row for each level shown.
func _build_detail(window: HommWindow) -> void:
	_name.theme_type_variation = &"HommTitle"
	_status.theme_type_variation = &"HommHeading"
	for line: Label in [_name, _status]:
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		line.clip_text = true
		line.custom_minimum_size.x = UIKit.size("skill_browser_width")
		window.add_content(line)
	for i in levels_shown():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", UIKit.size("separation"))
		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2.ONE * UIKit.size("browser_row")
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(icon)
		InfoPopup.attach(icon, _level_card.bind(i + 1))
		var text := Label.new()
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		window.add_content(row)
		_icons.append(icon)
		_texts.append(text)


# The skills' odds, then the game's check mark, or a plain button without the art.
func _build_close(window: HommWindow) -> void:
	if AssetDB.has_texture("ui/ok_normal"):
		close_button = HommImageButton.new("ui/ok", "Close")
	else:
		close_button = HommButton.new("OK", "Close")
	close_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close_button.pressed.connect(func() -> void: closed.emit())
	odds_button = HommButton.new("Skill Odds", UIText.t("How often each class is offered each skill"))
	odds_button.custom_minimum_size = ODDS
	odds_button.pressed.connect(func() -> void: CHANCES.open_over(self, town_id, "skills"))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", UIKit.size("separation") * 2)
	row.add_child(odds_button)
	row.add_child(close_button)
	window.add_content(row)
