class_name JsonFile
extends RefCounted
## Loads the game's JSON data files. Anything wrong is reported with the file name.
## Gold rewards come out scaled to game values (GoldRewards).

const FEEL_PATH := "res://data/feel.json"

## Path -> contents, for files wanted too often to read each time.
static var _cache: Dictionary[String, Dictionary] = {}
## balance.json's gold_rewards, read once.
static var _gold_rules: Variant = null


## The file's top-level object with its gold rewards scaled, or {} after an error.
static func load_dict(path: String) -> Dictionary:
	var data := _read(path)
	if data.is_empty():
		return data
	return GoldRewards.apply(path.get_file(), data, _gold_rewards())


# balance.json's gold_rewards block, read once and kept until forget().
static func _gold_rewards() -> Dictionary:
	if _gold_rules == null:
		_gold_rules = _read(GoldRewards.PATH).get(GoldRewards.BLOCK, {})
	return _gold_rules


# The file's top-level object as written, or {} after an error.
static func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("%s: file is missing" % path)
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		push_error("%s: invalid JSON at line %d: %s"
				% [path, json.get_error_line() + 1, json.get_error_message()])
		return {}
	if not json.data is Dictionary:
		push_error("%s: top level must be an object" % path)
		return {}
	return json.data


## The value of a required top-level field, or null after an error.
static func load_field(path: String, field: String) -> Variant:
	var data := load_dict(path)
	if not data.has(field):
		push_error("%s: missing field '%s'" % [path, field])
		return null
	return data[field]


## load_dict(), reading the file only the first time. The result is shared, so
## don't change it.
static func cached(path: String) -> Dictionary:
	if not _cache.has(path):
		var data := load_dict(path)
		# A broken file is tried again, and reported again.
		if data.is_empty():
			return data
		_cache[path] = data
	return _cache[path]


## load_field() through cached().
static func cached_field(path: String, field: String) -> Variant:
	var data := cached(path)
	if not data.has(field):
		push_error("%s: missing field '%s'" % [path, field])
		return null
	return data[field]


## A block of feel.json, or {} after an error.
static func feel(block: String) -> Dictionary:
	var value: Variant = cached_field(FEEL_PATH, block)
	return value if value is Dictionary else {}


## Read the cached files again on next use: all of them, or only the one given.
static func forget(path := "") -> void:
	if not path.is_empty():
		_cache.erase(path)
		return
	_cache.clear()
	_gold_rules = null
