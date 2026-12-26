# gdlint: disable=duplicated-load
extends "res://test/smoke/smoke_group.gd"
## Smoke checks: a run: the Hero, enemies, resources, chests, level-ups, the HUD, the endings and effects.


func _test_run() -> void:
	var save: Node = _node("SaveData")
	save.add_artifact("necropolis", "ring_of_vitality")
	save.set_artifact_preset("necropolis", save.chosen_artifact_preset("necropolis"), ["ring_of_vitality"])
	var run: Node2D = load("res://scenes/run.tscn").instantiate()
	root.add_child(run)
	# The one run whose ground is drawn (smoke.gd hides the others').
	run._ground.show()
	run.start("sandro")
	run.set_spawning(false)
	run.experience.set_process(false)
	run.allies.remove("skeleton")
	await _frames(2)
	var hero: Node2D = run.hero
	_check(hero != null and hero.hp == hero.max_hp(), "run starts with a full-health Hero")
	_check(hero.artifacts.ids().has("ring_of_vitality") and run.log._healed_total < 1.0,
			"what the ring adds at the start is no healing to the run log: %s" % run.log._healed_total)
	save.reset_artifacts()
	var key := InputEventKey.new()
	key.physical_keycode = KEY_D
	key.pressed = true
	Input.parse_input_event(key)
	await _frames(10)
	_check(hero.position.x > 0.0, "Hero moves")
	var release: InputEventKey = key.duplicate()
	release.pressed = false
	Input.parse_input_event(release)
	hero.take_damage(10.0)
	_check(hero.hp < hero.max_hp(), "Hero takes damage")
	_check(_node("DebugConsole").execute("spawn_dummy 20") == "20 creatures", "spawn_dummy")
	_check(_node("DebugConsole").execute("check_invariants") == "All invariants hold.", "invariants hold")
	var dummy: Node2D = _node("SpatialGrid").all()[0]
	dummy.position += Vector2(1000.0, 0.0)
	_check(_node("DebugConsole").execute("check_invariants").contains("is in cell"),
			"invariants: a creature moved without SpatialGrid.update")
	_node("SpatialGrid").update(dummy)
	_node("DebugConsole").execute("kill_all")
	_check(_node("SpatialGrid").count() == 0, "kill_all")
	await _frames(2)
	_check(_node("DebugConsole").execute("check_invariants") == "All invariants hold.", "invariants hold after kill_all")
	_test_run_music(run)
	run.queue_free()
	await _frames(2)
	_check(_node("DebugConsole").execute("kill_all").begins_with("Unknown"), "run commands end with the run")


# Options' Run music: the combat playlist, or the terrain's track, which waits
# terrain_linger seconds on new ground before it takes over.
func _test_run_music(run: Node2D) -> void:
	if _skip_without_art("the run music following Options and the ground"):
		return
	var settings: Node = _node("Settings")
	var audio: Node = _node("AudioDB")
	var map: Object = run.map
	run.music._music_rules = JsonFile.load_field("res://data/feel.json", "combat_music")
	var tracks: Dictionary = run.music._music_rules["terrain"]
	run.music.follow_run_music(true)
	_check(run.music._run_music == "combat" and audio._playlist_tracks == Array(run.music._music_rules["tracks"]),
			"run music: the combat tracks unless Options say Terrain")
	settings.run_music = "terrain"
	run.music.follow_run_music()
	var here: String = map.terrain_of(map.cell_at(run.hero.position))
	_check(run.music._run_music == here and audio._playlist_tracks == [tracks[here]],
			"on Terrain the ground's own track takes over at once")
	audio.play_music("")
	run.music._run_music = ""
	run.music.follow_run_music(true)
	_check(audio._playlist_tracks == [tracks[here]]
			and audio._fade_seconds == float(run.music._music_rules["terrain_fade"]),
			"the run's first terrain track fades into itself as the later ones do")
	var other := Vector2i(-1, -1)
	for i: int in map.size * map.size:
		var cell := Vector2i(i % map.size, i / map.size)
		if map.terrain_of(cell) != here and tracks.has(map.terrain_of(cell)):
			other = cell
			break
	var start: Vector2 = run.hero.position
	run.hero.position = map.bounds.position + (Vector2(other) + Vector2(0.5, 0.5)) * map.tile
	run.music.follow_run_music()
	_check(other.x >= 0 and run.music._run_music == here, "on new ground the track waits a little")
	run.music._terrain_since -= float(run.music._music_rules["terrain_linger"]) + 1.0
	run.music.follow_run_music()
	var there: String = map.terrain_of(other)
	_check(run.music._run_music == there and audio._playlist_tracks == [tracks[there]], "then the new ground's track plays")
	settings.run_music = "combat"
	run.music.follow_run_music()
	_check(run.music._run_music == "combat" and audio._playlist_tracks == Array(run.music._music_rules["tracks"]),
			"back on Combat the combat tracks return")
	run.hero.position = start


