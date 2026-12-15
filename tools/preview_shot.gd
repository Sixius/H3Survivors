extends SceneTree
## How a spell or skill looks in the game, for the main editor's Spells and
## Skills tabs (tools/previews.py):
##     godot --path . --position -20000,-20000 --fixed-fps 30 --script tools/preview_shot.gd -- cards  <spell|skill> <id> <out folder> [<changes.json>]
##     godot ...                                                                             -- effect spell         <id> <out folder> [<changes.json>]
## changes.json holds the editor's unsaved changes, for this preview only:
##   entry:    the spell's or skill's whole entry, in place of the file's
##   settings: {Settings property: value} (mass_spells_at, protection_on_creatures)
##   level:    effect: the spell's level, 1 to 4
##   power:    effect: the Hero's Spell Power
## cards writes card_<level>.png for each level (and card_all.png, the spell
## browser's card), as InfoCards draws them. effect casts the spell once in a
## run among enemies that don't fall, and writes sheet.webp (FRAMES pictures,
## COLUMNS to a row) and stats.json: what the cast did, every value by level
## and the damage by Spell Power, as SpellBase works them out.
## Needs a window (not --headless). Uses its own save and settings files,
## removed at the end.

const FILES := {"spell": ["res://data/spells.json", "spells"], "skill": ["res://data/skills.json", "skills"]}
const SETTLE_FRAMES := 8
const LEVELS := 4
## The film: so many pictures, one every STEP frames of 30 a second, of VIEW
## round the Hero, at SHRINK of the game's size.
const FRAMES := 60
const COLUMNS := 8
const STEP := 2
const VIEW := Vector2i(640, 480)
const SHRINK := 0.75
## Frames filmed before the cast.
const LEAD := 8
## The enemies: how many, how far, and whose; the undead for spells only they feel.
const ENEMIES := 16
const NEAR := 90.0
const FAR := 260.0
const ENEMY := "pikeman"
const UNDEAD := "zombie"
## And for spells only shooters feel (Forgetfulness).
const SHOOTER := "archer"
## How far the nearest and farthest stand for Teleport, which waits for a crowd.
const CROWDED := Vector2(50.0, 150.0)
## Where Dimension Door is clicked, from the Hero.
const DOOR := Vector2(180.0, -100.0)
## Hit Points enough that none falls and every blow counts whole.
const LASTING := 1000000.0
const MOST_POWER := 30

var _changes: Dictionary = {}
# Named by process, so two previews at once don't share them.
var _save_path := "user://preview_shot_save_%d.json" % OS.get_process_id()
var _settings_path := "user://preview_shot_settings_%d.json" % OS.get_process_id()


# Reads the command line, uses its own save and settings, draws, cleans up and quits.
func _initialize() -> void:
	var args: Array = Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return not a.begins_with("--"))
	if args.size() < 4 or not args[0] in ["cards", "effect"] or not FILES.has(args[1]):
		push_error("preview_shot: give cards or effect, spell or skill, an id and a folder")
		quit(1)
		return
	if args.size() > 4:
		var read: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[4]))
		_changes = read if read is Dictionary else {}
	await process_frame
	var save := root.get_node("SaveData")
	save.path = _save_path
	save.settings_path = _settings_path
	_remove_files()
	save.load_save()
	var settings := root.get_node("Settings")
	# Off the screen the window never has the focus: "Pause when away" would open the pause menu.
	settings.pause_on_focus_loss = false
	var wanted: Dictionary = _changes.get("settings", {})
	for setting: String in wanted:
		settings.set(setting, wanted[setting])
	# Loaded, not named: a script run this way can't name the game's classes.
	for town: String in load("res://scripts/town_rules.gd").town_ids():
		save.unlock_town(town)
		save.add_building(town, "grail", {})
	save.mark_ultimate_seen(FILES[args[1]][1], args[2])
	save.free_hero("orrin")
	var done := false
	if args[0] == "cards":
		done = await _cards(args[1], args[2], args[3])
	else:
		done = await _effect(args[2], args[3])
	await _frames(2)
	_remove_files()
	quit(0 if done else 1)


# The entry as the editor has it, in the data the game reads.
func _use_entry(kind: String, id: String) -> void:
	var entry: Variant = _changes.get("entry")
	if not entry is Dictionary:
		return
	var entries: Array = load("res://scripts/json_file.gd").cached(FILES[kind][0])[FILES[kind][1]]
	for i in entries.size():
		if entries[i]["id"] == id:
			entries[i] = entry
			return
	entries.append(entry)


# ---------------------------------------------------------------- the cards

