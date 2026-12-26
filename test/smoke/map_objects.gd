# gdlint: disable=duplicated-load
extends "res://test/smoke/smoke_group.gd"
## Smoke checks: places on the map, the siege castle, the Grail dig and the Artifact hunt.


func _test_map_objects() -> void:
	var save := _node("SaveData")
	var clock := _node("GameClock")
	_remove_save()
	save.load_save()
	# On the real map: the places, the castle and the Grail need its room.
	var world_map: Script = load("res://scripts/world_map.gd")
	var small_map: int = world_map.get("size_for_tests")
	world_map.set("size_for_tests", 0)
	var run: Node2D = load("res://scenes/run.tscn").instantiate()
	root.add_child(run)
	run.start("sandro")
	world_map.set("size_for_tests", small_map)
	run.set_spawning(false)
	run.hero.invulnerable = true
	run.resources.set_process(false)
	run.chests.set_process(false)
	run.experience.set_process(false)
	var places: Node = run.map_objects
	var laid: Array = places.sites.map(func(site: Node) -> String: return site.entry["id"])
	_check(laid.count("hill_fort") == 1 and laid.count("ore_pit") > 0 and not "windmill" in laid,
			"places are laid with the map: " + str(laid.size()))
	_test_siege(run, save)
	await _test_windmill(run, places, clock, save)
	await _test_scholar(run, places, clock)
	await _test_shrine(run, places)
	await _test_hill_fort(run, places)
	await _test_learning_stone(run, places, clock)
	await _test_prison(run, places, clock, save, laid)
	await _test_obelisks(run, places, clock, laid)
	await _test_grail_dig(run, clock, save)
	await _test_seers_hut(run, places, clock)
	await _test_banks(run, places, save)
	_test_map_edge(run, places)
	await _test_mines(run, places, clock)
	run.queue_free()
	await _frames(1)
	_remove_save()
	save.load_save()


# The enemy castle: its commands and whether it is drawn, then, where its walls
# stand, the walls, the catapults, the garrison and taking it. The Week is put
# back and the garrison stilled for the checks that follow by the castle.
func _test_siege(run: Node2D, save: Node) -> void:
	_check(run.debug._command_siege() == "at the castle gate" and run.map.in_siege(run.map.cell_at(run.hero.position)),
			"the siege command takes the Hero to the castle")
	var castle_script: GDScript = load("res://scripts/siege/siege_rules.gd")
	_check(run.debug._command_town_unlocks().contains("tower: unlockable, siegable"),
			"town_unlocks lists the Towns town_unlocks.json marks")
	_check(run.debug._command_siege_town("nowhere").begins_with("no castle")
			and run.debug._command_siege_town("necropolis").begins_with("the next New Game")
			and castle_script.get("town_choice") == "necropolis",
			"siege_town picks the next castle's town")
	castle_script.set("town_choice", "castle")
	var all_towns: Array = castle_script.towns()
	var but_tower := all_towns.filter(func(town: String) -> bool: return town != "tower")
	var but_conflux := all_towns.filter(func(town: String) -> bool: return town != "conflux")
	_check(all_towns.size() == 9 and castle_script.pick_town(7, but_tower) == "tower"
			and castle_script.pick_town(7, but_conflux) == "conflux"
			and castle_script.pick_town(7, all_towns) in all_towns,
			"a run lays a locked Town's castle, or any once all are unlocked")
	if _skip_without_art("the castle's walls, catapults, garrison and taking it"):
		return
	var walls_drawn: bool = run._siege.strip_count() > 0
	_check(walls_drawn == _node("AssetDB").has_texture("ui/siege/castle/keep"),
			"the castle is drawn in strips when its art is imported")
	_check((run._siege._courtyard != null) == (walls_drawn and _node("AssetDB").has_texture("ui/siege/castle/background")),
			"the courtyard is laid inside the walls when its art is imported")
	var ground: SiegeGround = run.map.siege_ground
	_check((ground != null) == walls_drawn, "the castle's walls block when its art is imported")
	if ground == null:
		return
	var calendar: Node = _node("Calendar")
	var week_was: int = calendar.week
	_test_siege_walls(run, ground)
	_test_catapults(run)
	_test_bot_besieges(run, ground)
	_test_garrison(run, ground)
	_test_siege_win(run, save)
	calendar.week = week_was
	# The later checks stand by the castle; no garrison or towers there.
	run._siege.garrison.set_process(false)
	run.debug._command_siege()


# Gates and wall sections open, shut, break and mend.
func _test_siege_walls(run: Node2D, ground: SiegeGround) -> void:
	_check(run.debug._command_siege_inside() == "inside the castle" and ground.is_inside(run.hero.position),
			"siege_inside takes the Hero into the courtyard")
	_check(run.debug._command_siege_mines("status").begins_with("this castle has no land mines"),
			"siege_mines: Castle has no land mines")
	run.debug._command_siege_gate("both", "open")
	var gates_open := ground.is_open("gate_west") and ground.is_open("gate_east")
	run.debug._command_siege_gate("west", "shut")
	_check(gates_open and not ground.is_open("gate_west") and ground.is_open("gate_east"),
			"siege_gate opens and shuts the gates")
	run.debug._command_siege_gate("east", "shut")
	run.debug._command_siege_breach("all")
	var broken := ground.is_open("upper_west") and ground.is_open("bottom_east")
	run.debug._command_siege_breach("none")
	_check(broken and not ground.is_open("upper_west") and run.debug._command_siege_breach("upper_east").begins_with("upper_east"),
			"siege_breach breaks and mends wall sections")
	run.debug._command_siege_breach("none")
	run.debug._command_siege_cells()
	var shown: bool = run._siege.cells_shown()
	run.debug._command_siege_cells()
	_check(shown and not run._siege.cells_shown(), "siege_cells shows and hides the castle's cells")
	run.debug._command_siege_hit("gate_west")
	var damaged: bool = run._siege.state_of("gate_west") == 1 and not ground.is_open("gate_west")
	run.debug._command_siege_hit("gate_west")
	_check(damaged and run._siege.is_destroyed("gate_west") and ground.is_open("gate_west"),
			"a gate hit once still blocks; hit twice it breaks open")
	run._siege.set_state("gate_west", 0)
	_check(not ground.is_open("gate_west") and run._siege.sections_of("west")[0] == "gate_west",
			"a mended gate shuts again; a side's gate is aimed at first")


# The bot rides for a catapult once it has one and its level and the Week allow, and finds
# its way round the walls and the moat.
func _test_bot_besieges(run: Node2D, ground: SiegeGround) -> void:
	var catapults: Node = run._siege.catapults
	var calendar: Node = _node("Calendar")
	var bot := AutoplayBot.new()
	bot._run = run
	bot._rules = (JsonFile.load_field("res://data/balance.json", "autoplay") as Dictionary).duplicate(true)
	bot._rules["siege_level"] = run.experience.level
	run.hero.position = catapults.site_points()[0] + Vector2(0, 200)
	calendar.week = 2
	# A broken wall, whatever the catapults' test hit: the bot rides in by it. Mended for the rest.
	run.debug._command_siege_breach("upper_west")
	var states := {}
	for side: String in ["west", "east"]:
		for section: String in run._siege.sections_of(side):
			states[section] = run._siege.state_of(section)
	_check(ground.is_breached() and bot._siege_goal() != Vector2.INF and not bot._siege_goal() in catapults.site_points(),
			"the bot rides in through a breach")
	for section: String in states:
		run._siege.set_state(section, 0)
	_check(bot._siege_goal() == Vector2.INF, "no siege without a catapult")
	run.hero.skills.acquire("ballistics")
	_check(bot._siege_goal() in catapults.site_points(), "the bot rides for a catapult's place")
	calendar.week = 1
	_check(bot._siege_goal() == Vector2.INF, "not in Week 1")
	calendar.week = 2
	bot._rules["siege_level"] = run.experience.level + 1
	_check(bot._siege_goal() == Vector2.INF, "nor below siege_level")
	var door: Vector2 = run._siege.garrison.door
	_check(ground.is_inside(door) and bot._behind_walls(door) and not bot._behind_walls(run.hero.position),
			"what lies behind the walls is not worth riding for from outside")
	run.hero.position = door
	_check(not bot._behind_walls(door), "but is from inside")
	var none: Array[Vector2] = []
	var from: Vector2 = catapults.site_points()[0]
	var to: Vector2 = catapults.site_points()[catapults.site_points().size() - 1]
	run.hero.position = from
	bot._next_on_route(to, none, 0.0)
	var walled := 0
	for point in bot._route:
		if ground.is_blocked(point) or ground.is_inside(point) or ground.is_moat(point):
			walled += 1
	_check(bot._route.size() > 2 and bot._route[-1].distance_to(to) < 64.0 and walled == 0,
			"the bot's route to the castle's other side goes round the walls and the moat (%d of %d points in them)" % [
			walled, bot._route.size()])
	run.hero.skills._levels.erase("ballistics")
	bot.free()
	for section: String in states:
		run._siege.set_state(section, states[section])
	run.hero.position = Vector2(100000, 0)


