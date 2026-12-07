extends "res://ui/spell_book.gd"
## The spell book with every spell there is, by spell level, opened from the
## options. Click a spell for what it does at each level. Spells that don't work
## here are faded.

## How much of a faded spell's picture shows.
const FADED := 0.4


# Every spell, by spell level, then by name.
func _spell_ids() -> Array:
	var spells := SpellData.all().duplicate()
	spells.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["spell_level"] != b["spell_level"]:
			return a["spell_level"] < b["spell_level"]
		return String(a["name"]) < String(b["name"]))
	return spells.map(func(spell: Dictionary) -> String: return spell["id"])


# There is no Hero, so no mana: the number of the page is there instead.
func _add_footer() -> void:
	pass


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
			return level_words(id) + UIText.t("\nNot yet")
		"no_use":
			return level_words(id) + UIText.t("\nNo use here")
	return UIText.t("%s\nSpell Points: %d") % [level_words(id), roundi(data["mana_cost"] * SpellManager.cost_mult())]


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
