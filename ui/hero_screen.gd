extends Control
## HoMM3's hero screen, during a run: stats and secondary skills on the left,
## worn artifacts and the spell book on the figure, and the army below. What the
## original has and this game doesn't is left as empty boxes. Every filled box
## tells about itself while "info" is held. Set it up before adding it.

signal closed

const CREATURE_WINDOW := preload("res://ui/creature_window.gd")
const SPELL_BOOK := preload("res://ui/spell_book.gd")
const ART := "ui/hero_screen"
const SIZE := Vector2(672, 586)
## Its places are in data/window_layouts.json (WindowLayout), window "hero_screen".
const LAYOUT := "hero_screen"

## Where things are on the art.
static var PORTRAIT: Rect2:
	get: return WindowLayout.rect(LAYOUT, "portrait")
static var NAME: Rect2:
	get: return WindowLayout.rect(LAYOUT, "name")
static var CLASS_LINE: Rect2:
	get: return WindowLayout.rect(LAYOUT, "class_line")
## What the Hero's Town's Ultimate Upgrades add, under the class in the same box.
static var TOWN_UPGRADES: Rect2:
	get: return WindowLayout.rect(LAYOUT, "town_upgrades")
## How far the name and the class move up to make room for it.
const NAME_RAISE := 6.0
const CLASS_RAISE := 9.0
const PRIMARY_LEFT := 32.0
const PRIMARY_STEP := 70.0
const PRIMARY_NAME_TOP := 89.0
const PRIMARY_ICON_TOP := 111.0
const PRIMARY_VALUE_TOP := 156.0
static var PRIMARY_ICON: Vector2:
	get: return WindowLayout.size(LAYOUT, "primary_icon")
static var SPECIALTY: Vector2:
	get: return WindowLayout.point(LAYOUT, "specialty")
static var EXPERIENCE: Vector2:
	get: return WindowLayout.point(LAYOUT, "experience")
static var MANA: Vector2:
	get: return WindowLayout.point(LAYOUT, "mana")
## A picture with two lines beside it.
static var BOX: Vector2:
	get: return WindowLayout.size(LAYOUT, "box")
const SKILL_COLUMNS: Array[float] = [18, 162]
## The art's morale and luck boxes.
static var MORALE_BOX: Rect2:
	get: return WindowLayout.rect(LAYOUT, "morale_box")
static var LUCK_BOX: Rect2:
	get: return WindowLayout.rect(LAYOUT, "luck_box")
const SKILLS_TOP := 276.0
const SKILL_STEP := 48.0
## The art's four rows of two. A Hero has six skills, or up to eight with the
## research of the Town's Mage Guild.
const SKILL_SLOTS := 8
## In the art's fourth row of skills: its first box, or its second when a
## seventh skill has the first.
static var HIT_POINTS: Vector2:
	get: return WindowLayout.point(LAYOUT, "hit_points")
## With eight skills: in the empty stretch under the backpack.
static var HIT_POINTS_SPARE: Vector2:
	get: return WindowLayout.point(LAYOUT, "hit_points_spare")
## Pixels the words of the spare place's Hit Points stand lower than in an art box.
const HIT_POINTS_SPARE_DROP := 4.0
## The art's boxes on the figure, by the slots in artifacts.json.
const WORN := {
	"head": [Vector2(444, 22)], "neck": [Vector2(444, 72)], "torso": [Vector2(444, 122)],
	"shoulders": [Vector2(502, 233)], "right_hand": [Vector2(318, 60)], "left_hand": [Vector2(496, 175)],
	"ring": [Vector2(366, 60), Vector2(545, 175)], "feet": [Vector2(450, 287)],
	"misc": [Vector2(318, 135), Vector2(334, 186), Vector2(350, 237), Vector2(366, 288), Vector2(316, 288)],
}
## The original's war machine boxes on the figure (VCMI's slot spots, moved as
## the other boxes are).
const WAR_MACHINES := {"ballista": Vector2(499, 22), "ammo_cart": Vector2(545, 22),
		"first_aid_tent": Vector2(545, 68), "catapult": Vector2(545, 114)}
static var SLOT: Vector2:
	get: return WindowLayout.size(LAYOUT, "slot")
