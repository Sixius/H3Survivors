extends GutTest
## The console's built-in commands: their names, how many arguments each takes,
## and what they answer. The texts are pinned here, so that moving a command
## cannot change what someone typing it sees.

## Every built-in command: the fewest and the most arguments it takes.
const BUILTINS: Dictionary = {
	"add_high_score": [2, 2], "asset_use": [0, 0], "audio_log": [0, 0], "class_odds": [0, 0],
	"crumble_grails": [0, 0], "cursor_size": [1, 1], "damage_numbers": [0, 0], "debug_options": [0, 0],
	"difficulty": [1, 1], "directions": [0, 0], "echo": [1, 1], "excess_damage": [0, 0],
	"focus_mute": [0, 0], "focus_pause": [0, 0], "fps": [1, 1], "give_grail": [1, 1],
	"give_resource": [2, 2], "grail_buildings": [1, 1], "help": [0, 0], "hp_bar": [0, 0],
	"impossible_plus": [1, 1], "option_state": [2, 2], "option_states": [0, 0], "pause": [0, 0],
	"play_sound": [1, 1], "prestige": [0, 1], "research": [2, 2], "reset_town": [1, 1],
	"resume": [0, 0], "screen": [1, 1], "secondary_hero": [2, 2], "secondary_joins": [1, 1],
	"seed": [0, 0], "seer_area": [0, 0], "skill_windows": [0, 0], "slow_loads": [0, 0],
	"sound_fade": [0, 0], "sounds_reload": [0, 0], "spell_bans": [0, 1], "spell_charge": [0, 0], "spell_times": [0, 0],
	"town_held_back": [0, 0], "town_unused": [0, 0], "ultimate": [0, 0], "ultimate_seen": [1, 1],
	"unlock_all": [0, 0], "unlock_difficulties": [0, 0], "upgrade_growth": [1, 1], "week_sound": [0, 0], "hoofbeats": [0, 0],
}
## The switches that turn a setting over and say "<text> on" or "<text> off":
## command, the Settings property, the text.
const SWITCHES: Array = [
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


func before_each() -> void:
	SaveData.reset_progress()


func after_all() -> void:
	SaveData.reset_progress()


func test_help_lists_every_builtin_sorted() -> void:
	var help: String = DebugConsole.execute("help")
	var names := Array(help.split(", "))
	var sorted := names.duplicate()
	sorted.sort()
	assert_eq(names, sorted, "help is sorted")
	for command: String in BUILTINS:
		assert_has(names, command)


func test_each_builtin_takes_the_arguments_it_took() -> void:
	for command: String in BUILTINS:
		var least: int = BUILTINS[command][0]
		var most: int = BUILTINS[command][1]
		var expected := "%s takes %d argument(s)" % [command, most]
		if least != most:
			expected = "%s takes %d to %d argument(s)" % [command, least, most]
		assert_eq(DebugConsole.execute(command + " a b c d e f g h i"), expected)
		if least > 0:
			assert_eq(DebugConsole.execute(command), expected)


func test_switches_turn_their_setting_over_and_say_so() -> void:
	for entry: Array in SWITCHES:
		var command: String = entry[0]
		var was: bool = Settings.get(entry[1])
		for wrong: String in ["on", "off", "nope"]:
			assert_eq(DebugConsole.execute("%s %s" % [command, wrong]), "%s takes 0 argument(s)" % command)
			assert_eq(Settings.get(entry[1]), was, command + " with an argument changes nothing")
		assert_eq(DebugConsole.execute(command), "%s %s" % [entry[2], "off" if was else "on"])
		assert_eq(Settings.get(entry[1]), not was, command)
		assert_eq(DebugConsole.execute(command), "%s %s" % [entry[2], "on" if was else "off"])
		assert_eq(Settings.get(entry[1]), was, command)


func test_the_other_switches() -> void:
	var was := AudioDB.log_requests
	assert_eq(DebugConsole.execute("audio_log"), "audio log %s" % ("off" if was else "on"))
	assert_eq(AudioDB.log_requests, not was)
	assert_eq(DebugConsole.execute("audio_log"), "audio log %s" % ("on" if was else "off"))
	assert_eq(AudioDB.log_requests, was)

	was = Settings.debug_options
	assert_eq(DebugConsole.execute("debug_options"),
			"options only for debugging %s (reopen Options to see it)" % ("hidden" if was else "shown"))
	assert_eq(Settings.debug_options, not was)
	assert_eq(DebugConsole.execute("debug_options"),
			"options only for debugging %s (reopen Options to see it)" % ("shown" if was else "hidden"))
	assert_eq(Settings.debug_options, was)

	was = TownRules.show_unused
	assert_eq(DebugConsole.execute("town_unused"),
			"unused buildings on the Town screen: %s (open a Town to see them)" % ("off" if was else "on"))
	assert_eq(TownRules.show_unused, not was)
	assert_eq(DebugConsole.execute("town_unused"),
			"unused buildings on the Town screen: %s (open a Town to see them)" % ("on" if was else "off"))
	assert_eq(TownRules.show_unused, was)

	var names: Array = []
	for town_id: String in TownRules.town_ids():
		for building: Dictionary in TownRules.held_back(town_id):
			names.append("%s (%s)" % [building["name"], town_id])
	was = TownRules.use_held_back
	assert_eq(DebugConsole.execute("town_held_back"),
			"held-back buildings: %s\n%s" % ["off" if was else "on", ", ".join(names)])
	assert_eq(TownRules.use_held_back, not was)
	assert_eq(DebugConsole.execute("town_held_back"),
			"held-back buildings: %s\n%s" % ["on" if was else "off", ", ".join(names)])
	assert_eq(TownRules.use_held_back, was)

	was = Settings.town_spell_bans
	var hint := " (spell_bans on|off, or a Town's id for its list)"
	assert_eq(DebugConsole.execute("spell_bans"), "Town spell bans %s%s" % ["on" if was else "off", hint])
	assert_eq(DebugConsole.execute("spell_bans off"), "Town spell bans off" + hint)
	assert_false(Settings.town_spell_bans)
	assert_eq(DebugConsole.execute("spell_bans on"), "Town spell bans on" + hint)
	assert_true(Settings.town_spell_bans)
	var town: String = TownRules.town_ids()[0]
	var banned := ContentFilter.banned_spells(town)
	assert_eq(DebugConsole.execute("spell_bans " + town),
			"%s bans: %s" % [town, ", ".join(banned) if not banned.is_empty() else "nothing"])
	assert_true(Settings.town_spell_bans, "a Town's id switches nothing")
	assert_eq(DebugConsole.execute("spell_bans nope"),
			"usage: spell_bans <on|off|%s>" % "|".join(TownRules.town_ids()))
	assert_true(Settings.town_spell_bans, "an unknown id switches nothing")
	Settings.town_spell_bans = was

	var joins := SaveData.secondary_hero_joins()
	assert_eq(DebugConsole.execute("secondary_joins off"), "the Secondary Hero stays home")
	assert_false(SaveData.secondary_hero_joins())
	assert_eq(DebugConsole.execute("secondary_joins on"), "the Secondary Hero rides beside the Hero")
	assert_true(SaveData.secondary_hero_joins())
	assert_eq(DebugConsole.execute("secondary_joins nope"), "usage: secondary_joins <on|off>")
	SaveData.set_secondary_hero_joins(joins)


func test_the_console_s_own_answers() -> void:
	assert_eq(DebugConsole.execute("echo hi"), "hi")
	assert_eq(DebugConsole.execute("seed"), str(Rng.current_seed))
	assert_eq(DebugConsole.execute("nope"), "Unknown command 'nope'. Type help.")
	var paused := GameClock.is_paused()
	assert_eq(DebugConsole.execute("pause"), "paused")
	assert_true(GameClock.is_paused())
	assert_eq(DebugConsole.execute("resume"), "paused" if paused else "resumed")
	assert_eq(GameClock.is_paused(), paused)


func test_wrong_arguments_get_the_usage_lines() -> void:
	var towns := "|".join(TownRules.town_ids())
	var research: Array = MageGuild.all().map(func(entry: Dictionary) -> String: return entry["id"])
	var option: String = OptionsData.data()["settings"].keys()[0]
	var expected: Dictionary = {
		"cursor_size nope": "cursor_size: one of %s" % ", ".join(Settings.CURSOR_SIZES),
		"screen nope": "choose one of: " + ", ".join(Settings.SCREEN_MODES),
		"fps nope": "usage: fps <%s> (0 for no limit)" % "|".join(Settings.FPS_CAPS),
		"fps 7": "usage: fps <%s> (0 for no limit)" % "|".join(Settings.FPS_CAPS),
		"difficulty nope": "choose one of: " + ", ".join(Settings.difficulty_ids()),
		"impossible_plus nope": "usage: impossible_plus <0-%d>" % Settings.impossible_plus_max(),
		"give_resource nope 5": "usage: give_resource <%s> <amount>" % "|".join(TownRules.RESOURCES),
		"give_resource gold nope": "usage: give_resource <%s> <amount>" % "|".join(TownRules.RESOURCES),
		"research nope all": "usage: research <%s> <all|%s>" % [towns, "|".join(research)],
		"give_grail nope": "usage: give_grail <%s>" % towns,
		"reset_town nope": "usage: reset_town <%s>" % towns,
		"spell_bans nope": "usage: spell_bans <on|off|%s>" % towns,
		"prestige nope": "usage: prestige <n>",
		"prestige 1.5": "usage: prestige <n>",
		"grail_buildings nope": "usage: grail_buildings <0 to %d>" % TownRules.town_ids().size(),
		"grail_buildings -1": "usage: grail_buildings <0 to %d>" % TownRules.town_ids().size(),
		"ultimate_seen nope": "usage: ultimate_seen <all|none|list>",
		"upgrade_growth nope": "usage: upgrade_growth <%s>" % towns,
		"secondary_hero nope list": "usage: secondary_hero <hero id> <secondary hero id|none|list>",
		"add_high_score a b": "usage: add_high_score <days> <creatures defeated>",
		"option_state nope shown": "no option nope in data/options.json",
		"option_state %s nope" % option: "a state is shown, hidden, disabled or deleted",
	}
	for line: String in expected:
		assert_eq(DebugConsole.execute(line), expected[line], line)


func test_reset_town_refuses_an_unknown_town_and_changes_nothing() -> void:
	var town: String = TownRules.town_ids()[0]
	var building: String = TownRules.buildings(town).filter(func(entry: Dictionary) -> bool:
		return not TownRules.is_built(town, entry["id"]))[0]["id"]
	SaveData.add_building(town, building, {})
	var saved := FileAccess.get_file_as_string(SaveData.path)
	assert_eq(DebugConsole.execute("reset_town nope"), "usage: reset_town <%s>" % "|".join(TownRules.town_ids()))
	assert_true(TownRules.is_built(town, building), "the Towns keep what they built")
	assert_eq(FileAccess.get_file_as_string(SaveData.path), saved, "the save is as it was")
	assert_eq(DebugConsole.execute("reset_town " + town), "%s is back to its starting buildings" % town)
	assert_false(TownRules.is_built(town, building), "a known Town is reset")


func test_prestige_refuses_what_is_no_number_and_changes_nothing() -> void:
	assert_string_starts_with(DebugConsole.execute("prestige 2"), "Ultimate Prestige taken 2 time(s); prestige <n> sets it. ")
	assert_eq(DebugConsole.execute("prestige nope"), "usage: prestige <n>")
	assert_eq(SaveData.prestige(), 2)
	assert_string_starts_with(DebugConsole.execute("prestige"), "Ultimate Prestige taken 2 time(s); prestige <n> sets it. ")
	assert_string_starts_with(DebugConsole.execute("prestige 0"), "Ultimate Prestige taken 0 time(s); prestige <n> sets it. ")


func test_progress_commands_answer_as_they_did() -> void:
	var town: String = TownRules.town_ids()[0]
	assert_eq(DebugConsole.execute("crumble_grails"), "no Grail building stands")
	assert_eq(DebugConsole.execute("grail_buildings 0"), "0 Grail buildings stand. Ultimate unlocked: nothing")
	assert_string_starts_with(DebugConsole.execute("ultimate"), "Grail buildings: 0\n")
	assert_eq(DebugConsole.execute("ultimate_seen none"),
			"spells seen at Ultimate: none\nskills seen at Ultimate: none")
	assert_eq(DebugConsole.execute("ultimate_seen list"),
			"spells seen at Ultimate: none\nskills seen at Ultimate: none")
	assert_string_starts_with(DebugConsole.execute("prestige"),
			"Ultimate Prestige taken 0 time(s); prestige <n> sets it. Its button shows once every Town has its Grail building (grail_buildings 9).")
	assert_eq(DebugConsole.execute("give_grail " + town), "%s holds a Grail: build it from the Town Hall" % town)
	assert_eq(DebugConsole.execute("reset_town " + town), "%s is back to its starting buildings" % town)
	assert_string_starts_with(DebugConsole.execute("upgrade_growth " + town), "%s: Growth +0 (0%% more growth; " % town)
	assert_string_starts_with(DebugConsole.execute("research %s all" % town), "%s has researched: " % town)
	var gold := int(SaveData.resources().get("gold", 0))
	assert_eq(DebugConsole.execute("give_resource gold 5"), str(SaveData.resources()))
	assert_eq(int(SaveData.resources()["gold"]), gold + 5)
	assert_eq(DebugConsole.execute("unlock_difficulties"), "every difficulty open")
	assert_eq(DebugConsole.execute("unlock_all"),
			"every Town unlocked, built (the Grail too), researched and holding every working artifact; +999999 of each resource; every difficulty open")
	assert_eq(DebugConsole.execute("crumble_grails"),
			"every Grail building is unbuilt: the next Town or New Game screen says so")


func test_setting_commands_answer_as_they_did() -> void:
	assert_eq(DebugConsole.execute("sounds_reload"), "sounds read afresh from the next one played")
	assert_eq(DebugConsole.execute("sound_fade"), "battle sounds at %d%% (Quieter in a crowd %s)" % [
			roundi(AudioDB.rapid_fade_level() * 100.0), "on" if Settings.rapid_sounds_quieter else "off"])
	var size: String = Settings.cursor_size
	assert_eq(DebugConsole.execute("cursor_size " + size), "mouse pointer " + size)
	var difficulty: String = Settings.difficulty
	assert_eq(DebugConsole.execute("difficulty easy"), "easy %s" % [Settings.difficulty_multipliers()])
	assert_eq(Settings.difficulty, "easy")
	Settings.difficulty = difficulty
	var cap: int = Settings.max_fps
	assert_eq(DebugConsole.execute("fps %d" % cap), "frame limit %d, vertical sync %s" % [
			cap, "on" if Settings.vsync else "off"])
