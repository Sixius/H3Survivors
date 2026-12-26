class_name CreatureCard
extends ArtWindow
## HoMM3's creature window: the creature animated in front of its Town, its
## stats, and how it fights as your ally. In a run the Hero's Attack and Defense
## show in brackets, as in the game.

const ART := "ui/creature_card"
const SIZE := Vector2(298, 311)
const TITLE := Rect2(20, 20, 258, 20)
const STAGE := Rect2(21, 48, 100, 130)
## Within the stage.
const FEET := Vector2(50, 112)
## The room kept over a tall creature's head and under its feet.
const STAGE_EDGE := 2.0
const ROWS_TOP := 47.0
const ROW_STEP := 19.0
const ROW := Rect2(155, 0, 118, 18)
## The art's rows in order, each beside its icon. Your creatures don't fall, so
## the two Health rows tell their Role and their Growth.
const ROW_NAMES: Array[String] = ["Attack", "Defense", "Shots", "Damage", "Role", "Growth", "Speed"]
## Shorter names for a row whose value would otherwise run into its name, the
## longest that fits used.
const ROW_SHORT := {"Damage": ["Dmg", "D"]}
## The least room between a row's name and its value.
const ROW_GAP := 4.0
## A row's icon on the art, for the first row; the next is ROW_STEP lower.
const ROW_ICON := Rect2(128, 47, 20, 17)
## The row whose icon stands for each role, laid over the Role row's own: the
## crossed swords, the shield and the arrow.
const ROLE_ICON_ROWS := {"attacker": 0, "defender": 1, "support": 2}
## What each role does, for the card that right-clicking the Role row brings up.
const ROLE_TEXTS := {
	"attacker": "Roams farther from you to hunt enemies down.",
	"defender": "Stays close and guards you, between you and the biggest group. Slows the enemies it touches %d%% more than others.",
	"support": "Keeps by you and shoots from afar. Stands still to shoot.",
}
## The role's share of its weight in Hold (allies.defend.role).
const ROLE_DEFEND := "Holds with %d%% of its weight."
## The tooltip of Hold on the creature card: what it is, what this one stops
## (hold_examples()), what raises it and what is never stopped.
const HOLD_TIP := "Hold: the Hit Points of enemies stopped at once. The rest are only slowed."
const HOLD_GROWS := "Grows with the stack's count, Hit Points and Defense (the Hero's too). Defenders hold most, Attackers less, Support nothing."
const HOLD_NEVER := "Never stopped: bosses, blue and red stacks, bank guards, castle defenders."
## The lines of hold_examples(): the heading with the Hold, a level's line, and
## the line for the levels it can't stop.
const HOLD_STOPS := "Hold %s stops about:"
const HOLD_LEVEL := "%s creatures of level %d"
const HOLD_ONE := "1 creature of level %d"
const HOLD_TOO_STRONG := "Level %d and up: only slowed"
const ROLE_RULE := "Shooters are Support. Others are Attackers with more Attack than Defense and Defenders with more Defense."
const GROWTH_RULE := "How many more join you each Week of a run. Forts, Citadels, Castles and the creature's horde building add to it."
const DESCRIPTION := Rect2(22, 233, 254, 42)
## The room kept above and below the lines together, as two lines have in the
## art's box, so more lines don't touch the buttons or the frame.
const DESCRIPTION_MARGIN := 10.0
## Where the art is cut to make room for more lines, and the band above the cut
## (red sides, plain middle) repeated to fill the room.
const GROW_AT := 246.0
const GROW_BAND := 10.0
## The part under the cut without its bare leather, which is laid under it anew:
## the box it is cut from, inside the red frame (as in tools/importer/asset_map.json), and the
## leather's pixel in the art's top left corner.
const FOOT := "ui/creature_card_foot"
const LEATHER := "ui/leather"
const LEATHER_BOX := Rect2(14, 246, 270, 34)
const LEATHER_AT := Vector2i(226, 135)
## A window's OK button, at the right of the description, and the room between them.
const OK := Rect2(230, 235, 48, 40)
const OK_GAP := 6.0
## The art's last three boxes, HoMM3's for the spells on the stack, each the
## size of a small spell picture; and the room for the seconds left, at a box's foot.
const EFFECT_BOXES: Array[Vector2] = [Vector2(127, 186), Vector2(179, 186), Vector2(231, 186)]
const EFFECT_SIZE := Vector2(48, 36)
const EFFECT_TIME_HEIGHT := 12.0
## The art's first two boxes, HoMM3's for the stack's morale and its luck.
const MORALE_BOX := Rect2(20, 186, 48, 42)
const LUCK_BOX := Rect2(73, 186, 48, 42)

