class_name ForgeWindow
extends Control
## The Artifact Forge of a Town (docs/ULTIMATE-PLAN.md), opened outside a run
## from the Artifacts screen or the Town's Blacksmith. On the left, the Town's
## plain artifacts; picking them lays them on the anvil on the right, which
## shows the Twinfact or Quarterfact they would make, what it gives and what it
## costs. Under the collection: the combination artifacts that can be forged
## from their parts (free, as in HoMM3), and the Town's Ultimate Artifacts, which
## can only be trashed. Until Ultimate's Forge is unlocked only the combination
## artifacts can be forged here, and nothing of the rest shows: no anvil, no
## Forge or Trash Artifact button, no word of more to come.
## Right of the window stands the list of combination artifacts: each as part + part = whole, the parts in the Town's collection
## bright and framed, the others dimmed; it scrolls when it is long.

signal closed

const HERO_SCREEN := preload("res://ui/hero_screen.gd")
const SIZE := Vector2(760, 550)
## How wide the window is until Ultimate's Forge is unlocked: the collection
## and the combination artifacts only, with no room left for an anvil.
const NARROW := 382.0
## Its places are in data/window_layouts.json (WindowLayout), window "forge".
const LAYOUT := "forge"

static var TITLE: Rect2:
	get: return WindowLayout.rect(LAYOUT, "title")
const FIGURE_ART := "ui/hero_screen"
## An empty box of the hero screen's, drawn behind each artifact.
const BOX_REGION := Rect2(318, 135, 44, 44)
static var GRID_AT: Vector2:
	get: return WindowLayout.point(LAYOUT, "grid_at")
const GRID_COLUMNS := 7
const GRID_ROWS := 5
const GRID_STEP := 46.0
static var COUNT: Rect2:
	get: return WindowLayout.rect(LAYOUT, "count")
static var PAGE_BACK: Rect2:
	get: return WindowLayout.rect(LAYOUT, "page_back")
static var PAGE_LINE: Rect2:
	get: return WindowLayout.rect(LAYOUT, "page_line")
static var PAGE_ON: Rect2:
	get: return WindowLayout.rect(LAYOUT, "page_on")
static var COMBINATION_LINE: Rect2:
	get: return WindowLayout.rect(LAYOUT, "combination_line")
static var COMBINATION_AT: Vector2:
	get: return WindowLayout.point(LAYOUT, "combination_at")
static var OWNED_LINE: Rect2:
	get: return WindowLayout.rect(LAYOUT, "owned_line")
static var OWNED_AT: Vector2:
	get: return WindowLayout.point(LAYOUT, "owned_at")
const ROW_SLOTS := 7
## The two rows under the collection; a row with more than ROW_SLOTS has two
## small arrows at the end of its line and moves with them or the mouse wheel.
const COMBINATION_ROW := "combination"
const OWNED_ROW := "owned"
static var ROW_ARROW: Vector2:
	get: return WindowLayout.point(LAYOUT, "row_arrow")
static var TRASH: Rect2:
	get: return WindowLayout.rect(LAYOUT, "trash")
## The anvil, right of the collection.
static var KIND_AT: Vector2:
	get: return WindowLayout.point(LAYOUT, "kind_at")
static var KIND_SIZE: Vector2:
	get: return WindowLayout.size(LAYOUT, "kind_size")
const KIND_STEP := 186.0
static var PARTS_MIDDLE: Vector2:
	get: return WindowLayout.point(LAYOUT, "parts_middle")
const PARTS_STEP := 52.0
static var HINT: Rect2:
	get: return WindowLayout.rect(LAYOUT, "hint")
## The forged artifact's picture stands where the hint was: the hint only shows
## while parts are missing. Under it the kind and each part on a line of its
## own, five lines for a Quarterfact.
static var PREVIEW: Rect2:
	get: return WindowLayout.rect(LAYOUT, "preview")
static var NAME: Rect2:
	get: return WindowLayout.rect(LAYOUT, "name")
static var EFFECTS: Rect2:
	get: return WindowLayout.rect(LAYOUT, "effects")
static var COST: Rect2:
	get: return WindowLayout.rect(LAYOUT, "cost")
static var STATE: Rect2:
	get: return WindowLayout.rect(LAYOUT, "state")
static var FORGE: Rect2:
	get: return WindowLayout.rect(LAYOUT, "forge")
static var EXIT: Rect2:
	get: return WindowLayout.rect(LAYOUT, "exit")
static var STATUS: Rect2:
	get: return WindowLayout.rect(LAYOUT, "status")
const PICK_HINT := "Only plain artifacts of one slot can be forged together"
## In the title's row, over the collection: shows one slot's artifacts at a time.
static var FILTER_BUTTON: Rect2:
	get: return WindowLayout.rect(LAYOUT, "filter_button")
const FILTER_ALL := ""
## In the window's top right corner: folds the list of combination artifacts
## out beside the window and back in. Pressed, with the list out, at first;
## the choice is kept between visits, in Settings. Its right edge is the OK button's.
static var RECIPES_BUTTON: Vector2:
	get: return WindowLayout.size(LAYOUT, "recipes_button")
