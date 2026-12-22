extends Control
## HoMM3's spell book: the Hero's spells on the open pages, with the school
## bookmarks down the side. Point at a spell for its description; hold "info"
## for the whole of it. The page corners turn to the rest. Set it up before
## adding it. The spell browser is this book with every spell in it.

signal closed

const ART := "ui/spell_book"
const SIZE := Vector2(620, 595)
## The bookmarks from top to bottom, with how far down each one is.
const SCHOOLS := {"air": 0.0, "earth": 57.0, "fire": 116.0, "water": 176.0, "all": 236.0}
const TABS_AT := Vector2(524, 88)
const TAB := Rect2(549, 94, 45, 35)
const BANNER_AT := Vector2(117, 74)
## Six places on each page, two across.
const PAGES: Array[float] = [117, 336]
const SPELLS_TOP := 90.0
const SPELL_STEP := Vector2(85, 97)
## A spell's place: its picture at full size, with three lines of words under it.
const SPELL := Vector2(78, 97)
## How far under the picture's top a spell's frame starts, so it holds the last
## line of words, which ends below SPELL.
const SPELL_FRAME_DROP := 4.0
const ICON := Vector2(78, 65)
## How far down the middle of each line under the picture is, as in the original.
const LINES: Array[float] = [70, 82, 94]
const LINE_HEIGHT := 12.0
## The words for spell levels 1 to 5, as the original writes them.
const SPELL_LEVELS: Array[String] = ["1st", "2nd", "3rd", "4th", "5th"]
const PER_PAGE := 6
const CORNER_LEFT := Rect2(97, 77, 34, 31)
const CORNER_RIGHT := Rect2(487, 72, 34, 31)
const CLOSE := Rect2(479, 405, 36, 56)
const MANA := Rect2(404, 416, 64, 20)
## The whole flag the Spell Points are written on.
const MANA_FLAG := Rect2(417, 405, 36, 44)
const STATUS := Rect2(8, 570, 604, 18)
## HoMM3's own turning pages (its page-turn videos), by the way turned, and
## where they lie on the book.
const TURN_ART := {-1: "ui/spell_book/turn_left", 1: "ui/spell_book/turn_right"}
const TURN_AT := Vector2(13, 14)

## The bookmark chosen; "all" shows every spell.
var school := "all"
## The pair of pages open, from 0.
var spread := 0
var spell_spots: Array[ChoiceIcon] = []
var school_spots: Dictionary[String, ChoiceIcon] = {}
var close_button: ChoiceIcon
var previous_corner: ChoiceIcon
var next_corner: ChoiceIcon

var _hero: Hero
var _window: ArtWindow
## What changes with the bookmark.
var _pages: Control
var _tabs: TextureRect
var _status: StatusBar
## The turning pages while they play, over everything on the book.
var _turning: TextureRect
var _turn_frames: SpriteFrames
var _turn_frame := 0.0


## Whose book it is.
func setup(hero: Hero) -> void:
	_hero = hero


# Lays out the book: bookmarks, page corners, mana, close and the spells.
func _ready() -> void:
	var center := UIKit.center_window(self)
	_window = ArtWindow.new(ART, SIZE)
	center.add_child(_window)
	_tabs = TextureRect.new()
	_tabs.position = TABS_AT
	_tabs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_window.add_child(_tabs)
	for id: String in SCHOOLS:
		var rect := Rect2(TAB.position + Vector2(0, SCHOOLS[id]), TAB.size)
		var title := UIText.t("All spells") if id == "all" else id.capitalize() + " Magic"
		school_spots[id] = _window.hotspot(rect, title, select.bind(id))
		if not AssetDB.has_texture(ART + "/tab_" + id):
			_window.label(rect, id.capitalize())
	previous_corner = _corner("page_left", "<", CORNER_LEFT, UIText.t("Turn back"), -1)
	next_corner = _corner("page_right", ">", CORNER_RIGHT, UIText.t("Turn the page"), 1)
	_add_footer()
	close_button = _window.hotspot(CLOSE, UIText.t("Close the book"), func() -> void: closed.emit())
	if not AssetDB.has_texture(ART):
		_window.label(CLOSE, "OK")
	_status = _window.status_bar(STATUS)
	select("all")
	close_button.grab_focus()
	if not spell_spots.is_empty():
		spell_spots[0].grab_focus()


