extends SceneTree
## Loads the scripts named after "--" with the autoloads in place, so Godot
## prints their parse and type errors, and quits with 1 if any fails to load.
## Run by tools/parse-check.ps1.


func _initialize() -> void:
	var failed := 0
	for path: String in OS.get_cmdline_user_args():
		var script := load(path) as Script
		if script == null or not script.can_instantiate():
			failed += 1
			print("PARSE FAILED: %s" % path)
	quit(1 if failed > 0 else 0)