const RECIPES_BUTTON_TOP := 10.0
const RECIPES_BUTTON_TEXT := "Combinations"
## The length of a dot in the frame round a worn artifact.
const WORN_DASH := 3.0
## Pandora's Box, on the buttons that open the Forge once Quarterfacts can be
## forged: the box itself, without the shadow beside it.
const PANDORA_ART := "ui/forge/pandoras_box"
const PANDORA_REGION := Rect2(32, 0, 32, 32)
## The list of combination artifacts beside the window.
const RECIPES_WIDTH := 330.0
const RECIPES_GAP := 8
static var RECIPE_ICON: Vector2:
	get: return WindowLayout.size(LAYOUT, "recipe_icon")

## For tests: the boxes now shown, by what they hold.
var collection_spots: Dictionary[String, ChoiceIcon] = {}
var part_spots: Array[ChoiceIcon] = []
var combination_spots: Dictionary[String, ChoiceIcon] = {}
## The arrows of rows with more than fit: "combination_back", "owned_on" and so on.
var row_arrows: Dictionary[String, HommButton] = {}
var owned_spots: Dictionary[String, ChoiceIcon] = {}
## The dotted frames round artifacts a preset wears.
var worn_marks: Array[Control] = []
## The list of combination artifacts, and for each its parts' pictures by part
## id: bright (modulate white) when the Town has the part.
var recipes: PanelContainer
## Folds `recipes` out and in; pressed while it is out.
var recipes_button: HommButton
var recipe_parts: Dictionary[String, Dictionary] = {}
var kind_buttons: Dictionary[String, HommButton] = {}
var forge_button: HommButton
var trash_button: HommButton
var exit_button: HommButton
## Steps through the slots: the collection shows only that slot's artifacts.
## Null until Ultimate's Forge is unlocked.
var filter_button: HommButton
## The slot shown, or FILTER_ALL for every artifact.
var slot_filter := FILTER_ALL
## What the anvil says about the parts on it, for tests.
var state_text := ""
## The Town whose collection is forged from; set before it is added.
var town_id := ""
## TWIN or QUARTER: what the anvil makes.
var kind := ArtifactForge.TWIN
## The artifacts on the anvil, in the order picked.
var chosen: Array[String] = []
## The Ultimate Artifact picked to trash, or "".
var selected := ""
## Open while asking to forge a combination artifact or to trash.
var question: HommDialog
## Playing while artifacts just forged fly together; null otherwise.
var forging: ForgeAnimation

var _window: ArtWindow
var _dynamic: Control
var _recipe_list: VBoxContainer
var _page := 0
## The first artifact shown in each row that holds more than fit.
var _row_from: Dictionary[String, int] = {}


## Whether a Town has a Forge to open: Ultimate's is unlocked, or it holds a
## combination artifact or every part of one.
static func available(of_town: String) -> bool:
	if Ultimate.is_unlocked(ArtifactForge.UNLOCKS[ArtifactForge.TWIN]):
		return true
	var owned := SaveData.artifacts(of_town)
	return ArtifactManager.all().any(func(artifact: Dictionary) -> bool:
		return not artifact.get("parts", []).is_empty() \
				and (owned.has(artifact["id"]) or ArtifactManager.can_forge(artifact["id"], owned)))


## Puts Pandora's Box on a button that opens the Forge, once Quarterfacts are
## unlocked; before that the button is left plain.
static func mark_button(button: HommButton) -> void:
	if not ArtifactForge.is_open(ArtifactForge.QUARTER) or not AssetDB.has_texture(PANDORA_ART):
		return
	var box := AtlasTexture.new()
	box.atlas = AssetDB.get_texture(PANDORA_ART)
	box.region = PANDORA_REGION
	button.icon = box
	button.expand_icon = true


