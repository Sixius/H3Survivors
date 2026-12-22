extends Control
## HoMM3's scrolling credits: ours, then those of the game the art and sound come
## from, as imported, then the notices of Godot's own parts, as the engine holds
## them, and the other parts' notices (their licences ask for them in every copy). Any press closes them. Add it over a screen; it frees
## itself and returns the focus.

signal closed

const OURS := ["{H3 Survivors}", "An unofficial fan project.",
	"Not affiliated with or endorsed by the owners of Heroes of Might and Magic.", "",
	"Free software under the GNU General Public License, version 3 or later.",
	"Source code: github.com/Sixius/H3Survivors", "",
	"HD scaling: Hyllian's xBR-lv2 shader (MIT licence).",
	"Icon: \"Crenulated shield\" by Lorc, game-icons.net (CC BY 3.0), recoloured.", "", "{Godot Engine}", "Made with Godot (MIT licence)."]
const XBR_LICENSE := """Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE."""
const FROM_GAME := ["", "{Heroes of Might and Magic III}", "Art, sound and music from your own copy.", ""]

var column := VBoxContainer.new()

var _previous_focus: Control
var _started := 0.0


# Builds the column of lines and starts it scrolling from below the screen.
func _ready() -> void:
	theme = UIKit.theme()
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var back := ColorRect.new()
	back.color = theme.get_color("menu_border", "UIKit")
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	add_child(column)
	var width := float(UIKit.size("credits_width"))
	column.custom_minimum_size.x = width
	column.position.x = roundf((get_viewport_rect().size.x - width) / 2.0)
	var lines := OURS.duplicate()
	var imported: String = AssetDB.get_texts("text/credits").get("credits", "")
	if not imported.is_empty():
		lines.append_array(FROM_GAME)
		lines.append_array(Array(imported.split("\n")))
	for line: String in lines:
		_add_line(line, width)
	_add_godot_notices(width)
	_add_other_notices(width)
	_previous_focus = get_viewport().gui_get_focus_owner()
	if _previous_focus != null:
		_previous_focus.release_focus()
	_started = GameClock.now()
	_scroll()


## Closes the credits and gives the focus back.
func close() -> void:
	if is_queued_for_deletion():
		return
	queue_free()
	if is_instance_valid(_previous_focus) and _previous_focus.is_inside_tree():
		_previous_focus.grab_focus()
	closed.emit()


# Scrolls on by the game clock.
func _process(_delta: float) -> void:
	_scroll()


# Any press closes; nothing reaches the screen below.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion or event is InputEventJoypadMotion:
		return
	get_viewport().set_input_as_handled()
	if event.is_pressed() and not event.is_echo():
		close()


# From below the screen until the last line has left the top.
func _scroll() -> void:
	var height := get_viewport_rect().size.y
	column.position.y = roundf(height - (GameClock.now() - _started) * UIKit.size("credits_speed"))
	if column.position.y + column.size.y < 0.0:
		close()


# Godot's licence after ours; its parts' copyrights and licence texts at the
# end, a paragraph to a label, since the engine wraps them at 80 columns.
func _add_godot_notices(width: float) -> void:
	_add_paragraphs(Engine.get_license_text(), width)
	_add_line("", width)
	_add_line("{Godot's third-party parts}", width)
	for part: Dictionary in Engine.get_copyright_info():
		if part.name == "Godot Engine":
			continue
		_add_line("", width)
		_add_line(part.name, width)
		for piece: Dictionary in part.parts:
			for holder: String in piece.copyright:
				_add_line("(c) " + holder, width)
			_add_line("Licence: " + piece.license, width)
	var texts: Dictionary = Engine.get_license_info()
	for kind: String in texts:
		_add_line("", width)
		_add_line("{%s}" % kind, width)
		_add_paragraphs(texts[kind], width)


# The other parts' notices after Godot's, as THIRD-PARTY.txt gives them: the
# HD shader's MIT notice, VCMI's data tables, and Python's licence when the build carries Python.
func _add_other_notices(width: float) -> void:
	_add_line("", width)
	_add_line("{Hyllian's xBR-lv2 shader}", width)
	_add_line("Copyright (C) 2011-2016 Hyllian", width)
	_add_line("Licence: MIT", width)
	_add_line("", width)
	_add_paragraphs(XBR_LICENSE, width)
	_add_line("{VCMI's data tables}", width)
	_add_line("Copyright (C) the VCMI team", width)
	_add_line("Licence: GNU General Public License, version 2 or later; used under version 3.", width)
	_add_line("", width)
	if FileAccess.file_exists(ImporterRunner.BUNDLED_PYTHON):
		_add_line("{Python}", width)
		_add_line("Copyright (c) 2001 Python Software Foundation; All Rights Reserved.", width)
		_add_line("Licence: Python Software Foundation License, in python-embed.zip's LICENSE.txt.", width)


# Licence text joined into paragraphs, a line each, with a gap between.
func _add_paragraphs(text: String, width: float) -> void:
	for paragraph: String in text.strip_edges().split("\n\n"):
		var joined := " ".join(Array(paragraph.split("\n")).map(func(row: String) -> String: return row.strip_edges()))
		_add_line(joined, width, HORIZONTAL_ALIGNMENT_LEFT)
		_add_line("", width)


# Headings are in braces, as in the game's file.
func _add_line(line: String, width: float, align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	var label := Label.new()
	var heading := line.begins_with("{") and line.ends_with("}")
	label.text = line.trim_prefix("{").trim_suffix("}") if heading else line
	label.theme_type_variation = &"HommHeading" if heading else &""
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if heading else align
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# A centred line that wraps does so into even lines; the licences' paragraphs stay as they are.
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		label.text = UIKit.balanced(label.text, width, label.theme_type_variation)
	label.custom_minimum_size.x = width
	column.add_child(label)
