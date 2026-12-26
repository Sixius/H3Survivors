extends Control
## The run's frame, like HoMM3's adventure map: a panel down the right side with
## the minimap, the puzzle map's and dig buttons, spells, secondary
## skills, Experience, Hit Points and, at the foot, the Hero and their allies;
## and a bar along the bottom with the resources owned and the date.

## The portrait was clicked.
signal hero_requested
## The puzzle button was clicked.
signal puzzle_requested
## The dig button was clicked.
signal dig_requested
## The Seer's map button was clicked.
signal seer_requested

const ART := "ui/adventure/"
const PRIMARY: Array[String] = ["attack", "defense", "spell_power", "knowledge"]
const SLOTS_PER_ROW := 3
## With more spells than the Spellbook has places (an artifact's beside them),
## the spells' boxes are smaller, this many a row, in the room of the usual rows.
const CROWDED_PER_ROW := 4
## Between the boxes of a row.
const SLOT_GAP := 2
## Between the rows of boxes.
const SLOT_ROW_GAP := 1
## With a Secondary Hero the skill grid has all its rows, the picture in the last box.
const SECONDARY_ROWS := 3
## Loaded when needed: the Secondary Hero's card (pair_card).
const HERO_PICK_PATH := "res://ui/hero_pick.gd"
## Where things are on the Hero's box art.
const HERO_BOX := Vector2(194, 186)
const PORTRAIT := Rect2(12, 12, 58, 64)
const NAME := Rect2(75, 13, 106, 19)
## The left edges of the four boxes painted under the primary skill icons; the
## gaps between them differ by a pixel or so, measured on the art.
const VALUE_LEFTS: Array[float] = [74, 101, 130, 158]
const VALUE_SIZE := Vector2(23, 15)
const VALUES_TOP := 61.0
const PRIMARY_TOP := 36.0
## The army slots, where the allies show: three above, four below.
const ARMY: Array[Vector2] = [Vector2(46, 85), Vector2(82, 85), Vector2(118, 85),
		Vector2(28, 132), Vector2(64, 132), Vector2(100, 132), Vector2(136, 132)]
const ARMY_SIZE := Vector2(32, 32)
## Each stack's count, in HoMM3's tiny font along the bottom of its slot, at the right.
const ARMY_COUNT_HEIGHT := 11.0
## The two small boxes left of the army, morale over luck, for HoMM3's small
## morale and luck icons; and the box under the spell points scroll.
const MORALE_BOX := Rect2(14, 85, 23, 14)
const LUCK_BOX := Rect2(14, 102, 23, 15)
## Where the small icon for +1 has its one symbol.
const SYMBOL := Rect2(6, 0, 10, 12)
const MANA_BOX := Rect2(154, 103, 27, 13)
## The scroll painted over that box and the box itself: both answer a right click.
const MANA_AREA := Rect2(152, 84, 29, 34)
## Border widths of the pieces cut from the adventure screen: left, top, right,
## bottom. What repeats between them must be the same all along: past the corners'
## ornaments and, in the map's frame, past where its gold changes shade.
const FRAME_MARGINS: Array[int] = [204, 110, 306, 60]
const PANEL_MARGINS: Array[int] = [36, 36, 36, 36]
const CELL_MARGINS: Array[int] = [4, 4, 4, 4]
## The panel's leather within its border (left, top, right, bottom), laid whole
## under the piece, whose own is cut out; and the texture's pixel in the piece's corner.
const LEATHER := "ui/leather"
const LEATHER_INSET: Array[int] = [8, 8, 11, 8]
const LEATHER_AT := Vector2i(94, 135)
## The resource bar's gap from the screen's sides, as on HoMM3's screen.
const BAR_INSET := 3.0
## The buttons under the minimap. The puzzle's: the Obelisk's picture, shrunk.
const PUZZLE_ART := "ui/map_object/obelisk"
const PUZZLE_BUTTON := Vector2(26, 32)
const PUZZLE_PICTURE := Vector2(22, 24)
const SEER_PICTURE := Vector2(28, 26)
const DIG_PICTURE := Vector2(24, 24)
## Between the buttons of that row.
const ROW_GAP := 3
## The dig button beside it: Adventure Options' shovel, shrunk; and the Grail
## carried.
const DIG_ART := "ui/dig_"
const DIG_ART_INSIDE := Rect2(5, 6, 39, 39)
const GRAIL_ART := "artifact/the_grail"
## A piece of the Grail puzzle, shrunk, before the Obelisk and their count.
const PUZZLE_PIECE_ART := "ui/puzzle/castle/24"
const PUZZLE_PIECE := Vector2(18, 18)
## {dig}, {puzzle} and {hero_screen} in a hint are what to press for it (InputBindings.fill).
const DIG_HINT := "Dig for the Grail ({dig}): stand still a moment. One dig a Day"
const DUG_HINT := "You have dug today. Dig again tomorrow"
## The Artifact hunt's hints, in a Town with its Grail building.
const ARTIFACT_DIG_HINT := "Dig for the buried artifacts ({dig}): stand still a moment. One dig a Day"
const PUZZLE_HINT := "Puzzle Map ({puzzle}): the land around the buried Grail"
const ARTIFACT_PUZZLE_HINT := "Puzzle Map ({puzzle}): the Artifact hunt. The land around the buried artifacts"
## While a Seer's treasure is buried: the Seer's Hut's picture, shrunk, opens
## its map again, and the dig button digs for it.
const SEER_ART := "ui/map_object/seers_hut"
const SEER_HINT := "Seer's map: where the Seer's treasure is buried"
const SEER_DIG_HINT := "Dig for the Seer's treasure ({dig}): stand on the X and stand still a moment"
## The portrait's hint, with the "hero_screen" action's key.
const HERO_HINT := "Hero screen ({hero_screen})"
const MINIMAP_FRAME := Vector2(194, 194)
## Where the list of what enemy creatures' abilities have left on the Hero and
## their creatures starts, in the map's top left corner.
const EFFECTS := Vector2(56, 16)
## HoMM3's gems in the map frame's corners, in the player's colour (agemul.def
## and the others, a frame per player): where its 800x600 screen has them, from
## the frame's top left, or from its right or bottom edge where negative.
const GEMS := {"top_left": Vector2(6, 6), "top_right": Vector2(-50, 6), "bottom_left": Vector2(6, -48),
		"bottom_right": Vector2(-50, -48)}

