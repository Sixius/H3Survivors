class_name UnitSprite
extends Node2D
## Animated sprite shared by the Hero and creatures. The node's position is the
## art's anchor point. Art with directional groups faces the way it moves, if
## Settings.hero_directions is on; otherwise it faces left or right. After a
## turn it keeps its facing for a moment, and it turns only once the new way has
## been wanted for a moment without a break ("turning" in feel.json), so a unit
## jostled in a crowd doesn't flick back and forth. A creature idling or walking
## shows HoMM3's turning as it turns; it moves, and counts as facing the new way,
## from the start, and anything else it does cuts the turning short. One whose
## turning art stands on the ground ("landed") flips in flight instead.

signal finished(group: String)

## Per eighth of a turn, clockwise from right. Left-hand ones are mirrored.
const SECTOR_DIRECTIONS: Array[String] = [
	"", "down_right", "down", "down_right", "", "up_right", "up", "up_right",
]
const MIRRORED_SECTORS: Array[int] = [3, 4, 5]
## Groups whose art may have forms aimed up or down.
const AIM_GROUPS: Array[String] = ["shoot", "attack", "cast"]
## Radians from level within which a shot counts as straight, as in VCMI.
const STRAIGHT_SHOT := 0.2
## Radians from level within which a blow counts as straight: halfway between
## HoMM3's straight hex neighbour (level) and its diagonal ones (60 degrees).
const STRAIGHT_BLOW := PI / 6.0
const OUTLINE := preload("res://scripts/effects/outline.gdshader")
## The groups in which a Devil goes up in flames and comes out of them.
const FLAMES: Array[String] = ["vanish", "appear"]

## Steps through the loop so that units made one after another are far apart.
static var _next_phase := 0.0

var _sprite := AnimatedSprite2D.new()
## Where in its idle and move loops a creature starts, from 0 to 1.
var _phase := 0.0
## Whether the loop on screen was started with _phase.
var _spread := false
var _group := "idle"
var _base_group := "idle"
var _direction := ""
## When the flash ends, on GameClock.
var _flash_until := 0.0
var _flashing := false
## The line round the body (set_outline()), or null. It stays through a flash.
var _outline: ShaderMaterial
## Its width in the art's pixels, while it shows (_fit_outline()).
var _outline_width := 0.0
## Seconds a turn holds before the next may happen. Set by setup().
var turn_hold := 0.0
## How far sideways a walk must go, as a share of its speed, to turn the unit.
var _min_sideways := 0.0
## Until when, on GameClock, the last turn holds.
var _turn_until := 0.0
## Seconds a new facing must be wanted without a break before the unit turns.
var _settle := 0.0
## Pixels sideways within which face() leaves the facing as it is.
var _dead_zone := 0.0
## The facing last asked for and, on GameClock, since when without a break.
var _want_direction := ""
var _want_left := false
var _want_since := 0.0
## Whether the unit faces left. The sprite's scale says so too, except mid-spin.
var _left := false
## Seconds HoMM3's turning takes, there and round; 0 flips at once.
var _turn_seconds := 0.0
## When the turning on screen started, on GameClock; below 0 when not turning.
var _turning_from := -1.0
## Whether its turning art stands on the ground, so it isn't shown on the move.
var _turns_landed := false
## feel.json's attack_spin when this unit spins as it attacks, else {}.
var _spin: Dictionary = {}
## When the spin started, on GameClock; below 0 when not spinning.
var _spin_from := -1.0
## How long this spin lasts, in seconds.
var _spin_seconds := 0.0
## Which way the last shoot_at() or attack_at() aimed: "up", "middle" or "down".
var _aim := "middle"
## Held still by hold().
var _held := false
## Holding HoMM3's defending pose (brace()).
var _braced := false
## How many times faster than its art the group on screen plays (play()'s within).
var _pace := 1.0
## The art id it was set up with.
var _id := ""
## Whether _directions_frames has directional groups ("move_down"); looked up
## again only when the sprite's frames change.
var _directions := false
var _directions_frames: SpriteFrames
## _animation_for()'s last answer for a facing, and what it was worked out from.
var _directed := ""
var _directed_group := ""
var _directed_way := ""
var _directed_frames: SpriteFrames