## What the card says, for tests: row name -> value, and the lines below.
var values: Dictionary[String, String] = {}
var description := ""
## The names of what its boxes show on the stack, in their order.
var effects: Array[String] = []
## The Role and Growth rows: right-click one for what it means.
var role_row: Control
var growth_row: Control
var _text: TermText
var _ok: HommButton
## Pixels added to the art's height for lines that don't fit.
var _grown := 0.0
var _pieces: Array[Control] = []


## stats is the Hero's in a run, null in town. ally, the army's stack of the
## creature in a run: the rows show what it fights with now (spells, skills,
## artifacts, a specialty), its damage times Offense or Archery. growth: what
## the stack gains a Week in this run (AllyManager.growth_of); below 0, the Town's.
func _init(town_id: String, creature_id: String, stats: StatBlock = null, ally: Ally = null, growth := -1.0) -> void:
	super(ART, SIZE)
	var data := find(town_id, creature_id)
	label(TITLE, data.get("name", creature_id.capitalize()), &"HommHeading")
	add_child(stage(town_id, creature_id, STAGE, standing_at(creature_id)))
	if data.is_empty():
		return

	var attack := stats.get_stat("attack") if stats != null else 0.0
	var defense := stats.get_stat("defense") if stats != null else 0.0
	var base_damage := Vector2(data["dmg_min"], data["dmg_max"])
	var damage := base_damage
	var speed := float(data["speed"])
	if growth < 0.0:
		growth = AllyGrowth.weekly(town_id, int(data["level"]))
	if ally != null:
		attack = ally.attack_now() - float(data["att"])
		defense = ally.defense_now() - float(data["def"])
		damage = ally.damage_range()
		speed = ally.speed_points()
	values = {
		"Attack": _with_bonus(data["att"], attack), "Defense": _with_bonus(data["def"], defense),
		"Damage": damage_with_bonus(base_damage, damage),
		"Role": AllyManager.role_for(data).capitalize(),
		"Growth": "+%s" % AllyGrowth.text(growth),
		"Speed": _with_bonus(data["speed"], speed - float(data["speed"])),
	}
	if "ranged" in data["flags"]:
		values["Shots"] = UIText.t("No limit")
	for i in ROW_NAMES.size():
		var name := ROW_NAMES[i]
		if not values.has(name):
			continue
		var rect := Rect2(ROW.position + Vector2(0, ROWS_TOP + i * ROW_STEP), ROW.size)
		label(rect, _row_name(name, values[name]), &"HommOutlinedLabel", HORIZONTAL_ALIGNMENT_LEFT)
		label(rect, values[name], &"HommOutlinedLabel", HORIZONTAL_ALIGNMENT_RIGHT)
	_add_role_icon(AllyManager.role_for(data))
	role_row = _row_spot(ROW_NAMES.find("Role"), role_card.bind(data))
	growth_row = _row_spot(ROW_NAMES.find("Growth"), growth_card.bind(town_id, data, growth))

	_text = TermText.new()
	add_child(_text)
	_text.position = DESCRIPTION.position
	_text.size = DESCRIPTION.size
	_describe(data, defense, ally)
	description = _text.text
	if ally != null:
		show_effects(ally.effects_now())


