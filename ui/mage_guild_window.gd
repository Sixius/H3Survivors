extends ArtWindow
## HoMM3's Mage Guild screen, opened from a built guild in the Town screen. Where
## the game lays out each guild level's spells it shows that tier's research for
## this Town's Heroes (MageGuild, data/mage_guild.json): an open scroll with the
## research's picture, or a rolled one while the guild is below that level.
## Picking a scroll tells what it does and, if it can be bought, asks to buy it.
## Right-click one for its card.

signal closed

const BUILD := preload("res://ui/build_window.gd")
const SIZE := Vector2(800, 600)
const BACKGROUND := "ui/mage_guild/bg"
## The Town seen through the guild's window, at its place on the picture.
const VIEW := "town/%s/guild_view"
## Its places are in data/window_layouts.json (WindowLayout), window "mage_guild".
const LAYOUT := "mage_guild"

static var VIEW_AT: Vector2:
	get: return WindowLayout.point(LAYOUT, "view_at")
const OPEN_SCROLL := "ui/mage_guild/scroll"
const ROLLED_SCROLL := "ui/mage_guild/scroll_rolled"
static var SCROLL: Vector2:
	get: return WindowLayout.size(LAYOUT, "scroll")
## Where the picture has each guild level's spells (VCMI's spots for the game's
## screen): the shelf along the bottom, the niches on the left, the bookcase.
## The bottom shelf's stand 8 higher than the game's 445, clear of its rail.
const SLOTS := {
	1: [Vector2(222, 437), Vector2(312, 437), Vector2(402, 437), Vector2(520, 437), Vector2(610, 437), Vector2(700, 437)],
	2: [Vector2(48, 53), Vector2(48, 147), Vector2(48, 241), Vector2(48, 335), Vector2(48, 429)],
	3: [Vector2(570, 82), Vector2(672, 82), Vector2(570, 157), Vector2(672, 157)],
}
## The research's picture on its scroll, and its name under it.
static var ICON: Rect2:
	get: return WindowLayout.rect(LAYOUT, "icon")
static var NAME: Rect2:
	get: return WindowLayout.rect(LAYOUT, "name")
## A stretch of the picture's dark status strip, laid under each name as a plate
## so it reads on the stone and the wood.
const PLATE := Rect2(120, 557, 91, 15)
static var MARK_AT: Vector2:
	get: return WindowLayout.point(LAYOUT, "mark_at")
## Before a primary skill's id in _marks, to keep it apart from a research's.
const UPGRADE_MARK := "upgrade:"
## By status, as the Town Hall marks its buildings; what can be paid for has the
## Gold picture, what can't the game's crossed-out Gold.
const MARKS := {"researched": "ui/town/mark_built", "available": "ui/resource_small/gold",
		"unaffordable": "ui/town/mark_unaffordable", "locked": "ui/town/mark_locked"}
static var RESOURCE_BAR: Vector2:
	get: return WindowLayout.point(LAYOUT, "resource_bar")
static var STATUS: Rect2:
	get: return WindowLayout.rect(LAYOUT, "status")
static var EXIT: Rect2:
	get: return WindowLayout.rect(LAYOUT, "exit")
## Ultimate Upgrades (docs/ULTIMATE-PLAN.md): the four primary skills two by two
## in the bookcase's four places, top right: each skill's own picture straight
## on the shelf, with no scroll under it, and the points the Town has bought in
## its name. The level 3 scrolls never lie there: three are
## in the niches beside the level 2 scrolls and one under those scrolls, so the
## bookcase holds only its books until Ultimate Upgrades are unlocked and no
## rolled scroll there hints at them.
## Growth, the fifth, stands on the bottom shelf, under Attack and Power.
const UPGRADE_SPOTS := {"attack": Vector2(570, 82), "defense": Vector2(672, 82),
		"spell_power": Vector2(570, 157), "knowledge": Vector2(672, 157), "growth": Vector2(570, 296)}