# Catapults wait for Week 2 and Ballistics, then aim, throw and reload.
func _test_catapults(run: Node2D) -> void:
	var catapults: Node = run._siege.catapults
	var calendar: Node = _node("Calendar")
	calendar.week = 1
	run.debug._command_catapult("1")
	catapults._process(0.1)
	_check(catapults.placed() == 0 and run._announcement.text.ends_with("Catapults can't be set up until Week 2"),
			"in Week 1 no catapult is set up, and the Hero is told why")
	run.hero.position = Vector2(100000, 0)
	catapults._process(0.1)
	calendar.week = 2
	run.debug._command_catapult("1")
	catapults._process(0.1)
	_check(catapults.placed() == 0 and catapults.allowed() == 0 and run._announcement.text.ends_with("No catapults available"),
			"without Ballistics no catapult is set up, and the Hero is told")
	run.hero.skills.acquire("ballistics")
	run.hero.skills.level_up("ballistics")
	run.hero.skills.level_up("ballistics")
	catapults._process(0.1)
	_check(catapults.allowed() == 3 and catapults.has_catapult(1), "with Ballistics, riding onto a site sets up a catapult")
	_check(catapults.throw_from(1) and catapults.stones_flying() == 2, "an Expert catapult throws two stones")
	run.hero.position = Vector2(100000, 0)
	for step in 40:
		catapults._process(0.1)
	_check(catapults.stones_flying() == 0, "the stones land")
	var cyclops_raw: Dictionary = _node("ContentFilter").all_creatures().filter(
			func(creature: Dictionary) -> bool: return creature["id"] == "cyclops")[0]
	var cyclops: Node2D = run.allies.add_guest(cyclops_raw, run.hero.position)
	_check(catapults.throw_from(1) and catapults.stones_flying() == 3,
			"a Cyclops with the Hero throws a stone whenever a catapult does")
	run.allies.dismiss_guests(0.01, func(ally: Node2D) -> bool: return ally == cyclops)
	for step in 40:
		catapults._process(0.1)
	_check(catapults.timers(1)[0] == 0.0, "a catapult reloads with no Hero near")
	run.hero.position = catapults.site_points()[1]
	for step in 20:
		catapults._process(0.1)
	var aimed: float = catapults.timers(1)[1]
	run.hero.position = Vector2(100000, 0)
	catapults._process(0.1)
	_check(aimed > 1.5 and catapults.timers(1)[1] == aimed, "it aims while the Hero is by it; leaving pauses the aim")
	run.hero.position = catapults.site_points()[1]
	for step in 19:
		catapults._process(0.1)
	var early: int = catapults.stones_flying()
	catapults._process(0.1)
	catapults._process(0.1)
	_check(early == 0 and catapults.stones_flying() > 0 and catapults.timers(1)[0] > 0.0,
			"after 4 seconds of aiming it throws and reloads")
	run.hero.position = Vector2(100000, 0)
	for step in 40:
		catapults._process(0.1)
	run.hero.skills._levels.erase("ballistics")
	run._announcement.text = ""
	run.hero.position = catapults.site_points()[2]
	catapults._process(0.1)
	_check(not catapults.has_catapult(2) and run._announcement.text.ends_with("No catapults available"),
			"with every catapult used, an empty site tells the Hero so")


# Makes the garrison's next defender due at once: the keep's trickle, and
# every dwelling's timer where dwellings send them.
func _trickle_now(garrison: Node) -> void:
	garrison._next_trickle = 0.0
	for level in range(1, 8):
		garrison._dwelling_progress[level] = 1.0


# The garrison: waves near the castle, posts, walkers, the towers' shooters,
# the keep's trickle and the treasury's classes.
func _test_garrison(run: Node2D, ground: SiegeGround) -> void:
	run.debug._command_siege_breach("none")
	run._siege.set_state("gate_west", 0)
	run.debug._command_siege_inside()
	var before: Vector2 = run.hero.position
	run.hero._process(0.5)
	_check(not ground.is_blocked(run.hero.position) and run.hero.position.distance_to(before) < 1.0,
			"the Hero stays put on open ground without input")
	var garrison: Node = run._siege.garrison
	garrison.clear()
	run.hero.position = Vector2(100000, 0)
	_check(garrison.wave_share() == 1.0 and run._spawner.share.call() == 1.0, "far from the castle, waves come in full")
	run.debug._command_siege()
	_check(garrison.wave_share() == 0.5 and run._spawner.share.call() == 0.5, "near the castle, waves come at half")
	var full: int = garrison.full_size()
	_check(run.debug._command_garrison("wake").begins_with("garrison %d of %d" % [full, full]), "garrison wake fills the garrison")
	var members: Array = garrison.members().duplicate()
	_check(members.all(func(c: Node) -> bool: return ground.is_inside(c.position) and c.behavior.at_post(c)),
			"the garrison wakes at its posts inside the walls")
	var walkers: Array = members.filter(func(c: Node) -> bool: return c.behavior.role == "walker")
	# Posts are drawn at random, and two at or beside one push each other off
	# it; watch one with no other defender close by.
	var apart: Callable = func(c: Node, other: Node) -> bool:
		return other == c or other.behavior.post.distance_to(c.behavior.post) > 2.0 * (c.radius + other.radius)
	var alone: Array = walkers.filter(func(c: Node) -> bool:
		return members.all(func(other: Node) -> bool: return apart.call(c, other)))
	if not alone.is_empty():
		var walker: Node = alone[0]
		for step in 30:
			walker._process(0.1)
		_check(walker.behavior.at_post(walker) and not garrison.engaged(walker, "walker"),
				"with the castle sealed, walkers wait at their posts")
		run._siege.set_state("gate_west", 2)
		# All of them move, as in play: a single one can be stuck behind the others.
		var nearest_steps: Callable = func() -> int:
			return walkers.map(func(c: Node) -> int: return ground.steps_to(c.position, run.hero.position)).min()
		var steps: int = nearest_steps.call()
		# Until one is nearer: they jostle at the gate, for longer on some maps.
		for step in 100:
			for each: Node in walkers:
				each._process(0.1)
			if step >= 30 and nearest_steps.call() < steps:
				break
		_check(garrison.engaged(walker, "walker") and nearest_steps.call() < steps,
				"a broken gate lets the walkers out after the Hero")
		run.hero.position = Vector2(100000, 0)
		_check(not garrison.engaged(walker, "walker"), "beyond the leash they go back")
		run._siege.set_state("gate_west", 0)
		run.debug._command_siege()
	var flying: int = run._shots.in_flight()
	for tower: Dictionary in garrison._towers:
		tower["next"] = 0.0
	garrison._process(0.1)
	var tower_sprites: Array = garrison._towers.map(func(tower: Dictionary) -> Node: return tower["sprite"])
	_check(tower_sprites.size() == 5 and tower_sprites.all(func(sprite: Node) -> bool: return sprite.is_inside_tree())
			and tower_sprites.any(func(sprite: Node) -> bool: return sprite.current_group() == "shoot"),
			"an Archer stands in each tower and shoots with its arrow")
	# Each arrow leaves at its shooter's climax frame: here, the shooting's last.
	for tower: Dictionary in garrison._towers:
		var shown: AnimatedSprite2D = tower["sprite"]._sprite
		shown.frame = shown.sprite_frames.get_frame_count(shown.animation) - 1
	garrison._process(0.0)
	_check(run._shots.in_flight() > flying and not garrison._towers.any(
			func(tower: Dictionary) -> bool: return tower["pending"]), "the keep and towers shoot at the Hero")
	var keep_tower: Dictionary = garrison._towers.back()
	var turned: Array[bool] = []
	for side: float in [1.0, -1.0]:
		run.hero.position = keep_tower["at"] + Vector2(250.0 * side, 150.0)
		for tower: Dictionary in garrison._towers:
			tower["next"] = INF
		keep_tower["next"] = 0.0
		keep_tower["pending"] = false
		garrison._process(0.1)
		turned.append(keep_tower["sprite"].is_facing_left() == (side < 0.0))
	_check(turned == [true, true], "the keep's Archer turns to shoot east or west")
	run.debug._command_siege()
	run._siege.set_state("gate_east", 0)
	garrison.members()[0].take_damage(1e9, true)
	_trickle_now(garrison)
	garrison._process(0.1)
	var sent: Node = garrison.members().back()
	var sent_raw: Dictionary = _node("ContentFilter").all_creatures().filter(func(c: Dictionary) -> bool:
		return c["id"] == sent.creature_id)[0]
	# Out of its own dwelling where one stands, else out of the keep.
	var came_out: Vector2 = run._siege.dwelling_door(int(sent_raw["level"]))
	_check(not run._siege.dwelling_levels().is_empty() == _node("AssetDB").has_texture("ui/map_object/dwelling/pikeman"),
			"Castle's dwellings stand in its courtyard when their art is there")
	_check(garrison.members().size() == full
			and sent.position.distance_to(garrison.door if came_out == Vector2.INF else came_out) < 1.0,
			"one more comes out of its dwelling, or the keep, while the garrison is short")
	var full_xp: int = EnemyFactory.create(sent_raw)["xp"]
	_check(not ground.is_breached() and garrison.trickle_gap() == float(garrison.rules["trickle_unbreached"])
			and sent.xp == maxi(roundi(full_xp * float(garrison.rules["unbreached_xp"])), 1),
			"before the walls are breached the trickle comes faster and gives less Experience")
	run.debug._command_siege_breach("all")
	_check(ground.is_breached() and garrison.trickle_gap() == float(garrison.rules["trickle"]),
			"once the walls are breached the trickle comes at its usual pace")
	run.debug._command_siege_breach("none")
	# Stage 6: no trickle while the Hero stands at the keep.
	garrison.members()[0].take_damage(1e9, true)
	run.debug._command_siege_flag("keep")
	_trickle_now(garrison)
	garrison._process(0.1)
	_check(garrison.members().size() == full - 1, "the keep sends out none while the Hero stands at the keep")
	run.debug._command_siege()
	_trickle_now(garrison)
	garrison._process(0.1)
	_check(garrison.members().size() == full, "away from the keep the trickle comes again")
	var siege_rules: Dictionary = run._siege.rules()
	var siege_rules_script: GDScript = load("res://scripts/siege/siege_rules.gd")
	_check(siege_rules_script.reward_classes(siege_rules, 2) == ["treasure", "minor", "major", "relic"]
			and siege_rules_script.reward_classes(siege_rules, 8)[0] == "minor"
			and siege_rules_script.reward_classes(siege_rules, 9) == ["major", "minor", "treasure", "relic"]
			and siege_rules_script.reward_classes(siege_rules, 14)[0] == "relic",
			"the treasury's class goes by the Week, nearest classes after")
	garrison.clear()
	_check(garrison.members().is_empty(), "garrison clear takes them away")


