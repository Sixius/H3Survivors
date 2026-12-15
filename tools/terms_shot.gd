extends SceneTree
## Saves a picture for each term of docs/TERMINOLOGY.md as the game draws it, for
## the editors' Terminology list (tools/terminology.py):
##     godot --path . --script tools/terms_shot.gd -- <out folder> [part ...]
## Each part below is named as its term and writes <term>.png. Needs a window (not
## --headless): pictures need the renderer. Uses its own save and settings files,
## removed at the end.

const SAVE_PATH := "user://terms_shot_save.json"
const SETTINGS_PATH := "user://terms_shot_settings.json"
const TOWN := "castle"
const HERO := "orrin"
## The Week's creature, whose blows size a Warband's and a Warhost's.
const WEEK := "griffin"
## What of the map a picture shows, in pixels of the window.
const VIEW := Vector2i(400, 300)
const SETTLE_FRAMES := 8
const PARTS := ["mustering", "warband", "warhost", "mini_boss", "boss", "escort", "pandora_s_horde",
		"defend", "guest", "molasses", "pressing", "one_shot_protection",
		"impossible", "tavern_quest", "seer_s_treasure", "artifact_hunt", "tactical_retreat",
		"research", "ultimate", "twinfact", "quarterfact", "secondary_hero", "prestige"]

var _out := ""


# Reads the command line, uses its own save and settings, takes the shots, cleans up and quits.
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("terms_shot: give the out folder")
		quit(1)
		return
	_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	await process_frame
	var save := root.get_node("SaveData")
	save.path = SAVE_PATH
	save.settings_path = SETTINGS_PATH
	var asked := Array(args.slice(1)).filter(func(arg: String) -> bool: return not arg.begins_with("--"))
	for part: String in PARTS:
		if not asked.is_empty() and part not in asked:
			continue
		_remove_files()
		save.load_save()
		save.unlock_town(TOWN)
		save.free_hero(HERO)
		await call("_" + part, save)
	_remove_files()
	quit()


# Enemies: each in a run of its own, a little to the Hero's side.
func _mustering(_save: Node) -> void:
	var run := await _run()
	for at: Vector2 in [Vector2(-120, -60), Vector2(110, -70), Vector2(-90, 80)]:
		_stack(run, "pikeman", "blue", at)
	_stack(run, "gnoll", "red", Vector2(120, 70))
	await _map_shot("mustering", run, Vector2.ZERO)


func _warband(_save: Node) -> void:
	var run := await _run()
	_stack(run, "pikeman", "blue", Vector2(150, 0))
	await _map_shot("warband", run, Vector2(110, 0))


func _warhost(_save: Node) -> void:
	var run := await _run()
	_stack(run, "pikeman", "red", Vector2(150, 0))
	await _map_shot("warhost", run, Vector2(110, 0))


func _mini_boss(_save: Node) -> void:
	var run := await _run()
	var raw := _creature("royal_griffin")
	var stats: Dictionary = _factory().create(raw, "mini_boss")
	_factory().scale_mini_boss(stats, raw, 2)
	run.spawn_creature(stats, run.hero.position + Vector2(160, 0))
	await _map_shot("mini_boss", run, Vector2(120, 0))


func _boss(_save: Node) -> void:
	var run := await _run()
	_send_boss(run, Vector2(170, 10))
	await _map_shot("boss", run, Vector2(120, 0))


func _escort(_save: Node) -> void:
	var run := await _run()
	_send_boss(run, Vector2(170, 0))
	_stack(run, "pikeman", "red", Vector2(90, -90))
	_stack(run, "pikeman", "red", Vector2(90, 100))
	await _map_shot("escort", run, Vector2(120, 10))


func _pandora_s_horde(_save: Node) -> void:
	var run := await _run()
	for i in 90:
		var at := Vector2.from_angle(i * 2.4) * (110.0 + 14.0 * sqrt(i) * 1.6)
		run.spawn_creature(_factory().create(_creature(["gnoll", "troglodyte", "pikeman"][i % 3])), run.hero.position + at)
	await _map_shot("pandora_s_horde", run, Vector2.ZERO)


# The Hero's creatures and the crowd.
func _defend(_save: Node) -> void:
	var run := await _run()
	run.allies.add_creatures(1, 11)
	for i in 5:
		run.spawn_creature(_factory().create(_creature("gnoll")), run.hero.position + Vector2(140, -50 + 25 * i))
	await create_timer(1.5).timeout
	await _map_shot("defend", run, Vector2(50, 0))