const TIER_3_BELOW: Array[Vector2] = [Vector2(187, 33), Vector2(187, 138), Vector2(187, 243), Vector2(48, 429)]
const UPGRADE_ART := "ui/primary/"
## Growth's picture: the Town's own icon, by Town id.
const GROWTH_ART := "ui/lobby/town/"
const GROWTH_TEXT := "+%d%% weekly growth for every creature of this Town at the start of each run, for good. It can be bought again and again; each point costs more than the last."
## As the hero screen writes them: the art's plate only has room for "Power".
const UPGRADE_NAMES := {"attack": "Attack", "defense": "Defense", "spell_power": "Power", "knowledge": "Knowledge"}
## The mana this Town's Mage Guild gives its Heroes each second of a run now:
## in the bottom shelf's first free place, straight on the shelf, with
## a blue globe (the Orb of Driving Rain's picture) and the amount under it as a research has
## its name (the line over the arch wasn't clear enough).
static var MANA_SPOT: Vector2:
	get: return WindowLayout.point(LAYOUT, "mana_spot")
const MANA_ART := "artifact/orb_of_driving_rain"

const SPELL_BROWSER := preload("res://ui/spell_browser.gd")
const SKILL_BROWSER := preload("res://ui/skill_browser.gd")
## The lists of every spell and every secondary skill, their pictures at the
## right end of the bottom shelf, after the mana: [id, name,
## art, hint, the list's script, where].
const LISTS := [
	["spells", "Spells", "artifact/spell_book", "Every spell", SPELL_BROWSER, Vector2(610, 437)],
	["skills", "Skills", "skill/learning", "Every secondary skill", SKILL_BROWSER, Vector2(700, 437)],
]
const CHANCES := preload("res://ui/chances_window.gd")
## The tables of odds are the closed tome with the red ribbon that the picture
## has on the desk: where it is, and its name on the desk's edge under it.
const TOME := Rect2(379, 344, 72, 78)
const TOME_NAME := Rect2(359, 405, 111, 15)
## The line round the tome and its ribbon, down to the name; in the gold of the
## Town picture's outlines, lit while pointed at or focused.
const TOME_LINE: PackedVector2Array = [Vector2(393.5, 405), Vector2(393.5, 394.5), Vector2(395.5, 388.5),
		Vector2(383.5, 387.5), Vector2(383.5, 353.5), Vector2(391.5, 347.5), Vector2(440.5, 347.5),
		Vector2(444.5, 351.5), Vector2(444.5, 380.5), Vector2(435.5, 389.5), Vector2(407.5, 388.5),
		Vector2(405.5, 394.5), Vector2(405.5, 405)]
const TOME_GOLD := Color("d2b46e")
## What the skills' list shows if its own picture is missing.
const LIST_ART_ELSE := "ui/primary/knowledge"

## By research id, for tests.
var research_buttons: Dictionary[String, ChoiceIcon] = {}
var exit_button: HommButton
## The guild's mana under its scroll; null without any.
var mana_label: Label
## The mana scroll: its hint and card tell it in full. Null without any mana.
var mana_button: ChoiceIcon
## What opens the lists, by id ("spells", "skills", and "chances", the tome).
var list_buttons: Dictionary[String, ChoiceIcon] = {}
## The list open over the window, or null.
var browser: Control
## Open while telling of a research or asking to buy it: a building's window
## (build_window.gd) for a research, a HommDialog for an Upgrade or the mana.
var question: Control
## Ultimate Upgrades, by primary skill; empty until they are unlocked.
var upgrade_buttons: Dictionary[String, ChoiceIcon] = {}

var _town_id := ""
var _scrolls: Dictionary[String, TextureRect] = {}
var _icons: Dictionary[String, TextureRect] = {}
var _marks: Dictionary[String, TextureRect] = {}
## Each research's name and the plate under it, hidden while its scroll is rolled.
var _names: Dictionary[String, Array] = {}
var _bar: ResourceDateBar
var _upgrade_points: Dictionary[String, Label] = {}