func _test_enemies() -> void:
	var content := _node("ContentFilter")
	var settings := _node("Settings")
	_check(content.creatures("castle").size() == 14 and content.creatures("necropolis").size() == 14,
			"Castle and Necropolis have all 14 creatures")

	var Factory: Script = load("res://scripts/enemy_factory.gd")
	var by_id := {}
	for raw: Dictionary in content.creatures("castle"):
		by_id[raw["id"]] = raw
	var difficulty: String = settings.difficulty
	settings.difficulty = "normal"
	var pikeman: Dictionary = Factory.create(by_id["pikeman"])
	_check(pikeman["hit_points"] > 0 and pikeman["speed"] > 0 and pikeman["damage"] > 0, "stats are derived")
	_check(Factory.create(by_id["angel"], "boss")["hit_points"] > Factory.create(by_id["angel"], "mini_boss")["hit_points"]
			and Factory.create(by_id["angel"], "mini_boss")["hit_points"] > Factory.create(by_id["angel"])["hit_points"],
			"bosses are tougher than mini bosses, which are tougher than the rest")
	settings.difficulty = "hard"
	_check(Factory.create(by_id["pikeman"]) == pikeman, "difficulty leaves creature stats alone")
	settings.difficulty = difficulty

	var clock := _node("GameClock")
	var calendar := _node("Calendar")
	var weeks: Array = []
	var months: Array = []
	var on_week := func(w: int) -> void: weeks.append(w)
	var on_month := func(m: int) -> void: months.append(m)
	var elites: Array = []
	var grid_ref := _node("SpatialGrid")
	var on_note := func(week: int) -> void:
		elites.append([week, grid_ref.all().map(func(c: Node2D) -> String: return c.elite)])
	_node("Events").week_started.connect(on_week)
	_node("Events").month_started.connect(on_month)
	var run: Node2D = load("res://scenes/run.tscn").instantiate()
	root.add_child(run)
	run.start("sandro")
	run.set_spawning(false)
	run.experience.set_process(false)
	run.allies.remove("skeleton")
	await _frames(1)
	run.hero.spellbook.remove("slow")
	_check(is_equal_approx(calendar.day_seconds() * 28.0, 300.0), "a Month lasts 5 minutes")
	# Connected after the run's own handler, so the arrivals are there to see.
	_node("Events").week_started.connect(on_note)
	calendar.skip_to(36)
	_check(weeks == [2, 3, 4, 5, 6] and months == [2], "Weeks and Months turn on schedule")
	await _frames(2)
	var grid := _node("SpatialGrid")
	var kinds: Array = elites.map(func(e: Array) -> Array: return [e[0], e[1].count("mini_boss"), e[1].count("boss")])
	_check(kinds == [[2, 1, 0], [3, 2, 0], [4, 3, 1], [5, 4, 1], [6, 5, 1]],
			"a mini boss each Week and a boss in Week 4: " + str(kinds))
	_node("Events").week_started.disconnect(on_note)
	_node("Events").week_started.disconnect(on_week)
	_node("Events").month_started.disconnect(on_month)
	_node("DebugConsole").execute("kill_all")

	var spawner: Node = run._spawner
	var limits: Array = run._events.value_range(6)
	var worth := float(spawner.week_creature["ai_value"])
	_check(worth >= limits[0] and worth <= limits[1] and spawner.week_value == limits[1],
			"Week 6 is the Week of a creature near its AI value: %d in %s" % [worth, limits])

	var hero: Node2D = run.hero
	var walker: Node2D = run.spawn_creature(pikeman, Vector2(200, 0))
	var from: float = walker.position.distance_to(hero.position)
	var until: float = clock.now() + 0.5
	while clock.now() < until:
		await process_frame
	_check(walker.position.distance_to(hero.position) < from, "enemies chase the Hero")

	# Far off, a mountain ahead is hopped over (Settings.mountain_hop); near, or
	# with the option off, it is walked round.
	var map: RefCounted = run.map
	var far: Vector2i = map.cell_at(hero.position + Vector2(900, 0))
	var ridge: Array[Vector2i] = []
	for dx in range(-6, 1):
		for dy in range(-2, 3):
			var cell := far + Vector2i(dx, dy)
			ridge.append(cell)
	var old_cover: Array = ridge.map(func(cell: Vector2i) -> String: return map.cover_of(cell))
	for cell in ridge:
		map._cover[cell.y * map.size + cell.x] = "mountain" if cell.x - far.x in [-3, -2, -1] else ""
	# The cover changed behind is_rough()'s back: it makes its table again.
	map._rough.clear()
	var hops: bool = settings.mountain_hop
	settings.mountain_hop = true
	var hopper: Node2D = run.spawn_creature(pikeman, map.middle_of(far))
	hopper.behavior.update(hopper, 0.0)
	var landing: Vector2 = hopper.behavior._hop_to
	_check(hopper.behavior._hop_done >= 0.0 and not map.is_rough(landing)
			and map.cell_at(landing).x < far.x - 3, "a far enemy hops over a mountain in its way")
	hopper.behavior._hop_done = -1.0
	hopper.sprite.position.y = 0.0
	hopper.z_index = 0
	settings.mountain_hop = false
	hopper.move_to(map.middle_of(far))
	hopper.behavior.update(hopper, 0.0)
	_check(hopper.behavior._hop_done < 0.0, "with Far enemies hop mountains off, it walks round")
	settings.mountain_hop = hops
	hopper.vanish()
	for i in ridge.size():
		map._cover[ridge[i].y * map.size + ridge[i].x] = old_cover[i]
	map._rough.clear()

	var flyer: Node2D = run.spawn_creature(Factory.create(by_id["griffin"]), Vector2(0, 250))
	await _frames(2)
	_check(flyer.airborne, "flyers fly in")
	flyer.move_to(hero.position + Vector2(0, 20))
	await _frames(2)
	_check(not flyer.airborne, "flyers land to attack")
	flyer.move_to(hero.position + Vector2(0, 250))
	await _frames(2)
	_check(flyer.airborne, "flyers take off again")

	walker.move_to(hero.position + Vector2(3, 0))
	await _frames(2)
	_check(walker.position.distance_to(walker.contact_spot(hero)) >= walker.radius + 21.0, "enemies stay out of the Hero's space")

	var results: Array = []
	var logs: Array = []
	var on_end := func(result: String, stats: Dictionary) -> void:
		results.append(result)
		logs.append(stats.get("log", {}))
	_node("Events").run_ended.connect(on_end)
	# What the run's log is told on the way: healing, Experience and a boss.
	hero.hp = hero.max_hp() - 30.0
	var heals: Array = []
	var on_heal := func(amount: float, source: String) -> void: heals.append([amount, source])
	hero.healed.connect(on_heal)
	_check(is_equal_approx(hero.heal(10.0, "spell/cure"), 10.0) and is_equal_approx(hero.heal(99.0, "spell/cure"), 20.0)
			and hero.heal(5.0, "spell/cure") == 0.0 and heals.size() == 2 and heals[0] == [10.0, "spell/cure"],
			"healing the Hero stops at the most and says what healed: " + str(heals))
	hero.healed.disconnect(on_heal)
	run.experience.gain(1.0, "chest")
	run.spawn_creature(Factory.create(by_id["angel"], "boss"), hero.position + Vector2(0, 2000))
	walker.move_to(hero.position)
	hero.hp = 0.5
	var deadline: float = clock.now() + 2.0
	while hero.is_alive() and clock.now() < deadline:
		await process_frame
	await _frames(2)
	_check(results == ["defeat"] and not hero.is_alive() and paused, "contact can bring Defeat")
	var run_log: Dictionary = logs[0] if not logs.is_empty() else {}
	var last_hit: Dictionary = run_log["last_hits"].back() if not run_log.get("last_hits", []).is_empty() else {}
	var last_day: Dictionary = run_log["days"].back() if not run_log.get("days", []).is_empty() else {}
	_check(last_day.get("hit_points_low", 1.0) == 0.0 and last_day.has("experience")
			and run_log.get("healed", -1.0) >= 0.0 and last_day.get("healed", -1.0) == run_log.get("healed"),
			"the log's last Day holds the lowest Hit Points, the healing and the Experience: " + str(last_day))
	_check(str(last_hit.get("source", "")).begins_with("contact/") and last_hit.get("hit_points_left", 1.0) == 0.0
			and not run_log["days"].is_empty() and run_log["end"]["level"] >= 1
			and not run_log["start"]["primary_skills"].is_empty() and JSON.stringify(run_log) != "",
			"and the run's log tells what from: " + str(last_hit))
	var boss: Dictionary = run_log["bosses"].back() if not run_log.get("bosses", []).is_empty() else {}
	_check(is_equal_approx(run_log.get("healed_by", {}).get("spell/cure", 0.0), 30.0)
			and run_log["healed_by"].has("regeneration") and run_log.get("experience_by", {}).get("chest", 0.0) == 1.0
			and boss.get("id", "") == "angel" and boss.get("slain", true) == false and boss.has("lived")
			and boss.get("rule", "") == "elite"
			and boss.has("hero_hurt") and not boss.has("hurt_before"),
			"the log tells healing and Experience by source, and the boss left alive: " + str(boss))
	var last_week: Dictionary = run_log["weeks"].back() if not run_log.get("weeks", []).is_empty() else {}
	_check(run_log.get("slowed", {}).has("molasses") and run_log.get("mana", {}).get("regenerated", -1.0) >= 0.0
			and run_log.get("siege_fight", null) is Dictionary and run_log.get("bank_fights", null) is Array
			and last_week.has("held_peak") and last_week.has("alive_at_end") and last_week.has("slowed_seconds"),
			"the log tells the Hero slowed, mana, sieges and banks, and each Week's held and alive: " + str(last_week))
	_check(run_log.get("casts") is Dictionary and run_log.get("artifacts_found") is Array
			and run_log.get("visits") is Array and run_log.get("banished") is Array and run_log.has("redraws")
			and not run_log["weeks"].is_empty() and run_log["weeks"][0].get("dealt_by") is Dictionary
			and run_log["weeks"][0].get("hurt_by") is Dictionary and not run_log["weeks"][0]["hurt_by"].is_empty(),
			"and holds casts, artifacts, visits, banishes and each Week's damage dealt and taken by source")
	_check(run_log.get("spawned") is Dictionary and not run_log["spawned"].is_empty()
			and run_log.get("slain") is Dictionary and run_log["spawned"].has("angel/boss"),
			"and counts the creatures that came and died, by kind: " + str(run_log.get("spawned")))
	var ultimate: Dictionary = run_log.get("ultimate", {})
	_check(ultimate.get("secondary_hero") is String and ultimate.get("wishes") is Array
			and ultimate.get("unlocked") is Array and run_log.get("settings", {}).has("town_portal_cancel"),
			"and which Ultimate parts it was played with: " + str(ultimate))
	_node("Events").run_ended.disconnect(on_end)
	run.queue_free()
	await _frames(2)
	_check(not paused and grid.count() == 0, "leaving after Defeat tidies up")