var experience_bar := HommBar.new("ui/bar_xp")
var health_bar := HommBar.new("ui/bar_hp")
var spell_row := GridContainer.new()
var skill_row := GridContainer.new()
## The Secondary Hero's picture, the skill grid's last box (Ultimate Heroes); null without one.
var secondary_box: SpellSlot
## The resources owned and the date, along the bottom.
var resource_bar := ResourceDateBar.new(ResourceDateBar.Style.WIDE, false, true)
var date_label: Label = resource_bar.date_label
## Shown only in runs with Obelisks.
var puzzle_button: ChoiceIcon
var obelisk_label := Label.new()
## Shown in runs with Obelisks until the Grail is found.
var dig_button: ChoiceIcon
var grail_icon: TextureRect
## What to press to dig, inside the dig button.
var dig_key_label := Label.new()
var _dig_picture: TextureRect
var _dig_hint := DIG_HINT
## What the dig button says now, and the puzzle button, before their keys are filled in.
var _dig_words := DIG_HINT
var _puzzle_words := PUZZLE_HINT
## The portrait's button, over the art.
var _open_hero: ChoiceIcon
## InputBindings.revision when the keys were last filled in.
var _shown_keys := -1
## Shown while a Seer's treasure is buried.
var seer_button: ChoiceIcon
var minimap := Minimap.new()
## A line for each effect of an enemy creature's ability on the Hero or one of
## their creatures, with the seconds left.
var effects_box := VBoxContainer.new()
var _shown_effects := ""
## A line for each helpful spell on the Hero and their creatures, with the
## seconds left (Settings.spell_times_shown), as far from the map's right edge.
var spells_box := VBoxContainer.new()
var _shown_spells := ""
var _puzzle_row := HBoxContainer.new()
var _puzzle_piece: TextureRect
var _obelisks_laid := 0
var _obelisks_visited := 0
var _seer_open := false

## Whether a window holds the run now (set by the run): right-clicks on the
## HUD behind it are handed on to the HUD's cards.
var window_open: Callable = func() -> bool: return false
var _hero: Hero
var _experience: ExperienceManager
var _values: Dictionary[String, Label] = {}
var _allies: AllyManager
## Set by the run, for the raised creature's card.
var necromancy: Necromancy
## Of TextureRect, one per army slot.
var _army: Array[TextureRect] = []
var _shown_allies := ""
var _morale_icon := TextureRect.new()
var _luck_icon := TextureRect.new()
## "+4" beside one symbol, when morale or luck is above what the icons show.
var _morale_more := Label.new()
var _luck_more := Label.new()
var _mana_label := Label.new()
## The spell points scroll with its value, for the right-click card.
var mana_area: Control
## The morale, luck and mana rate shown, to redraw only on a change.
var _shown_morale_luck := ""
## What the bars, date, primary skills, morale, luck and mana rate were last
## shown from; NAN and null until the first refresh, so it always shows.
var _shown_morale := 0
var _shown_luck := 0
var _shown_rate := NAN
var _shown_xp := NAN
var _shown_xp_needed := NAN
var _shown_level := 0
var _shown_hp := NAN
var _shown_max_hp := NAN
var _shown_date: Variant = null
var _shown_primary: Variant = null

## The creature in each filled army slot.
var _army_ids: Array = []
## Of Label, one per army slot: the stack's count.
var _army_counts: Array[Label] = []
var _shown_counts := ""
var _amounts: Dictionary[String, Label] = resource_bar.amounts
## What the icon boxes and amounts were last filled from.
var _shown := ""
## What the boxes hold, as [id, level], for their information windows.
var _spells: Array = []
var _skills: Array = []
## How many of the skill grid's boxes are the Hero's skill boxes, with a
## Secondary Hero; -1 without one (then every box is).
var _skill_boxes := -1


## The run's Hero, levels and army.
func setup(hero: Hero, experience: ExperienceManager, allies: AllyManager) -> void:
	_hero = hero
	_experience = experience
	_allies = allies