# Lays out the view, the mana, each tier's scrolls, the lists, the Ultimate
# Upgrades once unlocked, the resource bar and OK.
func _init(town_id := "") -> void:
	super(BACKGROUND, SIZE)
	_town_id = town_id
	picture(VIEW % town_id, VIEW_AT)
	var mana := TownRules.standing_total(town_id, "mana_regen")
	if mana > 0.0:
		_add_mana(mana)
	for tier: int in MageGuild.tiers():
		var spots: Array = SLOTS.get(tier, [])
		if tier == 3:
			spots = TIER_3_BELOW
		# One with a spot of its own lies there; the rest take the tier's places.
		var placed := 0
		for entry: Dictionary in MageGuild.of_tier(tier):
			if entry.has("spot"):
				_add_research(entry, Vector2(entry["spot"][0], entry["spot"][1]))
			elif placed < spots.size():
				_add_research(entry, spots[placed])
				placed += 1
	for entry: Array in LISTS:
		_add_list(entry)
	_add_tome()
	if UltimateUpgrades.is_open(town_id):
		for skill: String in UPGRADE_SPOTS:
			_add_upgrade(skill, UPGRADE_SPOTS[skill])
	_bar = ResourceDateBar.new(ResourceDateBar.Style.NARROW)
	_bar.position = RESOURCE_BAR
	add_child(_bar)
	status_bar(STATUS)
	exit_button = image_button("ui/exit", "OK", EXIT, UIText.t("Return to the Town"))
	exit_button.pressed.connect(func() -> void: closed.emit())
	_update()


## Tells what a research does, in the window a building has: its picture, text, state and cost in the resources' pictures;
## one that can be bought is bought with Buy. Returns the window, which is also
## `question`.
func pick(research_id: String) -> Control:
	var entry := MageGuild.find(research_id)
	if entry.is_empty() or question != null:
		return null
	var status := MageGuild.status(_town_id, research_id)
	# Bought at once while quick_buy (Ctrl) is held, without the window.
	if status == "available" and Input.is_action_pressed("quick_buy") and research(research_id):
		return null
	var window: Control
	if is_rolled(research_id):
		# What a rolled scroll holds isn't told: only what opens it.
		window = BUILD.research(MageGuild.text("rolled_name"), null, "", window_state(research_id), {}, status)
	else:
		window = BUILD.research(entry["name"], _icons[research_id].texture, entry["text"],
				window_state(research_id), MageGuild.cost(research_id), status)
	question = window
	if status == "available":
		window.confirmed.connect(research.bind(research_id))
	window.tree_exited.connect(func() -> void: question = null)
	add_child(window)
	return window


## Buys a research for the Town. False unless it was available.
func research(research_id: String) -> bool:
	if not MageGuild.research(_town_id, research_id):
		return false
	AudioDB.play_sfx("sfx/build")
	_update()
	return true


## Tells what the next point of a primary skill costs for this Town; one that
## can be paid is bought on OK. Returns the window asking (also `question`).
func pick_upgrade(skill: String) -> HommDialog:
	if question != null or not UPGRADE_SPOTS.has(skill):
		return null
	var status := UltimateUpgrades.status(_town_id, skill)
	if status == "available" and Input.is_action_pressed("quick_buy") and buy_upgrade(skill):
		return null
	var said := UIText.t("+%d%% weekly growth for every creature of this Town, for good.") % _growth_percent() \
			if skill == UltimateUpgrades.GROWTH else UIText.t("+1 %s for every Hero of this Town, for good.") % InfoCards.PRIMARY[skill][0]
	var dialog := HommDialog.new("Ultimate %s" % _upgrade_title(skill), "%s\n\n%s" % [said, upgrade_text(skill)],
			status == "available")
	var icon := TextureRect.new()
	icon.texture = AssetDB.get_texture(_upgrade_art(skill))
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	dialog.add_content(icon)
	if status == "available":
		dialog.confirmed.connect(buy_upgrade.bind(skill))
	question = dialog
	dialog.tree_exited.connect(func() -> void: question = null)
	add_child(dialog)
	return dialog


