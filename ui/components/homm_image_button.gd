class_name HommImageButton
extends HommButton
## A button drawn entirely by its art, with the label painted in. Textures are
## <id>_normal, <id>_hover and <id>_pressed. Hover and focus look the same.

var _normal: StyleBoxTexture
var _hover: StyleBoxTexture


func _init(id: String, hint_line := "") -> void:
	super("", hint_line)
	_normal = _box(id + "_normal")
	_hover = _box(id + "_hover")
	var pressed_box := _box(id + "_pressed")
	add_theme_stylebox_override("normal", _normal)
	add_theme_stylebox_override("hover", _hover)
	add_theme_stylebox_override("pressed", pressed_box)
	add_theme_stylebox_override("hover_pressed", pressed_box)
	add_theme_stylebox_override("disabled", _normal)
	add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	custom_minimum_size = _normal.texture.get_size()
	focus_entered.connect(func() -> void: add_theme_stylebox_override("normal", _hover))
	focus_exited.connect(func() -> void: add_theme_stylebox_override("normal", _normal))
	# One highlight at a time: the mouse takes the focus with it.
	mouse_entered.connect(func() -> void:
		if not disabled:
			grab_focus())


## As HommButton's, and a disabled one is drawn dimmed.
func set_enabled(enabled: bool) -> void:
	super(enabled)
	self_modulate = Color.WHITE if enabled else theme.get_color("image_disabled", "UIKit")


# A style box showing one picture whole.
func _box(id: String) -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	box.texture = AssetDB.get_texture(id)
	return box
