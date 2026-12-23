class_name SpellEffect
extends Node2D
## A pooled picture or animation for spells. Positions are on the ground, like
## creatures'; the picture can be lifted to body height.

var _sprite := AnimatedSprite2D.new()
## Made the first time this node shows a ray.
var _ray: Line2D
## A bolt's bright middle over _ray's glow, made the first time one is shown.
var _core: Line2D
## While a bolt shows: its length, how far its kinks reach, and when it next
## takes a new crooked shape.
var _bolt_length := 0.0
var _bolt_jag := 0.0
var _bolt_flicker := 0.0
var _bolt_next := 0.0
var _bolt_shape := 0


func _init() -> void:
	_sprite.centered = false
	add_child(_sprite)


## size is in pixels. A zero height keeps the art's proportions at that width, and
## Vector2.ZERO its own size. Flat effects lie on the ground, under the units.
## The animation loops until play_once() is called.
func show_art(art_id: String, size: Vector2, flat := false, height := 0.0) -> void:
	var frames := AssetDB.get_frames(art_id)
	var drawn := frames.get_frame_texture("idle", 0).get_size()
	var anchors: Dictionary = frames.get_meta("anchors", {})
	_sprite.visible = true
	_sprite.flip_h = false
	_sprite.flip_v = false
	if _ray != null:
		_ray.visible = false
	_hide_bolt()
	_sprite.sprite_frames = frames
	_sprite.offset = -(anchors.get("idle", drawn / 2.0) as Vector2)
	if size == Vector2.ZERO:
		_sprite.scale = Vector2.ONE
	elif size.y == 0.0:
		_sprite.scale = Vector2.ONE * size.x / drawn.x
	else:
		_sprite.scale = size / drawn
	_sprite.rotation = 0.0
	lift(height)
	z_index = -1 if flat else 0
	modulate = Color.WHITE
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_PARENT_NODE
	_sprite.play("idle")
	_sprite.set_frame_and_progress(0, 0.0)


## Switches to a single run through the frames and returns how long it takes.
func play_once() -> float:
	var frames := _sprite.sprite_frames
	# "death" holds the same frames as "idle" for one-image-set art, without looping.
	_sprite.play("death")
	_sprite.set_frame_and_progress(0, 0.0)
	return frames.get_frame_count("death") / frames.get_animation_speed("death")


## Draws the picture (and any ray) height pixels above the node's ground position.
func lift(height: float) -> void:
	_sprite.position = Vector2(0, -height)
	if _ray != null:
		_ray.position = Vector2(0, -height)
	if _core != null:
		_core.position = Vector2(0, -height)


## Draws the picture width pixels wide, keeping its proportions.
func fit_width(width: float) -> void:
	_sprite.scale = Vector2.ONE * width / _sprite.sprite_frames.get_frame_texture("idle", 0).get_size().x


## Drawn far larger than the art: its pixels blend into each other instead of
## showing as squares, until the next show_art().
func smooth() -> void:
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR


## Makes the picture factor times bigger.
func scale_by(factor: float) -> void:
	_sprite.scale *= factor


## True for art anchored along its bottom edge.
func stands_on_ground() -> bool:
	var drawn := _sprite.sprite_frames.get_frame_texture("idle", 0).get_size()
	return is_equal_approx(_sprite.offset.y, -drawn.y)


## Turns standing art round its middle to an angle, in radians, and stands it
## on the ground again: its lowest point at the node's position.
func stand_turned(angle: float) -> void:
	var drawn := _sprite.sprite_frames.get_frame_texture("idle", 0).get_size()
	var shown := drawn * _sprite.scale.abs()
	_sprite.offset = -drawn / 2.0
	_sprite.rotation = angle
	_sprite.position = Vector2(0.0, -(absf(cos(angle)) * shown.y + absf(sin(angle)) * shown.x) / 2.0)


## Shows the picture mirrored left to right, or not; show_art sets it back.
func mirror(mirrored: bool) -> void:
	_sprite.flip_h = mirrored


