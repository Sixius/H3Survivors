# gdlint: disable=duplicated-load
extends "res://test/smoke/smoke_group.gd"
## Smoke checks: spells and mana.


# Learns a spell with its mana full, so it is cast at once (new spells start empty).
func _learn_ready(book: Node, id: String) -> bool:
	var learned: bool = book.acquire(id)
	book.fill_mana()
	return learned


func _test_spells() -> void:
	var Data: Script = load("res://scripts/spells/spell_data.gd")
	var Manager: Script = load("res://scripts/spells/spell_manager.gd")
	var all: Array = Data.all()
	var enabled := all.filter(func(s: Dictionary) -> bool: return s["status"] == "enabled")
	_check(all.size() == 70, "every spell is listed")
	_check(enabled.all(func(s: Dictionary) -> bool:
		return Manager.BEHAVIORS.has(s.get("behavior")) and s.has("base") and s.has("levels")),
			"enabled spells have a behavior and stats")

	var run: Node2D = load("res://scenes/run.tscn").instantiate()
	root.add_child(run)
	run.start("sandro")
	run.set_spawning(false)
	run.experience.set_process(false)
	run.allies.remove("skeleton")
	await _frames(2)
	var hero: Node2D = run.hero
	var book: Node = hero.spellbook
	_check(book.ids() == ["slow"], "Sandro starts with Slow")
	book.remove("slow")
	_check(not book.acquire("view_earth"), "a disabled spell can't be learned")
	_check(book.acquire("magic_arrow") and book.charge("magic_arrow") == 0.0, "a spell just learned fills up before its first cast")
	book.remove("magic_arrow")

	var target: Node2D = load("res://scenes/creature.tscn").instantiate()
	target.position = Vector2(40, 0)
	run.add_child(target)
	for id: String in ["magic_arrow", "fire_shield", "death_ripple", "fireball", "lightning_bolt"]:
		target.setup("zz_none", 100000.0, 20.0)
		target.position = Vector2(0, 0) if id == "fireball" else Vector2(56 * 1.1, 0)
		target.move_to(target.position)
		_check(_learn_ready(book, id), id + " can be learned")
		var until: float = _node("GameClock").now() + 2.5
		while target.hp == target.max_hp and _node("GameClock").now() < until:
			if id == "fireball":
				# The blast lands on a creature or a random spot; keep the creature there.
				target.move_to(hero.position)
			await process_frame
		_check(target.hp < target.max_hp, id + " damages a creature")
		book.remove(id)

	target.setup("zz_none", 100.0, 10.0)
	_learn_ready(book, "slow")
	await _frames(3)
	_check(target.speed_mult() < 1.0 and target.hp == target.max_hp, "Slow slows and does no damage")
	book.remove("slow")
	var speed: float = hero.stats.get_stat("move_speed")
	run.allies.add("skeleton")
	var stack: Node2D = run.allies.all()[0]
	_learn_ready(book, "haste")
	await _frames(3)
	_check(stack.buff("speed") > 0.0 and hero.stats.get_stat("move_speed") == speed,
			"Haste speeds up a stack, not the Hero")
	book.remove("haste")
	_check(stack.buff("speed") == 0.0, "removing Haste takes it back")
	_node("Settings").mass_spells_at = "expert"
	book.acquire("haste")
	book.level_up("haste")
	var haste: RefCounted = book.get_spell("haste")
	_check(haste.stat("all") == 0.0 and is_equal_approx(haste.stat("speed"), 0.5),
			"Advanced Haste in HoMM3's order: one stack, 50% faster")
	_node("Settings").mass_spells_at = "advanced"
	_check(haste.stat("all") == 1.0 and is_equal_approx(haste.stat("speed"), 0.3),
			"with the option: every stack at Advanced, 30% faster")
	_node("Settings").mass_spells_at = "expert"
	book.level_up("haste")
	_check(haste.stat("all") == 1.0 and is_equal_approx(haste.stat("speed"), 0.5), "Expert Haste: every stack, 50% faster")
	book.remove("haste")
	for id: String in ["bless", "bloodlust"]:
		_learn_ready(book, id)
	_check(not book.acquire("precision") or not book.get_spell("precision").has_target(),
			"Precision has nothing to go on without shooters")
	await _frames(3)
	_check(stack.buff("max_damage") > 0.0 and stack.buff("attack") == 3.0, "Bless and Bloodlust go on the stack")
	for id: String in ["bless", "bloodlust", "precision"]:
		book.remove(id)

	target.setup("zz_none", 100000.0, 20.0)
	target.move_to(Vector2(40, 0))
	target.damage = 10.0
	target.min_damage = 4.0
	target.defense = 10.0
	# A blow wakes a blinded creature: the Hero's creatures (and their shots) stand
	# still meanwhile, or one striking in the frame Blind lands hides it. When
	# they strike depends on when their art has loaded, so on how busy the machine is.
	var stilled: Array[Node] = [run.allies]
	stilled.append_array(run.allies.all())
	for node in stilled:
		node.set_process(false)
	for id: String in ["curse", "weakness", "blind", "disrupting_ray"]:
		_learn_ready(book, id)
	# A busy machine can be a few frames late with the cast, so look for up to half a second.
	var blinded := false
	for i in 30:
		await process_frame
		blinded = blinded or target.is_blind()
		if blinded:
			break
	for node in stilled:
		node.set_process(true)
	_check(is_equal_approx(target.damage_dealt(), 4.0 * 0.91), "Curse: the lowest damage; Weakness: 9% less")
	_check(target.defense_now() == 4.0, "Disrupting Ray: -6 Defense")
	_check(blinded, "Blind freezes the nearest enemy")
	target.take_damage(1.0)
	_check(not target.is_blind(), "a blow wakes a blinded enemy")
	for id: String in ["curse", "weakness", "blind", "disrupting_ray"]:
		book.remove(id)

	_learn_ready(book, "shield")
	await _frames(3)
	_check(is_equal_approx(hero.stats.get_stat("contact_damage_reduction"), 0.15), "Shield: 15% less from blows")
	_node("Settings").protection_on_creatures = true
	book.get_spell("shield").fire()
	_check(hero.stats.get_stat("contact_damage_reduction") == 0.0 and is_equal_approx(stack.buff("slow_bonus"), 0.15),
			"with the option, Shield goes on a stack instead")
	var most: float = load("res://scripts/json_file.gd").load_field("res://data/balance.json", "enemy_behavior")["max_slow"]
	var card: Control = load("res://ui/components/creature_card.gd").new("necropolis", stack.creature_id, hero.stats, stack)
	_check("Slows enemies %d%%" % roundi(minf(stack.slow_strength(), most) * 100.0) in card.description,
			"and the stack's card counts it in how much it slows")
	card.free()
	_node("Settings").protection_on_creatures = false
	book.remove("shield")
	_check(stack.buff("slow_bonus") == 0.0, "removing Shield takes it back")

	_learn_ready(book, "slayer")
	await _frames(3)
	var foe: Node2D = load("res://scenes/creature.tscn").instantiate()
	foe.creature_id = "red_dragon"
	var angel: Node2D = load("res://scenes/creature.tscn").instantiate()
	angel.creature_id = "angel"
	_check(stack.added_against(foe, "attack") == 12.0 and stack.added_against(angel, "attack") == 0.0,
			"Basic Slayer: +12 Attack against Dragons, not yet Angels")
	book.remove("slayer")
	_check(stack.added_against(foe, "attack") == 0.0, "removing Slayer takes it back")
	foe.free()
	angel.free()
	run.allies.remove("skeleton")

	hero.hp = hero.max_hp()
	_learn_ready(book, "cure")
	await _frames(3)
	_check(not book.get_spell("cure").has_target(), "Cure waits while the Hero is unhurt")
	hero.hp = hero.max_hp() - 60.0
	var healed: float = load("res://scripts/spells/behaviors/effect.gd").heal_power(hero.stats.get_stat("spell_power"),
			float(load("res://scripts/spells/spell_data.gd").find("cure")["base"]["power_half"])) + 1.0
	await _frames(3)
	_check(is_equal_approx(hero.hp, hero.max_hp() - 60.0 + healed), "Cure heals Spell Power, diminished, + 1")
	book.remove("cure")

	target.setup("zz_none", 100000.0, 20.0)
	target.move_to(Vector2(200, 0))
	target.flags.assign(["ranged"])
	_learn_ready(book, "forgetfulness")
	await _frames(3)
	_check(target.shot_mult() == 0.5, "Forgetfulness: half the shot damage")
	book.remove("forgetfulness")

	# A lone enemy close by and a group further off: Expert Slow's circle takes the group.
	var crowd: Array[Node2D] = []
	for at: Vector2 in [Vector2(-60, 0), Vector2(150, 0), Vector2(160, 20), Vector2(165, -20)]:
		var one: Node2D = load("res://scenes/creature.tscn").instantiate()
		run.add_child(one)
		one.setup("zz_none", 100000.0, 10.0)
		one.move_to(at)
		crowd.append(one)
	_node("Settings").mass_spells_at = "expert"
	book.acquire("slow")
	book.level_up("slow")
	book.level_up("slow")
	book.get_spell("slow").fire()
	_check(crowd.slice(1).all(func(one: Node2D) -> bool: return one.speed_mult() < 1.0) \
			and crowd[0].speed_mult() == 1.0, "Expert Slow lays its circle on the biggest group")
	book.remove("slow")
	for one in crowd:
		one.queue_free()

	book.acquire("magic_arrow")
	var arrow: RefCounted = book.get_spell("magic_arrow")
	var basic: float = arrow.stat("damage")
	var scale: float = arrow.damage_rules()["scale"]
	_check(is_equal_approx(basic, (9.0 * 2.0 + 10.0 * scale * 1.05) * 1.0525),
			"Magic Arrow: 9 x Spell Power 2 + 10 scaled and with its potency, plus Sandro's Basic Sorcery")
	hero.stats.set_primary_skills({"attack": 9, "defense": 0, "spell_power": 5, "knowledge": 2})
	_check(is_equal_approx(arrow.stat("damage"), (9.0 * 5.0 + 10.0 * scale * 1.05) * 1.0525), "spell damage grows with Spell Power, not Attack")
	var full: float = arrow.damage_rules()["full_power_up_to"]
	var after: float = arrow.damage_rules()["power_after"]
	_check(arrow.effective_power(full) == full
			and is_equal_approx(arrow.effective_power(full + 4.0), full + 4.0 * after),
			"Spell Power above full_power_up_to counts power_after a point")
	basic = arrow.stat("damage")
	_check(book.level_up("magic_arrow") and arrow.stat("damage") > basic, "level_up raises stats")
	book.level_up("magic_arrow")
	_check(not book.level_up("magic_arrow") and arrow.level == 3, "level_up stops at Expert")
	run.queue_free()
	await _frames(2)


