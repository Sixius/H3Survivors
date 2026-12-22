extends "res://ui/spell_book.gd"
## The spell book with every spell there is, by spell level, opened from the
## options. Click a spell for what it does at each level. Spells that don't work
## here are faded.

## How much of a faded spell's picture shows.
const FADED := 0.4
const CHANCES := preload("res://ui/chances_window.gd")
## The odds' button, on the table before the book.
const ODDS := Rect2(250, 526, 120, 30)

## Opens the table of each Town's odds (chances_window.gd).
var odds_button: HommButton
## The Town whose row that table frames, or "".
var town_id := ""


# Every spell, by spell level, then by name.
func _spell_ids() -> Array:
	var spells := SpellData.all().duplicate()
	spells.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["spell_level"] != b["spell_level"]:
			return a["spell_level"] < b["spell_level"]
		return String(a["name"]) < String(b["name"]))
	return spells.map(func(spell: Dictionary) -> String: return spell["id"])


# There is no Hero, so no mana: the number of the page is there instead. The
# spells' odds have a button under the book.
func _add_footer() -> void:
	odds_button = HommButton.new("Spell Odds", UIText.t("How often each Town's Heroes are offered each spell"))
	odds_button.custom_minimum_size = ODDS.size
	odds_button.position = ODDS.position
	odds_button.pressed.connect(func() -> void: CHANCES.open_over(self, town_id, "spells"))
	_window.add_child(odds_button)


# The pages, with the page number where the mana would be.
func _show_pages() -> void:
	super()
	(_pages as ArtWindow).label(MANA, "%d / %d" % [spread + 1, spread_count()])


# Under each spell: its level, and its cost or why it doesn't work here.
func _caption(id: String) -> String:
	var data := SpellData.find(id)
	if SpellData.is_name_only(data):
		return ""
	match data["status"]:
		"unbuilt":
			return level_words(id) + UIText.t("\nNot in the game yet")
		"no_use":
			return level_words(id) + UIText.t("\nNo use in this game")
	return UIText.t("%s\nSpell Points: %d") % [level_words(id), roundi(SpellBase.cost_at(data, 1))]


# The status bar's line for a spell.
func _hint(id: String) -> String:
	var data := SpellData.find(id)
	var about := InfoCards.spell_status(data)
	if SpellData.is_name_only(data):
		return SpellData.shown_name(data)
	return "%s: %s" % [data["name"], SpellData.side(data).get("description", "") if about.is_empty() else about]


# The card of what a spell does at each level.
func _card(id: String) -> Control:
	return InfoCards.spell_reference(id)


# Fades spells that don't work, and opens a spell's card on a click.
func _decorate(id: String, icon: TextureRect, spot: ChoiceIcon) -> void:
	if SpellData.find(id)["status"] != "enabled":
		icon.modulate.a = FADED
	spot.pressed.connect(func() -> void: InfoPopup.open(spot, _card(id)))