func _guest(_save: Node) -> void:
	var run := await _run()
	run.allies.add_week_guest(_creature("black_dragon"), run.hero.position + Vector2(90, 0), 1.5)
	await _map_shot("guest", run, Vector2(50, -10))


func _molasses(_save: Node) -> void:
	var run := await _run()
	for i in 40:
		run.spawn_creature(_factory().create(_creature("gnoll")), run.hero.position + Vector2(60 + 22 * (i / 8), -80 + 23 * (i % 8)))
	Input.action_press("move_right")
	await _frames(40)
	await _map_shot("molasses", run, Vector2(40, 0))
	Input.action_release("move_right")


func _pressing(_save: Node) -> void:
	var run := await _run()
	for i in 9:
		run.spawn_creature(_factory().create(_creature("troglodyte")), run.hero.position + Vector2.from_angle(TAU * i / 9.0) * 45.0)
	await _frames(30)
	await _map_shot("pressing", run, Vector2.ZERO)


func _one_shot_protection(_save: Node) -> void:
	var run := await _run()
	var enemy: Node = run.spawn_creature(_factory().create(_creature("champion")), run.hero.position + Vector2(140, 0))
	await _frames(SETTLE_FRAMES)
	enemy.take_damage(enemy.max_hp * 3.0)
	# Past the white flash of the hit.
	await create_timer(0.25).timeout
	await _map_shot("one_shot_protection", run, Vector2(90, 0), 1)


# The run's goals and its end.
func _impossible(save: Node) -> void:
	root.get_node("DebugConsole").execute("unlock_difficulties")
	root.get_node("Settings").difficulty = "impossible"
	root.get_node("DebugConsole").execute("impossible_plus 5")
	var lobby: Control = load("res://ui/hero_select.tscn").instantiate()
	save.mark_notice_seen(lobby.PLUS_NOTICE)
	root.add_child(lobby)
	await _window_shot("impossible", lobby, Rect2i(660, 490, 350, 84))


func _tavern_quest(_save: Node) -> void:
	var tavern: Control = load("res://ui/tavern_window.gd").new()
	root.add_child(tavern)
	await _window_shot("tavern_quest", tavern, Rect2i(290, 100, 700, 330))


func _seer_s_treasure(_save: Node) -> void:
	var run := await _run()
	run.map_objects.place(run.map_objects.find("seers_hut"), run.hero.position)
	await create_timer(1.0).timeout
	await _window_shot("seer_s_treasure", run, Rect2i(328, 60, 624, 600))


func _artifact_hunt(save: Node) -> void:
	save.add_building(TOWN, load("res://scripts/town_rules.gd").GRAIL, {})
	var run := await _run()
	await _frames(30)
	root.get_node("DebugConsole").execute("puzzle 2")
	await create_timer(2.5).timeout
	await _window_shot("artifact_hunt", run, Rect2i(240, 60, 800, 600))


func _tactical_retreat(_save: Node) -> void:
	var run := await _run()
	run._end_run("retreat")
	await create_timer(2.5).timeout
	await _window_shot("tactical_retreat", run, Rect2i(236, 180, 612, 324))


# The Town and the endgame.
func _research(save: Node) -> void:
	save.add_building(TOWN, "mage_guild", {})
	await _centred_shot("research", load("res://ui/mage_guild_window.gd").new(TOWN))


func _ultimate(save: Node) -> void:
	_grails(save, 9)
	save.mark_ultimate_seen("spells", "slow")
	await _centred_shot("ultimate", load("res://ui/info_cards.gd").spell_reference("slow"))


func _twinfact(save: Node) -> void:
	await _forge("twinfact", "twin", save, ["skull_helmet", "helm_of_chaos"])


func _quarterfact(save: Node) -> void:
	await _forge("quarterfact", "quarter", save, ["centaurs_axe", "blackshard_of_the_dead_knight",
			"greater_gnolls_flail", "sword_of_hellfire"])


func _secondary_hero(save: Node) -> void:
	_grails(save, 6)
	save.free_hero("rion")
	save.set_secondary_hero(HERO, "rion")
	root.get_node("DebugConsole").execute("secondary_joins on")
	var run := await _run()
	await _map_shot("secondary_hero", run, Vector2.ZERO)


