extends Control
## The Tavern, opened from a built Tavern in the Town screen: the talk of the
## tables is of deeds to do. Pick one of the offered victory goals and whether
## it wins in place of surviving or as well, for the next run; or pay to hear of
## others (TavernGoals, data/tavern.json). Right-click a goal for its card. It
## also sets how many Months every run lasts. A random Hero is New Game's Hero
## pick's Random, not the Tavern's.

signal closed

const BOX := Vector2(74, 62)
const INTRO := "The tavern is loud with talk of great deeds. Choose one for your next venture, and how it shall win the day."
const MONTHS_TITLE := "How long every venture lasts:"
## A Months button's width: four in a row are as wide as the three buttons
## under them, so the window stays narrower than the Town screen.
const MONTH_WIDTH := 154.0
## Under the Months: a longer game is a harder one.
const MONTHS_HINT := "The longer the venture, the harder it gets: the creatures grow stronger every Week."

## By goal id, for tests.
var cards: Dictionary[String, ChoiceIcon] = {}
## By mode (TavernGoals.MODES).
var mode_buttons: Dictionary[String, HommButton] = {}
## By game length in Months (TavernGoals.month_choices).
var month_buttons: Dictionary[int, HommButton] = {}
var choose_button: HommButton
var reroll_button: HommButton
var exit_button: HommButton
var selected := ""
## The Town whose Tavern this is: with its Grail building, Find the Grail is
## worded for the Artifact hunt its Heroes' runs go on, and with no Hero left to
## free, no Prison goal is offered. Set before adding.
var town_id := ""
## As well as surviving unless another is picked.
var mode := TavernGoals.ALSO

var _window: HommWindow
var _cards_row: HBoxContainer
var _goal_text: Label
var _mode_text: Label
var _chosen_text: Label


# Lays out the words, the goals, the modes, the Months and the buttons, and
# shows the goal chosen before, if it is still offered.
func _ready() -> void:
	var center := UIKit.center_window(self, false)
	_window = HommWindow.new("Tavern")
	center.add_child(_window)

	_window.add_content(_wrapped(UIText.t(INTRO)))
	_cards_row = HBoxContainer.new()
	_cards_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_cards_row.add_theme_constant_override("separation", UIKit.size("separation") * 6)
	_window.add_content(_cards_row)
	_goal_text = _wrapped("")
	_goal_text.theme_type_variation = &"HommHeading"
	_window.add_content(_goal_text)

	_window.add_content(_mode_row())
	_mode_text = _wrapped("")
	_window.add_content(_mode_text)
	_chosen_text = _wrapped("")
	_chosen_text.theme_type_variation = &"HommHeading"
	_window.add_content(_chosen_text)

	if not TavernGoals.month_choices().is_empty():
		_window.add_content(_centered(UIText.t(MONTHS_TITLE)))
		_window.add_content(_month_row())
		_window.add_content(_wrapped(UIText.t(MONTHS_HINT)))
	_window.add_content(_button_row())

	var chosen := TavernGoals.chosen(town_id)
	if not chosen.is_empty():
		mode = chosen["mode"]
	_fill_cards(chosen.get("id", ""))


# In place of surviving, or as well.
func _mode_row() -> HBoxContainer:
	var modes := HBoxContainer.new()
	modes.alignment = BoxContainer.ALIGNMENT_CENTER
	modes.add_theme_constant_override("separation", UIKit.size("separation") * 2)
	for each: String in TavernGoals.MODES:
		var button := HommButton.new(TavernGoals.mode_name(each), TavernGoals.mode_text(each))
		button.toggle_mode = true
		button.pressed.connect(pick_mode.bind(each))
		modes.add_child(button)
		mode_buttons[each] = button
	return modes


# How many Months every run lasts, with about how many minutes under each.
func _month_row() -> HBoxContainer:
	var lengths := HBoxContainer.new()
	lengths.alignment = BoxContainer.ALIGNMENT_CENTER
	lengths.add_theme_constant_override("separation", UIKit.size("separation") * 2)
	for count: int in TavernGoals.month_choices():
		var button := HommButton.new("%d Months" % count,
				UIText.t("Every run lasts %d Months: survive until Month %d") % [count, count + 1])
		button.toggle_mode = true
		button.custom_minimum_size.x = MONTH_WIDTH
		button.pressed.connect(pick_months.bind(count))
		var column := VBoxContainer.new()
		column.add_child(button)
		column.add_child(_centered(UIText.t("About %d minutes") % TavernGoals.minutes(count * TavernGoals.days_per_month())))
		lengths.add_child(column)
		month_buttons[count] = button
	return lengths


# Choose, Reroll (with its cost) and Leave.
func _button_row() -> HBoxContainer:
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", UIKit.size("separation") * 4)
	choose_button = HommButton.new("Choose", UIText.t("Play this goal in the next run"))
	choose_button.pressed.connect(choose)
	buttons.add_child(choose_button)
	reroll_button = HommButton.new(_reroll_label(), UIText.t("Hear of other deeds"))
	reroll_button.pressed.connect(reroll)
	buttons.add_child(reroll_button)
	exit_button = HommButton.new("Leave", UIText.t("Return to the Town"))
	exit_button.pressed.connect(func() -> void: closed.emit())
	buttons.add_child(exit_button)
	return buttons


## Selects an offered goal.
func pick(goal_id: String) -> void:
	selected = goal_id
	for id: String in cards:
		cards[id].set_chosen(id == goal_id)
	_update()


## Picks in place of surviving or as well (TavernGoals.MODES).
func pick_mode(to: String) -> void:
	mode = to
	_update()


## Saves the game length for every run from now on. False when it isn't offered.
func pick_months(count: int) -> bool:
	var chosen := TavernGoals.choose_months(count)
	_update()
	return chosen