# The flag on the keep, the siege music and taking the castle.
func _test_siege_win(run: Node2D, save: Node) -> void:
	var garrison: Node = run._siege.garrison
	var catapults: Node = run._siege.catapults
	var calendar: Node = _node("Calendar")
	var keep_tower: Dictionary = garrison._towers.back()
	var tower_sprites: Array = garrison._towers.map(func(tower: Dictionary) -> Node: return tower["sprite"])
	var siege_rules: Dictionary = run._siege.rules()
	var siege_rules_script: GDScript = load("res://scripts/siege/siege_rules.gd")
	# Stage 5: the flag on the keep, the siege music and the win.
	var keep: Node = run._siege.keep
	var audio: Node = _node("AudioDB")
	var battle_music: String = audio._music_id
	run.debug._command_siege()
	run.music.follow_siege_music()
	_check(run.music._siege_music and audio.music_layer() == "music/siege/defend_castle" and audio._music_id == battle_music,
			"near the castle the siege music plays over the battle music, which goes on")
	var gate_spot: Vector2 = run.hero.position
	var siege_music_rules: Dictionary = run._siege.rules()["music"]
	# The map's start, far from the castle.
	run.hero.position = Vector2.ZERO
	run.music.follow_siege_music()
	_check(not garrison.near() and run.music._siege_music, "riding out, the siege music lingers")
	run.hero.position = gate_spot + Vector2(-(float(siege_music_rules["near"]) + 400.0), 0.0)
	_check(garrison.near() and not garrison.near(float(siege_music_rules["near"])),
			"the garrison wakes farther out than the siege music starts")
	run.hero.position = Vector2.ZERO
	run.music._siege_left_at -= float(siege_music_rules["linger"]) + 1.0
	run.music.follow_siege_music()
	_check(not run.music._siege_music and audio.music_layer().is_empty(), "and gives way once the Hero has stayed away")
	run.music._boss_seen_at = INF
	run.music._boss_checked_at = -INF
	run.music.follow_boss_music()
	_check(audio.music_layer_fading() and not run.music._boss_music, "a boss's tune waits until it has faded out")
	run.music._boss_seen_at = -INF
	run.hero.position = gate_spot
	run.music.follow_siege_music()
	_check(not run.music._siege_music, "coming straight back doesn't start it again")
	run.music._siege_music_stopped_at -= float(siege_music_rules["again_after"]) + 1.0
	run.music.follow_siege_music()
	_check(run.music._siege_music and audio.music_layer() == "music/siege/defend_castle", "only after a while")
	_check(not keep.at_keep() and keep.progress == 0.0, "at the gate the Hero is not at the keep")
	var oval: Array = keep.zone_oval()
	_check(keep._zone.get_parent() == run._siege and keep._zone.get_index() == 0 and keep.rules.has("zone")
			and oval[0] == keep._keep_box.get_center() and oval[1].y > oval[1].x
			and not keep.in_zone(oval[0] + Vector2(oval[1].x + 4.0, 0))
			and not keep.in_zone(oval[0] + Vector2(0, oval[1].y + 4.0)),
			"an oval round the keep marks where the flag rises, under the castle's pictures")
	_check(keep.zone_shown() == 0.0, "the line round the keep is hidden while nobody raises the flag")
	run.debug._command_siege_flag("keep")
	_check(keep.at_keep(), "siege_flag keep puts the Hero at the keep's foot")
	for step in 50:
		keep._process(0.1)
	var half: float = keep.progress
	_check(absf(half - 0.5) < 0.02 and keep._flag.visible, "five seconds at the keep raise the flag halfway")
	_check(keep.zone_shown() == 1.0, "the line has faded in while the flag rises")
	var shooter_node: Node2D = keep_tower["sprite"].get_parent().get_parent()
	_check(keep._pole.get_parent() == shooter_node.get_parent() and keep._pole.position.y < shooter_node.position.y
			and not is_equal_approx(keep._pole.position.y, shooter_node.position.y),
			"the flag and pole are drawn behind the keep's shooter")
	run.debug._command_siege()
	for step in 20:
		keep._process(0.1)
	_check(absf(keep.progress - (half - 0.1)) < 0.02, "away from the keep the flag sinks at half the speed")
	_check(keep.zone_shown() == 0.0, "and the line has faded out again")
	garrison.wake()
	var defenders: Array = garrison.members().duplicate()
	var defeated: int = run._creatures_defeated
	save.reset_towns_unlocked()
	var drops_before: int = run.artifact_drops.count()
	run.debug._command_siege_flag("keep")
	for step in 100:
		keep._process(0.1)
	var reward_spots: PackedVector2Array = run.artifact_drops.spots()
	_check(run.artifact_drops.count() == drops_before + 2
			and reward_spots[reward_spots.size() - 1].distance_to(garrison.door) < 200.0
			and reward_spots[reward_spots.size() - 2].distance_to(garrison.door) < 200.0,
			"taking the castle drops one treasury artifact and a stack of Gold at the keep")
	var reward_gold: Dictionary = run.artifact_drops._drops.back()
	_check(garrison.guarded_value > 0.0 and reward_gold.get("resource") == "gold"
			and int(reward_gold["amount"]) == siege_rules_script.gold_for(siege_rules, garrison.guarded_value),
			"the Gold goes by the garrison's strength")
	var gold_had := int(run.resources.collected.get("gold", 0))
	run.artifact_drops.collect_pile.call("gold", int(reward_gold["amount"]))
	_check(int(run.resources.collected["gold"]) == gold_had + run.resources.worth("gold", int(reward_gold["amount"])),
			"picked up, it is the Hero's, by the difficulty")
	var reward_id: String = run.artifact_drops._drops[-2]["id"]
	_check(str(load("res://scripts/artifact_manager.gd").find(reward_id)["class"]) \
				== siege_rules_script.reward_classes(siege_rules, calendar.week)[0],
			"the treasury artifact's class fits the Week")
	_check(keep.is_taken() and run.debug._command_siege_flag() == "the flag is up: the castle is taken",
			"ten seconds at the keep raise the flag and take the castle")
	_check(run._announcement.text.ends_with("You captured a Castle! Castle is unlocked for New Game.")
			and save.towns_unlocked() == ["castle"], "the Hero is told: You captured a Castle! It unlocks the Town")
	_remove_save()
	save.load_save()
	_check(not defenders.is_empty() and defenders.all(func(c: Node) -> bool: return not c.is_alive())
			and garrison.members().is_empty() and run._creatures_defeated >= defeated + defenders.size(),
			"every defender dies and counts as slain")
	_check(tower_sprites.all(func(sprite: Node) -> bool: return not sprite.has_group("death") or sprite.current_group() == "death"),
			"the towers' shooters fall")
	run.debug._command_siege()
	garrison.wake()
	_check(not garrison.near() and garrison.wave_share() == 1.0 and garrison.members().is_empty(),
			"after the win the castle stays quiet and waves come in full")
	_check(not catapults.place(0) and not catapults.has_catapult(0), "no catapult is set up once the castle is taken")
	_check(not run.music._siege_music and audio.music_layer().is_empty() and audio._music_id == battle_music,
			"the siege music fades out over the battle music")
	if audio._request("music/prison/win_battle") != null:
		_check(not audio._waiting and audio._jingle.stream != null and not audio._music.stream_paused,
				"Win Battle plays over the music without pausing it")
	audio.stop_jingle()


