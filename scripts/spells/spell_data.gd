class_name SpellData
extends RefCounted
## spells.json, read once per run, so edits apply to the next one.

const PATH := "res://data/spells.json"


## Every spell in spells.json, enabled or not.
static func all() -> Array:
	var spells: Variant = JsonFile.cached_field(PATH, "spells")
	return spells if spells is Array else []


## Where the spell's rules and texts are: its on_creatures block while
## Settings.protection_on_creatures is on and it has one, otherwise the entry.
static func side(spell: Dictionary) -> Dictionary:
	if Settings.protection_on_creatures and spell.has("on_creatures"):
		return spell["on_creatures"]
	return spell


## The order the level blocks of a spell's rules (an entry or its on_creatures
## block) are added in. Blocks are written with every target at Advanced and
## the stronger number at Expert; by default (Settings.mass_spells_at
## "expert", HoMM3's way) the two swap for spells whose Advanced block holds all.
static func level_order(block: Dictionary) -> Array[String]:
	var order: Array[String] = ["basic", "advanced", "expert"]
	if Settings.mass_spells_at == "expert" and (block["levels"]["advanced"] as Dictionary).has("all"):
		order = ["basic", "expert", "advanced"]
	if (block["levels"] as Dictionary).has("ultimate"):
		order.append("ultimate")
	return order


## What each level does, as the spell browser shows it: with HoMM3's order the
## Advanced line is advanced_one_target.
static func level_texts(spell: Dictionary) -> Array:
	var block := side(spell)
	var texts: Array = block.get("level_descriptions", []).duplicate()
	if block.has("levels") and block.has("advanced_one_target") and texts.size() > 1 \
			and level_order(block)[1] == "expert":
		texts[1] = block["advanced_one_target"]
	return texts


## Whether a shrine of its level always offers it while it can be learned
## (Town Portal), whatever the Town's chances.
static func is_always_offered(spell: Dictionary) -> bool:
	return spell.get("always_offered", false)


## Whether the game says nothing of the spell but its name (Town Portal).
static func is_name_only(spell: Dictionary) -> bool:
	return spell.get("name_only", false)


## The name shown for a spell known only by its name: "Ultimate Town Portal"
## once Ultimate Spells are unlocked, when it then lets the Hero choose the Town
## ; before that, and for any other spell, its own name.
static func shown_name(spell: Dictionary) -> String:
	var name: String = spell.get("name", "")
	if is_name_only(spell) and Ultimate.is_unlocked("spells"):
		return UIText.t("Ultimate %s") % name
	return name


## The spell's entry, or {} when there is no such id.
static func find(spell_id: String) -> Dictionary:
	for spell: Dictionary in all():
		if spell.get("id") == spell_id:
			return spell
	return {}