## Shows the spells of one school, from the first pages.
func select(id: String) -> void:
	school = id
	spread = 0
	_tabs.texture = AssetDB.get_texture(ART + "/tab_" + id) if AssetDB.has_texture(ART + "/tab_" + id) else null
	_show_pages()


## direction is -1 or 1. Stops at the first and last pages.
func turn(direction: int) -> void:
	var to := clampi(spread + direction, 0, spread_count() - 1)
	if to == spread:
		return
	spread = to
	_show_pages()
	_play_turn(direction)


## Whether the pages are turning now.
func is_turning() -> bool:
	return _turning != null


# The new pages are already there under the turning ones.
func _play_turn(direction: int) -> void:
	_end_turn()
	var frames := AssetDB.get_frames(TURN_ART[direction])
	if frames.get_frame_count("idle") < 2:
		return
	_turn_frames = frames
	_turn_frame = 0.0
	_turning = TextureRect.new()
	_turning.position = TURN_AT
	_turning.texture = frames.get_frame_texture("idle", 0)
	_turning.mouse_filter = Control.MOUSE_FILTER_STOP
	_window.add_child(_turning)


# Takes the turning pages away.
func _end_turn() -> void:
	if _turning != null:
		_turning.queue_free()
	_turning = null
	_turn_frames = null


# Plays the turning pages at their own speed.
func _process(delta: float) -> void:
	if _turning == null:
		return
	_turn_frame += delta * _turn_frames.get_animation_speed("idle")
	if _turn_frame >= _turn_frames.get_frame_count("idle"):
		_end_turn()
	else:
		_turning.texture = _turn_frames.get_frame_texture("idle", int(_turn_frame))


## How many pairs of pages the chosen school fills.
func spread_count() -> int:
	return maxi(ceili(float(_shown().size() + _taken_places()) / (PER_PAGE * PAGES.size())), 1)


# The school's picture takes the first row of the first left page.
func _taken_places() -> int:
	return 2 if AssetDB.has_texture(ART + "/school_" + school) else 0


# The spells under the bookmark chosen; those of every school show under all.
func _shown() -> Array:
	return _spell_ids().filter(func(spell_id: String) -> bool:
		var of: String = SpellData.find(spell_id)["school"]
		return school == "all" or of == school or of == "all")


# Writes the open pages afresh: the school's picture, its spells, the corners.
func _show_pages() -> void:
	if _pages != null:
		_window.remove_child(_pages)
		_pages.queue_free()
	spell_spots = []
	_pages = ArtWindow.new("", SIZE)
	_pages.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_window.add_child(_pages)
	if spread == 0 and _taken_places() > 0:
		(_pages as ArtWindow).picture(ART + "/school_" + school, BANNER_AT)

	var shown := _shown()
	var places := PER_PAGE * PAGES.size()
	# Which spell would be in the first place of these pages.
	var first := spread * places - _taken_places()
	for i in range(maxi(first, 0), mini(shown.size(), first + places)):
		_add_spell(shown[i], i - first)
	if shown.is_empty():
		_ink(Rect2(PAGES[1], SPELLS_TOP, 170, 40), UIText.t("No spells of this school."))
	previous_corner.visible = spread > 0
	next_corner.visible = spread < spread_count() - 1
	_keep_focus()


# What had the keyboard went with the old pages (a spell, or the corner at the
# last pages): the first spell takes it, and the status bar tells of it.
func _keep_focus() -> void:
	if get_viewport().gui_get_focus_owner() == null and not spell_spots.is_empty():
		spell_spots[0].grab_focus()


## The spells in the book, in the order they are written.
func _spell_ids() -> Array:
	return _hero.spellbook.ids()


## By the bookmarks, under the right page.
func _add_footer() -> void:
	var rate := _hero.spellbook.mana_per_second()
	_window.label(MANA, "%.1f/s" % rate)
	# For the mouse only: there is nothing to press.
	var spot := _window.hotspot(MANA_FLAG, UIText.t("Spell Points: %.1f / second") % rate, func() -> void: pass)
	spot.focus_mode = Control.FOCUS_NONE
	InfoPopup.attach(spot, InfoCards.spell_points.bind(_hero))


# Escape, pause or the book's own key closes it.
func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause") \
			or event.is_action_pressed("spell_book"):
		get_viewport().set_input_as_handled()
		closed.emit()
	elif event.is_action_pressed("hero_screen"):
		# The book is on top; the Hero screen under it stays.
		get_viewport().set_input_as_handled()