## The padlock HoMM3 draws in a slot a combination artifact locks.
const LOCK_ART := "ui/artifact_lock"
## The art's backpack row under the figure, and the arrows either side.
static var BACKPACK_AT: Vector2:
	get: return WindowLayout.point(LAYOUT, "backpack_at")
const BACKPACK_STEP := 46.0
const BACKPACK_SLOTS := 5
static var BACKPACK_BACK: Rect2:
	get: return WindowLayout.rect(LAYOUT, "backpack_back")
static var BACKPACK_ON: Rect2:
	get: return WindowLayout.rect(LAYOUT, "backpack_on")
## The number of copies of a backpack artifact, in its box's lower right corner.
static var BACKPACK_COUNT: Rect2:
	get: return WindowLayout.rect(LAYOUT, "backpack_count")
## Over the backpack's first boxes, clear of the figure's foot: what they are, as nothing there can be clicked.
static var BACKPACK_TITLE: Rect2:
	get: return WindowLayout.rect(LAYOUT, "backpack_title")
const BACKPACK_TEXT := "Found this run"
## In the row under the backpack, beside the Hit Points' spare place: what
## enemy creatures have left on the Hero (HeroEffects), a line each.
static var EFFECTS: Rect2:
	get: return WindowLayout.rect(LAYOUT, "effects")
static var BOOK: Rect2:
	get: return WindowLayout.rect(LAYOUT, "book")
static var FLAG: Vector2:
	get: return WindowLayout.point(LAYOUT, "flag")
static var HERO_LIST: Rect2:
	get: return WindowLayout.rect(LAYOUT, "hero_list")
static var ARMY_AT: Vector2:
	get: return WindowLayout.point(LAYOUT, "army_at")
const ARMY_STEP := 66.0
static var ARMY_SIZE: Vector2:
	get: return WindowLayout.size(LAYOUT, "army_size")
const ARMY_SLOTS := 7
const ARMY_COUNT_HEIGHT := 16.0
## Between the count and its plate's sides.
const ARMY_COUNT_PADDING := 3.0
static var EXIT: Rect2:
	get: return WindowLayout.rect(LAYOUT, "exit")
## In the empty red stretch right of the army.
static var ARTIFACTS_BUTTON: Rect2:
	get: return WindowLayout.rect(LAYOUT, "artifacts_button")
static var STATUS: Rect2:
	get: return WindowLayout.rect(LAYOUT, "status")

## For tests: the hotspots, in the order of what they show.
var primary_spots: Array[ChoiceIcon] = []
var skill_spots: Array[ChoiceIcon] = []
## Morale and Luck.
var mood_spots: Array[ChoiceIcon] = []
var army_spots: Array[ChoiceIcon] = []
var artifact_spots: Array[ChoiceIcon] = []
var backpack_spots: Array[ChoiceIcon] = []
## The specialty box: both specialties with a Secondary Hero.
var specialty_spot: ChoiceIcon
var exit_button: HommButton
var book_button: ChoiceIcon
## Opens the Hero's Town's artifact collection.
var artifacts_button: HommButton
## The collection while open over this screen, else null.
var artifacts_screen: Control

var _hero: Hero
var _experience: ExperienceManager
var _allies: AllyManager
var _window: ArtWindow
## What centres the window; rebuild() puts a new one in it.
var _center: Control
## The backpack row, redrawn when it scrolls.
var _backpack: Control
## The backpack's arrows by the way they scroll, -1 or 1; none while all fits.
var _backpack_arrows: Dictionary[int, HommButton] = {}
var _backpack_from := 0


## The run's Hero, levels and army.
func setup(hero: Hero, experience: ExperienceManager, allies: AllyManager) -> void:
	_hero = hero
	_experience = experience
	_allies = allies


# Builds the window; OK takes the keyboard.
func _ready() -> void:
	_center = UIKit.center_window(self)
	_build_window()
	exit_button.grab_focus()


## Builds the screen afresh, as after what is worn changes: the stats change too.
func rebuild() -> void:
	_window.queue_free()
	_center.remove_child(_window)
	_build_window()
	exit_button.grab_focus()


