class_name Sparkle
extends RefCounted
## Small glints that twinkle over a spot to catch the eye: a siege's empty
## catapult sites and a taken castle's treasure. Drawn by whoever owns the spot,
## in its _draw; time is GameClock's, so they stop while paused, unless given.


## Draws the glints over at, spread over an ellipse of radius. Each brightens and
## fades over its seconds, then shows at another spot; they are spread out in
## time. rules: {count, size, seconds, color: [r, g, b, a], rim (optional): a
## colour drawn round each glint, for bright ground}. seconds_now: the time to show
## them at, for a window that stays alive while the game is paused.
static func draw(on: CanvasItem, at: Vector2, radius: Vector2, rules: Dictionary, seconds_now := GameClock.now()) -> void:
	var parts: Array = rules["color"]
	var count := int(rules["count"])
	for k in count:
		var time := seconds_now / float(rules["seconds"]) + float(k) / count + fmod(at.x * 0.013 + at.y * 0.007, 1.0)
		var cycle := floori(time)
		var glow := sin((time - cycle) * PI)
		var angle := _hashed([at, k, cycle, "angle"]) * TAU
		var spot := at + Vector2.from_angle(angle) * sqrt(_hashed([at, k, cycle, "far"])) * radius
		var arm := float(rules["size"]) * glow
		if rules.has("rim"):
			var rim: Array = rules["rim"]
			_cross(on, spot, arm + 1.0, Color(rim[0], rim[1], rim[2], float(rim[3]) * glow), 3.0)
		_cross(on, spot, arm, Color(parts[0], parts[1], parts[2], float(parts[3]) * glow), 1.0)


static func _cross(on: CanvasItem, spot: Vector2, arm: float, color: Color, width: float) -> void:
	on.draw_line(spot - Vector2(arm, 0.0), spot + Vector2(arm, 0.0), color, width)
	on.draw_line(spot - Vector2(0.0, arm), spot + Vector2(0.0, arm), color, width)


# From 0 up to 1, fixed by the key.
static func _hashed(key: Array) -> float:
	return posmod(hash(key), 1000000) / 1000000.0
