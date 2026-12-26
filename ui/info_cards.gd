class_name InfoCards
extends RefCounted
## What the right-click windows say about a spell, skill, primary skill,
## building or resource.

## Round a keyword in a text: keyword_label() writes those in gold.
const KEYWORD_OPEN := "{"
const KEYWORD_CLOSE := "}"
const PRIMARY := {
	"attack": ["Attack", "Each point: +1 Attack for your creatures and your Ballista."],
	"defense": ["Defense", "Enemies with less Attack: softer hits\nEnemies with more Attack: harder hits\nCrowds: drag you less\nYour creatures: slow enemies more"],
	"spell_power": ["Spell Power", "Spells: more damage, more ground\nBordered enemies: resist your\nBlind and Berserk less\nPast 12: a point counts 60% for damage"],
	"knowledge": ["Knowledge", "Spell Points: come in faster\nShared by the spells still filling"],
}
## Heads a worn artifact's card beside the one compared with it.
const COMPARED := "Worn"
## What the spell and skill browsers say at an Ultimate level the player hasn't
## had in a run yet, in place of what it does.
const ULTIMATE_UNSEEN := "Not seen yet: reach it in a run to learn what it does."
## The size of a small picture in a larger one's corner (mark_corner()): half
## the skill pictures'.
const CORNER_MARK := Vector2(22, 22)
## The gap between compared cards.
const COMPARED_GAP := 8
## The worded effects; a stat not named here shows as its id.
const EFFECT_NAMES := {
	"luck": "Luck", "morale": "Morale", "raise_percent": "With Necromancy: raising power",
	"ranged_damage_mult": "Shooters: damage", "resist_chance": "Chance a hit on you does nothing",
	"damage_mult": "Spells: damage", "move_speed": "Riding speed", "mana_regen": "Spell Points", "interact_speed": "Capture rate",
	"pickup_radius": "Pickup range", "scroll_chance": "With Eagle Eye: Spell Scroll chance",
	"join_chance": "With Diplomacy: chance to join", "ally_speed": "Your creatures' Speed",
	"max_hp": "Hit Points", "hp_regen": "Healing", "spell_duration_mult": "Spell duration",
	"dragon_bonus": "Your Dragons' Attack and Defense", "ally_range_mult": "Shooters: range",
	"scenery_cut": "Forests, mountains and other scenery",
}
## Shown as so much a second.
const RATE_STATS: Array[String] = ["mana_regen", "hp_regen"]
## Shown as percentages.
const PERCENT_STATS: Array[String] = ["raise_percent", "resist_chance", "scroll_chance", "join_chance", "scenery_cut"]


## A framed window with a title, a picture and lines of text. A line can also be
## a [left, right] row: rows next to each other make a table. Empty lines are
## left out. A line with {keywords} has those written in the headings' gold
## (keyword_label()). width is that of the text;
## 0 for the usual one. mark is a small picture for the icon's corner.
static func card(title: String, icon: Texture2D, lines: Array, width := 0, mark := "") -> HommWindow:
	var window := HommWindow.new(title)
	window.wrap_title(width if width > 0 else UIKit.size("info_width"))
	if icon != null:
		var picture := TextureRect.new()
		picture.texture = icon
		picture.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		mark_corner(picture, icon.get_size(), mark)
		window.add_content(picture)
	var words: Array[String] = []
	var rows: Array = []
	for line: Variant in lines + [null]:
		# Each line as rewritten (UIText), before lines are joined.
		if line is String:
			line = UIText.t(line)
		if line is not String and not words.is_empty():
			# One label for the lines of a card, so they stand as close whether or not one has keywords.
			var joined := "\n".join(words)
			window.add_content(keyword_label(joined, width) if KEYWORD_OPEN in joined else _text(joined, width))
			words.clear()
		if line is not Array and not rows.is_empty():
			window.add_content(table(rows))
			rows.clear()
		if line is Array:
			rows.append(line)
		elif line is String and not line.is_empty():
			words.append(line)
	return window


## The gold keywords are written in: the headings'.
static func gold_color() -> Color:
	return UIKit.theme().get_color("font_color", "HommHeading")


## A text without the braces round its keywords.
static func plain(text: String) -> String:
	return text.replace(KEYWORD_OPEN, "").replace(KEYWORD_CLOSE, "")


## A centred, wrapped text whose {keywords} are gold and the rest as a label's:
## the most important of what this game does with a thing HoMM3 also has
## (the keywords only). width as card()'s; variation: the
## kind of label whose font it is written in.
static func keyword_label(text: String, width := 0, variation := &"") -> RichTextLabel:
	var theme := UIKit.theme()
	var label := RichTextLabel.new()
	label.bbcode_enabled = true
	label.fit_content = true
	label.scroll_active = false
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.custom_minimum_size.x = width if width > 0 else UIKit.size("info_width")
	var font: Font = theme.get_font("font", variation) if theme.has_font("font", variation) else theme.default_font
	var font_size := theme.get_font_size("font_size", variation) if theme.has_font_size("font_size", variation) \
			else theme.default_font_size
	if font != null:  # none before the art (and its fonts) is imported
		label.add_theme_font_override("normal_font", font)
	label.add_theme_font_size_override("normal_font_size", font_size)
	label.add_theme_color_override("default_color", theme.get_color("font_color", "Label"))
	label.add_theme_constant_override("line_separation", 0)
	text = balanced_marked(UIText.t(text), label.custom_minimum_size.x, variation)
	label.text = "[center]%s[/center]" % text.replace("[", "[lb]").replace(
			KEYWORD_OPEN, "[color=#%s]" % gold_color().to_html(false)).replace(KEYWORD_CLOSE, "[/color]")
	return label