func _cards(kind: String, id: String, folder: String) -> bool:
	_use_entry(kind, id)
	var cards: Script = load("res://ui/info_cards.gd")
	var made := {}
	for level in range(1, _levels_of(kind, id) + 1):
		made["card_%d" % level] = cards.spell(id, level) if kind == "spell" else cards.skill(id, level)
	if kind == "spell":
		made["card_all"] = cards.spell_reference(id)
	for name: String in made:
		var card: Control = made[name]
		if card == null:
			return false
		root.add_child(card)
		# The text's height settles over a few frames.
		await _frames(SETTLE_FRAMES)
		var rect := Rect2i(card.get_global_rect()).intersection(Rect2i(Vector2i.ZERO, root.get_texture().get_size()))
		root.get_texture().get_image().get_region(rect).save_png(folder.path_join(name + ".png"))
		card.queue_free()
		await _frames(1)
	return true


# How many levels an entry has texts for.
func _levels_of(kind: String, id: String) -> int:
	var data: Dictionary = load("res://scripts/spells/spell_data.gd").find(id) if kind == "spell" \
			else load("res://scripts/skill_manager.gd").find(id)
	return clampi((data.get("level_descriptions", []) as Array).size(), 1, LEVELS)


# ---------------------------------------------------------------- the effect

func _effect(id: String, folder: String) -> bool:
	var run: Node = load("res://scenes/run.tscn").instantiate()
	root.add_child(run)
	run.start("orrin")
	run.set_spawning(false)
	run.hero.invulnerable = true
	await _frames(SETTLE_FRAMES)
	# After the run starts, which reads the data files again.
	_use_entry("spell", id)
	var spells: Variant = run.hero.spellbook
	for known: String in spells.ids():
		spells.remove(known)
	if not spells.acquire(id):
		return false
	var spell: RefCounted = spells.get_spell(id)
	spell.level = clampi(int(_changes.get("level", 1)), 1, LEVELS)
	var skills: Dictionary = run.hero.stats.base_primary_skills()
	skills["spell_power"] = int(_changes.get("power", 5))
	run.hero.stats.set_primary_skills(skills)
	var stats := _numbers(run.hero, spell)

	# Cast here, by hand, and by nothing else.
	spells.set_process(false)
	# The Hero's own creatures only where the spell needs them, so nothing else
	# hides it or hurts anyone.
	for ally: Node in run.allies.all():
		run.allies.remove(ally.creature_id)
	if spell.rules().get("target") == "allies" or (spell.data["behavior"] == "guest" and spell.data.get("guest_source") != "enemy"):
		_army(run, "undead" in spell.data.get("only_stack_flags", []))
	var enemies := _enemies(run, spell)
	for child in run.get_children():
		if child is CanvasLayer:
			child.visible = false
	run.hero.hp = run.hero.max_hp() * 0.5
	await _frames(SETTLE_FRAMES)

	var cell := Vector2i(Vector2(VIEW) * SHRINK)
	var frames := _film_frames(spell)
	var sheet := Image.create(cell.x * COLUMNS, cell.y * ceili(float(frames) / COLUMNS), false, Image.FORMAT_RGB8)
	var tally: Script = load("res://scripts/debug/damage_tally.gd")
	tally.reset()
	var health: float = run.hero.hp
	var cast := false
	var immune := {}
	for frame in frames:
		if frame == LEAD:
			for creature in enemies:
				creature.immune.connect(func(who: Node) -> void: immune[who] = true)
			if spell.data["behavior"] == "teleport":
				spell.set("_clicked", run.hero.position + DOOR)
			cast = spell.cast()
		for step in STEP:
			await process_frame
			if cast:
				spell.update(1.0 / 30.0)
				spells.update_effects()
		var whole := root.get_texture().get_image()
		# The Hero's spot on the screen, where the camera keeps them.
		var middle := Vector2i(run.hero.get_global_transform_with_canvas().origin)
		var corner := (middle - VIEW / 2).clamp(Vector2i.ZERO, whole.get_size() - VIEW)
		var picture := whole.get_region(Rect2i(corner, VIEW))
		picture.resize(cell.x, cell.y, Image.INTERPOLATE_LANCZOS)
		picture.convert(Image.FORMAT_RGB8)
		sheet.blit_rect(picture, Rect2i(Vector2i.ZERO, cell), Vector2i(frame % COLUMNS * cell.x, frame / COLUMNS * cell.y))
	sheet.save_webp(folder.path_join("sheet.webp"), true, 0.8)

	var hurt := 0
	for creature in enemies:
		if is_instance_valid(creature) and creature.max_hp == LASTING and creature.hp < LASTING:
			hurt += 1
	stats["film"] = {"frames": frames, "columns": COLUMNS, "width": cell.x, "height": cell.y, "fps": 30.0 / STEP, "cast_at": LEAD}
	stats["cast"] = {"done": cast, "enemies": ENEMIES, "hurt": hurt, "immune": immune.size(),
			"damage": tally.totals.get("spell/" + id, 0.0), "healed": maxf(run.hero.hp - health, 0.0),
			"seconds": float(frames - LEAD) * STEP / 30.0}
	var out := FileAccess.open(folder.path_join("stats.json"), FileAccess.WRITE)
	out.store_string(JSON.stringify(stats))
	out.close()
	run.queue_free()
	return true