func _test_adelaide() -> void:
	var run: Node2D = load("res://scenes/run.tscn").instantiate()
	root.add_child(run)
	run.start("adelaide")
	run.set_spawning(false)
	run.hero.invulnerable = true
	var allies: Array = run.allies.all().map(func(a: Node) -> String: return a.creature_id)
	_check(allies == ["pikeman"] and run.hero.spellbook.ids() == ["frost_ring"]
			and run.hero.skills.level("wisdom") == 2, "Adelaide starts with a Pikeman, Frost Ring and Wisdom")
	var skills: RefCounted = run.hero.skills
	var per := float(HeroData.find("adelaide")["specialty"]["per_level"])
	_check(is_equal_approx(skills.spell_mult("frost_ring", 1), 1.0 + per)
			and is_equal_approx(skills.spell_mult("frost_ring", 3), 1.0 + per / 3.0)
			and skills.spell_mult("magic_arrow", 1) == 1.0, "Frost Ring specialty, stronger against the weak")
	run.allies.remove("pikeman")
	var spell: RefCounted = run.hero.spellbook.get_spell("frost_ring")
	run.hero.spellbook.set_process(false)
	spell.clear()
	var spot: Vector2 = run.hero.position + Vector2(150, 0)
	var Factory: Script = load("res://scripts/enemy_factory.gd")
	var stats: Dictionary = Factory.create(_node("ContentFilter").creatures("castle")[0])
	# Positions are from the Hero.
	var middle: Node2D = run.spawn_creature(stats, Vector2(150, 0))
	var ringed: Node2D = run.spawn_creature(stats, Vector2(195, 0))
	middle.hp = 1000.0
	ringed.hp = 1000.0
	spell._pending.append({"spot": spot, "at": 0.0, "mark": run.hero.spellbook.take_effect(
			spell.art("area"), spot, Vector2.ONE, true)})
	spell.update(0.0)
	_check(middle.hp == 1000.0 and ringed.hp < 1000.0, "Frost Ring spares its middle")
	run.queue_free()
	await _frames(2)


