extends Control
## New Game's pick of the Town's favored secondary skill (the Mage Guild's
## Favored Skill research): the skills the chosen Hero's class can be offered.
## The one picked is offered more often at level-ups, for every Hero of the
## Town, until another is picked. Right-click a skill for its card.

signal closed

const COLUMNS := 7
const INTRO := "The favored skill is offered more often at level-ups."

## By skill id, for tests.
var skill_spots: Dictionary[String, ChoiceIcon] = {}
var none_button: HommButton
var close_button: HommButton

var _town_id := ""
var _class_id := ""
var _name := Label.new()


func _init(town_id := "", class_id := "") -> void:
	_town_id = town_id
	_class_id = class_id


# Lays out the class's skills, the chosen one's name and the buttons.
func _ready() -> void:
	var center := UIKit.center_window(self, false)
	var window := HommWindow.new(UIText.t("Favored Skill"))
	center.add_child(window)
	var intro := Label.new()
	intro.text = UIText.t(INTRO)
	intro.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	window.add_content(intro)
	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	for data: Dictionary in MageGuild.class_skills(_class_id):
		var id: String = data["id"]
		var spot := ChoiceIcon.new(AssetDB.get_texture("skill/" + id),
				Vector2.ONE * UIKit.size("browser_icon"), data["name"])
		spot.pressed.connect(pick.bind(id))
		InfoPopup.attach(spot, InfoCards.skill.bind(id, 1))
		grid.add_child(spot)
		skill_spots[id] = spot
	window.add_content(grid)
	_name.theme_type_variation = &"HommHeading"
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	window.add_content(_name)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", UIKit.size("separation") * 4)
	none_button = HommButton.new("None", UIText.t("Favor no skill"))
	none_button.pressed.connect(pick.bind(""))
	buttons.add_child(none_button)
	close_button = HommButton.new("Done", UIText.t("Return to New Game"))
	close_button.pressed.connect(func() -> void: closed.emit())
	buttons.add_child(close_button)
	window.add_content(buttons)
	_update()


## Favors a skill for the Town, or none with "". False for a skill not shown.
func pick(skill_id: String) -> bool:
	if not skill_id.is_empty() and not skill_spots.has(skill_id):
		return false
	MageGuild.set_favored(_town_id, skill_id)
	_update()
	return true


## The chosen skill's spot, or else the first, or Done with none.
func first_spot() -> Control:
	var chosen := SaveData.favored_skill(_town_id)
	if skill_spots.has(chosen):
		return skill_spots[chosen]
	return skill_spots.values()[0] if not skill_spots.is_empty() else close_button


# Escape closes it.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()


# Marks the favored skill and names it.
func _update() -> void:
	var chosen := SaveData.favored_skill(_town_id)
	for id: String in skill_spots:
		skill_spots[id].set_chosen(id == chosen)
	var data := SkillManager.find(chosen)
	if data.is_empty():
		_name.text = UIText.t("No skill favored.")
	elif skill_spots.has(chosen):
		_name.text = "Favored: %s" % data["name"]
	else:
		_name.text = UIText.t("Favored: %s (not a skill of this Hero's class)") % data["name"]
