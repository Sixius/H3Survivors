extends SceneTree
## godot --headless --path . --script tools/validate_data.gd
## Exits with 1 when any data file is invalid.
##
## "-- --data=<folder>" checks another folder of data files against the same
## schemas, to try a change without touching data/.
## "-- --asset-ids=<file>" also writes every asset id the data leads to, as a JSON
## list, for the Assets editor tab (tools/assets_page.py).

const VALIDATOR := "res://scripts/data_validator.gd"


# Validates data/ and quits with 1 if there are errors.
func _initialize() -> void:
	# The reference checks load scripts that name autoloads, which come first.
	await process_frame
	var data_dir := "res://data"
	var ids_file := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--data="):
			data_dir = argument.trim_prefix("--data=")
		elif argument.begins_with("--asset-ids="):
			ids_file = argument.trim_prefix("--asset-ids=")
	var validator: RefCounted = load(VALIDATOR).new()
	validator.validate_all(data_dir, "res://data/schemas", true)
	for warning: String in validator.warnings:
		print("warning: ", warning)
	for error: String in validator.errors:
		printerr("error: ", error)
	if validator.references != null:
		var bare: PackedStringArray = validator.references.assets_without_art
		print("validate_data: %d asset id(s), %d with no art (drawn as squares)%s"
				% [validator.references.assets_checked, bare.size(),
				"" if bare.is_empty() else ": " + ", ".join(bare.slice(0, 10))])
		if not ids_file.is_empty():
			var out := FileAccess.open(ids_file, FileAccess.WRITE)
			if out != null:
				out.store_string(JSON.stringify(Array(validator.references.asset_ids)))
	print("validate_data: %d error(s), %d warning(s)"
			% [validator.errors.size(), validator.warnings.size()])
	quit(1 if validator.errors.size() > 0 else 0)