## What this game does with a Town's building where that differs from HoMM3's
## own text, most important first; empty where HoMM3's text holds. Their
## {keywords} are for keyword_label().
static func building_notes(town_id: String, building_id: String) -> Array[String]:
	var entry := TownRules.building(town_id, building_id)
	var notes: Array[String] = []
	if entry.is_empty():
		return notes
	# The building's own words (its "description") stand in for the fixed sentence.
	if entry.has("description"):
		notes.append(entry["description"])
	elif entry.get("market", false):
		notes.append(UIText.t(MarketRules.DESCRIPTION))
	elif entry.get("war_machines", false):
		notes.append(UIText.t(WarMachines.DESCRIPTION))
	elif building_id == TavernGoals.BUILDING:
		notes.append(UIText.t(TavernGoals.DESCRIPTION))
	elif MageGuild.is_guild(building_id):
		notes.append(UIText.t(MageGuild.DESCRIPTION))
	if entry.has("mana_regen"):
		notes.append(UIText.t("{+%s Spell Points} / second.") % short_number(float(entry["mana_regen"])))
	if entry.has("gold_per_day"):
		notes.append(UIText.t("Earns your kingdom {%d Gold each Day} of a run with this Town's Hero.") % int(entry["gold_per_day"]))
	if entry.has("income_per_week"):
		var parts: Array[String] = []
		for resource: String in TownRules.RESOURCES:
			if entry["income_per_week"].has(resource):
				parts.append("+%d %s" % [int(entry["income_per_week"][resource]), resource.capitalize()])
		notes.append(UIText.t("Provides {%s each Week} of a run with this Town's Hero.") % UIText.t(" and ").join(parts))
	return notes


## A centred row of pictures, each with its words under it, in columns of one
## width: entries are [art id, caption]. Art that is missing leaves only the words.
static func icon_row(entries: Array, box := Vector2(44, 44)) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", UIKit.size("table_gap"))
	for entry: Array in entries:
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 0)
		var art_id: String = entry[0]
		if AssetDB.has_texture(art_id):
			var picture := TextureRect.new()
			picture.texture = AssetDB.get_texture(art_id)
			picture.custom_minimum_size = box
			picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			# Never enlarged, so pixel art stays sharp.
			var fits := picture.texture.get_width() <= box.x and picture.texture.get_height() <= box.y
			picture.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED if fits else TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			column.add_child(picture)
		var caption := Label.new()
		caption.text = entry[1]
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(caption)
		row.add_child(column)
	# Every column as wide as the widest, so the pictures stand evenly apart.
	var font := UIKit.theme().get_font("font", "Label")
	var font_size := UIKit.theme().get_font_size("font_size", "Label")
	var widest := box.x
	if font != null:
		for entry: Array in entries:
			widest = maxf(widest, ceilf(font.get_multiline_string_size(entry[1],
					HORIZONTAL_ALIGNMENT_CENTER, -1, font_size).x))
	for column: Control in row.get_children():
		column.custom_minimum_size.x = widest
	return row


## [left, right] rows as a table, the right column lined up.
static func table(rows: Array) -> GridContainer:
	var grid := GridContainer.new()
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", UIKit.size("table_gap"))
	grid.add_theme_constant_override("v_separation", 0)
	for row: Array in rows:
		for cell: String in row:
			var label := Label.new()
			label.text = cell
			grid.add_child(label)
	return grid


## A text with {keywords} broken into even lines for that width, as
## UIKit.balanced() breaks a plain one: the braces take no room.
static func balanced_marked(text: String, width: float, variation := &"") -> String:
	var even := UIKit.balanced(plain(text), width, variation)
	var result := ""
	var at := 0
	for i in text.length():
		var letter := text[i]
		if letter == KEYWORD_OPEN or letter == KEYWORD_CLOSE:
			result += letter
			continue
		# The even text differs only in the spaces that became line breaks.
		if at >= even.length() or (even[at] != letter and not (even[at] == "\n" and letter == " ")):
			return text
		result += even[at]
		at += 1
	return result


# A centred label that wraps at the card's width.
static func _text(content: String, width := 0) -> Label:
	var text := Label.new()
	var room := width if width > 0 else UIKit.size("info_width")
	# Lines that wrap are made even, so none ends in a word alone.
	text.text = UIKit.balanced(content, room)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.custom_minimum_size.x = room
	return text


## A spell at a level: what it does at that level. With a Hero who
## knows it at that level, the cost and damage are the Hero's own. width as card()'s.
static func spell(id: String, level: int, hero: Hero = null, width := 0) -> HommWindow:
	var data := SpellData.find(id)
	if data.is_empty():
		return null
	if SpellData.is_name_only(data):
		return card(SpellData.shown_name(data), AssetDB.get_texture("spell/" + id), [])
	level = clampi(level, 1, maxi(SpellBase.most_level(data), 1))
	var school: String = data["school"]
	var levels := _marked_levels(SpellData.level_texts(data))
	var lines: Array = ["%s, %s" % [LevelUpPool.LEVEL_NAMES[level - 1],
			UIText.t("all schools of magic") if school == "all" else school.capitalize() + " Magic"],
			levels[level - 1] if levels.size() >= level else SpellData.side(data)["description"]]
	lines.append(SpellData.power_note(data))
	var known: SpellBase = hero.spellbook.get_spell(id) if hero != null else null
	if known != null and known.shown_level() == level:
		lines.append(UIText.t("Spell Points: %d") % roundi(known.mana_cost()))
		if data["base"].has("damage"):
			lines.append("Damage: %d" % roundi(known.stat("damage")))
	else:
		lines.append(UIText.t("Spell Points: %d") % roundi(SpellBase.cost_at(data, level, hero)))
	return card(data["name"], AssetDB.get_texture("spell/" + id), lines, width, LevelUpPool.school_mark(id, hero))