func _init() -> void:
	_sprite.centered = false
	set_process(false)
	_sprite.animation_finished.connect(_on_animation_finished)
	_sprite.frame_changed.connect(_fit_outline)
	add_child(_sprite)


## Also resets the state, so pooled units can be reused.
func setup(id: String) -> void:
	_sprite.sprite_frames = AssetDB.get_frames(id)
	_id = id
	_sprite.scale.x = 1.0
	_left = false
	_outline = null
	_end_flash()
	scale = Vector2.ONE * AssetDB.unit_scale(id)
	_base_group = "idle"
	_direction = ""
	_aim = "middle"
	_held = false
	_braced = false
	_pace = 1.0
	_turn_until = 0.0
	_want_direction = ""
	_want_left = false
	var turning := JsonFile.feel("turning")
	var creature := id.begins_with("creature/")
	turn_hold = float(turning.get("hold_seconds" if creature else "hero_hold_seconds", 0.0))
	_min_sideways = float(turning.get("min_sideways", 0.0)) if creature else 0.0
	_settle = float(turning.get("settle_seconds", 0.0)) if creature else 0.0
	_dead_zone = float(turning.get("dead_zone", 0.0)) if creature else 0.0
	_turn_seconds = float(turning.get("turn_seconds", 0.0)) if creature else 0.0
	_turning_from = -1.0
	_turns_landed = creature and id.trim_prefix("creature/") in (turning.get("landed", []) as Array)
	_end_spin()
	var spin := JsonFile.feel("attack_spin")
	_spin = spin if creature and id.trim_prefix("creature/") in (spin.get("creatures", []) as Array) else {}
	_phase = 0.0
	if id.begins_with("creature/"):
		_next_phase = fposmod(_next_phase + 0.618034, 1.0)
		_phase = _next_phase
	_start("idle")


## Draws the sprite with material (flash.gdshader) for a moment. Its own tint
## is left alone.
func flash(material: ShaderMaterial, seconds: float) -> void:
	if _outline != null:
		_outline.set_shader_parameter("flash_color", material.get_shader_parameter("flash_color"))
	else:
		_sprite.material = material
	_flashing = true
	_flash_until = GameClock.now() + seconds
	set_process(true)


## Draws a line round the body, as HoMM3 does round a stack in battle, width of
## the art's pixels wide. With pulse above 0 it darkens by that share once every
## pulse_seconds; otherwise its colour stays steady. setup() takes it away.
func set_outline(color: Color, width: float, pulse := 0.0, pulse_seconds := 1.0) -> void:
	_outline = ShaderMaterial.new()
	_outline.shader = OUTLINE
	_outline.set_shader_parameter("outline_color", color)
	_outline_width = width
	_outline.set_shader_parameter("pulse", pulse)
	_outline.set_shader_parameter("pulse_seconds", pulse_seconds)
	_sprite.material = _outline
	_flashing = false
	_fit_outline()


## Whether a line is drawn round the body (set_outline).
func has_outline() -> bool:
	return _outline != null


## Takes the line round the body away.
func clear_outline() -> void:
	_outline = null
	if not _flashing:
		_sprite.material = null


# Tells the outline where the frame on screen lies in its texture. The Devils'
# flames get no line: they are drawn as loose dots, each of which would get its own.
func _fit_outline() -> void:
	if _outline == null or _sprite.sprite_frames == null:
		return
	var texture := _sprite.sprite_frames.get_frame_texture(_sprite.animation, _sprite.frame)
	var region := Rect2(0.0, 0.0, 1.0, 1.0)
	var sheet := texture as AtlasTexture
	if sheet != null and sheet.atlas != null:
		var size := sheet.atlas.get_size()
		region = Rect2(sheet.region.position / size, sheet.region.size / size)
	_outline.set_shader_parameter("outline_width", 0.0 if _group in FLAMES else _outline_width)
	_outline.set_shader_parameter("region", Vector4(region.position.x, region.position.y, region.size.x, region.size.y))


