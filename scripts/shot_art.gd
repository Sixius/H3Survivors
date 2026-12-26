class_name ShotArt
## How a creature's shot looks, from "shots" in feel.json: the game's projectile,
## a ray, or the placeholder where neither is to be had. The game draws most
## projectiles in 9 frames, aimed from straight up to straight down and facing
## right; ones that tumble instead go through their frames as they fly, and may
## spin as well. Some end in an animation where they land (impacts), and some
## are lobbed in a small arc when shot mostly sideways (arc).

const AIMS := 9
## Shots in flight are drawn over the units and the castle's walls, which sort
## by their feet: a shot passing a wall stays in sight on top of it.
const FLYING_Z := 2


## Sets up a shot's node. fallback is the art id for when there is none.
static func show(node: SpellEffect, creature_id: String, direction: Vector2, fallback: String,
		height: float) -> void:
	var feel: Dictionary = JsonFile.feel("shots")
	var art := _projectile(creature_id)
	if feel["rays"].has(creature_id):
		var colors: Array = feel["rays"][creature_id]
		node.show_art(fallback, Vector2.ZERO, false, height)
		node.show_ray(Color(colors[0]), Color(colors[1]), feel["ray_length"], feel["ray_width"], height)
	elif art.is_empty():
		node.show_art(fallback, Vector2(feel["width"], 0.0), false, height)
	else:
		node.show_art(art + "/0", Vector2.ZERO, false, height)
		node.scale_by(AssetDB.unit_scale("creature/"))
	aim(node, creature_id, direction)
	node.z_index = FLYING_Z


## Where a creature's shot starts: {"from": the point on the ground under its
## launch point, "lift": how high over that point}. height is the lift of art
## without launch points, and of the shot as it arrives.
static func launch(sprite: UnitSprite, at: Vector2, toward: Vector2, height: float) -> Dictionary:
	var point := sprite.launch_point(toward - at, height)
	return {"from": at + Vector2(point.x, 0.0), "lift": -point.y}


## A ray's line as it is drawn, [start, end]: straight from lift over from
## through end_lift over at, and on at the same angle until it is reach long.
static func ray_line(from: Vector2, lift: float, at: Vector2, end_lift: float, reach: float) -> PackedVector2Array:
	var start := from + Vector2.UP * lift
	var through := at + Vector2.UP * end_lift
	return PackedVector2Array([start, start + start.direction_to(through) * maxf(reach, start.distance_to(through))])


## How high over its foot the middle of a unit's drawn body is: a creature's,
## an ally's or the Hero's, as high as it flies or hops. A shot arrives at that
## height, so it meets the body it is aimed at, not the ground under it. fallback for a node without a unit's art.
static func middle_height(unit: Node2D, fallback: float) -> float:
	if unit == null or not is_instance_valid(unit):
		return fallback
	var sprite: Variant = unit.get("sprite")
	if not sprite is Node2D:
		return fallback
	var art := ""
	if unit.get("creature_id") is String:
		art = "creature/" + String(unit.get("creature_id"))
	elif unit.get("hero_id") is String:
		art = "hero/" + String(unit.get("hero_id"))
	var tall := AssetDB.body_height(art) * absf((sprite as Node2D).scale.y) if not art.is_empty() else 0.0
	var lift := -(sprite as Node2D).position.y
	return lift + (tall / 2.0 if tall > 0.0 else fallback)


## The lift of a shot that set off at start_lift, part of the way (0 to 1) to
## where it ends at end_lift.
static func lift_along(start_lift: float, end_lift: float, part: float) -> float:
	return lerpf(start_lift, end_lift, clampf(part, 0.0, 1.0))


## Call as the shot flies: it follows the direction, or tumbles.
static func aim(node: SpellEffect, creature_id: String, direction: Vector2) -> void:
	var art := _projectile(creature_id)
	if art.is_empty():
		node.turn_to(direction.angle())
		return
	var feel: Dictionary = JsonFile.feel("shots")
	var set_name: String = feel["creatures"][creature_id]
	if feel["tumbling"].has(set_name):
		var frames := int(feel["tumbling"][set_name])
		node.swap_art("%s/%d" % [art, int(GameClock.now() * feel["tumble_fps"]) % frames])
		var spin: float = feel.get("spin", {}).get(set_name, 0.0)
		if spin != 0.0:
			# Each shot from its own start, rolling the way it flies.
			var turns := GameClock.now() * spin + (node.get_instance_id() % 97) / 97.0
			node.turn_to(turns * TAU * (1.0 if direction.x >= 0.0 else -1.0))
		return
	node.swap_art("%s/%d" % [art, aim_frame(direction, AIMS)], direction.x < 0.0)


