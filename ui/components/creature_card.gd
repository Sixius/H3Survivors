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
	"defender": "Stays close and guards you, between you and the thickest crowd. Slows the enemies it touches %d%% more than others.",
	"support": "Keeps by you and shoots from afar. Stands still to shoot.",
}
## The role's share of its weight in Hold (allies.defend.role).
const ROLE_DEFEND := "Holds with %d%% of its weight."
## The tooltip of Hold on the creature card: what it stops and what raises it.
const HOLD_TIP := "Hold: how many enemies a stack can stop.\n\nEnemies touching it are stopped while their Hit Points together are below its Hold. The rest are only slowed.\n\nHold grows with the number of creatures, their Hit Points and their Defense (the Hero's Defense included). Defenders hold the most, Attackers less, Support not at all.\n\nBosses, blue and red stacks, bank guards and castle defenders are never stopped, only slowed."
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
## Where a window with a button puts it: over the last of the art's five boxes.
const OK := Rect2(232, 185, 48, 40)

## What the card says, for tests: row name -> value, and the lines below.
var values: Dictionary[String, String] = {}
var description := ""
## The Role and Growth rows: right-click one for what it means.
var role_row: Control
var growth_row: Control
var _text: TermText
## Pixels added to the art's height for lines that don't fit.
var _grown := 0.0
var _pieces: Array[Control] = []


## stats is the Hero's in a run, null in town. ally, the army's stack of the
## creature in a run: the rows show what it fights with now (spells, skills,
## artifacts, a specialty), its damage times Offense or Archery.
func _init(town_id: String, creature_id: String, stats: StatBlock = null, ally: Ally = null) -> void:
	super(ART, SIZE)
	var data := find(town_id, creature_id)
	label(TITLE, data.get("name", creature_id.capitalize()), &"HommHeading")
	add_child(stage(town_id, creature_id, STAGE, FEET))
	if data.is_empty():
		return

	var attack := stats.get_stat("attack") if stats != null else 0.0
	var defense := stats.get_stat("defense") if stats != null else 0.0
	var base_damage := Vector2(data["dmg_min"], data["dmg_max"])
	var damage := base_damage
	var speed := float(data["speed"])
	if ally != null:
		attack = ally.attack_now() - float(data["att"])
		defense = ally.defense_now() - float(data["def"])
		damage = ally.damage_range()
		speed = ally.speed_points()
	values = {
		"Attack": _with_bonus(data["att"], attack), "Defense": _with_bonus(data["def"], defense),
		"Damage": damage_with_bonus(base_damage, damage),
		"Role": AllyManager.role_for(data).capitalize(),
		"Growth": "+%s" % AllyGrowth.text(AllyGrowth.weekly(town_id, int(data["level"]))),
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
	growth_row = _row_spot(ROW_NAMES.find("Growth"), growth_card.bind(town_id, data))

	_text = TermText.new()
	add_child(_text)
	_text.position = DESCRIPTION.position
	_text.size = DESCRIPTION.size
	_describe(data, defense, ally)
	description = _text.text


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
	var text: String = ROLE_TEXTS.get(role, "")
	if "%d" in text:
		text = text % roundi((float(AllyManager.rules()["defender_slow_bonus"]) - 1.0) * 100.0)
	var share := float(AllyManager.rules()["defend"]["role"].get(role, 0.0))
	return InfoCards.card("Role: %s" % role.capitalize(), null,
			[text, UIText.t(ROLE_DEFEND) % roundi(share * 100.0), UIText.t(ROLE_RULE)])


## How many of the creature join each Week, and which buildings give that.
static func growth_card(town_id: String, data: Dictionary) -> HommWindow:
	var tier := int(data["level"])
	var lines: Array = [UIText.t(GROWTH_RULE)]
	var rows: Array[Array] = []
	for source: Dictionary in AllyGrowth.sources(town_id, tier):
		lines.append([source["name"], "+" + AllyGrowth.text(source["amount"])])
		rows.append(["", "+" + AllyGrowth.text(source["amount"])])
	lines.append(AllyGrowth.part_note(rows))
	return InfoCards.card(UIText.t("Growth: +%s each Week") % AllyGrowth.text(AllyGrowth.weekly(town_id, tier)), null, lines)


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
	bottom.texture = _region(texture, Rect2(0.0, GROW_AT, SIZE.x, SIZE.y - GROW_AT))
	bottom.position = Vector2(0.0, GROW_AT + extra)
	for piece: TextureRect in [band, bottom]:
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
## a bonus leaves a fraction ("2.5 - 3.8").
static func damage_text(damage: Vector2) -> String:
	var low := InfoCards.short_number(snappedf(damage.x, 0.1))
	var high := InfoCards.short_number(snappedf(damage.y, 0.1))
	return "%s - %s" % [low, high]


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
		_text.add_term(UIText.t("Hold"), UIText.t(HOLD_TIP))
		var line := UIText.t(": %s. Slows the enemies it touches by %d%%.") if ally != null \
				else UIText.t(": %s a creature. Slows the enemies it touches by %d%%.")
		_text.add(line % [InfoCards.short_number(roundf(weight)), roundi(slow * 100.0)])
	else:
		_text.add(UIText.t("Slows enemies it touches by %d%%.") % roundi(slow * 100.0))
	# What it does when it comes against the Hero (EnemyAbilities).
	var as_enemy := EnemyAbilities.terms(data["id"])
	if not as_enemy.is_empty():
		var around := UIText.t("As an enemy: %s.").split("%s")
		_text.add("\n" + around[0])
		_add_terms(as_enemy)
		_text.add(around[-1] if around.size() > 1 else "")


# Abilities as [name, what it does] pairs, each name with its tooltip, with
# commas between.
func _add_terms(abilities: Array) -> void:
	for i in abilities.size():
		if i > 0:
			_text.add(", ")
		_text.add_term(abilities[i][0], abilities[i][1])