## Sets a small picture in the bottom right corner of a larger one that shows
## in the middle of a control; shown is the larger one's size on the screen.
static func mark_corner(control: Control, shown: Vector2, art: String) -> void:
	if art.is_empty() or not AssetDB.has_texture(art):
		return
	var mark := TextureRect.new()
	mark.name = "Mark"
	mark.texture = AssetDB.get_texture(art)
	mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mark.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	control.add_child(mark)
	mark.set_anchors_preset(Control.PRESET_CENTER)
	mark.offset_right = floorf(shown.x / 2.0)
	mark.offset_bottom = floorf(shown.y / 2.0)
	mark.offset_left = mark.offset_right - CORNER_MARK.x
	mark.offset_top = mark.offset_bottom - CORNER_MARK.y


## A spell at all three levels, for the spell browser. Spells that don't work
## here give the original's own words for each level, if they were imported.
## The one-line description only shows when there are no level lines.
static func spell_reference(id: String) -> HommWindow:
	var data := SpellData.find(id)
	if data.is_empty():
		return null
	if SpellData.is_name_only(data):
		return card(SpellData.shown_name(data), AssetDB.get_texture("spell/" + id), [])
	var school: String = data["school"]
	var lines: Array = ["Level %d, %s" % [int(data["spell_level"]),
			UIText.t("all schools of magic") if school == "all" else school.capitalize() + " Magic"],
			UIText.t("Spell Points: %d") % roundi(SpellBase.cost_at(data, 1)), spell_status(data)]
	var levels: Array = SpellData.level_texts(data)
	if data["status"] != "enabled":
		levels = AssetDB.get_texts("text/spells").get(id, [])
		if not levels.is_empty():
			lines.append(UIText.t("In Heroes III:"))
	if levels.is_empty():
		lines.append(SpellData.side(data).get("description", ""))
	elif data["status"] == "enabled":
		# The Ultimate level shows only once it can be reached.
		levels = _marked_levels(levels).slice(0, maxi(SpellBase.top_level(data), Ultimate.BASE_LEVELS))
		if levels.size() > Ultimate.BASE_LEVELS and ultimate_hidden("spells", id, Ultimate.BASE_LEVELS + 1):
			levels[Ultimate.BASE_LEVELS] = UIText.t(ULTIMATE_UNSEEN)
	# Each level its own paragraph under its name, as most have more than one line.
	var paragraphs: Array = []
	for i in levels.size():
		paragraphs.append("%s\n%s" % [LevelUpPool.LEVEL_NAMES[i], levels[i]])
	var width := UIKit.size("reference_width")
	var window := card(data["name"], AssetDB.get_texture("spell/" + id), lines, width)
	for text: String in paragraphs:
		window.add_content(keyword_label(text, width) if KEYWORD_OPEN in text else _text(UIText.t(text), width))
	if data["status"] == "enabled" and SpellData.power_note(data) != "":
		window.add_content(_text(SpellData.power_note(data), width))
	return window


## The words of ultimate that Expert's text hasn't, as {keywords}, so the card
## shows what Ultimate adds in gold. Words are compared
## without their trailing commas and stops; each run of new words is one keyword.
static func ultimate_marked(expert: String, ultimate: String) -> String:
	# Line breaks stand as words of their own, which are never new.
	var old := expert.replace("\n", " \n ").split(" ", false)
	var fresh := ultimate.replace("\n", " \n ").split(" ", false)
	# The longest common run of words, from the end, so it can be walked forward.
	var common: Array[Array] = []
	for i in fresh.size() + 1:
		var row: Array[int] = []
		row.resize(old.size() + 1)
		row.fill(0)
		common.append(row)
	for i in range(fresh.size() - 1, -1, -1):
		for j in range(old.size() - 1, -1, -1):
			common[i][j] = common[i + 1][j + 1] + 1 if _word(fresh[i]) == _word(old[j]) \
					else maxi(common[i + 1][j], common[i][j + 1])
	var added: Array[bool] = []
	var i := 0
	var j := 0
	while i < fresh.size():
		if j < old.size() and _word(fresh[i]) == _word(old[j]) and common[i][j] == common[i + 1][j + 1] + 1:
			added.append(false)
			i += 1
			j += 1
		elif j < old.size() and common[i][j + 1] >= common[i + 1][j]:
			j += 1
		else:
			added.append(true)
			i += 1
	_slide_to_phrases(fresh, added)
	# An old word alone between two new ones is gold too, so "1.25 Hit Points" has no white Hit.
	for k in range(1, fresh.size() - 1):
		if added[k - 1] and added[k + 1] and not "\n" in [fresh[k - 1], fresh[k], fresh[k + 1]]:
			added[k] = true
	for k in fresh.size():
		added[k] = added[k] and fresh[k] != "\n"
	var words: Array[String] = []
	for k in fresh.size():
		var word: String = fresh[k]
		if added[k] and (k == 0 or not added[k - 1]):
			word = KEYWORD_OPEN + word
		if added[k] and (k == fresh.size() - 1 or not added[k + 1]):
			word += KEYWORD_CLOSE
		words.append(word)
	# Each break loses its own spaces, so an empty line leaves none before the next words.
	return "\n".join(Array(" ".join(words).split("\n")).map(func(line: String) -> String: return line.strip_edges()))