func _test_mana() -> void:
	var run: Node2D = load("res://scenes/run.tscn").instantiate()
	root.add_child(run)
	run.start("sandro")
	run.set_spawning(false)
	run.experience.set_process(false)
	run.allies.remove("skeleton")
	await _frames(2)
	var book: Node = run.hero.spellbook
	var difficulty_mana: float = _node("Settings").difficulty_multipliers()["mana_regen"]
	_check(is_equal_approx(book.mana_per_second(), maxf(2.0 + difficulty_mana, 0.0)),
			"Knowledge 2 gives 2 mana per second, and the difficulty adds its share")
	book.remove("slow")
	var target: Node2D = load("res://scenes/creature.tscn").instantiate()
	target.position = Vector2(50, 0)
	run.add_child(target)
	target.setup("zz_none", 1000000.0, 13.0)
	book.acquire("magic_arrow")
	book.acquire("death_ripple")
	var arrow: RefCounted = book.get_spell("magic_arrow")
	var ripple: RefCounted = book.get_spell("death_ripple")
	# A fast rate, so the test is short: costs 15 and 30 at 100 mana a second.
	run.hero.stats.add_modifier("test", "mana_regen", "flat", 100.0 - book.mana_per_second())
	for mode: String in ["separate", "shared"]:
		_check(book.set_mana_mode(mode), "mana mode " + mode)
		var counts := [0, 0]
		var last := [arrow.last_cast, ripple.last_cast]
		# Long enough for several casts each with the shortest gap (mana.min_gap) between.
		var until: float = _node("GameClock").now() + 5.0
		while _node("GameClock").now() < until:
			await process_frame
			for i in 2:
				var at: float = [arrow, ripple][i].last_cast
				if at != last[i]:
					last[i] = at
					counts[i] += 1
		if mode == "separate":
			# The regeneration is shared among the spells still filling (mana.split).
			_check(counts[0] >= 4 and counts[1] >= 2, "both cast, sharing the regeneration")
			var gap := float(JsonFile.load_field("res://data/balance.json", "mana")["min_gap"])
			_check(counts[0] <= ceili(5.0 / gap) + 1, "shortest gap holds")
		else:
			_check(counts[1] >= 4 and absi(counts[0] - counts[1]) <= 1, "shared spells take turns")
	_check(not book.set_mana_mode("nope"), "unknown mana mode is refused")
	run.queue_free()
	await _frames(2)


