class_name LineGraph
extends Control
## One measure over the Days of a run.

var _days: Array = []
var _values: Array = []
var _highest := Label.new()
## Half the highest value, at the line across the middle.
var _half := Label.new()
var _first := Label.new()
var _last := Label.new()


func _init() -> void:
	theme = UIKit.theme()
	custom_minimum_size = Vector2(UIKit.size("graph_width"), UIKit.size("graph_height"))
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for label: Label in [_highest, _half, _first, _last]:
		label.theme_type_variation = &"HommOutlinedLabel"
		add_child(label)


## Draws values over days, labelled with the highest value and the first and last Day.
func show_series(days: Array, values: Array) -> void:
	_days = days
	_values = values
	_highest.text = str(roundi(values.max())) if not values.is_empty() else ""
	# Only where half is a number of its own.
	var half: float = values.max() / 2.0 if not values.is_empty() else 0.0
	_half.text = "" if half < 2.0 else str(int(half)) if is_equal_approx(half, floorf(half)) else "%.1f" % half
	_first.text = "Day %d" % days.front() if not days.is_empty() else ""
	# One Day is named once.
	_last.text = "Day %d" % days.back() if days.size() > 1 else ""
	queue_redraw()


## Where each value is drawn, for tests too.
func points() -> PackedVector2Array:
	var area := _area()
	var top: float = maxf(_values.max(), 1.0) if not _values.is_empty() else 1.0
	var span: float = maxf(_days.back() - _days.front(), 1.0) if not _days.is_empty() else 1.0
	var result: PackedVector2Array = []
	for i in _values.size():
		result.append(Vector2(area.position.x + area.size.x * (_days[i] - _days[0]) / span,
				area.end.y - area.size.y * _values[i] / top))
	return result


# Inside the room kept for the labels.
func _area() -> Rect2:
	var line := float(UIKit.size("graph_label_height"))
	return Rect2(Vector2(4, line), custom_minimum_size - Vector2(8, line * 2.0))


# The axes, the labels and the line (a dot for a single Day).
func _draw() -> void:
	var area := _area()
	var axis := theme.get_color("graph_axis", "UIKit")
	draw_line(area.position, Vector2(area.position.x, area.end.y), axis, 1.0)
	draw_line(Vector2(area.position.x, area.end.y), area.end, axis, 1.0)
	_highest.position = Vector2(area.position.x + 4.0, 0.0)
	# Faint lines at the top and across the middle, to read a height by.
	var faint := Color(axis, 0.3)
	draw_line(area.position, Vector2(area.end.x, area.position.y), faint, 1.0)
	var middle := area.position.y + area.size.y / 2.0
	draw_line(Vector2(area.position.x, middle), Vector2(area.end.x, middle), faint, 1.0)
	_half.position = Vector2(area.position.x + 4.0, middle - _half.get_combined_minimum_size().y)
	_first.position = Vector2(area.position.x, area.end.y + 2.0)
	_last.position = Vector2(area.end.x - _last.get_combined_minimum_size().x, area.end.y + 2.0)
	var at := points()
	var line := theme.get_color("graph_line", "UIKit")
	if at.size() > 1:
		draw_polyline(at, line, 2.0)
	elif at.size() == 1:
		draw_circle(at[0], 3.0, line)
