extends SceneTree
## Runs the game's own update check (UpdateCheck) against data/updates.json's
## version_url, as if this were the given version, and prints what it found:
##
##     godot --headless --path . --script tools/update_check_live.gd -- --as=0.5.19
##
## With --playtest it checks as a playtest build does (playtest_url: newer playtests,
## else a stable release that ends the playtest).
## tools/update-check-live.ps1 runs it. Without --as it checks as project.godot's
## version. Goes online once, through UpdateCheck, whatever Settings say; the
## save is not touched. Exits with 0 when the check answered (newer or not), 1
## when it got no answer.

## UpdateCheck is loaded once the autoloads are in, not named here: this script
## is compiled before they are, and UpdateCheck's own scripts need them.
const UPDATE_CHECK := "res://scripts/update_check.gd"
const GAME_FOLDER := "res://scripts/game_folder.gd"

var _answer := ""
var _ok := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--as="):
			ProjectSettings.set_setting("application/config/version", arg.trim_prefix("--as="))
		elif arg == "--playtest":
			load(GAME_FOLDER).playtest = true
	var version := str(ProjectSettings.get_setting("application/config/version", ""))
	var check: Node = load(UPDATE_CHECK).new()
	root.add_child(check)
	check.found.connect(func(newer: String, url: String) -> void:
		_ok = true
		_answer = "Newer: %s (%s)" % [newer, url if not url.is_empty() else "no page"])
	check.nothing_found.connect(func(why: String) -> void:
		_ok = why.is_empty()
		_answer = "Nothing newer" if why.is_empty() else "No answer: " + why)
	check.playtest_over.connect(func(stable: String, url: String) -> void:
		_ok = true
		_answer = "The playtest is over: stable %s is out (%s; build %s)" % [stable, url if not url.is_empty() else "no page",
				check.download.get("name", "none")])
	print("Checking %s as %s..." % [load(UPDATE_CHECK).version_url(), version])
	check.start()
	while _answer.is_empty():
		await process_frame
	print(_answer)
	quit(0 if _ok else 1)
