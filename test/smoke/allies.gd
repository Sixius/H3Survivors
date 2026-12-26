# gdlint: disable=duplicated-load
extends "res://test/smoke/smoke_group.gd"
## Smoke checks: allied creatures, their abilities and Hero specialties.


func _test_allies() -> void:
	var run: Node2D = load("res://scenes/run.tscn").instantiate()
	root.add_child(run)
	run.start("sandro")
	run.set_spawning(false)
	run.experience.set_process(false)
	run.hero.spellbook.remove("slow")
	run.hero.invulnerable = true
	var allies: Node = run.allies
	var names := func() -> Array: return allies.all().map(func(a: Node) -> String: return a.creature_id)
	_check(names.call() == ["skeleton"], "a run starts with the Town's tier 1 creature")
	var skeleton: Node2D = allies.all()[0]
	_check(allies.weekly_growth(1) == 1.0 and skeleton.count() == 1, "the Fort alone: one Skeleton a Week, a stack of one")
	var single: float = skeleton.damage_against(5.0, 2)
	_node("Events").week_started.emit(2)
	_check(skeleton.count() == 2 and is_equal_approx(skeleton.damage_against(5.0, 2), single * 2.0),
			"the stack grows each Week and strikes harder")
	_check(allies.add("skeleton") != "" and allies.add("pikeman") != "", "no duplicates, no other Towns")
	_check(allies.add("skeleton_warrior") == "" and names.call() == ["skeleton_warrior"], "an upgrade replaces")
	_check(allies.add("skeleton") != "", "the base can't come back over an upgrade")
	allies.remove("skeleton_warrior")
	for id: String in ["walking_dead", "lich", "black_knight"]:
		allies.add(id)
	var roles: Array = allies.all().map(func(a: Node) -> String: return a.role)
	_check(roles == ["defender", "support", "attacker"], "roles follow from stats and tier: " + str(roles))

	var zombie: Node2D = allies.all()[0]
	# Attackers stray further the more stacks ride along; a defender left behind
	# by a riding Hero gives up its fight.
	var knight: Node2D = allies.all()[2]
	var ally_rules: Dictionary = load("res://scripts/json_file.gd").load_dict("res://data/balance.json")["allies"]
	var wider: float = minf(1.0 + float(ally_rules["attacker_roam"]["per_ally"]) * (allies.fighters().size() - 1),
			float(ally_rules["attacker_roam"]["max"]))
	_check(wider > 1.0 and is_equal_approx(knight.movement.roam(), wider) and zombie.movement.roam() == 1.0,
			"attackers hunt further with more stacks beside the Hero, defenders don't")
	var zombie_was := zombie.position
	var knight_was := knight.position
	var now: float = _node("GameClock").now()
	var moved := [run.hero._moved_at, run.hero._moving_since]
	run.hero._moved_at = now
	run.hero._moving_since = now - 1.0
	zombie.position = run.hero.position + Vector2(float(ally_rules["defender_trail_distance"]) + 40.0, 0)
	knight.position = zombie.position
	_check(zombie.movement.trailing() and not knight.movement.trailing(), "a defender far behind a riding Hero is trailing, an attacker never")
	zombie.position = run.hero.position + Vector2(float(ally_rules["defender_trail_distance"]) - 40.0, 0)
	_check(not zombie.movement.trailing(), "close by it is not")
	zombie.position = zombie_was
	knight.position = knight_was
	run.hero._moved_at = moved[0]
	run.hero._moving_since = moved[1]
	var damage: float = zombie.damage_against(5.0, 2)
	run.hero.stats.set_primary_skills({"attack": 11, "defense": 0, "spell_power": 2, "knowledge": 2})
	_check(zombie.damage_against(5.0, 2) > damage and zombie.damage_against(50.0, 2) < damage,
			"Hero Attack raises ally damage, enemy Defense lowers it")
	var lich: Node2D = allies.all()[1]
	var melee: float = zombie.damage_against(5.0, 2)
	var ranged: float = lich.damage_against(5.0, 11)
	run.hero.skills.acquire("offense")
	_check(zombie.damage_against(5.0, 2) > melee and lich.damage_against(5.0, 11) == ranged,
			"Offense boosts melee creatures only")
	melee = zombie.damage_against(5.0, 2)
	run.hero.skills.acquire("archery")
	_check(lich.damage_against(5.0, 11) > ranged and zombie.damage_against(5.0, 2) == melee,
			"Archery boosts shooting creatures only")
	run.hero.spellbook.acquire("magic_arrow")
	var arrow: float = run.hero.spellbook.get_spell("magic_arrow").stat("damage")
	run.hero.skills.level_up("offense")
	run.hero.skills.level_up("archery")
	_check(run.hero.spellbook.get_spell("magic_arrow").stat("damage") == arrow, "neither boosts spells")
	run.hero.spellbook.remove("magic_arrow")

	var slowing: float = zombie.slow_strength()
	run.hero.stats.set_primary_skills({"attack": 1, "defense": 10, "spell_power": 2, "knowledge": 2})
	_check(zombie.slow_strength() > slowing, "Hero Defense strengthens slowing")

	var enemy: Node2D = load("res://scenes/creature.tscn").instantiate()
	enemy.position = Vector2(150, 0)
	run.add_child(enemy)
	enemy.setup("zz_none", 100000.0, 12.0)
	var clock := _node("GameClock")
	var slowed := false
	var until: float = clock.now() + 6.0
	while clock.now() < until and not (slowed and enemy.hp < enemy.max_hp):
		await process_frame
		slowed = slowed or enemy.speed_mult() < 1.0
	_check(enemy.hp < enemy.max_hp, "allies damage enemies")
	_check(slowed and enemy.speed_mult() >= 0.25, "touching allies slow, never to a standstill")
	for ally: Node in allies.all():
		allies.remove(ally.creature_id)
	until = clock.now() + 0.6
	while clock.now() < until:
		await process_frame
	_check(enemy.speed_mult() == 1.0, "slowing wears off once past")
	run.queue_free()
	await _frames(2)


