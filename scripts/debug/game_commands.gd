class_name GameCommands
## The debug console's commands that test the game and not the console itself:
## sound, settings, the save's progress, Towns and the Ultimate. DebugConsole
## adds them when it starts. A run's own commands are RunDebug's.

## What unlock_all adds of each resource.
const UNLOCK_ALL_AMOUNT := 999999
## The switches that turn one of Settings' on/off values over and answer
## "<text> on" or "<text> off": the command, the Settings property, the text.
const SWITCHES: Array[Array] = [
	["directions", "hero_directions", "Hero directions"],
	["week_sound", "new_week_sound", "New Week sound"],
	["hoofbeats", "hoofbeats", "Hoofbeats"],
	["skill_windows", "skill_place_windows", "Windows at places that only give primary skill points"],
	["seer_area", "minimap_seer_area", "Seer's treasure area on the minimap"],
	["damage_numbers", "damage_numbers", "damage numbers"],
	["spell_charge", "spell_charge_percent", "spell charge in numbers"],
	["spell_times", "spell_times_shown", "helpful spells' seconds on the map"],
	["excess_damage", "excess_damage_shown", "excess damage on the end screen"],
	["focus_pause", "pause_on_focus_loss", "pause when the window loses focus"],
	["class_odds", "class_odds_all_levels", "class odds up to level 9 at every level"],
	["focus_mute", "mute_on_focus_loss", "mute when the window loses focus"],
	["hp_bar", "hero_hp_bar", "Hero Hit Points bar"],
]


## Adds every command here to the console.
static func register() -> void:
	_register_session()
	_register_sound()
	_register_switches()
	_register_options()
	_register_settings()
	_register_progress()
	_register_towns()
	_register_ultimate()
	_register_ultimate_heroes()


# The session: its seed, and the art it has loaded.
static func _register_session() -> void:
	DebugConsole.register_command("seed", func() -> String: return str(Rng.current_seed))
	DebugConsole.register_command("asset_use", func() -> String:
		AssetUse.save()
		return "%d files loaded this session, kept in %s" % [AssetUse.count(), AssetUse.path])


# Sounds: what is asked for, reading them afresh, playing one, the fade in a crowd.
static func _register_sound() -> void:
	DebugConsole.register_command("audio_log", func() -> String:
		AudioDB.log_requests = not AudioDB.log_requests
		return "audio log %s" % ("on" if AudioDB.log_requests else "off"))
	# After the editors' Sounds tab has put new files in place: read afresh, the music playing on.
	DebugConsole.register_command("sounds_reload", func() -> String:
		AudioDB.clear_cache(true)
		return "sounds read afresh from the next one played")
	DebugConsole.register_command("play_sound", func(id: String) -> String:
		AudioDB.play_sfx(id)
		return "played %s" % id)
	DebugConsole.register_command("sound_fade", func() -> String:
		return "battle sounds at %d%% (Quieter in a crowd %s)" % [roundi(AudioDB.rapid_fade_level() * 100.0),
			"on" if Settings.rapid_sounds_quieter else "off"])


# One command per row of SWITCHES.
static func _register_switches() -> void:
	for entry: Array in SWITCHES:
		var property: String = entry[1]
		var text: String = entry[2]
		DebugConsole.register_command(entry[0], func() -> String: return _switch(property, text))


# Turns one of Settings' on/off values over and says which way it now is.
static func _switch(property: String, text: String) -> String:
	Settings.set(property, not Settings.get(property))
	return "%s %s" % [text, "on" if Settings.get(property) else "off"]


