extends "res://addons/gut/hook_script.gd"
## After the tests: remove the run's throwaway folder.

const PreRun := preload("res://test/support/pre_run.gd")


func run() -> void:
	PreRun.remove_folder(PreRun.folder)
