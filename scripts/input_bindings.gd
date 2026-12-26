class_name InputBindings
extends RefCounted
## The player's own keys and gamepad buttons (Settings.key_bindings), laid over
## the Input Map of project.godot. Which actions can be changed, their words and
## where each is used stand in data/options.json (settings.key_bindings.actions).
## Escape, Enter, the arrows, the sticks, the D-pad, A and B always work, so no
## choice can lock the player out. Keys are kept by their place on the keyboard,
## under Godot's names ("Space", "W"); gamepad buttons by their number.

const SETTING := "key_bindings"
## The two kinds of binding: an action's block in Settings.key_bindings has either or both.
const KEYS := "keys"
const PAD := "pad"
const FIXED_KEYS: Array[Key] = [KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]
const FIXED_PAD: Array[JoyButton] = [JOY_BUTTON_A, JOY_BUTTON_B, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN,
		JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]
## Actions of the game's own whose keys can't be given away.
const RESERVED: Array[String] = ["debug_overlay", "debug_console"]
## Menus are walked with the riding keys, so these change with them.
const FOLLOWS := {"move_up": "ui_up", "move_down": "ui_down", "move_left": "ui_left", "move_right": "ui_right"}
## Where only riding goes on: Space chooses in every window, so only actions used nowhere else may have it,
## and none that closes a window with things to choose in (closes_window).
const RIDING := "run"
const STICK := "stick"
## Shown for an action with no key or button.
const NONE := "-"
## A gamepad's button names, by number: Xbox's, and what others call theirs.
const PAD_NAMES := {
	"": {0: "A", 1: "B", 2: "X", 3: "Y", 4: "Back", 5: "Guide", 6: "Start", 7: "LS", 8: "RS", 9: "LB", 10: "RB"},
	"playstation": {0: "Cross", 1: "Circle", 2: "Square", 3: "Triangle", 4: "Share", 5: "PS", 6: "Options", 7: "L3",
			8: "R3", 9: "L1", 10: "R1"},
	"nintendo": {0: "B", 1: "A", 2: "Y", 3: "X", 4: "Minus", 5: "Home", 6: "Plus", 7: "LS", 8: "RS", 9: "L", 10: "R"},
}
## Words in a gamepad's own name that tell its maker.
const PAD_MAKERS := {
	"playstation": ["playstation", "dualsense", "dualshock", "ps3", "ps4", "ps5", "sony"],
	"nintendo": ["nintendo", "switch", "joy-con"],
}

## Whether the last thing pressed was on a gamepad: hints then name its buttons.
static var pad_in_use := false
## Goes up whenever a hint naming a key may read otherwise.
static var revision := 0


## The actions that can be changed, in the window's order: [{action, title, where, pad_fixed, needs}].
static func actions() -> Array:
	var value: Variant = OptionsData.setting(SETTING).get("actions", [])
	return value if value is Array else []


## An action's entry, or {}.
static func entry(action: String) -> Dictionary:
	for each: Dictionary in actions():
		if each["action"] == action:
			return each
	return {}


## Whether the Keys tab shows an action (its entry): not while the setting it needs is hidden.
static func is_shown(each: Dictionary) -> bool:
	return not each.has("needs") or OptionsData.in_window(each["needs"])


## The names of the keys, or gamepad buttons, that can be changed on an action
## and are on it now; those that always work are left out.
static func names(action: String, kind: String) -> Array:
	var own: Variant = Settings.key_bindings.get(action, {}).get(kind)
	return (own as Array).duplicate() if own is Array else default_names(action, kind)


## The same as project.godot has them.
static func default_names(action: String, kind: String) -> Array:
	var result: Array = []
	for event: InputEvent in _events(action):
		if kind_of(event) == kind and not _is_fixed(event):
			result.append(name_of(event))
	return result


