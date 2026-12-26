class_name BuildingCard
extends HommButton
## One box of the Town Hall, as HoMM3 draws it: the building's picture over its
## name on a strip, whose color and mark say whether it is built, can be built,
## is too expensive, needs other buildings or has no use here.

const BOX := Vector2(154, 92)
const PICTURE := Rect2(2, 2, 150, 70)
const STRIP := Rect2(1, 73, 152, 18)
const MARK := Vector2(136, 56)
const GLIMMER := preload("res://ui/components/glimmer.gdshader")
## Strip art and mark art by status; "" draws no mark.
const LOOK := {
	"built": ["built", "built"], "available": ["available", ""], "unaffordable": ["blocked", "unaffordable"],
	"locked": ["blocked", "locked"], "unused": ["unused", ""],
}

var building_id := ""
var status := ""


# The building's picture, its name on a strip and the mark of its status, as in
# HoMM3's Town Hall.
func _init(town_id: String, id: String) -> void:
	building_id = id
	status = "unused" if TownRules.building(town_id, id).is_empty() else TownRules.status(town_id, id)
	var building := TownRules.building_name(town_id, id)
	# A building that waits for others names them.
	var needed: Array = TownRules.missing_requirements(town_id, id).map(
			func(other: String) -> String: return TownRules.building_name(town_id, other)) if status == "locked" else []
	super("", "%s: %s" % [building, status_text(status) if needed.is_empty()
			else UIText.t("needs %s") % ", ".join(PackedStringArray(needed))])
	custom_minimum_size = BOX
	size = BOX
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())

	_add_picture("town/%s/icon/%s" % [town_id, id], PICTURE)
	var strip := "ui/town/strip_" + String(LOOK[status][0])
	if AssetDB.has_texture(strip):
		_add_picture(strip, STRIP)
	else:
		var color := ColorRect.new()
		color.color = theme.get_color("town_" + ("locked" if status == "unused" else status), "UIKit")
		color.position = STRIP.position
		color.size = STRIP.size
		color.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(color)
	var name_label := Label.new()
	name_label.text = building
	name_label.theme_type_variation = &"HommCardName"
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_label.clip_text = true
	# The game's font sits low in a box shorter than its line.
	name_label.position = STRIP.position + Vector2.UP
	name_label.size = STRIP.size
	add_child(name_label)
	if _glimmers(id, status):
		name_label.material = glimmer_material()
	var mark := String(LOOK[status][1])
	if not mark.is_empty() and AssetDB.has_texture("ui/town/mark_" + mark):
		_add_picture("ui/town/mark_" + mark, Rect2(MARK, Vector2(16, 16)))

	# The picture covers the button, so focus needs a frame of its own.
	var frame := ReferenceRect.new()
	frame.editor_only = false
	frame.border_width = 2.0
	frame.border_color = theme.get_color("town_focus", "UIKit")
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.size = BOX
	frame.visible = false
	add_child(frame)
	focus_entered.connect(frame.show)
	focus_exited.connect(frame.hide)


## The shine on a name strip, timed by buildings.json's hall_glimmer.
static func glimmer_material() -> ShaderMaterial:
	var look := _glimmer_look()
	var material := ShaderMaterial.new()
	material.shader = GLIMMER
	material.set_shader_parameter("width", STRIP.size.x)
	for key: String in ["sweep_seconds", "cycle_seconds", "band"]:
		if look.has(key):
			material.set_shader_parameter(key, float(look[key]))
	return material


# Whether this box's name shines: one of hall_glimmer's buildings, built in no
# Town yet (once one Town has it, it shines nowhere).
static func _glimmers(id: String, value: String) -> bool:
	if value == "built" or value == "unused" or not id in _glimmer_look().get("buildings", []):
		return false
	for town_id in TownRules.town_ids():
		if TownRules.is_built(town_id, id):
			return false
	return true


# buildings.json's hall_glimmer, or {} (a test's own file may have none).
static func _glimmer_look() -> Dictionary:
	var value: Variant = JsonFile.cached(TownRules.path).get("hall_glimmer", {})
	return value if value is Dictionary else {}


## A building status in words, for the status bar.
static func status_text(value: String) -> String:
	match value:
		"built":
			return "built"
		"available":
			return UIText.t("can be built")
		"unaffordable":
			return UIText.t("not enough resources")
		"unused":
			return UIText.t("no use in this game")
		_:
			return UIText.t("needs other buildings first")


# A picture fitted into a box of the card.
func _add_picture(id: String, rect: Rect2) -> void:
	var art := TextureRect.new()
	art.texture = AssetDB.get_texture(id)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.position = rect.position
	art.size = rect.size
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(art)
