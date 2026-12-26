extends Control
## The first New Game's choice of starting Hero, after the Town: the Town's Heroes
## in the square box of New Game's pick window, those not in the game greyed.
## Holding the right mouse button on a Hero tells who they are. Only the chosen
## Hero is unlocked; the others are freed from Prisons later.

signal closed
signal hero_chosen(hero_id: String)

const HERO_SELECT := preload("res://ui/hero_select.gd")
const ICON := LobbyPicker.ICON
const STEP := LobbyPicker.STEP
const PAD := LobbyPicker.PAD
const COLUMNS := LobbyPicker.HERO_COLUMNS
## How wide the Hero card's line on the specialty wraps.
const SPECIALTY_WIDTH := 260.0
## The portraits' boxes in the Hero and Secondary Hero's card: HoMM3's large portrait.
const PAIR_PORTRAIT := Vector2(58, 64)

## Set before the screen enters the tree.
var town_id := ""
var chosen_id := ""
## For tests: every Hero of the Town; those that can't be chosen are disabled.
var hero_spots: Dictionary[String, ChoiceIcon] = {}
var choose_button: HommButton
var back_button: HommButton

var _open: Array = []
var _name_line := Label.new()
## The chosen Hero's specialty: picture and name, and what it does.
var _specialty := VBoxContainer.new()
## For tests: the line on what the chosen Hero's specialty does.
var specialty_text := ""


# The Town's Heroes in the game; the first is picked.
func _ready() -> void:
	theme = UIKit.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_open = HeroData.all().filter(func(hero: Dictionary) -> bool: return hero["town"] == town_id) \
			.map(func(hero: Dictionary) -> String: return hero["id"])
	_build()
	if _open.is_empty():
		choose_button.set_enabled(false)
		back_button.grab_focus()
	else:
		choose(_open[0])
		hero_spots[chosen_id].grab_focus()


## Picks a Hero: their name, class and specialty show.
func choose(hero_id: String) -> void:
	chosen_id = hero_id
	for id: String in hero_spots:
		hero_spots[id].set_chosen(id == hero_id)
	var hero := HeroData.find(hero_id)
	_name_line.text = "%s, %s" % [hero["name"], String(hero["class"]).capitalize()]
	for child in _specialty.get_children():
		_specialty.remove_child(child)
		child.queue_free()
	var special := specialty_icon(hero["specialty"])
	var row := InfoCards.icon_row([[special[0], "Specialty: " + special[1]]])
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	_specialty.add_child(row)
	specialty_text = specialty_line(hero["specialty"])
	_specialty.add_child(_text(specialty_text))
	choose_button.hint = UIText.t("Start with %s; the other Heroes are unlocked later") % hero["name"]


# Escape goes back.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()


## What a Hero of the game is: class, primary skills, specialty, and the spell
## and skills they start with. For right-clicking.
static func hero_card(hero_id: String) -> HommWindow:
	var hero := HeroData.find(hero_id)
	var art_id := "hero/%s/portrait" % hero_id
	var window := InfoCards.card(hero["name"], AssetDB.get_texture(art_id) if AssetDB.has_texture(art_id) else null,
			HeroData.belonging(hero))
	var primary: Array = []
	for key: String in InfoCards.PRIMARY:
		primary.append(["ui/primary/" + key, "%s\n%d" % [InfoCards.PRIMARY[key][0], int(hero["primary_skills"][key])]])
	window.add_content(InfoCards.icon_row(primary))
	var special := specialty_icon(hero["specialty"])
	window.add_content(InfoCards.icon_row([[special[0], "Specialty: " + special[1]]]))
	var does := specialty_line(hero["specialty"])
	if not does.is_empty():
		var line := Label.new()
		line.text = does
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.custom_minimum_size.x = SPECIALTY_WIDTH
		window.add_content(line)
	var starts: Array = []
	var spell: Variant = hero["starting_spell"]
	if spell != null:
		starts.append(["spell/%s" % spell, "Spell\n" + String(SpellData.find(spell).get("name", String(spell).capitalize()))])
	for skill: Dictionary in SecondaryHero.combined(hero, {})["starting_skills"]:
		var level := int(skill["level"])
		starts.append(["skill/" + skill["id"] + LevelUpPool.SKILL_ICON_SUFFIXES[level - 1], "%s\n%s" % [
				LevelUpPool.LEVEL_NAMES[level - 1],
				String(SkillManager.find(skill["id"]).get("name", String(skill["id"]).capitalize()))]])
	if not starts.is_empty():
		window.add_content(InfoCards.icon_row(starts))
	var won := SaveData.plus_won(hero_id)
	if won >= 0:
		window.add_content(_centred_line(UIText.t("Highest Victory: %s") % Settings.plus_name(won)))
	return window