func _test_flying_allies() -> void:
	var run: Node2D = load("res://scenes/run.tscn").instantiate()
	root.add_child(run)
	run.start("sandro")
	run.set_spawning(false)
	run.experience.set_process(false)
	run.hero.spellbook.remove("slow")
	run.hero.invulnerable = true
	run.allies.remove("skeleton")
	run.allies.add("wight")
	var wight: Node2D = run.allies.all()[0]
	wight.position = run.hero.position + Vector2(-250, 0)
	await _frames(3)
	_check(wight.airborne, "a flying ally flies on its way")
	var enemy: Node2D = load("res://scenes/creature.tscn").instantiate()
	enemy.position = wight.position
	run.add_child(enemy)
	enemy.setup("zz_none", 100000.0, 12.0)
	enemy.flags.assign(["flying"])
	enemy.set_airborne(true)
	await _frames(2)
	_check(not enemy.airborne and not wight.airborne, "it forces a flying enemy down and lands")
	var clock := _node("GameClock")
	enemy.move_to(Vector2(5000, 0))
	var until: float = clock.now() + 2.3
	while clock.now() < until:
		await process_frame
	_check(clock.now() >= enemy.grounded_until, "the enemy may take off again afterwards")
	# Up once the Hero has ridden a while; down once the Hero has stood still a
	# while, and not before its least time up.
	var flight: Dictionary = load("res://scripts/json_file.gd").load_dict("res://data/balance.json")["allies"]
	# Back down first: its place ahead of the Hero is a longer flight from where it was left.
	until = clock.now() + 4.0
	while wight.airborne and clock.now() < until:
		await process_frame
	# And down its least time, so it may take off again below.
	until = clock.now() + float(flight["min_ground_seconds"]) + 0.1
	while clock.now() < until:
		await process_frame
	# At its own place: a defender's is ahead of the Hero.
	wight.position = run.hero.position + run.hero.facing * float(flight["follow_distance"])
	run.hero._moved_at = clock.now()
	run.hero._moving_since = clock.now()
	await _frames(3)
	_check(not wight.airborne, "a flying ally stays down when the Hero only just set off")
	run.hero._moving_since = clock.now() - float(flight["takeoff_after_moving"]) - 0.1
	run.hero._moved_at = clock.now()
	await _frames(3)
	_check(wight.airborne, "a flying ally takes off once the Hero has ridden a while")
	until = clock.now() + float(flight["land_after_still"])
	while clock.now() < until:
		await process_frame
	_check(wight.airborne or float(flight["min_air_seconds"]) <= float(flight["land_after_still"]),
			"it stays up its least time")
	until = clock.now() + maxf(float(flight["min_air_seconds"]) - float(flight["land_after_still"]), 0.0) + 0.6
	while clock.now() < until:
		await process_frame
	_check(not wight.airborne, "it lands once the Hero has stood still")
	# Creature bank guests spread over the enemies instead of all on one.
	var raw: Dictionary = (_node("ContentFilter").all_creatures() as Array) \
			.filter(func(entry: Dictionary) -> bool: return entry["id"] == "angel")[0]
	var angels: Array = [run.allies.add_week_guest(raw, run.hero.position + Vector2(40, 0), 1.0),
			run.allies.add_week_guest(raw, run.hero.position + Vector2(44, 0), 1.0)]
	var foes: Array = []
	for offset: Vector2 in [Vector2(120, 0), Vector2(130, 30)]:
		var foe: Node2D = load("res://scenes/creature.tscn").instantiate()
		foe.position = run.hero.position + offset
		run.add_child(foe)
		foe.setup("zz_none", 100000.0, 0.0)
		foes.append(foe)
	await _frames(3)
	_check(angels[0].target != null and angels[1].target != null and angels[0].target != angels[1].target,
			"two guest Angels go after different enemies")
	run.queue_free()
	await _frames(2)


