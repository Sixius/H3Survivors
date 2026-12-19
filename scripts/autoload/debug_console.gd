extends CanvasLayer
## Developer console, debug builds only. Opening it pauses the game.
## A command's Callable takes only String arguments and may return text to print.

const PAUSE_SOURCE := "debug_console"
## Art that takes longer than this to load is kept for slow_loads: a quarter
## of a frame at 60 a second.
const SLOW_LOAD_MSEC := 4.0
const SLOW_LOADS_KEPT := 40
## What unlock_all adds of each resource.
const UNLOCK_ALL_AMOUNT := 999999

var _commands: Dictionary[String, Callable] = {}
## How many of a command's last arguments may be left out, by name (absent: none).
var _optional: Dictionary[String, int] = {}
var _panel := PanelContainer.new()
var _output := RichTextLabel.new()
var _input_line := LineEdit.new()
var _previous_focus: Control
## The last slow loads, oldest first: {id, msec, at (GameClock's seconds)}.
var _slow_loads: Array[Dictionary] = []
var _slow_load_count := 0
var _load_started_usec := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 101
	_build()
	_register_builtins()
	AssetDB.load_watcher = _watch_load
	set_process_input(OS.is_debug_build() or OS.has_feature("beta"))


## Adds a console command, replacing any of that name. optional: how many of its
## last arguments have defaults and may be left out when it is typed. Godot
## counts those in get_argument_count(); for a named method the console reads
## them from the method itself (optional -1), but a lambda's must be given.
func register_command(name: String, callable: Callable, optional := -1) -> void:
	_commands[name] = callable
	_optional[name] = optional if optional >= 0 else _default_count(callable)


# How many default arguments a named method has; 0 for a lambda, which can't tell.
static func _default_count(callable: Callable) -> int:
	var owner := callable.get_object()
	if not callable.is_standard() or owner == null:
		return 0
	for method: Dictionary in owner.get_method_list():
		if method["name"] == callable.get_method():
			return (method["default_args"] as Array).size()
	return 0


## Runs one line and returns what it printed.
func execute(line: String) -> String:
	var parts := line.split(" ", false)
	if parts.is_empty():
		return ""
	var name := parts[0]
	if not _commands.has(name) or not _commands[name].is_valid():
		return "Unknown command '%s'. Type help." % name
	var command := _commands[name]
	var args := Array(parts.slice(1))
	var most := command.get_argument_count()
	var least := most - int(_optional.get(name, 0))
	if args.size() < least or args.size() > most:
		if least == most:
			return "%s takes %d argument(s)" % [name, most]
		return "%s takes %d to %d argument(s)" % [name, least, most]
	var result: Variant = command.callv(args)
	return "" if result == null else str(result)


## True while the console is showing.
func is_open() -> bool:
	return _panel.visible


## Shows the console and pauses the game, remembering what had the keyboard.
func open() -> void:
	_previous_focus = get_viewport().gui_get_focus_owner()
	_panel.show()
	_input_line.clear()
	_input_line.grab_focus()
	GameClock.pause(PAUSE_SOURCE)


## Hides the console, resumes the game and hands the keyboard back.
func close() -> void:
	_panel.hide()
	_input_line.release_focus()
	GameClock.resume(PAUSE_SOURCE)
	if is_instance_valid(_previous_focus) and _previous_focus.is_inside_tree():
		_previous_focus.grab_focus()


# The console key opens and closes it; Escape closes it too (not a mouse button
# that happens to share the cancel action).
func _input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_console"):
		if is_open():
			close()
		else:
			open()
		get_viewport().set_input_as_handled()
	elif is_open() and event is not InputEventMouse and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


# The panel along the top: what was printed, and the line to type in.
func _build() -> void:
	_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	var box := VBoxContainer.new()
	_output.custom_minimum_size.y = 180
	_output.scroll_following = true
	_output.focus_mode = Control.FOCUS_NONE
	_input_line.keep_editing_on_text_submit = true
	_input_line.placeholder_text = "help"
	_input_line.text_submitted.connect(_on_submitted)
	box.add_child(_output)
	box.add_child(_input_line)
	_panel.add_child(box)
	_panel.hide()
	add_child(_panel)


# Echoes the typed line, runs it and prints what it answered.
func _on_submitted(line: String) -> void:
	_input_line.clear()
	_output.add_text("> %s\n" % line)
	var result := execute(line)
	if not result.is_empty():
		_output.add_text(result + "\n")


