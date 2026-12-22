class_name DamageNumber
extends Node2D
## A number rising from where damage was dealt, or a "+2 [icon]" for something
## gained, which can rise along with a moving unit. Pooled; FeelEffects moves and
## releases it.

## Between the number and its icon.
const ICON_GAP := 2.0
## Between one "+2 [icon]" and the next in a row of gains (show_gains()).
const GAIN_GAP := 6.0

var _label := Label.new()
var _icon := Sprite2D.new()
## The other "+2 [icon]" of a row of gains, after _label and _icon; hidden otherwise.
var _more_labels: Array[Label] = []
var _more_icons: Array[Sprite2D] = []
var _from := Vector2.ZERO
var _follow: Node2D
var _rise := 0.0
var _started := 0.0
var _seconds := 1.0
## Its settled size, how many times bigger it starts, and how long it takes to settle.
var _size := 1.0
var _pop := 1.0
var _pop_seconds := 0.0


func _init() -> void:
	_setup_pair(_label, _icon)


# Makes a label and the icon after it ready, as children of this node.
func _setup_pair(label: Label, icon: Sprite2D) -> void:
	label.theme = UIKit.theme()
	label.theme_type_variation = &"HommOutlinedLabel"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(label)
	icon.centered = false
	add_child(icon)


## Several things gained side by side in one row, "+250 [gold]  +5 [crystal]",
## each gains entry {"amount", "icon"}, rising as show_number() with an icon.
func show_gains(gains: Array[Dictionary], at: Vector2, color: Color, rise: float, seconds: float,
		follow: Node2D = null) -> void:
	if gains.is_empty():
		return
	var first: Dictionary = gains[0]
	show_number(first["amount"], at, color, rise, seconds, first["icon"], follow)
	while _more_labels.size() < gains.size() - 1:
		var label := Label.new()
		var icon := Sprite2D.new()
		_setup_pair(label, icon)
		_more_labels.append(label)
		_more_icons.append(icon)
	var labels: Array[Label] = [_label]
	var icons: Array[Sprite2D] = [_icon]
	for i in range(1, gains.size()):
		var label := _more_labels[i - 1]
		var icon := _more_icons[i - 1]
		label.text = "+" + str(maxi(roundi(float(gains[i]["amount"])), 1))
		label.add_theme_color_override("font_color", color)
		label.reset_size()
		label.visible = true
		icon.texture = gains[i]["icon"]
		icon.visible = icon.texture != null
		icon.scale = Vector2.ONE
		labels.append(label)
		icons.append(icon)
	# Laid out again as one row, centred.
	var width := 0.0
	for i in labels.size():
		width += labels[i].size.x + (ICON_GAP + icons[i].texture.get_width() if icons[i].visible else 0.0)
	width += GAIN_GAP * (labels.size() - 1)
	var left := -width / 2.0
	for i in labels.size():
		labels[i].position = Vector2(left, -labels[i].size.y / 2.0).floor()
		left += labels[i].size.x
		if icons[i].visible:
			icons[i].position = Vector2(left + ICON_GAP, -icons[i].texture.get_height() / 2.0).floor()
			left += ICON_GAP + icons[i].texture.get_width()
		left += GAIN_GAP


## With an icon, the number gets a "+" and the icon sits after it. With follow,
## at is from that node, and the number moves with it.
func show_number(amount: float, at: Vector2, color: Color, rise: float, seconds: float,
		icon: Texture2D = null, follow: Node2D = null) -> void:
	var shown := str(maxi(roundi(amount), 1))
	scale = Vector2.ONE
	_show(shown if icon == null else "+" + shown, at, color, rise, seconds, icon, follow)


## Words instead of a number, such as "Immune", size times as big (whole numbers keep the font sharp).
func show_text(text: String, at: Vector2, color: Color, rise: float, seconds: float, size := 1) -> void:
	scale = Vector2.ONE * maxi(size, 1)
	_show(text, at, color, rise, seconds, null, null)