# The window and every part of it, from the header to the buttons.
func _build_window() -> void:
	primary_spots.clear()
	skill_spots.clear()
	mood_spots.clear()
	army_spots.clear()
	artifact_spots.clear()
	backpack_spots.clear()
	_window = ArtWindow.new(ART, SIZE)
	_center.add_child(_window)

	_build_header()
	_build_primary()
	_build_specialty()
	_build_values()
	_build_morale_luck()
	_build_skills()
	# Along the primary skills, and down to what stands under them.
	var beside: Array = [specialty_spot] if is_instance_valid(specialty_spot) else []
	UIKit.link_focus(primary_spots + beside + mood_spots)
	_build_book()
	_build_artifacts()
	_backpack = Control.new()
	_backpack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_window.add_child(_backpack)
	_build_backpack()
	_build_effects()
	_build_hero_list()
	_build_army()
	_window.status_bar(STATUS)
	exit_button = _window.image_button("ui/exit", "OK", EXIT, UIText.t("Return to the game"))
	exit_button.pressed.connect(func() -> void: closed.emit())
	artifacts_button = HommButton.new("Artifacts", UIText.t("%s artifacts and presets (changed only before a run)")
			% ArtifactManager.town_name(_hero.town))
	artifacts_button.custom_minimum_size = ARTIFACTS_BUTTON.size
	artifacts_button.position = ARTIFACTS_BUTTON.position
	artifacts_button.size = ARTIFACTS_BUTTON.size
	artifacts_button.pressed.connect(open_artifacts)
	_window.add_child(artifacts_button)


## The Hero's Town's artifact collection (the stash kept between runs) and its
## presets, over this screen; its own Escape closes it.
func open_artifacts() -> Control:
	if artifacts_screen != null:
		return artifacts_screen
	# Loaded, not preloaded: the collection screen preloads this one.
	artifacts_screen = load("res://ui/artifacts_screen.gd").new()
	artifacts_screen.town_id = _hero.town
	artifacts_screen.in_run = true
	artifacts_screen.closed.connect(func() -> void:
		artifacts_screen.queue_free()
		artifacts_screen = null
		artifacts_button.grab_focus())
	UIKit.open_over(self, artifacts_screen)
	return artifacts_screen


# Escape, pause or the screen's own key closes it, unless the collection is open.
func _unhandled_input(event: InputEvent) -> void:
	if artifacts_screen != null:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause") \
			or event.is_action_pressed("hero_screen"):
		get_viewport().set_input_as_handled()
		closed.emit()


# The portrait, name, level and class.
func _build_header() -> void:
	var data := HeroData.find(_hero.hero_id)
	_picture("hero/%s/portrait" % _hero.hero_id, PORTRAIT)
	var name_at := NAME
	var class_at := CLASS_LINE
	if not UltimateUpgrades.bonus(_hero.town).is_empty():
		# The Town's line goes under them.
		name_at.position.y -= NAME_RAISE
		class_at.position.y -= CLASS_RAISE
		var line := _window.label(TOWN_UPGRADES, "")
		line.text = _town_line(line)
	_window.label(name_at, data.get("name", _hero.hero_id.capitalize()), &"HommTitle")
	_window.label(class_at, "Level %d %s" % [_experience.level, LevelUpPool.class_of(_hero).get("name", "")])


# "Town: +3 Attack, +1 Knowledge"; too long for the box, the four numbers in the
# order of the skills under it.
func _town_line(label: Label) -> String:
	var full := "Town: " + UltimateUpgrades.bonus_text(_hero.town)
	var font := label.get_theme_font("font")
	if font == null or font.get_string_size(full, HORIZONTAL_ALIGNMENT_LEFT, -1,
			label.get_theme_font_size("font_size")).x <= TOWN_UPGRADES.size.x:
		return full
	var points := UltimateUpgrades.bonus(_hero.town)
	return "Town: " + " / ".join(InfoCards.PRIMARY.keys().map(func(id: String) -> String:
		return "+%d" % int(points.get(id, 0))))


# The four primary skills.
func _build_primary() -> void:
	var primary := _hero.stats.primary_skills()
	for i in InfoCards.PRIMARY.size():
		var id: String = InfoCards.PRIMARY.keys()[i]
		var left := PRIMARY_LEFT + i * PRIMARY_STEP
		var column := Rect2(left - 14.0, PRIMARY_NAME_TOP, PRIMARY_STEP, 18.0)
		# The original's art only has room for "Power".
		_window.label(column, "Power" if id == "spell_power" else InfoCards.PRIMARY[id][0])
		var value := int(primary.get(id, 0))
		_window.label(Rect2(column.position.x, PRIMARY_VALUE_TOP, PRIMARY_STEP, 18.0), str(value))
		_picture("ui/primary/" + id, Rect2(Vector2(left, PRIMARY_ICON_TOP), PRIMARY_ICON))
		primary_spots.append(_spot(Rect2(Vector2(left, PRIMARY_ICON_TOP), PRIMARY_ICON), InfoCards.PRIMARY[id][0],
				InfoCards.primary.bind(id, value, _hero)))