## Buys a point of a primary skill for the Town. False unless it could be paid.
func buy_upgrade(skill: String) -> bool:
	if not UltimateUpgrades.buy(_town_id, skill):
		return false
	AudioDB.play_sfx("sfx/build")
	_update()
	return true


## The art id of the mark now on a research's scroll, or with upgrade on a
## primary skill's; "" with none.
func mark_art(id: String, upgrade := false) -> String:
	var status := UltimateUpgrades.status(_town_id, id) if upgrade \
			else ("" if is_rolled(id) else MageGuild.status(_town_id, id))
	var art: String = MARKS.get(status, "")
	return art if AssetDB.has_texture(art) else ""


# The mark for a status (MARKS), null for none.
func _mark_picture(status: String) -> Texture2D:
	var art: String = MARKS.get(status, "")
	return AssetDB.get_texture(art) if AssetDB.has_texture(art) else null


## What the Town has of a primary skill: for its right-click card, which
## names no cost (costs show only in the status bar).
func upgrade_bought_text(skill: String) -> String:
	if skill == UltimateUpgrades.GROWTH:
		return UIText.t("Bought so far: +%d%%.") % (_growth_percent() * UltimateUpgrades.level(_town_id, skill))
	return UIText.t("Bought so far: +%d.") % UltimateUpgrades.level(_town_id, skill)


# What one point of Growth adds, in percent.
func _growth_percent() -> int:
	var rules: Variant = JsonFile.cached_field(UltimateUpgrades.PATH, "upgrades")
	return roundi(float(rules.get("growth_per_level", 0.0)) * 100.0) if rules is Dictionary else 0


# An upgrade's name: the primary skill's, or Growth.
func _upgrade_title(skill: String) -> String:
	return UIText.t("Growth") if skill == UltimateUpgrades.GROWTH else InfoCards.PRIMARY[skill][0]


# An upgrade's picture: the primary skill's, or the Town's icon for Growth.
func _upgrade_art(skill: String) -> String:
	return GROWTH_ART + _town_id if skill == UltimateUpgrades.GROWTH else UPGRADE_ART + skill


## What the Town has of a primary skill, and what the next point costs: for the
## status bar.
func upgrade_text(skill: String) -> String:
	var price := UltimateUpgrades.cost(_town_id, skill)
	var text := UIText.t("%s The next costs %s.") % [upgrade_bought_text(skill), MageGuild.cost_text(price)]
	if UltimateUpgrades.status(_town_id, skill) == "unaffordable":
		text += UIText.t(" Still needed: %s.") % MageGuild.cost_text(TownRules.missing_resources(price))
	return text