# Puts a test creature somewhere, standing still.
func _place(creature: Node2D, at: Vector2) -> void:
	creature.position = at
	creature.move_to(at)


func _test_more_spells() -> void:
	var run: Node2D = load("res://scenes/run.tscn").instantiate()
	root.add_child(run)
	run.start("sandro")
	run.set_spawning(false)
	run.experience.set_process(false)
	run.allies.remove("skeleton")
	await _frames(2)
	var book: Node = run.hero.spellbook
	book.remove("slow")
	var near: Node2D = load("res://scenes/creature.tscn").instantiate()
	var next: Node2D = load("res://scenes/creature.tscn").instantiate()
	for one: Node2D in [near, next]:
		run.add_child(one)
		one.setup("zz_none", 100000.0, 10.0)
	_place(near, Vector2(60, 0))
	_place(next, Vector2(3000, 0))
	await _frames(1)

	book.acquire("ice_bolt")
	book.get_spell("ice_bolt").fire()
	var until: float = _node("GameClock").now() + 1.5
	while near.hp == near.max_hp and _node("GameClock").now() < until:
		await process_frame
	_check(near.hp < near.max_hp, "Ice Bolt damages a creature")
	book.remove("ice_bolt")

	near.hp = near.max_hp
	_place(next, Vector2(140, 0))
	await _frames(1)
	book.acquire("chain_lightning")
	book.get_spell("chain_lightning").fire()
	var first: float = near.max_hp - near.hp
	_check(next.hp == next.max_hp, "Chain Lightning's leap comes a moment after the strike")
	until = _node("GameClock").now() + 1.5
	while next.hp == next.max_hp and _node("GameClock").now() < until:
		await process_frame
	var second: float = next.max_hp - next.hp
	var share: float = book.get_spell("chain_lightning").leap_share(near.position.distance_to(next.position))
	_check(first > 0.0 and share < 1.0 and is_equal_approx(second, first * 0.5 * share),
			"Chain Lightning strikes the nearest, then leaps on at half the damage, less for the leap's length")
	book.remove("chain_lightning")

	near.hp = near.max_hp
	_place(next, Vector2(3000, 0))
	await _frames(1)
	book.acquire("fire_wall")
	var wall: RefCounted = book.get_spell("fire_wall")
	wall.fire()
	await _frames(2)
	var burnt: float = near.max_hp - near.hp
	_check(burnt > 0.0 and wall.is_busy(), "Fire Wall burns the creature it is laid on")
	until = _node("GameClock").now() + 1.5
	while near.max_hp - near.hp < burnt * 1.5 and _node("GameClock").now() < until:
		await process_frame
	_check(is_equal_approx(near.max_hp - near.hp, burnt * 2.0), "Fire Wall burns again a second later")
	for i in int(wall.stat("most_walls")) + 2:
		wall.fire()
	_check(wall._groups.size() == int(wall.stat("most_walls")), "Fire Wall never burns past most_walls")
	book.remove("fire_wall")
	_check(not wall.is_busy(), "removing Fire Wall clears its flames")

	near.hp = near.max_hp
	_place(near, Vector2(150, 0))
	await _frames(1)
	book.acquire("land_mine")
	var mines: RefCounted = book.get_spell("land_mine")
	mines.fire()
	var spots: Array = mines._groups[0]["spots"]
	_check(spots.size() == 4, "Basic Land Mine lays 4 mines")
	_place(near, spots[0])
	await _frames(2)
	_check(near.hp < near.max_hp and mines._groups.size() == 1 and mines._groups[0]["spots"].size() < 4,
			"a mine blows under the creature stepping on it and is gone")
	book.remove("land_mine")

	near.hp = near.max_hp
	_place(near, Vector2(60, 0))
	await _frames(1)
	book.acquire("destroy_undead")
	var destroy: RefCounted = book.get_spell("destroy_undead")
	_check(not destroy.has_target(), "Destroy Undead waits while no undead are near")
	near.flags.assign(["undead"])
	_check(destroy.has_target(), "an undead creature near is a target")
	destroy.fire()
	_check(near.hp < near.max_hp, "Destroy Undead damages the undead")
	book.remove("destroy_undead")

	run.allies.add("skeleton")
	var stack: Node2D = run.allies.all()[0]
	var luck: int = stack.luck()
	var morale: int = stack.morale()
	for id: String in ["fortune", "mirth"]:
		book.acquire(id)
		book.get_spell(id).fire()
	_check(stack.luck() == mini(luck + 1, 3) and stack.morale() == mini(morale + 1, 3),
			"Fortune and Mirth: +1 luck and morale on a stack")
	book.remove("fortune")
	book.remove("mirth")
	_check(stack.luck() == luck and stack.morale() == morale, "removing them takes it back")
	run.queue_free()
	await _frames(2)


