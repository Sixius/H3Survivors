extends GutTest
## A text with {keywords} breaks into even lines as a plain one does, braces kept.


func test_braces_stay_round_their_words() -> void:
	var text := "Ballista: {2 waves of 3 bolts}, every 9 seconds, and then {some more} words to fill a second line"
	var even := InfoCards.balanced_marked(text, 300.0)
	assert_eq(even.replace("\n", " "), text, "only spaces became line breaks")
	assert_gt(even.count("\n"), 0, "a text wider than its room is broken")
	assert_eq(InfoCards.plain(even), UIKit.balanced(InfoCards.plain(text), 300.0), "broken where the plain text is")


func test_a_short_text_is_left_alone() -> void:
	assert_eq(InfoCards.balanced_marked("{Free} Ballista", 300.0), "{Free} Ballista")


func test_hand_breaks_stay() -> void:
	var text := "First {line}\nSecond line"
	assert_eq(InfoCards.balanced_marked(text, 300.0), text)


func test_a_card_with_keywords_is_one_label() -> void:
	var card: Control = autofree(InfoCards.card("Title", null, ["Plain line", "A {marked} line", "Another plain line"]))
	var labels := card.find_children("*", "RichTextLabel", true, false)
	assert_eq(labels.size(), 1, "its lines stand in one label, evenly spaced")
	assert_string_contains((labels[0] as RichTextLabel).text, "Plain line\nA ")