# A Windmill drifts in, gives its resources once and fills again with the Week.
func _test_windmill(run: Node2D, places: Node, clock: Node, save: Node) -> void:
	# A place drifts in only where a spot just off screen is clear, which depends
	# on the seed's map; stand where one is, then go back.
	var stood_at: Vector2 = run.hero.position
	_stand_where_a_place_can_drift(run, places)
	var count: int = places.sites.size()
	# The Water Wheel comes at most once a run: counted as come, the Windmill is left.
	places._drifted_ids["water_wheel"] = 1
	_check(places.drift_weight(places.find("water_wheel")) == 0.0, "a Water Wheel drifts in once a run at most")
	clock._elapsed = clock.now() + 61.0
	# The Hero holds still: beside the castle's walls the ground shoves the Hero
	# a few pixels, and the spot found clear is no longer the one tried.
	run.hero.set_process(false)
	await _frames(2)
	run.hero.set_process(true)
	_check(places.sites.size() == count + 1 and places.sites.back().entry["id"] == "windmill",
			"a Windmill drifts in")
	run.hero.position = stood_at
	places._next_drift = INF

	var windmill: Node = places.place(places.find("windmill"), run.hero.position)
	await _frames(3)
	_check(run.place_window() == null and not clock.is_paused(), "a reached Windmill neither tells nor pauses")
	var rare := ["ore", "mercury", "gems", "sulfur", "crystal"].filter(
			func(r: String) -> bool: return int(save.resources().get(r, 0)) > 0)
	_check(windmill.used and rare.size() == 1 and not clock.is_paused(), "its resources are kept, once")
	_check(windmill.is_animating(), "a used Windmill keeps turning")
	var audio: Node = _node("AudioDB")
	var loud: float = places.rules()["ambient"]["volume"]
	_check(is_equal_approx(float(audio.ambient_levels().get("sfx/ambient/wind", 0.0)), loud)
			or audio._request("sfx/ambient/wind") == null, "a Windmill's loop plays at full while the Hero stands at it")
	places._on_week_started(2)
	_check(not windmill.used and windmill.refills == 1, "a used Windmill fills again as a Week starts")
	windmill.position = Vector2(100000, 0)
	places._drifted.map(func(site: Node) -> void: site.position = Vector2(100000, 100))
	await _frames(2)
	_check(not audio.ambient_levels().has("sfx/ambient/wind"), "and stops once it is far")
	# Hoofbeats: the ground's own loop while riding, none while paused or standing.
	var cell: Vector2i = run.map.cell_at(run.hero.position)
	var hoof: String = "sfx/hoof/" + run.map.terrain_of(cell) + ("_road" if run.map.road_of(cell) != "" else "")
	run.hero._moving_since = clock.now() - 1.0
	run.hero._moved_at = clock.now() + 1000.0
	await _frames(3)
	_check(audio.ride() == hoof or audio._request(hoof) == null, "riding plays the hoofbeats of the terrain")
	clock.pause("hoof_test")
	await _until_quiet(audio)
	_check(audio.ride() == "", "they stop while the game is paused")
	clock.resume("hoof_test")
	await _frames(3)
	_check(audio.ride() == hoof or audio._request(hoof) == null, "and come back after it")
	_node("Settings").hoofbeats = false
	await _until_quiet(audio)
	_check(audio.ride() == "", "Options turns them off")
	_node("Settings").hoofbeats = true
	await _frames(3)
	_check(audio.ride() == hoof or audio._request(hoof) == null, "and on again")
	run.hero._moved_at = -INF
	await _until_quiet(audio)
	_check(audio.ride() == "", "and stop once the Hero stands")
	# A Campfire goes once its loot is taken, as in HoMM3.
	var campfire: Node = places.place(places.find("campfire"), run.hero.position)
	await _frames(3)
	_check(not is_instance_valid(campfire) or not campfire in places.sites, "a Campfire goes from the map once used")


# A Scholar comes each time two Weeks have passed, raises a spell with no
# window and goes.
func _test_scholar(run: Node2D, places: Node, clock: Node) -> void:
	var stood_at: Vector2 = run.hero.position
	_stand_where_a_place_can_drift(run, places, places.roll(_node("Calendar").week, "arrive/scholar") * TAU, "scholar")
	# One from an earlier Week, not yet used, far off.
	var earlier: Node = places.place(places.find("scholar"), run.hero.position)
	earlier.position = Vector2(100000, 600)
	var count: int = places.sites.size()
	run.hero.set_process(false)
	places._on_week_started(2)
	await _frames(2)
	_check(places.sites.size() == count, "no Scholar comes as Week 2 starts")
	places._on_week_started(3)
	await _frames(2)
	run.hero.set_process(true)
	var scholar: Node = places.sites.back()
	_check(places.sites.size() == count + 1 and scholar.entry["id"] == "scholar" and places._due.is_empty(),
			"a Scholar comes as Week 3 starts")
	_check(scholar != earlier and earlier in places.sites, "a Scholar not yet used stays when the next one comes")
	run.hero.position = stood_at
	var book: Node = run.hero.spellbook
	book.acquire("magic_arrow")
	var levels := func() -> int:
		var total := 0
		for id: String in book.ids():
			total += book.get_spell(id).level
		return total
	var before: int = levels.call()
	scholar.position = run.hero.position
	await _frames(3)
	var left: Array = places.sites.filter(func(site: Node) -> bool: return site.entry["id"] == "scholar")
	_check(levels.call() == before + 1 and run.place_window() == null and not clock.is_paused(),
			"a reached Scholar raises one spell a level, with no window")
	_check(left == [earlier] and places.sites.size() == count, "and goes from the map")
	_check(run.effects._shown_gains.size() > 0, "the spell's icon rises over the Hero's head")
	places._due.clear()


# A shrine offers spells: declining leaves it waiting, taking one uses it up.
func _test_shrine(run: Node2D, places: Node) -> void:
	var shrine: Node = places.place(places.find("shrine_of_magic_incantation"), run.hero.position)
	await _frames(3)
	var window: Control = run.place_window()
	_check(window != null and window.cards.size() in [1, 2, 3] and window.decline_button != null,
			"a shrine offers spells and Decline")
	if window != null and not window.cards.is_empty():
		await _right_click(window.cards.values()[0])
		_check(_popups().size() == 1, "right-click on a shrine's spell tells about it")
		await _info(false)
		_check(_popups().is_empty() and run.place_window() == window, "and letting go leaves the shrine's window")
	run.answer_place("")
	await _frames(3)
	_check(not shrine.used and run.place_window() == null, "declining leaves the shrine, and it waits")
	run.hero.position += Vector2(400, 0)
	await _frames(2)
	run.hero.position = shrine.position
	await _frames(3)
	window = run.place_window()
	_check(window != null, "riding back offers again")
	var pick: String = window.cards.keys()[0] if window != null else ""
	var before: int = run.hero.spellbook.ids().size()
	var level: int = run.hero.spellbook.get_spell(pick).level if run.hero.spellbook.get_spell(pick) != null else 0
	run.answer_place(pick)
	await _frames(2)
	var spell: SpellBase = run.hero.spellbook.get_spell(pick)
	_check(shrine.used and spell != null and (spell.level > level or run.hero.spellbook.ids().size() > before),
			"taking a spell teaches it and uses the shrine up")
	shrine.position = Vector2(100000, 100)


