extends "res://addons/gut/hook_script.gd"
## After the tests: fail the run on errors outside a test, and remove the run's
## throwaway folder.

const PreRun := preload("res://test/support/pre_run.gd")


func run() -> void:
	_report_errors_outside_tests()
	PreRun.remove_folder(PreRun.folder)


# GUT fails a test on the errors raised in it, but files those of the set-ups and
# clean-ups (before_each, after_each, before_all, after_all) under no test, which it
# never reads. "[Failed]" is what tools/unit.ps1 looks for.
func _report_errors_outside_tests() -> void:
	for error: GutTrackedError in gut.error_tracker.get_errors_for_test(GutUtils.NO_TEST):
		if error.handled or error.is_push_warning():
			continue
		var where := "" if error.backtrace.is_empty() else "\n" + str(error.backtrace[0])
		print("[Failed] outside any test (a set-up or clean-up): %s %s (%s:%d)%s" % [
				error.code, error.rationale, error.file, error.line, where])
		set_exit_code(1)
