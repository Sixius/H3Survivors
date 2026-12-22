class_name EdgedLabel
extends Label
## A label with a thin black edge all round its letters, for words written over
## the map or a creature's picture. HoMM3's fonts are pictures with a shadow to
## the right and below only, and Godot can't outline such a font, so the edge is
## the same words in black behind, a pixel to each other side.

const EDGE: Array[Vector2] = [Vector2(-1, -1), Vector2(-1, 0), Vector2(-1, 1), Vector2(0, -1), Vector2(1, -1)]

var _edges: Array[Label] = []


func _init() -> void:
	for at in EDGE:
		var edge := Label.new()
		edge.show_behind_parent = true
		edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		edge.add_theme_color_override("font_color", Color.BLACK)
		edge.set_anchors_preset(Control.PRESET_FULL_RECT)
		edge.offset_left = at.x
		edge.offset_right = at.x
		edge.offset_top = at.y
		edge.offset_bottom = at.y
		add_child(edge, false, Node.INTERNAL_MODE_FRONT)
		_edges.append(edge)


# Godot draws a label anew whenever its words, size or font change; the edge follows.
func _draw() -> void:
	for edge in _edges:
		edge.text = text
		edge.theme_type_variation = theme_type_variation
		edge.horizontal_alignment = horizontal_alignment
		edge.vertical_alignment = vertical_alignment
		edge.clip_text = clip_text