# The Hill Fort upgrades the allies for a Week, and is ready again later.
func _test_hill_fort(run: Node2D, places: Node) -> void:
	_check(run.allies.all().map(func(a: Node) -> String: return a.creature_id) == ["skeleton"], "Skeletons only")
	var stack: int = run.allies.all()[0].count()
	var fort: Node = places.place(places.find("hill_fort"), run.hero.position)
	await _frames(3)
	var shown: Array = run.places._place_window._request.get("rewards", []) if run.places._place_window != null else []
	_check(shown.size() == 1 and shown[0]["icon"] == "ui/creature_small/skeleton_warrior",
			"the Hill Fort shows a small picture of each creature it upgrades: " + str(shown))
	run.answer_place("")
	await _frames(2)
	_check(fort.used and run.allies.all()[0].creature_id == "skeleton_warrior", "the Hill Fort upgrades")
	var fort_week: int = _node("Calendar").week
	var ready: int = int(fort.state.get("ready_week", 0))
	_check(ready >= fort_week + 3 and ready <= fort_week + 6, "the Hill Fort is ready again in 3 to 6 Weeks")
	_check(run.allies.all()[0].count() == stack, "keeping the stack's count")
	fort.position = Vector2(100000, 200)
	_node("Events").week_started.emit(2)
	_check(run.allies.all()[0].creature_id == "skeleton_warrior" and run.allies.all()[0].count() == stack + 1,
			"a new Week adds its growth and leaves the upgrade")
	run.allies._on_day_started(_node("Calendar").day + 7)
	_check(run.allies.all()[0].creature_id == "skeleton" and run.allies.all()[0].count() == stack + 1,
			"the upgrade ends a Week after the visit")
	places._on_week_started(ready - 1)
	_check(fort.used, "the Hill Fort stays used until then")
	places._on_week_started(ready)
	_check(not fort.used and not fort.state.has("ready_week"), "and is ready when that Week starts")
	# No Scholar for those Weeks: the checks that follow count the places.
	places._due.clear()


func _test_learning_stone(run: Node2D, places: Node, clock: Node) -> void:
	run.experience.drop(1, run.hero.position + Vector2(300, 120))
	run.experience.drop(1, run.hero.position + Vector2(-260, -200))
	var lying: Array = run.experience._pickups.duplicate()
	var stone: Node = places.place(places.find("learning_stone"), run.hero.position)
	await _frames(3)
	_check(stone.used and lying.size() >= 2 and lying.all(func(p: Node) -> bool: return p.pulled)
			and run.place_window() == null and not clock.is_paused(),
			"a Learning Stone draws in all the Experience on the map, with no window")
	stone.position = Vector2(100000, 300)
	var hp_before: float = run.hero.hp
	var sanctuary: Node = places.place(places.find("sanctuary"), run.hero.position)
	await _frames(2)
	run.hero.take_damage(5.0)
	_check(sanctuary.used and run.place_window() == null and not clock.is_paused() and run.hero.hp == hp_before,
			"a Sanctuary shelters the Hero from harm, with no window")
	sanctuary.position = Vector2(100000, 400)
	var wagon: Node = places.place(places.find("wagon"), run.hero.position)
	await _frames(2)
	_check(wagon.used and run.place_window() == null and not clock.is_paused(), "a Wagon is searched once, with no window")
	wagon.position = Vector2(100000, 500)


# The Prison frees a Hero with its show; the console's preview frees no one.
func _test_prison(run: Node2D, places: Node, clock: Node, save: Node, laid: Array) -> void:
	_check(laid.count("prison") == 1, "a Prison is laid while the Town has a locked Hero")
	var prison: Node = places.place(places.find("prison"), run.hero.position)
	await _frames(3)
	var show: Control = run.prison_show()
	var freed: Array = save.heroes_freed()
	_check(show != null and clock.is_paused() and show.length > 0.0, "a reached Prison starts its show and pauses")
	_check(prison.used and freed.size() >= 1 and freed.size() <= 3
			and HeroData.find(freed[0]).get("town") == "necropolis" and freed[0] != "sandro",
			"a Necropolis Hero is freed and saved")
	_check(show != null and show.faces.size() > 10 and show.faces.back() == freed[0], "the faces end on the Hero freed")
	if show != null:
		show._time = show._reveal_at
		await _frames(5)
		_check(show._revealed and not show._particles.is_empty(), "the bars snap and the confetti flies")
		if _node("AssetDB").has_texture("spell/prayer/hit"):
			_check(not show._effects.is_empty(), "the reveal plays the game's spell animations")
		if _node("AssetDB").has_texture("hero/" + freed[0]):
			var start_x: float = show.rider.position.x if show.rider != null else 0.0
			await _frames(3)
			_check(show.rider != null and show.rider.flip_h and show.rider.animation == "move"
					and show.rider.position.x < start_x, "the freed Hero rides off to the left")
		show._time = show.length
		await _frames(3)
		_check(run.prison_show() == show and show.ok_button.visible, "after the jingle the show waits on its OK")
		var audio := _node("AudioDB")
		if audio.jingle_playing():
			audio._jingle.stop()
			audio._jingle.finished.emit()
			_check(audio._waiting, "and the music stays silent until then")
		show.ok_button.pressed.emit()
		_check(not audio._waiting, "OK brings the music back")
	await _frames(2)
	_check(run.prison_show() == null and not clock.is_paused(), "the show ends and the game goes on")
	_check(not is_instance_valid(prison) or not prison in places.sites, "and the Prison is gone from the map")
	_check(run.debug._command_prison_show("jackpot").begins_with("the jackpot show"), "prison_show previews a show")
	await _frames(3)
	show = run.prison_show()
	if show != null:
		show._time = show._reveal_at
		await _frames(5)
		_check(show._coin_left < int(show._feel["coins"]) and save.heroes_freed() == freed,
				"the jackpot rains gold, and the preview frees no one")
		show.skip()
	await _frames(2)
	save.reset_heroes_freed()


# Obelisks open the puzzle map, whose X marks the Grail's tile.
func _test_obelisks(run: Node2D, places: Node, clock: Node, laid: Array) -> void:
	_check(laid.count("obelisk") == 8 and run.map.grail_spot != WorldMap.NO_SPOT,
			"eight Obelisks are laid and the Grail is buried")
	var obelisk: Node = places.place(places.find("obelisk"), run.hero.position)
	await _frames(3)
	var puzzle: Control = run.puzzle_window()
	_check(puzzle != null and run.place_window() == null and obelisk.used and clock.is_paused(),
			"a reached Obelisk opens the puzzle map")
	if puzzle != null:
		# One of nine laid: 48 x 1 / 9 = 5 pieces fade, the rest still cover the land.
		_check(puzzle.fading.size() == 5 and puzzle.covering.size() == 43, "its share of the pieces fades away")
		puzzle.closed.emit()
	await _frames(2)
	_check(run.puzzle_window() == null and not clock.is_paused(), "and the game goes on")
	obelisk.position = Vector2(100000, 400)
	_check(run.debug._command_obelisks().contains("Grail"), "obelisks lists them and the Grail")
	var key := InputEventAction.new()
	key.action = "puzzle"
	key.pressed = true
	Input.parse_input_event(key)
	await _frames(2)
	puzzle = run.puzzle_window()
	_check(puzzle != null and clock.is_paused() and puzzle.fading.is_empty() and puzzle.covering.size() == 43,
			"the puzzle key opens it with nothing fading")
	var cross: Vector2 = run.places._puzzle_picture.cross_at
	var holder: Node2D = run.places._puzzle_picture.get_child(0)
	_check(puzzle != null and puzzle.cross_at == cross
			and cross == load("res://ui/puzzle_picture.gd").cross_place(_node("Rng").current_seed, run.map.tile)
			and holder.position + run.map.middle_of(run.map.grail_spot) == cross,
			"the X is where the run's seed put it, on the Grail's tile")
	if puzzle != null:
		puzzle.closed.emit()
	await _frames(2)
	_check(run.puzzle_window() == null and not clock.is_paused(), "and it closes")
	_check(run.places._puzzle_picture.get_texture() != null and run.places._puzzle_picture.size == Vector2i(592, 544),
			"the land around the Grail is drawn once, at the original's size")
	var off: Vector2 = run.places._puzzle_picture.cross_at - Vector2(296, 272)
	_check(absf(off.x) >= 592 * 0.05 - 1.0 and absf(off.x) <= 592 * 0.2 + 1.0
			and absf(off.y) >= 544 * 0.05 - 1.0 and absf(off.y) <= 544 * 0.2 + 1.0,
			"the X lies near the picture's middle, not on it")


