extends Node
## Player settings. SaveData persists them whenever `changed` fires.

signal changed

const BALANCE_PATH := "res://data/balance.json"

# Every setting below follows one pattern: its setter stores the new value and
# sends `changed` only when the value really changes, so listeners (SaveData,
# AudioDB, the HUD) are not woken for nothing. A few also push the value to
# the engine at once (the screen mode, the frame limit).

var faction: String = "castle":
	set(value):
		if value != faction:
			faction = value
			changed.emit()

var difficulty: String = "normal":
	set(value):
		if value != difficulty:
			difficulty = value
			changed.emit()

## Impossible+ tier: each one past Impossible brings more creatures and a little
## more gold (balance.json difficulties.impossible.plus). Counts only on
## Impossible, and only once a run has been won on Impossible.
var impossible_plus: int = 0:
	set(value):
		value = clampi(value, 0, impossible_plus_max())
		if value != impossible_plus:
			impossible_plus = value
			changed.emit()

## How the game fills the screen: "window", "borderless" (a window without a
## frame that covers the whole screen) or "full_screen" (exclusive full screen).
const SCREEN_MODES: Array[String] = ["window", "borderless", "full_screen"]
var screen_mode: String = "window":
	set(value):
		if value in SCREEN_MODES and value != screen_mode:
			screen_mode = value
			if value != "window":
				_full_mode = value
			_apply_screen_mode()
			changed.emit()

## Whether the game covers the screen, in either way. Not saved itself:
## screen_mode holds it. Switching it on goes back to the last way used
## (borderless at first); F11 switches it.
var fullscreen: bool:
	get:
		return screen_mode != "window"
	set(value):
		screen_mode = _full_mode if value else "window"

## The way of covering the screen F11 and fullscreen go back to.
var _full_mode := "borderless"

## The most frames drawn a second; 0 for no limit.
const FPS_CAPS: Array[int] = [0, 30, 60, 120, 144]
var max_fps: int = 0:
	set(value):
		if value in FPS_CAPS and value != max_fps:
			max_fps = value
			_apply_frame_pace()
			changed.emit()

## Frames wait for the screen's refresh, so the picture never tears.
var vsync: bool = true:
	set(value):
		if value != vsync:
			vsync = value
			_apply_frame_pace()
			changed.emit()

## The game pauses (System Options opens) when its window loses focus during a run.
var pause_on_focus_loss: bool = true:
	set(value):
		if value != pause_on_focus_loss:
			pause_on_focus_loss = value
			changed.emit()

## Once a session the main menu checks online whether a newer version is out
## (UpdateCheck). Off until the player says yes.
var check_updates: bool = false:
	set(value):
		if value != check_updates:
			check_updates = value
			changed.emit()

## The player has answered the main menu's question about update checks.
var check_updates_asked: bool = false:
	set(value):
		if value != check_updates_asked:
			check_updates_asked = value
			changed.emit()

## Damage dealt and taken rises in numbers over the one hit. Off: no numbers.
var damage_numbers: bool = true:
	set(value):
		if value != damage_numbers:
			damage_numbers = value
			changed.emit()

## The spell boxes show how charged each spell is, in numbers (0 to 100).
## Off: only the picture filling with light shows it.
var spell_charge_percent: bool = false:
	set(value):
		if value != spell_charge_percent:
			spell_charge_percent = value
			changed.emit()

## The end screen's damage table shows, beside each source's damage, the excess:
## what its killing blows dealt past the last Hit Point. Off: the damage only.
var excess_damage_shown: bool = true:
	set(value):
		if value != excess_damage_shown:
			excess_damage_shown = value
			changed.emit()

## The Hero last begun with on New Game, shown first next time; and whether
## Random was chosen then. "" before the first run.
var last_hero: String = "":
	set(value):
		if value != last_hero:
			last_hero = value
			changed.emit()

