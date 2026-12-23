class_name SpellData
extends RefCounted
## spells.json, read once per run, so edits apply to the next one.

const PATH := "res://data/spells.json"
# What level_order() gives, made once: every spell's cost asks for one each frame.
const _AS_WRITTEN: Array[String] = ["basic", "advanced", "expert"]
const _AS_WRITTEN_ULTIMATE: Array[String] = ["basic", "advanced", "expert", "ultimate"]
const _ALL_AT_EXPERT: Array[String] = ["basic", "expert", "advanced"]
const _ALL_AT_EXPERT_ULTIMATE: Array[String] = ["basic", "expert", "advanced", "ultimate"]

# The spells by id, for find(), and the list they were taken from.
static var _by_id: Dictionary[String, Dictionary] = {}
static var _indexed: Array = []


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
## Shared: read it, never change it.
static func level_order(block: Dictionary) -> Array[String]:
	var levels: Dictionary = block["levels"]
	if Settings.mass_spells_at == "expert" and (levels["advanced"] as Dictionary).has("all"):
		return _ALL_AT_EXPERT_ULTIMATE if levels.has("ultimate") else _ALL_AT_EXPERT
	return _AS_WRITTEN_ULTIMATE if levels.has("ultimate") else _AS_WRITTEN


## What each level does, as the spell browser shows it: with HoMM3's order the
## Advanced line is advanced_one_target.
static func level_texts(spell: Dictionary) -> Array:
	var block := side(spell)
	var texts: Array = block.get("level_descriptions", []).duplicate()
	if block.has("levels") and block.has("advanced_one_target") and texts.size() > 1 \
			and level_order(block)[1] == "expert":
		texts[1] = block["advanced_one_target"]
	return texts


## Whether the spell deals damage that grows with Spell Power.
static func uses_power(spell: Dictionary) -> bool:
	var base: Dictionary = side(spell).get("base", {})
	return base.has("damage") and float(base.get("per_power", 0.0)) > 0.0


## What a damage spell's card says under its levels about high Spell Power, or ""
## for other spells (balance.json spell_damage).
static func power_note(spell: Dictionary) -> String:
	if not uses_power(spell):
		return ""
	var damage := SpellBase.damage_rules()
	return UIText.t("Spell Power past %d counts %d%%") \
			% [int(damage["full_power_up_to"]), roundi(float(damage["power_after"]) * 100.0)]


## Whether a shrine of its level always offers it while it can be learned
## (Town Portal), whatever the Town's chances.
static func is_always_offered(spell: Dictionary) -> bool:
	return spell.get("always_offered", false)


## Whether only a worn artifact casts the spell (Titan's Lightning Bolt): it is
## never offered, taught or read from a scroll, and has no levels to climb.
static func is_artifact_only(spell: Dictionary) -> bool:
	return spell.get("artifact_only", false)


## Whether a run may bring the spell by itself: at a level-up, a place or from a
## scroll. Not one only an artifact casts, nor one held back (not_offered:
## Armageddon), nor one held back on this difficulty (not_on_difficulties: Town
## Portal on Easy and Normal); the console's give_spell still teaches those.
static func is_offered(spell: Dictionary) -> bool:
	return not is_artifact_only(spell) and not spell.get("not_offered", false) \
			and not Settings.difficulty in spell.get("not_on_difficulties", [])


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
	var spells := all()
	# Made again when the file has been read again.
	if not is_same(spells, _indexed):
		_indexed = spells
		_by_id.clear()
		for spell: Dictionary in spells:
			# The first of an id counts.
			if spell.get("id") is String and not _by_id.has(spell["id"]):
				_by_id[spell["id"]] = spell
	return _by_id.get(spell_id, {})