# The primary skill's picture standing on the shelf, at its own size, and under
# it a plate with its name and the points bought.
func _add_upgrade(skill: String, at: Vector2) -> void:
	var icon := TextureRect.new()
	icon.texture = AssetDB.get_texture(_upgrade_art(skill))
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# At its own size on whole pixels, never stretched.
	icon.size = icon.texture.get_size() if icon.texture != null else ICON.size
	icon.position = at + ICON.position + ((ICON.size - icon.size) / 2.0).floor()
	add_child(icon)
	# The picture's own leather would lie loose on the red wood: a dark and a
	# gold line round it make it a framed plate standing on the shelf.
	var frame := Control.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.position = icon.position
	frame.size = icon.size
	var gold: Color = theme.get_color("town_built", "UIKit")
	var dark: Color = theme.get_color("menu_border", "UIKit")
	frame.draw.connect(func() -> void:
		frame.draw_rect(Rect2(-Vector2.ONE * 1.5, frame.size + Vector2.ONE * 3.0), dark, false, 1.0)
		frame.draw_rect(Rect2(-Vector2.ONE * 0.5, frame.size + Vector2.ONE), gold, false, 1.0))
	add_child(frame)
	var mark := TextureRect.new()
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.position = at + MARK_AT
	add_child(mark)
	_marks[UPGRADE_MARK + skill] = mark
	_add_plate(at)
	var points := label(Rect2(at + NAME.position, NAME.size), "")
	points.add_theme_color_override("font_color", theme.get_color("font_color", "HommHeading"))
	_upgrade_points[skill] = points
	var spot := hotspot(Rect2(at, SCROLL), "", pick_upgrade.bind(skill))
	InfoPopup.attach(spot, func() -> Control:
		if skill == UltimateUpgrades.GROWTH:
			return InfoCards.card("Ultimate %s" % _upgrade_title(skill), icon.texture,
					[UIText.t(GROWTH_TEXT) % _growth_percent(), upgrade_bought_text(skill)])
		return InfoCards.card("Ultimate %s" % InfoCards.PRIMARY[skill][0], icon.texture,
				[MageGuild.text("upgrade_text") % InfoCards.PRIMARY[skill][0], InfoCards.PRIMARY[skill][1], upgrade_bought_text(skill)]))
	upgrade_buttons[skill] = spot


# A list's picture standing on the shelf, with no scroll under it, and its name as a research has it.
func _add_list(entry: Array) -> void:
	var at: Vector2 = entry[5]
	var icon := TextureRect.new()
	icon.texture = AssetDB.get_texture(entry[2] if AssetDB.has_texture(entry[2]) else LIST_ART_ELSE)
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.position = at + ICON.position
	icon.size = ICON.size
	add_child(icon)
	_add_plate(at)
	var line := label(Rect2(at + NAME.position, NAME.size), entry[1])
	line.add_theme_color_override("font_color", theme.get_color("font_color", "HommHeading"))
	var spot := hotspot(Rect2(at, SCROLL), entry[3], show_list.bind(entry[0]))
	InfoPopup.attach(spot, func() -> Control:
		return InfoCards.card(entry[1], icon.texture, [MageGuild.text(entry[0] + "_list"), MageGuild.text("list_more")]))
	list_buttons[entry[0]] = spot


# The tome on the desk, which opens the tables of odds.
func _add_tome() -> void:
	var outline := Control.new()
	outline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outline.draw.connect(func() -> void: outline.draw_polyline(TOME_LINE, TOME_GOLD, 1.0))
	add_child(outline)
	_add_plate_at(TOME_NAME)
	var line := label(TOME_NAME, "Skill/Spell Odds")
	line.add_theme_color_override("font_color", theme.get_color("font_color", "HommHeading"))
	var spot := hotspot(TOME, "The odds of every skill and spell", show_list.bind("chances"))
	spot.frame_line(Transform2D(0.0, -TOME.position) * TOME_LINE)
	spot.mouse_entered.connect(spot.set_chosen.bind(true))
	spot.mouse_exited.connect(func() -> void: spot.set_chosen(spot.has_focus()))
	InfoPopup.attach(spot, func() -> Control:
		return InfoCards.card("Skill/Spell Odds", null, [MageGuild.text("chances_list"), MageGuild.text("list_more")]))
	list_buttons["chances"] = spot


## Opens the list of every spell ("spells") or secondary skill ("skills"), or
## the tables of odds ("chances"), over the window; closing it gives the focus
## back to what opened it.
func show_list(id: String) -> Control:
	if browser != null or question != null or not list_buttons.has(id):
		return null
	for entry: Array in LISTS:
		if entry[0] == id:
			browser = (entry[4] as GDScript).new()
			browser.town_id = _town_id
	if id == "chances":
		browser = CHANCES.new(_town_id)
	browser.top_level = true
	browser.closed.connect(func() -> void:
		remove_child(browser)
		browser.queue_free()
		browser = null
		list_buttons[id].grab_focus())
	add_child(browser)
	browser.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return browser