## The Hero and their Secondary Hero (Ultimate Heroes): what each brings and
## what the run gets from both (SecondaryHero.combined).
static func pair_card(hero_id: String, secondary_id: String) -> HommWindow:
	var hero := HeroData.find(hero_id)
	var secondary := HeroData.find(secondary_id)
	var window := InfoCards.card(UIText.t("%s and %s") % [hero["name"], secondary["name"]], null, [])
	window.add_content(InfoCards.icon_row([hero, secondary].map(func(entry: Dictionary) -> Array:
		return ["hero/%s/portrait" % entry["id"], "%s\n%s" % [entry["name"], String(entry["class"]).capitalize()]]),
			PAIR_PORTRAIT))
	var both := SecondaryHero.combined(hero, secondary)
	# The Town's Ultimate Upgrades and special buildings too, as the run adds them.
	var upgrades := UltimateUpgrades.bonus(hero["town"])
	var buildings := InfoCards.primary_points(TownSpecials.primary(hero["town"]))
	var starts_with := Hero.own_primary(both["primary_skills"], hero["town"])
	var primary: Array = []
	for key: String in InfoCards.PRIMARY:
		var sum := "%d + %d" % [int(hero["primary_skills"][key]), int(secondary["primary_skills"][key])]
		var more := int(starts_with[key]) - int(both["primary_skills"][key])
		if more != 0:
			sum += " + %d" % more
		primary.append(["ui/primary/" + key, "%s\n%s = %d" % [InfoCards.PRIMARY[key][0], sum, int(starts_with[key])]])
	window.add_content(_centred_line(UIText.t("Together:")))
	window.add_content(InfoCards.icon_row(primary))
	if not upgrades.is_empty():
		window.add_content(_centred_line(UIText.t("With %s's Ultimate Upgrades: %s") % [
				ArtifactManager.town_name(hero["town"]), UltimateUpgrades.bonus_text(hero["town"])]))
	if not buildings.is_empty():
		window.add_content(_centred_line(UIText.t("Town buildings: %s") % buildings))
	var specialties: Array = []
	for entry: Dictionary in [hero, secondary]:
		var special := specialty_icon(entry["specialty"])
		specialties.append([special[0], "%s: %s" % [entry["name"], special[1]]])
	window.add_content(InfoCards.icon_row(specialties))
	for entry: Dictionary in [hero, secondary]:
		var does := specialty_line(entry["specialty"])
		if not does.is_empty():
			var line := Label.new()
			line.text = "%s: %s" % [entry["name"], does]
			line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			line.custom_minimum_size.x = SPECIALTY_WIDTH * 1.5
			UIKit.keep_balanced(line)
			window.add_content(line)
	var starts: Array = []
	for spell: String in both["spells"]:
		starts.append(["spell/%s" % spell, "Spell\n" + String(SpellData.find(spell).get("name", spell.capitalize()))])
	var own := _skill_ids(hero)
	var theirs := _skill_ids(secondary)
	for skill: Dictionary in both["starting_skills"]:
		var level := int(skill["level"])
		var id: String = skill["id"]
		var caption := "%s\n%s" % [LevelUpPool.LEVEL_NAMES[level - 1],
				String(SkillManager.find(id).get("name", id.capitalize()))]
		if id in own and id in theirs:
			caption += "\n" + UIText.t("(both)")
		starts.append(["skill/" + id + LevelUpPool.SKILL_ICON_SUFFIXES[level - 1], caption])
	if not starts.is_empty():
		window.add_content(_centred_line(UIText.t("The run starts with:")))
		window.add_content(InfoCards.icon_row(starts))
	return window


