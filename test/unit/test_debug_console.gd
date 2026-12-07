extends GutTest
## The debug console: how many arguments a command may be typed with.

const NAME := "test_console_optional"


func after_each() -> void:
	DebugConsole.register_command(NAME, Callable())


# A named method's default arguments may be left out; the console reads them
# from the method itself.
func test_a_method_with_defaults_may_be_typed_short() -> void:
	DebugConsole.register_command(NAME, _two_optional)
	assert_eq(DebugConsole.execute(NAME + " a"), "a|x|y")
	assert_eq(DebugConsole.execute(NAME + " a b"), "a|b|y")
	assert_eq(DebugConsole.execute(NAME + " a b c"), "a|b|c")
	assert_string_contains(DebugConsole.execute(NAME), "takes 1 to 3 argument(s)")
	assert_string_contains(DebugConsole.execute(NAME + " a b c d"), "takes 1 to 3 argument(s)")


# A lambda can't tell which arguments have defaults: without a count given it
# takes all of them, with one the last that many may be left out.
func test_a_lambda_takes_the_count_it_is_given() -> void:
	DebugConsole.register_command(NAME, func(a: String, b: String = "x") -> String: return a + b)
	assert_string_contains(DebugConsole.execute(NAME + " a"), "takes 2 argument(s)")
	DebugConsole.register_command(NAME, func(a: String, b: String = "x") -> String: return a + b, 1)
	assert_eq(DebugConsole.execute(NAME + " a"), "ax")


# Run debug commands with optional parts, typed without them.
func test_run_commands_with_optional_parts_take_none() -> void:
	DebugConsole.register_command(NAME, _no_required)
	assert_eq(DebugConsole.execute(NAME), "status")


func _two_optional(a: String, b := "x", c := "y") -> String:
	return "%s|%s|%s" % [a, b, c]


func _no_required(action: String = "status") -> String:
	return action