# A test creature that walks and fights as an enemy does.
func _enemy(run: Node2D, id: String, at: Vector2) -> Node2D:
	var one: Node2D = load("res://scenes/creature.tscn").instantiate()
	run.add_child(one)
	one.setup(id, 1000.0, 10.0)
	one.damage = 5.0
	one.min_damage = 5.0
	one.speed = 40.0
	one.target = run.hero
	one.behavior = load("res://scripts/creature_behaviors/creature_behavior.gd").new()
	one.set_process(true)
	_place(one, at)
	return one


func _test_more_spells_2() -> void:
	var run: Node2D = load("res://scenes/run.tscn").instantiate()
	root.add_child(run)
	run.start("sandro")
	run.set_spawning(false)
	run.experience.set_process(false)
	run.allies.remove("skeleton")
	await _frames(2)
	var hero: Node2D = run.hero
	var book: Node = hero.spellbook
	book.remove("slow")
	var Luck: Script = load("res://scripts/allies/morale_luck.gd")

	var near: Node2D = _enemy(run, "zz_none", Vector2(60, 0))
	await _frames(1)
	for id: String in ["misfortune", "sorrow"]:
		book.acquire(id)
		book.get_spell(id).fire()
		book.remove(id)
	_check(near.luck() == -1 and near.morale() == -1, "Misfortune and Sorrow: luck and morale -1 on the nearest enemy")
	_check(Luck.enemy_luck_mult(-1, 0.0) == 0.5 and Luck.enemy_luck_mult(-1, 0.99) == 1.0 \
			and Luck.enemy_luck_mult(0, 0.0) == 1.0, "an unlucky enemy blow lands at half, now and then")
	_check(Luck.enemy_luck_mult(1, 0.0) == 2.0, "a lucky enemy blow lands double")
	var other: Node2D = _enemy(run, "zz_none", Vector2(-300, 0))
	other.change_luck(2, 10.0)
	other.change_morale(2, 10.0)
	_check(other.luck() == 0 and other.morale() == 0, "enemies start at 0 and, with the option off, never rise above it")
	_node("Settings").enemy_morale_luck = true
	_check(other.luck() == 2 and other.morale() == 2, "with Enemy luck and morale on, they may")
	var plain: Node2D = _enemy(run, "zz_none", Vector2(-300, 60))
	_check(plain.luck() == 0 and plain.morale() == 0, "the option gives enemies nothing by itself")
	_node("Settings").enemy_morale_luck = false
	other.queue_free()
	plain.queue_free()
	near.queue_free()

	var a: Node2D = _enemy(run, "zz_none", Vector2(150, 0))
	var b: Node2D = _enemy(run, "zz_none", Vector2(175, 0))
	await _frames(1)
	book.acquire("berserk")
	book.get_spell("berserk").fire()
	_check(a.is_berserk() and b.is_berserk(), "Berserk takes the enemies where most stand")
	var until: float = _node("GameClock").now() + 3.0
	while a.hp == a.max_hp and b.hp == b.max_hp and _node("GameClock").now() < until:
		await process_frame
	_check(a.hp < a.max_hp or b.hp < b.max_hp, "berserk enemies strike each other")
	book.remove("berserk")
	a.queue_free()
	b.queue_free()

	var walker: Node2D = _enemy(run, "zz_none", Vector2(150, 0))
	walker.speed = 0.0
	await _frames(1)
	book.acquire("quicksand")
	var sand: RefCounted = book.get_spell("quicksand")
	sand.fire()
	var spots: Array = sand._groups[0]["spots"]
	_check(spots.size() == 4, "Basic Quicksand lays 4 patches")
	_place(walker, spots[0])
	await _frames(2)
	_check(walker.is_stuck() and walker.speed_mult() == 0.0, "a creature on foot stepping in is stuck")
	var oldest: Vector2 = spots[0]
	for i in 3:
		sand.fire()
	var lying := 0
	for group: Dictionary in sand._groups:
		lying += group["spots"].size()
	_check(lying == int(sand.stat("most_patches")), "Quicksand never lies past most_patches")
	_check(not sand._groups[0]["spots"].has(oldest), "the oldest patch goes first")
	book.remove("quicksand")

	_place(walker, Vector2(140, 0))
	await _frames(1)
	book.acquire("force_field")
	var field: RefCounted = book.get_spell("force_field")
	field.fire()
	var wall: Array = field._groups[0]["spots"]
	_check(wall.size() == 2, "Basic Force Field stands 2 wide")
	_place(walker, wall[0])
	await _frames(2)
	_check(walker.position.distance_to(wall[0]) >= field.stat("area"), "Force Field puts a creature back at its edge")
	var first: Dictionary = field._groups[0]
	for i in int(field.stat("most_walls")) + 2:
		field.fire()
	var standing := 0
	for group: Dictionary in field._groups:
		standing += int(group["walls"])
	_check(standing == int(field.stat("most_walls")), "Force Field never stands past most_walls")
	_check(not field._groups.any(func(group: Dictionary) -> bool: return is_same(group, first)), "the oldest wall goes first")
	book.remove("force_field")
	walker.queue_free()

	var crowd: Array[Node2D] = []
	for i in 7:
		crowd.append(_enemy(run, "zz_none", hero.position + Vector2.from_angle(TAU * i / 7.0) * 35.0))
	await _frames(1)
	book.acquire("teleport")
	var jump: RefCounted = book.get_spell("teleport")
	_check(jump.has_target(), "Teleport waits for a crowd and has one")
	_check(is_equal_approx(jump.mana_cost(), 12.0 * book.cost_mult() * hero.stats.get_stat("mana_cost_mult", jump.filter())),
			"Basic Teleport costs 12")
	var from: Vector2 = hero.position
	_check(jump.fire() and hero.position.distance_to(from) > 50.0, "Teleport takes the Hero out of the crowd")
	book.remove("teleport")
	for one in crowd:
		one.queue_free()
	await _frames(1)

	var weak: Node2D = _enemy(run, "pikeman", hero.position + Vector2(60, 0))
	weak.hp = 5.0
	await _frames(1)
	book.acquire("hypnotize")
	_check(book.get_spell("hypnotize").fire() and not weak.is_alive()
			and run.allies.spell_guests().size() == 1, "Hypnotize wins a weak enemy over")
	book.remove("hypnotize")

	run.allies.add("skeleton")
	var stack: Node2D = run.allies.all()[0]
	book.acquire("clone")
	_check(book.get_spell("clone").fire() and run.allies.spell_guests().size() == 2
			and run.allies.spell_guests()[1].count() == stack.count(), "Clone copies the stack, as many as it holds")
	book.remove("clone")
	run.queue_free()
	await _frames(2)