# A run of added words that can shift along repeated words ("and your own
# Defense, and" or "and your own Defense,") is moved to end on a comma or stop
# where it can, so the gold reads as a phrase.
static func _slide_to_phrases(words: PackedStringArray, added: Array[bool]) -> void:
	var start := 0
	while start < words.size():
		if not added[start]:
			start += 1
			continue
		var end := start
		while end < words.size() and added[end]:
			end += 1
		var length := end - start
		var first := start
		while first > 0 and not added[first - 1] and _word(words[first - 1]) == _word(words[first - 1 + length]):
			first -= 1
		var last := start
		while last + length < words.size() and not added[last + length] and _word(words[last]) == _word(words[last + length]):
			last += 1
		var best := start
		for at in range(first, last + 1):
			if words[at + length - 1].right(1) in [",", ".", ";", ":"]:
				best = at
				break
		for k in range(start, end):
			added[k] = false
		for k in range(best, best + length):
			added[k] = true
		start = maxi(end, best + length)


# A word as compared: without its trailing commas and stops, in lower case.
static func _word(word: String) -> String:
	return word.rstrip(",.;:").to_lower()


# A spell's level texts as rewritten, its Ultimate line
# with what it adds to Expert marked.
static func _marked_levels(texts: Array) -> Array:
	var result: Array = texts.map(func(text: Variant) -> String: return UIText.t(String(text)))
	if result.size() >= 4:
		result[3] = ultimate_marked(result[2], result[3])
	return result


## Whether the browsers keep a spell's ("spells") or skill's ("skills") level
## hidden: an Ultimate level the player hasn't had in a run.
static func ultimate_hidden(kind: String, id: String, level: int) -> bool:
	return level > Ultimate.BASE_LEVELS and not SaveData.ultimate_seen(kind, id)


## Why a spell does nothing here, or "".
static func spell_status(data: Dictionary) -> String:
	match data["status"]:
		"unbuilt":
			return UIText.t("Not in the game yet.")
		"no_use":
			return UIText.t("No use in this game.")
	return ""


## A secondary skill at a level: what it does there. width as card()'s.
static func skill(id: String, level: int, width := 0) -> HommWindow:
	var data := SkillManager.find(id)
	if data.is_empty():
		return null
	level = clampi(level, 1, LevelUpPool.LEVEL_NAMES.size())
	var text := SkillManager.level_text(data, level)
	# Ultimate: what it adds to Expert is marked, as on a spell's card.
	if level > Ultimate.BASE_LEVELS:
		text = ultimate_marked(SkillManager.level_text(data, Ultimate.BASE_LEVELS), text)
	return card("%s %s" % [LevelUpPool.LEVEL_NAMES[level - 1], data["name"]],
			AssetDB.get_texture("skill/" + id + LevelUpPool.SKILL_ICON_SUFFIXES[level - 1]),
			[text,
			"" if data["status"] == "enabled" else UIText.t("Not in the game yet: it does nothing for now.")], width)


## A level-up choice. width as card()'s.
static func offer(entry: Dictionary, hero: Hero, width := 0) -> HommWindow:
	match entry["kind"]:
		"spell":
			return spell(entry["id"], entry["to"], hero, width)
		"skill":
			return skill(entry["id"], entry["to"], width)
	return card(entry["name"], AssetDB.get_texture(entry["icon"]), [entry["description"]], width)


## An artifact's card: what it does, a line each.
static func artifact(id: String) -> HommWindow:
	var data := ArtifactManager.find(id)
	if data.is_empty():
		return null
	return card(artifact_title(id), AssetDB.get_texture("artifact/" + id), artifact_lines(id))


## An artifact card's title: its name, or for a forged item its kind and then
## each part on a line of its own, in the order of its picture.
static func artifact_title(id: String) -> String:
	if not ArtifactForge.is_forged(id):
		return String(ArtifactManager.find(id).get("name", id))
	var lines: Array[String] = [UIText.t(ArtifactForge.NAMES[ArtifactForge.kind(id)])]
	for part: String in ArtifactForge.layout(id):
		lines.append(String(ArtifactManager.find(part).get("name", part)))
	return "\n".join(lines)


## An artifact beside what is worn in its slot, for the Artifacts screen's
## right-click: its own card, then a card of each worn one of the same slot,
## headed "Worn", stacked in columns beside it (the misc slots hold several). Just the artifact's card when none is worn
## there, or when it is worn itself or held by what is worn.
static func artifact_compared(id: String, worn: Array) -> Control:
	var data := ArtifactManager.find(id)
	if data.is_empty():
		return null
	var own := artifact(id)
	var others: Array[HommWindow] = []
	for other: String in worn:
		if ArtifactManager.clashes(id, other):
			return own
		var other_data := ArtifactManager.find(other)
		if other_data.get("slot") != data.get("slot"):
			continue
		var lines: Array = [COMPARED]
		lines.append_array(artifact_lines(other))
		others.append(card(artifact_title(other), AssetDB.get_texture("artifact/" + other), lines))
	if others.is_empty():
		return own
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", COMPARED_GAP)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	own.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(own)
	# As many worn ones under each other as the screen's height has room for, then
	# another column, as long as the screen's width has room: those left over are
	# only counted, so the cards keep their full size. They start in one column and
	# are shared out once laid out, when their sizes are known. Not a
	# VFlowContainer: with cards of wrapping text it can keep sorting itself again
	# until the game crashes.
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", COMPARED_GAP)
	columns.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var first := _compared_column()
	for other in others:
		first.add_child(other)
	columns.add_child(first)
	columns.ready.connect(_share_out.bind(own, columns), CONNECT_DEFERRED | CONNECT_ONE_SHOT)
	row.add_child(columns)
	return row