## How much of the screen the panel and the bar take from the map.
static func covered() -> Vector2:
	return Vector2(UIKit.size("hud_panel_width"), UIKit.size("hud_bar_height"))


# Builds the map's frame, the panel and the bar.
func _ready() -> void:
	theme = UIKit.theme()
	# Stays truthful behind level-up, options and end screens, which pause the game.
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_map_frame()
	_build_panel()
	_build_bar()
	for box: VBoxContainer in [effects_box, spells_box]:
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_theme_constant_override("separation", 0)
		add_child(box)
	effects_box.position = EFFECTS
	spells_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	spells_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	spells_box.offset_right = -covered().x - EFFECTS.x
	spells_box.offset_top = EFFECTS.y
	_refresh()


# Right-clicking the HUD still shows its cards (a skill, a spell, a stack)
# while a window is up in front of it, the Victory and Defeat screens included
#: the window's dim takes the mouse, so the
# click is handed on here. Over the window itself it is the window's own. Here
# rather than in the run, which stops while the window pauses the game.
func _input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or not event.is_action_pressed("info") or not window_open.call():
		return
	var hovered := get_viewport().gui_get_hovered_control()
	if hovered != null and not hovered.size.is_equal_approx(get_viewport().get_visible_rect().size):
		return
	if InfoPopup.open_under(self, (event as InputEventMouseButton).position) != null:
		get_viewport().set_input_as_handled()


# Everything shown follows the run by itself.
func _process(_delta: float) -> void:
	_refresh()


# The bars, date, primary skills, morale, luck, mana, army, spells and skills;
# what is costly to redraw is redrawn only when it changed.
func _refresh() -> void:
	if _hero == null:
		return
	if _shown_keys != InputBindings.revision:
		_name_keys()
	# The bars, date and primary skills are set only when what their texts are
	# made from changed; the bars and labels are set from nowhere else.
	var level := _experience.level
	var from := _experience.threshold(level)
	var to := _experience.threshold(level + 1)
	var xp := _experience.experience - from
	var xp_needed := to - from
	if xp != _shown_xp or xp_needed != _shown_xp_needed or level != _shown_level:
		_shown_xp = xp
		_shown_xp_needed = xp_needed
		_shown_level = level
		experience_bar.set_value(xp, xp_needed, "Level %d" % level)
	var hp := _hero.hp
	var max_hp := _hero.max_hp()
	if hp != _shown_hp or max_hp != _shown_max_hp:
		_shown_hp = hp
		_shown_max_hp = max_hp
		health_bar.set_value(hp, max_hp, "%d / %d" % [_hero.shown_hp(), roundi(max_hp)])
	var date := Vector3i(Calendar.month, Calendar.week_of_month(), Calendar.day_of_week())
	if date != _shown_date:
		_shown_date = date
		date_label.text = ResourceDateBar.run_date()
	var primary := _hero.stats.primary_skills()
	if primary != _shown_primary:
		_shown_primary = primary
		for id: String in _values:
			_values[id].text = str(int(primary.get(id, 0)))

	var morale := MoraleLuck.army_morale(_hero.stats, _allies.army_creatures())
	var luck := MoraleLuck.luck_of(_hero.stats)
	var rate := _hero.spellbook.mana_per_second()
	if morale != _shown_morale or luck != _shown_luck or rate != _shown_rate:
		_shown_morale = morale
		_shown_luck = luck
		_shown_rate = rate
		var morale_luck := "%d %d %.1f" % [morale, luck, rate]
		if morale_luck != _shown_morale_luck:
			_shown_morale_luck = morale_luck
			_show_morale_luck(_morale_icon, _morale_more, "morale_small", morale)
			_show_morale_luck(_luck_icon, _luck_more, "luck_small", luck)
			_mana_label.text = "%.1f" % rate

	var effects := effect_lines()
	var effects_text := str(effects)
	if effects_text != _shown_effects:
		_shown_effects = effects_text
		_list(effects_box, effects, HORIZONTAL_ALIGNMENT_LEFT)
	var helping := spell_lines()
	var helping_text := str(helping)
	if helping_text != _shown_spells:
		_shown_spells = helping_text
		_list(spells_box, helping, HORIZONTAL_ALIGNMENT_RIGHT)

	var army: Array = []
	var counts: Array = []
	for ally: Ally in _allies.all():
		army.append(ally.creature_id)
		counts.append(ally.count())
	var army_text := str(army)
	if army_text != _shown_allies:
		_shown_allies = army_text
		_army_ids = army
		for i in _army.size():
			_army[i].texture = AssetDB.get_texture("ui/creature_small/" + army[i]) if i < army.size() else null
	var counts_text := str(counts)
	if counts_text != _shown_counts:
		_shown_counts = counts_text
		for i in _army_counts.size():
			_army_counts[i].text = stack_count_text(counts[i]) if i < counts.size() else ""

	# A spell known by its name only (Town Portal) has no level letter.
	var spells: Array = _hero.spellbook.ids().map(func(id: String) -> Array:
		var spell := _hero.spellbook.get_spell(id)
		return [id, 0 if SpellData.is_name_only(spell.data) else spell.shown_level()])
	var skills: Array = _hero.skills.ids().map(func(id: String) -> Array: return [id, _hero.skills.level(id)])
	var current := str(spells) + str(skills)
	if current != _shown:
		_shown = current
		_spells = spells
		_skills = skills
		# HoMM3's own small spell pictures are the boxes' size; without them, the large.
		_fit_spell_boxes(spells.size())
		_fill(spell_row, spells, func(id: String, _level: int) -> String:
			var small := "spell/%s/small" % id
			return small if AssetDB.has_texture(small) else "spell/" + id)
		# The box's own letter says Ultimate, so the picture is the Expert one
		# without the U drawn on it.
		_fill(skill_row, skills, func(id: String, skill_level: int) -> String:
			return "skill/" + id + LevelUpPool.SKILL_ICON_SUFFIXES[mini(skill_level, Ultimate.BASE_LEVELS) - 1])
	for i in spells.size():
		if i < spell_row.get_child_count():
			(spell_row.get_child(i) as SpellSlot).set_charge(_hero.spellbook.charge(spells[i][0]))


