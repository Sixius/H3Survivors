# gdlint: disable=duplicated-load
extends "res://test/smoke/smoke_group.gd"
## Smoke checks: artifacts.


func _test_artifacts() -> void:
	var run: Node2D = load("res://scenes/run.tscn").instantiate()
	root.add_child(run)
	run.start("sandro")
	run.set_spawning(false)
	var hero: Node2D = run.hero
	var worn: RefCounted = hero.artifacts
	var attack: float = hero.stats.get_stat("attack")
	_check(worn.equip("blackshard_of_the_dead_knight") and hero.stats.get_stat("attack") == attack + 3.0,
			"an artifact adds to a primary skill")
	_check(not worn.equip("centaurs_axe"), "a cheaper one is left where it is")
	_check(worn.equip("sword_of_hellfire") and worn.ids() == ["sword_of_hellfire"]
			and hero.stats.get_stat("attack") == attack + 6.0, "a dearer one takes its place")
	_check(worn.equip("titans_cuirass") and hero.stats.primary_skills()["knowledge"] == 0
			and hero.stats.base_primary_skills()["knowledge"] == 2, "a penalty never goes below nothing")
	var save := _node("SaveData")
	save.reset_artifacts()
	_check(run.give_artifact("treasure") and run.artifact_drops.count() == 1 and save.artifacts("necropolis").is_empty(),
			"a found one drops on the ground")
	await _pick_up_drops(run)
	_check(save.artifacts("necropolis").size() == 1 and save.artifacts("castle").is_empty(),
			"picked up, it goes to the Hero's Town's collection")
	var kept: String = save.artifacts("necropolis").keys()[0]
	_check(kept in worn.ids() or (not worn.has_room(kept) and kept in worn.backpack()),
			"and is put on into an empty slot, else kept in the backpack")
	worn.wear(["centaurs_axe"])
	worn.take("sword_of_hellfire")
	_check(worn.ids().has("centaurs_axe") and not worn.ids().has("sword_of_hellfire")
			and worn.backpack().has("sword_of_hellfire"), "a dearer find never takes a full slot's place")
	worn._backpack.erase("sword_of_hellfire")
	worn.wear(["sword_of_hellfire"])
	run.spawn_creature(load("res://scripts/enemy_factory.gd").create(
			_node("ContentFilter").creatures("castle")[12], "boss"), hero.position + Vector2(200, 0))
	var boss: Node2D = _node("SpatialGrid").all()[0]
	_check(boss.hp_bar != null and boss.hp_bar.visible and boss.hp_bar.fraction == 1.0, "a boss has a Hit Points bar")
	boss.take_damage(boss.hp / 4.0)
	_check(is_equal_approx(boss.hp_bar.fraction, 0.75), "which drops as it is hurt")
	boss.take_damage(boss.hp, true)
	_check(not boss.hp_bar.visible, "and goes when it dies")
	await _frames(1)
	await _pick_up_drops(run)
	var found := 0
	for id: String in save.artifacts("necropolis"):
		found += int(save.artifacts("necropolis")[id])
	_check(found == 2, "a boss leaves one behind")
	_check(not worn.equip("pendant_of_holiness"), "a planned artifact is never worn")

	worn.setup(hero.stats)
	var luck: float = hero.stats.get_stat("luck")
	var fire: float = hero.stats.get_stat("damage_mult", {"school": "fire"})
	_check(worn.equip("clover_of_fortune") and hero.stats.get_stat("luck") == luck + 1.0,
			"an artifact can add to other stats")
	_check(worn.equip("orb_of_tempestuous_fire")
			and hero.stats.get_stat("damage_mult", {"school": "fire"}) > fire
			and is_equal_approx(hero.stats.get_stat("damage_mult", {"school": "water"}), fire),
			"a school's orb only helps that school")
	_check(worn.equip("endless_purse_of_gold") and worn.income() == {"gold": 5}, "and some give gold each Day")
	_check(worn.equip("inexhaustible_cart_of_ore") and worn.income("income_per_week") == {"ore": 1},
			"or a rare resource each Week")
	_check(worn.equip("amulet_of_the_undertaker") and run.necromancy.power() > 0.0,
			"a Necromancy artifact adds to the skill")
	var misc: Array = []
	for id: String in ["charm_of_mana", "talisman_of_mana", "mystic_orb_of_mana", "speculum", "spyglass", "badge_of_courage"]:
		misc = load("res://scripts/artifact_manager.gd").put_on(misc, id)
	_check(misc.size() == 5 and not "charm_of_mana" in misc, "five misc slots, the first put on gives way")
	_check(load("res://scripts/artifact_manager.gd").put_on(["centaurs_axe"], "centaurs_axe") == ["centaurs_axe"],
			"copies never stack")
	worn.setup(hero.stats)
	var ally: Node2D = run.allies.all()[0]
	var pace: float = ally.speed
	worn.equip("cape_of_velocity")
	ally._update_speed()
	_check(ally.speed > pace, "a Speed artifact makes allies faster")
	_check(worn.growth(2, 1.0) == 1.0 and worn.equip("legs_of_legion") and worn.growth(2, 1.0) == 2.0,
			"a Legion piece adds to its tier's weekly growth")
	var hp: float = hero.stats.get_stat("max_hp")
	_check(worn.equip("elixir_of_life") and is_equal_approx(hero.stats.get_stat("max_hp"), (hp + 20.0) * 1.25),
			"a combination artifact gives its parts' effects and its own")
	var manager: Script = load("res://scripts/artifact_manager.gd")
	_check(manager.locks("elixir_of_life") == ["ring", "ring"] and manager.used(worn.ids(), "ring") == 2
			and not worn.equip("ring_of_the_magi") and not worn.equip("ring_of_vitality"),
			"a worn combination artifact locks its parts' slots, as in HoMM3")
	var spots: Array = manager.layout(["elixir_of_life"])
	_check(spots.size() == 3 and not spots[0]["lock"] and spots[1]["lock"] and spots[2]["slot"] == "ring",
			"and the figure shows a padlock in each")
	_check(manager.put_on(["elixir_of_life", "centaurs_axe"], "ring_of_vitality") == ["centaurs_axe", "ring_of_vitality"],
			"putting one on a locked slot takes the combination artifact off")
	worn.setup(hero.stats)
	_check(worn.equip("ring_of_the_magi") and is_equal_approx(hero.stats.get_stat("spell_duration_mult"), 2.0),
			"Conjuring makes spells last longer")
	var relics: Array = []
	for i in 40:
		relics.append(worn.pick("relic"))
	_check(not relics.has("") and relics.all(func(id: String) -> bool: return manager.find(id).get("parts", []).is_empty()),
			"combination artifacts are never found, only forged")
	_check(worn.equip("wizards_well") and worn.has_special("full_mana_each_day"), "the Wizard's Well has its special")
	worn.setup(hero.stats)
	run.open_hero_screen()
	await _frames(1)
	_check(run._hero_screen.artifact_spots.size() == worn.ids().size(), "the hero screen shows them")
	worn._backpack.assign(["centaurs_axe", "speculum", "centaurs_axe", "spyglass", "rib_cage", "skull_helmet",
			"dragonbone_greaves"])
	run._hero_screen.closed.emit()
	run.open_hero_screen()
	await _frames(1)
	_check(run._hero_screen.backpack_spots.size() == 5 and run._hero_screen.backpack_spots[0].modulate.a == 1.0,
			"what isn't worn shows in the backpack, copies sharing a box")
	worn.equip("greater_gnolls_flail")
	run._hero_screen.rebuild()
	await _frames(1)
	var backpack_before: Array = worn.backpack()
	run._hero_screen.backpack_spots[0].pressed.emit()
	await _frames(1)
	run._hero_screen.artifact_spots[0].pressed.emit()
	await _frames(1)
	_check(worn.ids() == ["greater_gnolls_flail"] and worn.backpack() == backpack_before,
			"during a run a click on a worn or backpack artifact changes nothing")
	run._hero_screen.artifacts_button.pressed.emit()
	await _frames(1)
	var stash: Control = run._hero_screen.artifacts_screen
	_check(stash != null and stash.town_id == hero.town, "the hero screen's Artifacts button opens the Town's collection")
	var chosen_before: int = save.chosen_artifact_preset(hero.town)
	var preset_before: Array = save.artifact_preset(hero.town, chosen_before)
	stash.choose_preset((chosen_before + 1) % 3)
	stash.take_all_off()
	_check(stash.in_run and save.chosen_artifact_preset(hero.town) == chosen_before
			and save.artifact_preset(hero.town, chosen_before) == preset_before,
			"during a run the collection can only be looked at: no preset chosen or changed")
	stash.closed.emit()
	await _frames(1)
	_check(run._hero_screen.artifacts_screen == null and is_instance_valid(run._hero_screen),
			"closing it goes back to the hero screen")
	worn.setup(hero.stats)
	run._take_dug_artifact("centaurs_axe")
	_check("centaurs_axe" in worn.ids() and "centaurs_axe" in save.artifact_preset(hero.town, chosen_before),
			"a found artifact put on joins the preset the run started in")
	run.queue_free()
	await _frames(1)

	save.add_artifact("castle", "centaurs_axe")
	save.add_artifact("castle", "clover_of_fortune")
	save.set_artifact_preset("castle", 2, ["centaurs_axe", "clover_of_fortune"])
	save.choose_artifact_preset("castle", 2)
	run = load("res://scenes/run.tscn").instantiate()
	root.add_child(run)
	run.start("adelaide")
	run.set_spawning(false)
	_check(run.hero.artifacts.ids() == ["centaurs_axe", "clover_of_fortune"],
			"a run starts wearing the chosen preset")
	run.hero.artifacts.equip("amulet_of_the_undertaker")
	_check(run.necromancy.power() == 0.0, "without the skill a Necromancy artifact raises nothing")
	run.queue_free()
	await _frames(1)

	var lobby: Control = load("res://ui/hero_select.tscn").instantiate()
	root.add_child(lobby)
	await _frames(1)
	lobby.select("adelaide")
	var screen: Control = lobby.open_artifacts()
	await _frames(1)
	save.add_artifact("castle", "centaurs_axe")
	screen.choose_preset(2)
	await _frames(1)
	_check(screen.town_id == "castle" and screen.worn_spots.size() == 2
			and screen.collection_spots.size() == save.artifacts("castle").size(),
			"the Artifacts screen shows the chosen Hero's Town's collection, a box for each artifact however many copies, and what its preset wears")
	screen.take_all_off()
	await _frames(1)
	screen.collection_spots[0].pressed.emit()
	await _frames(1)
	_check(save.artifact_preset("castle", 2).size() == 1 and screen.worn_spots.size() == 1,
			"a collected artifact is put on with a click")
	screen.choose_preset(0)
	await _frames(1)
	_check(save.chosen_artifact_preset("castle") == 0 and screen.worn_spots.is_empty(), "presets are picked there")
	var taken: String = save.artifact_preset("castle", 2)[0]
	screen.put_on(taken)
	var copies := int(save.artifacts("castle")[taken])
	_check((taken in save.artifact_preset("castle", 0)) == (copies > 1)
			and screen.locked_by(taken).size() == (0 if copies > 1 else 1),
			"a copy worn in another preset is locked there, unless a spare copy is left")
	save.reset_artifacts()
	screen.choose_preset(0)
	await _frames(1)
	_check(screen.forge_spots.is_empty(), "nothing to forge without the parts")
	for part: String in ["charm_of_mana", "talisman_of_mana", "mystic_orb_of_mana"]:
		save.add_artifact("castle", part)
	save.set_artifact_preset("castle", 0, ["charm_of_mana", "talisman_of_mana"])
	screen.choose_preset(0)
	await _frames(1)
	_check(screen.forge_spots.size() == 1, "a combination artifact with every part can be forged")
	save.add_artifact("castle", "armor_of_wonder")
	var forge_window: Control = load("res://ui/forge_window.gd").new()
	forge_window.town_id = "castle"
	root.add_child(forge_window)
	await _frames(2)
	var recipes: Dictionary = forge_window.recipe_parts
	var dim: Color = forge_window.theme.get_color("lobby_unused", "UIKit")
	_check(recipes.size() == forge_window.combinations().size() and recipes.size() >= 12
			and recipes["wizards_well"].size() == 3 and recipes["angelic_alliance"].size() == 6,
			"the Forge lists every combination artifact with its parts")
	_check(recipes["wizards_well"].values().all(func(icon: Control) -> bool: return icon.modulate == Color.WHITE)
			and recipes["angelic_alliance"]["armor_of_wonder"].modulate == Color.WHITE
			and recipes["angelic_alliance"]["sandals_of_the_saint"].modulate == dim,
			"the parts in the Town's collection are bright, the others dimmed")
	forge_window.queue_free()
	await _frames(1)
	screen.forge("wizards_well")
	await _frames(1)
	_check(save.artifacts("castle").has("wizards_well") and not save.artifacts("castle").has("charm_of_mana")
			and save.artifact_preset("castle", 0).is_empty() and screen.forge_spots.is_empty(),
			"forging uses up one copy of each part, and they come off the presets")
	screen.closed.emit()
	lobby.queue_free()
	save.reset_artifacts()
	await _frames(1)


# Waits for the artifacts on the ground to land, then rides over each one.
func _pick_up_drops(run: Node) -> void:
	var clock := _node("GameClock")
	var until: float = clock.now() + 3.0
	while not run.artifact_drops.landed() and clock.now() < until:
		await process_frame
	for spot: Vector2 in run.artifact_drops.spots():
		run.hero.position = spot
		await _frames(2)