# The Options window's settings: which are hidden or off, and changing that.
static func _register_options() -> void:
	# data/options.json's states: listed, or one changed for this session only.
	DebugConsole.register_command("option_states", func() -> String:
		var lines: Array[String] = []
		for id: String in OptionsData.data().get("settings", {}):
			if OptionsData.state(id) != OptionsData.SHOWN:
				lines.append("%s: %s" % [id, OptionsData.state(id)])
		return "every option shown" if lines.is_empty() else ", ".join(lines))
	DebugConsole.register_command("option_state", func(id: String, state: String) -> String:
		if OptionsData.setting(id).is_empty():
			return "no option %s in data/options.json" % id
		if state not in [OptionsData.SHOWN, OptionsData.HIDDEN, OptionsData.DISABLED, OptionsData.DELETED]:
			return "a state is shown, hidden, disabled or deleted"
		var copy: Dictionary = OptionsData.data().duplicate(true)
		copy["settings"][id]["state"] = state
		OptionsData.override = copy
		OptionsData.apply_locks()
		return "%s is %s until the game closes (reopen Options to see it)" % [id, state])
	DebugConsole.register_command("debug_options", func() -> String:
		Settings.debug_options = not Settings.debug_options
		return "options only for debugging %s (reopen Options to see it)" % ("shown" if Settings.debug_options else "hidden"))


# Settings to change from the console: spell bans, the pointer's size, keys and more.
static func _register_settings() -> void:
	DebugConsole.register_command("spell_bans", _spell_bans_command, 1)
	DebugConsole.register_command("cursor_size", func(size: String) -> String:
		if not size in Settings.CURSOR_SIZES:
			return "cursor_size: one of %s" % ", ".join(Settings.CURSOR_SIZES)
		Settings.cursor_size = size
		return "mouse pointer %s" % size)
	# "bind_key dig E", "bind_key dig pad 9", or "bind_key" for the game's own keys again.
	DebugConsole.register_command("bind_key", func(action := "", key := "", button := "") -> String:
		if action.is_empty():
			Settings.key_bindings = {}
			return "every key as the game has it"
		if InputBindings.entry(action).is_empty() or key.is_empty():
			return "usage: bind_key <action> <key>, or <action> pad <button number>; actions: %s" % ", ".join(
					InputBindings.actions().map(func(each: Dictionary) -> String: return each["action"]))
		var kind := InputBindings.PAD if key == "pad" else InputBindings.KEYS
		InputBindings.bind(action, kind, button if key == "pad" else key)
		return "%s: %s, gamepad %s" % [action, InputBindings.label(action, InputBindings.KEYS),
				InputBindings.label(action, InputBindings.PAD)])
	DebugConsole.register_command("screen", func(mode: String) -> String:
		if not mode in Settings.SCREEN_MODES:
			return "choose one of: " + ", ".join(Settings.SCREEN_MODES)
		Settings.screen_mode = mode
		return "screen %s" % mode)
	DebugConsole.register_command("fps", func(cap: String) -> String:
		if not (cap.is_valid_int() and cap.to_int() in Settings.FPS_CAPS):
			return "usage: fps <%s> (0 for no limit)" % "|".join(Settings.FPS_CAPS)
		Settings.max_fps = cap.to_int()
		return "frame limit %d, vertical sync %s" % [Settings.max_fps, "on" if Settings.vsync else "off"])
	DebugConsole.register_command("difficulty", func(id: String) -> String:
		if not id in Settings.difficulty_ids():
			return "choose one of: " + ", ".join(Settings.difficulty_ids())
		Settings.difficulty = id
		return "%s %s" % [id, Settings.difficulty_multipliers()])
	DebugConsole.register_command("impossible_plus", func(tier: String) -> String:
		if not tier.is_valid_int():
			return "usage: impossible_plus <0-%d>" % Settings.impossible_plus_max()
		# Unlocks it, and every tier up to the one asked, as Victories would.
		SaveData.add_difficulty_won("impossible")
		SaveData.add_plus_won("debug", maxi(tier.to_int() - 1, 0))
		SaveData.save()
		Settings.difficulty = "impossible"
		Settings.impossible_plus = tier.to_int()
		return "%s %s" % [Settings.difficulty_name(), Settings.difficulty_multipliers()])