# HoMM3's small icon has up to three symbols. Above that: one symbol, at the
# box's left, and the number after it.
func _show_morale_luck(icon: TextureRect, more: Label, kind: String, value: int) -> void:
	more.visible = value > MoraleLuck.LIMIT
	icon.stretch_mode = TextureRect.STRETCH_KEEP if more.visible else TextureRect.STRETCH_KEEP_CENTERED
	icon.modulate = MoraleLuck.icon_tint(kind, value)
	if more.visible:
		more.text = "%+d" % value
		var symbol := AtlasTexture.new()
		symbol.atlas = AssetDB.get_texture(MoraleLuck.icon(kind, 1))
		symbol.region = SYMBOL
		icon.texture = symbol
	else:
		icon.texture = AssetDB.get_texture(MoraleLuck.icon(kind, value))


# Fills a corner's list anew, a line for each text.
func _list(box: VBoxContainer, texts: Array[String], side: HorizontalAlignment) -> void:
	for line in box.get_children():
		box.remove_child(line)
		line.queue_free()
	for text in texts:
		var line := EdgedLabel.new()
		line.text = text
		line.theme_type_variation = &"HommOutlinedLabel"
		line.horizontal_alignment = side
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(line)


## The helpful spells on the Hero and their creatures now, a line each with the
## whole seconds left: "Bless (5 s)". None with Settings.spell_times_shown off.
func spell_lines() -> Array[String]:
	var lines: Array[String] = []
	if Settings.spell_times_shown:
		for spell in _hero.spellbook.helping():
			lines.append("%s (%d s)" % [spell["name"], ceili(spell["left"])])
	return lines


## What enemy creatures' abilities have on the Hero and their creatures now,
## a line each with the whole seconds left: "Poisoned x2 (5 s)", "Pikeman: Cursed (3 s)".
func effect_lines() -> Array[String]:
	var lines: Array[String] = []
	for effect: Dictionary in _hero.effects.active():
		lines.append("%s%s (%d s)" % [effect["name"], " x%d" % effect["times"] if effect["times"] > 1 else "",
				ceili(effect["left"])])
	for ally: Ally in _allies.fighters():
		if not is_instance_valid(ally):
			continue
		for effect: Dictionary in ally.afflictions():
			lines.append("%s: %s (%d s)" % [ally.raw.get("name", ally.creature_id), effect["name"], ceili(effect["left"])])
	return lines


# The spells' boxes for that many: past the Spellbook's places they shrink, so
# the skills and Hit Points below stay where they are; boxes no longer needed go.
func _fit_spell_boxes(count: int) -> void:
	var places := int(JsonFile.load_dict(LevelUpPool.PATH).get("spell_cap", 0))
	while spell_row.get_child_count() > maxi(places, count):
		var extra := spell_row.get_child(-1)
		spell_row.remove_child(extra)
		extra.queue_free()
	while spell_row.get_child_count() < count:
		spell_row.add_child(_slot(spell_row))
	var box := Vector2(UIKit.size("hud_slot_width"), UIKit.size("hud_slot_height"))
	spell_row.columns = SLOTS_PER_ROW
	if count > places:
		var usual := ceili(float(places) / SLOTS_PER_ROW)
		var rows := maxi(ceili(float(count) / CROWDED_PER_ROW), usual)
		var wide := SLOTS_PER_ROW * box.x + (SLOTS_PER_ROW - 1) * SLOT_GAP
		var high := usual * box.y + (usual - 1) * SLOT_ROW_GAP
		box = Vector2(floorf((wide - (CROWDED_PER_ROW - 1) * SLOT_GAP) / CROWDED_PER_ROW),
				floorf((high - (rows - 1) * SLOT_ROW_GAP) / rows))
		spell_row.columns = CROWDED_PER_ROW
	for slot: SpellSlot in spell_row.get_children():
		slot.custom_minimum_size = box


# Shows entries in the boxes, adding boxes if there are more than there is room for.
# The skill grid's boxes after the Hero's own (the Secondary Hero's) stay as they are.
func _fill(grid: GridContainer, entries: Array, icon_id: Callable) -> void:
	var boxes := _skill_boxes if grid == skill_row and _skill_boxes >= 0 else grid.get_child_count()
	while boxes < entries.size():
		var slot := _slot(grid)
		grid.add_child(slot)
		grid.move_child(slot, boxes)
		boxes += 1
		if grid == skill_row and _skill_boxes >= 0:
			_skill_boxes = boxes
	for i in boxes:
		var slot := grid.get_child(i) as SpellSlot
		if i < entries.size():
			slot.show_picture(AssetDB.get_texture(icon_id.call(entries[i][0], entries[i][1])), entries[i][1])
		else:
			slot.show_picture(null)