## Which of a projectile's first frames (up to frames of them) to draw for a shot
## flying along direction: the one drawn at the angle nearest its own, from
## feel.json's shots.frame_angles (HoMM3's, the same for every shooter), as VCMI
## picks it. Facing right; mirror it for the left.
static func aim_frame(direction: Vector2, frames: int) -> int:
	var angles: Array = JsonFile.feel("shots")["frame_angles"]
	var elevation := rad_to_deg(atan2(-direction.y, absf(direction.x)))
	var best := 0
	for i in mini(angles.size(), frames):
		if absf(float(angles[i]) - elevation) < absf(float(angles[best]) - elevation):
			best = i
	return best


## How far to the side of its straight path a zigzagging shot (feel.json
## shots.zigzag) is drawn after flying travelled pixels along direction; zero for
## the rest. A triangle wave, so it swings sharply from side to side.
static func zigzag(creature_id: String, travelled: float, direction: Vector2) -> Vector2:
	var feel: Dictionary = JsonFile.feel("shots")
	var set_name: String = feel["creatures"].get(creature_id, "")
	var wave: Dictionary = feel.get("zigzag", {}).get(set_name, {})
	if wave.is_empty() or direction.is_zero_approx():
		return Vector2.ZERO
	var phase := fposmod(travelled / float(wave["wavelength"]), 1.0)
	# 0 at the start, out to one side, across to the other and back.
	var side := 4.0 * absf(fposmod(phase + 0.25, 1.0) - 0.5) - 1.0
	return direction.normalized().orthogonal() * side * float(wave["amplitude"])


## How much higher a lobbed shot (feel.json shots.arc) is drawn part of the way
## (0 to 1) along direction: up to the set's height in the middle of a shot
## flying level, less the steeper it flies and none steeper than its `flat`
## (the least share of the way that is sideways). Zero for the rest.
static func arc(creature_id: String, part: float, direction: Vector2) -> float:
	var rules := _arc_rules(creature_id)
	if rules.is_empty() or direction.is_zero_approx():
		return 0.0
	return float(rules["height"]) * _levelness(rules, direction) * sin(PI * clampf(part, 0.0, 1.0))


## The way a lobbed shot points part of the way along direction over reach
## pixels: tilted up as it rises and down as it sinks. direction for the rest.
static func arc_heading(creature_id: String, part: float, direction: Vector2, reach: float) -> Vector2:
	var rules := _arc_rules(creature_id)
	if rules.is_empty() or direction.is_zero_approx() or reach <= 0.0:
		return direction
	var slope := float(rules["height"]) * _levelness(rules, direction) * PI * cos(PI * clampf(part, 0.0, 1.0)) / reach
	return direction.normalized() + Vector2(0.0, -slope)


# feel.json's shots.arc rules for the creature's projectile set; {} when it isn't lobbed.
static func _arc_rules(creature_id: String) -> Dictionary:
	var feel: Dictionary = JsonFile.feel("shots")
	return feel.get("arc", {}).get(feel["creatures"].get(creature_id, ""), {})


# From 0 for a shot flying steeper than the arc's flat up to 1 for a level one.
static func _levelness(rules: Dictionary, direction: Vector2) -> float:
	var flat := float(rules["flat"])
	return clampf((absf(direction.normalized().x) - flat) / maxf(1.0 - flat, 0.001), 0.0, 1.0)


## Where a creature's shot lands: its impact animation, played once by the
## Hero's spell book (SpellManager.impact, so only so many show at once), and
## its sound. Nothing for shots without one. An impact listed under the
## creature's own id comes before its projectile set's (the Magog's fireball
## bursts, the Gog's doesn't), and one under ability, what makes the shot burst,
## before both (the Hero's Cyclops King's boulder; an enemy's only lands). height:
## how high over at it struck, for an impact with at_body.
static func land(spells: SpellManager, creature_id: String, at: Vector2, ability := "", height := -1.0) -> void:
	var feel: Dictionary = JsonFile.feel("shots")
	var set_name: String = feel["creatures"].get(creature_id, "")
	var impacts: Dictionary = feel.get("impacts", {})
	var impact: Dictionary = impacts.get(ability, impacts.get(creature_id, impacts.get(set_name, {})))
	if impact.is_empty() or spells == null:
		return
	var node := spells.impact(impact["art"], at)
	if node == null:
		return
	node.modulate.a = float(impact.get("alpha", 1.0))
	if impact.has("scale"):
		node.scale_by(float(impact["scale"]))
	if impact.get("at_body", false) and height >= 0.0:
		node.lift(height)
	if impact.has("sound"):
		AudioDB.play_sfx(impact["sound"])


# The art id of a creature's projectile, or "" for rays and where it isn't imported.
static func _projectile(creature_id: String) -> String:
	var creatures: Dictionary = JsonFile.feel("shots")["creatures"]
	if not creatures.has(creature_id):
		return ""
	var art: String = "shot/" + creatures[creature_id]
	return art if AssetDB.has_texture(art + "/0") else ""