## Gives an action one key or button in place of those it has. Another action
## used in the same place that had it takes the old one, or is left without
## where the old one can't go or the Keys tab doesn't show that action.
static func bind(action: String, kind: String, name: String) -> void:
	var old := names(action, kind)
	if kind == PAD and entry(action).has("pad_fixed"):
		return
	if old == [name] or not refusal(action, kind, name).is_empty():
		return
	var changed: Dictionary = Settings.key_bindings.duplicate(true)
	for other: Dictionary in actions():
		var id: String = other["action"]
		var theirs := names(id, kind)
		if id == action or not name in theirs or not _meet(action, id):
			continue
		theirs.erase(name)
		if theirs.is_empty() and not old.is_empty() and is_shown(other) and refusal(id, kind, old[0]).is_empty() \
				and not _is_taken(old[0], kind, id, action):
			theirs.append(old[0])
		_put(changed, id, kind, theirs)
	_put(changed, action, kind, [name])
	Settings.key_bindings = changed


## Why an action can't have a key or button, or "" when it can.
static func refusal(action: String, kind: String, name: String) -> String:
	if kind == PAD:
		return UIText.t("%s can't be used.") % pad_name(name.to_int()) if name.to_int() in FIXED_PAD else ""
	var code := OS.find_keycode_from_string(name)
	var reserved := code in FIXED_KEYS or RESERVED.any(func(id: String) -> bool:
		return _events(id).any(func(event: InputEvent) -> bool: return name_of(event) == name))
	if reserved:
		return UIText.t("%s can't be used.") % key_name(name)
	if code == KEY_SPACE and (entry(action).get("where", []) != [RIDING] or entry(action).get("closes_window", false)):
		return UIText.t("%s chooses in windows.") % key_name(name)
	return ""


## Puts Settings.key_bindings on the Input Map.
static func apply() -> void:
	for each: Dictionary in actions():
		var action: String = each["action"]
		for target: String in [action, FOLLOWS.get(action, "")]:
			if not InputMap.has_action(target):
				continue
			# A key held meanwhile would never be seen let go.
			Input.action_release(target)
			InputMap.action_erase_events(target)
			var own: Dictionary = Settings.key_bindings.get(action, {})
			for event: InputEvent in _events(target):
				if _is_fixed(event) or not own.has(kind_of(event)):
					InputMap.action_add_event(target, event)
			for kind: String in own:
				for name: String in own[kind]:
					InputMap.action_add_event(target, _event(kind, name))
	revision += 1


## Only what the game can use of a settings file's bindings.
static func clean(value: Dictionary) -> Dictionary:
	var result := {}
	for each: Dictionary in actions():
		var action: String = each["action"]
		var own: Variant = value.get(action)
		if not own is Dictionary:
			continue
		for kind: String in [KEYS, PAD]:
			if not (own as Dictionary).get(kind) is Array or (kind == PAD and each.has("pad_fixed")):
				continue
			var kept: Array = (own[kind] as Array).filter(func(name: Variant) -> bool:
				return name is String and _exists(kind, name) and refusal(action, kind, name).is_empty())
			# One that names only nonsense is as if never changed; an empty one was left without on purpose.
			if not kept.is_empty() or (own[kind] as Array).is_empty():
				_put(result, action, kind, kept)
	return result


## The name to keep of a key or button pressed; "" for anything else.
static func name_of(event: InputEvent) -> String:
	if event is InputEventKey:
		var key := event as InputEventKey
		return OS.get_keycode_string(key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode)
	if event is InputEventJoypadButton:
		return str((event as InputEventJoypadButton).button_index)
	return ""


## An action's keys or buttons as the player knows them: "E / F".
static func label(action: String, kind: String) -> String:
	if kind == PAD and entry(action).has("pad_fixed"):
		var fixed := String(entry(action)["pad_fixed"])
		return UIText.t("Left stick") if fixed == STICK else pad_name(fixed.to_int())
	var shown := names(action, kind).map(func(name: String) -> String:
		return key_name(name) if kind == KEYS else pad_name(name.to_int()))
	return NONE if shown.is_empty() else " / ".join(shown)


## What to press for an action now, for hints: the gamepad's button while one is
## in use and has it, else the key.
static func hint(action: String) -> String:
	var button := label(action, PAD) if pad_in_use else NONE
	return button if button != NONE else label(action, KEYS)


