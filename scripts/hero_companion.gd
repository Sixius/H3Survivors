class_name HeroCompanion
extends Node2D
## The Secondary Hero riding beside the Hero (Ultimate Heroes), when New Game's
## "This hero joins the run" is ticked. Only for show: no Hit Points, never hit,
## not in the SpatialGrid, and it rides through walls and scenery. It keeps to
## the Hero's side, follow_distance away across the way the Hero faces (above
## when riding left or right, clear of the Hero's bar and army; to the right
## when riding up or down), catches up
## at catch_up times the Hero's speed, and is set down there when further than
## snap_distance (a Town Portal, Dimension Door). Drawn at alpha, so it isn't
## taken for the Hero. Numbers: feel.json secondary_hero.

## Closer than this to its place, it stands.
const ARRIVED := 2.0

var hero: Hero
var sprite := UnitSprite.new()
var _rules: Dictionary = {}


## hero_id: the Secondary Hero's, for the art (hero/<id>).
func setup(main: Hero, hero_id: String) -> void:
	hero = main
	_rules = JsonFile.feel("secondary_hero")
	if sprite.get_parent() == null:
		add_child(sprite)
	sprite.setup("hero/" + hero_id)
	modulate.a = float(_rules["alpha"])
	position = _beside()


# Rides towards its place beside the Hero; jumps there when too far behind.
func _process(delta: float) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	var gap := _beside() - position
	if gap.length() > float(_rules["snap_distance"]):
		position = _beside()
		gap = Vector2.ZERO
	if gap.length() <= ARRIVED:
		sprite.update_motion(Vector2.ZERO)
		sprite.face(hero.facing.x)
		return
	var speed := hero.stats.get_stat("move_speed") * float(_rules["catch_up"])
	# As fast on a road as the Hero, or it would fall behind.
	if hero.map != null:
		speed *= maxf(hero.map.speed_factor(hero.position, hero.stats.get_stat("scenery_cut"),
				hero.stats.get_stat("road_bonus_mult")), 1.0)
	position += gap.normalized() * minf(speed * delta, gap.length())
	sprite.update_motion(gap.normalized() * speed)


# Its place: follow_distance across the way the Hero faces, always on the upper
# or right-hand side, so it doesn't swap sides when the Hero turns back.
func _beside() -> Vector2:
	var ahead := hero.facing.normalized() if not hero.facing.is_zero_approx() else Vector2.RIGHT
	var across := Vector2(-ahead.y, ahead.x)
	if across.y > 0.001 or (absf(across.y) <= 0.001 and across.x < 0.0):
		across = -across
	return hero.position + across * float(_rules["follow_distance"])