# Lays out the window (narrow before Ultimate's Forge), the list of
# combinations beside it, the buttons and the parts that change (_refresh).
func _ready() -> void:
	var center := UIKit.center_window(self, false)
	var extent := Vector2(SIZE.x if ArtifactForge.is_open(ArtifactForge.TWIN) else NARROW, SIZE.y)
	_window = ArtWindow.new("", extent)
	var side_by_side := HBoxContainer.new()
	side_by_side.add_theme_constant_override("separation", RECIPES_GAP)
	center.add_child(side_by_side)
	side_by_side.add_child(_window)
	recipes = _recipes_panel(extent.y)
	side_by_side.add_child(recipes)
	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel", theme.get_stylebox("panel", "HommPanel"))
	panel.size = extent
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_window.add_child(panel)
	if ArtifactForge.is_open(ArtifactForge.TWIN):
		_window.label(Rect2(TITLE.position, Vector2(extent.x, TITLE.size.y)),
				UIText.t("%s Artifact Forge") % ArtifactManager.town_name(town_id), &"HommTitle")
	else:
		# The narrow window has no room for the whole title beside the button.
		var room := extent.x - SIZE.x + EXIT.end.x - RECIPES_BUTTON.x - FILTER_BUTTON.position.x
		_window.label(Rect2(FILTER_BUTTON.position.x, TITLE.position.y, room, TITLE.size.y),
				"%s Forge" % ArtifactManager.town_name(town_id), &"HommTitle")
	var kinds: Array = ArtifactForge.PARTS.keys()
	for i in kinds.size():
		var of: String = kinds[i]
		var button := _text_button(ArtifactForge.NAMES[of], Rect2(KIND_AT + Vector2(i * KIND_STEP, 0), KIND_SIZE),
				UIText.t("%s: %d artifacts of one slot in one, each working in full")
				% [ArtifactForge.NAMES[of], int(ArtifactForge.PARTS[of])])
		button.toggle_mode = true
		button.pressed.connect(set_kind.bind(of))
		kind_buttons[of] = button
	forge_button = _text_button("Forge", FORGE, UIText.t("Forge the artifacts on the anvil into one"))
	forge_button.pressed.connect(forge)
	if ArtifactForge.is_open(ArtifactForge.TWIN):
		filter_button = _text_button("", FILTER_BUTTON, UIText.t("Show the artifacts of one slot at a time"))
		filter_button.pressed.connect(next_filter)
		filter_button.gui_input.connect(_on_filter_input)
	var right := extent.x - SIZE.x + EXIT.end.x
	recipes_button = _text_button(RECIPES_BUTTON_TEXT,
			Rect2(Vector2(right - RECIPES_BUTTON.x, RECIPES_BUTTON_TOP), RECIPES_BUTTON),
			UIText.t("Show or hide the list of combination artifacts"))
	recipes_button.toggle_mode = true
	recipes_button.toggled.connect(show_recipes)
	show_recipes(Settings.forge_combinations_shown)
	trash_button = _text_button(UIText.t("Trash Artifact"), TRASH, UIText.t("Destroy the picked Ultimate Artifact, parts and all"))
	trash_button.pressed.connect(ask_trash)
	exit_button = _text_button("OK", Rect2(Vector2(extent.x - SIZE.x + EXIT.position.x, EXIT.position.y), EXIT.size),
			UIText.t("Leave the Forge"))
	exit_button.pressed.connect(func() -> void: closed.emit())
	_dynamic = Control.new()
	_dynamic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_window.add_child(_dynamic)
	_window.status_bar(Rect2(STATUS.position, Vector2(extent.x - STATUS.position.x * 2.0, STATUS.size.y)))
	_refresh()
	exit_button.grab_focus()


## Folds the list of combination artifacts out beside the window, or back in.
func show_recipes(out: bool) -> void:
	recipes.visible = out
	recipes_button.set_pressed_no_signal(out)
	if Settings.forge_combinations_shown != out:
		Settings.forge_combinations_shown = out
		SaveData.save_settings()


## The mouse wheel over the collection turns its pages, and over a row
## of combination or Ultimate Artifacts with more than fit moves along it.
func _input(event: InputEvent) -> void:
	var wheel := event as InputEventMouseButton
	if wheel == null or not wheel.pressed or not wheel.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		return
	var step := -1 if wheel.button_index == MOUSE_BUTTON_WHEEL_UP else 1
	if question != null or forging != null:
		return
	var origin := _window.global_position
	var at := wheel.global_position
	var row := Vector2(ROW_SLOTS * GRID_STEP, GRID_STEP)
	if Rect2(origin + GRID_AT, Vector2(GRID_COLUMNS, GRID_ROWS) * GRID_STEP).has_point(at):
		turn_page(step)
	elif Rect2(origin + COMBINATION_LINE.position, row + Vector2(0, COMBINATION_LINE.size.y)).has_point(at):
		move_row(COMBINATION_ROW, step)
	elif Rect2(origin + OWNED_LINE.position, row + Vector2(0, OWNED_LINE.size.y)).has_point(at):
		move_row(OWNED_ROW, step)
	else:
		return
	get_viewport().set_input_as_handled()


## To the next page of the collection (1) or the one before (-1), if there is one.
func turn_page(step: int) -> void:
	_page = maxi(_page + step, 0)
	_refresh()


## The page of the collection shown, from 0.
func page() -> int:
	return _page


## Moves a row with more artifacts than fit (COMBINATION_ROW, OWNED_ROW) one
## along (1) or back (-1).
func move_row(row: String, step: int) -> void:
	_row_from[row] = maxi(int(_row_from.get(row, 0)) + step, 0)
	_refresh()


## The first artifact shown in a row, from 0.
func row_from(row: String) -> int:
	return int(_row_from.get(row, 0))


# Escape leaves.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()


## Twinfact or Quarterfact; parts beyond what it holds come off the anvil.
func set_kind(of: String) -> void:
	if not ArtifactForge.is_open(of):
		_refresh()
		return
	kind = of
	chosen.resize(mini(chosen.size(), int(ArtifactForge.PARTS[of])))
	_refresh()


## Lays one of the Town's artifacts on the anvil, if it may go with those there.
func add_part(artifact_id: String) -> void:
	if can_add(artifact_id):
		chosen.append(artifact_id)
		_refresh()


## Takes an artifact back off the anvil.
func remove_part(artifact_id: String) -> void:
	chosen.erase(artifact_id)
	_refresh()


## Whether the artifact may go on the anvil now: plain and working, not there
## already, worn in the same slot as those there, not held by the presets that
## wear it, and there is room.
func can_add(artifact_id: String) -> bool:
	if not ArtifactForge.is_open(kind) or artifact_id in chosen \
			or chosen.size() >= int(ArtifactForge.PARTS[kind]) or not ArtifactForge.can_be_part(artifact_id) \
			or int(SaveData.artifacts(town_id).get(artifact_id, 0)) < 1 or is_held_by_preset(artifact_id):
		return false
	return chosen.is_empty() or ArtifactManager.find(chosen[0])["slot"] == ArtifactManager.find(artifact_id)["slot"]