# An empty box of the spells' or skills' grid, with its right-click card.
func _slot(grid: GridContainer) -> SpellSlot:
	var slot := SpellSlot.new(Vector2(UIKit.size("hud_slot_width"), UIKit.size("hud_slot_height")))
	InfoPopup.attach(slot, func() -> Control: return _slot_info(grid, slot.get_index()), true)
	return slot


# Ultimate Heroes: the skill grid always has its third row, the Secondary Hero's
# picture in its last box (the 9th); boxes not researched in the Mage Guild
# between stand dimmed.
func _add_secondary_box(skill_slots: int) -> void:
	_skill_boxes = skill_slots
	var last := SLOTS_PER_ROW * SECONDARY_ROWS - 1
	for i in range(skill_slots, last):
		var unused := SpellSlot.new(Vector2(UIKit.size("hud_slot_width"), UIKit.size("hud_slot_height")))
		unused.modulate = SpellSlot.DIMMED
		skill_row.add_child(unused)
	secondary_box = SpellSlot.new(Vector2(UIKit.size("hud_slot_width"), UIKit.size("hud_slot_height")))
	secondary_box.show_picture(AssetDB.get_texture("hero/%s/portrait_small" % _hero.secondary_id))
	secondary_box.tooltip_text = UIText.t("Secondary Hero: %s (right-click)") \
			% HeroData.find(_hero.secondary_id).get("name", "")
	InfoPopup.attach(secondary_box, func() -> Control:
		return load(HERO_PICK_PATH).pair_card(_hero.hero_id, _hero.secondary_id), true)
	skill_row.add_child(secondary_box)


# The card of what a box holds, null for an empty one.
func _slot_info(grid: GridContainer, index: int) -> Control:
	var entries := _spells if grid == spell_row else _skills
	if index >= entries.size():
		return null
	if grid == spell_row:
		return InfoCards.spell(entries[index][0], entries[index][1], _hero)
	return InfoCards.skill(entries[index][0], entries[index][1])


# A piece of the adventure screen stretched to size, or a plain panel without it.
func _backing(id: String, margins: Array[int], tiled := true) -> Control:
	if not AssetDB.has_texture(ART + id):
		var panel := Panel.new()
		panel.add_theme_stylebox_override("panel", theme.get_stylebox("panel", "HommPanel"))
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return panel
	var patch := NinePatchRect.new()
	patch.texture = AssetDB.get_texture(ART + id)
	for side in 4:
		patch.set_patch_margin(side, margins[side])
	if tiled:
		patch.axis_stretch_horizontal = NinePatchRect.AXIS_STRETCH_MODE_TILE_FIT
		patch.axis_stretch_vertical = NinePatchRect.AXIS_STRETCH_MODE_TILE_FIT
	patch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return patch


# The golden border around the map. Without the art there is none.
func _build_map_frame() -> void:
	if not AssetDB.has_texture(ART + "frame"):
		return
	var frame := _backing("frame", FRAME_MARGINS) as NinePatchRect
	frame.draw_center = false
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.offset_right = -covered().x
	frame.offset_bottom = -covered().y
	add_child(frame)
	_add_gems(frame)


# The four gems, each kept at its corner as the frame grows with the window.
func _add_gems(frame: Control) -> void:
	for corner: String in GEMS:
		if not AssetDB.has_texture(ART + "gem_" + corner):
			continue
		var gem := TextureRect.new()
		gem.texture = AssetDB.get_texture(ART + "gem_" + corner)
		gem.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var at: Vector2 = GEMS[corner]
		var side := Vector2(1.0 if at.x < 0.0 else 0.0, 1.0 if at.y < 0.0 else 0.0)
		gem.anchor_left = side.x
		gem.anchor_right = side.x
		gem.anchor_top = side.y
		gem.anchor_bottom = side.y
		gem.offset_left = at.x
		gem.offset_top = at.y
		gem.offset_right = at.x + gem.texture.get_width()
		gem.offset_bottom = at.y + gem.texture.get_height()
		frame.add_child(gem)