# The spells of 2026-12-09: Implosion, Armageddon, the Elementals, Animate Dead
# and Resurrection, Frenzy, Counterstrike, Sacrifice and Titan's Lightning Bolt.
func _test_more_spells_3() -> void:
	var run: Node2D = load("res://scenes/run.tscn").instantiate()
	root.add_child(run)
	run.start("sandro")
	run.set_spawning(false)
	run.experience.set_process(false)
	# No stack yet, so none goes after an enemy these checks free.
	run.allies.remove("skeleton")
	await _frames(2)
	var hero: Node2D = run.hero
	var book: Node = hero.spellbook
	book.remove("slow")
	book.set_process(false)
	var power: float = hero.stats.get_stat("spell_power")

	var weak: Node2D = _enemy(run, "zz_none", hero.position + Vector2(80, 0))
	var tough: Node2D = _enemy(run, "zz_none", hero.position + Vector2(-120, 0))
	weak.hp = 500.0
	await _frames(1)
	book.acquire("implosion")
	_check(book.get_spell("implosion").fire() and tough.hp < tough.max_hp and weak.hp == 500.0,
			"Implosion strikes the toughest enemy near and no other")
	book.remove("implosion")

	var far: Node2D = _enemy(run, "zz_none", hero.position + Vector2(0, 500))
	await _frames(1)
	book.acquire("armageddon")
	_check(book.get_spell("armageddon").fire() and far.hp < far.max_hp and weak.hp < 500.0,
			"Armageddon strikes every enemy in sight")
	book.remove("armageddon")
	for one: Node2D in [weak, tough, far]:
		one.queue_free()
	await _frames(1)

	book.acquire("fire_elemental")
	book.acquire("water_elemental")
	var fire: RefCounted = book.get_spell("fire_elemental")
	_check(fire.fire() and run.allies.spell_guests().size() == 1
			and run.allies.spell_guests()[0].creature_id == "fire_elemental"
			and run.allies.spell_guests()[0].count() == maxi(floori(2.0 * power), 1),
			"Fire Elemental summons 2 for each point of Spell Power")
	_check(not book.get_spell("water_elemental").has_target(), "only one kind of elemental at a time")
	_check(fire.is_busy(), "a summon waits for its elementals to leave")
	book.remove("fire_elemental")
	book.remove("water_elemental")
	run.allies.dismiss_spell_guests(0.01)
	await _frames(2)

	run.allies.add("skeleton")
	run.allies.add_creatures(1, 20.0)
	var stack: Node2D = run.allies.all()[0]
	var own: int = stack.own_count()
	book.acquire("resurrection")
	_check(not book.get_spell("resurrection").has_target(), "Resurrection passes the undead by")
	book.remove("resurrection")
	book.acquire("animate_dead")
	_check(book.get_spell("animate_dead").fire() and stack.count() > own and stack.count() <= own * 2
			and stack.own_count() == own, "Animate Dead raises creatures in an undead stack, at most as many again")
	book.remove("animate_dead")
	_check(stack.count() == own, "the raised creatures go when the spell does")

	book.acquire("frenzy")
	var attack: float = stack.attack_now()
	var defense: float = stack.defense_now()
	_check(book.get_spell("frenzy").fire() and is_equal_approx(stack.attack_now(), attack + defense)
			and is_zero_approx(stack.defense_now()), "Frenzy turns a stack's Defense into Attack")
	book.remove("frenzy")

	var attacker: Node2D = _enemy(run, "zz_none", hero.position + Vector2(300, 0))
	book.acquire("counterstrike")
	hero.struck.emit(attacker)
	_check(attacker.hp == attacker.max_hp, "no stack strikes back without Counterstrike")
	_check(book.get_spell("counterstrike").fire(), "Counterstrike is cast on a stack")
	hero.struck.emit(attacker)
	var left: float = attacker.hp
	_check(left < attacker.max_hp, "under Counterstrike a stack strikes back at whoever hits the Hero")
	hero.struck.emit(attacker)
	_check(attacker.hp == left, "Basic Counterstrike answers once a second")
	book.remove("counterstrike")
	# Off the field as in the game first: the stacks after it let it go.
	attacker.vanish()
	await _frames(1)
	attacker.queue_free()

	book.acquire("sacrifice")
	_check(not book.get_spell("sacrifice").has_target(), "Sacrifice needs two stacks")
	_check(run.allies.add("walking_dead") == "", "a second stack joins")
	await _frames(1)
	var low: Node2D = run.allies.all()[0]
	var high: Node2D = run.allies.all()[1]
	var before: int = high.count()
	_check(book.get_spell("sacrifice").fire() and low.count() == 0 and high.count() > before,
			"Sacrifice gives up the lowest stack and the highest fights with more")
	book.remove("sacrifice")
	_check(low.count() == low.own_count() and high.count() == before, "both are as before once it is over")

	var Pool: Script = load("res://scripts/level_up_pool.gd")
	var Data: Script = load("res://scripts/spells/spell_data.gd")
	book.set_process(true)
	hero.artifacts.equip("titans_thunder")
	await _frames(2)
	_check("titans_lightning_bolt" in book.ids(), "Titan's Thunder puts Titan's Lightning Bolt in the Spellbook")
	_check(Pool.spell_offers(hero, 5, 99, "test").all(func(offer: Dictionary) -> bool:
		return offer.get("id") != "titans_lightning_bolt"), "which no shrine offers")
	hero.artifacts.take_off("titans_thunder")
	await _frames(2)
	_check(not "titans_lightning_bolt" in book.ids(), "and leaves with the artifact")
	book.acquire("haste")
	hero.artifacts.equip("ironfist_of_the_ogre")
	await _frames(2)
	_check(["bloodlust", "fire_shield", "counterstrike"].all(func(id: String) -> bool:
		return id in book.ids() and book.get_spell(id).level == 3) and book.get_spell("haste").level == 1,
			"Ironfist of the Ogre casts its spells at Expert, and leaves a known one as it is")
	var spell_row: Control = run._hud.spell_row
	var skill_row: Control = run._hud.skill_row
	var skills_at := skill_row.global_position.y
	var more := ["magic_arrow", "slow", "bless", "cure", "shield"]
	for id: String in more:
		book.acquire(id)
	hero.artifacts.take_off("ironfist_of_the_ogre")
	book.remove("haste")
	hero.artifacts.equip("ironfist_of_the_ogre")
	book.acquire("stone_skin")
	await _frames(4)
	_check(book.ids().size() == 10 and book.learned_count() == 6 and spell_row.get_child_count() == 10
			and is_equal_approx(skill_row.global_position.y, skills_at),
			"ten spells have a box each, and the skills below stay where they are")
	hero.artifacts.take_off("ironfist_of_the_ogre")
	for id: String in more + ["stone_skin"]:
		book.remove(id)
	await _frames(2)
	book.acquire("haste")
	await _frames(4)
	_check(spell_row.get_child_count() == 6 and is_equal_approx(skill_row.global_position.y, skills_at),
			"without them the boxes are as before")
	_check(book.ids() == ["haste"], "they leave with it, the known one stays")
	_check(Data.is_offered(Data.find("inferno")) and not Data.is_offered(Data.find("armageddon"))
			and Pool.spell_offers(hero, 4, 99, "test").all(func(offer: Dictionary) -> bool:
				return offer.get("id") != "armageddon"), "Armageddon is held back from runs")
	run.queue_free()
	await _frames(2)