var last_hero_random: bool = false:
	set(value):
		if value != last_hero_random:
			last_hero_random = value
			changed.emit()


## Draw the Hero riding in the direction of travel. Off: side view only,
## mirrored left and right.
var hero_directions: bool = true:
	set(value):
		if value != hero_directions:
			hero_directions = value
			changed.emit()


## Creatures' walk and idle animations start at different frames. Off: all that
## began together stay in step.
var spread_animations: bool = true:
	set(value):
		if value != spread_animations:
			spread_animations = value
			changed.emit()


## Units stand still while they strike or shoot, instead of sliding along.
var attacks_hold_still: bool = true:
	set(value):
		if value != attacks_hold_still:
			attacks_hold_still = value
			changed.emit()


## A spell is cast the moment its mana is full. Off: it waits for something to
## reach and for its last cast to end.
var cast_when_full: bool = true:
	set(value):
		if value != cast_when_full:
			cast_when_full = value
			changed.emit()


## Enemies far from the Hero (enemy_behavior.mountain_hop in balance.json)
## hop over a mountain in their way instead of walking round it. Off (the default): they turn aside as near ones do.
var mountain_hop: bool = false:
	set(value):
		if value != mountain_hop:
			mountain_hop = value
			changed.emit()


## The enemy castle's courtyard has the siege battle's own ground. Off: the
## map's grass, as outside the walls.
var castle_courtyard: bool = true:
	set(value):
		if value != castle_courtyard:
			castle_courtyard = value
			changed.emit()


## The map and minimap show rivers. Off: none is drawn; they are only looked
## at, so play is the same either way.
var rivers: bool = true:
	set(value):
		if value != rivers:
			rivers = value
			changed.emit()


## The minimap outlines the land a Seer's map shows while its treasure is
## buried. Off by default: the Seer's map, the trail and the glint lead there.
var minimap_seer_area: bool = false:
	set(value):
		if value != minimap_seer_area:
			minimap_seer_area = value
			changed.emit()


## A green Hit Points bar under the Hero, with no numbers (feel.json world_bars.hero).
var hero_hp_bar: bool = true:
	set(value):
		if value != hero_hp_bar:
			hero_hp_bar = value
			changed.emit()


## Runs have Obelisks and the dig: the Grail hunt, or the Artifact hunt once
## the Town has its Grail building. Off: no Obelisks, and nothing to dig for.
var grail_hunt: bool = true:
	set(value):
		if value != grail_hunt:
			grail_hunt = value
			changed.emit()


## A level-up offers, besides secondary skills, a rise of a spell already known
## when there is one to raise. Off: secondary skills only.
var level_up_spells: bool = false:
	set(value):
		if value != level_up_spells:
			level_up_spells = value
			changed.emit()


## HoMM3's Town spell bans: a spell the Hero's Town's Mage Guild never holds
## (towns.json banned_spells) is never offered to its Heroes, at shrines or
## level-ups. Off: those spells can turn up too, as seldom as the rarest.
var town_spell_bans: bool = false:
	set(value):
		if value != town_spell_bans:
			town_spell_bans = value
			changed.emit()


## Enemies may have luck and morale above 0 when something gives it: lucky
## blows land double, high morale wins a quick extra blow. Every enemy starts
## at 0 either way. Off: never above 0 (spells may still lower it).
var enemy_morale_luck: bool = false:
	set(value):
		if value != enemy_morale_luck:
			enemy_morale_luck = value
			changed.emit()


## Enemies pressing on the Hero hurt them a little all the while, apart from
## their blows (enemy_behavior.collision in balance.json).
## Off: only blows and shots hurt.
var collision_damage: bool = true:
	set(value):
		if value != collision_damage:
			collision_damage = value
			changed.emit()