func _test_banks(run: Node2D, places: Node, save: Node) -> void:
	# A creature bank: its guard comes out as one stack with a count, and the bank
	# can be taken only once the guard is beaten.
	var home: Vector2 = run.hero.position
	# The bank commands act on the nearest bank, so stand away from the map's own.
	_stand_clear_for_a_bank(run, places, home)
	run.debug._command_bank("level", "1")
	var bank: Node = places.sites.back()
	# The bank stands a way off from the Hero: no other place by it either (a Hill Fort, seed 476).
	_clear_places_near(places, bank.position, bank, 300.0)
	await _frames(2)
	var guard: Variant = bank.state.get("guard")
	_check(guard != null and guard.stack_size == 15 and guard.stack_count() == 15 and guard.is_boss,
			"a Conservatory's guard comes out as one stack of 15")
	_check(run.debug._command_bank("status").contains("x15"), "bank status: " + run.debug._command_bank("status"))
	run.hero.position = bank.position
	await _frames(2)
	_check(not bank.used and run.place_window() == null, "a guarded bank can't be taken")
	run.debug._command_bank("beat")
	await _frames(2)
	await _choose_level_ups(run)
	_check(bank.state.get("beaten", false) and run.place_window() != null, "once its guard is beaten the bank opens")
	run.answer_place("")
	await _frames(1)
	_check(bank.used and run.allies.week_guests().size() == 1 and run.allies.week_guests()[0].creature_id == "angel",
			"an Angel joins until the Week ends")
	# A bank of resources: they go to what the Hero owns, shown in a row.
	_stand_clear_for_a_bank(run, places, home + Vector2(0.0, 700.0))
	_check(run.debug._command_bank("dwarven_treasury", "1").contains("Dwarven Treasury"), "bank <id> <level> places that bank")
	var treasury: Node = places.sites.back()
	_clear_places_near(places, treasury.position, treasury, 300.0)
	await _frames(2)
	var crystal_before := int(save.resources().get("crystal", 0))
	_check(run.debug._command_bank("status").contains("dwarf x15"), "a Treasury's guard: " + run.debug._command_bank("status"))
	run.debug._command_bank("beat")
	await _frames(2)
	await _choose_level_ups(run)
	# Held still: on some maps the ground there moves the Hero out of its reach.
	run.hero.set_process(false)
	run.hero.position = treasury.position
	await _frames(2)
	run.hero.set_process(true)
	var treasury_window: Variant = run.place_window()
	_check(treasury_window != null and treasury_window._request.get("rewards", []).size() == 2, "the Treasury's window shows gold and crystal")
	run.answer_place("")
	await _frames(1)
	_check(treasury.used and int(save.resources().get("crystal", 0)) == crystal_before + 2,
			"its crystal is added to what the Hero owns")
	# A mixed guard: every stack must fall, and the artifact hops out.
	_stand_clear_for_a_bank(run, places, home + Vector2(0.0, -700.0))
	run.debug._command_bank("crypt", "3")
	var crypt: Node = places.sites.back()
	_clear_places_near(places, crypt.position, crypt, 300.0)
	await _frames(2)
	_check(crypt.state.get("guards", []).size() == 4, "a Crypt's guard is four stacks: " + run.debug._command_bank("status"))
	var drops_before: int = run.artifact_drops.count()
	crypt.state["guards"][0].take_damage(crypt.state["guards"][0].hp, true)
	await _frames(2)
	await _choose_level_ups(run)
	_check(not crypt.state.get("beaten", false) and crypt.state.get("guards", []).size() == 3, "one stack down leaves the Crypt guarded")
	run.debug._command_bank("beat")
	await _frames(2)
	await _choose_level_ups(run)
	run.hero.set_process(false)
	run.hero.position = crypt.position
	await _frames(2)
	run.hero.set_process(true)
	_check(crypt.state.get("beaten", false) and run.place_window() != null and run.places._pending_places[0][0] == crypt,
			"all four beaten opens the Crypt")
	run.answer_place("")
	await _frames(1)
	_check(crypt.used and run.artifact_drops.count() == drops_before + 1, "the Crypt's artifact hops out")
	run.hero.position = home
	await _frames(1)


func _test_map_edge(run: Node2D, places: Node) -> void:
	# A place set past the map's edge stands wholly on the map, and so does a
	# bank's guard.
	var bounds: Rect2 = run.map.bounds
	var tile := float(run.map.tile)
	var hive_entry: Dictionary = places.find("dragon_fly_hive")
	var outside: Array[Vector2] = [bounds.position - Vector2(300, 300), bounds.end + Vector2(300, 300),
			Vector2(bounds.end.x + 500.0, bounds.get_center().y)]
	var all_on := true
	for at: Vector2 in outside:
		var edge_site: Node = places.place(hive_entry, at)
		var foot: Vector2 = edge_site.position
		var hive_ground := Rect2(foot - Vector2(2.0 * tile, 2.0 * tile), Vector2(4.0 * tile, 2.0 * tile))
		var edge_guard: Node = places.behavior_of(edge_site).spawn_guard(edge_site)
		all_on = all_on and bounds.encloses(hive_ground) and edge_guard != null \
				and bounds.grow(-edge_guard.radius + 0.01).has_point(edge_guard.position)
		edge_site.state["guard"] = null
		if edge_guard != null:
			edge_guard.vanish()
		places._remove(edge_site)
	_check(all_on, "places and bank guards set past the edge stand wholly on the map")


# A mine is captured by staying on it and adds to the run's ore. Ends the run.
func _test_mines(run: Node2D, places: Node, clock: Node) -> void:
	_clear_places_near(places, run.hero.position)
	var pit: Node = places.place(places.find("ore_pit"), run.hero.position)
	pit.entry = pit.entry.duplicate(true)
	pit.entry["effect"]["seconds"] = 0.2
	var flagged: bool = _node("AssetDB").has_texture("ui/map_object/ore_pit_flag")
	await _frames(2)
	_check(pit.progress > 0.0 and not pit.owned and run.place_window() == null, "the ring fills while the Hero stays")
	if flagged:
		var grey: Array = places.rules()["flag"]["neutral_color"]
		_check(pit.has_flag() and pit.flag_color().is_equal_approx(Color(grey[0], grey[1], grey[2])),
				"a mine not yet captured flies a grey flag")
	var until: float = clock.now() + 0.5
	while clock.now() < until:
		await process_frame
	_check(pit.owned and places.owned_count() == 1, "and the mine is captured")
	if flagged:
		var own: Array = places.rules()["flag"]["player_colors"][_node("Settings").player_color]
		_check(pit.flag_color().is_equal_approx(Color(own[0], own[1], own[2])), "and flies the player's colour")
	# A Gold Mine's Troglodytes leap out as it is captured, and land round it.
	var mine: Node = places.place(places.find("gold_mine"), run.hero.position + Vector2(0, 300))
	var ambush: Dictionary = mine.entry["effect"]["ambush"]
	var leapt: Array = []
	var catch := func(creature: Creature) -> void: leapt.append(creature)
	run.creature_spawned.connect(catch)
	var came: int = places.behavior_of(mine).spring_ambush(mine, ambush)
	run.creature_spawned.disconnect(catch)
	var hopping := func(c: Creature) -> bool: return c.creature_id == "troglodyte" and (c.behavior is AmbushHopBehavior)
	var landed := func(c: Creature) -> bool: return not (c.behavior is AmbushHopBehavior) and c.sprite.position.y == 0.0
	_check(came >= int(ambush["count"][0]) and came <= int(ambush["count"][1]) and leapt.size() == came
			and leapt.all(hopping), "a Gold Mine's Troglodytes leap out: %d" % came)
	_check(leapt.all(func(c: Creature) -> bool: return c.crowd), "and strike as hard as the waves' do")
	await _frames(int(ceilf(float(ambush["hop_seconds"]) * 60.0)) + 2)
	# One may fall to the Hero's creatures mid-leap (seed 202): only the living land.
	var living := leapt.filter(func(c: Creature) -> bool: return c.is_alive())
	_check(not living.is_empty() and living.all(landed), "and land round it to fight: " + str(leapt.map(func(c: Creature) -> String:
			return "%s %s y=%.1f alive=%s" % [c.behavior.get_script().resource_path.get_file() if c.behavior != null else "none",
					c.position, c.sprite.position.y, c.is_alive()])))
	for creature: Creature in leapt:
		creature.vanish()
	run.resources.gain("ore", 50)
	var ore: int = int(run.resources.collected.get("ore", 0))
	run.open_puzzle()
	var puzzle_open: bool = run.puzzle_window() != null
	run._end_run("defeat")
	await _frames(1)
	_check(puzzle_open and run.puzzle_window() == null and not run.places.is_open(),
			"the run's end closes an open puzzle map")
	var stats: Dictionary = run._end_screen.stats
	_check(stats["mines_captured"] == 1 and stats["mine_bonus"].get("ore", 0) == roundi(ore * 0.1)
			and stats["resources"]["ore"] == ore + roundi(ore * 0.1), "a mine adds to the run's ore: " + str(stats["mine_bonus"]))
	var held: Dictionary = stats["mines_held"].get("ore", {})
	# A row of headings, then the ore's: picture, name, found, mines, bonus, in all.
	var sum: Array = run._end_screen.mine_bonus_table().find_child("Table", true, false).get_children().slice(7).map(
			func(cell: Label) -> String: return cell.text)
	_check(held.get("mines") == 1 and is_equal_approx(held.get("share", 0.0), 0.1) and held.get("found") == ore
			and sum == ["Ore", str(ore), "1", "+10%", str(ore + roundi(ore * 0.1))],
			"the end screen shows how the mine bonus is worked out: " + str(sum))
	_check(stats.has("damage"), "the end screen is given the run's damage")
	run._end_screen.stats["damage"] = {"creature/skeleton": 20.0, "creature/skeleton_warrior": 10.0,
			"spell/magic_arrow": 10.0}
	# The run's own excess damage, where it has any on these rows, would add a column.
	run._end_screen.stats["excess_damage"] = {}
	var damage_scroll: ScrollContainer = run._end_screen.damage_table().find_child("Scroll", true, false)
	var damage_grid: GridContainer = damage_scroll.find_child("Table", true, false)
	# A row of headings, then five cells a row.
	var first_name: Label = damage_grid.get_child(6)
	var first_share: Label = damage_grid.get_child(9)
	_check(damage_grid.get_child_count() == 15 and first_name.text == "Skeleton" and first_share.text == "75%"
			and damage_scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED,
			"the end screen shows each creature's and spell's damage, most first, an upgrade on its plain form's row: %d cells, %s %s" % [
			damage_grid.get_child_count(), first_name.text, first_share.text])
	var many := {}
	for id: String in ["pikeman", "archer", "griffin", "swordsman", "monk", "cavalier", "angel"]:
		many["creature/" + id] = 5.0
	for id: String in ["magic_arrow", "fire_ball", "lightning_bolt", "chain_lightning", "meteor_shower", "ice_bolt"]:
		many["spell/" + id] = 3.0
	run._end_screen.stats["damage"] = many
	damage_scroll = run._end_screen.damage_table().find_child("Scroll", true, false)
	_check(damage_scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
			and damage_scroll.custom_minimum_size.y > 0.0, "past DAMAGE_ROWS rows the damage table scrolls")