# Ultimate Spells (docs/ULTIMATE-PLAN.md): with four Grail buildings every spell
# with a 4th level reaches it and is cast among enemies; then Town Portal asks
# for a Town, moves the Hero there and ends the run as a Tactical retreat.
func _test_ultimate_spells() -> void:
	var save := _node("SaveData")
	var clock := _node("GameClock")
	var rules: Script = load("res://scripts/town_rules.gd")
	var data: Script = load("res://scripts/spells/spell_data.gd")
	var heroes: Script = load("res://scripts/hero_data.gd")
	var towns: Array = rules.town_ids()
	for i in 4:
		save.add_building(towns[i], "grail", {})
	save.unlock_town("necropolis")
	save.unlock_town("castle")
	# The browsers keep an Ultimate level's words hidden until it is had in a run.
	save.reset_ultimate_seen()
	var cards: Script = load("res://ui/info_cards.gd")
	var skill_id: String = load("res://scripts/skill_manager.gd").all().filter(func(s: Dictionary) -> bool:
		return s["status"] == "enabled" and int(s["max_level"]) == 4)[0]["id"]
	_check(_reference_words("magic_arrow").contains(cards.ULTIMATE_UNSEEN)
			and _browser_ultimate_line(skill_id).contains(cards.ULTIMATE_UNSEEN),
			"the spell and skill browsers hide what Ultimate does until it is had in a run")
	var run: Node2D = load("res://scenes/run.tscn").instantiate()
	root.add_child(run)
	run.start("sandro")
	run.set_spawning(false)
	run.experience.set_process(false)
	await _frames(2)
	var hero: Node2D = run.hero
	var book: Node = hero.spellbook
	for id: String in book.ids():
		book.remove(id)
	var with_level: Array = data.all().filter(func(s: Dictionary) -> bool:
		return s["status"] == "enabled" and int(s["max_level"]) == 4)
	_check(with_level.size() == 50, "every working spell but Town Portal has an Ultimate level: %d" % with_level.size())
	var uncast: Array[String] = []
	var below: Array[String] = []
	for spell: Dictionary in with_level:
		var id: String = spell["id"]
		# A ring of enemies round the Hero: weak and tough, a shooter and an undead among them.
		var foes: Array[Node2D] = []
		for k in 8:
			var foe := _enemy(run, "pikeman" if k % 2 == 0 else "zz_none", hero.position + Vector2.from_angle(TAU * k / 8.0) * (50.0 + 8.0 * (k % 3)))
			if k % 2 == 0:
				foe.max_hp = 30.0
				foe.hp = 30.0
			if k == 1:
				foe.flags.assign(["ranged"])
			if k == 3:
				foe.flags.assign(["undead"])
			foes.append(foe)
		hero.hp = hero.max_hp() * 0.5
		book.acquire(id)
		for level in 3:
			book.level_up(id)
		var known: RefCounted = book.get_spell(id)
		if known.level != 4:
			below.append(id)
		book.fill_mana()
		if id == "teleport":
			known.click(hero.position + Vector2(48, 0))
		var until: float = clock.now() + 1.6
		while clock.now() < until:
			await process_frame
		if known.last_cast == -INF:
			uncast.append(id)
		book.remove(id)
		# Summoned elementals would keep the next kind from coming.
		run.allies.dismiss_spell_guests(0.01)
		# Taken off the field, not freed: the Hero's stacks may still be after them.
		for foe in foes:
			if is_instance_valid(foe) and foe.is_alive():
				foe.vanish()
			if is_instance_valid(foe):
				foe.visible = false
				foe.set_process(false)
		await _frames(1)
	_check(below.is_empty(), "each reaches its Ultimate level: %s" % [below])
	# Sandro's skeletons don't shoot, so Precision has no stack to go on.
	uncast.erase("precision")
	# Nor are they living, for Resurrection, and they are his only stack, for Sacrifice.
	uncast.erase("resurrection")
	uncast.erase("sacrifice")
	_check(uncast.is_empty(), "each is cast at its Ultimate level: %s" % [uncast])
	_check(hero.is_alive() and run.portal_window == null, "the Hero is still in the run")
	hero.skills.acquire(skill_id)
	for level in 3:
		hero.skills.level_up(skill_id)
	_check(save.ultimate_seen("spells", "magic_arrow") and save.ultimate_seen("skills", skill_id)
			and not _reference_words("magic_arrow").contains(cards.ULTIMATE_UNSEEN)
			and not _browser_ultimate_line(skill_id).contains(cards.ULTIMATE_UNSEEN),
			"once had at Ultimate in a run, the browsers show what it does")

	# In the winning moment, or the Hero's last, there is no riding home.
	for moment: String in ["_winning", "_dying"]:
		run.set(moment, true)
		var left: bool = run._open_town_portal()
		run._ride_through_portal("castle")
		run.set(moment, false)
		_check(not left and run.portal_window == null, "Town Portal asks nothing while the run is ending (%s)" % moment)
	await _frames(2)
	_check(run._end_screen == null and save.hero_town("sandro") == "", "nor does it end the run or move the Hero")
	_check(not run._is_window_open(), "no window is open yet")
	run._winning = true
	run.level_ups._pending_levels.append(9)
	run.level_ups.show_next()
	run._pending_chests.append({"gold": 500, "experience": 500})
	run._show_chest()
	run.places._pending_places.append([func(_id: String) -> void: pass, {"show": "puzzle"}])
	run.places.show_next()
	_check(not run._is_window_open(), "no level-up, chest or place stops the winning moment")
	run.level_ups.forget_waiting()
	run._pending_chests.clear()
	run.places._pending_places.clear()
	run._winning = false
	book.acquire("town_portal")
	book.fill_mana()
	await _frames(3)
	_check(run._input_guard.is_up(), "a riding key can't pick a Town as the window comes up")
	run._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(run._options == null, "System Options doesn't open over the choice")
	_check(run.portal_window != null and run.portal_window.town_buttons.has("castle")
			and run.portal_window.town_buttons.has("necropolis"),
			"with Ultimate Spells unlocked, Town Portal asks which Town to ride to")
	_check(run.portal_window.cancel_button == null, "there is no Cancel: the Hero must ride")
	run.portal_window.town_buttons["castle"].pressed.emit()
	run.portal_window.ok_button.pressed.emit()
	await _frames(4)
	_check(save.hero_town("sandro") == "castle" and heroes.find("sandro")["town"] == "castle"
			and heroes.home_town(heroes.find("sandro")) == "necropolis",
			"the Hero now belongs to the Town they rode to")
	_check(save.recent_runs()[0].get("retreat", false) and not save.recent_runs()[0].get("victory", true),
			"the run ended as a Tactical retreat, neither Victory nor Defeat")
	save.set_hero_town("sandro", "")
	for i in 4:
		save.remove_building(towns[i], "grail")
	run.queue_free()
	await _frames(2)


# The spell browser's card of a spell, all its words.
func _reference_words(id: String) -> String:
	var card: Control = load("res://ui/info_cards.gd").spell_reference(id)
	var words := "\n".join(card.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text))
	# A level's text stands under its name in gold, in a label of the other kind.
	for level: RichTextLabel in card.find_children("*", "RichTextLabel", true, false):
		words += "\n" + level.get_parsed_text()
	card.free()
	return words


# The skill browser's Ultimate row for a skill.
func _browser_ultimate_line(id: String) -> String:
	var browser: Control = load("res://ui/skill_browser.gd").new()
	root.add_child(browser)
	browser.select(id)
	var line: String = browser._texts[3].text if browser._texts.size() > 3 else ""
	browser.free()
	return line
