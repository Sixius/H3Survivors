extends GutTest
## The player's own keys and gamepad buttons: what they do to the Input Map,
## who gives way to whom, what stays put, the Keys tab, and the gamepad's pointer.

const OPTIONS := preload("res://ui/options.tscn")
const RIDING_KEYS := {"move_up": KEY_W, "move_down": KEY_S, "move_left": KEY_A, "move_right": KEY_D}

var _debug := false


func before_each() -> void:
	_debug = Settings.debug_options
	Settings.key_bindings = {}
	InputBindings.pad_in_use = false


func after_each() -> void:
	Settings.key_bindings = {}
	Settings.debug_options = _debug
	InputBindings.pad_in_use = false


func _key(code: Key, pressed := true) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	return event


func _button(index: JoyButton) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = index
	event.pressed = true
	return event


func test_every_action_is_on_the_input_map() -> void:
	for entry: Dictionary in InputBindings.actions():
		var action: String = entry["action"]
		assert_true(InputMap.has_action(action), action)
		assert_false(InputBindings.names(action, InputBindings.KEYS).is_empty(), "%s has a key" % action)
		for kind: String in [InputBindings.KEYS, InputBindings.PAD]:
			for name: String in InputBindings.default_names(action, kind):
				assert_eq(InputBindings.refusal(action, kind, name), "", "%s may have its own %s" % [action, name])


func test_no_two_actions_of_one_place_share_a_key() -> void:
	for kind: String in [InputBindings.KEYS, InputBindings.PAD]:
		for one: Dictionary in InputBindings.actions():
			for other: Dictionary in InputBindings.actions():
				if one == other or not (one["where"] as Array).any(func(at: String) -> bool: return at in other["where"]):
					continue
				for name: String in InputBindings.default_names(one["action"], kind):
					assert_false(name in InputBindings.default_names(other["action"], kind),
							"%s and %s share %s" % [one["action"], other["action"], name])


func test_a_new_key_takes_the_old_ones_place() -> void:
	InputBindings.bind("puzzle", InputBindings.KEYS, "M")
	assert_true(_key(KEY_M).is_action_pressed("puzzle"))
	assert_false(_key(KEY_G).is_action_pressed("puzzle"))
	assert_true(_button(JOY_BUTTON_LEFT_SHOULDER).is_action_pressed("puzzle"), "its gamepad button stays")
	InputBindings.bind("puzzle", InputBindings.KEYS, "G")
	assert_eq(Settings.key_bindings, {}, "the game's own key again: nothing to keep")


func test_a_taken_key_is_swapped() -> void:
	InputBindings.bind("puzzle", InputBindings.KEYS, "H")
	assert_eq(InputBindings.names("hero_screen", InputBindings.KEYS), ["G"])
	assert_true(_key(KEY_G).is_action_pressed("hero_screen"))
	assert_false(_key(KEY_H).is_action_pressed("hero_screen"))
	InputBindings.bind("dig", InputBindings.PAD, str(JOY_BUTTON_X))
	assert_eq(InputBindings.names("spell_book", InputBindings.PAD), [str(JOY_BUTTON_RIGHT_SHOULDER)])


func test_actions_that_never_meet_may_share() -> void:
	InputBindings.bind("dig", InputBindings.KEYS, "E")
	assert_eq(InputBindings.names("level_up_pick", InputBindings.KEYS), ["E", "F"], "a level-up's key isn't riding's")
	assert_true(_key(KEY_E).is_action_pressed("dig") and _key(KEY_E).is_action_pressed("level_up_pick"))


func test_what_cannot_be_given_back_is_left_without() -> void:
	# Dig's Space chooses in windows, where Show information is used too.
	InputBindings.bind("dig", InputBindings.KEYS, "I")
	assert_eq(InputBindings.names("info", InputBindings.KEYS), [])
	assert_eq(InputBindings.label("info", InputBindings.KEYS), InputBindings.NONE)
	var right := InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	right.pressed = true
	assert_true(right.is_action_pressed("info"), "the right mouse button still tells")
	assert_eq(InputBindings.clean(Settings.key_bindings), Settings.key_bindings, "and it is kept so")