func _test_abilities() -> void:
	var run: Node2D = load("res://scenes/run.tscn").instantiate()
	root.add_child(run)
	run.start("sandro")
	run.set_spawning(false)
	run.hero.spellbook.set_process(false)
	var abilities: GDScript = load("res://scripts/allies/ally_abilities.gd")
	var always := func(_ability: String) -> float: return 0.0
	var never := func(_ability: String) -> float: return 0.99
	run.spawn_dummies(1)
	var enemy: Node2D = _node("SpatialGrid").all()[0]
	enemy.damage = 10.0
	enemy.min_damage = 4.0
	enemy.defense = 8.0
	abilities.on_hit("black_knight", enemy, 1.0, run.hero, never)
	_check(enemy.damage_dealt() == 10.0, "an ability can miss")
	abilities.on_hit("black_knight", enemy, 1.0, run.hero, always)
	_check(enemy.damage_dealt() == 4.0, "a cursed creature deals its least")
	abilities.on_hit("zombie", enemy, 1.0, run.hero, always)
	_check(enemy.damage_dealt() < 4.0 and enemy.defense_now() == 6.0, "disease weakens")
	var health: float = enemy.hp
	abilities.on_hit("ghost_dragon", enemy, 1.0, run.hero, always)
	abilities.on_hit("ghost_dragon", enemy, 1.0, run.hero, always)
	_check(is_equal_approx(enemy.hp, health / 2.0), "aging halves Hit Points once")
	run.hero.hp = 50.0
	abilities.on_hit("vampire_lord", enemy, 20.0, run.hero, always)
	_check(is_equal_approx(run.hero.hp, 50.2), "a Vampire Lord's hit heals the Hero a fifth of a Hit Point")
	abilities.on_hit("vampire", enemy, 20.0, run.hero, always)
	_check(is_equal_approx(run.hero.hp, 50.3), "a Vampire's a tenth")
	run.hero.spellbook.set_mana_mode("separate")
	abilities.on_hit("wraith", enemy, 1.0, run.hero, always)
	_check(run.hero.spellbook.charge("slow") > 0.0, "mana drain feeds the spells")
	_check(abilities.damage_mult("dread_knight", always) == 2.0
			and abilities.damage_mult("black_knight", always) == 1.0, "only the Dread Knight strikes double")
	_check(abilities.damage_mult("angel", never, "arch_devil") == 1.5
			and abilities.damage_mult("angel", never, "imp") == 1.0, "Angels hate Devils")
	_check(is_equal_approx(abilities.damage_mult("champion", never, "imp", 4.0),
			1.0 + float(abilities.entry("jousting")["per_hex"]) * 4.0)
			and abilities.damage_mult("champion", never, "halberdier", 4.0) == 1.0,
			"jousting adds per_hex a hex charged, not against Pikemen")
	_check(abilities.damage_mult("master_genie", never, "efreet_sultan") == 1.5
			and abilities.damage_mult("titan", never, "black_dragon") == 1.5
			and abilities.damage_mult("titan", never, "red_dragon") == 1.0, "Genies and Titans hate their foes")
	_check(abilities.arrows("grand_elf") == 2 and abilities.arrows("wood_elf") == 1
			and abilities.second_attack_gap("grand_elf") < 0.0, "Grand Elves let go two arrows in one shot")
	abilities.on_hit("dendroid_guard", enemy, 1.0, run.hero, never)
	_check(enemy.speed_mult() < 1.0, "Dendroids bind, every blow")
	abilities.after_hit("unicorn", enemy, never)
	_check(not enemy.is_blind(), "blinding can miss")
	abilities.after_hit("war_unicorn", enemy, always)
	_check(enemy.is_blind(), "Unicorns blind")
	_check(abilities.damage_mult("efreeti", never, "master_genie") == 1.5
			and abilities.damage_mult("arch_devil", never, "angel") == 1.5
			and abilities.damage_mult("black_dragon", never, "titan") == 1.5, "Efreet, Devils and Black Dragons hate back")
	_check(abilities.calls_lightning("thunderbird", always) and not abilities.calls_lightning("thunderbird", never)
			and abilities.damage_mult("thunderbird", always) == 1.0, "Thunderbirds call lightning, their own hit a plain one")
	_check(is_equal_approx(abilities.defense_left("behemoth"), 0.6)
			and is_equal_approx(abilities.defense_left("ancient_behemoth"), 0.2)
			and abilities.defense_left("orc") == 1.0, "Behemoths see through Defense")
	_check(abilities.least_morale("minotaur_king", -2) == 1 and abilities.least_morale("minotaur", 3) == 3
			and abilities.least_morale("orc", -2) == -2, "Minotaurs' morale is at least +1")
	_check(abilities.second_attack_gap("wolf_raider") >= 0.0, "Wolf Raiders strike twice")
	var before: float = enemy.damage_dealt()
	abilities.on_hit("dragon_fly", enemy, 1.0, run.hero, always)
	_check(enemy.damage_dealt() < before, "Dragon Flies weaken")
	var most: float = enemy.max_hp
	for i in 7:
		abilities.on_hit("wyvern_monarch", enemy, 1.0, run.hero, always)
	_check(is_equal_approx(enemy.max_hp, most * 0.5), "poison takes up to half the Hit Points")
	_check(abilities.death_stare_damage("mighty_gorgon", enemy, 10, 0.0) == enemy.max_hp
			and abilities.death_stare_damage("mighty_gorgon", enemy, 1, 0.0) == 0.0
			and abilities.death_stare_damage("gorgon", enemy, 10, 0.0) == 0.0, "Mighty Gorgons' death stare")
	run.spawn_dummies(2)
	var dummies: Array = _node("SpatialGrid").all().filter(func(c: Node2D) -> bool: return c != enemy)
	enemy.move_to(Vector2(5000, 5000))
	dummies[0].move_to(Vector2(5040, 5000))
	dummies[1].move_to(Vector2(5000, 4950))
	var breathed: Array = abilities.also_struck("red_dragon", Vector2(4960, 5000), enemy)
	_check(breathed.size() == 1 and breathed[0] == dummies[0], "breath hits the one behind")
	_check(abilities.also_struck("cerberus", Vector2(5000, 4990), enemy).size() == 2
			and abilities.also_struck("orc", Vector2(5000, 4990), enemy).is_empty(), "Cerberus bites three")
	_check(abilities.jousting_hexes(100.0, 7.0) == 2.0 and abilities.jousting_hexes(1000.0, 7.0) == 7.0,
			"a charge counts whole hexes, at most the Speed")
	_check(abilities.second_attack_gap("crusader") >= 0.0 and abilities.second_attack_gap("marksman") >= 0.0
			and abilities.second_attack_gap("swordsman") < 0.0, "Crusaders and Marksmen attack twice")
	var angel := {"id": "angel", "name": "Angel", "town": "castle", "flags": ["flying"]}
	var archangel := {"id": "archangel", "name": "Archangel", "town": "castle", "flags": ["flying"]}
	_check(load("res://scripts/allies/morale_luck.gd").army_parts([angel, archangel]).has(["Angel in the army", 1])
			and abilities.morale_parts([angel, archangel]).size() == 1, "Angels raise morale by 1, once")
	var card: Control = load("res://ui/components/creature_card.gd").new("necropolis", "dread_knight")
	_check("Curse, Death blow." in card.description, "the creature window names abilities")
	card.free()
	run.queue_free()
	await _frames(1)
	# In a run: a Crusader's blow is followed by a second one.
	run = load("res://scenes/run.tscn").instantiate()
	root.add_child(run)
	run.start("adelaide")
	run.set_spawning(false)
	run.hero.invulnerable = true
	run.hero.spellbook.set_process(false)
	run.allies.remove("pikeman")
	run.allies.add("crusader")
	var crusader: Node2D = run.allies.all()[0]
	var Factory: Script = load("res://scripts/enemy_factory.gd")
	var foe: Node2D = run.spawn_creature(Factory.create(_node("ContentFilter").creatures("castle")[0]),
			crusader.position - run.hero.position + Vector2(20, 0))
	foe.hp = 100000.0
	var clock := _node("GameClock")
	var until: float = clock.now() + 5.0
	while crusader._attacks == 0 and clock.now() < until:
		await process_frame
	# The second comes its gap after the first lands, at its animation's middle frame.
	until = clock.now() + crusader.sprite.group_seconds("attack") * 0.6 + abilities.second_attack_gap("crusader") + 0.15
	while clock.now() < until:
		await process_frame
	_check(crusader._attacks == 2, "a Crusader strikes twice")
	run.queue_free()
	await _frames(1)


