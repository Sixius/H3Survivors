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
