extends GutTest
## HoMM3's lines come from the imported text, our own words stand in without
## it, and a rewrite of our words (data/ui_texts.json) wins over both.

const TEST_PATH := "user://test_game_text_ui_texts.json"
const OWN := "Leave the game?"


func after_each() -> void:
	UIText.path = UIText.PATH
	UIText.install()
	if FileAccess.file_exists(TEST_PATH):
		DirAccess.remove_absolute(TEST_PATH)


func test_own_words_without_the_imported_line() -> void:
	assert_eq(GameText.line("text/no_such_text", "quit", OWN), OWN, "no imported file")
	assert_eq(GameText.line(GameText.GENERAL, "no_such_key", OWN), OWN, "no such line")


func test_the_imported_line() -> void:
	var lines := AssetDB.get_texts(GameText.GENERAL)
	if lines.is_empty():
		pending("the game's text is not imported here")
		return
	assert_eq(GameText.line(GameText.GENERAL, "quit", OWN), String(lines["quit"]))
	assert_ne(GameText.line(GameText.GENERAL, "quit", OWN), OWN)


func test_the_owners_rewrite_wins() -> void:
	var file := FileAccess.open(TEST_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify({"texts": {OWN: "Off to bed?"}}))
	file.close()
	UIText.path = TEST_PATH
	UIText.install()
	assert_eq(GameText.line(GameText.GENERAL, "quit", OWN), "Off to bed?")