# The specialty box; with a Secondary Hero, both specialties.
func _build_specialty() -> void:
	var found := _hero.skills.specialties()
	if found.is_empty():
		return
	var parts := _specialty_parts(found[0], found.size() == 1)
	if parts.is_empty():
		return
	if found.size() == 1:
		specialty_spot = _box(SPECIALTY, parts[0], "Specialty", parts[1], InfoCards.card.bind(
				"Specialty: %s" % parts[1], AssetDB.get_texture(parts[0]), parts[2]))
		return
	# Ultimate Heroes: the Secondary Hero's specialty counts as well; the box
	# names both, its card tells what each does now.
	var theirs := _specialty_parts(found[1], false)
	if theirs.is_empty():
		return
	var lines: Array = []
	for pair: Array in [[_hero.hero_id, parts], [_hero.secondary_id, theirs]]:
		var who: String = HeroData.find(pair[0]).get("name", "")
		lines.append(InfoCards.KEYWORD_OPEN + "%s: %s" % [who, pair[1][1]] + InfoCards.KEYWORD_CLOSE)
		lines.append_array(pair[1][2])
	# Said once for both.
	if _grows_with_level(found[0]) or _grows_with_level(found[1]):
		lines.append(SkillManager.level_note())
	# One name a line: both don't fit on one.
	specialty_spot = _box(SPECIALTY, parts[0], parts[1], theirs[1],
			InfoCards.card.bind(UIText.t("Specialties"), AssetDB.get_texture(parts[0]), lines))
	specialty_spot.hint = UIText.t("Specialties: %s, %s") % [parts[1], theirs[1]]


# A specialty as [art id, name, lines on what it does now], or [] for one unknown.
# With noted, one that grows with the Hero's level also tells how late levels count.
func _specialty_parts(entry: Dictionary, noted := true) -> Array:
	var parts := _specialty_told(entry)
	var note := SkillManager.level_note()
	if noted and not parts.is_empty() and not note.is_empty() and _grows_with_level(entry):
		parts[2] = (parts[2] as Array) + [note]
	return parts


# Whether the specialty gets stronger as the Hero levels.
func _grows_with_level(entry: Dictionary) -> bool:
	return entry.has("per_level") or entry.has("creature")