func _test_resources() -> void:
	var save := _node("SaveData")
	var clock := _node("GameClock")
	_remove_save()
	save.load_save()
	var run: Node2D = load("res://scenes/run.tscn").instantiate()
	root.add_child(run)
	run.start("sandro")
	run.set_spawning(false)
	run.hero.invulnerable = true
	var manager: Node = run.resources
	# Before the second Day, whose halls' gold would count as owned.
	clock._elapsed = clock.now() + 6.0
	await _frames(2)
	var piles: Array = manager.piles()
	var view: Vector2 = root.get_visible_rect().size
	_check(piles.size() == 1 and not Rect2(run.hero.position - view / 2.0, view).has_point(piles[0]["node"].position),
			"a pile appears just off screen")
	var first: Dictionary = piles[0].duplicate()
	# What it comes to on this difficulty.
	first["amount"] = manager.worth(first["resource"], first["amount"])
	_check(save.resources().is_empty(), "nothing is owned before it is picked up")
	first["node"].position = run.hero.position
	await _frames(2)
	# In a run a pickup is saved a little later (SaveData.hold_saves), and saved
	# whenever what waits is let go.
	_check(save.has_unsaved(), "in a run a pile picked up waits a moment to be saved")
	save.flush_saves()
	save.load_save()
	_check(save.resources() == {first["resource"]: first["amount"]} and manager.collected == save.resources(),
			"a pile the Hero reaches is theirs and saved")
	await _frames(1)
	_check(run._hud._amounts[first["resource"]].text == "%d (%d)" % [first["amount"], first["amount"]],
			"the HUD shows what the run gathered and, in brackets, what is owned")
	var minimap: Control = run._hud.minimap
	var camera: Camera2D = run.hero.get_node("Camera2D")
	var home := camera.position
	_check(minimap.is_explored(run.map.cell_at(run.hero.position)) and not minimap.is_explored(Vector2i.ZERO),
			"the minimap shows the land around the Hero and not beyond")
	minimap._start_peek(minimap.to_minimap(run.hero.position) + Vector2(8, 0))
	_check(clock.is_paused() and minimap.is_peeking() and camera.position.x > home.x,
			"holding the minimap pauses and shows that spot")
	minimap._end_peek()
	_check(not clock.is_paused() and camera.position == home, "letting go goes back to the Hero")
	_check(not run._shroud.visible, "no shroud over the map while riding")
	minimap._start_peek(Vector2.ZERO)
	_check(camera.position != home and run._shroud.visible and not minimap.is_explored(Vector2i.ZERO),
			"unseen land can be looked at too, under the shroud")
	minimap._end_peek()
	_check(camera.position == home and not run._shroud.visible, "the shroud goes with the look")
	var settings := _node("Settings")
	settings.minimap_look_pauses = false
	minimap._start_peek(minimap.to_minimap(run.hero.position) + Vector2(8, 0))
	_check(not clock.is_paused() and minimap.is_peeking(), "with Pause while looking off, the game goes on")
	minimap._end_peek()
	settings.minimap_look_pauses = true
	settings.minimap_look = false
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = minimap.to_minimap(run.hero.position)
	minimap._gui_input(click)
	_check(not minimap.is_peeking() and not clock.is_paused(), "with Click to look off, the minimap is only a map")
	settings.minimap_look = true
	for i in 40:
		manager.drop("gold", 100, run.hero.position + Vector2(2000 + i, 0))
	_check(manager.piles().size() == 12, "piles are limited")
	run.hero.invulnerable = false
	run.hero.lose(run.hero.hp + 1.0, "test")
	await _frames(2)
	_check(save.resources()[first["resource"]] == first["amount"], "resources are kept after a defeat")
	run.queue_free()
	await _frames(1)
	_remove_save()
	save.load_save()


