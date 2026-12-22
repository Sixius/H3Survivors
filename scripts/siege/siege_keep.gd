class_name SiegeKeep
extends Node2D
## The flag on the enemy castle's keep: stage 5 of docs/SIEGE-PLAN.md.
##
## While the Hero stands inside the walls in the oval round the keep, a
## flag in the Hero's colour climbs a pole on the keep's top; away from it, it
## sinks at a share of that speed. Only the Hero counts. When it reaches the top
## the castle is taken: taken is sent once, and the flag stays up for the run.
## A few small fireworks then burst over the keep (rules.fireworks).
## The pole and flag are drawn among the units, in front of the keep's strips.

## The flag is at the top of its pole.
signal taken

const FIREWORKS := preload("res://scripts/siege/siege_fireworks.gd")

## The rules under "keep" in siege.json.
var rules: Dictionary = {}
## How far up the flag is, 0 to 1.
var progress := 0.0
## Takes a text to show, as Run.announce.
var announce: Callable = func(_text: String) -> void: pass

var _castle: SiegeCastle
var _map: WorldMap
var _hero: Hero
var _taken := false
## The keep's ground in map pixels: its picture from its top down to its foot.
var _keep_box := Rect2()
## On the ground round the keep: the area the Hero must stand in for the flag to
## rise (rules.zone).
var _zone := Node2D.new()
## The pole and the flag climbing it.
var _pole := Node2D.new()
var _flag := AnimatedSprite2D.new()
## The pole's foot and top, against _pole.
var _pole_foot := Vector2.ZERO
var _pole_top := Vector2.ZERO
## The flag rose last frame.
var _rising := false
## When the rising text may next be shown.
var _text_after := 0.0


## siege_rules: all of siege.json. Call after SiegeCastle has cut its strips.
func setup(castle: SiegeCastle, map: WorldMap, hero: Hero, siege_rules: Dictionary) -> void:
	_castle = castle
	_map = map
	_hero = hero
	rules = siege_rules["keep"]
	var scale: float = siege_rules["scale"]
	var box := castle.keep_box()
	var corner := map.siege_point(box.position)
	_keep_box = Rect2(corner, map.siege_point(box.end) - corner)
	var pole := Vector2(rules["pole"][0], rules["pole"][1])
	var height := float(rules["pole_height"])
	# In front of every strip the pole and flag stand over, as a tower's shooter,
	# but behind any shooter drawn over them (the keep's).
	var reach := Vector2(AssetDB.get_texture(rules["flag"]).get_width() * float(rules["flag_scale"]) + 2.0, height)
	var covered := Rect2(pole - Vector2(reach.x, reach.y), reach + Vector2(2.0, 0.0))
	var foot := minf(castle.front_foot(covered), castle.garrison.behind_shooters(covered))
	_pole.position = map.siege_point(Vector2(pole.x, foot))
	_pole_foot = Vector2(0.0, pole.y - foot) * scale
	_pole_top = _pole_foot - Vector2(0.0, height * scale)
	_pole.draw.connect(_draw_pole)
	_flag.sprite_frames = AssetDB.get_frames(rules["flag"])
	_flag.centered = false
	_flag.scale = Vector2.ONE * float(rules["flag_scale"]) * scale
	_flag.visible = false
	_flag.play("idle")
	_pole.add_child(_flag)
	castle.add_upright(_pole)
	if _zone.get_parent() == null:
		# The castle's first child: over its courtyard, under every picture of it.
		_zone.draw.connect(_draw_zone)
		_zone.modulate.a = 0.0
		castle.add_child(_zone)
		castle.move_child(_zone, 0)
	_place_flag()


## Whether the castle has been taken.
func is_taken() -> bool:
	return _taken


## Whether the Hero stands where the flag rises: inside the walls, in the
## keep's oval.
func at_keep() -> bool:
	if _hero == null or not _hero.is_alive() or _map.siege_ground == null:
		return false
	return in_zone(_hero.position)


## Whether a point is where the flag rises from: inside the walls, in the
## keep's oval.
func in_zone(pos: Vector2) -> bool:
	if _map == null or _map.siege_ground == null or not _map.siege_ground.is_inside(pos):
		return false
	var oval := zone_oval()
	var off: Vector2 = (pos - (oval[0] as Vector2)) / (oval[1] as Vector2)
	return off.length_squared() <= 1.0


## Raises the flag to the top now (console, tests).
func take() -> void:
	if _taken:
		return
	_taken = true
	progress = 1.0
	_place_flag()
	_zone.queue_redraw()
	taken.emit()
	var fireworks: Dictionary = rules.get("fireworks", {})
	if not fireworks.is_empty() and _castle != null:
		var show := FIREWORKS.new()
		show.setup(fireworks)
		_castle.add_child(show)
		show.global_position = _pole.global_position + _pole_top