## A text with each {action} in it replaced by what to press for it.
static func fill(text: String) -> String:
	if not text.contains("{"):
		return text
	for each: Dictionary in actions():
		text = text.replace("{%s}" % each["action"], hint(each["action"]))
	return text


## A key as the player's own keyboard has it: the key kept as "Q" reads "A" on a French one.
static func key_name(name: String) -> String:
	# Without a screen there is no keyboard to ask.
	if DisplayServer.get_name() == "headless":
		return name
	var place := OS.find_keycode_from_string(name)
	var printed := DisplayServer.keyboard_get_label_from_physical(place)
	return OS.get_keycode_string(printed) if printed != KEY_NONE else name


## A gamepad button as the one plugged in has it.
static func pad_name(button: int) -> String:
	var pads := Input.get_connected_joypads()
	var pad := Input.get_joy_name(pads[0]).to_lower() if not pads.is_empty() else ""
	for maker: String in PAD_MAKERS:
		if (PAD_MAKERS[maker] as Array).any(func(word: String) -> bool: return pad.contains(word)):
			return PAD_NAMES[maker].get(button, UIText.t("Button %d") % button)
	return PAD_NAMES[""].get(button, UIText.t("Button %d") % button)


## Notes whether the player is on the gamepad or on keyboard and mouse.
static func note(event: InputEvent) -> void:
	# The gamepad's pointer clicks as the mouse does.
	if event.device == PadPointer.DEVICE:
		return
	var pad := pad_in_use
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion
			and absf((event as InputEventJoypadMotion).axis_value) > 0.5):
		pad = true
	elif event is InputEventKey or event is InputEventMouseButton:
		pad = false
	if pad != pad_in_use:
		pad_in_use = pad
		revision += 1


# An action's keys or buttons in the player's bindings; as project.godot has them, none are kept.
static func _put(bindings: Dictionary, action: String, kind: String, put: Array) -> void:
	var own: Dictionary = bindings.get(action, {})
	if put == default_names(action, kind):
		own.erase(kind)
	else:
		own[kind] = put
	if own.is_empty():
		bindings.erase(action)
	else:
		bindings[action] = own


# Whether two actions are used in one place, where they can't share a key.
static func _meet(one: String, other: String) -> bool:
	var there: Array = entry(other).get("where", [])
	return (entry(one).get("where", []) as Array).any(func(where: String) -> bool: return where in there)


# Whether a third action used where this one is has the key or button.
static func _is_taken(name: String, kind: String, action: String, giver: String) -> bool:
	return actions().any(func(each: Dictionary) -> bool:
		var id: String = each["action"]
		return id != action and id != giver and name in names(id, kind) and _meet(action, id))


# What project.godot puts on an action.
static func _events(action: String) -> Array:
	return ProjectSettings.get_setting("input/" + action, {}).get("events", [])


## The kind of binding an event is, KEYS or PAD; "" for a stick, a trigger or the mouse.
static func kind_of(event: InputEvent) -> String:
	if event is InputEventKey:
		return KEYS
	return PAD if event is InputEventJoypadButton else ""


# Whether an event stays on its action whatever the player chooses.
static func _is_fixed(event: InputEvent) -> bool:
	if event is InputEventKey:
		return OS.find_keycode_from_string(name_of(event)) in FIXED_KEYS
	return not event is InputEventJoypadButton or (event as InputEventJoypadButton).button_index in FIXED_PAD


static func _exists(kind: String, name: String) -> bool:
	return OS.find_keycode_from_string(name) != KEY_NONE if kind == KEYS \
			else name.is_valid_int() and name.to_int() >= 0 and name.to_int() < JOY_BUTTON_MAX


# The event for a name; every gamepad's, as project.godot's are.
static func _event(kind: String, name: String) -> InputEvent:
	if kind == KEYS:
		var key := InputEventKey.new()
		key.physical_keycode = OS.find_keycode_from_string(name)
		key.device = -1
		return key
	var button := InputEventJoypadButton.new()
	button.button_index = name.to_int() as JoyButton
	button.device = -1
	return button