## Holds the animation still, or lets it play on (Tactics).
func hold(on: bool) -> void:
	if on and _turning_from >= 0.0:
		_start(_base_group)
	_held = on
	_sprite.speed_scale = 0.0 if on else _pace


## Holds HoMM3's defending pose while on (an enemy stopped by a stack's
## Defend): "defend" plays and stays on its last frame in place of idle or
## move, and comes back after a hit or a blow; off, back to idle or move. Art
## without "defend" goes on as it was.
func brace(on: bool) -> void:
	if on == _braced:
		return
	_braced = on
	if on and _sprite.sprite_frames.has_animation("defend") and _group in AssetDB.LOOPING_GROUPS:
		_start("defend")
	elif not on and _group == "defend" and not _sprite.is_playing():
		_start(_base_group)


## True while a flash() is showing.
func is_flashing() -> bool:
	return _flashing


# Runs only while flashing, spinning or turning: ends the flash on time, moves the others on.
func _process(_delta: float) -> void:
	if _flashing and GameClock.now() >= _flash_until:
		_end_flash()
	if _spin_from >= 0.0:
		_turn_spin()
	if _turning_from >= 0.0:
		_turn_round()


# Back to the outline (or no material) after a flash.
func _end_flash() -> void:
	_flashing = false
	if _outline != null:
		_outline.set_shader_parameter("flash_color", Color(0.0, 0.0, 0.0, 0.0))
	_sprite.material = _outline
	set_process(_is_moving_art())


# Starts the attack spin (feel.json attack_spin), the way the unit faces. It
# lasts no longer than the group it spins with, so it never slows the blow.
func _start_spin() -> void:
	_spin_from = GameClock.now()
	_spin_seconds = minf(float(_spin["seconds"]), group_seconds(_sprite.animation))
	set_process(true)


# Turns the art round an upright line through the middle of its frame, as a
# card spun on its edge, easing out, until the spin ends.
func _turn_spin() -> void:
	var share := (GameClock.now() - _spin_from) / maxf(_spin_seconds, 0.001)
	if share >= 1.0:
		_end_spin()
		return
	var eased := 1.0 - pow(1.0 - share, 3.0)
	var side := -1.0 if _left else 1.0
	var width := cos(eased * TAU * float(_spin["turns"])) * side
	var texture := _sprite.sprite_frames.get_frame_texture(_sprite.animation, _sprite.frame)
	var size := texture.get_size() if texture != null else Vector2.ZERO
	var middle := _sprite.offset.x + size.x / 2.0
	_sprite.scale.x = width
	_sprite.position.x = middle * side - middle * width


# Back to facing plainly left or right after the attack spin.
func _end_spin() -> void:
	_spin_from = -1.0
	_sprite.scale.x = -1.0 if _left else 1.0
	_sprite.position = Vector2.ZERO
	set_process(_flashing or _is_moving_art())


# Whether a spin or a turning is on.
func _is_moving_art() -> bool:
	return _spin_from >= 0.0 or _turning_from >= 0.0


# Starts HoMM3's turning, from the way the sprite is still drawn to _left. False
# when it can't show now: no art for it, or something else is playing.
func _start_turning() -> bool:
	if _turns_landed and _base_group == "move":
		return false
	if _turn_seconds <= 0.0 or _held or _spin_from >= 0.0 or not _sprite.sprite_frames.has_animation(AssetDB.TURN_GROUP) \
			or not (_group in AssetDB.LOOPING_GROUPS or _group in AssetDB.STEP_GROUPS):
		return false
	_group = _base_group
	_turning_from = GameClock.now()
	_show(AssetDB.TURN_GROUP)
	_sprite.pause()
	set_process(true)
	return true


# The turning's picture due now: to facing the player, then on to the other side,
# the same pictures mirrored and backwards. Then back to idle or move.
func _turn_round() -> void:
	var share := (GameClock.now() - _turning_from) / _turn_seconds
	if share >= 1.0:
		_start(_base_group)
		return
	var count := _sprite.sprite_frames.get_frame_count(AssetDB.TURN_GROUP)
	var step := int(share * count * 2)
	var round_now := step >= count
	_sprite.scale.x = -1.0 if _left == round_now else 1.0
	_sprite.frame = count * 2 - 1 - step if round_now else step