## The card saying how many worn ones of the slot there was no room for.
static func more_worn_card(count: int) -> HommWindow:
	return card("", null, [UIText.t("%d more worn in this slot") % count])


# Moves the worn cards of artifact_compared() into as many columns as the
# screen's height needs, in order, while the screen's width has room for them
# beside the artifact's own card; the rest give way to more_worn_card().
# Untyped: called deferred, when the card may be gone already, and a freed node
# can't be passed as a Control.
static func _share_out(own_card: Variant, into: Variant) -> void:
	if not is_instance_valid(into) or not is_instance_valid(own_card) or not into.is_inside_tree():
		return
	var own: Control = own_card
	var columns: HBoxContainer = into
	var room := columns.get_viewport_rect().size - Vector2.ONE * InfoPopup.MARGIN * 2.0
	var column: VBoxContainer = columns.get_child(0)
	var cards := column.get_children()
	var height := 0.0
	var width := own.get_combined_minimum_size().x + COMPARED_GAP
	var column_width := 0.0
	var left_over := 0
	for i in cards.size():
		var card: Control = cards[i]
		var size := card.get_combined_minimum_size()
		if left_over == 0 and height > 0.0 and height + COMPARED_GAP + size.y > room.y:
			if width + column_width + COMPARED_GAP + size.x > room.x:
				left_over = cards.size() - i
			else:
				width += column_width + COMPARED_GAP
				column = _compared_column()
				columns.add_child(column)
				height = 0.0
				column_width = 0.0
		if left_over > 0:
			card.get_parent().remove_child(card)
			card.queue_free()
			continue
		if card.get_parent() != column:
			card.reparent(column, false)
		height += size.y if height == 0.0 else COMPARED_GAP + size.y
		column_width = maxf(column_width, size.x)
	if left_over == 0:
		return
	# Under the last column, in place of as many of its last cards as that needs.
	column.add_child(more_worn_card(left_over))
	while column.get_combined_minimum_size().y > room.y and column.get_child_count() > 2:
		var last := column.get_child(column.get_child_count() - 2)
		column.remove_child(last)
		last.queue_free()
		left_over += 1
		var note := column.get_child(column.get_child_count() - 1)
		column.remove_child(note)
		note.queue_free()
		column.add_child(more_worn_card(left_over))


# An empty column for the cards shown to compare with.
static func _compared_column() -> VBoxContainer:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", COMPARED_GAP)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	return column


## A Blacksmith's war machine: what it does, and that it lasts one run.
static func war_machine(id: String) -> HommWindow:
	var data := WarMachines.find(id)
	if data.is_empty():
		return null
	return card(data["name"], AssetDB.get_texture("artifact/" + id),
			[data["description"], UIText.t(WarMachines.ONE_RUN)])


## What an artifact does, a line each. A combination artifact's card tells
## apart what the combination itself adds and what it gives in all, its parts'
## included.
static func artifact_lines(id: String) -> Array:
	var data := ArtifactManager.find(id)
	var lines: Array = []
	var parts: Array = data.get("parts", [])
	# Parts first, then what the combination adds.
	var entries := ArtifactManager.contents(id)
	entries.reverse()
	if not parts.is_empty():
		lines.append(_made_of(parts))
		var own := _gift_lines([data])
		if own.is_empty():
			lines.append(UIText.t("Combined, it adds nothing more than its parts give."))
		else:
			lines.append(UIText.t("Combined, it adds:"))
			lines.append_array(own)
		lines.append(UIText.t("With its parts, it gives in all:"))
		lines.append_array(_gift_lines(entries))
	else:
		if not data.get("forged", []).is_empty():
			lines.append(UIText.t("%s: every part works in full") % ArtifactForge.NAMES[ArtifactForge.kind(id)])
		lines.append_array(_gift_lines(entries))
	if not ArtifactManager.is_working(id):
		lines.append(UIText.t("Not in the game yet"))
	return lines


# "Made of:" and the parts under it, no name torn over two lines at a card's width.
static func _made_of(parts: Array) -> String:
	var names := ""
	var whole: Array[Vector2i] = []
	for part: String in parts:
		if not names.is_empty():
			names += ", "
		var name := String(ArtifactManager.find(part).get("name", part))
		whole.append(Vector2i(names.length(), names.length() + name.length()))
		names += name
	var theme := UIKit.theme()
	names = TermText.even_lines(names, UIKit.size("info_width"), theme.get_font("font", &"Label"),
			theme.get_font_size("font_size", &"Label"), whole, true)
	return UIText.t("Made of:\n%s") % names


