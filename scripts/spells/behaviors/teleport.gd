extends SpellBase
## The Hero vanishes and reappears up to range away, where the fewest creatures
## stand within danger of them. Cast only when at least crowd creatures are
## within danger of the Hero, never otherwise, even when casting when full.
## For hurt_seconds after the Hero is hurt, creatures within hurt_danger count
## instead. The
## spot is on the map, off mountains and lakes, and off the castle's walls
## and moat. tries spots are tried round the Hero, at range and at half of it.
## Ultimate (door at 1): it becomes Dimension Door. The Hero no longer jumps by
## themselves: a left click on the map (SpellManager passes it to click) jumps
## there, once the spell's mana is full, and while it is, the pointer over the
## map shows HoMM3's teleport pointer. A spot the Hero may not stand on is not
## jumped to.

const DOOR_ART := "ui/cursor_teleport"

## Where the player clicked; Vector2.INF for nowhere.
var _clicked := Vector2.INF
var _pointer_shown := false
## When the Hero was last hurt, by GameClock.
var _hurt_at := -INF


static func needs(_data: Dictionary) -> Array[String]:
	return ["range", "danger", "hurt_danger", "hurt_seconds", "crowd", "tries"]


## Whether it would jump now: a crowd round the Hero, or as Dimension Door a click.
func has_target() -> bool:
	if is_door():
		return _clicked != Vector2.INF
	return _crowding(hero.position, _check_reach()) >= int(stat("crowd"))


## How far round the Hero creatures count towards crowd: wider lately hurt.
func _check_reach() -> float:
	if GameClock.now() - _hurt_at < stat("hurt_seconds"):
		return maxf(stat("danger"), stat("hurt_danger"))
	return stat("danger")


# Notes when the Hero was hurt, for hurt_danger.
func _on_hurt(_amount: float, _source: String) -> void:
	_hurt_at = GameClock.now()


## Whether it is Dimension Door now.
func is_door() -> bool:
	return stat("door") > 0.0


## Whether a click would jump now: Dimension Door with its mana full, while the
## Hero lives.
func is_ready() -> bool:
	return is_door() and manager.charge(id) >= 1.0 and hero.is_alive()


## A left click on the map at this spot. True if the Hero will jump there.
func click(spot: Vector2) -> bool:
	if not is_ready() or not _may_stand(spot):
		return false
	_clicked = spot
	return true


# Listens for the Hero being hurt, and shows Dimension Door's pointer over the
# map while a click would jump.
func update(_delta: float) -> void:
	if hero != null and not hero.hurt.is_connected(_on_hurt):
		hero.hurt.connect(_on_hurt)
	# Only over the map: over the panel and the bar the usual pointer.
	var ready := is_ready() and _over_map()
	if ready == _pointer_shown:
		return
	_pointer_shown = ready
	if ready and AssetDB.has_texture(DOOR_ART):
		var picture := UIKit.cursor_picture(DOOR_ART)
		Input.set_custom_mouse_cursor(picture, Input.CURSOR_ARROW, picture.get_size() / 2.0)
	else:
		UIKit.apply_cursor()


# Whether the mouse is over the map, not the HUD's panel or bar.
func _over_map() -> bool:
	var viewport := hero.get_viewport()
	if viewport == null:
		return false
	var mouse := viewport.get_mouse_position()
	var view := viewport.get_visible_rect().size - Vector2(UIKit.size("hud_panel_width"), UIKit.size("hud_bar_height"))
	return Rect2(Vector2.ZERO, view).has_point(mouse)


# Forgets a click and gives the usual pointer back.
func clear() -> void:
	_clicked = Vector2.INF
	if _pointer_shown:
		_pointer_shown = false
		UIKit.apply_cursor()


# Dimension Door jumps to the click; otherwise the jump goes to the spot round
# the Hero with the fewest creatures near, if fewer than where they stand.
func fire() -> bool:
	if not has_target():
		return false
	if is_door():
		var spot := _clicked
		_clicked = Vector2.INF
		if not _may_stand(spot):
			return false
		manager.animate(art("hit"), hero.position)
		hero.position = spot
		manager.animate(art("hit"), spot)
		play_cast_sound()
		return true
	var best := hero.position
	var fewest := _crowding(hero.position)
	var tries := int(stat("tries"))
	for i in tries:
		# Every other spot at half the range, turned half a step.
		var near := i % 2 == 1
		var angle := TAU * i / tries
		var spot := hero.position + Vector2.from_angle(angle) * stat("range") * (0.5 if near else 1.0)
		if not _may_stand(spot):
			continue
		var count := _crowding(spot)
		if count < fewest:
			fewest = count
			best = spot
	if best == hero.position:
		return false
	manager.animate(art("hit"), hero.position)
	hero.position = best
	manager.animate(art("hit"), best)
	play_cast_sound()
	return true


# How many creatures stand within danger (or reach) of a point.
func _crowding(at: Vector2, reach := -1.0) -> int:
	return SpatialGrid.overlap_circle(at, stat("danger") if reach < 0.0 else reach).size()


# Whether the Hero may stand there: on the map, not on mountains or lakes, not
# on the castle's walls or moat, and from outside not behind walls still whole.
func _may_stand(spot: Vector2) -> bool:
	var map := hero.map
	if map == null:
		return true
	if not map.clamp_to_edge(spot).is_equal_approx(spot) or not map.has_cell(map.cell_at(spot)) \
			or map.is_rough(spot):
		return false
	var ground := map.siege_ground
	if ground == null:
		return true
	if ground.is_blocked(spot) or ground.is_moat(spot):
		return false
	return ground.is_breached() or not ground.is_inside(spot) or ground.is_inside(hero.position)