# Drops the turning, if any: the sprite is drawn the way the unit faces.
func _end_turning() -> void:
	if _turning_from < 0.0:
		return
	_turning_from = -1.0
	_sprite.scale.x = -1.0 if _left else 1.0
	set_process(_flashing or _is_moving_art())


## "attack", "shoot", "hit" and "defend" return to idle or move when done.
## "death" holds its last frame until setup() is called again, and "vanish"
## until something else is played. Only death cuts a vanish or an appear short;
## "hit" and "defend" never cut an "attack", a "shoot" or a "defend" short, so a
## unit braced against blows stays braced. "defend" shows "hit" on art without
## it. With within above 0, a group that takes longer than that many seconds
## plays faster, to end in time.
func play(group: String, within := 0.0) -> void:
	_play(group, "middle", within)


# play(), with the aim of a shot (shoot_at()). faster: times its usual pace, at
# least.
func _play(group: String, aim: String, within := 0.0, faster := 1.0) -> void:
	if _group == "death":
		return
	if _group in AssetDB.OPTIONAL_GROUPS and _sprite.is_playing() and group != "death" \
			and not group in AssetDB.OPTIONAL_GROUPS:
		return
	# A shooter hurt mid-shot would otherwise walk on while it should stand shooting.
	if group == "defend" and not _sprite.sprite_frames.has_animation("defend"):
		group = "hit"
	if (group == "hit" or group == "defend") and _group in ["attack", "shoot", "defend", "cast"] and _sprite.is_playing():
		return
	if group in AssetDB.LOOPING_GROUPS:
		_base_group = group
		if _turning_from >= 0.0:
			_group = group
			return
		if _group == group and _sprite.is_playing():
			_face_direction()
			return
	_aim = aim
	_start(group)
	if within > 0.0 or faster > 1.0:
		_pace = maxf(group_seconds(_sprite.animation) / within if within > 0.0 else 1.0, faster)
		_sprite.speed_scale = 0.0 if _held else _pace
	if not _spin.is_empty() and group in (_spin["groups"] as Array) and Rng.randf() < float(_spin.get("chance", 1.0)):
		_start_spin()


## Call each frame with the unit's velocity to pick idle or move and the facing.
func update_motion(velocity: Vector2) -> void:
	# First, as a turn looks at whether the unit is on the move.
	_base_group = "idle" if velocity.is_zero_approx() else "move"
	var directional := Settings.hero_directions
	if directional:
		var frames := _sprite.sprite_frames
		if frames != _directions_frames:
			_directions_frames = frames
			_directions = frames.has_animation("move_down")
		directional = _directions
	if not directional:
		_direction = ""
		if absf(velocity.x) > maxf(velocity.length() * _min_sideways, 0.0001):
			_turn(_direction, velocity.x < 0.0)
	elif not velocity.is_zero_approx():
		var sector := posmod(roundi(velocity.angle() / (PI / 4.0)), 8)
		_turn(SECTOR_DIRECTIONS[sector], sector in MIRRORED_SECTORS)
	if _braced and _group == "defend":
		return
	if _turning_from >= 0.0:
		_group = _base_group
		return
	# The same loop goes on, as in most frames: what play() below comes to.
	if _group == _base_group and _spread == Settings.spread_animations and _sprite.is_playing():
		_face_direction()
		return
	# HoMM3's step into a walk and out of it, where the art has them.
	var step := "move_start" if _group == "idle" and _base_group == "move" \
			else "move_stop" if _group == "move" and _base_group == "idle" else ""
	if not step.is_empty() and has_group(step):
		_start(step)
		return
	if _group in AssetDB.LOOPING_GROUPS:
		# The option was switched while this loop was playing.
		if _spread != Settings.spread_animations:
			_start(_group)
		play(_base_group)


## Turns art without directional groups left (negative x) or right. now turns
## even while the last turn holds, as for an attack or a shot at a target.
func face(x: float, now := false) -> void:
	if absf(x) > maxf(_dead_zone, 0.0001) or (now and not is_zero_approx(x)):
		_turn(_direction, x < 0.0, now)