# A specialty as [picture, title, lines], with the numbers of the Hero's level now;
# [] for one whose subject isn't in the game.
func _specialty_told(entry: Dictionary) -> Array:
	var mult := roundi((_hero.skills.specialty_mult_of(entry) - 1.0) * 100.0)
	if entry.has("spell"):
		var spell := SpellData.find(entry["spell"])
		var title: String = spell.get("name", String(entry["spell"]).capitalize())
		var text := UIText.t("Your %s does more damage as you level, most against weak creatures.")
		if spell.get("target", "") == "allies":
			text = UIText.t("Your %s grows stronger on your creatures as you level, most on weak ones.")
		elif spell.get("target", "") == "hero":
			text = UIText.t("Your %s grows stronger as you level.")
		elif spell.get("behavior", "") == "effect":
			text = UIText.t("Your %s hinders enemies more as you level, most weak creatures.")
		return ["spell/" + String(entry["spell"]), title, [text % title]]
	if entry.has("stat"):
		var line := UIText.t("%s found: +%d%%, growing as you level.") % [entry["name"], mult]
		if entry.has("value"):
			line = UIText.t("+%d %s each Day.") % [roundi(float(entry["value"])), entry["name"]]
		return [entry["icon"], entry["name"], [line]]
	if entry.has("war_machine"):
		var machine := WarMachines.find(entry["war_machine"])
		if machine.is_empty():
			return []
		var with_skill: String = SkillManager.find(machine.get("skill", "")).get("name", "")
		return ["artifact/" + String(machine["id"]), machine["name"], [UIText.t("Every run starts with a %s%s.")
				% [machine["name"], " and " + with_skill if with_skill else ""]]]
	if entry.has("creature"):
		var creature := _hero.skills.creature_entry(entry["creature"])
		if creature.is_empty():
			return []
		var rules: Dictionary = AllyManager.rules()["specialty"]
		var tier := int(creature["level"])
		var every := UIText.t("each Hero level") if tier == 1 else UIText.t("every %d Hero levels") % tier
		return ["ui/creature_big/" + String(creature["id"]), creature["name"], [
				UIText.t("%s and its upgrade: +%d%% Attack and Defense for %s, and +%d Speed.")
				% [creature["name"], roundi(float(rules["percent_per_step"]) * float(rules["stat_mult"])),
				every, int(rules["speed"])],
				UIText.t("Now: +%d Attack, +%d Defense.") % [int(_hero.skills.creature_stat_bonus(creature, "att")),
				int(_hero.skills.creature_stat_bonus(creature, "def"))]] + _growth_lines(creature)]

	if entry.has("resource"):
		var resource := String(entry["resource"])
		var weeks := int(JsonFile.load_field(ResourceManager.BALANCE_PATH, "resources").get("specialty_weeks", 0))
		var line: String = UIText.t("+%d %s each Week of a run.") % [int(entry.get("amount", 1)), resource.capitalize()] if weeks == 1 \
				else UIText.t("+%d %s every %d Weeks of a run.") % [int(entry.get("amount", 1)), resource.capitalize(), weeks]
		return ["ui/resource/" + resource, resource.capitalize(), [line]]
	var skill := SkillManager.find(entry.get("skill", ""))
	if skill.is_empty():
		return []
	var lines: Array = [UIText.t("Your %s bonus is %d%% greater than usual, and grows as you level.") % [skill["name"], mult]]
	if skill["id"] == SkillManager.mine_skill():
		lines.append(UIText.t("Mines you capture give %d%% more.") % roundi((_hero.skills.mine_mult() - 1.0) * 100.0))
	return ["skill/" + String(skill["id"]), skill["name"], lines]


# A creature specialty's line on weekly growth, if its level has any.
func _growth_lines(creature: Dictionary) -> Array:
	var share := _hero.skills.creature_growth_share(creature)
	return [UIText.t("Weekly growth: +%d%%.") % roundi(share * 100.0)] if share > 0.0 else []


# Hit Points, Experience and mana.
func _build_values() -> void:
	var health := "%d / %d" % [_hero.shown_hp(), roundi(_hero.max_hp())]
	var skills := _hero.skills.ids().size()
	var at := HIT_POINTS if skills < SKILL_SLOTS - 1 else Vector2(SKILL_COLUMNS[1], HIT_POINTS.y)
	# Under the backpack no art box frames the words: they stand level with the picture's middle.
	var drop := 0.0
	if skills >= SKILL_SLOTS:
		at = HIT_POINTS_SPARE
		drop = HIT_POINTS_SPARE_DROP
	_box(at, "skill/first_aid", UIText.t("Hit Points"), health, InfoCards.hit_points.bind(_hero), drop)
	var total := str(int(_experience.experience))
	_box(EXPERIENCE, "ui/primary/experience", "Experience", total, InfoCards.experience.bind(_experience))
	var rate := "%.1f / second" % _hero.spellbook.mana_per_second()
	_box(MANA, "ui/primary/spell_points", "Spell Points", rate, InfoCards.spell_points.bind(_hero))


# The army's morale and the Hero's luck, in the art's two boxes.
func _build_morale_luck() -> void:
	if _allies == null:
		return
	var morale := MoraleLuck.army_morale(_hero.stats, _allies.army_creatures())
	var luck := MoraleLuck.luck_of(_hero.stats)
	for pair: Array in [["morale", MORALE_BOX, morale], ["luck", LUCK_BOX, luck]]:
		var kind: String = pair[0]
		var box: Rect2 = pair[1]
		var value: int = pair[2]
		# Past three, as on the creature card: one symbol and the number.
		var past := absi(value) > MoraleLuck.LIMIT
		_picture(MoraleLuck.icon(kind, signi(value) if past else value), box).modulate = MoraleLuck.icon_tint(kind, value)
		if past:
			_window.label(Rect2(box.position + Vector2(0.0, box.size.y - 17.0), Vector2(box.size.x - 3.0, 15.0)),
					"%+d" % value, &"HommOutlinedLabel", HORIZONTAL_ALIGNMENT_RIGHT)
		mood_spots.append(_spot(box, "%s %+d" % [kind.capitalize(), value], InfoCards.morale_luck.bind(kind, _hero, _allies)))


