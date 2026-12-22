class_name DataValidator
extends RefCounted
## Checks every data/*.json against data/schemas/<name>.schema.json.
## Supports the JSON Schema keywords in KEYWORDS and rejects any other, so a
## rule can't be silently ignored. Must not use autoloads: it also runs headless.
## One keyword is ours: "nullMeansNone": true marks a field where null is a known
## "none", so it isn't reported as unverified.

const DATA_DIR := "res://data"
const SCHEMA_DIR := "res://data/schemas"
## Loaded when needed: it reads constants from scripts that use autoloads.
const REFERENCES := "res://scripts/data_references.gd"
const KEYWORDS: Array[String] = [
	"$schema", "$comment", "title", "description", "type", "required", "properties",
	"additionalProperties", "items", "enum", "pattern", "minimum", "exclusiveMinimum", "maximum", "minItems", "maxItems",
	"$defs", "$ref", "nullMeansNone",
]
## The keys a data file's _meta may hold: where its numbers come from,
## and `note` for how the file is read. Why a number changed goes in the commit message.
const META_KEYS: Array[String] = ["sources", "homm3", "design", "made_up", "history", "note"]
## The supplied files (Heroes, creatures, Towns): their _meta stays as written.
const SUPPLIED_FILES: Array[String] = ["heroes.json", "creatures_h3.json", "towns.json"]

var errors: PackedStringArray = []
## Fields that are null because they are unverified.
var warnings: PackedStringArray = []
## The cross-reference check of the last validate_all, or null if it didn't run.
var references: RefCounted

var _file := ""
## The schema's "$defs", which "$ref" names as "#/$defs/<name>".
var _defs: Dictionary = {}


## Schemas first, then the references between files (see DataReferences). With
## assets, the art behind the data is read too, which takes longer.
func validate_all(data_dir := DATA_DIR, schema_dir := SCHEMA_DIR, assets := false) -> void:
	for file in DirAccess.get_files_at(data_dir):
		if file.get_extension() == "json":
			validate_file(data_dir.path_join(file),
					schema_dir.path_join(file.get_basename() + ".schema.json"))
	# A file of the wrong shape would only lead the reference checks astray.
	if not errors.is_empty():
		return
	references = load(REFERENCES).new()
	if not references.load_data(data_dir):
		errors.append("%s: a data file is missing, so references were not checked" % data_dir)
		return
	references.check()
	if assets:
		references.check_assets()
	errors.append_array(references.errors)


## Checks one data file against its schema, adding to errors and warnings.
func validate_file(data_path: String, schema_path: String) -> void:
	var schema: Variant = _read(schema_path)
	var data: Variant = _read(data_path)
	if schema == null or data == null:
		return
	_file = data_path.trim_prefix("res://")
	_defs = schema.get("$defs", {})
	var found := errors.size()
	_check(data, schema, "")
	_check_meta(data)
	# With a fault of its own, siege.json's castles would each repeat it.
	if data_path.get_file() == SiegeRules.PATH.get_file() and errors.size() == found:
		_check_siege_towns(data, schema)


# Each other town's castle in siege.json as the game reads it, laid over the
# default one, against the same schema: a misspelled key there is reported.
func _check_siege_towns(siege: Dictionary, schema: Dictionary) -> void:
	var towns: Dictionary = siege.get("towns", {})
	for town: String in towns:
		var rules: Dictionary = siege.duplicate(true)
		rules.erase("towns")
		SiegeRules.lay_over(rules, towns[town])
		_check(rules, schema, "towns.%s" % town)


## A _meta key outside META_KEYS (a task's history, such as bugfix_9) is a warning.
func _check_meta(data: Variant) -> void:
	if not data is Dictionary or _file.get_file() in SUPPLIED_FILES:
		return
	var meta: Variant = (data as Dictionary).get("_meta")
	if not meta is Dictionary:
		return
	for key: String in meta:
		if key not in META_KEYS:
			warnings.append("%s: _meta.%s is not one of %s; why a number changed goes in the commit message" % [
					_file, key, ", ".join(META_KEYS)])


## Prints the warnings and reports each error to Godot's log.
func report() -> void:
	for warning in warnings:
		print("data warning: ", warning)
	for error in errors:
		push_error("data error: " + error)