# How many pictures the film has: FRAMES, or as many as it takes to see what
# happens when the spell's time is up (Ultimate Fire Shield's flames flying off,
# Fire Wall's dying down).
func _film_frames(spell: RefCounted) -> int:
	var seconds: float = spell.stat("duration") + 0.4
	if spell.stat("burst") > 0.0:
		seconds += spell.stat("burst_reach") / maxf(spell.stat("burst_speed"), 1.0)
	elif not root.get_node("AssetDB").has_texture(spell.art("end")):
		return FRAMES
	return maxi(FRAMES, LEAD + ceili(seconds * 30.0 / STEP))


# Two stacks of the Hero's, for the spells cast on them.
func _army(run: Node, undead: bool) -> void:
	if undead:
		run.hero.town = "necropolis"
	for creature: String in (["skeleton", "walking_dead"] if undead else ["pikeman", "archer"]):
		run.allies.add(creature)
	for ally: Node in run.allies.all():
		run.allies.add_creatures(int(ally.raw["level"]), 9)


# Enemies standing all round the Hero, nearer and farther in turn.
func _enemies(run: Node, spell: RefCounted) -> Array[Node]:
	var made: Array[Node] = []
	var factory: Script = load("res://scripts/enemy_factory.gd")
	var id := UNDEAD if "undead" in spell.data.get("only_flags", []) \
			else SHOOTER if spell.data.get("creature_effect") == "forget" else ENEMY
	var near := NEAR
	var far := FAR
	if spell.data["behavior"] == "teleport":
		near = CROWDED.x
		far = CROWDED.y
	var raw: Dictionary = {}
	for creature: Dictionary in load("res://scripts/json_file.gd").cached("res://data/creatures_h3.json")["creatures"]:
		if creature["id"] == id:
			raw = creature
	for i in ENEMIES:
		var away := lerpf(near, far, float(i * 5 % ENEMIES) / (ENEMIES - 1))
		var creature: Node = run.spawn_creature(factory.create(raw), run.hero.position + Vector2.from_angle(TAU * i / ENEMIES) * away)
		# Hypnotize takes only the weak: they keep their own Hit Points.
		if spell.data.get("guest_source") != "enemy":
			creature.max_hp = LASTING
			creature.hp = LASTING
		made.append(creature)
	return made


# Every value of the spell by level, what a cast costs and how long it fills,
# and the damage of one hit by Spell Power; the spell's level and the Hero's
# Spell Power are left as they were.
func _numbers(hero: Node, spell: RefCounted) -> Dictionary:
	var level: int = spell.level
	var skills: Dictionary = hero.stats.base_primary_skills()
	var rules: Dictionary = spell.rules()
	var names: Dictionary = {}
	for block: Dictionary in [rules["base"]] + (rules["levels"] as Dictionary).values():
		for name: String in block:
			if block[name] is float or block[name] is int or block[name] is bool:
				names[name] = true
	for name: String in ["per_power", "potency"]:
		names.erase(name)
	var top: int = load("res://scripts/spells/spell_base.gd").top_level(spell.data)
	var values := {}
	var curve: Array = []
	var costs: Array = []
	var seconds: Array = []
	for at in range(1, top + 1):
		spell.level = at
		for name: String in names:
			values.get_or_add(name, []).append(spell.stat(name))
		costs.append(spell.mana_cost())
		seconds.append(spell.mana_cost() / maxf(hero.spellbook.mana_per_second(), 0.001))
		if names.has("damage"):
			var line: Array = []
			for power in MOST_POWER + 1:
				skills["spell_power"] = power
				hero.stats.set_primary_skills(skills)
				line.append(spell.stat("damage"))
			curve.append(line)
			skills["spell_power"] = int(_changes.get("power", 5))
			hero.stats.set_primary_skills(skills)
	spell.level = level
	return {"levels": top, "values": values, "damage_by_power": curve, "mana_cost": costs, "fill_seconds": seconds}


# Waits that many frames.
func _frames(count: int) -> void:
	for i in count:
		await process_frame


# Deletes this script's own save and settings files and their copies.
func _remove_files() -> void:
	for path: String in [_save_path, _settings_path]:
		for suffix: String in ["", ".bak", ".reset.bak"]:
			if FileAccess.file_exists(path + suffix):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(path + suffix))