# Digging for the Grail: moving or a window stops a dig without using the Day's;
# a miss leaves a hole and uses it; on the Grail's tile the Hero carries it home.
func _test_grail_dig(run: Node2D, clock: Node, save: Node) -> void:
	var places: Node = run.map_objects
	var hunt: Node2D = run.grail_hunt
	var hud: Control = run._hud
	hunt._rules["dig_seconds"] = 0.2
	_check(hunt.has_hunt() and hunt.can_dig_today() and hud.dig_button.visible and not hud.grail_icon.visible,
			"the dig button shows in a run with Obelisks")
	var spot: Vector2 = run.map.middle_of(run.map.grail_spot)
	# A few tiles off the Grail, clear of places (an Obelisk's window would stop
	# the dig) and on clear ground (no digging in forests or mountains), wherever
	# the seed's map put them.
	var near: Vector2 = spot + Vector2(run.map.tile * 3, 0)
	for turn in 32:
		var at: Vector2 = spot + Vector2(run.map.tile * (3 + int(turn / 8.0)), 0).rotated(TAU * turn / 8.0)
		if run.map.cover_of(run.map.cell_at(at)).is_empty() \
				and run.map_objects.sites.all(func(site: Node) -> bool: return site.position.distance_to(at) >= run.map.tile * 3):
			near = at
			break
	run.hero.position = near
	await _action("dig")
	_check(hunt.is_digging(), "the dig key starts a dig")
	run.hero.position += Vector2(6, 0)
	await _frames(2)
	_check(not hunt.is_digging() and hunt.can_dig_today() and hunt.holes.is_empty(),
			"moving stops it without using the Day's dig")
	await _action("dig")
	run.open_puzzle()
	await _frames(2)
	_check(run.puzzle_window() != null and not hunt.is_digging(), "a window opening stops it too")
	run.puzzle_window().closed.emit()
	await _frames(2)
	await _action("dig")
	var until: float = clock.now() + 0.4
	while clock.now() < until:
		await _frames(1)
	_check(hunt.holes.size() == 1 and not hunt.carried and not hunt.can_dig_today()
			and hud._dig_picture.texture.atlas == _node("AssetDB").get_texture("ui/dig_used"),
			"a finished dig away from the Grail leaves a hole and uses the Day's dig")
	await _action("dig")
	_check(not hunt.is_digging() and hunt.holes.size() == 1, "a second dig the same Day is refused")
	_clear_places_near(places, spot)
	run.hero.position = spot
	hunt.dug_on_day = 0
	var grail_drops: Node2D = run.artifact_drops
	var lying: int = grail_drops.count()
	# An enemy shoving the Hero a pixel cancels a dig (seen once, on one seed), and
	# a cancelled dig leaves no hole: then stand on the tile again and dig again.
	for attempt in 3:
		run.hero.position = spot
		await _action("dig")
		until = clock.now() + 0.4
		while clock.now() < until:
			await _frames(1)
		if hunt.grail_out or hunt.holes.size() > 1:
			break
	_check(hunt.grail_out and not hunt.carried and hunt.holes.size() == 2 and grail_drops.count() == lying + 1 + 5
			and run._announcement.text.ends_with("You dig up the Grail!"),
			"a dig on the Grail's tile finds it, and it hops out of the hole with 5 gold piles: %s, %d of %d drops" % [
			run._announcement.text, grail_drops.count(), lying])
	until = clock.now() + 3.0
	while clock.now() < until and not grail_drops.landed():
		await _frames(1)
	run.hero.position = grail_drops.spots()[lying]
	await _frames(2)
	_check(hunt.carried and not hunt.grail_out and hud.grail_icon.visible
			and not hud.dig_button.visible, "picked up, the HUD shows it carried")
	_check(run._announcement.text.ends_with("You take up the Grail!\nLost on Defeat"),
			"taking it says it is lost on Defeat: " + run._announcement.text)
	var town: String = run.hero.town
	_check(hunt.finish_run(false, town) == "lost" and not save.holds_grail(town), "Defeat loses the Grail")
	_check(hunt.finish_run(true, town) == "kept" and save.holds_grail(town)
			and not run.map_objects.BEHAVIORS["reveal_puzzle"].has_hunt(town),
			"Victory takes it home, and that Town has no hunt while it holds one")
	save.remove_grail(town)
	hunt.carried = false
	hunt.holes.clear()
	hunt.queue_redraw()
	var console := _node("DebugConsole")
	# Places come and go meanwhile (a Shrine stood by the spot by now, seed 467): its
	# window would hold the game.
	_clear_places_near(places, spot)
	var lying_then: int = grail_drops.count()
	_check(console.execute("grail_spot").contains("Grail") and run.hero.position == spot
			and console.execute("dig") == "dug up the Grail" and hunt.grail_out,
			"grail_spot and dig find it from the console")
	until = clock.now() + 3.0
	while clock.now() < until and not grail_drops.landed():
		await _frames(1)
	# Where the Grail landed may be by a place too (the same Shrine, seed 467).
	_clear_places_near(places, grail_drops.spots()[lying_then], null, 128.0)
	run.hero.position = grail_drops.spots()[lying_then]
	await _frames(2)
	hunt.carried = false
	hunt.holes.clear()
	hunt.dug_on_day = 0
	hunt.changed.emit()
	await _test_artifact_hunt(run, clock, save)