# The secondary skills, two to a row.
func _build_skills() -> void:
	var ids := _hero.skills.ids()
	for i in mini(ids.size(), SKILL_SLOTS):
		var id: String = ids[i]
		var level := _hero.skills.level(id)
		var at := Vector2(SKILL_COLUMNS[i % SKILL_COLUMNS.size()],
				SKILLS_TOP + (i / SKILL_COLUMNS.size()) * SKILL_STEP)
		skill_spots.append(_box(at, "skill/" + id + LevelUpPool.SKILL_ICON_SUFFIXES[level - 1],
				LevelUpPool.LEVEL_NAMES[level - 1], SkillManager.find(id)["name"], InfoCards.skill.bind(id, level)))


# The spell book on the figure, which opens it.
func _build_book() -> void:
	book_button = _window.hotspot(BOOK, UIText.t("Spell Book"), open_spell_book, "artifact/spell_book")
	if not AssetDB.has_texture("artifact/spell_book"):
		_window.label(BOOK, "Book")


# What the Hero wears; a slot a combination artifact locks shows a padlock.
# Nothing is put on or taken off during a run: the boxes
# only tell what they hold.
func _build_artifacts() -> void:
	for box: Dictionary in ArtifactManager.layout(_hero.artifacts.ids()):
		var id: String = box["id"]
		var data := ArtifactManager.find(id)
		var places: Array = WORN.get(box["slot"], [])
		if int(box["index"]) >= places.size():
			continue
		var rect := Rect2(places[box["index"]], SLOT)
		if box["lock"]:
			_picture(LOCK_ART, rect)
			artifact_spots.append(_spot(rect, UIText.t("Locked by the %s") % data["name"], InfoCards.artifact.bind(id)))
			continue
		_picture("artifact/" + id, rect)
		artifact_spots.append(_spot(rect, data["name"], InfoCards.artifact.bind(id)))
	# Artillery's Ballista and the Blacksmith's war machines, in their own boxes.
	var level := _hero.skills.level("artillery")
	for id: String in WarMachines.ORDER:
		var info := InfoCards.war_machine.bind(id)
		if id == "ballista" and level > 0:
			info = InfoCards.skill.bind("artillery", level)
		elif not id in _hero.war_machines:
			continue
		var rect := Rect2(WAR_MACHINES[id], SLOT)
		_picture("artifact/" + id, rect)
		artifact_spots.append(_spot(rect, WarMachines.find(id).get("name", id.capitalize()), info))


# Found this run but not worn (all kept in the collection): to look at only,
# as nothing is put on during a run.
func _build_backpack() -> void:
	for child in _backpack.get_children():
		child.queue_free()
	backpack_spots.clear()
	_backpack_arrows.clear()
	if not _hero.artifacts.backpack().is_empty():
		_window.label(BACKPACK_TITLE, UIText.t(BACKPACK_TEXT), &"HommOutlinedLabel", HORIZONTAL_ALIGNMENT_LEFT).reparent(_backpack)
	# Copies share one box, with their number.
	var counts := {}
	for id: String in _hero.artifacts.backpack():
		counts[id] = int(counts.get(id, 0)) + 1
	var found: Array = counts.keys()
	_backpack_from = clampi(_backpack_from, 0, maxi(found.size() - BACKPACK_SLOTS, 0))
	for i in mini(BACKPACK_SLOTS, found.size() - _backpack_from):
		var id: String = found[_backpack_from + i]
		var rect := Rect2(BACKPACK_AT + Vector2(i * BACKPACK_STEP, 0), SLOT)
		var number := int(counts[id])
		var working := ArtifactManager.is_working(id)
		var spot := _window.hotspot(rect, "%s%s: %s"
				% [ArtifactManager.find(id)["name"], " (%d copies)" % number if number > 1 else "",
				UIText.t("found this run, kept for your Town") if working else UIText.t("not in the game yet")],
				func() -> void: pass, "artifact/" + id)
		if not working:
			spot.modulate.a = 0.4
		InfoPopup.attach(spot, InfoCards.artifact.bind(id))
		spot.reparent(_backpack)
		backpack_spots.append(spot)
		if number > 1:
			_window.label(Rect2(rect.position + BACKPACK_COUNT.position, BACKPACK_COUNT.size), str(number),
					&"HommOutlinedLabel", HORIZONTAL_ALIGNMENT_RIGHT).reparent(_backpack)
	if found.size() <= BACKPACK_SLOTS:
		return
	for step: int in [-1, 1]:
		var rect := BACKPACK_BACK if step < 0 else BACKPACK_ON
		var arrow := HommButton.new("<" if step < 0 else ">", UIText.t("Scroll the backpack"))
		arrow.custom_minimum_size = rect.size
		arrow.position = rect.position
		arrow.size = rect.size
		arrow.set_enabled(_backpack_from + step >= 0 and _backpack_from + step <= found.size() - BACKPACK_SLOTS)
		arrow.pressed.connect(func() -> void:
			_backpack_from += step
			arrow.release_focus()
			_build_backpack()
			# Drawn afresh, or turned off at the end: the other gets the keyboard.
			UIKit.refocus(self, [_backpack_arrows.get(step), _backpack_arrows.get(-step)]))
		_backpack.add_child(arrow)
		_backpack_arrows[step] = arrow