# Changes direction and side, unless the last turn is still holding.
func _turn(direction: String, left: bool, at_once := false) -> void:
	if direction == _direction and left == _left:
		_want_direction = direction
		_want_left = left
		return
	var now := GameClock.now()
	if direction != _want_direction or left != _want_left:
		_want_direction = direction
		_want_left = left
		_want_since = now
	if not at_once and (now < _turn_until or now < _want_since + _settle):
		return
	_turn_until = now + turn_hold
	_direction = direction
	_left = left
	if not at_once and _start_turning():
		return
	_end_turning()
	if _spin_from < 0.0:
		_sprite.scale.x = -1.0 if left else 1.0


## Whether a shot toward direction goes "up", "middle" (straight) or "down", as
## VCMI picks HoMM3's shooting animation and launch point. straight: the radians
## from level that still count as straight.
static func aim_of(direction: Vector2, straight := STRAIGHT_SHOT) -> String:
	var elevation := atan2(-direction.y, absf(direction.x))
	return "up" if elevation > straight else "down" if elevation < -straight else "middle"


## Plays the attack for a blow toward direction: HoMM3's attack up or down where
## the art has it, else the straight one, as play("attack", within) does. The
## unit should face that way first (face()). faster: times its usual pace.
func attack_at(direction: Vector2, within := 0.0, faster := 1.0) -> void:
	_play("attack", aim_of(direction, STRAIGHT_BLOW), within, faster)


## Plays the shooting animation for a shot toward direction: HoMM3's shooting up
## or down where the art has it, else the straight one. The unit should face
## that way first (face()). The shot leaves once climax_reached(). within and
## faster as in attack_at().
func shoot_at(direction: Vector2, within := 0.0, faster := 1.0) -> void:
	_play("shoot", aim_of(direction), within, faster)


## Plays HoMM3's casting toward direction (up or down where the art has them)
## as a spell goes off; without casting art, the attack when or_attack, else
## nothing. Never cuts an attack, a shot or a cast short.
func cast_at(direction: Vector2, or_attack := true) -> void:
	if _group in ["attack", "shoot", "cast"] and _sprite.is_playing():
		return
	if has_group("cast"):
		_play("cast", aim_of(direction))
	elif or_attack:
		_play("attack", aim_of(direction, STRAIGHT_BLOW))


## Whether the shooting started by shoot_at() has reached the frame at which its
## shot leaves (HoMM3's climax frame, as VCMI times it), or has stopped. Art
## without a climax frame lets the shot go at once. For an "attack" on screen:
## whether it has reached the frame at which its blow lands, the middle one (as
## VCMI times HoMM3's melee; the game has no table for it).
func climax_reached() -> bool:
	if not _sprite.is_playing():
		return true
	if _group == "attack":
		var frames := _sprite.sprite_frames.get_frame_count(_sprite.animation)
		return frames <= 1 or _sprite.frame * 2 >= frames
	if _group != "shoot":
		return true
	var climax := int(_sprite.sprite_frames.get_meta("climax", 1))
	var count := _sprite.sprite_frames.get_frame_count(_sprite.animation)
	return _sprite.frame >= clampi(climax, 1, maxi(count, 1)) - 1


## Where a shot toward direction leaves the unit, from its position and as
## drawn (scaled and turned the way it shoots): HoMM3's point for shooting up,
## straight or down, picked as VCMI does. Art without launch points shoots from
## fallback_height above its position.
func launch_point(direction: Vector2, fallback_height: float) -> Vector2:
	var points: Dictionary = _sprite.sprite_frames.get_meta("launch", {})
	if points.is_empty():
		return Vector2(0.0, -fallback_height)
	var point: Vector2 = points.get(aim_of(direction), Vector2.ZERO)
	if direction.x < 0.0:
		point.x = -point.x
	return point * scale


## Whether it should stay put this frame: playing its attack or shoot while
## Settings.attacks_hold_still is on.
func holds_still() -> bool:
	return Settings.attacks_hold_still and (_group == "attack" or _group == "shoot") and _sprite.is_playing()


## The group playing: "idle", "move", "attack", "death" and so on.
func current_group() -> String:
	return _group