## The Town's presets that wear the artifact, counted from 1.
func worn_in(artifact_id: String) -> Array[int]:
	var result: Array[int] = []
	for i in SaveData.ARTIFACT_PRESETS:
		if artifact_id in SaveData.artifact_preset(town_id, i):
			result.append(i + 1)
	return result


## Whether forging the artifact would leave a preset without its copy: as many
## presets wear it as the Town has copies. Such an artifact has a yellow dotted frame in the
## collection and stays off the anvil until it is taken off.
func is_held_by_preset(artifact_id: String) -> bool:
	var worn := worn_in(artifact_id).size()
	return worn > 0 and worn >= int(SaveData.artifacts(town_id).get(artifact_id, 0))


## The slots the filter steps through: every slot the collection has an artifact
## of, in artifacts.json's order, after FILTER_ALL.
func filters() -> Array[String]:
	var slot_order: Variant = JsonFile.cached_field(ArtifactManager.PATH, "slots")
	var result: Array[String] = [FILTER_ALL]
	var owned := SaveData.artifacts(town_id)
	for slot: String in slot_order.keys() if slot_order is Dictionary else []:
		if owned.keys().any(func(id: String) -> bool:
				return not ArtifactForge.is_forged(id) and ArtifactManager.find(id).get("slot", "") == slot):
			result.append(slot)
	return result


## Shows the next slot's artifacts only; after the last, all again. A step
## of -1 goes the other way (right-click on the filter button).
func next_filter(step := 1) -> void:
	var all := filters()
	slot_filter = all[posmod(all.find(slot_filter) + step, all.size())]
	_page = 0
	_refresh()


# Right-click on the filter button steps back through the slots.
func _on_filter_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_RIGHT:
		AudioDB.play_sfx("sfx/button")
		next_filter(-1)
		filter_button.accept_event()


## Forges what is on the anvil. Returns the new item's id, or "".
func forge() -> String:
	if chosen.size() != int(ArtifactForge.PARTS[kind]):
		return ""
	var parts := chosen.duplicate()
	var from: Array = part_spots.map(func(spot: ChoiceIcon) -> Vector2: return spot.position)
	var id := ArtifactForge.forge(town_id, chosen)
	if not id.is_empty():
		AudioDB.play_sfx("sfx/build")
		chosen.clear()
		selected = id
	_refresh()
	if not id.is_empty() and from.size() == parts.size():
		_show_forging(parts, from, id)
	return id


# The parts crash into each other where the new item's picture was shown, with a
# spell's blast over them; two Heroes cast for a Quarterfact.
func _show_forging(parts: Array, from: Array, id: String) -> void:
	if forging != null:
		forging.queue_free()
	forging = ForgeAnimation.new(parts, from, PREVIEW.get_center(), id,
			town_id if ArtifactForge.kind(id) == ArtifactForge.QUARTER else "")
	forging.finished.connect(func() -> void: forging = null)
	_window.add_child(forging)


## Combination artifacts whose every part is in the collection.
func forgeable() -> Array[String]:
	var owned := SaveData.artifacts(town_id)
	var result: Array[String] = []
	for artifact: Dictionary in ArtifactManager.all():
		if ArtifactManager.can_forge(artifact["id"], owned):
			result.append(artifact["id"])
	return result


## Every combination artifact of the game that isn't switched off, as
## ArtifactManager lists them.
static func combinations() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for artifact: Dictionary in ArtifactManager.all():
		if not (artifact.get("parts", []) as Array).is_empty() and ArtifactManager.is_offered(artifact):
			result.append(artifact)
	return result


# The framed list right of the window; _build_recipes fills it.
func _recipes_panel(height: float) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", theme.get_stylebox("panel", "HommPanel"))
	panel.custom_minimum_size = Vector2(RECIPES_WIDTH, height)
	var margin := MarginContainer.new()
	for side: String in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	panel.add_child(margin)
	var column := VBoxContainer.new()
	margin.add_child(column)
	var title := Label.new()
	title.text = UIText.t("Combination Artifacts")
	title.theme_type_variation = &"HommTitle"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var hint := Label.new()
	hint.text = UIText.t("Framed parts are in this Town's collection.")
	hint.theme_type_variation = &"HommOutlinedLabel"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(hint)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_recipe_list = VBoxContainer.new()
	_recipe_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_recipe_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_recipe_list)
	return panel