func _test_chests() -> void:
	var save := _node("SaveData")
	var clock := _node("GameClock")
	_remove_save()
	save.load_save()
	var run: Node2D = load("res://scenes/run.tscn").instantiate()
	root.add_child(run)
	run.start("sandro")
	run.set_spawning(false)
	run.hero.invulnerable = true
	run.resources.set_process(false)
	var manager: Node = run.chests
	# Plain chests first; one in twenty would otherwise hold an artifact.
	manager._rules["artifact_weight"] = 0.0
	clock._elapsed = clock.now() + 61.0
	await _frames(2)
	var view: Vector2 = root.get_visible_rect().size
	_check(manager.positions().size() == 1
			and not Rect2(run.hero.position - view / 2.0, view).has_point(manager.positions()[0]),
			"a chest appears just off screen")
	manager.drop(run.hero.position)
	# A start on a road puts the chest beside it, which may be out of reach.
	run.hero.position = manager.positions()[-1]
	await _frames(3)
	_check(run.chest_waiting() and clock.is_paused(), "a reached chest asks and pauses")
	# The halls have given gold on the Days gone by.
	var gold_before := int(save.resources().get("gold", 0))
	run.choose_chest("gold")
	await _frames(2)
	var gold := int(save.resources().get("gold", 0)) - gold_before
	var outcomes := [200, 300, 400].map(func(amount: int) -> int: return run.resources.worth("gold", amount))
	_check(gold in outcomes and not clock.is_paused(), "its Gold is kept, as the gold bonus and the difficulty make it")
	manager._rules["artifact_weight"] = 1000000.0
	_check(manager.next_outcome().has("artifact"), "now and then a chest holds an artifact")
	manager._rules["artifact_weight"] = 0.0
	var before: float = run.experience.experience
	manager.drop(run.hero.position)
	# A start on a road puts the chest beside it, which may be out of reach.
	run.hero.position = manager.positions()[-1]
	await _frames(3)
	run.choose_chest("experience")
	await _frames(2)
	_check(run.experience.experience > before and int(save.resources()["gold"]) == gold_before + gold,
			"or it gives Experience instead")
	for i in 8:
		manager.drop(run.hero.position + Vector2(2000 + i, 0))
	_check(manager.positions().size() == 3, "chests are limited")
	run.queue_free()
	await _frames(1)
	_remove_save()
	save.load_save()


