class_name StackCountBox
extends Sprite2D
## HoMM3's stack-size box under a unit, with the count in it. Allies show it in
## their purple; an enemy stack (a creature bank's guard) in red. The settings
## are "stack_count" in feel.json.

const STACK_BOX := preload("res://scripts/effects/stack_box.gdshader")

var _label: Label


## below: how far under the unit's middle the box's top edge sits, before the
## gap. tint_key: the feel.json colour for the box's inside.
func _init(below: float, tint_key := "tint") -> void:
	var rules := JsonFile.feel("stack_count")
	texture = AssetDB.get_texture("ui/stack_count")
	place(below)
	z_index = int(rules["z_index"])
	var tint := ShaderMaterial.new()
	tint.shader = STACK_BOX
	tint.set_shader_parameter("tint", Color(rules[tint_key] as String))
	material = tint
	_label = Label.new()
	_label.theme = UIKit.theme()
	_label.theme_type_variation = &"HommSpellLine"
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_color_override("font_color", Color(rules["color"] as String))
	add_child(_label)


## Moves the box for a unit of another size.
func place(below: float) -> void:
	var gap := float(JsonFile.feel("stack_count")["gap"])
	position = Vector2(0.0, below + gap + texture.get_height() / 2.0).round()


## Shows a count, centred in the box.
func set_count(count: int) -> void:
	_label.text = str(count)
	_label.reset_size()
	_label.position = (-_label.size / 2.0).round()


## The count shown, for tests.
func count_text() -> String:
	return _label.text