# AssetDB reads art from disk the first time it is asked for, in the middle of
# a frame. This times each read, so a stutter can be laid at its door or not.
func _watch_load(id: String, starting: bool) -> void:
	if starting:
		_load_started_usec = Time.get_ticks_usec()
	else:
		note_load(id, (Time.get_ticks_usec() - _load_started_usec) / 1000.0)


## Keeps a load of msec milliseconds for slow_loads, if it was slow.
func note_load(id: String, msec: float) -> void:
	if msec < SLOW_LOAD_MSEC:
		return
	_slow_load_count += 1
	_slow_loads.append({"id": id, "msec": msec, "at": GameClock.now()})
	if _slow_loads.size() > SLOW_LOADS_KEPT:
		_slow_loads.pop_front()


# The slow_loads command's answer: one line per slow load, then a total.
func _slow_loads_text() -> String:
	if _slow_loads.is_empty():
		return "no art took %d ms or more to load" % roundi(SLOW_LOAD_MSEC)
	var lines: PackedStringArray = []
	for entry: Dictionary in _slow_loads:
		lines.append("%5d s  %4d ms  %s" % [int(entry["at"]), roundi(entry["msec"]), entry["id"]])
	lines.append("%d slow loads (%d ms or more) since the game started; the last %d, by the game clock's seconds" % [
		_slow_load_count, roundi(SLOW_LOAD_MSEC), _slow_loads.size()])
	return "\n".join(lines)


# The console's own commands. Others are registered by the systems they test
# (see register_command).
# prestige [n]: reports how often the Ultimate Prestige was taken; with n, sets it.
func _prestige_command(count: String = "") -> String:
	if count.is_valid_int():
		SaveData.set_prestige(count.to_int())
	return "Ultimate Prestige taken %d time(s); prestige <n> sets it. %s" % [SaveData.prestige(),
			"Its button is in the main menu's Options." if Ultimate.is_unlocked("prestige")
			else "Its button shows once every Town has its Grail building (grail_buildings 9)."]


# Town spell bans (Settings.town_spell_bans): "on" or "off" switches them; with a
# Town's id, lists what that Town bans.
func _spell_bans_command(what: String = "") -> String:
	if what in ["on", "off"]:
		Settings.town_spell_bans = what == "on"
	elif not what.is_empty():
		var banned := ContentFilter.banned_spells(what)
		return "%s bans: %s" % [what, ", ".join(banned) if not banned.is_empty() else "nothing"]
	return "Town spell bans %s (spell_bans on|off, or a Town's id for its list)" % (
			"on" if Settings.town_spell_bans else "off")