# Town spell bans (Settings.town_spell_bans): "on" or "off" switches them; with a
# Town's id, lists what that Town bans; anything else gets the usage line.
static func _spell_bans_command(what: String = "") -> String:
	if what in ["on", "off"]:
		Settings.town_spell_bans = what == "on"
	elif not what.is_empty():
		if not what in TownRules.town_ids():
			return "usage: spell_bans <on|off|%s>" % "|".join(TownRules.town_ids())
		var banned := ContentFilter.banned_spells(what)
		return "%s bans: %s" % [what, ", ".join(banned) if not banned.is_empty() else "nothing"]
	return "Town spell bans %s (spell_bans on|off, or a Town's id for its list)" % (
			"on" if Settings.town_spell_bans else "off")


# The save's progress: resources, unlocks, the Ultimate Prestige, high scores.
static func _register_progress() -> void:
	DebugConsole.register_command("give_resource", func(resource: String, amount: String) -> String:
		if not (resource in TownRules.RESOURCES and amount.is_valid_int()):
			return "usage: give_resource <%s> <amount>" % "|".join(TownRules.RESOURCES)
		SaveData.add_resource(resource, amount.to_int())
		return str(SaveData.resources()))
	DebugConsole.register_command("unlock_all", func() -> String:
		var working: Array = ArtifactManager.all().filter(func(artifact: Dictionary) -> bool:
			return ArtifactManager.is_working(artifact["id"]))
		SaveData.save_once(func() -> void:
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
				SaveData.unlock_difficulty(id))
		return "every Town unlocked, built (the Grail too), researched and holding every working artifact; +%d of each resource; every difficulty open" % (
				UNLOCK_ALL_AMOUNT))
	DebugConsole.register_command("unlock_difficulties", func() -> String:
		for id: String in Settings.difficulty_ids():
			SaveData.unlock_difficulty(id)
		SaveData.save()
		return "every difficulty open")
	DebugConsole.register_command("prestige", _prestige_command, 1)
	DebugConsole.register_command("add_high_score", func(days: String, defeated: String) -> String:
		if not (days.is_valid_int() and defeated.is_valid_int()):
			return "usage: add_high_score <days> <creatures defeated>"
		SaveData.add_high_score("test_hero", days.to_int(), defeated.to_int(), Rng.current_seed)
		return "added")


# prestige [n]: reports how often the Ultimate Prestige was taken; with n, sets it.
# What is no whole number gets the usage line.
static func _prestige_command(count: String = "") -> String:
	if count.is_valid_int():
		SaveData.set_prestige(count.to_int())
	elif not count.is_empty():
		return "usage: prestige <n>"
	return "Ultimate Prestige taken %d time(s); prestige <n> sets it. %s" % [SaveData.prestige(),
			"Its button is in the main menu's Options." if Ultimate.is_unlocked("prestige")
			else "Its button shows once every Town has its Grail building (grail_buildings 9)."]


# Towns in the save: starting over, Mage Guild research, the Grail.
static func _register_towns() -> void:
	DebugConsole.register_command("reset_town", func(town_id: String) -> String:
		if not town_id in TownRules.town_ids():
			return "usage: reset_town <%s>" % "|".join(TownRules.town_ids())
		SaveData.reset_town(town_id)
		return "%s is back to its starting buildings" % town_id)
	DebugConsole.register_command("research", func(town_id: String, research_id: String) -> String:
		var ids: Array = MageGuild.all().map(func(entry: Dictionary) -> String: return entry["id"])
		if not town_id in TownRules.town_ids() or not (research_id == "all" or research_id in ids):
			return "usage: research <%s> <all|%s>" % ["|".join(TownRules.town_ids()), "|".join(ids)]
		for id: String in ids if research_id == "all" else [research_id]:
			SaveData.add_research(town_id, id, {})
		return "%s has researched: %s" % [town_id, ", ".join(MageGuild.researched(town_id))])
	DebugConsole.register_command("give_grail", func(town_id: String) -> String:
		if not town_id in TownRules.town_ids():
			return "usage: give_grail <%s>" % "|".join(TownRules.town_ids())
		SaveData.add_grail(town_id)
		return "%s holds a Grail: build it from the Town Hall" % town_id)
	# The buildings the game leaves out, drawn on the Town screen where they
	# would stand (buildings.json unused, with their places), to check their art.
	DebugConsole.register_command("town_unused", func() -> String:
		TownRules.show_unused = not TownRules.show_unused
		return "unused buildings on the Town screen: %s (open a Town to see them)" % (
				"on" if TownRules.show_unused else "off"))
	# The buildings held back from the game (buildings.json unused, with a cost)
	# count as the Town's own until the game closes: in the Town Hall, to build,
	# and giving what they give in a run.
	DebugConsole.register_command("town_held_back", func() -> String:
		TownRules.use_held_back = not TownRules.use_held_back
		var names: Array = []
		for town_id: String in TownRules.town_ids():
			for entry: Dictionary in TownRules.held_back(town_id):
				names.append("%s (%s)" % [entry["name"], town_id])
		return "held-back buildings: %s\n%s" % ["on" if TownRules.use_held_back else "off", ", ".join(names)])