## What enemy creatures have left on the Hero, a line each for the box beside
## the Hit Points: "Poisoned x2 5 s". More than its lines hold: without the
## seconds, two to a line. [] with nothing on the Hero.
func effects_lines() -> Array[String]:
	var effects: Array = _hero.effects.active() if _hero.effects != null else []
	var named: Array[String] = []
	var timed: Array[String] = []
	for effect: Dictionary in effects:
		var name := "%s%s" % [effect["name"], " x%d" % effect["times"] if int(effect["times"]) > 1 else ""]
		named.append(name)
		timed.append("%s %d s" % [name, ceili(float(effect["left"]))])
	var font := UIKit.theme().get_font("font", &"HommOutlinedLabel")
	var font_size := UIKit.theme().get_font_size("font_size", &"HommOutlinedLabel")
	var room := maxi(int(EFFECTS.size.y / font.get_height(font_size)), 1) if font != null else 3
	var fits := func(line: String) -> bool:
		return font == null or font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= EFFECTS.size.x
	if timed.size() <= room and timed.all(fits):
		return timed
	if named.size() <= room:
		return named
	var paired: Array[String] = []
	var i := 0
	while i < named.size():
		var two := "%s, %s" % [named[i], named[i + 1]] if i + 1 < named.size() else named[i]
		if i + 1 < named.size() and fits.call(two):
			paired.append(two)
			i += 2
		else:
			paired.append(named[i])
			i += 1
	return paired


# What enemy creatures have left on the Hero, stacked beside the Hit Points.
# Lines past the box's room end in "...".
func _build_effects() -> void:
	var lines := effects_lines()
	if lines.is_empty():
		return
	var box := _window.label(EFFECTS, "\n".join(lines), &"HommOutlinedLabel", HORIZONTAL_ALIGNMENT_LEFT)
	box.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var font := box.get_theme_font("font")
	if font != null:
		box.max_lines_visible = maxi(int(EFFECTS.size.y / font.get_height(box.get_theme_font_size("font_size"))), 1)


# The original lists the player's Heroes down the side; a run has the one.
func _build_hero_list() -> void:
	_window.picture("ui/hero_flag", FLAG)
	var portrait := TextureRect.new()
	portrait.texture = AssetDB.get_texture("hero/%s/portrait" % _hero.hero_id)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait.clip_contents = true
	portrait.position = HERO_LIST.position
	portrait.size = HERO_LIST.size
	_window.add_child(portrait)


# The army's creatures along the bottom; a click opens one's window.
func _build_army() -> void:
	var allies := _allies.all()
	for i in mini(allies.size(), ARMY_SLOTS):
		var creature := allies[i].creature_id
		var rect := Rect2(ARMY_AT + Vector2(i * ARMY_STEP, 0), ARMY_SIZE)
		_picture("ui/creature_big/" + creature, rect)
		# The stack's count at the portrait's foot, as the panel's army row has it.
		_army_count(rect, load("res://ui/hud.gd").stack_count_text(allies[i].count()))
		# The status bar names the stack's Hold (Ally.defend).
		var hint := UIText.t("%s, Hold %s") % [allies[i].raw["name"], InfoCards.short_number(roundf(allies[i].defend()))]
		army_spots.append(_spot(rect, hint,
				func() -> Control: return _army_card(creature),
				open_creature.bind(creature)))