## Which of the Hero's stacks a spell cast on one stack goes to (Basic Haste,
## Bless and so on): "strongest", the highest tier that can use it, or
## "fighting", the one closest to the enemy it is after.
const ONE_STACK_CHOICES: Array[String] = ["strongest", "fighting"]
var one_stack_target: String = "strongest":
	set(value):
		if value != one_stack_target and value in ONE_STACK_CHOICES:
			one_stack_target = value
			changed.emit()


## At which level a spell cast on one target reaches every target (Haste, Slow,
## Bless and the others): "expert", as in HoMM3, with Advanced stronger; or
## "advanced", with Expert stronger.
const MASS_SPELLS_CHOICES: Array[String] = ["expert", "advanced"]
var mass_spells_at: String = "expert":
	set(value):
		if value != mass_spells_at and value in MASS_SPELLS_CHOICES:
			mass_spells_at = value
			changed.emit()


## The player's colour: HoMM3's eight, in its own order.
## Everything HoMM3 draws in the player's colour follows it: the frames of the
## windows and the screen, the Hero's crest, the flag raised on a keep. The
## importer makes that art for each colour (AssetDB.PLAYER_SUFFIX).
const PLAYER_COLORS: Array[String] = ["Red", "Blue", "Tan", "Green", "Orange", "Purple", "Teal", "Pink"]
var player_color: int = 0:
	set(value):
		if value != player_color and value >= 0 and value < PLAYER_COLORS.size():
			player_color = value
			changed.emit()


## How the picture is enlarged to fill the window: "sharp", every pixel of the
## art the same size with a soft seam where two meet; "xbr", edges and curves
## redrawn smooth by Hyllian's xBR; "smooth", blurred; or "nearest", hard edges,
## but at most sizes some pixels wider than others.
const SCALING_CHOICES: Array[String] = ["sharp", "xbr", "smooth", "nearest"]
var scaling: String = "sharp":
	set(value):
		if value != scaling and value in SCALING_CHOICES:
			scaling = value
			changed.emit()


## The Forge's list of combination artifacts is folded out beside it; the
## window's Combinations button changes it, and it is kept between visits.
var forge_combinations_shown: bool = true:
	set(value):
		if value != forge_combinations_shown:
			forge_combinations_shown = value
			changed.emit()


## The Ultimate Town Portal's choice of Town has a Cancel button. Off (the
## default): once it opens, the Hero must ride to a Town.
var town_portal_cancel: bool = false:
	set(value):
		if value != town_portal_cancel:
			town_portal_cancel = value
			changed.emit()


## Stone Skin, Shield and Air Shield go on the Hero's creatures instead of the
## Hero, where they make enemies touching them slower.
var protection_on_creatures: bool = false:
	set(value):
		if value != protection_on_creatures:
			protection_on_creatures = value
			changed.emit()


## Holding the left button on the minimap looks at that spot.
var minimap_look: bool = true:
	set(value):
		if value != minimap_look:
			minimap_look = value
			changed.emit()


## The game pauses while the minimap is looked at.
var minimap_look_pauses: bool = true:
	set(value):
		if value != minimap_look_pauses:
			minimap_look_pauses = value
			changed.emit()


## Spells show the circles they cover: where a blast will land, an aura's reach,
## an effect's area. Off by default.
var spell_circles: bool = false:
	set(value):
		if value != spell_circles:
			spell_circles = value
			changed.emit()


## The view jolts when the Hero is hit.
var camera_shake: bool = false:
	set(value):
		if value != camera_shake:
			camera_shake = value
			changed.emit()


## Battle sounds (spells, attacks, shots, hits) coming in quick succession
## turn down a little each, to 60%, and come back up slowly to 80% when they
## stop (audio.rapid_fade in balance.json). Off: they all play at full volume.
var rapid_sounds_quieter: bool = true:
	set(value):
		if value != rapid_sounds_quieter:
			rapid_sounds_quieter = value
			changed.emit()