func test_fixed_keys_stay() -> void:
	for name: String in ["Escape", "Enter", "Up", "F3", "F4"]:
		assert_ne(InputBindings.refusal("dig", InputBindings.KEYS, name), "", name)
	assert_ne(InputBindings.refusal("hero_screen", InputBindings.PAD, str(JOY_BUTTON_B)), "")
	assert_ne(InputBindings.refusal("level_up_reroll", InputBindings.KEYS, "Space"), "")
	for action: String in ["hero_screen", "spell_book"]:
		assert_ne(InputBindings.refusal(action, InputBindings.KEYS, "Space"), "", "%s: Space chooses in its window" % action)
	assert_eq(InputBindings.refusal("dig", InputBindings.KEYS, "Space"), "")
	InputBindings.bind("pause", InputBindings.KEYS, "O")
	assert_true(_key(KEY_ESCAPE).is_action_pressed("pause"))
	assert_true(_key(KEY_O).is_action_pressed("pause"))
	assert_false(_key(KEY_P).is_action_pressed("pause"))


func test_menus_follow_the_riding_keys() -> void:
	InputBindings.bind("move_up", InputBindings.KEYS, "O")
	for action: String in ["move_up", "ui_up"]:
		assert_true(_key(KEY_O).is_action_pressed(action), action)
		assert_true(_key(KEY_UP).is_action_pressed(action), "%s keeps the arrow" % action)
		assert_true(_button(JOY_BUTTON_DPAD_UP).is_action_pressed(action), "%s keeps the D-pad" % action)
		assert_false(_key(KEY_W).is_action_pressed(action), action)
	Settings.key_bindings = {}
	for action: String in RIDING_KEYS:
		assert_true(_key(RIDING_KEYS[action]).is_action_pressed(action), "%s is back" % action)


func test_a_broken_settings_file_does_no_harm() -> void:
	Settings.key_bindings = {"dig": {"keys": ["Nonsense", 7, "Escape"], "pad": "9"}, "no_such_action": {"keys": ["E"]},
			"puzzle": {"keys": ["M"], "pad": ["999", "x"]}, "move_up": {"pad": ["3"]}, "info": "I"}
	assert_eq(Settings.key_bindings, {"puzzle": {"keys": ["M"]}})
	assert_true(_key(KEY_SPACE).is_action_pressed("dig"))


func test_hints_name_what_to_press() -> void:
	assert_eq(InputBindings.fill("Dig ({dig}), {puzzle}"), "Dig (Space), G")
	InputBindings.bind("dig", InputBindings.KEYS, "E")
	assert_eq(InputBindings.fill("Dig ({dig})"), "Dig (E)")
	var before := InputBindings.revision
	InputBindings.note(_button(JOY_BUTTON_A))
	assert_gt(InputBindings.revision, before, "hints are written anew")
	assert_eq(InputBindings.fill("Dig ({dig})"), "Dig (RB)")
	assert_eq(InputBindings.hint("toggle_fullscreen"), "F11", "no button: its key")
	var click := InputEventMouseButton.new()
	click.device = PadPointer.DEVICE
	InputBindings.note(click)
	assert_true(InputBindings.pad_in_use, "the pointer's click is the gamepad's")
	InputBindings.note(_key(KEY_W))
	assert_false(InputBindings.pad_in_use)


func test_the_keys_tab() -> void:
	Settings.debug_options = true
	var options: Control = OPTIONS.instantiate()
	add_child_autofree(options)
	options.show_tab("keys")
	await wait_process_frames(2)
	var page: Control = options.keys_page
	assert_true(options.page_bottom("keys") <= options.VERSION_LINE.position.y, "every row fits")
	assert_true(page.spots["pad"]["move_up"].disabled, "the stick can't be changed")
	page.spots["keys"]["dig"].grab_focus()
	page.spots["keys"]["dig"].pressed.emit()
	get_viewport().push_input(_key(KEY_ENTER))
	await wait_process_frames(2)
	assert_eq(InputBindings.names("dig", InputBindings.KEYS), ["Space"], "Enter is refused")
	assert_true(is_instance_valid(page.dialog), "and it asks again")
	get_viewport().push_input(_key(KEY_K))
	await wait_process_frames(2)
	assert_eq(page.spots["keys"]["dig"].text, "K")
	assert_false(is_instance_valid(page.dialog), "the box is gone")
	assert_true(page.spots["keys"]["dig"].has_focus(), "and the focus is back")
	page.ask("dig", InputBindings.KEYS)
	get_viewport().push_input(_key(KEY_ESCAPE))
	await wait_process_frames(2)
	get_viewport().push_input(_key(KEY_L))
	assert_eq(InputBindings.names("dig", InputBindings.KEYS), ["K"], "Escape leaves it, and nothing more is taken")
	page.ask("dig", InputBindings.PAD)
	get_viewport().push_input(_button(JOY_BUTTON_BACK))
	await wait_process_frames(2)
	assert_eq(page.spots["pad"]["dig"].text, "Back")
	assert_eq(page.spots["pad"]["hero_screen"].text, "RB")
	page.reset_button.pressed.emit()
	assert_eq(page.spots["keys"]["dig"].text, "Space")