# A spell's picture and words in its place on the pages, with its card.
func _add_spell(id: String, place: int) -> void:
	var on_page := place % PER_PAGE
	var at := Vector2(PAGES[place / PER_PAGE] + (on_page % 2) * SPELL_STEP.x,
			SPELLS_TOP + (on_page / 2) * SPELL_STEP.y)
	var icon := TextureRect.new()
	icon.texture = AssetDB.get_texture("spell/" + id)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.position = at
	icon.size = ICON
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pages.add_child(icon)
	_add_words(id, at)
	var spot := (_pages as ArtWindow).hotspot(Rect2(at + Vector2(0.0, SPELL_FRAME_DROP), SPELL), _hint(id), func() -> void: pass)
	InfoPopup.attach(spot, _card.bind(id))
	spell_spots.append(spot)
	_decorate(id, icon, spot)


# The name in yellow, then the two lines of the caption in white, each centred
# under the picture in the game's tiny font.
func _add_words(id: String, at: Vector2) -> void:
	var lines: Array = [_fit_name(SpellData.find(id)["name"])]
	lines.append_array(_caption(id).split("\n"))
	for i in mini(lines.size(), LINES.size()):
		var line := Label.new()
		line.text = lines[i]
		line.theme_type_variation = &"HommSpellName" if i == 0 else &"HommSpellLine"
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		line.clip_text = false
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# Wider than the picture, so a long name can spill into the gap between spells.
		line.position = at + Vector2((SPELL.x - SPELL_STEP.x) / 2.0, LINES[i] - LINE_HEIGHT / 2.0)
		line.size = Vector2(SPELL_STEP.x, LINE_HEIGHT)
		_pages.add_child(line)


## A name too wide for its place is shortened the way the original shortens
## "Prot. from Water", so it doesn't run into the next spell's name.
func _fit_name(name: String) -> String:
	var font := theme.get_font("font", &"HommSpellName")
	var fits := func(text: String) -> bool:
		return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1,
				theme.get_font_size("font_size", &"HommSpellName")).x <= SPELL.x
	if fits.call(name) or not name.begins_with("Protection "):
		return name
	return name.replace("Protection ", "Prot. ")


## The two lines under a spell's name, split by a newline.
func _caption(id: String) -> String:
	var spell := _hero.spellbook.get_spell(id)
	if SpellData.is_name_only(spell.data):
		return ""
	return UIText.t("%s/%s\nSpell Points: %d") % [level_words(id), LevelUpPool.LEVEL_NAMES[spell.shown_level() - 1],
			roundi(spell.mana_cost())]


## "1st lev" and so on, for the spell's level in HoMM3.
static func level_words(id: String) -> String:
	var level := clampi(int(SpellData.find(id).get("spell_level", 1)), 1, SPELL_LEVELS.size())
	return SPELL_LEVELS[level - 1] + " lev"


## What the status bar says about a spell: what it does at the Hero's level,
## as its right-click card says.
func _hint(id: String) -> String:
	var data := SpellData.find(id)
	if SpellData.is_name_only(data):
		return SpellData.shown_name(data)
	var levels: Array = SpellData.level_texts(data)
	var level := _hero.spellbook.get_spell(id).shown_level()
	return "%s: %s" % [data["name"], levels[level - 1] if levels.size() >= level else SpellData.side(data)["description"]]


## The right-click window about a spell.
func _card(id: String) -> Control:
	return InfoCards.spell(id, _hero.spellbook.get_spell(id).level, _hero)


## For a book that does more with a spell's picture and place.
func _decorate(_id: String, _icon: TextureRect, _spot: ChoiceIcon) -> void:
	pass


# A page corner that turns the pages; an arrow without the art.
func _corner(art: String, text: String, rect: Rect2, hint: String, direction: int) -> ChoiceIcon:
	var id := ART + "/" + art
	var spot := _window.hotspot(rect, hint, turn.bind(direction), id)
	if not AssetDB.has_texture(id):
		var mark := Label.new()
		mark.text = text
		mark.theme_type_variation = &"HommBookInk"
		mark.position = rect.size / 3.0
		spot.add_child(mark)
	return spot


# Writing on the parchment.
func _ink(rect: Rect2, text: String) -> void:
	var line := (_pages as ArtWindow).label(rect, text, &"HommBookInk")
	line.clip_text = false
