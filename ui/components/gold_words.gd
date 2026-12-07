class_name GoldWords
extends RichTextLabel
## Words in {braces} are written in gold, as HoMM3's own texts do, on any label of
## the game: they can be written so in data/ui_texts.json and the data files'
## texts (the editors' Window texts and Ultimate notes tabs). A label showing
## braces gets one of these laid over it, in its font, with the braces' words in
## the headings' gold (InfoCards.gold_color()); the label itself goes clear but
## keeps its size. A button can't show part of its words in gold, so a button's
## braces are only taken away (ButtonWords). AssetDB hands every new node to added().

## The label this lies over.
var _label: Label
## The words last written, as the label shows them (braces and all).
var _shown := ""


## A node just put in the tree: looked at once it has its words.
static func added(node: Node) -> void:
	if node is Label or node is Button:
		# By its id: it may be gone by then.
		_check_id.call_deferred(node.get_instance_id())


# Checks a node by its id, if it still exists.
static func _check_id(id: int) -> void:
	var node := instance_from_id(id) as Node
	if node != null:
		check(node)


## Gold words for a label that shows {braces}, or a button's braces taken away.
static func check(node: Node) -> void:
	if not node.is_inside_tree():
		return
	if node is Button:
		if not node.has_meta(&"gold_words") and has_gold(node.atr(node.text)):
			var watch := ButtonWords.new()
			watch.button = node
			node.set_meta(&"gold_words", watch)
			node.add_child(watch, false, Node.INTERNAL_MODE_BACK)
		return
	if node is Label and not node.has_meta(&"gold_words") and has_gold(node.atr(node.text)):
		var over := GoldWords.new()
		over._label = node
		node.set_meta(&"gold_words", over)
		node.add_child(over, false, Node.INTERNAL_MODE_BACK)


## Whether text has words in braces.
static func has_gold(text: String) -> bool:
	var open := text.find(InfoCards.KEYWORD_OPEN)
	return open >= 0 and text.find(InfoCards.KEYWORD_CLOSE, open) > open


## text as BBCode: its {words} gold, its own square brackets kept as written.
static func bbcode(text: String) -> String:
	return text.replace("[", "[lb]").replace(InfoCards.KEYWORD_OPEN,
			"[color=#%s]" % InfoCards.gold_color().to_html(false)).replace(InfoCards.KEYWORD_CLOSE, "[/color]")


# Lies over the label in its look and writes its words with the gold.
func _ready() -> void:
	bbcode_enabled = true
	scroll_active = false
	auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dress()
	_process(0.0)


## The label's font, size, colours, outline and shadow, and the label goes clear.
func _dress() -> void:
	add_theme_font_override("normal_font", _label.get_theme_font("font"))
	add_theme_font_size_override("normal_font_size", _label.get_theme_font_size("font_size"))
	add_theme_color_override("default_color", _label.get_theme_color("font_color"))
	add_theme_color_override("font_outline_color", _label.get_theme_color("font_outline_color"))
	add_theme_constant_override("outline_size", _label.get_theme_constant("outline_size"))
	add_theme_color_override("font_shadow_color", _label.get_theme_color("font_shadow_color"))
	add_theme_constant_override("shadow_offset_x", _label.get_theme_constant("shadow_offset_x"))
	add_theme_constant_override("shadow_offset_y", _label.get_theme_constant("shadow_offset_y"))
	add_theme_constant_override("shadow_outline_size", _label.get_theme_constant("shadow_outline_size"))
	add_theme_constant_override("line_separation", _label.get_theme_constant("line_spacing"))
	for clear: StringName in [&"font_color", &"font_outline_color", &"font_shadow_color"]:
		_label.add_theme_color_override(clear, Color.TRANSPARENT)


# The label's words may change: written again then, and gone with the braces.
func _process(_delta: float) -> void:
	var words := _label.atr(_label.text)
	if words == _shown:
		return
	_shown = words
	if not has_gold(words):
		for clear: StringName in [&"font_color", &"font_outline_color", &"font_shadow_color"]:
			_label.remove_theme_color_override(clear)
		_label.remove_meta(&"gold_words")
		queue_free()
		return
	horizontal_alignment = _label.horizontal_alignment
	vertical_alignment = _label.vertical_alignment
	autowrap_mode = _label.autowrap_mode
	text = bbcode(words)


## A button's words without their braces. The button writes them as they are
## (its own translation off, or the new words would come back braces and all);
## when the code gives it other words, those are looked up and written so too.
class ButtonWords extends Node:
	var button: Button
	## The code's words, and what the button was given for them.
	var _code := ""
	var _written := ""

	func _ready() -> void:
		_code = button.text
		button.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		_write()

	func _process(_delta: float) -> void:
		if button.text != _written:
			_code = button.text
			_write()

	func _write() -> void:
		_written = InfoCards.plain(button.tr(_code))
		button.text = _written
