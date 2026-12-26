class_name WindTrail
extends Node2D
## Navigation's wind: a faint streak behind the Hero that grows with it. Drawn
## where the Hero has been, so it stays put while they ride on.

## A step this long, in pixels, is a jump (Teleport), not a ride: the trail starts anew.
const JUMP := 100.0

var _hero: Hero
## Where the Hero was, and when, oldest first.
var _points: Array[Vector2] = []
var _times: Array[float] = []


func _init(hero: Hero) -> void:
	_hero = hero
	top_level = true
	z_index = -1


# Notes where the Hero is while the wind is strong enough, and forgets points
# older than the trail lasts.
func _process(_delta: float) -> void:
	var rules: Dictionary = JsonFile.feel("skill_effects").get("wind_trail", {})
	if rules.is_empty():
		return
	var now := GameClock.now()
	if not _points.is_empty() and _points.back().distance_to(_hero.global_position) > JUMP:
		_points.clear()
		_times.clear()
	if _hero.wind >= float(rules["min_wind"]):
		if _points.is_empty() or not _points.back().is_equal_approx(_hero.global_position):
			_points.append(_hero.global_position)
			_times.append(now)
	while not _times.is_empty() and now - _times[0] > float(rules["seconds"]):
		_points.pop_front()
		_times.pop_front()
	queue_redraw()


# Lines joining the points, fuller and wider toward the Hero.
func _draw() -> void:
	if _points.size() < 2:
		return
	var rules: Dictionary = JsonFile.feel("skill_effects")["wind_trail"]
	var color := Color(rules["color"] as String)
	var strength := float(rules["alpha"]) * _hero.wind
	# Thin and clear at the tail, fuller near the Hero.
	for i in range(1, _points.size()):
		var share := float(i) / (_points.size() - 1)
		color.a = strength * share
		draw_line(_points[i - 1], _points[i], color, float(rules["width"]) * share * _hero.wind)
