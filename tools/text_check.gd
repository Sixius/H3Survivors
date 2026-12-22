extends "res://tools/window_shots.gd"
## Looks for text that is cut or wraps badly: opens the windows that
## tools/window_shots.gd opens, and every skill, spell, artifact and creature
## card, and measures each visible label against its box. Run it with
## tools\text-check.ps1, which reads the lines this prints. Not run by the checks.
##     CUT     a one-line text wider than its box, clipped
##     OVER    a one-line text wider than its box, drawn past it
##     TALL    a text higher than its box
##     ORPHAN  a wrapped text whose last line is one word or under a quarter of the width
##     WRAP    a text that wraps to more lines than it was written with (listed, not a fault)
## A button's hint is measured against the status bar it shows in (CUT).
## Not seen: text drawn by hand (_draw), and windows in other states than the ones opened.

const ORPHAN_SHARE := 0.25
const CARD_FRAMES := 2

var _found := PackedStringArray()
var _seen := 0
var _places := 0


# Checks the windows and the cards, prints what it found and quits.
func _initialize() -> void:
	await _prepare()
	await _windows()
	await _cards()
	_remove_files()
	for line: String in _found:
		print("TEXT ", line)
	print("text_check: %d texts in %d windows and cards" % [_seen, _places])
	quit()


# Measures the window's texts; no picture is saved.
func _capture(name: String, under: Node) -> void:
	_places += 1
	for label: Label in under.find_children("*", "Label", true, false):
		if label.is_visible_in_tree() and not label.text.strip_edges().is_empty():
			_seen += 1
			_check_label(name, label)
	for text: RichTextLabel in under.find_children("*", "RichTextLabel", true, false):
		if text.is_visible_in_tree() and not text.get_parsed_text().strip_edges().is_empty():
			_seen += 1
			if not text.scroll_active and not text.fit_content and text.get_content_height() > text.size.y + 2.0:
				_tell(name, "TALL %d>%d" % [text.get_content_height(), text.size.y], text.get_parsed_text())

	_check_hints(name, under)


# Each hint of the window against the status bar that would show it.
func _check_hints(name: String, under: Node) -> void:
	for bar: Node in root.get_tree().get_nodes_in_group(&"homm_status_bar"):
		var line: Label = bar.get("_label")
		if line == null or not line.is_visible_in_tree() or not line.clip_text:
			continue
		var font := line.get_theme_font("font")
		var font_size := line.get_theme_font_size("font_size")
		for control: Node in under.find_children("*", "Control", true, false):
			var hint: Variant = control.get("hint")
			if hint is String and hint != "" and (control as Control).is_visible_in_tree():
				_seen += 1
				var width := font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
				if width > line.size.x + 1.0:
					_tell(name, "CUT hint %d>%d" % [width, line.size.x], hint)


# One label against its box: its widest line, its height and its last line.
func _check_label(name: String, label: Label) -> void:
	var box := label.get_global_rect()
	var wraps := label.autowrap_mode != TextServer.AUTOWRAP_OFF
	var paragraph := TextParagraph.new()
	paragraph.width = box.size.x if wraps else -1.0
	paragraph.break_flags = TextServer.BREAK_MANDATORY
	if wraps:
		paragraph.break_flags |= TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	paragraph.add_string(label.text, label.get_theme_font("font"), label.get_theme_font_size("font_size"))
	var lines := paragraph.get_line_count()
	var widest := 0.0
	for i in lines:
		widest = maxf(widest, paragraph.get_line_width(i))
	var height := paragraph.get_size().y
	if not wraps and widest > box.size.x + 1.0:
		var clipped := label.clip_text or label.clip_contents
		_tell(name, "%s %d>%d" % ["CUT" if clipped else "OVER", widest, box.size.x], label.text)
	if height > box.size.y + 2.0 and (label.clip_text or wraps):
		_tell(name, "TALL %d>%d" % [height, box.size.y], label.text)
	if wraps and lines > label.text.count("\n") + 1:
		var last := paragraph.get_line_range(lines - 1)
		var tail := label.text.substr(last.x, last.y - last.x).strip_edges()
		var orphan := tail.split(" ", false).size() <= 1 \
				or paragraph.get_line_width(lines - 1) < box.size.x * ORPHAN_SHARE
		_tell(name, "%s %d lines, last '%s'" % ["ORPHAN" if orphan else "WRAP", lines, tail], label.text)


func _tell(name: String, problem: String, text: String) -> void:
	_found.append("%s | %s | %s" % [problem, name, text.replace("\n", " / ").left(110)])


# Every skill, spell and artifact card at each level, and every creature card.
func _cards() -> void:
	var cards: Script = load("res://ui/info_cards.gd")
	var holder := CenterContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(holder)
	for skill: Dictionary in _data("skills"):
		for level in int(skill.get("max_level", 3)):
			await _card(holder, "skill %s %d" % [skill["id"], level + 1], cards.skill(skill["id"], level + 1))
	for spell: Dictionary in _data("spells"):
		if spell.get("status", "") == "enabled":
			for level in int(spell.get("max_level", 3)):
				await _card(holder, "spell %s %d" % [spell["id"], level + 1], cards.spell(spell["id"], level + 1))
	for artifact: Dictionary in _data("artifacts"):
		if artifact.get("status", "enabled") != "planned":
			await _card(holder, "artifact " + artifact["id"], cards.artifact(artifact["id"]))
	var creature_card: Script = load("res://ui/components/creature_card.gd")
	for creature: Dictionary in _data("creatures_h3", "creatures"):
		if creature.get("town") is String and creature["town"] != "":
			await _card(holder, "creature " + creature["id"], creature_card.new(creature["town"], creature["id"]))
	holder.queue_free()


# The list a data file holds under its own name (or the given key).
func _data(file: String, key := "") -> Array:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/%s.json" % file))
	return data.get(key if key != "" else file, [])


func _card(holder: Node, name: String, card: Control) -> void:
	if card == null:
		return
	holder.add_child(card)
	await _frames(CARD_FRAMES)
	_capture(name, card)
	holder.remove_child(card)
	card.queue_free()