## A small picture and words after it, such as a spell's icon and "Upgraded",
## rising with follow. The picture is drawn icon_scale times its size.
func show_icon_text(text: String, at: Vector2, color: Color, rise: float, seconds: float,
		icon: Texture2D, icon_scale: float, follow: Node2D = null) -> void:
	scale = Vector2.ONE
	_show(text, at, color, rise, seconds, icon, follow, icon_scale)


## Call after show_number(): drawn size times as big, starting bigger times
## that and settling over seconds, so a hit stands out (the font is unchanged).
func pop(size: float, bigger: float, seconds: float) -> void:
	_size = size
	_pop = bigger
	_pop_seconds = seconds
	scale = Vector2.ONE * _size * (_pop if _pop_seconds > 0.0 else 1.0)


# Shows text (with an icon after it, or before it at icon_first_scale) and
# starts it rising.
func _show(text: String, at: Vector2, color: Color, rise: float, seconds: float,
		icon: Texture2D, follow: Node2D, icon_first_scale := 0.0) -> void:
	_size = scale.x
	_pop = 1.0
	_pop_seconds = 0.0
	for i in _more_labels.size():
		_more_labels[i].visible = false
		_more_icons[i].visible = false
	_label.text = text
	_label.add_theme_color_override("font_color", color)
	_label.reset_size()
	_icon.texture = icon
	_icon.visible = icon != null
	# The icon after the number, or, with icon_first_scale, before the words
	# at that scale (smoothed, as it is drawn smaller than its pixels).
	var icon_first := icon != null and icon_first_scale > 0.0
	_icon.scale = Vector2.ONE * (icon_first_scale if icon_first else 1.0)
	_icon.texture_filter = TEXTURE_FILTER_LINEAR if icon_first else TEXTURE_FILTER_PARENT_NODE
	var icon_size := icon.get_size() * _icon.scale if icon != null else Vector2.ZERO
	var width := _label.size.x
	if icon != null:
		width += ICON_GAP + icon_size.x
	var left := -width / 2.0
	_label.position = Vector2(left + (icon_size.x + ICON_GAP if icon_first else 0.0), -_label.size.y / 2.0).floor()
	if icon != null:
		_icon.position = Vector2(left if icon_first else _label.position.x + _label.size.x + ICON_GAP,
				-icon_size.y / 2.0).floor()
	_from = at
	_follow = follow
	_rise = rise
	_seconds = seconds
	_started = GameClock.now()
	modulate.a = 1.0
	_place(0.0)


## How tall it stands, the icon included.
func height() -> float:
	var tallest := maxf(_label.size.y, _icon.texture.get_height() * _icon.scale.y if _icon.visible else 0.0)
	for i in _more_labels.size():
		if _more_labels[i].visible:
			tallest = maxf(tallest, _more_labels[i].size.y)
		if _more_icons[i].visible:
			tallest = maxf(tallest, _more_icons[i].texture.get_height())
	return tallest * scale.y


## Whether its words and another's would be written over each other.
func lies_over(other: DamageNumber) -> bool:
	var between := (position - other.position).abs()
	return between.x < (_label.size.x * scale.x + other._label.size.x * other.scale.x) / 2.0 \
			and between.y < (height() + other.height()) / 2.0


## Starts that much higher.
func lift(by: float) -> void:
	_from.y -= by
	_place(0.0)


## How far it has risen so far.
func rise_so_far() -> float:
	return _rise * clampf((GameClock.now() - _started) / _seconds, 0.0, 1.0)


## False once its time is up.
func advance() -> bool:
	var progress := (GameClock.now() - _started) / _seconds
	if progress >= 1.0:
		return false
	_place(progress)
	if _pop_seconds > 0.0:
		var settled := clampf((GameClock.now() - _started) / _pop_seconds, 0.0, 1.0)
		scale = Vector2.ONE * _size * lerpf(_pop, 1.0, settled)
	# Solid for the first half, then fades.
	modulate.a = minf(2.0 - progress * 2.0, 1.0)
	return true


# Puts it where it has risen to, following its node if it has one.
func _place(progress: float) -> void:
	var base := _follow.position if is_instance_valid(_follow) else Vector2.ZERO
	position = (base + _from + Vector2.UP * _rise * progress).round()