func _register_builtins() -> void:
	register_command("help", func() -> String:
		var names := _commands.keys().filter(func(n: String) -> bool: return _commands[n].is_valid())
		names.sort()
		return ", ".join(names))
	register_command("echo", func(text: String) -> String: return text)
	register_command("seed", func() -> String: return str(Rng.current_seed))
	register_command("asset_use", func() -> String:
		AssetUse.save()
		return "%d files loaded this session, kept in %s" % [AssetUse.count(), AssetUse.path])
	register_command("pause", func() -> String:
		GameClock.pause("debug_command")
		return "paused")
	register_command("resume", func() -> String:
		GameClock.resume("debug_command")
		return "paused" if GameClock.is_paused() and not is_open() else "resumed")
	register_command("audio_log", func() -> String:
		AudioDB.log_requests = not AudioDB.log_requests
		return "audio log %s" % ("on" if AudioDB.log_requests else "off"))
	# After the editors' Sounds tab has put new files in place: read afresh, the music playing on.
	register_command("sounds_reload", func() -> String:
		AudioDB.clear_cache(true)
		return "sounds read afresh from the next one played")
	register_command("play_sound", func(id: String) -> String:
		AudioDB.play_sfx(id)
		return "played %s" % id)
	register_command("slow_loads", _slow_loads_text)
	register_command("sound_fade", func() -> String:
		return "battle sounds at %d%% (Quieter in a crowd %s)" % [roundi(AudioDB.rapid_fade_level() * 100.0),
			"on" if Settings.rapid_sounds_quieter else "off"])
	register_command("directions", func() -> String:
		Settings.hero_directions = not Settings.hero_directions
		return "Hero directions %s" % ("on" if Settings.hero_directions else "off"))
	register_command("week_sound", func() -> String:
		Settings.new_week_sound = not Settings.new_week_sound
		return "New Week sound %s" % ("on" if Settings.new_week_sound else "off"))
	register_command("skill_windows", func() -> String:
		Settings.skill_place_windows = not Settings.skill_place_windows
		return "Windows at places that only give primary skill points %s" % (
				"on" if Settings.skill_place_windows else "off"))
	# data/options.json's states: listed, or one changed for this session only.
	register_command("option_states", func() -> String:
		var lines: Array[String] = []
		for id: String in OptionsData.data().get("settings", {}):
			if OptionsData.state(id) != OptionsData.SHOWN:
				lines.append("%s: %s" % [id, OptionsData.state(id)])
		return "every option shown" if lines.is_empty() else ", ".join(lines))
	register_command("option_state", func(id: String, state: String) -> String:
		if OptionsData.setting(id).is_empty():
			return "no option %s in data/options.json" % id
		if state not in [OptionsData.SHOWN, OptionsData.HIDDEN, OptionsData.DISABLED, OptionsData.DELETED]:
			return "a state is shown, hidden, disabled or deleted"
		var copy: Dictionary = OptionsData.data().duplicate(true)
		copy["settings"][id]["state"] = state
		OptionsData.override = copy
		OptionsData.apply_locks()
		return "%s is %s until the game closes (reopen Options to see it)" % [id, state])
	register_command("debug_options", func() -> String:
		Settings.debug_options = not Settings.debug_options
		return "options only for debugging %s (reopen Options to see it)" % ("shown" if Settings.debug_options else "hidden"))
	register_command("seer_area", func() -> String:
		Settings.minimap_seer_area = not Settings.minimap_seer_area
		return "Seer's treasure area on the minimap %s" % ("on" if Settings.minimap_seer_area else "off"))
	register_command("spell_bans", _spell_bans_command)
	register_command("cursor_size", func(size: String) -> String:
		if not size in Settings.CURSOR_SIZES:
			return "cursor_size: one of %s" % ", ".join(Settings.CURSOR_SIZES)
		Settings.cursor_size = size
		return "mouse pointer %s" % size)
	register_command("damage_numbers", func() -> String:
		Settings.damage_numbers = not Settings.damage_numbers
		return "damage numbers %s" % ("on" if Settings.damage_numbers else "off"))
	register_command("spell_charge", func() -> String:
		Settings.spell_charge_percent = not Settings.spell_charge_percent
		return "spell charge in numbers %s" % ("on" if Settings.spell_charge_percent else "off"))
	register_command("excess_damage", func() -> String:
		Settings.excess_damage_shown = not Settings.excess_damage_shown
		return "excess damage on the end screen %s" % ("on" if Settings.excess_damage_shown else "off"))
	register_command("focus_pause", func() -> String:
		Settings.pause_on_focus_loss = not Settings.pause_on_focus_loss
		return "pause when the window loses focus %s" % ("on" if Settings.pause_on_focus_loss else "off"))
	register_command("class_odds", func() -> String:
		Settings.class_odds_all_levels = not Settings.class_odds_all_levels
		return "class odds up to level 9 at every level %s" % ("on" if Settings.class_odds_all_levels else "off"))
	register_command("focus_mute", func() -> String:
		Settings.mute_on_focus_loss = not Settings.mute_on_focus_loss
		return "mute when the window loses focus %s" % ("on" if Settings.mute_on_focus_loss else "off"))
	register_command("screen", func(mode: String) -> String:
		if not mode in Settings.SCREEN_MODES:
			return "choose one of: " + ", ".join(Settings.SCREEN_MODES)
		Settings.screen_mode = mode
		return "screen %s" % mode)
	register_command("fps", func(cap: String) -> String:
		if not (cap.is_valid_int() and cap.to_int() in Settings.FPS_CAPS):
			return "usage: fps <%s> (0 for no limit)" % "|".join(Settings.FPS_CAPS)
		Settings.max_fps = cap.to_int()
		return "frame limit %d, vertical sync %s" % [Settings.max_fps, "on" if Settings.vsync else "off"])
	register_command("hp_bar", func() -> String:
		Settings.hero_hp_bar = not Settings.hero_hp_bar
		return "Hero Hit Points bar %s" % ("on" if Settings.hero_hp_bar else "off"))
	register_command("difficulty", func(id: String) -> String:
		if not id in Settings.difficulty_ids():
			return "choose one of: " + ", ".join(Settings.difficulty_ids())
		Settings.difficulty = id
		return "%s %s" % [id, Settings.difficulty_multipliers()])
	register_command("impossible_plus", func(tier: String) -> String:
		if not tier.is_valid_int():
			return "usage: impossible_plus <0-%d>" % Settings.impossible_plus_max()
		# Unlocks it, and every tier up to the one asked, as Victories would.
		SaveData.add_difficulty_won("impossible")
		SaveData.add_plus_won("debug", maxi(tier.to_int() - 1, 0))
		SaveData.save()
		Settings.difficulty = "impossible"
		Settings.impossible_plus = tier.to_int()
		return "%s %s" % [Settings.difficulty_name(), Settings.difficulty_multipliers()])
	register_command("give_resource", func(resource: String, amount: String) -> String:
		if not (resource in TownRules.RESOURCES and amount.is_valid_int()):
			return "usage: give_resource <%s> <amount>" % "|".join(TownRules.RESOURCES)
		SaveData.add_resource(resource, amount.to_int())
		return str(SaveData.resources()))
	register_command("unlock_all", func() -> String:
		var working: Array = ArtifactManager.all().filter(func(artifact: Dictionary) -> bool:
			return ArtifactManager.is_working(artifact["id"]))
		for town_id: String in TownRules.town_ids():
			SaveData.unlock_town(town_id)
			for building: Dictionary in TownRules.buildings(town_id):
				if not TownRules.is_built(town_id, building["id"]):
					SaveData.add_building(town_id, building["id"], {})
			for entry: Dictionary in MageGuild.all():
				SaveData.add_research(town_id, entry["id"], {})
			for artifact: Dictionary in working:
				if int(SaveData.artifacts(town_id).get(artifact["id"], 0)) < 1:
					SaveData.add_artifact(town_id, artifact["id"])
		for resource: String in TownRules.RESOURCES:
			SaveData.add_resource(resource, UNLOCK_ALL_AMOUNT)
		for id: String in Settings.difficulty_ids():
			SaveData.unlock_difficulty(id)
		return "every Town unlocked, built (the Grail too), researched and holding every working artifact; +%d of each resource; every difficulty open" % (
				UNLOCK_ALL_AMOUNT))
	register_command("unlock_difficulties", func() -> String:
		for id: String in Settings.difficulty_ids():
			SaveData.unlock_difficulty(id)
		SaveData.save()
		return "every difficulty open")
	register_command("prestige", _prestige_command)
	register_command("reset_town", func(town_id: String) -> String:
		SaveData.reset_town(town_id)
		return "%s is back to its starting buildings" % town_id)
	register_command("research", func(town_id: String, research_id: String) -> String:
		var ids: Array = MageGuild.all().map(func(entry: Dictionary) -> String: return entry["id"])
		if not town_id in TownRules.town_ids() or not (research_id == "all" or research_id in ids):
			return "usage: research <%s> <all|%s>" % ["|".join(TownRules.town_ids()), "|".join(ids)]
		for id: String in ids if research_id == "all" else [research_id]:
			SaveData.add_research(town_id, id, {})
		return "%s has researched: %s" % [town_id, ", ".join(MageGuild.researched(town_id))])
	register_command("give_grail", func(town_id: String) -> String:
		if not town_id in TownRules.town_ids():
			return "usage: give_grail <%s>" % "|".join(TownRules.town_ids())
		SaveData.add_grail(town_id)
		return "%s holds a Grail: build it from the Town Hall" % town_id)
	# The buildings the game leaves out, drawn on the Town screen where they
	# would stand (buildings.json unused, with their places), to check their art.
	register_command("town_unused", func() -> String:
		TownRules.show_unused = not TownRules.show_unused
		return "unused buildings on the Town screen: %s (open a Town to see them)" % (
				"on" if TownRules.show_unused else "off"))
	# The buildings held back from the game (buildings.json unused, with a cost)
	# count as the Town's own until the game closes: in the Town Hall, to build,
	# and giving what they give in a run.
	register_command("town_held_back", func() -> String:
		TownRules.use_held_back = not TownRules.use_held_back
		var names: Array = []
		for town_id: String in TownRules.town_ids():
			for entry: Dictionary in TownRules.held_back(town_id):
				names.append("%s (%s)" % [entry["name"], town_id])
		return "held-back buildings: %s\n%s" % ["on" if TownRules.use_held_back else "off", ", ".join(names)])
	register_command("ultimate", func() -> String:
		var lines: Array[String] = ["Grail buildings: %d" % Ultimate.grail_buildings()]
		var open: Array = Ultimate.unlocked().map(func(entry: Dictionary) -> String: return entry["id"])
		for entry: Dictionary in Ultimate.unlocks():
			lines.append("%s: at %d, %s" % [entry["id"], int(entry["grails"]),
					"unlocked" if entry["id"] in open else "locked"])
		return "\n".join(lines))
	register_command("grail_buildings", func(count: String) -> String:
		var towns := TownRules.town_ids()
		if not count.is_valid_int() or count.to_int() < 0 or count.to_int() > towns.size():
			return "usage: grail_buildings <0 to %d>" % towns.size()
		for i in towns.size():
			var built: Array = SaveData.built(towns[i])
			if i < count.to_int() and not TownRules.GRAIL in built:
				SaveData.add_building(towns[i], TownRules.GRAIL, {})
			elif i >= count.to_int() and TownRules.GRAIL in built:
				SaveData.remove_building(towns[i], TownRules.GRAIL)
		var open: Array = Ultimate.unlocked().map(func(entry: Dictionary) -> String: return entry["id"])
		return "%d Grail buildings stand. Ultimate unlocked: %s" % [Ultimate.grail_buildings(),
				", ".join(open) if not open.is_empty() else "nothing"])
	# The spells and skills whose Ultimate level the browsers show: all, none, or the list.
	register_command("ultimate_seen", func(which: String) -> String:
		if which == "none":
			SaveData.reset_ultimate_seen()
		elif which == "all":
			for entry: Array in [["spells", SpellData.all()], ["skills", SkillManager.all()]]:
				for data: Dictionary in entry[1]:
					if int(data.get("max_level", 0)) > Ultimate.BASE_LEVELS:
						SaveData.mark_ultimate_seen(entry[0], data["id"])
		elif which != "list":
			return "usage: ultimate_seen <all|none|list>"
		var lines: Array[String] = []
		for entry: Array in [["spells", SpellData.all()], ["skills", SkillManager.all()]]:
			var seen: Array = entry[1].filter(func(data: Dictionary) -> bool:
				return SaveData.ultimate_seen(entry[0], data["id"])).map(func(data: Dictionary) -> String: return data["id"])
			lines.append("%s seen at Ultimate: %s" % [entry[0], ", ".join(seen) if not seen.is_empty() else "none"])
		return "\n".join(lines))
	# Ultimate Upgrades' Growth: a Town's points and what they add to its creatures' growth.
	register_command("upgrade_growth", func(town_id: String) -> String:
		if not town_id in TownRules.town_ids():
			return "usage: upgrade_growth <%s>" % "|".join(TownRules.town_ids())
		return "%s: Growth +%d (%d%% more growth; %s), tier 1 grows %s a Week" % [town_id,
				UltimateUpgrades.level(town_id, UltimateUpgrades.GROWTH),
				roundi(UltimateUpgrades.growth_share(town_id) * 100.0),
				UltimateUpgrades.status(town_id, UltimateUpgrades.GROWTH),
				AllyGrowth.text(AllyGrowth.weekly(town_id, 1))])
	# Ultimate Heroes: who may join a Hero, and the choice New Game saves for the next run.
	register_command("secondary_hero", func(hero_id: String, secondary_id: String) -> String:
		var hero := HeroData.all().filter(func(entry: Dictionary) -> bool: return entry["id"] == hero_id)
		if hero.is_empty():
			return "usage: secondary_hero <hero id> <secondary hero id|none|list>"
		var choices: Array = SecondaryHero.choices(hero[0]).map(func(entry: Dictionary) -> String: return entry["id"])
		if secondary_id == "none":
			SaveData.set_secondary_hero(hero_id, "")
		elif secondary_id != "list":
			if not secondary_id in choices:
				return "%s can't join %s; may join: %s" % [secondary_id, hero_id, ", ".join(choices)]
			SaveData.set_secondary_hero(hero_id, secondary_id)
		var chosen := SaveData.secondary_hero(hero_id)
		return "%s (%s): Secondary Hero %s. May join: %s%s" % [hero_id, SecondaryHero.kind_of(hero[0]),
				chosen if not chosen.is_empty() else "none", ", ".join(choices),
				"" if SecondaryHero.is_open() else ". Ultimate Heroes is locked, so none joins"])
	register_command("secondary_joins", func(on: String) -> String:
		if not on in ["on", "off"]:
			return "usage: secondary_joins <on|off>"
		SaveData.set_secondary_hero_joins(on == "on")
		return "the Secondary Hero %s" % ("rides beside the Hero" if on == "on" else "stays home"))
	register_command("crumble_grails", func() -> String:
		if not SaveData.crumble_grails():
			return "no Grail building stands"
		return "every Grail building is unbuilt: the next Town or New Game screen says so")
	register_command("add_high_score", func(days: String, defeated: String) -> String:
		if not (days.is_valid_int() and defeated.is_valid_int()):
			return "usage: add_high_score <days> <creatures defeated>"
		SaveData.add_high_score("test_hero", days.to_int(), defeated.to_int(), Rng.current_seed)
		return "added")
