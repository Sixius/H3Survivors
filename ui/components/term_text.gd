class_name TermText
extends Control
## Wrapped, centred text in which some words (terms) have a dotted underline
## and, while the pointer is on one, a tooltip that explains it. The pointer is
## read each frame, not through mouse events, so the tooltip also comes up
## inside a right-click card (InfoPopup), whose content takes no mouse and is
## up only while the button is held.

## The widest a tooltip's text runs before it wraps.
const TIP_WIDTH := 230.0
## Between a term and its tooltip.
const TIP_GAP := 3.0
## Pixels from one dot of an underline to the next, and below the baseline.
const DOT_STEP := 2.0
const DOT_DROP := 1.0
## How far round a term the pointer still counts as on it.
const REACH := 1.0

## Everything added so far, without marks.
var text := ""
## Whose font and color the text has.
var variation: StringName

# Each term: {start, end, tip}, start and end counted in text.
var _terms: Array[Dictionary] = []
var _paragraph := TextParagraph.new()
# Each line's top left corner.
var _line_spots: PackedVector2Array = []
# A term's part on one line: {rect, term}.
var _spots: Array[Dictionary] = []
var _line_height := 0.0
var _content_height := 0.0
var _tip: HommTooltip
var _tip_term := -1
# True in the frame the tooltip is made: its size is known a frame on.
var _tip_new := false


func _init(type_variation := &"HommOutlinedLabel") -> void:
	variation = type_variation
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)


## Adds plain words.
func add(words: String) -> void:
	text += words
	_changed()


## Adds a word or a few that tip explains; plain words when tip is empty.
func add_term(words: String, tip: String) -> void:
	if not tip.is_empty() and not words.is_empty():
		_terms.append({"start": text.length(), "end": text.length() + words.length(), "tip": tip})
	add(words)


## How many terms the text has.
func term_count() -> int:
	return _terms.size()


## Where the terms are underlined, in this control's own coordinates: one
## rectangle a line a term is on. Known once it is in the tree.
func term_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	for spot in _spots:
		rects.append(spot["rect"])
	return rects


## The explanation of the term at a point of this control, "" off every term.
func tip_at(point: Vector2) -> String:
	var term := _term_at(point)
	return "" if term < 0 else String(_terms[term]["tip"])


## The tooltip now up, null with none.
func shown_tip() -> HommTooltip:
	return _tip if is_instance_valid(_tip) else null


## How tall the lines are together.
func content_height() -> float:
	return _content_height


func get_line_count() -> int:
	return _paragraph.get_line_count()


## A tooltip's text as it is shown: each sentence on a line of its own, and a
## sentence too long for TIP_WIDTH in that font broken into even lines.
static func tip_lines(tip: String, font: Font, font_size: int) -> String:
	var ends := RegEx.create_from_string("([.!?]) (?=[A-Z0-9+-])")
	return UIKit.balanced_in(ends.sub(tip, "$1\n", true), TIP_WIDTH, font, font_size)