func _test_levels() -> void:
	var run: Node2D = load("res://scenes/run.tscn").instantiate()
	root.add_child(run)
	run.start("sandro")
	run.set_spawning(false)
	run.allies.remove("skeleton")
	await _frames(2)
	var hero: Node2D = run.hero
	var experience: Node = run.experience
	_check(hero.skills.ids() == ["necromancy", "sorcery"], "Sandro starts with their secondary skills")
	_check(hero.skills.acquire("logistics") and hero.stats.get_stat("move_speed") > 120.0, "a skill changes stats")
	hero.skills.level_up("logistics")
	hero.skills.level_up("logistics")
	_check(not hero.skills.level_up("logistics"), "skills stop at Expert")

	var Pool: Script = load("res://scripts/level_up_pool.gd")
	var ids: Array = Pool.candidates(hero, JSON.parse_string(
			FileAccess.get_file_as_string("res://data/progression.json"))).map(
			func(o: Dictionary) -> String: return o["id"])
	_check(not "logistics" in ids, "maxed skills are not offered")
	_check(not "fireball" in ids, "a level 3 spell needs Wisdom")
	hero.skills.acquire("wisdom")
	_check("fireball" in Pool.candidates(hero, JSON.parse_string(
			FileAccess.get_file_as_string("res://data/progression.json"))).map(
			func(o: Dictionary) -> String: return o["id"]), "Wisdom opens level 3 spells")
	var offers: Array = Pool.offers(hero, 2)
	var offered: Array = offers.map(func(o: Dictionary) -> String: return o["kind"] + o["id"])
	_check(offers.size() == Pool.choice_count() and offered.all(func(o: String) -> bool: return offered.count(o) == 1),
			"different offers, as many as the rules ask")

	experience.drop(1, hero.position + Vector2(600, 0))
	experience.drop(int(experience.threshold(3)), hero.position + Vector2(20, 0))
	var primary: Dictionary = hero.stats.primary_skills()
	var clock := _node("GameClock")
	var until: float = clock.now() + 3.0
	while run.level_ups._level_screen == null and clock.now() < until:
		await process_frame
	_check(experience.level == 3 and experience.pickup_count() == 1, "near pickups are collected, far ones stay")
	_check(run.level_ups._level_screen != null and paused, "a level-up pauses and shows the choices")
	var total := func(skills: Dictionary) -> int: return skills.values().reduce(
			func(a: int, b: int) -> int: return a + b, 0)
	_check(total.call(hero.stats.primary_skills()) == total.call(primary) + 1, "one primary skill rose")
	var window: Node = run.level_ups._level_screen
	window._armed = true
	window._cards[1].pressed.emit()
	_check(window._cards[1].is_chosen() and run.level_ups._level_screen == window
			and not window._cards[0].is_chosen(), "clicking a card waits for the check mark")
	var focused := root.gui_get_focus_owner()
	await _press_key(KEY_DOWN)
	_check(root.gui_get_focus_owner() == focused, "down stays on the choices")
	var guarded: Node = run.level_ups._level_screen
	guarded._armed = true
	await _press_key(KEY_E)
	_check(is_instance_valid(guarded) and run._input_guard.is_up(),
			"a key right after a window pops up by itself does nothing")
	for key: Key in [KEY_E, KEY_SPACE]:
		var open: Node = run.level_ups._level_screen
		open._armed = true
		run._input_guard._left = 0.0
		await _press_key(key)
		_check(not is_instance_valid(open), "%s takes the choice" % OS.get_keycode_string(key))
	_check(run.level_ups._level_screen == null and not paused, "queued levels are chosen one at a time, then play resumes")
	run.queue_free()
	await _frames(2)