# A row's name, shortened while it would run into the value beside it.
static func _row_name(name: String, value: String) -> String:
	var font := UIKit.theme().get_font("font", &"HommOutlinedLabel")
	var font_size := UIKit.theme().get_font_size("font_size", &"HommOutlinedLabel")
	if font == null:
		return name
	var room := ROW.size.x - ROW_GAP - font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var names: Array = [name]
	names.append_array(ROW_SHORT.get(name, []))
	for each: String in names:
		if font.get_string_size(each, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= room:
			return each
	return names[-1]


## What the creature's role is and does.
static func role_card(data: Dictionary) -> HommWindow:
	var role := AllyManager.role_for(data)
	var text := UIText.t(ROLE_TEXTS.get(role, ""))
	if "%d" in text:
		text = text % roundi((float(AllyManager.rules()["defender_slow_bonus"]) - 1.0) * 100.0)
	var share := float(AllyManager.rules()["defend"]["role"].get(role, 0.0))
	return InfoCards.card("Role: %s" % role.capitalize(), null,
			[text, UIText.t(ROLE_DEFEND) % roundi(share * 100.0), UIText.t(ROLE_RULE)])


## How many of the creature join each Week (growth), and which buildings give
## that; the rest of it is the Hero's. No buildings for one that doesn't grow.
static func growth_card(town_id: String, data: Dictionary, growth: float) -> HommWindow:
	var tier := int(data["level"])
	var lines: Array = [UIText.t(GROWTH_RULE)]
	var rows: Array[Array] = []
	for source: Dictionary in (AllyGrowth.sources(town_id, tier) if growth > 0.0 else []):
		lines.append([source["name"], "+" + AllyGrowth.text(source["amount"])])
		rows.append(["", "+" + AllyGrowth.text(source["amount"])])
	var heros := growth - AllyGrowth.weekly(town_id, tier)
	if heros > 0.005:
		lines.append([UIText.t("Specialty and artifacts"), "+" + AllyGrowth.text(heros)])
		rows.append(["", "+" + AllyGrowth.text(heros)])
	lines.append(AllyGrowth.part_note(rows))
	return InfoCards.card(UIText.t("Growth: +%s each Week") % AllyGrowth.text(growth), null, lines)


# The swords, shield or arrow from the art's own rows, over the Role row's icon.
func _add_role_icon(role: String) -> void:
	if not ROLE_ICON_ROWS.has(role) or not AssetDB.has_texture(ART):
		return
	var icon := TextureRect.new()
	icon.texture = _region(AssetDB.get_texture(ART), Rect2(ROW_ICON.position
			+ Vector2(0, int(ROLE_ICON_ROWS[role]) * ROW_STEP), ROW_ICON.size))
	icon.position = ROW_ICON.position + Vector2(0, ROW_NAMES.find("Role") * ROW_STEP)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(icon)


# A row, icon and all, that brings up a card on right-click.
func _row_spot(index: int, content: Callable) -> Control:
	var spot := Control.new()
	spot.position = Vector2(ROW_ICON.position.x, ROWS_TOP + index * ROW_STEP)
	spot.size = Vector2(ROW.end.x - ROW_ICON.position.x, ROW.size.y)
	add_child(spot)
	InfoPopup.attach(spot, content)
	return spot


## The stack's morale (x) and luck (y) in the art's two boxes, as HoMM3 shows
## them: its picture of one to three symbols, and past that the number too.
func show_morale_luck(values_now: Vector2i) -> void:
	for pair: Array in [["morale", MORALE_BOX, values_now.x], ["luck", LUCK_BOX, values_now.y]]:
		var kind: String = pair[0]
		var box: Rect2 = pair[1]
		var value: int = pair[2]
		values[kind.capitalize()] = "%+d" % value
		var icon := TextureRect.new()
		# Past three, the picture of one symbol leaves room for the number.
		var past := absi(value) > MoraleLuck.LIMIT
		icon.texture = AssetDB.get_texture(MoraleLuck.icon(kind, signi(value) if past else value))
		icon.modulate = MoraleLuck.icon_tint(kind, value)
		icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		icon.position = box.position
		icon.size = box.size
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(icon)
		if past:
			label(Rect2(box.position + Vector2(0.0, box.size.y - 17.0), Vector2(box.size.x - 3.0, 15.0)),
					"%+d" % value, &"HommOutlinedLabel", HORIZONTAL_ALIGNMENT_RIGHT)


## What is on the stack now (Ally.effects_now()) in the art's three boxes: each
## one's picture with the seconds it has left, none for one that lasts the run.
## With more than three, the last box counts the rest at its top ("+2").
func show_effects(effects_now: Array[Dictionary]) -> void:
	effects.clear()
	for i in mini(effects_now.size(), EFFECT_BOXES.size()):
		var effect := effects_now[i]
		var at := EFFECT_BOXES[i]
		effects.append(String(effect["name"]))
		if AssetDB.has_texture(effect["picture"]):
			picture(effect["picture"], at)
		else:
			label(Rect2(at, EFFECT_SIZE), effect["name"], &"HommStackCount")
		var foot := Rect2(at + Vector2(0.0, EFFECT_SIZE.y - EFFECT_TIME_HEIGHT),
				Vector2(EFFECT_SIZE.x - 2.0, EFFECT_TIME_HEIGHT))
		var rest := effects_now.size() - EFFECT_BOXES.size()
		if i == EFFECT_BOXES.size() - 1 and rest > 0:
			label(Rect2(at + Vector2(0.0, 1.0), foot.size), "+%d" % rest, &"HommStackCount", HORIZONTAL_ALIGNMENT_RIGHT)
		if effect["left"] != INF:
			label(foot, str(ceili(effect["left"])), &"HommStackCount", HORIZONTAL_ALIGNMENT_RIGHT)


## Adds a window's OK button beside the description, which gets narrower.
func add_ok(hint: String) -> HommButton:
	_ok = image_button("ui/exit", "OK", OK, hint)
	if _text != null:
		_text.size.x = OK.position.x - OK_GAP - DESCRIPTION.position.x
		_fit_text()
	return _ok


## Adds a line under the description, such as Necromancy's tally.
func add_note(line: String) -> void:
	if _text == null or line.is_empty():
		return
	_text.add("\n" + line)
	description = _text.text
	_fit_text()


# Lines are measured with the window's font, known once it is in the tree.
func _ready() -> void:
	if _text != null:
		_fit_text()


# The red-framed middle grows to hold every line, the bottom border moving down.
func _fit_text() -> void:
	if not is_inside_tree():
		return
	var needed := _text.content_height()
	var extra := maxf(ceilf(needed + DESCRIPTION_MARGIN - DESCRIPTION.size.y), 0.0)
	if extra <= _grown:
		return
	_grown = extra
	_text.size.y = DESCRIPTION.size.y + extra
	size = SIZE + Vector2(0.0, extra)
	custom_minimum_size = size
	if _ok != null:
		_ok.position.y = OK.position.y + extra
	var art := get_child(0) as TextureRect
	if art == null:
		var panel := get_child(0) as Control
		if panel != null:
			panel.size = size
		return
	for piece in _pieces:
		piece.queue_free()
	_pieces.clear()
	var texture: Texture2D = AssetDB.get_texture(ART)
	art.texture = _region(texture, Rect2(0.0, 0.0, SIZE.x, GROW_AT))
	var band := TextureRect.new()
	band.texture = _region(texture, Rect2(0.0, GROW_AT - GROW_BAND, SIZE.x, GROW_BAND))
	band.stretch_mode = TextureRect.STRETCH_TILE
	band.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	band.position = Vector2(0.0, GROW_AT)
	band.size = Vector2(SIZE.x, extra)
	var bottom := TextureRect.new()
	var pieces: Array[Control] = [bottom, band]
	if AssetDB.has_texture(FOOT) and AssetDB.has_texture(LEATHER):
		texture = AssetDB.get_texture(FOOT)
		var under := LEATHER_BOX.grow_side(SIDE_BOTTOM, extra)
		pieces.insert(1, UIKit.tiled(LEATHER, under, LEATHER_AT + Vector2i(under.position)))
	bottom.texture = _region(texture, Rect2(0.0, GROW_AT, SIZE.x, SIZE.y - GROW_AT))
	bottom.position = Vector2(0.0, GROW_AT + extra)
	# Each goes in under the one before: the foot on top.
	for piece: Control in pieces:
		piece.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(piece)
		move_child(piece, 1)
		_pieces.append(piece)


# A part of a picture.
static func _region(texture: Texture2D, rect: Rect2) -> AtlasTexture:
	var atlas := AtlasTexture.new()
	atlas.atlas = texture
	atlas.region = rect
	return atlas


## The creature's entry, or {} when the Town has no such creature.
static func find(town_id: String, creature_id: String) -> Dictionary:
	for creature: Dictionary in ContentFilter.creatures(town_id):
		if creature["id"] == creature_id:
			return creature
	return {}


## Where the creature's feet stand on the card's stage: FEET, or as much lower
## as the stage has room for when its head would be cut (the Psychic Elemental's).
static func standing_at(creature_id: String) -> Vector2:
	var frames := AssetDB.get_frames("creature/" + creature_id)
	var anchor: Vector2 = frames.get_meta("anchors", {}).get("idle", Vector2.ZERO)
	var above := 0.0
	var below := 0.0
	for i in frames.get_frame_count("idle"):
		var frame := frames.get_frame_texture("idle", i) as AtlasTexture
		if frame == null or anchor == Vector2.ZERO:
			return FEET
		above = maxf(above, anchor.y - frame.margin.position.y)
		below = maxf(below, frame.margin.position.y + frame.region.size.y - anchor.y)
	var lowest := STAGE.size.y - STAGE_EDGE - below
	return Vector2(FEET.x, clampf(above + STAGE_EDGE, FEET.y, maxf(lowest, FEET.y)))


## The creature, animated, in front of its Town's backdrop.
static func stage(town_id: String, creature_id: String, rect: Rect2, feet: Vector2) -> Control:
	var window := Control.new()
	window.position = rect.position
	window.size = rect.size
	window.clip_contents = true
	window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var back_id := "town/%s/creature_bg" % town_id
	if AssetDB.has_texture(back_id):
		var back := TextureRect.new()
		back.texture = AssetDB.get_texture(back_id)
		back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		window.add_child(back)
	var frames := AssetDB.get_frames("creature/" + creature_id)
	var sprite := AnimatedSprite2D.new()
	sprite.sprite_frames = frames
	sprite.centered = false
	var frame_size := frames.get_frame_texture("idle", 0).get_size()
	var anchors: Dictionary = frames.get_meta("anchors", {})
	sprite.offset = -(anchors.get("idle", frame_size / 2.0) as Vector2)
	sprite.position = feet
	sprite.autoplay = "idle"
	window.add_child(sprite)
	return window


## A damage range as the Damage row shows it, "2 - 3", with one decimal where
## a bonus leaves a fraction ("2.5 - 3.8"); one number when both ends are alike
## (an Angel's "50").
static func damage_text(damage: Vector2) -> String:
	var low := InfoCards.short_number(snappedf(damage.x, 0.1))
	var high := InfoCards.short_number(snappedf(damage.y, 0.1))
	return low if low == high else "%s - %s" % [low, high]


## The Damage row: the creature's own range, and what it deals now in brackets
## when that differs, as Attack and Defense show theirs ("2-3 (2.5-3.8)").
static func damage_with_bonus(base: Vector2, now: Vector2) -> String:
	if base.is_equal_approx(now):
		return damage_text(base)
	return "%s (%s)" % [damage_text(base).replace(" - ", "-"), damage_text(now).replace(" - ", "-")]


# "5", or "5 (8)" with a bonus.
func _with_bonus(base: float, bonus: float) -> String:
	if is_zero_approx(bonus):
		return str(int(base))
	return "%d (%s)" % [int(base), InfoCards.short_number(base + bonus)]


# Writes how it fights here: its abilities, each with a tooltip of what it
# does, its Hold (the whole stack's with ally, else one creature's) and how
# much it slows.
func _describe(data: Dictionary, hero_defense: float, ally: Ally = null) -> void:
	var rules := AllyManager.rules()
	var role := AllyManager.role_for(data)
	var bonus: float = rules["defender_slow_bonus"] if role == "defender" else 1.0
	var slow: float = (data["def"] + hero_defense) * rules["slow_per_defense"] * bonus
	if ally != null:
		slow = ally.slow_strength()
	var most: Variant = JsonFile.load_field(AllyManager.BALANCE_PATH, "enemy_behavior")
	if most is Dictionary:
		slow = minf(slow, most["max_slow"])
	var abilities := AllyAbilities.terms(data["id"])
	# The role has a row of its own.
	if "flying" in data["flags"]:
		_text.add("Flies." if abilities.is_empty() else "Flies. ")
	if not abilities.is_empty():
		_add_terms(abilities)
		_text.add(".")
	var weight := ally.defend() if ally != null \
			else AllyManager.defend_weight(data, 1.0, float(data["def"]) + hero_defense)
	if not _text.text.is_empty():
		_text.add("\n")
	if weight > 0.0:
		_text.add_term(UIText.t("Hold"), "\n\n".join([UIText.t(HOLD_TIP),
				hold_examples(weight, int(data["level"])), UIText.t(HOLD_GROWS), UIText.t(HOLD_NEVER)]))
		var line := UIText.t(": %s. Slows enemies %d%%.") if ally != null \
				else UIText.t(": %s a creature. Slows enemies %d%%.")
		_text.add(line % [Necromancy.grouped(roundi(weight)), roundi(slow * 100.0)])
	else:
		_text.add(UIText.t("Slows enemies %d%%.") % roundi(slow * 100.0))
	# What it does when it comes against the Hero (EnemyAbilities).
	var as_enemy := EnemyAbilities.terms(data["id"])
	if not as_enemy.is_empty():
		var around := UIText.t("As an enemy: %s.").split("%s")
		_text.add("\n" + around[0])
		_add_terms(as_enemy)
		_text.add(around[-1] if around.size() > 1 else "")


## What a Hold stops, in creatures of each level: "Hold 53 stops about: 10 level
## 1 creatures, 3 level 2 ...", by the middle Hit Points of HoMM3's creatures of
## the level (an enemy weighs its Hit Points), up to the last level the stack
## may stop (allies.defend.levels_above past its own) and can.
static func hold_examples(hold: float, level: int) -> String:
	var by_level: Dictionary[int, Array] = {}
	for creature: Dictionary in ContentFilter.all_creatures():
		if not by_level.has(int(creature["level"])):
			by_level[int(creature["level"])] = []
		by_level[int(creature["level"])].append(float(creature["hp"]))
	var lines: Array[String] = [UIText.t(HOLD_STOPS) % Necromancy.grouped(roundi(hold))]
	var levels := by_level.keys()
	levels.sort()
	var top := level + int(AllyManager.rules()["defend"]["levels_above"])
	for enemy_level: int in levels:
		var points: Array = by_level[enemy_level]
		points.sort()
		var stopped := floori(hold / float(points[points.size() / 2])) if enemy_level <= top else 0
		if stopped < 1:
			lines.append(UIText.t(HOLD_TOO_STRONG) % enemy_level)
			break
		lines.append(UIText.t(HOLD_ONE) % enemy_level if stopped == 1 else UIText.t(HOLD_LEVEL) % [Necromancy.grouped(stopped), enemy_level])
	return "\n".join(lines)


# Abilities as [name, what it does] pairs, each name with its tooltip, with
# commas between.
func _add_terms(abilities: Array) -> void:
	for i in abilities.size():
		if i > 0:
			_text.add(", ")
		_text.add_term(abilities[i][0], abilities[i][1])
