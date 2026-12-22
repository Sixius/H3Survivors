extends GutTest
## The windows' words as rewritten (data/ui_texts.json): labels,
## cards, gold keywords and patterns all show the new words.

const PreRun := preload("res://test/support/pre_run.gd")
const OLD := "Return to the town"
const NEW := "Back to the town"

var _test_path := PreRun.folder + "ui_texts.json"


func before_each() -> void:
	var file := FileAccess.open(_test_path, FileAccess.WRITE)
	file.store_string(JSON.stringify({"texts": {OLD: NEW, "Bought so far: +%d.": "Owned: +%d.",
			"Trade {anything} here.": "Swap {anything} here."}}))
	file.close()
	UIText.path = _test_path
	UIText.install()


func after_each() -> void:
	UIText.path = UIText.PATH
	UIText.install()
	DirAccess.remove_absolute(_test_path)


func test_rewritten_words_and_patterns() -> void:
	assert_eq(UIText.t(OLD), NEW)
	assert_eq(UIText.t("Not rewritten"), "Not rewritten", "other words stay as the code has them")
	assert_eq(UIText.t("Bought so far: +%d.") % 3, "Owned: +3.", "a pattern is looked up before it is filled in")


func test_labels_show_the_new_words_by_themselves() -> void:
	var label: Label = autofree(Label.new())
	label.text = OLD
	assert_eq(TranslationServer.translate(OLD), NEW)
	assert_eq(label.atr(label.text), NEW, "a label shows the new words")


func test_cards_and_gold_keywords_show_the_new_words() -> void:
	var card: Control = autofree(InfoCards.card("Card", null, [OLD, "Another line"]))
	var texts: Array = card.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
	assert_true(texts.any(func(t: String) -> bool: return NEW in t), "a card's lines are looked up one by one")
	var keyword: RichTextLabel = autofree(InfoCards.keyword_label("Trade {anything} here."))
	assert_true("Swap" in keyword.text, "a gold keyword line is looked up before it is coloured")


func test_nothing_is_rewritten_without_the_file() -> void:
	UIText.path = "user://no_such_ui_texts.json"
	UIText.install()
	assert_eq(UIText.t(OLD), OLD)
	assert_eq(TranslationServer.translate(OLD), OLD)