# Presses and lets go of a key.
func _press_key(code: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		await _frames(2)


func _test_hud_and_endings() -> void:
	var save := _node("SaveData")
	DirAccess.remove_absolute(_save_path)
	_remove_save_copies()
	save.load_save()
	var run: Node2D = load("res://scenes/run.tscn").instantiate()
	root.add_child(run)
	run.start("sandro")
	run.set_spawning(false)
	await _frames(2)
	var hud: Node = run._hud
	run.hero.take_damage(40.0)
	await _frames(2)
	_check(hud.health_bar.get_ratio() < 0.7 and "Month 1, Week 1, Day 1" == hud.date_label.text,
			"HUD shows Hit Points and the date")
	var filled := func(grid: Node) -> int:
		return grid.get_children().filter(func(s: Node) -> bool: return s.is_filled()).size()
	_check(filled.call(hud.spell_row) == 1 and filled.call(hud.skill_row) == 2, "HUD shows what is owned")
	_check(hud._army.filter(func(s: TextureRect) -> bool: return s.texture != null).size() == run.allies.all().size(),
			"allies show in the army slots")
	var book: Node = run.hero.spellbook
	var id: String = book.ids()[0]
	book.get_spell(id).mana = book.get_spell(id).mana_cost() / 2.0
	_check(is_equal_approx(book.charge(id), 0.5) or book.mana_mode == "shared", "a spell's charge follows its mana")
	await _frames(1)
	_check(hud.spell_row.get_child(0).charge() < 1.0, "the spell's box fills as mana comes in")
	var camera: Camera2D = run.hero.get_node("Camera2D")
	var view: Vector2 = root.get_visible_rect().size
	_check(camera.position == hud.covered() / 2.0 and view.x / 2.0 - camera.position.x < view.x - hud.covered().x,
			"the Hero is centred in the map, not under the panel")

	for moment: String in ["_winning", "_dying"]:
		run.set(moment, true)
		run.open_system_options()
		run.set(moment, false)
		_check(run._options == null and not paused, "System Options doesn't open while the run is ending (%s)" % moment)
	run.open_system_options()
	await _frames(2)
	_check(paused and run._options != null, "System Options pauses")
	_check(run._options.difficulty_box != null and run._options.difficulty == _node("Settings").difficulty_name(),
			"and names the run's difficulty")
	_check(hud.mana_area.get_rect().encloses(hud.MANA_BOX) and hud.mana_area.position.y < hud.MANA_BOX.position.y - 10.0,
			"the right click on spell points covers the scroll and its value")
	run._options.resumed.emit()
	await _frames(2)
	_check(not paused and run._options == null, "Return to Game resumes")

	var ended: Array = []
	var on_end := func(result: String, stats: Dictionary) -> void: ended.append([result, stats["days"]])
	_node("Events").run_ended.connect(on_end)
	_node("Calendar").skip_to(5)
	run.hero.lose(run.hero.hp + 1.0, "test")
	await _frames(3)
	_check(ended == [["defeat", 5]] and paused and run._end_screen != null, "Defeat screen after the last Hit Point")
	var graphs: Control = run._end_screen.show_statistics()
	await _frames(1)
	var days: Array = run._history.map(func(s: Dictionary) -> int: return s["day"])
	_check(days == [1, 2, 3, 4, 5] and graphs.graph.points().size() == 5, "the statistics follow the Days: " + str(days))
	graphs.show_measure("hit_points")
	_check(graphs.graph.points()[4].y > graphs.graph.points()[0].y, "and show the Hit Points running out")
	graphs.close()
	await _frames(1)
	_check(hud.health_bar.get_ratio() == 0.0, "the HUD keeps up while paused")
	run.queue_free()
	await _frames(2)

	run = load("res://scenes/run.tscn").instantiate()
	root.add_child(run)
	run.start("sandro")
	run.set_spawning(false)
	await _frames(2)
	_check(not paused and run.experience.level == 1 and run.hero.hp == run.hero.max_hp(), "a new run starts clean")
	# A run left from System Options is kept once it has lasted a few Days.
	var kept_before: int = save.recent_runs().size()
	run._keep_left_run("quit")
	_check(save.recent_runs().size() == kept_before, "a run quit on Day 1 is not kept")
	_node("Calendar").skip_to(5)
	await _frames(2)
	run._keep_left_run("restart")
	var left: Dictionary = save.recent_runs()[0]
	_check(save.recent_runs().size() == kept_before + 1 and left.get("left") == "restart" and not left["victory"]
			and left["log"].get("left") == "restart" and save.high_scores().size() == 1
			and "Restarted" in load("res://ui/recent_runs.gd").line(left),
			"a run left on Day 5 is kept as left, with no High Score: " + load("res://ui/recent_runs.gd").line(left))
	ended.clear()
	_node("Calendar").skip_to(85)
	await _frames(3)
	_check(ended == [["victory", 84]], "reaching Month 4, Week 1, Day 1 is a Victory: " + str(ended))
	var scores: Array = save.high_scores()
	_check(scores.size() == 2 and scores[0]["victory"] and not scores[1]["victory"], "both runs are in High Scores")
	var won_run: Dictionary = save.recent_runs()[0]
	var missing: Array = won_run.keys().filter(func(key: String) -> bool: return not left.has(key))
	_check(won_run["victory"] and missing.is_empty(), "the run left keeps every stat a finished run does: " + str(missing))
	_node("Events").run_ended.disconnect(on_end)
	run.queue_free()
	await _frames(2)


func _test_effects() -> void:
	var settings := _node("Settings")
	var clock := _node("GameClock")
	var run: Node2D = load("res://scenes/run.tscn").instantiate()
	root.add_child(run)
	run.start("sandro")
	run.set_spawning(false)
	run.experience.set_process(false)
	run.resources.set_process(false)
	# So nothing else deals damage.
	for ally: Node in run.allies.all():
		run.allies.remove(ally.creature_id)
	run.hero.spellbook.clear()
	var effects: Node = run.effects
	var hero: Node2D = run.hero
	run.spawn_dummies(100)
	var creatures: Array = _node("SpatialGrid").all()
	creatures[0].take_damage(3.0)
	_check(effects.numbers_shown() == 1 and creatures[0].sprite.is_flashing(), "a hit shows a number and a flash")
	clock._elapsed = clock.now() + 1.0
	await _frames(2)
	_check(effects.numbers_shown() == 0 and not creatures[0].sprite.is_flashing(), "both are gone soon after")
	for creature: Node2D in creatures:
		creature.take_damage(100000.0, true)
	_check(effects.numbers_shown() == 60 and effects.bursts_shown() == 60, "effects are limited in number")
	clock._elapsed = clock.now() + 1.0
	await _frames(2)
	_check(effects.numbers_shown() == 0 and effects.bursts_shown() == 0 and "0 used, 60 idle" in effects.pool_text(),
			"effects go back to their pools")
	effects.experience_taken(hero.position)
	_check(effects.bursts_shown() == 1, "taking Experience pops")

	var full: float = hero.hp
	hero.take_damage(5.0, true)
	var after_one: float = hero.hp
	hero.take_damage(5.0, true)
	hero.take_damage(5.0)
	_check(after_one < full and hero.hp == after_one and hero.sprite.is_flashing(),
			"a blow flashes the Hero and leaves them briefly invulnerable")
	clock._elapsed = clock.now() + 1.0
	hero.take_damage(5.0)
	hero.take_damage(5.0)
	_check(hero.hp < after_one - 5.0, "shots don't give invulnerability")

	var camera: Camera2D = hero.get_node("Camera2D")
	await _frames(2)
	_check(not settings.camera_shake and hero.camera_shake == Vector2.ZERO, "camera shake is off by default")
	# Wherever between pixels the Hero stands, the view's corner sits a quarter
	# pixel past a whole one, so what lies still keeps its place against the
	# ground and no picture's edge falls on a pixel's edge.
	var corners: Array[Vector2] = []
	for spot: Vector2 in [hero.position + Vector2(0.37, 0.81), hero.position + Vector2(1.52, 0.09)]:
		hero.position = spot
		await _frames(2)
		var corner := hero.get_viewport().get_canvas_transform().origin
		corners.append(corner - corner.floor())
	_check(camera.offset != Vector2.ZERO and corners[0].is_equal_approx(Vector2.ONE * 0.25)
			and corners[1].is_equal_approx(Vector2.ONE * 0.25),
			"the view stays a quarter pixel past whole pixels as the Hero rides between them")
	settings.camera_shake = true
	hero.take_damage(1.0)
	var moved := false
	for i in 4:
		clock._elapsed = clock.now() + 0.03
		await _frames(1)
		moved = moved or hero.camera_shake != Vector2.ZERO
	_node("SaveData").load_save()
	_check(moved and settings.camera_shake, "camera shake can be turned on, and is saved")
	settings.camera_shake = false

	effects._rules["damage_numbers"]["enabled"] = false
	clock._elapsed = clock.now() + 1.0
	await _frames(2)
	hero.take_damage(1.0)
	run.spawn_dummies(1)
	_node("SpatialGrid").all()[0].take_damage(1.0)
	_check(effects.numbers_shown() == 0, "damage numbers can be turned off")
	run.queue_free()
	await _frames(1)


# The bot prices places and lying Experience by what they bring now, and takes a
# shrine's best spell, never Town Portal.
func _test_bot_prices_goals() -> void:
	_remove_save()
	_node("SaveData").load_save()
	var run: Node2D = load("res://scenes/run.tscn").instantiate()
	root.add_child(run)
	run.start("sandro")
	run.set_spawning(false)
	for part: Node in [run.resources, run.experience, run.chests, run.map_objects]:
		part.set_process(false)
	run.hero.invulnerable = true
	var bot := AutoplayBot.new()
	bot._run = run
	bot._rules = (JsonFile.load_field("res://data/balance.json", "autoplay") as Dictionary).duplicate(true)
	var none: Array[Creature] = []
	var at: Vector2 = run.hero.position
	run.map_objects.sites.clear()
	_check(bot._goal(none) == Vector2.INF, "nothing to ride for on an empty map")
	var stone: MapSite = run.map_objects.place(MapObjectManager.find("learning_stone"), at + Vector2(200, 0))
	_check(bot._site_worth(stone) == 0.0, "a Learning Stone is worth nothing with no Experience lying")
	var need := int(run.experience.threshold(2))
	run.experience.drop(need, at + Vector2(-600, 0))
	_check(bot._site_worth(stone) > 0.0, "and something with some")
	var library: MapSite = run.map_objects.place(MapObjectManager.find("library_of_enlightenment"), at + Vector2(0, 300))
	_check(bot._site_worth(library) == 0.0, "the Library is worth nothing below its Hero level")
	var arena: MapSite = run.map_objects.place(MapObjectManager.find("arena"), at + Vector2(0, -300))
	var camp: MapSite = run.map_objects.place(MapObjectManager.find("mercenary_camp"), at + Vector2(300, 300))
	_check(is_equal_approx(bot._site_worth(arena), 2.0 * bot._site_worth(camp)), "two points are worth twice one")
	_check(bot._best_card(["town_portal", "slow", "chain_lightning"]) == "chain_lightning", "the best spell is taken")
	_check(bot._best_card(["town_portal"]) == "", "never Town Portal")
	bot.free()
	run.queue_free()
	await _frames(2)


# The bot gives up loot it can't get nearer to (it stood behind a rock for as long as
# nothing came, wanting what lay on the other side) and rides for the next instead.
func _test_bot_gives_up() -> void:
	_remove_save()
	_node("SaveData").load_save()
	var run: Node2D = load("res://scenes/run.tscn").instantiate()
	root.add_child(run)
	run.start("sandro")
	run.set_spawning(false)
	for part: Node in [run.resources, run.experience, run.chests, run.map_objects]:
		part.set_process(false)
	run.hero.invulnerable = true
	run.resources.drop("gold", 100, run.hero.position + Vector2(130, 0), true)
	run.resources.drop("gold", 100, run.hero.position + Vector2(-250, 0), true)
	# Where they lie: a pile is laid beside a rock, not on it.
	var near: Vector2 = run.resources.piles()[0]["node"].position
	var far: Vector2 = run.resources.piles()[1]["node"].position
	# Never in the tree, so it only chooses; the Hero stays where they are.
	var bot := AutoplayBot.new()
	bot._run = run
	bot._rules = (JsonFile.load_field("res://data/balance.json", "autoplay") as Dictionary).duplicate(true)
	bot._rules["place_worth"] = {}
	var none: Array[Creature] = []
	_check(bot._goal(none).is_equal_approx(near), "the bot wants the nearest loot")
	var patience: float = bot._rules["goal_patience"]
	var began: float = _node("GameClock").now()
	while _node("GameClock").now() - began < patience - 0.5:
		await _frames(6)
		bot._goal(none)
	_check(bot._goal(none).is_equal_approx(near), "still wanted before its patience is over")
	while _node("GameClock").now() - began < patience + 0.5:
		await _frames(6)
		bot._goal(none)
	_check(bot._goal(none).is_equal_approx(far), "no nearer to it, the bot goes for the next loot")
	bot.free()
	run.queue_free()
	await _frames(2)