# A Seer's Hut shows its map and treasure; the HUD then offers its map again
# and the dig; digging at its X pays, uses the Hut up and leaves the Day's dig
# alone, even with that dig used.
func _test_seers_hut(run: Node2D, places: Node, clock: Node) -> void:
	var hunt: Node2D = run.grail_hunt
	var hud: Control = run._hud
	for site: Node in places.sites.duplicate():
		if site.entry["id"] == "seers_hut":
			places._remove(site)
	run._show_grail()
	_check(not hud.seer_button.visible, "no Seer's map button before a Seer's Hut is visited")
	var hut: Node = places.place(places.find("seers_hut"), run.hero.position)
	await _frames(3)
	var window: Control = run.seer_window()
	var request: Dictionary = window._request if window != null else {}
	_check(window != null and window.map_picture != null and request.get("rewards", []).size() == 3
			and String(request.get("text", "")).contains("to the ") and run.place_window() == null,
			"a Seer's Hut shows the land round its X, the way and the treasure in the spell book")
	run.answer_place("")
	await _frames(3)
	_check(not hut.used and hud.seer_button.visible and hud.dig_button.visible,
			"while its treasure is buried the HUD shows the Seer's map and dig buttons")
	run.open_seer_map()
	await _frames(3)
	_check(run.seer_window() != null and String(run.seer_window()._request.get("text", "")).contains("not found"),
			"the Seer's map button shows the map again")
	run.answer_place("")
	await _frames(2)
	var day: int = _node("Calendar").day
	hunt.dug_on_day = day
	var spot: Vector2 = run.map.middle_of(hut.state["quest"]["cell"])
	_clear_places_near(places, spot)
	var trail: Array = hut.state["quest"]["trail"]
	var kept: Array = run.resources.piles().filter(func(pile: Dictionary) -> bool: return pile.get("kept", false))
	_check(kept.size() == trail.size(), "the trail's piles lie on the map: %d" % kept.size())
	# Where the Hero waits to see the glint: a place there (a Shrine, seed 44) would
	# open its window and hold the game.
	var near_x := spot + Vector2(run.map.tile * 4, 0)
	_clear_places_near(places, near_x)
	run.hero.position = near_x
	await _frames(3)
	var glint: Node = hut.state.get("glint")
	_check(glint != null and glint.visible, "near the X a glint plays on it")
	var console := _node("DebugConsole")
	_check(console.execute("seer_spot").contains("X") and run.hero.position == spot, "seer_spot stands the Hero on the X")
	var drops: Node2D = run.artifact_drops
	var before: int = drops.count()
	var picked := []
	var on_pick := func(resource: String, amount: int) -> void: picked.append([resource, amount])
	run.resources.picked_up.connect(on_pick)
	await _action("dig")
	var until: float = clock.now() + 0.4
	# In frames too: a window opening pauses the clock, and the run would wait for good.
	for i in 120:
		if clock.now() >= until:
			break
		await _frames(1)
	var springing: int = drops.count() - before
	_check(hut.used and springing > 2 and picked.is_empty() and hunt.dug_on_day == day,
			"digging at the X with the Day's dig used springs out many piles and uses the Hut up: %d" % springing)
	_check(run._announcement.text.ends_with(hut.entry["effect"]["found_text"]) and not hud.seer_button.visible,
			"it says so and the Seer's map button goes")
	_check(not hut.state.has("glint"), "the glint goes with the dig")
	until = clock.now() + 3.0
	while clock.now() < until and not drops.landed():
		await _frames(1)
	# A place by a pile would open its window as the Hero rides over, and hold
	# the game.
	for site: Node in places.sites.duplicate():
		if site != hut and site.touches(Rect2(spot, Vector2.ZERO).grow(400.0)):
			places._remove(site)
	for at: Vector2 in drops.spots():
		run.hero.position = at
		await _frames(2)
	run.resources.picked_up.disconnect(on_pick)
	var kinds := {}
	for pile: Array in picked:
		kinds[pile[0]] = true
	_check(drops.count() <= before and picked.size() == springing and kinds.has("gold")
			and kinds.size() == 1 + int(hut.entry["effect"]["kinds"]),
			"riding over the piles picks each up: " + str(picked))
	hunt.holes.clear()
	hunt.dug_on_day = 0
	hunt.changed.emit()


# Moves the Hero to the nearest point (4 tiles apart, rings outwards) from which a Windmill could
# drift in: a clear spot just off screen in one of the drift's directions.
# turn: the first direction tried, the drift's next one when left out.
func _stand_where_a_place_can_drift(run: Node2D, places: Node, turn := NAN, entry_id := "windmill") -> void:
	var drift: Dictionary = places._rules["drift"]
	# Room for the place that is to come: sizes differ (a Scholar's, seed 430).
	var entry: Dictionary = places.find(entry_id)
	var steps := int(drift["directions"])
	var tile := float(run.map.tile)
	if is_nan(turn):
		turn = places.roll(places._drift_count, "drift_direction") * TAU
	var resources: Script = load("res://scripts/resource_manager.gd")
	var start: Vector2 = run.hero.position
	for ring in 40:
		for x in range(-ring, ring + 1):
			for y in range(-ring, ring + 1):
				if maxi(absi(x), absi(y)) != ring:
					continue
				var stand: Vector2 = start + Vector2(x, y) * tile * 4.0
				# Not on a place: its window would hold the game, and nothing would drift in (seed 430).
				var touch: Rect2 = places.hero_touch_box(stand).grow(tile)
				if places.sites.any(func(site: Node) -> bool: return site.touches(touch)):
					continue
				run.hero.position = stand
				for step in steps:
					var direction := Vector2.from_angle(turn + TAU * step / steps)
					var at: Vector2 = resources.off_screen(places.get_viewport(), run.hero, direction, drift["margin"])
					if places.clear_spot(run.map, at, entry, places.sites, places._rules):
						return
	run.hero.position = start


# Takes away the places within reach of a point where the Hero is about to
# stand: on some maps one was laid there, and its window would pause the game
# (and with it the game time the checks wait on).
# Removes the places within reach of the Hero's touch box standing at a point
# (places are visited by any part of the Hero's body touching theirs).
func _clear_places_near(places: Node, at: Vector2, keep: Node = null, reach := 96.0) -> void:
	var area: Rect2 = places.hero_touch_box(at).grow(reach)
	for site: Node in places.sites.duplicate():
		if site != keep and site.touches(area):
			places._remove(site)


# Beating a guard can level the Hero up, and the level-up window comes before a
# place's; takes the first choice of each.
func _choose_level_ups(run: Node2D) -> void:
	while not run.level_up_offers().is_empty():
		run.choose_level_up(run.level_up_offers()[0])
		await _frames(1)


# Moves the Hero to the nearest point on the map (4 tiles apart, rings outwards
# from start) with no creature bank within 1500 px and no other place within
# 500 px (whose window would come first), wherever the seed's map put them.
func _stand_clear_for_a_bank(run: Node2D, places: Node, start: Vector2) -> void:
	var banks: Array = places.sites.filter(func(site: Node) -> bool:
		return site.entry["effect"]["type"] == "creature_bank")
	var tile := float(run.map.tile)
	# With no such ground on a crowded map, the spot farthest from every bank, so the
	# new bank (placed beside the Hero) is still the nearest one.
	var best := start
	var best_gap := -1.0
	for ring in 60:
		for x in range(-ring, ring + 1):
			for y in range(-ring, ring + 1):
				if maxi(absi(x), absi(y)) != ring:
					continue
				var at: Vector2 = start + Vector2(x, y) * tile * 4.0
				if not run.map.bounds.grow(-600.0).has_point(at):
					continue
				var gap := INF
				for site: Node in banks:
					gap = minf(gap, site.position.distance_to(at))
				if gap >= 1500.0 and places.sites.all(func(site: Node) -> bool: return site.position.distance_to(at) >= 500.0):
					run.hero.position = at
					return
				if gap > best_gap:
					best_gap = gap
					best = at
	run.hero.position = best


# The Artifact hunt: on the Grail's tile the dig sends 2 to 5 artifacts hopping
# out, which land round the hole and go to the collection when picked up.
func _test_artifact_hunt(run: Node2D, clock: Node, save: Node) -> void:
	var hunt: Node2D = run.grail_hunt
	var drops: Node2D = run.artifact_drops
	var town: String = run.hero.town
	# Places stand idle meanwhile: on some maps one is beside the hole or where
	# an artifact lands, and its window would pause the game under the Hero.
	run.map_objects.set_process(false)
	# Whatever earlier checks left lying (the siege's treasury artifact, on some
	# seeds) is picked up first, so only the hoard is counted.
	var until_old: float = clock.now() + drops.hop_time() + 2.0
	while clock.now() < until_old and not drops.landed():
		await _frames(1)
	for spot: Vector2 in drops.spots():
		run.hero.position = spot
		await _frames(2)
	var owned: Dictionary = save.artifacts(town).duplicate()
	hunt.artifact_hunt = true
	run.hero.position = run.map.middle_of(run.map.grail_spot)
	_check(_node("DebugConsole").execute("dig") == "dug up the artifacts" and hunt.hoard_found
			and not hunt.carried and not hunt.can_dig_today(), "the Artifact hunt's dig finds a hoard, not the Grail")
	_check(run._announcement.text.contains("hoard of artifacts"), "it says artifacts were dug up: " + run._announcement.text)
	_check(drops.count() >= 2 and drops.count() <= 5 and not drops.landed(), "2 to 5 artifacts hop out of the hole")
	var until: float = clock.now() + drops.hop_time() + 2.0
	while clock.now() < until and not drops.landed():
		await _frames(1)
	await _frames(2)
	_check(drops.landed() and drops.count() >= 2, "they land round the hole and wait to be picked up")
	var found: int = drops.count()
	for spot: Vector2 in drops.spots():
		run.hero.position = spot
		await _frames(2)
	var gained := 0
	for id: String in save.artifacts(town):
		gained += int(save.artifacts(town)[id]) - int(owned.get(id, 0))
	_check(drops.count() == 0 and gained == found, "picked up, each goes to the collection (%d of %d)" % [gained, found])
	run.map_objects.set_process(true)
	save.reset_artifacts()
	for id: String in owned:
		for i in int(owned[id]):
			save.add_artifact(town, id)
	hunt.artifact_hunt = false
	hunt.hoard_found = false
	hunt.holes.clear()
	hunt.dug_on_day = 0
	hunt.changed.emit()


# Waits for the hoofbeats to fade out, a second at most.
func _until_quiet(audio: Node) -> void:
	var start := Time.get_ticks_msec()
	while audio.ride() != "" and Time.get_ticks_msec() - start < 1000:
		await _frames(1)
