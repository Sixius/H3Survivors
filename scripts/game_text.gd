class_name GameText
extends RefCounted
## A line HoMM3 writes word for word, read from the player's own install: the
## importer copies it into imported text (tools/importer/asset_map.json, a
## "texts" job), so the repo never carries the game's words. own_words stand in
## for it until the game is imported, and are the words the main editor's Window
## texts tab lists: rewritten there, the rewrite shows instead of the game's line.

## Lines from GENRLTXT.TXT that no one window owns.
const GENERAL := "text/general"


## A rewrite of own_words (data/ui_texts.json), else the game's line (id's key), else own_words.
static func line(id: String, key: String, own_words: String) -> String:
	var rewritten := UIText.t(own_words)
	if rewritten != own_words:
		return rewritten
	var game_line := String(AssetDB.get_texts(id).get(key, ""))
	return game_line if not game_line.is_empty() else own_words