# A centred line that wraps.
static func _centred_line(text: String) -> Label:
	var line := Label.new()
	line.text = text
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.custom_minimum_size.x = SPECIALTY_WIDTH * 1.5
	return line


# The ids of the skills a Hero starts with.
static func _skill_ids(hero: Dictionary) -> Array:
	var starting: Variant = hero.get("starting_skills")
	return (starting as Array).map(func(entry: Dictionary) -> String: return entry["id"]) if starting is Array else []


## What a specialty does, in a line, before any run (the Hero screen tells it
## with the run's numbers). "" for one unknown.
static func specialty_line(specialty: Dictionary) -> String:
	var title: String = specialty_icon(specialty)[1]
	if specialty.has("spell"):
		var spell := SpellData.find(specialty["spell"])
		if spell.get("target", "") == "allies":
			return UIText.t("%s grows stronger on your creatures with each Hero level, most on weak ones.") % title
		if spell.get("target", "") == "hero":
			return UIText.t("%s grows stronger with each Hero level.") % title
		if spell.get("behavior", "") == "effect":
			return UIText.t("%s hinders enemies more with each Hero level, most weak creatures.") % title
		return UIText.t("%s does more damage with each Hero level, most against weak creatures.") % title
	if specialty.has("skill"):
		var told := UIText.t("The %s skill's bonus grows by %d%% of itself with each Hero level.") % [title,
				roundi(float(specialty.get("per_level", 0.0)) * 100.0)]
		if specialty["skill"] == SkillManager.mine_skill():
			told += " " + UIText.t("Captured mines give more as well.")
		return told
	if specialty.has("stat"):
		if specialty.has("value"):
			return UIText.t("+%d %s each Day of a run.") % [roundi(float(specialty["value"])), title]
		return UIText.t("%s found: more with each Hero level.") % title
	if specialty.has("war_machine"):
		var with_skill: String = SkillManager.find(WarMachines.find(specialty["war_machine"]).get("skill", "")).get("name", "")
		return UIText.t("Every run starts with a %s%s.") % [title, UIText.t(" and the %s skill") % with_skill if with_skill else ""]
	if specialty.has("creature"):
		var rules: Dictionary = AllyManager.rules()["specialty"]
		var line := UIText.t("%s and its upgrade: more Attack and Defense as the Hero levels, and +%d Speed.") % [title, int(rules["speed"])]
		# Some levels' specialists also get more of the creature each Week.
		var listed: Array = rules.get("growth_by_level", [])
		for creature: Dictionary in ContentFilter.all_creatures():
			var level := int(creature["level"])
			if creature["id"] == specialty["creature"] and level <= listed.size() and float(listed[level - 1]) > 0.0:
				line += " " + UIText.t("Weekly growth: +%d%%.") % roundi(float(listed[level - 1]) * 100.0)
		return line
	if specialty.has("resource"):
		var weeks := int(JsonFile.load_field(ResourceManager.BALANCE_PATH, "resources").get("specialty_weeks", 0))
		if weeks == 1:
			return UIText.t("+%d %s each Week of a run.") % [int(specialty.get("amount", 1)), title]
		return UIText.t("+%d %s every %d Weeks of a run.") % [int(specialty.get("amount", 1)), title, weeks]
	return ""


## A Hero's specialty as [art id, name], with the art the Hero screen shows for it.
static func specialty_icon(specialty: Dictionary) -> Array:
	if specialty.has("spell"):
		return ["spell/" + String(specialty["spell"]),
				String(SpellData.find(specialty["spell"]).get("name", String(specialty["spell"]).capitalize()))]
	if specialty.has("skill"):
		return ["skill/" + String(specialty["skill"]),
				String(SkillManager.find(specialty["skill"]).get("name", String(specialty["skill"]).capitalize()))]
	if specialty.has("icon"):
		return [specialty["icon"], specialty.get("name", "")]
	if specialty.has("war_machine"):
		var machine := WarMachines.find(specialty["war_machine"])
		return ["artifact/" + String(specialty["war_machine"]), machine.get("name", String(specialty["war_machine"]).capitalize())]
	if specialty.has("creature"):
		var found: Array = ContentFilter.all_creatures().filter(func(entry: Dictionary) -> bool:
			return entry["id"] == specialty["creature"])
		return ["ui/creature_small/" + String(specialty["creature"]),
				found[0]["name"] if not found.is_empty() else String(specialty["creature"]).capitalize()]
	if specialty.has("resource"):
		return ["ui/resource/" + String(specialty["resource"]), String(specialty["resource"]).capitalize()]
	return ["", String(specialty.get("name", ""))]