# Each combination artifact: its name with how many parts the Town has, then
# part + part = whole. Those with the most parts in hand come first.
func _build_recipes() -> void:
	for child in _recipe_list.get_children():
		_recipe_list.remove_child(child)
		child.queue_free()
	recipe_parts.clear()
	var owned := SaveData.artifacts(town_id)
	var has := func(id: String) -> bool: return int(owned.get(id, 0)) > 0
	var share := func(artifact: Dictionary) -> float:
		var parts: Array = artifact["parts"]
		return float(parts.filter(has).size()) / parts.size()
	var all := combinations()
	var order := all.duplicate()
	all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if share.call(a) != share.call(b):
			return share.call(a) > share.call(b)
		return order.find(a) < order.find(b))
	var gold: Color = theme.get_color("font_color", "HommHeading")
	for artifact: Dictionary in all:
		var parts: Array = artifact["parts"]
		var block := VBoxContainer.new()
		var title := Label.new()
		title.text = "%s (%d of %d)" % [artifact["name"], parts.filter(has).size(), parts.size()]
		title.theme_type_variation = &"HommOutlinedLabel"
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if parts.all(has):
			title.add_theme_color_override("font_color", gold)
		block.add_child(title)
		var row := HFlowContainer.new()
		row.add_theme_constant_override("h_separation", 2)
		var pictures := {}
		for i in parts.size():
			if i > 0:
				row.add_child(_recipe_sign("+"))
			pictures[parts[i]] = _recipe_icon(parts[i], has.call(parts[i]), gold)
			row.add_child(pictures[parts[i]])
		row.add_child(_recipe_sign("="))
		row.add_child(_recipe_icon(artifact["id"], has.call(artifact["id"]), gold))
		# A pixel of room on the left, where the list's edge would cut the first
		# picture's frame.
		var inset := MarginContainer.new()
		inset.add_theme_constant_override("margin_left", 1)
		inset.add_child(row)
		block.add_child(inset)
		_recipe_list.add_child(block)
		recipe_parts[artifact["id"]] = pictures


# The + or = between a recipe's pictures.
func _recipe_sign(text: String) -> Label:
	var sign_label := Label.new()
	sign_label.text = text
	sign_label.theme_type_variation = &"HommOutlinedLabel"
	sign_label.custom_minimum_size.y = RECIPE_ICON.y
	sign_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return sign_label


# An artifact's picture in a recipe: bright in a gold frame when the Town has
# it, dimmed when not. Pointing at it names it; right-click tells about it.
func _recipe_icon(id: String, have: bool, frame: Color) -> TextureRect:
	var data := ArtifactManager.find(id)
	var art := ArtifactForge.ART + id
	var icon := TextureRect.new()
	icon.texture = AssetDB.get_texture(art)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = RECIPE_ICON
	icon.tooltip_text = "%s: %s" % [data.get("name", id), UIText.t("in the collection") if have else UIText.t("not found yet")]
	icon.mouse_filter = Control.MOUSE_FILTER_STOP
	icon.modulate = Color.WHITE if have else theme.get_color("lobby_unused", "UIKit")
	InfoPopup.attach(icon, InfoCards.artifact.bind(id))
	if have:
		var border := ReferenceRect.new()
		border.border_color = frame
		border.border_width = 1.0
		border.editor_only = false
		border.mouse_filter = Control.MOUSE_FILTER_IGNORE
		border.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		icon.add_child(border)
	return icon


## The question before forging: an artifact's name and its parts' names.
static func forge_question(made: String, parts: Array) -> String:
	return UIText.t("Forge the %s from the\n%s\nOne copy of each is destroyed.") % [made, UIKit.listed(parts, "?")]


## Asks, then forges a combination artifact from its parts.
func ask_combination(artifact_id: String) -> HommDialog:
	var data := ArtifactManager.find(artifact_id)
	var parts: Array = data["parts"].map(func(part: String) -> String: return ArtifactManager.find(part)["name"])
	var text := forge_question(data["name"], parts)
	var worn := _worn_parts(data["parts"])
	if not worn.is_empty():
		text += "\n\n" + worn
	question = HommDialog.new("", text)
	question.confirmed.connect(forge_combination.bind(artifact_id))
	question.tree_exited.connect(func() -> void: question = null)
	add_child(question)
	return question


# The parts whose last free copy a preset wears, under each preset: "Preset 1
# wears:", then "Ring of Life, ..."; "" when forging takes none of those worn.
func _worn_parts(parts: Array) -> String:
	var held := parts.filter(is_held_by_preset)
	var lines: Array[String] = []
	for preset in range(1, SaveData.ARTIFACT_PRESETS + 1):
		var worn := held.filter(func(part: String) -> bool: return preset in worn_in(part))
		if not worn.is_empty():
			lines.append(UIText.t("Preset %d wears:") % preset + "\n"
					+ UIKit.listed(worn.map(func(part: String) -> String: return ArtifactManager.find(part)["name"])))
	return "\n".join(lines)


## Forges a combination artifact from one copy of each part.
func forge_combination(artifact_id: String) -> void:
	if SaveData.forge_artifact(town_id, artifact_id):
		AudioDB.play_sfx("sfx/creature_bank")
		chosen.clear()
	_refresh()


## Picks one of the Town's Ultimate Artifacts, to trash it; again to let go.
func select(artifact_id: String) -> void:
	selected = "" if selected == artifact_id else artifact_id
	_refresh()


## Asks, then destroys the picked Ultimate Artifact.
func ask_trash() -> HommDialog:
	if not ArtifactForge.owned(town_id).has(selected):
		return null
	question = HommDialog.new("", UIText.t("Destroy the %s? It can't be taken apart: its artifacts are lost with it.")
			% ArtifactManager.find(selected)["name"])
	question.confirmed.connect(trash)
	question.tree_exited.connect(func() -> void: question = null)
	add_child(question)
	return question


## Destroys the picked Ultimate Artifact.
func trash() -> void:
	if ArtifactForge.trash(town_id, selected):
		AudioDB.play_sfx("sfx/button")
	selected = ""
	_refresh()