# What these artifact entries give together, a line each: the same kinds added up.
static func _gift_lines(entries: Array) -> Array:
	var lines: Array = []
	var bonuses := {}
	var effects := {}
	var income := {"income_per_day": {}, "income_per_week": {}}
	var growth := {}
	var growth_percent := 0
	var specials: Array = []
	var named: Array[String] = []
	for entry: Dictionary in entries:
		for skill: String in entry.get("bonuses", {}):
			bonuses[skill] = int(bonuses.get(skill, 0)) + int(entry["bonuses"][skill])
		for effect: Dictionary in entry.get("effects", []):
			var key := "%s|%s|%s" % [effect["stat"], effect["kind"], effect.get("filter", {})]
			if effects.has(key):
				effects[key]["value"] += float(effect["value"])
			else:
				effects[key] = effect.duplicate()
		for field: String in income:
			for resource: String in entry.get(field, {}):
				income[field][resource] = int(income[field].get(resource, 0)) + int(entry[field][resource])
		for tier: String in entry.get("growth", {}):
			growth[tier] = int(growth.get(tier, 0)) + int(entry["growth"][tier])
		growth_percent += int(entry.get("growth_percent", 0))
		specials.append_array(entry.get("specials", []))
		if entry.has("casts"):
			var cast: Dictionary = entry["casts"]
			var school := String(cast["school"]).capitalize()
			lines.append(UIText.t("Every %d Days it casts a spell of %s Magic that you don't know, for no Spell Points, at your level of %s Magic") \
					% [int(cast["every_days"]), school, school])
		for spell: String in entry.get("casts_spells", []):
			named.append(("%s %s" % [LevelUpPool.LEVEL_NAMES[int(entry["casts_level"]) - 1], SpellData.find(spell)["name"]])
					if entry.has("casts_level") else String(SpellData.find(spell)["name"]))
	# In the primary skills' own order, whichever part comes first.
	for skill: String in PRIMARY:
		if bonuses.has(skill):
			lines.append("%+d %s" % [int(bonuses[skill]), PRIMARY[skill][0]])
	for key: String in effects:
		lines.append(_effect_line(effects[key]))
	for field: String in income:
		for resource: String in income[field]:
			lines.append("Each %s: +%d %s" % ["Day" if field == "income_per_day" else "Week",
					int(income[field][resource]), resource.capitalize()])
	for tier: String in growth:
		lines.append(UIText.t("Level %s creatures: +%d each Week") % [tier, int(growth[tier])])
	if growth_percent > 0:
		lines.append(UIText.t("Every creature's weekly growth: +%d%%") % growth_percent)
	if not named.is_empty():
		lines.append(UIText.t("In your Spell Book while worn: %s") % ", ".join(named))
	if "full_mana_each_day" in specials:
		lines.append(UIText.t("Every spell is ready to cast at the start of each Day"))
	return lines


# One effect as a line: "Luck +1", "Spell duration: +10%", "Fire spells: +50% damage".
static func _effect_line(effect: Dictionary) -> String:
	var label: String = EFFECT_NAMES.get(effect["stat"], effect["stat"])
	var school: String = effect.get("filter", {}).get("school", "")
	if not school.is_empty():
		label = label.replace("Spells", "%s spells" % school.capitalize())
	var value := float(effect["value"])
	# As Pathfinding says it; with nothing left of the slowing, said plainly.
	if effect["stat"] == "scenery_cut":
		var cut := roundi(value * 100.0)
		return UIText.t("%s: don't slow you") % label if cut >= 100 else UIText.t("%s: slow you %d%% less") % [label, cut]
	if effect["kind"] == "percent" or effect["stat"] in PERCENT_STATS:
		var percent := "%+d%%" % roundi(value * 100.0)
		# Whom it helps comes first, then how much of what: no second colon.
		return label.replace(": ", ": %s " % percent) if ": " in label else "%s: %s" % [label, percent]
	if effect["stat"] in RATE_STATS:
		return UIText.t("%s: %s / second") % [label, ("+" if value > 0.0 else "") + short_number(value)]
	if is_equal_approx(value, roundf(value)):
		return "%s %+d" % [label, roundi(value)]
	return "%s: %+.1f" % [label, value]


## Primary skill points in the skills' order: "+2 Attack, +1 Knowledge"; "" for none.
static func primary_points(points: Dictionary) -> String:
	var parts: Array[String] = []
	for skill: String in PRIMARY:
		if int(points.get(skill, 0)) != 0:
			parts.append("%+d %s" % [int(points[skill]), PRIMARY[skill][0]])
	return ", ".join(parts)


## A primary skill's card. With the Hero, Attack and Defense also list all they
## give, and Knowledge how the mana each second is worked out.
## The Hero's Hit Points now and how much blows are cut.
static func hit_points(hero: Hero) -> HommWindow:
	var rows: Array = [[UIText.t("Now"), str(hero.shown_hp())], [UIText.t("At most"), str(roundi(hero.max_hp()))]]
	var cut := roundi(hero.stats.get_stat("damage_reduction") * 100.0)
	if cut != 0:
		rows.append([UIText.t("Hits cut by"), "%d%%" % cut])
	return card(UIText.t("Hit Points"), AssetDB.get_texture("skill/first_aid"), rows)


## The Hero's level, the Experience gathered and where the next level is.
static func experience(levels: ExperienceManager) -> HommWindow:
	return card("Experience", AssetDB.get_texture("ui/primary/experience"), [["Level", str(levels.level)],
			["Experience", str(int(levels.experience))],
			[UIText.t("Next level at"), str(ceili(levels.threshold(levels.level + 1)))]])


## How fast the Hero's Spell Points come in.
static func spell_points(hero: Hero) -> HommWindow:
	return card("Spell Points", AssetDB.get_texture("ui/primary/spell_points"),
			[[UIText.t("In all"), UIText.t("+%.1f / second") % hero.spellbook.mana_per_second()],
			UIText.t("A spell is cast once its cost is in.")])


## The minimap: what it shows and what holding the button over it does.
static func minimap() -> HommWindow:
	var lines: Array = [UIText.t("The land you have seen.")]
	if Settings.minimap_look:
		lines.append(UIText.t("Hold the left button: look there."))
		if Settings.minimap_look_pauses:
			lines.append(UIText.t("The game waits meanwhile."))
	return card("Minimap", null, lines)


## A primary skill: what it does, and with the Hero how its number comes about.
static func primary(id: String, value: int, hero: Hero = null) -> HommWindow:
	var lines: Array = [PRIMARY[id][1]]
	var town_points := int(UltimateUpgrades.bonus(hero.town).get(id, 0)) if hero != null else 0
	if hero != null and id in ["attack", "defense"]:
		lines.append_array(primary_totals(id, hero.stats, town_points))
	if hero != null and id == "knowledge":
		lines.append_array(knowledge_totals(hero.stats, town_points))
	return card("%s: %d" % [PRIMARY[id][0], value], AssetDB.get_texture("ui/primary/" + id), lines)