func test_the_gamepads_pointer_moves_and_clicks() -> void:
	var pointer := PadPointer.new()
	add_child_autofree(pointer)
	var button := Button.new()
	button.position = Vector2(300, 200)
	button.size = Vector2(80, 40)
	add_child_autofree(button)
	var presses := [0]
	button.pressed.connect(func() -> void: presses[0] += 1)
	var root := get_tree().root
	var motion := InputEventMouseMotion.new()
	motion.position = root.get_final_transform() * Vector2(200, 220)
	Input.parse_input_event(motion)
	await wait_process_frames(2)
	assert_almost_eq(pointer._at, Vector2(200, 220), Vector2.ONE, "it starts from the mouse")
	Input.action_press("pointer_right")
	for i in 600:
		await wait_process_frames(1)
		if pointer._at.x >= 320.0:
			break
	Input.action_release("pointer_right")
	await wait_process_frames(2)
	assert_eq(root.gui_get_hovered_control(), button, "the stick moves the pointer")
	Input.action_press("pointer_click")
	await wait_process_frames(2)
	Input.action_release("pointer_click")
	await wait_process_frames(2)
	assert_eq(presses[0], 1, "the trigger clicks what is under it")


func test_a_hidden_actions_key_is_not_swapped() -> void:
	Settings.debug_options = false
	var hidden := InputBindings.entry("toggle_hero_directions")
	if OptionsData.in_window(hidden["needs"]):
		pending("the Keys tab shows it")
		return
	InputBindings.bind("dig", InputBindings.KEYS, "K")
	InputBindings.bind("dig", InputBindings.KEYS, "F2")
	assert_eq(InputBindings.names("dig", InputBindings.KEYS), ["F2"])
	assert_eq(InputBindings.names("toggle_hero_directions", InputBindings.KEYS), [], "K would switch it unseen")


func test_a_fixed_pad_spot_takes_no_button() -> void:
	InputBindings.bind("move_up", InputBindings.PAD, str(JOY_BUTTON_RIGHT_SHOULDER))
	assert_eq(Settings.key_bindings, {})
	assert_true(_button(JOY_BUTTON_RIGHT_SHOULDER).is_action_pressed("dig"), "Dig keeps its own")


func test_start_does_not_close_options_behind_the_question() -> void:
	var options: Control = OPTIONS.instantiate()
	add_child_autofree(options)
	options.show_tab("keys")
	await wait_process_frames(2)
	options.keys_page.ask("dig", InputBindings.KEYS)
	get_viewport().push_input(_button(JOY_BUTTON_START))
	assert_true(get_viewport().is_input_handled(), "Start goes no further")
	assert_true(is_instance_valid(options.keys_page.dialog), "and it still asks")
	options.keys_page.ask("dig", InputBindings.PAD)
	get_viewport().push_input(_key(KEY_P))
	assert_true(get_viewport().is_input_handled(), "nor P, when it asks for a button")


func test_options_hints_name_the_players_own_keys() -> void:
	InputBindings.bind("toggle_fullscreen", InputBindings.KEYS, "F10")
	var options: Control = OPTIONS.instantiate()
	add_child_autofree(options)
	await wait_process_frames(2)
	assert_string_contains(options.cycle_spots["screen_mode"].hint, "F10: ")


func test_the_games_own_letters_go_by_their_place() -> void:
	for entry: Dictionary in InputBindings.actions():
		for event: InputEvent in ProjectSettings.get_setting("input/%s" % entry["action"])["events"]:
			var key := event as InputEventKey
			if key != null:
				assert_false(key.keycode >= KEY_A and key.keycode <= KEY_Z, "%s goes by the letter" % entry["action"])