# The Ultimate parts: what is unlocked, and unlocking by Grail buildings.
static func _register_ultimate() -> void:
	DebugConsole.register_command("ultimate", func() -> String:
		var lines: Array[String] = ["Grail buildings: %d" % Ultimate.grail_buildings()]
		var open: Array = Ultimate.unlocked().map(func(entry: Dictionary) -> String: return entry["id"])
		for entry: Dictionary in Ultimate.unlocks():
			lines.append("%s: at %d, %s" % [entry["id"], int(entry["grails"]),
					"unlocked" if entry["id"] in open else "locked"])
		return "\n".join(lines))
	DebugConsole.register_command("grail_buildings", func(count: String) -> String:
		var towns := TownRules.town_ids()
		if not count.is_valid_int() or count.to_int() < 0 or count.to_int() > towns.size():
			return "usage: grail_buildings <0 to %d>" % towns.size()
		var before := Ultimate.grail_buildings()
		for i in towns.size():
			var built: Array = SaveData.built(towns[i])
			if i < count.to_int() and not TownRules.GRAIL in built:
				SaveData.add_building(towns[i], TownRules.GRAIL, {})
			elif i >= count.to_int() and TownRules.GRAIL in built:
				SaveData.remove_building(towns[i], TownRules.GRAIL)
		if Ultimate.grail_buildings() > before:
			Ultimate.note_built(Ultimate.grail_buildings())
		var open: Array = Ultimate.unlocked().map(func(entry: Dictionary) -> String: return entry["id"])
		return "%d Grail buildings stand. Ultimate unlocked: %s" % [Ultimate.grail_buildings(),
				", ".join(open) if not open.is_empty() else "nothing"])
	# The spells and skills whose Ultimate level the browsers show: all, none, or the list.
	DebugConsole.register_command("ultimate_seen", func(which: String) -> String:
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
	DebugConsole.register_command("upgrade_growth", func(town_id: String) -> String:
		if not town_id in TownRules.town_ids():
			return "usage: upgrade_growth <%s>" % "|".join(TownRules.town_ids())
		return "%s: Growth +%d (%d%% more growth; %s), tier 1 grows %s a Week" % [town_id,
				UltimateUpgrades.level(town_id, UltimateUpgrades.GROWTH),
				roundi(UltimateUpgrades.growth_share(town_id) * 100.0),
				UltimateUpgrades.status(town_id, UltimateUpgrades.GROWTH),
				AllyGrowth.text(AllyGrowth.weekly(town_id, 1))])
	DebugConsole.register_command("crumble_grails", func() -> String:
		if not SaveData.crumble_grails():
			return "no Grail building stands"
		return "every Grail building is unbuilt: the next Town or New Game screen says so")


static func _register_ultimate_heroes() -> void:
	# Ultimate Heroes: who may join a Hero, and the choice New Game saves for the next run.
	DebugConsole.register_command("secondary_hero", func(hero_id: String, secondary_id: String) -> String:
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
	DebugConsole.register_command("secondary_joins", func(on: String) -> String:
		if not on in ["on", "off"]:
			return "usage: secondary_joins <on|off>"
		SaveData.set_secondary_hero_joins(on == "on")
		return "the Secondary Hero %s" % ("rides beside the Hero" if on == "on" else "stays home"))