## Whether a group that doesn't loop has played to its end and is holding there.
func is_done() -> bool:
	return not _sprite.is_playing()


## Whether the art has this group of its own, not borrowed from another.
func has_group(group: String) -> bool:
	return _sprite.sprite_frames.has_animation(group)


## How long the group takes to play once.
func group_seconds(group: String) -> float:
	var frames := _sprite.sprite_frames
	return frames.get_frame_count(group) / maxf(frames.get_animation_speed(group), 0.001)


## The animation on screen, which may be a directional form of current_group().
func current_animation() -> String:
	return String(_sprite.animation)


## Whether the unit faces left (its art mirrored).
func is_facing_left() -> bool:
	return _left


# The animation to show for a group: an aimed shot or blow where the art has
# one, else the form for the way the unit faces, else the plain group.
func _animation_for(group: String) -> String:
	var frames := _sprite.sprite_frames
	if _aim != "middle" and group in AIM_GROUPS and frames.has_animation(group + "_" + _aim):
		return group + "_" + _aim
	if _direction.is_empty():
		return group
	# A loop asks again each frame, mostly with nothing changed.
	if group != _directed_group or _direction != _directed_way or frames != _directed_frames:
		_directed_group = group
		_directed_way = _direction
		_directed_frames = frames
		var directed := group + "_" + _direction
		_directed = directed if frames.has_animation(directed) else group
	return _directed


# Turning keeps the place in the animation, so the stride isn't restarted.
func _face_direction() -> void:
	var animation := _animation_for(_group)
	if animation == current_animation():
		return
	var frame := _sprite.frame
	var progress := _sprite.frame_progress
	_show(animation)
	_sprite.set_frame_and_progress(
			mini(frame, _sprite.sprite_frames.get_frame_count(animation) - 1), progress)


# Starts a group from its beginning, or a loop at the unit's own phase so a
# crowd doesn't walk in step.
func _start(group: String) -> void:
	_end_turning()
	_group = group
	_pace = 1.0
	_sprite.speed_scale = 0.0 if _held else 1.0
	_show(_animation_for(group))
	_spread = Settings.spread_animations
	var at := 0.0
	if _spread and group in AssetDB.LOOPING_GROUPS:
		at = _phase * _sprite.sprite_frames.get_frame_count(_sprite.animation)
	_sprite.set_frame_and_progress(int(at), at - int(at))


## The box round the solid pixels of its idle art for the way it faces (the
## shadow left out), from the unit's feet, as drawn: scaled and turned. The idle
## art for every group, so the box doesn't jump as the unit moves.
func solid_box() -> Rect2:
	var frames := _sprite.sprite_frames
	if _id == "" or frames == null or not frames.has_animation("idle") or frames.get_frame_texture("idle", 0) == null:
		return Rect2(position, Vector2.ZERO)
	var idle := "idle_" + _direction
	if _direction.is_empty() or not frames.has_animation(idle) or frames.get_frame_texture(idle, 0) == null:
		idle = "idle"
	var size := frames.get_frame_texture(idle, 0).get_size()
	var anchors: Dictionary = frames.get_meta("anchors", {})
	var box := AssetDB.solid_rect(_id, idle)
	box.position -= anchors.get(idle, size / 2.0) as Vector2
	if _left:
		box.position.x = -box.end.x
	return Rect2(position + box.position * scale, box.size * scale)


# Plays an animation with its anchor on the unit's position.
func _show(animation: String) -> void:
	var frames := _sprite.sprite_frames
	var anchors: Dictionary = frames.get_meta("anchors", {})
	var size := frames.get_frame_texture(animation, 0).get_size()
	_sprite.offset = -(anchors.get(animation, size / 2.0) as Vector2)
	_sprite.play(animation)
	_fit_outline()


# A group that doesn't loop has ended: says so, then goes back to idle or move
# (death and vanish hold their last frame, and so does defend while braced).
func _on_animation_finished() -> void:
	var group := _group
	finished.emit(group)
	if _braced and group == "defend":
		return
	if group != "death" and group != "vanish" and _group == group:
		_start("defend" if _braced and _sprite.sprite_frames.has_animation("defend") else _base_group)
