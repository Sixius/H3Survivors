class_name UIKit
extends RefCounted
## The shared theme: colors, sizes and font come from homm3_theme.tres, and the
## textures and fonts are added here from AssetDB so imported art replaces them.

const THEME_PATH := "res://ui/homm3_theme.tres"
## Which of HoMM3's fonts each kind of text uses; "" is everything else. The main
## menu's captions keep their own: it is closer to the words painted on the art.
const FONTS := {
	"": "medium", "HommTitle": "big", "HommCardName": "small",
	"HommOutlinedLabel": "small", "HommBookInk": "small", "HommHighScore": "hiscore",
	"HommSmallButton": "small", "HommSpellName": "tiny", "HommSpellLine": "tiny",
	"HommStackCount": "tiny",
}

## How far two controls may overlap and still be one after the other (link_focus).
const FOCUS_OVERLAP := 4.0

static var _theme: Theme
## Enlarged pointers by art id and size (cursor_picture).
static var _cursors: Dictionary = {}
## The size the pointer was last set at, and whether a change of it is listened for.
static var _cursor_size_shown := ""
static var _cursor_listening := false
## The engine's default Label font before _share_fonts: [font, size].
static var _engine_label_font: Array = []


## The game's theme, built once from homm3_theme.tres and the imported art.
static func theme() -> Theme:
	if _theme == null:
		_theme = _build()
		_share_fonts(_theme)
		# A static would outlive the renderer and leak its textures at exit.
		var root := (Engine.get_main_loop() as SceneTree).root
		if not root.tree_exiting.is_connected(reload):
			root.tree_exiting.connect(reload, CONNECT_ONE_SHOT)
	return _theme


## A size from the UIKit section of the theme.
static func size(name: String) -> int:
	return theme().get_constant(name, "UIKit")


## Rebuild from the files on disk. Controls made earlier keep the old theme.
static func reload() -> void:
	_theme = null
	_cursors.clear()
	_share_fonts(null)


## Keeps a wrapping label's lines even at whatever width it is given: its text
## is balanced again whenever the label is resized. Only for a label whose
## text stays as it is now: a text set later would be put back.
static func keep_balanced(label: Label) -> void:
	var plain := label.text
	var again := func() -> void:
		var even := balanced(plain, label.size.x, label.theme_type_variation)
		if label.size.x > 1.0 and label.text != even:
			label.text = even
	label.resized.connect(again)


## text with a line break put wherever it would wrap at width, each wrapped
## paragraph's lines as even as they can be: "Chance a hit on you / does
## nothing: 10%", never a last line of one word. A paragraph that fits a line
## is left alone. variation: whose font the text is drawn in ("" the game's own).
static func balanced(text: String, width: float, variation := &"") -> String:
	var kind := variation if not variation.is_empty() else &"Label"
	var font := theme().get_font("font", kind)
	var font_size := theme().get_font_size("font_size", kind)
	return balanced_in(text, width, font, font_size)


## balanced() for text drawn in that font at that size.
static func balanced_in(text: String, width: float, font: Font, font_size: int) -> String:
	if font == null or width <= 0.0:
		return text
	var result := PackedStringArray()
	for paragraph: String in text.split("\n"):
		var lines := _wrapped(paragraph, width, font, font_size)
		if lines.size() > 1:
			# The narrowest width that needs no more lines than the full one.
			var low := width / lines.size()
			var high := width
			while high - low > 1.0:
				var middle := (low + high) / 2.0
				if _wrapped(paragraph, middle, font, font_size).size() <= lines.size():
					high = middle
				else:
					low = middle
			lines = _wrapped(paragraph, high, font, font_size)
		result.append("\n".join(lines))
	return "\n".join(result)