# The guild's mana among the researches: its picture straight on the shelf,
# with no scroll under it, and nothing to buy, so no mark.
func _add_mana(mana: float) -> void:
	var amount := InfoCards.short_number(mana)
	var icon := TextureRect.new()
	icon.texture = AssetDB.get_texture(MANA_ART)
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.position = MANA_SPOT + ICON.position
	icon.size = ICON.size
	add_child(icon)
	_add_plate(MANA_SPOT)
	mana_label = label(Rect2(MANA_SPOT + NAME.position, NAME.size), MageGuild.text("mana_plate") % amount)
	mana_label.add_theme_color_override("font_color", theme.get_color("font_color", "HommHeading"))
	var text := MageGuild.text("mana_text") % amount
	mana_button = hotspot(Rect2(MANA_SPOT, SCROLL), text, func() -> void:
		if question == null:
			question = HommDialog.new(MageGuild.text("mana_name"), "%s\n\n%s" % [text, MageGuild.text("mana_more")], false)
			question.tree_exited.connect(func() -> void: question = null)
			add_child(question))
	InfoPopup.attach(mana_button, func() -> Control: return InfoCards.card(MageGuild.text("mana_name"), icon.texture,
			[text, MageGuild.text("mana_more")]))


# The dark plate a name is written on, under a scroll at `at`.
func _add_plate(at: Vector2) -> Control:
	return _add_plate_at(Rect2(at + NAME.position, NAME.size))


# The dark plate in a box of its own.
func _add_plate_at(box: Rect2) -> Control:
	var plate: Control
	if AssetDB.has_texture(BACKGROUND):
		var strip := AtlasTexture.new()
		strip.atlas = AssetDB.get_texture(BACKGROUND)
		strip.region = PLATE
		plate = TextureRect.new()
		plate.texture = strip
	else:
		plate = ColorRect.new()
		plate.color = Color(0.1, 0.07, 0.04)
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.position = box.position
	plate.size = box.size
	add_child(plate)
	return plate


## Whether a research's tier is still closed: its scroll lies rolled up.
func is_rolled(research_id: String) -> bool:
	return int(MageGuild.find(research_id).get("tier", 0)) > MageGuild.level(_town_id)


## A research's right-click card: what it does, never what it costs, which the
## status bar tells. A rolled scroll says what opens it.
func research_card(research_id: String) -> HommWindow:
	if is_rolled(research_id):
		return InfoCards.card(MageGuild.text("rolled_name"), AssetDB.get_texture(ROLLED_SCROLL), [state_text(research_id)])
	var entry := MageGuild.find(research_id)
	var lines: Array = [entry["text"], MageGuild.text("research_more")]
	if MageGuild.status(_town_id, research_id) in ["researched", "locked"]:
		lines.append(state_text(research_id))
	return InfoCards.card(entry["name"], _icons[research_id].texture, lines)


## What a research costs, or why it can't be bought: for the status bar.
func state_text(research_id: String) -> String:
	var price := MageGuild.cost(research_id)
	match MageGuild.status(_town_id, research_id):
		"researched":
			return "Researched."
		"locked":
			return MageGuild.locked_text(_town_id, research_id) + "."
		"unaffordable":
			return UIText.t("Costs %s. Still needed: %s.") % [MageGuild.cost_text(price),
					MageGuild.cost_text(TownRules.missing_resources(price))]
	return "Costs %s." % MageGuild.cost_text(price)


## Whether a research can be bought, for its window, whose cost is drawn in the
## resources' pictures, as a building's.
func window_state(research_id: String) -> String:
	match MageGuild.status(_town_id, research_id):
		"researched":
			return "Researched."
		"locked":
			return MageGuild.locked_text(_town_id, research_id) + "."
		"unaffordable":
			return UIText.t("Not enough resources.")
	return UIText.t("All requirements are met.")


