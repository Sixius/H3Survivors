class_name GoldRewards
extends RefCounted
## Gold rewards are written in data/ as HoMM3 numbers and scaled here, once, as
## JsonFile loads a file, so every reader and every UI sees game values. The
## rules are balance.json's gold_rewards: "scales" by name, and "fields", the
## places in each file that hold a reward and the scale each one uses.
##
## A path is dot-separated keys; "*" stands for any array index or key, as in
## "towns.*.buildings.*.gold_per_day". The validator also checks that every gold
## number in data/ is a listed reward or in "not_rewards", so a new one isn't
## missed (find_gold() says what counts as one).

const PATH := "res://data/balance.json"
const BLOCK := "gold_rewards"
## Keys that start with "gold_" but name a creature whose gold is only its colour.
const NOT_GOLD: Array[String] = ["gold_dragon", "gold_golem"]


## Scales the listed rewards in data (file is its name, like "buildings.json"),
## rounding to whole gold. Changes data itself and returns it.
static func apply(file: String, data: Dictionary, rules: Dictionary) -> Dictionary:
	var scales: Dictionary = rules.get("scales", {})
	for field: Dictionary in rules.get("fields", []):
		if field.get("file") == file:
			var scale := float(scales.get(field.get("scale", "default"), 1.0))
			_scale(data, String(field["path"]).split("."), scale)
	return data


## Every gold number in data, as {path: value} with array indexes written as
## "*": a number (or a list of numbers) under the key "gold" or a key that
## starts with "gold_", the "value" of an effect whose "stat" starts with
## "gold_", and the "amount" of an entry whose "resource" is "gold". Creatures
## named for the colour (NOT_GOLD) aren't gold.
static func find_gold(data: Variant, path := "", found: Dictionary = {}, gold := false) -> Dictionary:
	if data is Array:
		for item: Variant in data:
			if gold and (item is float or item is int):
				found[_join(path, "*")] = item
			else:
				find_gold(item, _join(path, "*"), found)
	elif data is Dictionary:
		var stat := String(data.get("stat", "")) if data.get("stat") is String else ""
		for key: Variant in data:
			var value: Variant = data[key]
			var inner := _join(path, str(key))
			var gold_key: bool = key == "gold" or (String(key).begins_with("gold_") and not str(key) in NOT_GOLD)
			if value is float or value is int:
				if gold_key or (key == "value" and stat.begins_with("gold_")) \
						or (key == "amount" and data.get("resource") == "gold"):
					found[inner] = value
			else:
				find_gold(value, inner, found, gold_key)
	return found


## The gold numbers in data that are neither listed rewards nor in not_rewards,
## as paths.
static func unlisted(file: String, data: Dictionary, rules: Dictionary) -> PackedStringArray:
	var listed: Array = []
	for list: String in ["fields", "not_rewards"]:
		for entry: Dictionary in rules.get(list, []):
			if entry.get("file") == file:
				listed.append(String(entry["path"]).split("."))
	var result := PackedStringArray()
	for path: String in find_gold(data):
		if not listed.any(func(pattern: PackedStringArray) -> bool: return matches(pattern, path)):
			result.append(path)
	return result


## Whether a found path (from find_gold) fits a rule's path.
static func matches(pattern: PackedStringArray, path: String) -> bool:
	var keys := path.split(".")
	if keys.size() != pattern.size():
		return false
	for i in keys.size():
		if pattern[i] != "*" and pattern[i] != keys[i]:
			return false
	return true


# Walks the dotted path down from node ("*" branching into every child) and
# multiplies each number found at its end by scale, rounded.
static func _scale(node: Variant, keys: PackedStringArray, scale: float) -> void:
	if keys.is_empty():
		return
	var key := keys[0]
	var rest := keys.slice(1)
	var children: Array = []
	if node is Array:
		if key == "*":
			for i: int in node.size():
				children.append(i)
	elif node is Dictionary:
		children = node.keys() if key == "*" else ([key] if node.has(key) else [])
	for child: Variant in children:
		if rest.is_empty():
			var value: Variant = node[child]
			if value is float or value is int:
				node[child] = roundf(float(value) * scale)
		else:
			_scale(node[child], rest, scale)


# path + "." + key, or key alone at the top.
static func _join(path: String, key: String) -> String:
	return key if path == "" else path + "." + key
