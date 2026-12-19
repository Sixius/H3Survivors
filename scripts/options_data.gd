class_name OptionsData
extends RefCounted
## data/options.json: the Options window's tabs, their rows and every setting's
## words, and whether each setting is shown, hidden, disabled or deleted.
## A disabled or deleted setting holds its `value` (or the game's default):
## apply_locks() puts it in Settings after the settings file is read.

const PATH := "res://data/options.json"
const SHOWN := "shown"
const HIDDEN := "hidden"
const DISABLED := "disabled"
const DELETED := "deleted"
## The switch that shows the settings marked `debug_only`.
const DEBUG := "debug_options"

## Stands in for the file when set (the Options editor's picture of unsaved changes).
static var override: Dictionary = {}


## The whole file (or the editor's unsaved copy standing in for it).
static func data() -> Dictionary:
	return override if not override.is_empty() else JsonFile.cached(PATH)


## The tabs in order: [{id, title, hint, rows}].
static func tabs() -> Array:
	var value: Variant = data().get("tabs", [])
	return value if value is Array else []


## A setting's entry ({kind, title, state, ...}), or {} when there is none.
static func setting(id: String) -> Dictionary:
	var value: Variant = data().get("settings", {}).get(id, {})
	return value if value is Dictionary else {}


## shown, hidden, disabled or deleted; shown when the file doesn't say.
static func state(id: String) -> String:
	return String(setting(id).get("state", SHOWN))


## In the window only while Debug (Settings.debug_options) is on. Debug itself never is:
## it could not be switched on.
static func debug_only(id: String) -> bool:
	return id != DEBUG and bool(setting(id).get("debug_only", false))


## Drawn in the window: shown or disabled, and with Debug on if it needs that.
static func in_window(id: String) -> bool:
	return state(id) in [SHOWN, DISABLED] and (Settings.debug_options or not debug_only(id))


## The player can't change it: disabled or deleted.
static func locked(id: String) -> bool:
	return state(id) in [DISABLED, DELETED]


## What a locked setting holds: its value, else the game's default.
static func locked_value(id: String) -> Variant:
	var entry := setting(id)
	var value: Variant = entry.get("value", Settings.default_value(_property(id)))
	# JSON has no whole numbers.
	if value is float and Settings.default_value(_property(id)) is int:
		value = int(value)
	return value


## Puts every locked setting's value in Settings.
static func apply_locks() -> void:
	var settings: Variant = data().get("settings", {})
	if not settings is Dictionary:
		return
	for id: String in settings:
		if locked(id) and _property(id) in Settings.default_values():
			Settings.set(_property(id), locked_value(id))


# "sound" is Mute: Settings.muted.
static func _property(id: String) -> String:
	return "muted" if id == "sound" else id