## The first research's scroll, or else the exit.
func first_button() -> HommButton:
	return research_buttons.values()[0] if not research_buttons.is_empty() else exit_button


# Escape leaves.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()


# A research's scroll at `at`: its picture, mark, name plate and place to press.
func _add_research(entry: Dictionary, at: Vector2) -> void:
	var id: String = entry["id"]
	var scroll := TextureRect.new()
	scroll.position = at
	scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(scroll)
	_scrolls[id] = scroll
	var icon := TextureRect.new()
	icon.texture = AssetDB.get_texture(entry["icon"]) if AssetDB.has_texture(entry.get("icon", "")) else null
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	# One too big for the scroll (a map object's, with empty space round it) is
	# cut to its painted part first, which may then fit as it is.
	if icon.texture != null and (icon.texture.get_width() > ICON.size.x or icon.texture.get_height() > ICON.size.y):
		var painted := icon.texture.get_image().get_used_rect()
		if painted.size.x > 0 and painted.size.y > 0:
			var cut := AtlasTexture.new()
			cut.atlas = icon.texture
			cut.region = painted
			icon.texture = cut
	# Shrunk to fit the scroll, never enlarged, so pixel art stays sharp.
	var fits := icon.texture != null and icon.texture.get_width() <= ICON.size.x \
			and icon.texture.get_height() <= ICON.size.y
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED if fits else TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.position = at + ICON.position
	icon.size = ICON.size
	add_child(icon)
	_icons[id] = icon
	var mark := TextureRect.new()
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.position = at + MARK_AT
	add_child(mark)
	_marks[id] = mark
	var plate := _add_plate(at)
	var line := label(Rect2(at + NAME.position, NAME.size), entry["name"])
	line.add_theme_color_override("font_color", theme.get_color("font_color", "HommHeading"))
	_names[id] = [plate, line]
	var spot := hotspot(Rect2(at, SCROLL), "", pick.bind(id))
	# Its right-click card names no cost: that is in the status bar.
	InfoPopup.attach(spot, func() -> Control: return research_card(id))
	research_buttons[id] = spot


# Each scroll open or rolled, its mark and hint; the Upgrades' points; the bar.
func _update() -> void:
	for id: String in research_buttons:
		var status := MageGuild.status(_town_id, id)
		var rolled := is_rolled(id)
		var art := ROLLED_SCROLL if rolled else OPEN_SCROLL
		_scrolls[id].texture = AssetDB.get_texture(art) if AssetDB.has_texture(art) else null
		_icons[id].visible = not rolled
		_marks[id].texture = _mark_picture("" if rolled else status)
		# A rolled scroll has no name yet, as in the game's own Mage Guild.
		for part: Control in _names[id]:
			part.visible = not rolled
		research_buttons[id].hint = "%s: %s" % [MageGuild.text("rolled_name") if rolled else MageGuild.find(id)["name"], state_text(id)]
		research_buttons[id].refresh_hint()
	for skill: String in upgrade_buttons:
		_marks[UPGRADE_MARK + skill].texture = _mark_picture(UltimateUpgrades.status(_town_id, skill))
		upgrade_buttons[skill].hint = "Ultimate %s: %s" % [_upgrade_title(skill), upgrade_text(skill)]
		upgrade_buttons[skill].refresh_hint()
		if skill == UltimateUpgrades.GROWTH:
			_upgrade_points[skill].text = "%s +%d%%" % [_upgrade_title(skill), _growth_percent() * UltimateUpgrades.level(_town_id, skill)]
		else:
			_upgrade_points[skill].text = "%s +%d" % [UPGRADE_NAMES[skill], UltimateUpgrades.level(_town_id, skill)]
	_bar.refresh()