## How the Hero's mana each second is worked out, as [what, how much] rows:
## where the Knowledge comes from, the mana each point gives, what else adds
## mana, and the sum. town_points as primary_totals()'s.
static func knowledge_totals(stats: StatBlock, town_points := 0) -> Array:
	var own := int(stats.base_primary_skills().get("knowledge", 0))
	var points := int(stats.primary_skills().get("knowledge", 0))
	var rows: Array = _own_rows(own, town_points)
	if points != own:
		rows.append([UIText.t("From artifacts"), "%+d" % (points - own)])
	var from_knowledge := 0.0
	var named := {"mage_guild": 0.0, "difficulty": 0.0}
	var other := 0.0
	for part: Dictionary in stats.flat_sources("mana_regen"):
		if part["source"] == StatBlock.PRIMARY_SOURCE:
			from_knowledge += float(part["value"])
		elif named.has(part["source"]):
			named[part["source"]] += float(part["value"])
		else:
			other += float(part["value"])
	var each := from_knowledge / points if points != 0 else 0.0
	rows.append([UIText.t("Spell Points / second"), "%d x %s = %s" % [points, short_number(each), short_number(from_knowledge)]])
	if not is_zero_approx(named["mage_guild"]):
		rows.append([UIText.t("Mage Guild"), "+" + short_number(named["mage_guild"])])
	if not is_zero_approx(named["difficulty"]):
		rows.append(["Difficulty", ("+" if named["difficulty"] > 0.0 else "") + short_number(named["difficulty"])])
	if not is_zero_approx(other):
		rows.append([UIText.t("Skills and artifacts"), ("+" if other > 0.0 else "") + short_number(other)])
	rows.append([UIText.t("In all"), UIText.t("%s / second") % short_number(stats.get_stat("mana_regen"))])
	return rows


## A number with up to two decimals, without trailing zeros: 2, 0.5, 1.25.
static func short_number(value: float) -> String:
	var text := "%.2f" % value
	return text.rstrip("0").rstrip(".") if "." in text else text


## What the Hero's Attack or Defense gives in all, as [what, how much] rows:
## where the points come from, then each bonus they make. town_points: how many
## of the Hero's own are the Town's Ultimate Upgrades'.
static func primary_totals(id: String, stats: StatBlock, town_points := 0) -> Array:
	var own := int(stats.base_primary_skills().get(id, 0))
	var worn := int(stats.primary_skills().get(id, 0)) - own
	var rows: Array = _own_rows(own, town_points)
	if worn != 0:
		rows.append([UIText.t("From artifacts"), "%+d" % worn])
	# The stat counts what else adds to it too, such as a specialty.
	var points := stats.get_stat(id)
	if id == "attack":
		rows.append([UIText.t("Your creatures' Attack"), ("+" if points >= 0.0 else "") + short_number(points)])
		rows.append([UIText.t("Your creatures' damage"), UIText.t("up to %+d%%") % roundi((AllyManager.damage_bonus(points) - 1.0) * 100.0)])
		return rows
	# HoMM3's rule against each foe's own Attack (Hero.defense_mult).
	var rule: Variant = JsonFile.cached_field(StatBlock.BALANCE_PATH, "hero_defense")
	if rule is Dictionary:
		rows.append([UIText.t("Each point over an enemy's Attack"), UIText.t("-%s%% damage, to -%d%%")
				% [short_number(float(rule["above"]) * 100.0), roundi(float(rule["most_cut"]) * 100.0)]])
		rows.append([UIText.t("Each point under it"), UIText.t("+%s%% damage, to x%s")
				% [short_number(float(rule["below"]) * 100.0), short_number(Hero.for_difficulty(rule, "most_mult", 1.0))]])
		rows.append([UIText.t("One hit takes at most"), UIText.t("%d%% of your Hit Points")
				% roundi(Hero.for_difficulty(rule, "most_share", 1.0) * 100.0)])
	var cut := stats.get_stat("damage_reduction")
	if cut > 0.0:
		rows.append([UIText.t("Armorer and the like"), "-%d%%" % roundi(cut * 100.0)])
	# Molasses: Defense raises the weight a crowd needs to drag the Hero (Hero.molasses).
	var behavior: Variant = JsonFile.cached_field(StatBlock.BALANCE_PATH, "enemy_behavior")
	if behavior is Dictionary and behavior.get("shove") is Dictionary and points > 0.0:
		var heavier := 1.0 + float(behavior["shove"]["per_defense"]) * points
		rows.append([UIText.t("Crowds drag you"), UIText.t("up to %+d%%") % -roundi((1.0 - 1.0 / heavier) * 100.0)])
	rows.append([UIText.t("Your creatures' Defense"), "%+d" % roundi(points)])
	var rules := AllyManager.rules()
	rows.append([UIText.t("Their Hold"), UIText.t("up to %+d%%") % roundi(points * float(rules["defend"]["per_defense"]) * 100.0)])
	# All that slows an enemy together stops at max_slow.
	var most := float(behavior.get("max_slow", 1.0)) if behavior is Dictionary else 1.0
	var slow := points * float(rules["slow_per_defense"])
	rows.append([UIText.t("Enemies they touch: slower"), "%+d%%" % roundi(minf(slow, most) * 100.0)])
	rows.append([UIText.t("Touching defenders: slower"), "%+d%%" % roundi(minf(slow * float(rules["defender_slow_bonus"]), most) * 100.0)])
	return rows