## text with a line break in place of each space it wraps at when drawn at width
## in that font: each paragraph's lines as even as they can be, and none of the
## stretches of whole (x to y, counted in text) torn in two, unless keeping them
## whole takes more lines (with more_lines, even then). No longer or shorter
## than text.
static func even_lines(text: String, width: float, font: Font, font_size: int, whole: Array[Vector2i],
		more_lines := false) -> String:
	if font == null or width <= 0.0:
		return text
	var even := text
	var start := 0
	for paragraph: String in text.split("\n"):
		var end := start + paragraph.length()
		var every: Array[int] = []
		var between: Array[int] = []
		for at in range(start, end):
			if text[at] != " ":
				continue
			every.append(at)
			if not whole.any(func(kept: Vector2i) -> bool: return at > kept.x and at < kept.y):
				between.append(at)
		var wide := func(from: int, to: int) -> float:
			return font.get_string_size(text.substr(from, to - from), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var spaces := between
		var breaks := _breaks(start, end, spaces, width, wide)
		var fewest := _breaks(start, end, every, width, wide)
		if (fewest.size() < breaks.size() and not more_lines) or _widest(start, end, breaks, wide) > width:
			spaces = every
			breaks = fewest
		if not breaks.is_empty():
			# The narrowest width that needs no more lines than the full one.
			var low := width / (breaks.size() + 1)
			var high := width
			while high - low > 1.0:
				var middle := (low + high) / 2.0
				var tried := _breaks(start, end, spaces, middle, wide)
				if tried.size() <= breaks.size() and _widest(start, end, tried, wide) <= width:
					high = middle
					breaks = tried
				else:
					low = middle
			for at in breaks:
				even[at] = "\n"
		start = end + 1
	return even


# Which of those spaces the text from start to end breaks at, each line taking
# as much as fits the width. wide: how wide the text between two places is.
static func _breaks(start: int, end: int, spaces: Array[int], width: float, wide: Callable) -> Array[int]:
	var breaks: Array[int] = []
	var ends: Array[int] = spaces.duplicate()
	ends.append(end)
	var from := start
	var last := -1
	for at in ends:
		if last >= from and wide.call(from, at) > width:
			breaks.append(last)
			from = last + 1
		last = at
	return breaks


# How wide the widest line is when the text is broken there.
static func _widest(start: int, end: int, breaks: Array[int], wide: Callable) -> float:
	var ends: Array[int] = breaks.duplicate()
	ends.append(end)
	var widest := 0.0
	var from := start
	for at in ends:
		widest = maxf(widest, wide.call(from, at))
		from = at + 1
	return widest


## Shows the tooltip of the term at a point of this control, or takes it down
## off every term. _process calls it with the pointer.
func point_at(point: Vector2) -> void:
	var term := _term_at(point) if is_visible_in_tree() else -1
	if term == _tip_term and (term < 0 or is_instance_valid(_tip)):
		return
	_tip_term = term
	if is_instance_valid(_tip):
		_tip.queue_free()
	_tip = null
	if term < 0:
		return
	_tip = HommTooltip.new("")
	var label := _tip.get_child(0) as Label
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Over the window it is in, whatever is drawn after this text.
	_tip.top_level = true
	_tip.z_index = RenderingServer.CANVAS_ITEM_Z_MAX
	# Unseen until it is placed, once its size is known.
	_tip.modulate.a = 0.0
	_tip_new = true
	add_child(_tip)
	# In the tree, so the font is the one it is drawn in.
	label.text = tip_lines(String(_terms[term]["tip"]), label.get_theme_font(&"font"), label.get_theme_font_size(&"font_size"))


func _process(_delta: float) -> void:
	point_at(get_local_mouse_position())
	if is_instance_valid(_tip) and not _tip_new:
		_place_tip()
	_tip_new = false


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_RESIZED, NOTIFICATION_THEME_CHANGED, NOTIFICATION_ENTER_TREE:
			_shape()
		NOTIFICATION_VISIBILITY_CHANGED, NOTIFICATION_EXIT_TREE:
			if what == NOTIFICATION_EXIT_TREE or not is_visible_in_tree():
				point_at(Vector2.INF)


func _draw() -> void:
	var color := get_theme_color(&"font_color", _type("color", &"font_color"))
	for line in _line_spots.size():
		_paragraph.draw_line(get_canvas_item(), _line_spots[line], line, color)
	for spot in _spots:
		var rect: Rect2 = spot["rect"]
		var y := rect.end.y
		var x := rect.position.x
		while x < rect.end.x:
			draw_rect(Rect2(x, y, 1.0, 1.0), color)
			x += DOT_STEP


func _changed() -> void:
	set_process(not _terms.is_empty())
	_shape()


# Breaks the text into lines and finds where each term lies.
func _shape() -> void:
	if not is_inside_tree():
		return
	var font := get_theme_font(&"font", _type("font", &"font"))
	var font_size := get_theme_font_size(&"font_size", _type("font_size", &"font_size"))
	var spacing := get_theme_constant(&"line_spacing", _type("constant", &"line_spacing"))
	_paragraph.clear()
	_paragraph.width = size.x
	# As a Label with AUTOWRAP_WORD_SMART breaks its lines.
	_paragraph.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE \
			| TextServer.BREAK_TRIM_START_EDGE_SPACES | TextServer.BREAK_TRIM_END_EDGE_SPACES
	# Even lines, no term torn in two; as long as the text, so the terms keep their places.
	var whole: Array[Vector2i] = []
	for term in _terms:
		whole.append(Vector2i(term["start"], term["end"]))
	_paragraph.add_string(even_lines(text, size.x, font, font_size, whole), font, font_size)
	var lines := _paragraph.get_line_count()
	_line_height = font.get_height(font_size)
	_content_height = lines * _line_height + maxi(lines - 1, 0) * spacing
	_line_spots.clear()
	_spots.clear()
	var server := TextServerManager.get_primary_interface()
	# Centred both ways, as a Label would have it.
	var top := floorf(maxf((size.y - _content_height) / 2.0, 0.0))
	for line in lines:
		var at := Vector2(floorf((size.x - _paragraph.get_line_width(line)) / 2.0), top + line * (_line_height + spacing))
		_line_spots.append(at)
		var chars := _paragraph.get_line_range(line)
		var baseline := at.y + _paragraph.get_line_ascent(line)
		for term in _terms.size():
			var from := maxi(int(_terms[term]["start"]), chars.x)
			var to := mini(int(_terms[term]["end"]), chars.y)
			if from >= to:
				continue
			for part: Vector2 in server.shaped_text_get_selection(_paragraph.get_line_rid(line), from, to):
				var left := floorf(at.x + minf(part.x, part.y))
				var right := ceilf(at.x + maxf(part.x, part.y))
				# From the line's top down to the row of dots under it.
				_spots.append({"rect": Rect2(left, at.y, right - left, baseline + DOT_DROP - at.y), "term": term})
	queue_redraw()


# The variation where it has the item of that kind, a Label's own otherwise.
func _type(kind: String, item: StringName) -> StringName:
	return variation if call("has_theme_" + kind, item, variation) else &"Label"


# The term under a point, its index, or -1 for none.
func _term_at(point: Vector2) -> int:
	for spot in _spots:
		if (spot["rect"] as Rect2).grow(REACH).has_point(point):
			return spot["term"]
	return -1


# Under the term, or over it where the screen ends; never off the screen.
func _place_tip() -> void:
	var rect := Rect2()
	for spot in _spots:
		if spot["term"] == _tip_term:
			rect = spot["rect"] if rect.size == Vector2.ZERO else rect.merge(spot["rect"])
	rect = get_global_transform() * rect
	_tip.reset_size()
	var room := get_viewport_rect().size
	var at := Vector2(rect.get_center().x - _tip.size.x / 2.0, rect.end.y + DOT_DROP + TIP_GAP)
	if at.y + _tip.size.y > room.y:
		at.y = rect.position.y - TIP_GAP - _tip.size.y
	at.x = clampf(at.x, 0.0, maxf(room.x - _tip.size.x, 0.0))
	_tip.global_position = at.floor()
	_tip.modulate.a = 1.0