## Names with commas between, as a dialog's text wraps them but broken only
## between two names: "Armor of Wonder, / Sword of Judgement". ending follows the last.
static func listed(names: Array, ending := "", width := -1.0) -> String:
	var font := theme().get_font("font", &"Label")
	var font_size := theme().get_font_size("font_size", &"Label")
	var room := width if width > 0.0 else float(size("dialog_width"))
	var lines := PackedStringArray([""])
	for i in names.size():
		var part := String(names[i]) + ("," if i < names.size() - 1 else ending)
		var longer := part if lines[-1].is_empty() else lines[-1] + " " + part
		if lines[-1].is_empty() or font.get_string_size(longer, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= room:
			lines[-1] = longer
		else:
			lines.append(part)
	return "\n".join(lines)


# A paragraph's lines when wrapped at width.
static func _wrapped(paragraph: String, width: float, font: Font, font_size: int) -> PackedStringArray:
	var shaped := TextParagraph.new()
	shaped.width = width
	shaped.add_string(paragraph, font, font_size)
	var lines := PackedStringArray()
	for i in shaped.get_line_count():
		var part := shaped.get_line_range(i)
		lines.append(paragraph.substr(part.x, part.y - part.x).strip_edges())
	return lines


## The dark sheet a window lays over what is behind it, added to holder.
static func add_dim(holder: Control) -> ColorRect:
	var dim := ColorRect.new()
	dim.color = theme().get_color("dialog_dim", "UIKit")
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.add_child(dim)
	return dim


## Lays a window over a screen, top level so that the arrows and Tab stay in it.
static func open_over(screen: Control, window: Control) -> void:
	window.top_level = true
	screen.add_child(window)
	window.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## Sets a screen up to hold one window: the theme, the whole view, the dark sheet
## and a container that keeps the window in the middle, which is returned.
## while_paused: it goes on running while the game is paused.
static func center_window(screen: Control, while_paused := true) -> CenterContainer:
	screen.theme = theme()
	if while_paused:
		screen.process_mode = Node.PROCESS_MODE_ALWAYS
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_dim(screen)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.add_child(center)
	return center


## Whether an event steps a bar or slider by one that way (ui_left, ui_right):
## a key or the D-pad again while held, a stick once each push, not at every
## bit it moves.
static func steps(event: InputEvent, action: StringName) -> bool:
	if event is InputEventJoypadMotion:
		return Input.is_action_just_pressed_by_event(action, event)
	return event.is_action_pressed(action, true)


## Whether an event is a stick still held to a side after its step: the bar takes
## it too, or the focus would move off the bar.
static func rests(event: InputEvent) -> bool:
	return event is InputEventJoypadMotion and (event.is_action("ui_left") or event.is_action("ui_right"))


## After an action that turned off, hid or removed what had the keyboard: the
## first of `to` that can take it gets it (nulls are passed over). Nothing while
## something on the screen still has it.
static func refocus(screen: Control, to: Array) -> void:
	if not screen.is_inside_tree() or screen.get_viewport().gui_get_focus_owner() != null:
		return
	for control: Control in to:
		if control != null and control.focus_mode == Control.FOCUS_ALL and control.is_visible_in_tree():
			control.grab_focus()
			return


## Joins controls for keyboard and gamepad: each direction goes to the nearest of
## them that way that can be picked now. Godot by itself passes over the next one
## in a row for a wide one below. Where none lies that way Godot looks on by
## itself, or, closed, the focus stays. Call it again when they change.
static func link_focus(controls: Array, closed := false) -> void:
	var open := controls.filter(func(control: Control) -> bool:
		return control.visible and control.focus_mode == Control.FOCUS_ALL and not (control is BaseButton and control.disabled))
	for control: Control in open:
		var from := control.get_global_rect()
		for side: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			var along := 0 if side in [SIDE_LEFT, SIDE_RIGHT] else 1
			var best: Control = control if closed else null
			var least := INF
			for other: Control in open:
				var to := other.get_global_rect()
				var ahead := to.position[along] - from.end[along] if side in [SIDE_RIGHT, SIDE_BOTTOM] \
						else from.position[along] - to.end[along]
				# Neighbours may touch, or overlap by their edges.
				if other == control or ahead < -FOCUS_OVERLAP:
					continue
				var aside := maxf(maxf(to.position[1 - along] - from.end[1 - along], from.position[1 - along] - to.end[1 - along]), 0.0)
				var off := absf(to.get_center()[1 - along] - from.get_center()[1 - along])
				var distance := ahead + aside * 2.0 + off * 0.1
				if distance < least:
					best = other
					least = distance
			control.set_focus_neighbor(side, control.get_path_to(best) if best != null else NodePath())


## Uses the game's pointer, for the arrow and the pointing hand alike, at
## Settings.cursor_size; again whenever that changes.
static func apply_cursor() -> void:
	_cursor_size_shown = Settings.cursor_size
	if not _cursor_listening:
		_cursor_listening = true
		Settings.changed.connect(func() -> void:
			if Settings.cursor_size != _cursor_size_shown:
				apply_cursor())
	# Also for the pointing hand, or Windows' own shows over what can be clicked.
	for shape: Input.CursorShape in [Input.CURSOR_ARROW, Input.CURSOR_POINTING_HAND]:
		Input.set_custom_mouse_cursor(cursor_picture("ui/cursor"), shape)
	# Input would otherwise hold the texture past the renderer's shutdown.
	var root := (Engine.get_main_loop() as SceneTree).root
	var release := func() -> void:
		for shape: Input.CursorShape in [Input.CURSOR_ARROW, Input.CURSOR_POINTING_HAND]:
			Input.set_custom_mouse_cursor(null, shape)
	if not root.tree_exiting.is_connected(release):
		root.tree_exiting.connect(release, CONNECT_ONE_SHOT)


## A pointer's art at Settings.cursor_size: enlarged by feel.json's
## cursor_scale with hard edges, at most 256 pixels across (the most a pointer
## may be). Made once per size.
static func cursor_picture(art_id: String) -> Texture2D:
	var texture := AssetDB.get_texture(art_id)
	var times := float(JsonFile.feel("cursor_scale").get(Settings.cursor_size, 1.0))
	if texture == null or times <= 1.0:
		return texture
	var key := "%s@%s" % [art_id, times]
	if not _cursors.has(key):
		var image := texture.get_image()
		var wanted := (Vector2(image.get_size()) * times).round()
		wanted *= minf(1.0, 256.0 / maxf(wanted.x, wanted.y))
		image.resize(int(wanted.x), int(wanted.y), Image.INTERPOLATE_NEAREST)
		_cursors[key] = ImageTexture.create_from_image(image)
	return _cursors[key]


# A copy of the theme file with the imported art's buttons, frames and fonts.
static func _build() -> Theme:
	var result: Theme = (load(THEME_PATH) as Theme).duplicate()
	var button := result.get_constant("button_margin", "UIKit")
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		result.set_stylebox(state, "HommButton", _box("ui/button_" + state, button))
	result.set_stylebox("hover_pressed", "HommButton", result.get_stylebox("pressed", "HommButton"))
	# The focus box is drawn over the others: the focused button looks lit, as when hovered.
	result.set_stylebox("focus", "HommButton", result.get_stylebox("hover", "HommButton"))
	var panels := {
		"HommWindow": ["ui/window_frame", "window_margin"],
		"HommTitleBar": ["ui/window_title", "title_margin"],
		"HommPanel": ["ui/panel_bg", "panel_margin"],
		"HommStatusBar": ["ui/status_bar", "status_margin"],
		"HommTooltip": ["ui/tooltip", "tooltip_margin"],
	}
	for type: String in panels:
		var margin := result.get_constant(panels[type][1], "UIKit")
		result.set_stylebox("panel", type, _box(panels[type][0], margin))
	# A control's plain tooltip_text comes up in the same box as a HommTooltip.
	result.set_stylebox("panel", "TooltipPanel", result.get_stylebox("panel", "HommTooltip"))
	_add_fonts(result)
	return result


# A Label not yet in a window measures itself with the default theme's Label
# font, whatever its theme_type_variation (Godot reads that once in a window).
# Sized then, it can't be smaller than that font's line: Godot's own was 23
# pixels, so a game label sized before add_child kept a taller box than asked
# and its text sat low in it. With the game's smallest font there, any box at
# least that tall is kept; one too small for its real font grows in the window,
# as it would anyway. null puts the engine's font back, at exit, so the game's
# font texture doesn't outlive the renderer. Every game label has UIKit's theme
# from a parent or its own, so this font is never drawn.
static func _share_fonts(source: Theme) -> void:
	var shared := ThemeDB.get_default_theme()
	if _engine_label_font.is_empty():
		_engine_label_font = [shared.get_font("font", "Label") if shared.has_font("font", "Label") else null,
				shared.get_font_size("font_size", "Label") if shared.has_font_size("font_size", "Label") else -1]
	var smallest: Font = null
	if source != null:
		for type: String in FONTS:
			var font: Font = AssetDB.get_font("ui/font/" + FONTS[type])
			if font != null and (smallest == null or font.get_height() < smallest.get_height()):
				smallest = font
	if smallest == null:
		shared.set_font("font", "Label", _engine_label_font[0])
		shared.set_font_size("font_size", "Label", _engine_label_font[1])
	else:
		shared.set_font("font", "Label", smallest)
		shared.set_font_size("font_size", "Label", (smallest as FontFile).fixed_size)


# The game's fonts carry their own shadow, so the theme's shadows and outlines go.
static func _add_fonts(result: Theme) -> void:
	for type: String in FONTS:
		var font: Font = AssetDB.get_font("ui/font/" + FONTS[type])
		if font == null:
			continue
		if type.is_empty():
			result.default_font = font
			result.default_font_size = font.fixed_size
			result.set_color("font_shadow_color", "Label", Color.TRANSPARENT)
			continue
		result.set_font("font", type, font)
		result.set_font_size("font_size", type, font.fixed_size)
		result.set_constant("outline_size", type, 0)
		result.set_color("font_shadow_color", type, Color.TRANSPARENT)


## A rect filled with a repeating texture whose pixel `at` lies in the rect's top
## left corner, so that it runs on from art painted from the same texture.
static func tiled(id: String, rect: Rect2, at: Vector2i) -> Control:
	var cut := Control.new()
	cut.clip_contents = true
	cut.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cut.position = rect.position
	cut.size = rect.size
	var fill := TextureRect.new()
	fill.texture = AssetDB.get_texture(id)
	fill.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fill.stretch_mode = TextureRect.STRETCH_TILE
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var start := Vector2(at).posmodv(fill.texture.get_size())
	cut.add_child(fill)
	# Anchored, so it still covers a rect that grows with the window.
	fill.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fill.offset_left = -start.x
	fill.offset_top = -start.y
	return cut


## A piece of a painted window, shown at another place.
static func cut_from(id: String, piece: Rect2i, at: Vector2) -> TextureRect:
	var part := AtlasTexture.new()
	part.atlas = AssetDB.get_texture(id)
	part.region = piece
	var picture := TextureRect.new()
	picture.texture = part
	picture.position = at
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return picture


# Nine-slice: the margin is both the fixed border and the space kept for content.
static func _box(id: String, margin: int) -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	box.texture = AssetDB.get_texture(id)
	box.set_texture_margin_all(margin)
	box.set_content_margin_all(margin)
	# Real textures such as leather repeat pixel for pixel, cut off where the box
	# ends: stretched to fit a whole number of times, they blur.
	box.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	box.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	return box
