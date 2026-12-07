extends GutTest
## Words in {braces} are written in gold on any label; a button only loses the braces.


# The gold words laid over a label, null for none.
func _over(label: Label) -> GoldWords:
	for child in label.get_children(true):
		if child is GoldWords:
			return child
	return null


func test_a_label_with_braces_gets_its_gold_words() -> void:
	var label := Label.new()
	label.text = "Forge the {Angelic Alliance}?"
	add_child_autofree(label)
	await wait_process_frames(2)
	var over := _over(label)
	assert_not_null(over, "laid over the label")
	assert_string_contains(over.text, "[color=#%s]Angelic Alliance[/color]" % InfoCards.gold_color().to_html(false))
	assert_eq(label.get_theme_color("font_color"), Color.TRANSPARENT, "the label's own words go clear")


func test_a_label_without_braces_is_left_alone() -> void:
	var label := Label.new()
	label.text = "Not enough Gold"
	add_child_autofree(label)
	await wait_process_frames(2)
	assert_null(_over(label))


func test_words_changed_to_plain_take_the_gold_away() -> void:
	var label := Label.new()
	label.text = "{Gold} words"
	add_child_autofree(label)
	await wait_process_frames(2)
	label.text = "Plain words"
	await wait_process_frames(3)
	assert_null(_over(label))
	assert_ne(label.get_theme_color("font_color"), Color.TRANSPARENT)


func test_square_brackets_are_kept_as_written() -> void:
	assert_eq(GoldWords.bbcode("[b] {x}").begins_with("[lb]b] "), true)


func test_a_button_loses_only_its_braces() -> void:
	var button := Button.new()
	button.text = "{Forge}"
	add_child_autofree(button)
	await wait_process_frames(2)
	assert_eq(button.text, "Forge")
