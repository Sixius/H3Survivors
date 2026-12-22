extends GutTest
## A term's tooltip (TermText.tip_lines): a sentence a line, long ones in even lines.


func test_each_sentence_starts_a_line() -> void:
	var font := ThemeDB.fallback_font
	assert_eq(TermText.tip_lines("One. Two.", font, 16), "One.\nTwo.")
	assert_eq(TermText.tip_lines("20% chance on a hit. -2 Attack.", font, 16), "20% chance on a hit.\n-2 Attack.")


func test_a_long_sentence_keeps_its_words_and_breaks() -> void:
	var text := "Its shot bursts where it was aimed: a Hero near it takes half of the damage, the whole only from a direct hit."
	var lines := TermText.tip_lines(text, ThemeDB.fallback_font, 16)
	assert_gt(lines.split("\n").size(), 1)
	assert_eq(lines.replace("\n", " "), text)


func test_even_lines_keep_the_stretches_whole() -> void:
	var font := ThemeDB.fallback_font
	var text := "Flies. Breath, Immune to spells of levels 1-4."
	var term := Vector2i(text.find("Immune"), text.length() - 1)
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x - 4.0
	var even := TermText.even_lines(text, width, font, 16, [term] as Array[Vector2i])
	assert_eq(even, "Flies. Breath,\nImmune to spells of levels 1-4.", "broken before the ability, not in it")
	assert_eq(even.length(), text.length(), "the terms keep their places")
	assert_eq(TermText.even_lines(text, width + 10.0, font, 16, [term] as Array[Vector2i]), text, "a line that fits is left")


func test_a_stretch_too_long_for_a_line_is_torn() -> void:
	var font := ThemeDB.fallback_font
	var text := "Summons a Demon from a fallen enemy"
	var even := TermText.even_lines(text, 120.0, font, 16, [Vector2i(0, text.length())] as Array[Vector2i])
	assert_gt(even.split("\n").size(), 1)
	for line in even.split("\n"):
		assert_lte(font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x, 120.0)