# Draws everything that changes afresh, after dropping what no longer holds:
# a kind not unlocked, a pick or a part gone.
func _refresh() -> void:
	# The keyboard stays at its box, drawn afresh.
	var focused := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var focused_at := Vector2.INF
	if focused != null and focused.get_parent() == _dynamic:
		focused_at = focused.position
		focused.release_focus()
	for child in _dynamic.get_children():
		child.queue_free()
	collection_spots.clear()
	part_spots.clear()
	combination_spots.clear()
	row_arrows.clear()
	owned_spots.clear()
	worn_marks.clear()
	if not ArtifactForge.is_open(kind):
		kind = ArtifactForge.TWIN
	if not ArtifactForge.owned(town_id).has(selected):
		selected = ""
	# A part forged away or trashed elsewhere leaves the anvil.
	var owned := SaveData.artifacts(town_id)
	chosen.assign(chosen.filter(func(id: String) -> bool: return int(owned.get(id, 0)) > 0))
	# Only the kinds unlocked have a button, and they stand centred over the anvil.
	var open: Array = kind_buttons.keys().filter(func(of: String) -> bool: return ArtifactForge.is_open(of))
	for of: String in kind_buttons:
		var button := kind_buttons[of]
		button.visible = of in open
		button.set_enabled(of in open)
		button.set_pressed_no_signal(of == kind and of in open)
		if of in open:
			var along := open.find(of) - (open.size() - 1) / 2.0
			button.position.x = roundf(PARTS_MIDDLE.x + along * KIND_STEP - KIND_SIZE.x / 2.0)
	if filter_button != null:
		if not slot_filter in filters():
			slot_filter = FILTER_ALL
		filter_button.text = "Filter: %s" % ("All" if slot_filter == FILTER_ALL else slot_filter.capitalize())
	_build_collection()
	_build_rows()
	_build_anvil()
	_build_recipes()
	trash_button.set_enabled(not selected.is_empty())
	var boxes := _dynamic.get_children().filter(func(child: Node) -> bool:
		return child is HommButton and not child.is_queued_for_deletion())
	var to: Array = boxes.filter(func(box: HommButton) -> bool: return box.position == focused_at)
	UIKit.refocus(self, to + [owned_spots.get(selected)] + boxes + [exit_button])


# Each artifact of the Town once but its Ultimate Artifacts, which have their
# own row: by slot, then dearest first. Combination artifacts are shown too,
# though they can't go on the anvil (show all artifacts).
func _plain() -> Array[String]:
	var owned := SaveData.artifacts(town_id)
	var slot_order: Variant = JsonFile.cached_field(ArtifactManager.PATH, "slots")
	var slots: Array = slot_order.keys() if slot_order is Dictionary else []
	var ids: Array = owned.keys().filter(func(id: String) -> bool:
		var data := ArtifactManager.find(id)
		return not ArtifactForge.is_forged(id) and not data.is_empty() \
				and (slot_filter == FILTER_ALL or data["slot"] == slot_filter))
	ids.sort_custom(func(a: String, b: String) -> bool:
		var data_a := ArtifactManager.find(a)
		var data_b := ArtifactManager.find(b)
		if data_a["slot"] != data_b["slot"]:
			return slots.find(data_a["slot"]) < slots.find(data_b["slot"])
		if _cost(data_a) != _cost(data_b):
			return _cost(data_a) > _cost(data_b)
		return a < b)
	var result: Array[String] = []
	result.assign(ids)
	return result


# A page of the collection's boxes, each saying why it can or can't go on the
# anvil, with the page line and its arrows. Until Ultimate's Forge is unlocked
# there is no anvil, and nothing here may hint at one.
func _build_collection() -> void:
	var anvil := ArtifactForge.is_open(kind)
	var all := _plain()
	var owned := SaveData.artifacts(town_id)
	var per_page := GRID_COLUMNS * GRID_ROWS
	var pages := maxi(ceili(all.size() / float(per_page)), 1)
	_page = clampi(_page, 0, pages - 1)
	for i in per_page:
		var at := GRID_AT + Vector2(i % GRID_COLUMNS, floorf(i / float(GRID_COLUMNS))) * GRID_STEP
		_box_back(at)
		var index := _page * per_page + i
		if index >= all.size():
			continue
		var id := all[index]
		var data := ArtifactManager.find(id)
		var number := int(owned[id])
		var hint: String = data["name"]
		if number > 1:
			hint += " (%d copies)" % number
		var action := func() -> void: pass
		if id in chosen:
			hint += UIText.t(": on the anvil; click to take back")
			action = remove_part.bind(id)
		elif can_add(id):
			hint += UIText.t(": click to lay on the anvil")
			action = add_part.bind(id)
		elif not anvil:
			pass
		elif not (data.get("parts", []) as Array).is_empty():
			hint += UIText.t(": a combination artifact; only plain artifacts can be forged together")
		elif not ArtifactForge.can_be_part(id):
			hint += UIText.t(": not in the game yet")
		elif is_held_by_preset(id):
			hint += UIText.t(": take it off to forge it")
		elif not chosen.is_empty() and data["slot"] != ArtifactManager.find(chosen[0])["slot"]:
			hint += UIText.t(": worn in another slot than those on the anvil")
		if not worn_in(id).is_empty():
			hint += UIText.t(". Currently worn in Preset %s") % " and ".join(worn_in(id).map(
					func(number: int) -> String: return str(number)))
		var spot := _spot(Rect2(at, HERO_SCREEN.SLOT), id, hint, action)
		if anvil and not can_add(id):
			spot.modulate.a = 0.4
		if anvil and is_held_by_preset(id):
			_mark_worn(Rect2(at, HERO_SCREEN.SLOT))
		if number > 1:
			_label(Rect2(at + COUNT.position, COUNT.size), str(number), HORIZONTAL_ALIGNMENT_RIGHT)
		collection_spots[id] = spot
	if all.is_empty():
		_label(PAGE_LINE, UIText.t("Artifacts found in runs are kept here"))
		return
	_label(PAGE_LINE, UIText.t("Page %d of %d") % [_page + 1, pages])
	var back := _text_button("<", PAGE_BACK, UIText.t("Previous page"), _dynamic)
	back.set_enabled(_page > 0)
	back.pressed.connect(turn_page.bind(-1))
	var on := _text_button(">", PAGE_ON, UIText.t("Next page"), _dynamic)
	on.set_enabled(_page < pages - 1)
	on.pressed.connect(turn_page.bind(1))