# Null after recording an error.
func _read(path: String) -> Variant:
	var shown := path.trim_prefix("res://")
	if not FileAccess.file_exists(path):
		errors.append("%s: file is missing" % shown)
		return null
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		errors.append("%s: invalid JSON at line %d: %s"
				% [shown, json.get_error_line() + 1, json.get_error_message()])
		return null
	if not json.data is Dictionary:
		errors.append("%s: top level must be an object" % shown)
		return null
	return json.data


# Checks one value against its schema rule, then goes down into objects and
# arrays. field is the dotted path shown in messages ("towns[2].id").
func _check(value: Variant, schema: Dictionary, field: String) -> void:
	for keyword: String in schema:
		if not keyword in KEYWORDS:
			_fail(field, "schema uses unsupported keyword '%s'" % keyword)
	# A "$ref" stands for the whole rule; anything beside it is not read.
	if schema.has("$ref"):
		var name: String = schema["$ref"].trim_prefix("#/$defs/")
		if _defs.has(name):
			_check(value, _defs[name], field)
		else:
			_fail(field, "schema refers to '%s', which is not in $defs" % schema["$ref"])
		return
	if schema.has("type"):
		var allowed: Array = schema["type"] if schema["type"] is Array else [schema["type"]]
		if not allowed.any(func(type: String) -> bool: return _is_type(value, type)):
			_fail(field, "must be %s, got %s" % [" or ".join(allowed), JSON.stringify(value).left(40)])
			return
	if value == null:
		if not field.begins_with("_meta") and not schema.get("nullMeansNone", false):
			warnings.append("%s: %s is null (unverified)" % [_file, field])
		return
	if schema.has("enum") and not value in schema["enum"]:
		_fail(field, "must be one of %s" % JSON.stringify(schema["enum"]))
	if value is Dictionary:
		_check_object(value, schema, field)
	elif value is Array:
		_check_array(value, schema, field)
	elif value is String:
		if schema.has("pattern") and RegEx.create_from_string(schema["pattern"]).search(value) == null:
			_fail(field, "'%s' does not match %s" % [value, schema["pattern"]])
	elif value is float:
		if schema.has("minimum") and value < schema["minimum"]:
			_fail(field, "must be at least %s" % schema["minimum"])
		if schema.has("exclusiveMinimum") and value <= schema["exclusiveMinimum"]:
			_fail(field, "must be above %s" % schema["exclusiveMinimum"])
		if schema.has("maximum") and value > schema["maximum"]:
			_fail(field, "must be at most %s" % schema["maximum"])


# Required fields, known fields by their own rule, the rest by additionalProperties
# (a rule for all of them, true to allow anything, or false to allow nothing).
func _check_object(value: Dictionary, schema: Dictionary, field: String) -> void:
	for name: String in schema.get("required", []):
		if not value.has(name):
			_fail(_join(field, name), "required field is missing")
	var properties: Dictionary = schema.get("properties", {})
	var others: Variant = schema.get("additionalProperties", true)
	for name: String in value:
		if properties.has(name):
			_check(value[name], properties[name], _join(field, name))
		elif others is Dictionary:
			_check(value[name], others, _join(field, name))
		elif others == false:
			_fail(_join(field, name), "unknown field")


# Item counts, then every item against "items".
func _check_array(value: Array, schema: Dictionary, field: String) -> void:
	if schema.has("minItems") and value.size() < schema["minItems"]:
		_fail(field, "needs at least %d items" % schema["minItems"])
	if schema.has("maxItems") and value.size() > schema["maxItems"]:
		_fail(field, "allows at most %d items" % schema["maxItems"])
	if schema.has("items"):
		for i in value.size():
			_check(value[i], schema["items"], "%s[%d]" % [field, i])


# Whether a parsed JSON value is of a JSON Schema type. Godot reads every JSON
# number as a float, so an integer is a float with nothing after the point.
func _is_type(value: Variant, type: String) -> bool:
	var fits := false
	match type:
		"object": fits = value is Dictionary
		"array": fits = value is Array
		"string": fits = value is String
		"boolean": fits = value is bool
		"number": fits = value is float
		"integer": fits = value is float and value == floorf(value)
		"null": fits = value == null
	return fits


# field + "." + name, or name alone at the top.
func _join(field: String, name: String) -> String:
	return name if field.is_empty() else field + "." + name


# Records an error as "<file>: <field>: <message>".
func _fail(field: String, message: String) -> void:
	errors.append("%s: %s: %s" % [_file, "(top level)" if field.is_empty() else field, message])