# The window: words, the box of Heroes, the chosen one, the warning, buttons.
func _build() -> void:
	HERO_SELECT.add_backdrop(self)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var window := HommWindow.new(UIText.t("Choose Your Starting Hero"))
	center.add_child(window)
	window.add_content(_text(UIText.t("Pick the Hero you start with. Hold the right mouse button on a Hero to see who they are.")))

	var box := CenterContainer.new()
	box.add_child(_hero_box())
	window.add_content(box)
	_name_line.theme_type_variation = &"HommTitle"
	_name_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	window.add_content(_name_line)
	window.add_content(_specialty)
	var warning := _text(UIText.t("Only the Hero you choose is unlocked now. ")
			+ UIText.t("The other Heroes will have to be unlocked later: they are freed from Prisons."))
	warning.add_theme_color_override("font_color", theme.get_color("font_color", "HommHeading"))
	window.add_content(warning)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	choose_button = HommButton.new("Choose", "")
	choose_button.pressed.connect(func() -> void:
		if not chosen_id.is_empty():
			hero_chosen.emit(chosen_id))
	# As Main takes Back: to the Town pick, New Game or the main menu.
	var back := UIText.t("Choose another Town")
	if HeroData.is_town_unlocked(town_id):
		var others := HeroData.unlocked().any(func(hero: Dictionary) -> bool: return HeroData.is_town_unlocked(hero["town"]))
		back = UIText.t("Return to New Game") if others else UIText.t("Return to the main menu")
	back_button = HommButton.new("Back", back)
	back_button.pressed.connect(func() -> void: closed.emit())
	buttons.add_child(choose_button)
	buttons.add_child(back_button)
	window.add_content(buttons)
	add_child(StatusBar.new())


# The pick window's framed box: as many rows of four as the Town has Heroes,
# and never fewer rows than columns, so it stays square.
func _hero_box() -> Panel:
	var heroes: Array = HERO_SELECT.town_roster(town_id)
	@warning_ignore("integer_division")
	var rows := maxi((heroes.size() + COLUMNS - 1) / COLUMNS, COLUMNS)
	var panel := Panel.new()
	var usual := theme.get_stylebox("panel", "HommWindow")
	if AssetDB.has_texture(LobbyPicker.FRAME) and usual is StyleBoxTexture:
		var framed: StyleBoxTexture = usual.duplicate()
		framed.texture = AssetDB.get_texture(LobbyPicker.FRAME)
		usual = framed
	panel.add_theme_stylebox_override("panel", usual)
	panel.custom_minimum_size = Vector2(COLUMNS, rows) * STEP - (STEP - ICON) + Vector2(PAD, PAD) * 2.0
	for i in heroes.size():
		var id: String = heroes[i]["id"]
		var title: String = heroes[i]["name"]
		var open := id in _open
		var art_id := "hero/%s/portrait_small" % id
		var art: Texture2D = AssetDB.get_texture(art_id) if AssetDB.has_texture(art_id) else null
		var spot := ChoiceIcon.new(art, ICON, title if open else UIText.t("%s: not in the game yet") % title)
		if art == null:
			spot.text = title
			spot.clip_text = true
		@warning_ignore("integer_division")
		spot.position = Vector2(i % COLUMNS, i / COLUMNS) * STEP + Vector2(PAD, PAD)
		if open:
			spot.pressed.connect(choose.bind(id))
			InfoPopup.attach(spot, hero_card.bind(id))
		else:
			spot.set_enabled(false)
			spot.modulate = theme.get_color("lobby_unused", "UIKit")
		panel.add_child(spot)
		hero_spots[id] = spot
	return panel


# A centred label that wraps at the dialog's width.
func _text(line: String) -> Label:
	var label := Label.new()
	label.text = line
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = UIKit.size("dialog_width")
	return label
