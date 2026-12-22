extends GutTest
## data/options.json: every setting it lists is one of Settings, with values of
## the setting's type; and the window and the settings follow each setting's
## state (shown, hidden, disabled, deleted).

const OPTIONS := preload("res://ui/options.tscn")

var _before := {}


func before_each() -> void:
	for id: String in ["camera_shake", "rivers", "damage_numbers", "scaling", "mass_spells_at", "debug_options"]:
		_before[id] = Settings.get(id)


func after_each() -> void:
	OptionsData.override = {}
	for id: String in _before:
		Settings.set(id, _before[id])


# Settings' property for a row: Mute is "muted".
func _property(id: String) -> String:
	return "muted" if id == "sound" else id


func test_every_setting_is_one_of_settings() -> void:
	var settings: Dictionary = OptionsData.data()["settings"]
	for id: String in settings:
		var entry: Dictionary = settings[id]
		assert_true(Settings.default_values().has(_property(id)), "%s is a Settings property" % id)
		var default: Variant = Settings.default_value(_property(id))
		match entry["kind"]:
			"switch":
				assert_true(default is bool, "%s is on or off" % id)
				assert_false((entry.get("info", []) as Array).is_empty(), "%s has a right-click card" % id)
			"choice":
				assert_eq((entry.get("choices", []) as Array).size(), 2, "%s has two boxes" % id)
		for option: Dictionary in entry.get("choices", []):
			var value: Variant = option["value"]
			var fits: bool = typeof(value) == typeof(default) or (value is float and default is int)
			assert_true(fits, "%s: %s is of the setting's type" % [id, value])
		if entry.has("value"):
			var fits: bool = typeof(entry["value"]) == typeof(default) or (entry["value"] is float and default is int)
			assert_true(fits, "%s: value is of the setting's type" % id)


func test_every_shown_setting_is_saved() -> void:
	for id: String in OptionsData.data()["settings"]:
		if OptionsData.data()["settings"][id].get("state", "shown") == "shown":
			assert_true(_property(id) in SaveData.SAVED_SETTINGS, "%s is kept for the next start" % id)


func test_every_row_names_a_setting() -> void:
	var seen := {}
	for tab: Dictionary in OptionsData.tabs():
		for row: Dictionary in tab["rows"]:
			assert_true(row.has("group") != row.has("setting"), "a row is a group or a setting")
			if row.has("setting"):
				assert_false(OptionsData.setting(row["setting"]).is_empty(), "%s is in settings" % row["setting"])
				assert_false(seen.has(row["setting"]), "%s is on one tab only" % row["setting"])
				seen[row["setting"]] = true


# options.json with those settings' states (and values) changed, in use until
# OptionsData.override is cleared.
func _with_states(states: Dictionary, values := {}) -> void:
	var copy: Dictionary = JsonFile.cached(OptionsData.PATH).duplicate(true)
	for id: String in states:
		copy["settings"][id]["state"] = states[id]
	for id: String in values:
		copy["settings"][id]["value"] = values[id]
	OptionsData.override = copy


func test_locks_hold_their_value() -> void:
	_with_states({"camera_shake": "disabled", "rivers": "hidden", "damage_numbers": "deleted", "scaling": "deleted"},
			{"damage_numbers": false})
	Settings.camera_shake = true
	Settings.rivers = false
	Settings.damage_numbers = true
	Settings.scaling = "smooth"
	OptionsData.apply_locks()
	assert_eq(Settings.camera_shake, Settings.default_value("camera_shake"), "disabled with no value: the default")
	assert_false(Settings.rivers, "hidden: the player's choice still holds")
	assert_false(Settings.damage_numbers, "deleted: holds its value")
	assert_eq(Settings.scaling, "sharp", "deleted with no value: the default")


func test_window_follows_states() -> void:
	_with_states({"camera_shake": "disabled", "rivers": "hidden", "damage_numbers": "deleted",
			"mass_spells_at": "disabled"})
	var options: Control = OPTIONS.instantiate()
	add_child_autofree(options)
	await wait_process_frames(2)
	assert_true(options.switch_spots.has("camera_shake") and options.switch_spots["camera_shake"].disabled,
			"a disabled setting is shown but can't be clicked")
	assert_false(options.switch_spots.has("rivers"), "a hidden setting isn't shown")
	assert_false(options.switch_spots.has("damage_numbers"), "a deleted setting isn't shown")
	var shake: bool = Settings.camera_shake
	options.toggle("camera_shake")
	assert_eq(Settings.camera_shake, shake, "a disabled switch doesn't change")
	var mass: String = Settings.mass_spells_at
	options.choose("mass_spells_at", "advanced" if mass == "expert" else "expert")
	assert_eq(Settings.mass_spells_at, mass, "a disabled choice doesn't change")


func test_debug_only_settings_follow_the_debug_switch() -> void:
	_with_states({})
	for id: String in ["pause_on_focus_loss", "screen_mode", "mass_spells_at", "sound", "debug_options"]:
		OptionsData.override["settings"][id]["debug_only"] = true
	Settings.debug_options = false
	var options: Control = OPTIONS.instantiate()
	add_child_autofree(options)
	await wait_process_frames(2)
	assert_false(options.switch_spots.has("pause_on_focus_loss"), "Debug off: not shown")
	assert_false(options.switch_spots.has("sound"), "nor Mute")
	assert_true(options.switch_spots.has("check_updates"), "the others are")
	assert_true(options.switch_spots.has("debug_options"), "Debug itself always is")
	options.toggle("debug_options")
	assert_true(Settings.debug_options, "the switch turns Debug on")
	assert_true(options.switch_spots.has("pause_on_focus_loss") and options.cycle_spots.has("screen_mode")
			and options.choice_spots.has("mass_spells_at") and options.switch_spots.has("sound"), "Debug on: shown at once")
	for tab: String in options.tab_buttons:
		assert_true(options.page_bottom(tab) <= options.VERSION_LINE.position.y, "the %s tab still fits" % tab)
	options.switch_spots["debug_options"].pressed.emit()
	await wait_process_frames(2)
	assert_false(options.switch_spots.has("pause_on_focus_loss") or options.cycle_spots.has("screen_mode"),
			"a click turns it off and they go at once")


func test_group_with_nothing_left_is_not_drawn() -> void:
	_with_states({"grail_hunt": "hidden"})
	var options: Control = OPTIONS.instantiate()
	add_child_autofree(options)
	await wait_process_frames(2)
	var titles: Array = []
	for label: Node in options.find_children("*", "Label", true, false):
		titles.append((label as Label).text)
	assert_false("Obelisks" in titles, "a group title with no setting left under it is left out")