# Raises the flag while the Hero stands in the keep's oval (faster with
# Intelligence) and lowers it while away; the castle is taken at the top.
func _process(delta: float) -> void:
	if _taken:
		return
	var seconds := float(rules["seconds"])
	var before := progress
	var rising := at_keep()
	if rising:
		# Intelligence raises it faster.
		progress = minf(progress + delta / seconds * _hero.stats.get_stat("interact_speed"), 1.0)
	else:
		progress = maxf(progress - delta * float(rules["sink"]) / seconds, 0.0)
	_fade_zone(rising, delta)
	var shows: Dictionary = rules.get("rising", {})
	if rising and not _rising and not shows.is_empty() and GameClock.now() >= _text_after:
		_text_after = GameClock.now() + float(shows["text_gap"])
		announce.call(shows["text"])
	_rising = rising
	if progress == before:
		return
	_place_flag()
	if progress >= 1.0:
		take()


# The flag's hoist on the pole, from its lowest spot at the foot to the top.
func _place_flag() -> void:
	_flag.visible = progress > 0.0
	var frame := _flag.sprite_frames.get_frame_texture("idle", 0) if _flag.sprite_frames != null else null
	var size := frame.get_size() * _flag.scale if frame != null else Vector2.ZERO
	var top := _pole_top.lerp(_pole_foot - Vector2(0.0, size.y), 1.0 - progress)
	# The art's hoist is its right edge, against the pole.
	_flag.position = top - Vector2(size.x + float(rules["pole_width"]) / 2.0, 0.0)
	_pole.queue_redraw()


## The oval the Hero raises the flag in, as [middle, radii] in map pixels:
## round the middle of the keep's picture and reach beyond it each way, so it
## is taller than wide as the keep is.
func zone_oval() -> Array:
	var reach := float(rules["reach"])
	return [_keep_box.get_center(), _keep_box.size / 2.0 + Vector2(reach, reach)]


# The line shows only while the Hero is raising the flag: it fades in then and
# out again when they leave.
func _fade_zone(rising: bool, delta: float) -> void:
	var seconds := float(rules.get("zone", {}).get("fade_seconds", 0.0))
	var step := delta / seconds if seconds > 0.0 else 1.0
	_zone.modulate.a = move_toward(_zone.modulate.a, 1.0 if rising else 0.0, step)


## How much of the line round the keep shows, 0 to 1 (tests).
func zone_shown() -> float:
	return _zone.modulate.a


# Shows where the flag starts to rise: a line round the oval, on the ground
# under the castle's pictures, so none of it shows in front of the keep or a
# wall. No tint, and it doesn't fill with the flag. Gone once the castle is
# taken.
func _draw_zone() -> void:
	var look: Dictionary = rules.get("zone", {})
	if look.is_empty() or _taken:
		return
	var edge: Array = look["color"]
	var oval := zone_oval()
	var middle := _zone.to_local(oval[0])
	var radii: Vector2 = oval[1]
	const STEPS := 96
	var points := PackedVector2Array()
	for i in STEPS + 1:
		var angle := TAU * i / STEPS
		points.append(middle + Vector2(cos(angle) * radii.x, sin(angle) * radii.y))
	_zone.draw_polyline(points, Color(edge[0], edge[1], edge[2], edge[3]), float(look["width"]))


# The flagpole, with the glow behind the flag.
func _draw_pole() -> void:
	_draw_glow()
	var color: Array = rules["pole_color"]
	_pole.draw_line(_pole_foot, _pole_top, Color(color[0], color[1], color[2], color[3]), float(rules["pole_width"]))


# A soft glow behind the flag while it is up and the castle not yet taken:
# pulsing as it rises, faint and steady as it sinks. Rings of falling strength
# stand in for a blur.
func _draw_glow() -> void:
	var shows: Dictionary = rules.get("rising", {})
	if shows.is_empty() or _taken or progress <= 0.0 or not _flag.visible:
		return
	var strength := float(shows["sinking_glow"])
	if _rising:
		strength = 0.6 + 0.4 * sin(GameClock.now() * TAU / float(shows["pulse_seconds"]))
	var frame := _flag.sprite_frames.get_frame_texture("idle", 0)
	var middle := _flag.position + (frame.get_size() * _flag.scale / 2.0 if frame != null else Vector2.ZERO)
	var parts: Array = shows["glow_color"]
	var radius := float(shows["glow_radius"])
	const RINGS := 22
	for i in RINGS:
		var share := 1.0 - float(i) / RINGS
		_pole.draw_circle(middle, radius * share, Color(parts[0], parts[1], parts[2], float(parts[3]) * strength / RINGS))