func _prestige(save: Node) -> void:
	save.set_prestige(3)
	# The menu would ask about looking for updates.
	load("res://scripts/update_check.gd").checked_this_session = true
	var menu: Control = load("res://ui/main_menu.tscn").instantiate()
	root.add_child(menu)
	await _window_shot("prestige", menu, Rect2i(982, 66, 54, 50))


# That many Towns with their Grail building.
func _grails(_save_data: Node, count: int) -> void:
	root.get_node("DebugConsole").execute("grail_buildings %d" % count)


# The Artifact Forge with these parts on the anvil.
func _forge(name: String, kind: String, save: Node, parts: Array) -> void:
	_grails(save, 5)
	save.add_resource("gold", 20000)
	for id: String in parts:
		save.add_artifact(TOWN, id)
	var forge: Control = load("res://ui/forge_window.gd").new()
	forge.town_id = TOWN
	root.add_child(forge)
	await _frames(2)
	forge.set_kind(kind)
	for id: String in parts:
		forge.add_part(id)
	await _window_shot(name, forge, Rect2i(470, 136, 370, 188))


func _factory() -> Script:
	return load("res://scripts/enemy_factory.gd")


# A creature's entry.
func _creature(id: String) -> Dictionary:
	for raw: Dictionary in root.get_node("ContentFilter").all_creatures():
		if raw["id"] == id:
			return raw
	return {}


# A Warband ("blue") or Warhost ("red") that far from the Hero.
func _stack(run: Node, id: String, tier: String, at: Vector2) -> void:
	run.spawn_creature(_factory().create_stack(_creature(id), tier, 5 if tier == "blue" else 20, _creature(WEEK)),
			run.hero.position + at)


func _send_boss(run: Node, at: Vector2) -> void:
	var raw := _creature("angel")
	var stats: Dictionary = _factory().create(raw, "boss")
	_factory().scale_boss(stats, raw, 1, false)
	run.spawn_creature(stats, run.hero.position + at)


# A run with no creatures coming and the Hero unhurt.
func _run() -> Node:
	var run: Node = load("res://scenes/run.tscn").instantiate()
	root.add_child(run)
	run.start(HERO)
	run.set_spawning(false)
	run.hero.invulnerable = true
	await _frames(SETTLE_FRAMES)
	return run


# Waits that many frames.
func _frames(count: int) -> void:
	for i in count:
		await process_frame


# The map round a point beside the Hero, then the run is let go.
func _map_shot(name: String, run: Node, beside: Vector2, wait := SETTLE_FRAMES) -> void:
	await _frames(wait)
	var middle := Vector2i(run.hero.get_global_transform_with_canvas() * beside)
	var whole := root.get_texture().get_image()
	var box := Rect2i(middle - VIEW / 2, VIEW).intersection(Rect2i(Vector2i.ZERO, whole.get_size()))
	whole.get_region(box).save_png(_out.path_join(name + ".png"))
	run.queue_free()
	await _frames(2)


# A window in the middle of the screen.
func _centred_shot(name: String, window: Control) -> void:
	var holder := CenterContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(holder)
	holder.add_child(window)
	await _window_shot(name, holder)


# What the window shows: the part given, or all but the empty ground round it.
func _window_shot(name: String, node: Node, part := Rect2i()) -> void:
	await _frames(SETTLE_FRAMES)
	var whole := root.get_texture().get_image()
	whole.get_region(part if part.size != Vector2i.ZERO else _drawn(whole)).save_png(_out.path_join(name + ".png"))
	node.queue_free()
	await _frames(2)


# The part of the picture that differs from its top left corner.
func _drawn(image: Image) -> Rect2i:
	var back := image.get_pixel(0, 0)
	var box := Rect2i()
	for y in range(0, image.get_height(), 4):
		for x in range(0, image.get_width(), 4):
			var c := image.get_pixel(x, y)
			if absf(c.r - back.r) + absf(c.g - back.g) + absf(c.b - back.b) > 0.06:
				var here := Rect2i(x, y, 4, 4)
				box = here if box.size == Vector2i.ZERO else box.merge(here)
	return box if box.size != Vector2i.ZERO else Rect2i(Vector2i.ZERO, image.get_size())


# Deletes this script's own save and settings files and their copies.
func _remove_files() -> void:
	for path: String in [SAVE_PATH, SETTINGS_PATH]:
		for suffix: String in ["", ".bak", ".reset.bak"]:
			if FileAccess.file_exists(path + suffix):
				DirAccess.remove_absolute(path + suffix)