## HoMM3's new day sound each Monday of a run, as a new Week starts. Off: Weeks start without it.
var new_week_sound: bool = true:
	set(value):
		if value != new_week_sound:
			new_week_sound = value
			changed.emit()


## The music of a run: "combat", HoMM3's four combat tracks
## shuffled; or "terrain", the track of the ground under the Hero, as HoMM3's
## adventure map plays it (feel.json combat_music.terrain). Siege and boss
## music play over either.
const RUN_MUSIC_CHOICES: Array[String] = ["combat", "terrain"]
var run_music: String = "combat":
	set(value):
		if value != run_music and value in RUN_MUSIC_CHOICES:
			run_music = value
			changed.emit()


## Places that only give primary skill points (the Mercenary Camp, Marletto
## Tower, Star Axis, Garden of Revelation and Library of Enlightenment) show
## their window. Off (the window's own "Don't show again"):
## they say what they gave in a line and the run goes on.
var skill_place_windows: bool = true:
	set(value):
		if value != skill_place_windows:
			skill_place_windows = value
			changed.emit()


## Volumes in percent, starting at the middle bar. muted silences everything
## and keeps the levels.
var master_volume: float = 50.0:
	set(value):
		value = clampf(value, 0.0, 100.0)
		if value != master_volume:
			master_volume = value
			changed.emit()

var music_volume: float = 50.0:
	set(value):
		value = clampf(value, 0.0, 100.0)
		if value != music_volume:
			music_volume = value
			changed.emit()

var effects_volume: float = 50.0:
	set(value):
		value = clampf(value, 0.0, 100.0)
		if value != effects_volume:
			effects_volume = value
			changed.emit()

var muted: bool = false:
	set(value):
		if value != muted:
			muted = value
			changed.emit()


## Ids from the easiest to the hardest, as listed in balance.json.
func difficulty_ids() -> Array:
	var blocks: Variant = JsonFile.load_field(BALANCE_PATH, "difficulties")
	return blocks.keys() if blocks is Dictionary else []


## Whether the difficulty can be picked: balance.json's locked ones open only
## once a Victory on the one below has opened them for this save.
func difficulty_unlocked(id: String) -> bool:
	var blocks: Variant = JsonFile.cached_field(BALANCE_PATH, "difficulties")
	var locked := blocks is Dictionary and blocks.get(id) is Dictionary and bool(blocks[id].get("locked", false))
	return not locked or SaveData.difficulty_opened(id) or SaveData.won_on(id)


## The hardest open difficulty no harder than id, for when id is still locked.
func open_difficulty(id: String) -> String:
	var ids := difficulty_ids()
	for i in range(ids.find(id), -1, -1):
		if difficulty_unlocked(ids[i]):
			return ids[i]
	return id


## The highest Impossible+ tier; 0 without one in balance.json.
func impossible_plus_max() -> int:
	var plus: Variant = _impossible_plus_block()
	return int(plus.get("max", 0)) if plus is Dictionary else 0


## Impossible+ opens after a Victory on Impossible.
func impossible_plus_unlocked() -> bool:
	return SaveData.won_on("impossible")


## The Impossible+ tier that counts now: 0 below Impossible or while locked.
func plus_tier() -> int:
	return impossible_plus if difficulty == "impossible" and impossible_plus_unlocked() else 0


## The difficulty's name, with its Impossible+ tier: "Impossible+3".
func difficulty_name(id := difficulty) -> String:
	var blocks: Variant = JsonFile.cached_field(BALANCE_PATH, "difficulties")
	var title := String(blocks.get(id, {}).get("name", id)) if blocks is Dictionary else id
	if id == "impossible" and impossible_plus > 0 and impossible_plus_unlocked():
		title += "+%d" % impossible_plus
	return title


# balance.json's difficulties.impossible.plus block, or null when there is none.
func _impossible_plus_block() -> Variant:
	var blocks: Variant = JsonFile.cached_field(BALANCE_PATH, "difficulties")
	if not blocks is Dictionary or not blocks.get("impossible") is Dictionary:
		return null
	return blocks["impossible"].get("plus")


