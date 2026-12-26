class_name PixelEdges
extends RefCounted
## Finds pictures whose edge falls on a screen pixel's very centre. There the
## card can draw a row of the pixels beside the picture (a dark line over a
## gold pile), so the camera keeps whole and half pixels off it
## (Hero._steady_view). The debug command pixel_edges lists them; things that
## stand at any place (creatures, allies, experience) are on one now and then by chance.

## How close to a pixel's centre counts as on it, in screen pixels.
const NEAR := 0.001


## One line per picture under root drawn with an edge on a pixel's centre: its
## path and which edges. Turned and hidden pictures are left out.
static func find(root: Node) -> Array[String]:
	var found: Array[String] = []
	_walk(root, found)
	return found


# Adds the node's line to found when an edge of its picture is on a pixel's centre,
# then goes on to its children. Hidden nodes are left out with all under them.
static func _walk(node: Node, found: Array[String]) -> void:
	var item := node as CanvasItem
	if item != null and not item.is_visible_in_tree():
		return
	var rect := _picture_rect(node)
	if rect.has_area():
		var to_screen := (node as CanvasItem).get_global_transform_with_canvas()
		if is_zero_approx(to_screen.get_skew()) and is_zero_approx(fmod(to_screen.get_rotation(), PI)):
			var corner_a := to_screen * rect.position
			var corner_b := to_screen * rect.end
			var edges: Array[String] = []
			for edge: Array in [["left", corner_a.x], ["right", corner_b.x], ["top", corner_a.y], ["bottom", corner_b.y]]:
				if _on_centre(edge[1]):
					edges.append(edge[0])
			if not edges.is_empty():
				found.append("%s (%s)" % [node.get_path(), ", ".join(edges)])
	for child in node.get_children():
		_walk(child, found)


# The picture's rectangle in the node's own coordinates; empty for anything else.
static func _picture_rect(node: Node) -> Rect2:
	if node is Sprite2D:
		return (node as Sprite2D).get_rect() if (node as Sprite2D).texture != null else Rect2()
	if node is AnimatedSprite2D:
		var sprite := node as AnimatedSprite2D
		if sprite.sprite_frames == null or not sprite.sprite_frames.has_animation(sprite.animation) \
				or sprite.sprite_frames.get_frame_count(sprite.animation) == 0:
			return Rect2()
		var texture := sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
		if texture == null:
			return Rect2()
		var size := texture.get_size()
		var at := sprite.offset - (size / 2.0 if sprite.centered else Vector2.ZERO)
		return Rect2(at, size)
	return Rect2()


# Whether a screen coordinate lies on a pixel's centre: a whole number plus a half.
static func _on_centre(at: float) -> bool:
	return absf(fposmod(at, 1.0) - 0.5) < NEAR