## Turns a picture drawn pointing down to the right by slant (radians) to point
## at angle: mirrored left to right when it goes left and top to bottom when it
## goes up, then turned the rest of the way.
func turn_slanted(angle: float, slant: float) -> void:
	var way := Vector2.from_angle(angle)
	var across := -1.0 if way.x < 0.0 else 1.0
	var down := -1.0 if way.y < 0.0 else 1.0
	_sprite.flip_h = across < 0.0
	_sprite.flip_v = down < 0.0
	_sprite.rotation = angle - atan2(down * sin(slant), across * cos(slant))


## Turns the picture (and any ray) to an angle, in radians.
func turn_to(angle: float) -> void:
	_sprite.rotation = angle
	if _ray != null:
		_ray.rotation = angle
	if _core != null:
		_core.rotation = angle


## A streak of light in place of the picture, until the next show_art().
func show_ray(outer: Color, core: Color, length: float, width: float, height: float) -> void:
	if _ray == null:
		_ray = Line2D.new()
		add_child(_ray)
	_sprite.visible = false
	_hide_bolt()
	_ray.visible = true
	_ray.points = PackedVector2Array([Vector2(-length / 2.0, 0), Vector2(length / 2.0, 0)])
	_ray.width = width
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color(outer, 0.2), core])
	_ray.gradient = gradient
	_ray.position = Vector2(0, -height)
	z_index = 0
	modulate = Color.WHITE


## A crooked bolt of lightning in place of the picture, until the next
## show_art(): a wide glow in outer with a thin core over it, kinked up to jag
## pixels either side and taking a new shape every flicker seconds.
func show_bolt(outer: Color, core: Color, length: float, width: float, height: float, jag: float,
		flicker: float) -> void:
	show_ray(Color(outer, outer.a * 0.6), outer, length, width * 3.0, height)
	_ray.gradient = null
	_ray.default_color = Color(outer, outer.a * 0.45)
	_ray.joint_mode = Line2D.LINE_JOINT_ROUND
	if _core == null:
		_core = Line2D.new()
		_core.joint_mode = Line2D.LINE_JOINT_ROUND
		add_child(_core)
	_core.visible = true
	_core.width = width
	_core.default_color = core
	_core.position = _ray.position
	_core.rotation = _ray.rotation
	_bolt_length = length
	_bolt_jag = jag
	_bolt_flicker = flicker
	_bolt_shape = 0
	_bolt_next = GameClock.now() + flicker
	_reshape_bolt()
	set_process(true)


# While a bolt shows, gives it a new crooked shape every flicker seconds.
func _process(_delta: float) -> void:
	if _bolt_length <= 0.0:
		set_process(false)
		return
	if GameClock.now() >= _bolt_next:
		_bolt_next = GameClock.now() + _bolt_flicker
		_bolt_shape += 1
		_reshape_bolt()


# A new zigzag from end to end. Looks only, so it comes from a hash of this node
# and the shape's number rather than Rng, leaving the run's sequence alone.
func _reshape_bolt() -> void:
	var kinks := maxi(int(_bolt_length / 18.0), 2)
	var points := PackedVector2Array()
	for i in kinks + 1:
		var share := float(i) / kinks
		var off := 0.0
		if i > 0 and i < kinks:
			off = (posmod(hash([get_instance_id(), _bolt_shape, i]), 2001) / 1000.0 - 1.0) * _bolt_jag
		points.append(Vector2(lerpf(-_bolt_length / 2.0, _bolt_length / 2.0, share), off))
	_ray.points = points
	_core.points = points


# Stops the bolt's flicker and hides its core.
func _hide_bolt() -> void:
	_bolt_length = 0.0
	if _core != null:
		_core.visible = false
	if _ray != null:
		_ray.joint_mode = Line2D.LINE_JOINT_SHARP


## Another picture of the same size, keeping place and scale. mirrored flips it.
func swap_art(art_id: String, mirrored := false) -> void:
	_sprite.sprite_frames = AssetDB.get_frames(art_id)
	_sprite.flip_h = mirrored
	_sprite.play("idle")