# Enemy creatures' abilities in a run: a blow leaves its effect on the Hero,
# the Hero's creatures feel it, and the run log counts it.
func _test_enemy_abilities() -> void:
	var run: Node2D = load("res://scenes/run.tscn").instantiate()
	root.add_child(run)
	run.start("sandro")
	run.set_spawning(false)
	run.hero.spellbook.set_process(false)
	var abilities: GDScript = load("res://scripts/enemy_abilities.gd")
	var Factory: Script = load("res://scripts/enemy_factory.gd")
	var clock := _node("GameClock")
	_check(abilities.names("dread_knight") == ["Curses enemies", "Death blow"]
			and run.debug._command_enemy_abilities("zombie") == "zombie: Disease", "enemy_abilities names a creature's")
	var dendroid: Node2D = run.spawn_creature(Factory.create(abilities.raw_of("dendroid_guard")),
			run.hero.position + Vector2(40, 0))
	_check(dendroid.abilities == ["binding"], "a spawned enemy has its abilities")
	var until: float = clock.now() + 5.0
	while not run.hero.effects.any() and clock.now() < until:
		await process_frame
	_check(run.hero.effects.has("hold") and run.hero.effects.slow() > 0.0 and run.hero.slow_limit() < 1.0,
			"a Dendroid's blow binds the Hero: slower, not stopped")
	_check(run.hero.sprite.modulate != Color.WHITE, "the Hero is tinted while it lasts")
	dendroid.take_damage(dendroid.hp, true)
	until = clock.now() + abilities.seconds("binding") + 0.5
	while run.hero.effects.any() and clock.now() < until:
		await process_frame
	_check(not run.hero.effects.any() and run.hero.effects.slow() == 0.0
			and run.hero.sprite.modulate == Color.WHITE, "it wears off")
	var skeleton: Node2D = run.allies.all()[0]
	_check(run.debug._command_afflict("curse").begins_with("on the Hero: Cursed") and skeleton._roll() == int(skeleton.raw["dmg_min"])
			and skeleton._roll() == int(skeleton.raw["dmg_min"]), "cursed, the Hero's creatures deal their least")
	run.debug._command_afflict("fear")
	_check(run.hero.effects.has("fear"), "afflict lands Fear")
	run.hero.effects.clear()
	# On the Hero's creatures, in the HUD's list, and off again with Cure's rule.
	skeleton.position = run.hero.position + Vector2(20, 0)
	_check(run.debug._command_afflict("curse", "creatures").begins_with("on 1 of the Hero's creatures")
			and skeleton.is_afflicted() and not run.hero.effects.any(), "afflict lands Curse on a stack near the Hero")
	run.debug._command_afflict("poison")
	var lines: Array = run._hud.effect_lines()
	_check(lines.size() == 2 and lines[0].begins_with("Poisoned") and "Cursed" in lines[1],
			"the HUD lists what is on the Hero and their creatures: %s" % [lines])
	await _frames(2)
	_check(run._hud.effects_box.get_child_count() == 2 and skeleton.sprite.modulate != Color.WHITE,
			"a line each, and the stack is tinted")
	abilities.cure(run.hero)
	await _frames(2)
	_check(run._hud.effects_box.get_child_count() == 0 and skeleton.sprite.modulate == Color.WHITE, "Cure takes all off")
	run.hero.spellbook.acquire("fire_shield")
	run.hero.spellbook.get_spell("fire_shield").cast()
	await _frames(2)
	_check(run._hud.spells_box.get_child_count() == run._hud.spell_lines().size()
			and run._hud.spell_lines().any(func(line: String) -> bool: return line.begins_with("Fire Shield (")),
			"a helpful spell is listed at the right: %s" % [run._hud.spell_lines()])
	_node("Settings").spell_times_shown = false
	_check(run._hud.spell_lines().is_empty(), "not with Spell durations off")
	_node("Settings").spell_times_shown = true
	run.hero.spellbook.remove("fire_shield")
	_check("off" in run.debug._command_enemy_ability("curse", "off") and abilities.of("black_knight") == []
			and "curse" in run.debug._command_enemy_abilities(), "enemy_ability switches one off")
	run.debug._command_enemy_ability("death_blow", "chance", "1")
	_check(is_equal_approx(abilities.entry("death_blow")["chance"], 1.0), "and changes a number")
	run.debug._command_enemy_ability("reset")
	_check(abilities.of("black_knight") == ["curse"] and abilities.entry("death_blow")["chance"] < 1.0, "reset undoes both")
	var card: Control = load("res://ui/components/creature_card.gd").new("necropolis", "black_knight")
	_check("As an enemy: Curses enemies." in card.description, "the creature window says what it does as an enemy")
	card.free()
	_node("DebugConsole")._on_submitted("check_invariants")
	var report: Dictionary = run.log.finish()
	_check(report["console"] == ["check_invariants"], "the log names only the debug commands typed: %s" % [report["console"]])
	_check(report["format"] == RunLog.FORMAT and int(report["enemy_abilities"]["landed"].get("binding", 0)) >= 1
			and report["enemy_abilities"].has("hatred"), "the run log counts what landed, and hatred")
	_check(int(report["enemy_abilities"]["tally"]["binding"]["creatures"]) == 1
			and int(report["enemy_abilities"]["landed_creatures"].get("curse", 0)) == 1
			and report["enemy_abilities"]["off"] == [], "and what every ability did")
	run.queue_free()
	await _frames(1)