# The panel down the right: minimap, puzzle row, spells, skills, the two bars
# and the Hero's box at its foot.
func _build_panel() -> void:
	var width := covered().x
	var panel := _backing("panel", PANEL_MARGINS)
	add_child(panel)
	_lay_leather(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	panel.offset_left = -width
	# The panel closes above the Hero's box, its bottom border on the box's top
	# one, as the box's bottom border sits on the bar below.
	panel.offset_bottom = -covered().y - HERO_BOX.y

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", UIKit.size("hud_gap"))
	panel.add_child(column)
	column.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	column.add_child(_minimap_frame())
	# The rest stands on the leather, whose border is wider on the right.
	var leather := MarginContainer.new()
	leather.add_theme_constant_override("margin_left", LEATHER_INSET[SIDE_LEFT])
	leather.add_theme_constant_override("margin_right", LEATHER_INSET[SIDE_RIGHT])
	column.add_child(leather)
	column = VBoxContainer.new()
	column.add_theme_constant_override("separation", UIKit.size("hud_gap"))
	leather.add_child(column)
	_build_puzzle_button()
	column.add_child(_puzzle_row)
	for part: Array in [["Spells", spell_row], [UIText.t("Secondary skills"), skill_row]]:
		var heading := Label.new()
		heading.text = part[0]
		heading.theme_type_variation = &"HommHeading"
		heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(heading)
		var grid: GridContainer = part[1]
		var slots := int(JsonFile.load_dict(LevelUpPool.PATH).get("spell_cap", 0))
		if grid == skill_row and _hero != null:
			slots = LevelUpPool.skill_cap(_hero)
		grid.columns = SLOTS_PER_ROW
		# Close rows leave the Hit Points clear of the Hero's box below.
		grid.add_theme_constant_override("v_separation", SLOT_ROW_GAP)
		# The three boxes, and the bars under them, are as wide as the leather.
		grid.add_theme_constant_override("h_separation", SLOT_GAP)
		grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		# Room for as many as a Hero can have, empty boxes and all.
		for i in slots:
			grid.add_child(_slot(grid))
		if grid == skill_row and _hero != null and not _hero.secondary_id.is_empty():
			_add_secondary_box(slots)
		column.add_child(grid)
	# A seventh or eighth skill box (researched in the Mage Guild) starts a third
	# row. To leave it room above the Hero's box, the column closes up and
	# Experience and Hit Points share a row.
	var third_row := skill_row.get_child_count() > SLOTS_PER_ROW * 2
	var bars: Container = column
	var bar_width := float(SLOTS_PER_ROW * UIKit.size("hud_slot_width") + (SLOTS_PER_ROW - 1) * SLOT_GAP)
	if third_row:
		column.add_theme_constant_override("separation", 0)
		bars = HBoxContainer.new()
		bars.add_theme_constant_override("separation", UIKit.size("hud_gap"))
		bars.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		column.add_child(bars)
		bar_width = floorf((bar_width - UIKit.size("hud_gap")) / 2.0)
	for bar: HommBar in [experience_bar, health_bar]:
		bar.custom_minimum_size = Vector2(bar_width, UIKit.size("hud_stat_bar_height"))
		bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		bars.add_child(bar)
	InfoPopup.attach(experience_bar, func() -> Control: return InfoCards.experience(_experience), true)
	InfoPopup.attach(health_bar, func() -> Control: return InfoCards.hit_points(_hero), true)

	var box := _hero_box()
	panel.add_child(box)
	box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	box.offset_top = 0.0
	box.offset_bottom = HERO_BOX.y
	box.offset_right = HERO_BOX.x


# The whole leather under the panel's piece, running on however tall the window is.
func _lay_leather(panel: Control) -> void:
	if not panel is NinePatchRect or not AssetDB.has_texture(LEATHER):
		return
	var under := UIKit.tiled(LEATHER, Rect2(), LEATHER_AT + Vector2i(LEATHER_INSET[SIDE_LEFT], LEATHER_INSET[SIDE_TOP]))
	under.show_behind_parent = true
	panel.add_child(under)
	under.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	under.offset_left = LEATHER_INSET[SIDE_LEFT]
	under.offset_top = LEATHER_INSET[SIDE_TOP]
	under.offset_right = -LEATHER_INSET[SIDE_RIGHT]
	under.offset_bottom = -LEATHER_INSET[SIDE_BOTTOM]


# The frame art with the minimap in its box. Without the art, the box alone.
func _minimap_frame() -> Control:
	var frame := Control.new()
	frame.custom_minimum_size = MINIMAP_FRAME
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if AssetDB.has_texture(ART + "minimap"):
		var art := TextureRect.new()
		art.texture = AssetDB.get_texture(ART + "minimap")
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(art)
	var area: Array = JsonFile.feel("minimap").get("area", [24, 26, 144, 144])
	minimap.position = Vector2(area[0], area[1])
	minimap.size = Vector2(area[2], area[3])
	frame.add_child(minimap)
	InfoPopup.attach(minimap, InfoCards.minimap, true)
	return frame


## Shows a run's map on the minimap. chests() gives PackedVector2Array,
## sites() an Array of MapSite.
func show_map(map: WorldMap, camera: Camera2D, chests: Callable, sites: Callable) -> void:
	minimap.setup(map, _hero, camera, covered(), chests, sites)


# The row under the minimap: raised buttons, each with all it speaks of inside.
# The puzzle's has the puzzle piece, the Obelisk and the count of them, which
# needs no word; it opens the puzzle map, as the "puzzle"
# key does.
func _build_puzzle_button() -> void:
	_puzzle_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_puzzle_row.add_theme_constant_override("separation", ROW_GAP)
	_puzzle_piece = _row_picture(AssetDB.get_texture(PUZZLE_PIECE_ART) if AssetDB.has_texture(PUZZLE_PIECE_ART) else null,
			PUZZLE_PIECE)
	for label: Label in [obelisk_label, dig_key_label]:
		label.theme_type_variation = &"HommOutlinedLabel"
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	puzzle_button = _row_button("", puzzle_requested,
			[_puzzle_piece, _row_picture(_place_picture(PUZZLE_ART), PUZZLE_PICTURE), obelisk_label])
	_dig_picture = _row_picture(null, DIG_PICTURE)
	dig_button = _row_button("", dig_requested, [_dig_picture, dig_key_label])
	grail_icon = _row_picture(AssetDB.get_texture(GRAIL_ART), PUZZLE_BUTTON)
	grail_icon.mouse_filter = Control.MOUSE_FILTER_STOP
	grail_icon.tooltip_text = UIText.t("The Grail: win the run to take it home")
	_puzzle_row.add_child(grail_icon)
	seer_button = _row_button(UIText.t(SEER_HINT), seer_requested,
			[_row_picture(_place_picture(SEER_ART), SEER_PICTURE)])
	show_obelisks(0, 0)
	show_grail(false, false, false)


# A raised button in the row under the minimap, with the parts inside it.
func _row_button(hint: String, request: Signal, parts: Array[Control]) -> ChoiceIcon:
	var button := ChoiceIcon.new(null, PUZZLE_BUTTON, hint)
	button.raise_around(parts)
	button.tooltip_text = hint
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(func() -> void: request.emit())
	_puzzle_row.add_child(button)
	return button


# A picture in that row, shrunk to the box.
func _row_picture(texture: Texture2D, box: Vector2) -> TextureRect:
	var picture := TextureRect.new()
	picture.texture = texture
	picture.custom_minimum_size = box
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	# Not as high as the button, whose edge it would touch.
	picture.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return picture


# A map place's picture without the empty margin round it, null without its art.
func _place_picture(id: String) -> Texture2D:
	var frames := AssetDB.get_frames(id)
	if not frames.has_animation("idle"):
		return null
	var picture := frames.get_frame_texture("idle", 0)
	var image := picture.get_image()
	return picture if image == null or image.is_invisible() \
			else ImageTexture.create_from_image(image.get_region(image.get_used_rect()))


## The Obelisks visited of those laid; with none laid the row hides.
func show_obelisks(visited: int, total: int) -> void:
	if puzzle_button == null:
		return
	_obelisks_laid = total
	_obelisks_visited = visited
	_show_row()


# The row shows with Obelisks laid or a Seer's treasure buried; the puzzle's
# part of it only with Obelisks. The Seer's map button takes the room of the
# puzzle piece.
func _show_row() -> void:
	_puzzle_row.visible = _obelisks_laid > 0 or _seer_open
	puzzle_button.visible = _obelisks_laid > 0
	_puzzle_piece.visible = not _seer_open
	obelisk_label.text = "%d/%d" % [_obelisks_visited, _obelisks_laid]
	seer_button.visible = _seer_open


## The dig button, its shovel greyed once the Day's dig is used; the Grail in
## its place once found. hunt: something is still buried; else the button hides.
## seer: a Seer's treasure is buried, so the dig button shows, ready, and so does
## the Seer's map button.
func show_grail(hunt: bool, can_dig: bool, carried: bool, seer := false) -> void:
	if dig_button == null:
		return
	_seer_open = seer
	_show_row()
	var for_grail := hunt and not carried
	dig_button.visible = for_grail or seer
	# Without the art's own button edge: the HUD's button has one.
	var shovel := AtlasTexture.new()
	shovel.atlas = AssetDB.get_texture(DIG_ART + ("normal" if can_dig or seer else "used"))
	shovel.region = DIG_ART_INSIDE
	_dig_picture.texture = shovel
	if for_grail and can_dig:
		_dig_words = _dig_hint
	else:
		_dig_words = SEER_DIG_HINT if seer else DUG_HINT
	_name_keys()
	grail_icon.visible = carried


## The puzzle and dig buttons speak of the Artifact hunt, not the Grail.
func name_artifact_hunt() -> void:
	if puzzle_button == null:
		return
	_dig_hint = ARTIFACT_DIG_HINT
	_puzzle_words = ARTIFACT_PUZZLE_HINT
	if _dig_words == DIG_HINT:
		_dig_words = _dig_hint
	_name_keys()


# Fills what to press into the hints and the dig button, as the player has the
# keys now and for the gamepad while it is in use.
func _name_keys() -> void:
	_shown_keys = InputBindings.revision
	if _open_hero != null:
		_open_hero.tooltip_text = InputBindings.fill(UIText.t(HERO_HINT))
	if puzzle_button == null:
		return
	dig_key_label.text = InputBindings.hint("dig")
	for words: Array in [[puzzle_button, _puzzle_words], [dig_button, _dig_words]]:
		var button: ChoiceIcon = words[0]
		button.hint = InputBindings.fill(UIText.t(words[1]))
		button.tooltip_text = button.hint


# The Hero's box: portrait, name, primary skills, morale, luck, mana and the army.
func _hero_box() -> Control:
	var box := Control.new()
	box.custom_minimum_size = HERO_BOX
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if AssetDB.has_texture(ART + "hero"):
		var art := TextureRect.new()
		art.texture = AssetDB.get_texture(ART + "hero")
		box.add_child(art)

	var data := HeroData.find(_hero.hero_id) if _hero != null else {}
	var portrait := TextureRect.new()
	portrait.texture = AssetDB.get_texture("hero/%s/portrait" % data.get("id", ""))
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.position = PORTRAIT.position
	portrait.size = PORTRAIT.size
	box.add_child(portrait)
	# Clicking the portrait opens the hero screen; the "hero_screen" action does too.
	_open_hero = ChoiceIcon.new(null, PORTRAIT.size)
	_open_hero.position = PORTRAIT.position
	_open_hero.focus_mode = Control.FOCUS_NONE
	_open_hero.pressed.connect(func() -> void: hero_requested.emit())
	box.add_child(_open_hero)
	_placed_label(box, NAME, Label.new()).text = data.get("name", "")
	for i in PRIMARY.size():
		var value := Label.new()
		value.theme_type_variation = &"HommOutlinedLabel"
		_values[PRIMARY[i]] = _placed_label(box,
				Rect2(Vector2(VALUE_LEFTS[i], VALUES_TOP), VALUE_SIZE), value)
		# The icon painted above each value belongs to it.
		var area := Control.new()
		area.position = Vector2(VALUE_LEFTS[i], PRIMARY_TOP)
		area.size = Vector2(VALUE_SIZE.x, VALUES_TOP + VALUE_SIZE.y - PRIMARY_TOP)
		box.add_child(area)
		var skill := PRIMARY[i]
		InfoPopup.attach(area, func() -> Control:
			return InfoCards.primary(skill, int(_hero.stats.primary_skills().get(skill, 0)), _hero), true)
	# Morale and luck, shown at 0 too; right-click tells what makes them up.
	for pair: Array in [[_morale_icon, MORALE_BOX, "morale"], [_luck_icon, LUCK_BOX, "luck"]]:
		var icon: TextureRect = pair[0]
		var rect: Rect2 = pair[1]
		icon.position = rect.position
		icon.size = rect.size
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		box.add_child(icon)
		var kind: String = pair[2]
		InfoPopup.attach(icon, func() -> Control: return InfoCards.morale_luck(kind, _hero, _allies), true)
		var more := _morale_more if kind == "morale" else _luck_more
		more.theme_type_variation = &"HommStackCount"
		more.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_placed_label(box, Rect2(rect.position + Vector2(SYMBOL.size.x, 0.0), rect.size - Vector2(SYMBOL.size.x, 0.0)), more)
	# Mana a second, under the spell points scroll.
	_mana_label.theme_type_variation = &"HommOutlinedLabel"
	_placed_label(box, MANA_BOX, _mana_label)
	mana_area = Control.new()
	mana_area.position = MANA_AREA.position
	mana_area.size = MANA_AREA.size
	box.add_child(mana_area)
	InfoPopup.attach(mana_area, func() -> Control: return InfoCards.spell_points(_hero), true)
	for at in ARMY:
		var slot := TextureRect.new()
		slot.position = at
		slot.size = ARMY_SIZE
		slot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		slot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		box.add_child(slot)
		_army.append(slot)
		InfoPopup.attach(slot, _army_info.bind(_army.size() - 1), true)
		# With an edge: the shadow alone is lost on a white coat or wing.
		var number := EdgedLabel.new()
		number.theme_type_variation = &"HommStackCount"
		number.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_placed_label(box, Rect2(at + Vector2(0.0, ARMY_SIZE.y - ARMY_COUNT_HEIGHT),
				Vector2(ARMY_SIZE.x - 1.0, ARMY_COUNT_HEIGHT)), number)
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_army_counts.append(number)
	return box


## A stack's count as its army slot shows it: whole up to 9999, then in
## thousands ("12k"), as HoMM3 shortens it.
static func stack_count_text(count: int) -> String:
	return str(count) if count < 10000 else "%dk" % floori(count / 1000.0)


# The card of the creature in an army slot, with Necromancy's tally on the raised one.
func _army_info(index: int) -> Control:
	if index >= _army_ids.size():
		return null
	var card := CreatureCard.new(_hero.town, _army_ids[index], _hero.stats,
			_allies.army_ally(_army_ids[index]) if _allies != null else null,
			_allies.growth_of(_army_ids[index]) if _allies != null else -1.0)
	card.show_morale_luck(InfoCards.morale_luck_of(CreatureCard.find(_hero.town, _army_ids[index]), _hero, _allies))
	if necromancy != null and _army_ids[index] == necromancy.raised_creature().get("id", ""):
		card.add_note(necromancy.tally_text())
	return card


# As on HoMM3's adventure map, the bar runs under the panel too, its date box
# below the panel; the resources spread across the rest of the width.
func _build_bar() -> void:
	var strip := _backing("cell", CELL_MARGINS)
	add_child(strip)
	strip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	strip.offset_top = -covered().y
	add_child(resource_bar)
	var height := resource_bar.size.y
	resource_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	resource_bar.offset_left = BAR_INSET
	resource_bar.offset_right = -BAR_INSET
	resource_bar.offset_bottom = -floorf((covered().y - height) / 2.0)
	resource_bar.offset_top = resource_bar.offset_bottom - height


# Puts a label, centred, in a rect.
func _placed_label(parent: Control, rect: Rect2, label: Label) -> Label:
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.clip_text = true
	label.position = rect.position
	label.size = rect.size
	parent.add_child(label)
	return label