## Saves the selected goal and mode for the next run. False when none is selected.
func choose() -> bool:
	if not TavernGoals.choose(selected, mode, town_id):
		return false
	AudioDB.play_sfx("sfx/build")
	_update()
	UIKit.refocus(self, [first_card(), exit_button])
	return true


## Pays for new offers. False when it can't be paid.
func reroll() -> bool:
	if not TavernGoals.reroll(town_id):
		return false
	AudioDB.play_sfx("sfx/build")
	_fill_cards("")
	UIKit.refocus(self, [first_card(), exit_button])
	return true


## The card to start on: the picked goal's, null with none on offer.
func first_card() -> ChoiceIcon:
	return cards.get(selected, cards.values()[0]) if not cards.is_empty() else null


# Escape leaves.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()


# A card per offered goal, with its name and reward under it; keep is picked
# again if still offered, else the first.
func _fill_cards(keep: String) -> void:
	for child in _cards_row.get_children():
		_cards_row.remove_child(child)
		child.queue_free()
	cards.clear()
	var offers := sorted_offers()
	for id: String in offers:
		var goal := _worded(TavernGoals.find(id))
		var icon: Texture2D = AssetDB.get_texture(goal["icon"]) if AssetDB.has_texture(goal["icon"]) else null
		var column := VBoxContainer.new()
		var card := ChoiceIcon.new(icon, BOX, TavernGoals.text(goal))
		card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		card.focus_entered.connect(pick.bind(id))
		card.pressed.connect(pick.bind(id))
		InfoPopup.attach(card, InfoCards.card.bind(goal["name"], icon,
				[TavernGoals.reward_text(goal), TavernGoals.text(goal)]))
		column.add_child(card)
		column.add_child(_centered(goal["name"]))
		var reward := _centered(TavernGoals.reward_text(goal))
		reward.theme_type_variation = &"HommHeading"
		column.add_child(reward)
		_cards_row.add_child(column)
		cards[id] = card
	pick(keep if keep in offers else (offers[0] if not offers.is_empty() else ""))
	# Once the cards have their places.
	if not get_tree().process_frame.is_connected(_link_focus):
		get_tree().process_frame.connect(_link_focus, CONNECT_ONE_SHOT)


func _link_focus() -> void:
	UIKit.link_focus(find_children("*", "BaseButton", true, false))


# A goal in this Town's words: Find the Grail as the Artifact hunt where the
# Town's runs hunt artifacts.
func _worded(goal: Dictionary) -> Dictionary:
	var hunt: Script = load("res://scripts/map_objects/behaviors/reveal_puzzle.gd")
	return TavernGoals.for_hunt(goal, not town_id.is_empty() and hunt.hunt_kind(town_id) == hunt.ARTIFACT_HUNT)


## The goals on offer, lowest reward first; equals keep
## the order they were drawn in.
func sorted_offers() -> Array:
	var offers := TavernGoals.offers(town_id).duplicate()
	var drawn := offers.duplicate()
	offers.sort_custom(func(a: String, b: String) -> bool:
		var first := float(TavernGoals.find(a).get("reward_mult", 1.0))
		var second := float(TavernGoals.find(b).get("reward_mult", 1.0))
		return first < second or (first == second and drawn.find(a) < drawn.find(b)))
	return offers


# The goal's words, the modes and Months pressed, what the next run plays, and
# which buttons work.
func _update() -> void:
	var goal := _worded(TavernGoals.find(selected))
	_goal_text.text = TavernGoals.text(goal) if not goal.is_empty() else UIText.t("Nothing to be heard of.")
	# What it asks differs by difficulty, so the line names the one chosen.
	if goal.has("counts"):
		_goal_text.text = UIText.t("%s (%s)") % [_goal_text.text, Settings.difficulty_name()]
	for each: String in mode_buttons:
		mode_buttons[each].set_pressed_no_signal(each == mode)
	_mode_text.text = TavernGoals.mode_text(mode)
	for count: int in month_buttons:
		month_buttons[count].set_pressed_no_signal(count == TavernGoals.months())
	var chosen := _worded(TavernGoals.chosen(town_id))
	if chosen.is_empty():
		_chosen_text.text = UIText.t("Next run: survive, as always.")
	else:
		_chosen_text.text = UIText.t("Next run: %s, %s.") % [chosen["name"], TavernGoals.mode_name(chosen["mode"]).to_lower()]
	_chosen_text.text += "\n" + UIText.t("%s.") % TavernGoals.length_text(chosen)
	choose_button.set_enabled(not goal.is_empty()
			and not (chosen.get("id", "") == selected and chosen.get("mode", "") == mode))
	reroll_button.text = _reroll_label()
	reroll_button.set_enabled(TavernGoals.can_afford_reroll())
	# Choose comes and goes with what is picked.
	if is_node_ready():
		_link_focus()


# "Reroll deeds (500 Gold)", with whatever it costs.
func _reroll_label() -> String:
	var cost := TavernGoals.reroll_cost()
	var parts := cost.keys().map(func(resource: String) -> String:
		return "%d %s" % [int(cost[resource]), resource.capitalize()])
	return UIText.t("Reroll deeds (%s)") % ", ".join(PackedStringArray(parts)) if not parts.is_empty() else UIText.t("Reroll deeds")


# A centred label that wraps at the dialog's width.
func _wrapped(line: String) -> Label:
	var label := _centered(line)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = UIKit.size("dialog_width")
	# A line that stays as written keeps even lines; the others are rewritten as choices change.
	if not line.is_empty():
		UIKit.keep_balanced(label)
	return label


# A centred label.
func _centered(line: String) -> Label:
	var label := Label.new()
	label.text = line
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label