func _test_specialty() -> void:
	var run: Node2D = load("res://scenes/run.tscn").instantiate()
	root.add_child(run)
	run.start("sandro")
	run.set_spawning(false)
	var stats: RefCounted = run.hero.stats
	_check(is_equal_approx(stats.get_stat("damage_mult"), 1.0 + 0.05 * 1.05),
			"Sandro's Sorcery is a little stronger at level 1")
	run.hero.skills.set_hero_level(20)
	_check(is_equal_approx(stats.get_stat("damage_mult"), 1.1), "and twice as strong at level 20")
	run.queue_free()
	await _frames(1)


func _test_creature_specialty() -> void:
	var run: Node2D = load("res://scenes/run.tscn").instantiate()
	root.add_child(run)
	run.start("galthran")
	run.set_spawning(false)
	run.experience.set_process(false)
	var skills: RefCounted = run.hero.skills
	var skeleton: Dictionary = skills.specialty_creature_entry()
	# Percent of the creature's own stat a step: HoMM3's 5, times the knob (balance.json allies.specialty).
	var rules: Dictionary = AllyManager.rules()["specialty"]
	var share: float = float(rules["percent_per_step"]) * float(rules["stat_mult"]) / 100.0
	_check(skills.creature_stat_bonus(skeleton, "att") == ceilf(5.0 * share - 0.0001)
			and skills.creature_stat_bonus(skeleton, "def") == ceilf(4.0 * share - 0.0001),
			"Galthran's Skeletons: a share of Attack 5 and Defense 4 at level 1, rounded up")
	var ally: Node2D = run.allies.all()[0]
	var damage: float = ally.damage_against(5.0, 2)
	var speed: float = ally.speed
	skills.set_hero_level(20)
	_check(skills.creature_stat_bonus(skeleton, "att") == ceilf(5.0 * share * 20.0 - 0.0001)
			and skills.creature_stat_bonus(skeleton, "def") == ceilf(4.0 * share * 20.0 - 0.0001),
			"at level 20 the bonus is 20 times that share")
	_check(ally.damage_against(5.0, 2) > damage, "the stack strikes harder as Galthran levels")
	var warrior: Dictionary = {"id": "skeleton_warrior", "town": "necropolis", "level": 1, "att": 6, "def": 6}
	var zombie: Dictionary = {"id": "walking_dead", "town": "necropolis", "level": 2, "att": 5, "def": 5}
	_check(skills.creature_stat_bonus(warrior, "att") == ceilf(6.0 * share * 20.0 - 0.0001) and skills.creature_speed_bonus(warrior) == 1.0,
			"the upgrade gains too")
	_check(skills.creature_stat_bonus(zombie, "att") == 0.0 and skills.creature_speed_bonus(zombie) == 0.0,
			"other creatures gain nothing")
	run.queue_free()
	await _frames(1)
	var plain: Node2D = load("res://scenes/run.tscn").instantiate()
	root.add_child(plain)
	plain.start("sandro")
	plain.set_spawning(false)
	_check(plain.allies.all()[0].speed < speed, "+1 Speed: Galthran's Skeletons outpace Sandro's")
	plain.queue_free()
	await _frames(1)