# The Hero's own points, those the Town's upgrades gave on a row of their own.
static func _own_rows(own: int, town_points: int) -> Array:
	var rows: Array = [[UIText.t("The Hero's own"), str(own - town_points)]]
	if town_points > 0:
		rows.append([UIText.t("From Town upgrades"), "+%d" % town_points])
	return rows


## A Town's building: what it does in this game, never what it costs.
static func building(town_id: String, building_id: String) -> HommWindow:
	var title := TownRules.building_name(town_id, building_id)
	var icon_id := "town/%s/icon/%s" % [town_id, building_id]
	var icon: Texture2D = AssetDB.get_texture(icon_id) if AssetDB.has_texture(icon_id) else null
	var description: String = AssetDB.get_texts("text/town/" + town_id).get(building_id, "")
	var entry := TownRules.building(town_id, building_id)
	if entry.is_empty():
		return card(title, icon, [description, UIText.t("No use in this game.")])

	# A hall's own text names HoMM3's income, which this game doesn't pay, and a
	# keep's or horde's names HoMM3's growth.
	var growth := AllyGrowth.building_rows(town_id, building_id)
	# HoMM3's own text stays, in white, only where this game does as it says; a
	# Mage Guild's is replaced too (it names spells to learn).
	var replaced: bool = entry.has("gold_per_day") or not growth.is_empty() or entry.get("market", false) \
			or entry.get("war_machines", false) or building_id == TavernGoals.BUILDING or MageGuild.is_guild(building_id)
	# The building's own words in buildings.json, where there are some, stand in
	# for HoMM3's text too: they come with the notes below.
	var lines: Array = [] if replaced or entry.has("description") else [description]
	if not growth.is_empty():
		lines.append(UIText.t(AllyGrowth.GROWTH_KEYWORDS) + ":")
		lines.append_array(growth)
		lines.append(AllyGrowth.part_note(growth))
	if entry.has("creature"):
		lines.append(UIText.t("%s {joins you in every run}.") % String(entry["creature"]).capitalize())
	lines.append_array(building_notes(town_id, building_id))
	# No cost, requirements or built state: as in HoMM3, those show only in the build window.
	return card(title, icon, lines)


## The morale (x) and luck (y) of one of the Hero's creatures, for its card's
## two boxes (CreatureCard.show_morale_luck).
static func morale_luck_of(creature: Dictionary, hero: Hero, allies: AllyManager) -> Vector2i:
	if creature.is_empty():
		return Vector2i.ZERO
	# The stack's own, with spells (Mirth, Fortune) and their caps, while it is in the army.
	var ally := allies.army_ally(String(creature.get("id", "")))
	if ally != null:
		return Vector2i(ally.morale(), ally.luck())
	return Vector2i(allies.morale_of(creature), MoraleLuck.luck_of(hero.stats))


## What makes up the Hero's morale or luck ("morale" or "luck"), as HoMM3's
## right-click on the Hero screen's box tells it.
static func morale_luck(kind: String, hero: Hero, allies: AllyManager) -> HommWindow:
	var parts := MoraleLuck.stat_parts(hero.stats, kind)
	var value := MoraleLuck.luck_of(hero.stats)
	var lines: Array = []
	if kind == "morale":
		parts += MoraleLuck.army_parts(allies.army_creatures())
		value = MoraleLuck.army_morale(hero.stats, allies.army_creatures())
	else:
		parts += EnemyAbilities.hero_luck_parts()
	for part: Array in parts:
		lines.append([part[0], "%+d" % part[1]])
	if parts.is_empty():
		lines.append(UIText.t("Nothing changes it."))
	var odds := MoraleLuck.chance(kind, value)
	if odds <= 0.0:
		lines.append(UIText.t("No effect at this value."))
	elif value < 0:
		var event := UIText.t("a lost strike") if kind == "morale" else UIText.t("half damage")
		lines.append(UIText.t("Chance of %s: %d%%") % [event, roundi(odds * 100.0)])
	else:
		lines.append_array(_win_lines(kind, odds, value))
	if kind == "morale" and MoraleLuck.undead_ignore():
		lines.append(UIText.t("The undead ignore Morale."))
	return card("%s %+d" % [kind.capitalize(), value], AssetDB.get_texture(MoraleLuck.icon(kind, value)), lines)


# The chance of each size of a good morale or luck win (odds: of any), a line
# each. Past +3 some count double or triple (MoraleLuck.wins).
static func _win_lines(kind: String, odds: float, value: int) -> Array:
	var double := MoraleLuck.share("double_share", value)
	var triple := MoraleLuck.share("triple_share", value)
	var names := [UIText.t("Chance to strike twice: %d%%"), UIText.t("Chance to strike 3 times: %d%%"),
			UIText.t("Chance to strike 4 times: %d%%")] if kind == "morale" else [UIText.t("Chance of double damage: %d%%"),
			UIText.t("Chance of triple damage: %d%%"), UIText.t("Chance of quad damage: %d%%")]
	var shares := [1.0 - double - triple, double, triple]
	var lines: Array = []
	for i in shares.size():
		if shares[i] > 0.0:
			lines.append(String(names[i]) % roundi(odds * float(shares[i]) * 100.0))
	return lines


## A resource: how much is owned, and where it comes from.
static func resource(resource_id: String) -> HommWindow:
	return card(resource_id.capitalize(), AssetDB.get_texture("ui/resource/" + resource_id),
			[[UIText.t("In your Town"), str(int(SaveData.resources().get(resource_id, 0)))],
			UIText.t("Found in piles on the map."), UIText.t("Spent on buildings in your Town.")])
