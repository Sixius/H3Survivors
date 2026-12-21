extends GutTest
## A button's hint shows in the status bar nearest to it: a window's own, not
## also the screen's behind it.


func test_a_window_button_speaks_in_the_window_bar_only() -> void:
	var screen := Control.new()
	add_child_autofree(screen)
	var screen_bar := StatusBar.new()
	screen.add_child(screen_bar)
	var screen_button := HommButton.new("Run", "Start the run")
	screen.add_child(screen_button)
	var window := Control.new()
	screen.add_child(window)
	var window_bar := StatusBar.new()
	window.add_child(window_bar)
	var window_button := HommButton.new("Buy", "Buy it")
	window.add_child(window_button)

	screen_button._show_hint()
	assert_eq(screen_bar.get_hint(), "Start the run")
	window_button._show_hint()
	assert_eq(window_bar.get_hint(), "Buy it")
	assert_eq(screen_bar.get_hint(), "", "the bar behind the window says nothing meanwhile")
	assert_eq(window_button.tooltip_text, "", "no hover box where a bar shows the hint")


func test_a_window_without_a_bar_speaks_in_the_screen_bar() -> void:
	var screen := Control.new()
	add_child_autofree(screen)
	var screen_bar := StatusBar.new()
	screen.add_child(screen_bar)
	var window := Control.new()
	screen.add_child(window)
	var button := HommButton.new("Choose", "Play this goal")
	window.add_child(button)
	button._show_hint()
	assert_eq(screen_bar.get_hint(), "Play this goal")