# The combination artifacts that can be forged now, and the Ultimate Artifacts.
func _build_rows() -> void:
	var ready := forgeable()
	_label(COMBINATION_LINE, UIText.t("Combination artifacts to forge:") if not ready.is_empty()
			else UIText.t("Collect every part of a combination artifact to forge it"), HORIZONTAL_ALIGNMENT_LEFT)
	var first := _row_start(COMBINATION_ROW, ready.size(), COMBINATION_LINE)
	for i in mini(ready.size(), ROW_SLOTS):
		var at := COMBINATION_AT + Vector2(i * GRID_STEP, 0)
		var ready_id := ready[first + i]
		_box_back(at)
		combination_spots[ready_id] = _spot(Rect2(at, HERO_SCREEN.SLOT), ready_id,
				UIText.t("Forge the %s from its parts") % ArtifactManager.find(ready_id)["name"],
				ask_combination.bind(ready_id))
	var forged := ArtifactForge.owned(town_id)
	var ids: Array = forged.keys()
	ids.sort()
	_label(OWNED_LINE, UIText.t("Ultimate Artifacts:") if not ids.is_empty()
			else (UIText.t("No Ultimate Artifacts forged yet") if ArtifactForge.is_open(ArtifactForge.TWIN) else ""),
			HORIZONTAL_ALIGNMENT_LEFT)
	first = _row_start(OWNED_ROW, ids.size(), OWNED_LINE)
	for i in mini(ids.size(), ROW_SLOTS):
		var id: String = ids[first + i]
		var at := OWNED_AT + Vector2(i * GRID_STEP, 0)
		_box_back(at)
		var number := int(forged[id])
		var spot := _spot(Rect2(at, HERO_SCREEN.SLOT), id, UIText.t("%s%s: click to pick, then Trash Artifact")
				% [ArtifactManager.find(id)["name"], " (%d copies)" % number if number > 1 else ""], select.bind(id))
		if id == selected:
			# The frame stays on the picked one when the focus moves on.
			spot.focus_exited.connect(func() -> void: spot.set_chosen.call_deferred(true))
			spot.set_chosen(true)
		if number > 1:
			_label(Rect2(at + COUNT.position, COUNT.size), str(number), HORIZONTAL_ALIGNMENT_RIGHT)
		owned_spots[id] = spot


# Where a row of `count` artifacts starts now, kept within what there is; with
# more than fit, two arrows at the end of the row's line move it.
func _row_start(row: String, count: int, line: Rect2) -> int:
	var last := maxi(count - ROW_SLOTS, 0)
	var first := clampi(int(_row_from.get(row, 0)), 0, last)
	_row_from[row] = first
	if last == 0:
		return 0
	var right := GRID_AT.x + ROW_SLOTS * GRID_STEP - (GRID_STEP - HERO_SCREEN.SLOT.x)
	for step: int in [-1, 1]:
		var at := Vector2(right - ROW_ARROW.x * (2 if step < 0 else 1), line.position.y)
		var arrow := _text_button("<" if step < 0 else ">", Rect2(at, ROW_ARROW),
				UIText.t("%d to %d of %d") % [first + 1, first + ROW_SLOTS, count], _dynamic)
		arrow.set_enabled(first > 0 if step < 0 else first < last)
		arrow.pressed.connect(move_row.bind(row, step))
		row_arrows[row + ("_back" if step < 0 else "_on")] = arrow
	return first


