class_name UIText
extends RefCounted
## The windows' own words as rewritten (data/ui_texts.json,
## texts: {the code's words: the new words}; the main editor's Window texts tab
## writes it). install() hands them to Godot as a translation for the current
## language, so labels, buttons and tooltips show the new words by themselves.
## Words made from a pattern ("Bought so far: +%d.") or turned into gold
## keywords ask t() first, before the pattern is filled in.

const PATH := "res://data/ui_texts.json"

## Tests point this at a file of their own; install() again after.
static var path := PATH
static var _texts: Dictionary = {}
static var _loaded := false
static var _translation: Translation
## The code's words asked for through t() while `listening`: the editor's picture
## tool (tools/window_shot.gd) lists them as a window's words to edit.
static var listening := false
static var heard: Dictionary[String, bool] = {}


## The new words for text, or text itself when it isn't rewritten.
static func t(text: String) -> String:
	if not _loaded:
		_load()
	if listening:
		heard[text] = true
	return String(_texts.get(text, text))


## Gives Godot the rewritten words, so every label, button and tooltip uses them.
static func install() -> void:
	_load()
	if _translation != null:
		TranslationServer.remove_translation(_translation)
		_translation = null
	if _texts.is_empty():
		return
	_translation = Translation.new()
	_translation.locale = TranslationServer.get_locale()
	for text: String in _texts:
		_translation.add_message(text, String(_texts[text]))
	TranslationServer.add_translation(_translation)


# Reads data/ui_texts.json's "texts" block (or nothing, when the file is missing).
static func _load() -> void:
	_loaded = true
	_texts = {}
	if not FileAccess.file_exists(path):
		return
	var texts: Variant = JsonFile.load_dict(path).get("texts", {})
	if texts is Dictionary:
		_texts = texts