## spawn_rate, gold_mult and mana_regen of the current difficulty, with each
## Impossible+ tier's share added. {} after an error.
func difficulty_multipliers() -> Dictionary:
	var blocks: Variant = JsonFile.cached_field(BALANCE_PATH, "difficulties")
	if not blocks is Dictionary:
		return {}
	if not blocks.get(difficulty) is Dictionary:
		push_error("%s: missing field 'difficulties.%s'" % [BALANCE_PATH, difficulty])
		return {}
	var result := {}
	for key: String in ["spawn_rate", "gold_mult", "mana_regen"]:
		var value: Variant = blocks[difficulty].get(key)
		if not value is float:
			push_error("%s: missing number 'difficulties.%s.%s'" % [BALANCE_PATH, difficulty, key])
			return {}
		result[key] = value
	var tier := plus_tier()
	var plus: Variant = _impossible_plus_block()
	if tier > 0 and plus is Dictionary:
		for key: String in result:
			result[key] += tier * float(plus.get(key, 0.0))
	return result


## Each setting's value before the settings file is read, by name.
var _defaults := {}


func _init() -> void:
	for property in get_property_list():
		if property["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE and not String(property["name"]).begins_with("_"):
			_defaults[property["name"]] = get(property["name"])


## A setting's value before the settings file is read (OptionsData's locks).
func default_value(key: String) -> Variant:
	return _defaults.get(key)


## Every setting's value before the settings file is read, by name.
func default_values() -> Dictionary:
	return _defaults


# Runs even while the game is paused, so F11 works in menus too.
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_fit_window()


# The keys that change a setting from anywhere: full screen and Hero directions.
func _unhandled_input(event: InputEvent) -> void:
	# A disabled or deleted option (data/options.json) keeps its value.
	if event.is_action_pressed("toggle_fullscreen") and not OptionsData.locked("screen_mode"):
		fullscreen = not fullscreen
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("toggle_hero_directions") and not OptionsData.locked("hero_directions"):
		hero_directions = not hero_directions
		get_viewport().set_input_as_handled()


# Opens a large window, about 85% of the screen, in the base size's shape. The picture
# scales smoothly to any size, so it need not be a whole multiple of the base.
func _fit_window() -> void:
	# An embedded game window is sized by the editor.
	if DisplayServer.get_name() == "headless" or Engine.is_embedded_in_editor():
		return
	var base := Vector2i(
			ProjectSettings.get_setting("display/window/size/viewport_width"),
			ProjectSettings.get_setting("display/window/size/viewport_height"))
	var usable := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
	# The title bar and borders need room too.
	var frame := DisplayServer.window_get_size_with_decorations() - DisplayServer.window_get_size()
	var inset := DisplayServer.window_get_position() - DisplayServer.window_get_position_with_decorations()
	var room := usable.size - frame
	var scale := maxf(minf(float(room.x) / base.x, float(room.y) / base.y) * 0.85, 1.0)
	var size := Vector2i(Vector2(base) * scale)
	DisplayServer.window_set_size(size)
	DisplayServer.window_set_position(usable.position + (usable.size - size - frame) / 2 + inset)


# Puts screen_mode on the window. "borderless" is Godot's (non-exclusive)
# full screen, which is a borderless window covering the screen.
func _apply_screen_mode() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var modes := {"window": DisplayServer.WINDOW_MODE_WINDOWED, "borderless": DisplayServer.WINDOW_MODE_FULLSCREEN,
			"full_screen": DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN}
	DisplayServer.window_set_mode(modes[screen_mode])


# Not headless: the tests and the autoplay bot run as fast as they can.
func _apply_frame_pace() -> void:
	if DisplayServer.get_name() == "headless":
		return
	Engine.max_fps = max_fps
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