# The anvil: its boxes, the cost, and once full what it would make and whether
# it can be forged.
func _build_anvil() -> void:
	state_text = ""
	forge_button.set_enabled(false)
	var unlocked := ArtifactForge.is_open(ArtifactForge.TWIN)
	forge_button.visible = unlocked
	trash_button.visible = unlocked
	if not unlocked:
		return
	var room := int(ArtifactForge.PARTS[kind])
	for i in room:
		var at := (PARTS_MIDDLE + Vector2((i - (room - 1) / 2.0) * PARTS_STEP - HERO_SCREEN.SLOT.x / 2.0, 0)).round()
		_box_back(at)
		if i < chosen.size():
			part_spots.append(_spot(Rect2(at, HERO_SCREEN.SLOT), chosen[i],
					UIText.t("%s: click to take back") % ArtifactManager.find(chosen[i])["name"], remove_part.bind(chosen[i])))
	var cost := ArtifactForge.cost(room)
	var gold := int(cost.get("gold", 0))
	var cost_line := _label(COST, UIText.t("Cost: %d Gold. You have %d") % [gold, int(SaveData.resources().get("gold", 0))])
	if not TownRules.missing_resources(cost).is_empty():
		cost_line.add_theme_color_override("font_color", theme.get_color("town_unaffordable", "UIKit"))
	if chosen.size() < room:
		_label(HINT, UIText.t(PICK_HINT) if chosen.is_empty() else UIText.t("%d more to pick") % (room - chosen.size()))
		return
	var id := ArtifactForge.forged_id(chosen)
	var preview := TextureRect.new()
	preview.texture = AssetDB.get_texture(ArtifactForge.ART + id)
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	preview.position = PREVIEW.position
	preview.size = PREVIEW.size
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dynamic.add_child(preview)
	var lines: Array = ["%s of" % ArtifactForge.NAMES[kind]]
	lines.append_array(ArtifactForge.layout(id).map(func(part: String) -> String:
		return String(ArtifactManager.find(part).get("name", part))))
	_wrapped(NAME, "\n".join(lines))
	var effects := _wrapped(EFFECTS, "\n".join(InfoCards.artifact_lines(id)))
	state_text = ArtifactForge.problem(town_id, chosen)
	if state_text.is_empty():
		state_text = UIText.t("Forging destroys one copy of each.\nA %s can't be taken apart again.") % ArtifactForge.NAMES[kind]
	# A long list of effects (a Quarterfact's) runs on over the cost and the
	# lines under it: those make way.
	var font := effects.get_theme_font("font")
	if font != null and font.get_multiline_string_size(effects.text, HORIZONTAL_ALIGNMENT_CENTER,
			EFFECTS.size.x, effects.get_theme_font_size("font_size")).y > EFFECTS.size.y:
		cost_line.visible = false
	else:
		_wrapped(STATE, state_text)
	forge_button.set_enabled(ArtifactForge.problem(town_id, chosen).is_empty())


# An artifact's box: its picture, hint, action and right-click card.
func _spot(rect: Rect2, id: String, hint: String, action: Callable) -> ChoiceIcon:
	var art := ArtifactForge.ART + id
	var picture: Texture2D = AssetDB.get_texture(art) if AssetDB.has_texture(art) else null
	var spot := ChoiceIcon.new(picture, rect.size, hint)
	spot.position = rect.position
	spot.focus_entered.connect(spot.set_chosen.bind(true))
	spot.focus_exited.connect(spot.set_chosen.bind(false))
	spot.pressed.connect(action)
	InfoPopup.attach(spot, InfoCards.artifact.bind(id))
	_dynamic.add_child(spot)
	return spot


# A yellow dotted frame round an artifact a preset wears: not to be forged.
func _mark_worn(rect: Rect2) -> void:
	var mark := Control.new()
	mark.position = rect.position
	mark.size = rect.size
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var yellow: Color = theme.get_color("town_focus", "UIKit")
	mark.draw.connect(func() -> void:
		var frame := Rect2(Vector2.ONE, mark.size - Vector2.ONE * 2.0)
		var corners := [frame.position, Vector2(frame.end.x, frame.position.y), frame.end,
				Vector2(frame.position.x, frame.end.y)]
		for i in corners.size():
			mark.draw_dashed_line(corners[i], corners[(i + 1) % corners.size()], yellow, 2.0, WORN_DASH, false))
	_dynamic.add_child(mark)
	worn_marks.append(mark)


# An empty box behind an artifact: the hero screen's, or a plain square.
func _box_back(at: Vector2) -> void:
	if AssetDB.has_texture(FIGURE_ART):
		var cut := AtlasTexture.new()
		cut.atlas = AssetDB.get_texture(FIGURE_ART)
		cut.region = BOX_REGION
		var back := TextureRect.new()
		back.texture = cut
		back.position = at
		back.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_dynamic.add_child(back)
		return
	var plain := ColorRect.new()
	plain.color = theme.get_color("dialog_dim", "UIKit")
	plain.position = at
	plain.size = HERO_SCREEN.SLOT
	plain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dynamic.add_child(plain)


# A label among the parts that change.
func _label(rect: Rect2, text: String, align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var line := _window.label(rect, text, &"HommOutlinedLabel", align)
	line.reparent(_dynamic)
	return line


# A label that wraps from the top of its box.
func _wrapped(rect: Rect2, text: String) -> Label:
	var line := _label(rect, text)
	line.clip_text = false
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	return line


# A button with words in a rect, on the window or the given parent.
func _text_button(text: String, rect: Rect2, hint: String, parent: Control = null) -> HommButton:
	var button := HommButton.new(text, hint)
	# The smaller minimum first, or the size is held at the usual one.
	button.custom_minimum_size = rect.size
	button.position = rect.position
	button.size = rect.size
	(parent if parent != null else _window).add_child(button)
	return button


# An artifact's cost, 0 for none.
func _cost(data: Dictionary) -> int:
	return int(data["cost"]) if data.get("cost") != null else 0