# A stack's count in its portrait's lower right corner, on a dark plate: bones
# and pale skin under it are as light as the digits.
func _army_count(portrait: Rect2, text: String) -> void:
	var plate := ColorRect.new()
	plate.color = theme.get_color("dialog_dim", "UIKit")
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_window.add_child(plate)
	var label := _window.label(Rect2(portrait.end - Vector2(portrait.size.x, ARMY_COUNT_HEIGHT),
			Vector2(portrait.size.x - ARMY_COUNT_PADDING, ARMY_COUNT_HEIGHT)), text, &"HommOutlinedLabel", HORIZONTAL_ALIGNMENT_RIGHT)
	var font := label.get_theme_font("font")
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x if font != null else 0.0
	plate.size = Vector2(minf(ceilf(wide) + ARMY_COUNT_PADDING * 2.0, portrait.size.x), ARMY_COUNT_HEIGHT)
	plate.position = portrait.end - plate.size


## The creature's window, over the hero screen.
func open_creature(creature_id: String) -> CREATURE_WINDOW:
	var window := CREATURE_WINDOW.new(_hero.town, creature_id, _hero.stats, _army_ally(creature_id),
			_allies.growth_of(creature_id) if _allies != null else -1.0)
	_show_morale_luck(window.card, creature_id)
	add_child(window)
	return window


## The spell book, over the hero screen.
func open_spell_book() -> SPELL_BOOK:
	var focused := get_viewport().gui_get_focus_owner()
	var book := SPELL_BOOK.new()
	book.setup(_hero)
	book.closed.connect(func() -> void:
		remove_child(book)
		book.queue_free()
		if is_instance_valid(focused):
			focused.grab_focus())
	UIKit.open_over(self, book)
	return book


# A picture with a heading and a value beside it, as one box to point at.
func _box(at: Vector2, icon_id: String, heading: String, value: String, info: Callable, drop := 0.0) -> ChoiceIcon:
	_picture(icon_id, Rect2(at, Vector2(BOX.y, BOX.y)))
	var line := Rect2(at + Vector2(BOX.y + 6.0, 2.0 + drop), Vector2(BOX.x - BOX.y - 8.0, 19.0))
	_window.label(line, heading, &"HommOutlinedLabel", HORIZONTAL_ALIGNMENT_LEFT)
	line.position.y += 20.0
	_window.label(line, value, &"HommOutlinedLabel", HORIZONTAL_ALIGNMENT_LEFT)
	return _spot(Rect2(at, BOX), "%s: %s" % [heading, value], info)


# A place to point at: info makes what holding "info" shows there.
func _spot(rect: Rect2, hint: String, info: Callable, action := Callable()) -> ChoiceIcon:
	var spot := _window.hotspot(rect, hint, action if action.is_valid() else func() -> void: pass)
	InfoPopup.attach(spot, info)
	return spot


# Shrunk to fit if need be, never enlarged.
func _picture(id: String, rect: Rect2) -> TextureRect:
	var picture := TextureRect.new()
	picture.texture = AssetDB.get_texture(id)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var picture_size := picture.texture.get_size()
	var fits := picture_size.x <= rect.size.x and picture_size.y <= rect.size.y
	picture.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED if fits else TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.position = rect.position
	picture.size = rect.size
	_window.add_child(picture)
	return picture


# A creature's card as it fights now, with its morale and luck.
func _army_card(creature: String) -> CreatureCard:
	var card := CreatureCard.new(_hero.town, creature, _hero.stats, _army_ally(creature),
			_allies.growth_of(creature) if _allies != null else -1.0)
	_show_morale_luck(card, creature)
	return card


# The army's stack of the creature; null without an army.
func _army_ally(creature: String) -> Ally:
	return _allies.army_ally(creature) if _allies != null else null


# The creature's morale and luck now, on its card; without an army, none.
func _show_morale_luck(card: CreatureCard, creature: String) -> void:
	if _allies != null:
		card.show_morale_luck(InfoCards.morale_luck_of(CreatureCard.find(_hero.town, creature), _hero, _allies))
