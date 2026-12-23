# gdlint: disable=duplicated-load
extends "res://test/smoke/smoke_group.gd"
## Smoke checks: the Towns screen, its buildings, the Market and the Tavern.

## Their Grail buildings open Ultimate Skills (Favored Skill is behind it).
const GRAIL_TOWNS: Array[String] = ["castle", "tower", "rampart"]


# The real Towns first, then more and fewer of them, with copies.
func _test_town_list() -> void:
	var rules: Script = load("res://scripts/town_rules.gd")
	var real: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(rules.PATH))
	_node("SaveData")._last_town = ""
	var screen: Control = load("res://ui/towns.tscn").instantiate()
	root.add_child(screen)
	await _frames(2)
	_check(screen._town_spots.keys() == ["castle", "necropolis", "tower"] and screen._town_id == "castle",
			"the list shows every Town, in the order they were unlocked in")
	screen._town_spots["castle"].pressed.emit()
	await _frames(2)
	screen.open_hall()
	await _frames(1)
	_check(screen._town_id == "castle" and screen._hall.cards.size() == 16
			and rules.creatures("castle") == ["pikeman"]
			and rules.missing_requirements("castle", "dwelling_4") == ["blacksmith"]
			and rules.missing_requirements("castle", "dwelling_6") == ["dwelling_4"],
			"Castle has its Town Hall, first creature and requirements")
	var stables: Array = screen._hall.cards.filter(func(card: Control) -> bool: return card.building_id == "stables")
	_check(stables.size() == 1 and stables[0].status == "unused" and rules.building("castle", "stables").is_empty(),
			"a building with no use is shown in the Town Hall but can't be built")
	screen.close_hall()
	screen._town_spots["tower"].pressed.emit()
	await _frames(2)
	screen.open_hall()
	await _frames(1)
	_check(screen._town_id == "tower" and screen._hall.cards.size() == 18
			and rules.creatures("tower") == ["gremlin"]
			and rules.missing_requirements("tower", "dwelling_4") == ["mage_guild", "dwelling_2", "dwelling_3"]
			and rules.missing_requirements("tower", "dwelling_4_upgraded") == ["dwelling_4"]
			and rules.building("tower", "lookout_tower").is_empty(),
			"Tower has its Town Hall, first creature and requirements")
	var shine_of: Callable = func(id: String) -> bool:
		var box: Control = screen._hall.cards.filter(func(c: Control) -> bool: return c.building_id == id)[0]
		return box.get_children().any(func(n: Node) -> bool: return n is Label and n.material != null)
	var shone: bool = not rules.is_built("tower", "tavern") and shine_of.call("tavern")
	screen.close_hall()
	var castle_had: bool = rules.is_built("castle", "tavern")
	_node("SaveData").add_building("castle", "tavern", {})
	screen.open_hall()
	await _frames(1)
	_check(shone and not shine_of.call("tavern") and not rules.is_built("tower", "tavern"),
			"a Tavern's name shines in the Town Hall until any Town has built one")
	screen.close_hall()
	if not castle_had:
		_node("SaveData").remove_building("castle", "tavern")
	_check(rules.creatures("rampart") == ["centaur"]
			and rules.missing_requirements("rampart", "dwelling_7") == ["dwelling_6", "mage_guild_2"]
			and rules.missing_requirements("rampart", "dendroid_saplings") == ["dwelling_5"]
			and rules.building("rampart", "treasury").is_empty() and rules.building("rampart", "mystic_pond").is_empty()
			and rules.town("rampart")["hall"].reduce(func(n: int, row: Array) -> int: return n + row.size(), 0) == 17,
			"Rampart has its Town Hall, first creature and requirements")
	screen.queue_free()
	await _frames(1)
	screen = load("res://ui/towns.tscn").instantiate()
	root.add_child(screen)
	await _frames(2)
	_check(screen._town_id == "tower" and _node("SaveData").last_town() == "tower",
			"the Towns screen opens on the Town shown last")
	screen.queue_free()
	await _frames(1)

	var copy := _folder + "buildings.json"
	_write_text(copy, JSON.stringify({"towns": [real["towns"][0]]}))
	rules.path = copy
	_node("SaveData")._last_town = ""
	screen = load("res://ui/towns.tscn").instantiate()
	root.add_child(screen)
	await _frames(2)
	_check(screen._town_spots.is_empty(), "one Town needs no list")
	screen.queue_free()

	var towns: Array = []
	_node("SaveData").unlock_town("rampart")
	_node("SaveData").unlock_town("stronghold")
	for id: String in ["necropolis", "castle", "tower", "rampart", "stronghold"]:
		var town: Dictionary = real["towns"][0].duplicate(true)
		town["id"] = id
		towns.append(town)
	_write_text(copy, JSON.stringify({"towns": towns}))
	rules.path = copy
	_node("SaveData")._last_town = ""
	screen = load("res://ui/towns.tscn").instantiate()
	root.add_child(screen)
	await _frames(2)
	_check(screen._town_spots.keys() == ["castle", "necropolis", "tower", "rampart"], "the list shows four Towns")
	screen._town_spots["rampart"].pressed.emit()
	await _frames(2)
	_check(screen._town_id == "rampart" and screen._town_spots.keys() == ["necropolis", "tower", "rampart", "stronghold"]
			and root.gui_get_focus_owner() == screen._town_spots["rampart"], "picking a Town shows it and scrolls")
	screen.scroll_list(-1)
	await _frames(1)
	_check(screen._town_id == "rampart" and screen._town_spots.keys() == ["castle", "necropolis", "tower", "rampart"],
			"the wheel scrolls the list, not the Town")
	screen.scroll_list(-1)
	_check(screen._town_spots.keys()[0] == "castle", "and stops at the list's end")
	var arrows: Array = screen._list_nodes.filter(func(node: Control) -> bool:
		return not node is Label and not node in screen._town_spots.values())
	_check(arrows.size() == 2, "the list has its two arrows")
	if arrows.size() == 2:
		arrows.back().pressed.emit()
		await _frames(1)
		_check(screen._town_id == "rampart" and screen._town_spots.keys()[0] == "necropolis", "the down arrow scrolls the list, not the Town")
	screen.open_hall()
	await _frames(1)
	_check(screen._town_spots["necropolis"].focus_mode == Control.FOCUS_NONE, "the list is out of reach under a window")
	screen.close_hall()
	screen.queue_free()
	await _frames(1)
	rules.path = rules.PATH
	DirAccess.remove_absolute(copy)


# The Mage Guild's research: bought in the Town, picked from on New Game, used in a run.
func _test_mage_guild() -> void:
	var save := _node("SaveData")
	var guild: Script = load("res://scripts/mage_guild.gd")
	var rules: Script = load("res://scripts/town_rules.gd")
	var pool: Script = load("res://scripts/level_up_pool.gd")
	_remove_save()
	var kept: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_save_path))
	kept["version"] = 11
	kept["resources"] = {"gold": 900.0}
	_write_text(_save_path, JSON.stringify(kept))
	save.load_save()
	_check(save.resources().get("gold") == 900 and save.researched("necropolis").is_empty()
			and save.favored_skill("necropolis") == "", "a version 11 save is carried over with no research")
	for resource: String in rules.RESOURCES:
		save.add_resource(resource, 200000 if resource == "gold" else 300)
	_check(guild.level("necropolis") == 0 and guild.status("necropolis", "reroll_1") == "locked"
			and not guild.research("necropolis", "reroll_1"), "no research without a Mage Guild")
	_check(rules.build("necropolis", "mage_guild") and guild.level("necropolis") == 1, "a Mage Guild is built")

	_node("SaveData")._last_town = ""
	var screen: Control = load("res://ui/towns.tscn").instantiate()
	root.add_child(screen)
	await _frames(2)
	screen.select_town("necropolis")
	await _frames(1)
	var window: Control = screen.open_mage_guild()
	await _frames(1)
	_check(screen._town_id == "necropolis" and window != null
			and window.research_buttons.size() == guild.all().size()
			and not window.is_rolled("reroll_1") and window.is_rolled("skill_slot_1")
			and window.research_buttons["reroll_1"].position == Vector2(222, 437)
			and window.research_buttons["skill_slot_1"].position == Vector2(48, 53),
			"a built Mage Guild shows its research where the game shows spells, the tiers above its level rolled up")
	# A mark is named only when its picture is imported.
	var marks_drawn := not _skip_without_art("the Mage Guild's Gold marks")
	if marks_drawn:
		_check(window.mark_art("reroll_1") == "ui/resource_small/gold" and window.mark_art("skill_slot_1") == "",
				"a research that can be paid for is marked with Gold, a rolled scroll with nothing")
	# Costs are told in the status bar only, never in a right-click card.
	var card: Control = window.research_card("reroll_1")
	var card_text := " ".join(card.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)) \
			+ " ".join(card.find_children("*", "RichTextLabel", true, false).map(func(l: RichTextLabel) -> String: return l.text))
	_check(not "Cost" in card_text and not "Gold" in card_text and "Costs" in window.state_text("reroll_1")
			and "Costs" in window.research_buttons["reroll_1"].hint,
			"a research's card names no cost; the status bar does")
	card.free()
	var purse: Dictionary = save.resources()
	save.add_resource("gold", -int(purse["gold"]))
	window._update()
	if marks_drawn:
		_check(window.mark_art("reroll_1") == "ui/town/mark_unaffordable", "one too dear with the crossed-out Gold")
	save.add_resource("gold", purse["gold"])
	window._update()
	var gold: int = save.resources()["gold"]
	var gems: int = save.resources()["gems"]
	_check(window.research("reroll_1") and save.resources()["gold"] == gold - 1000
			and save.resources()["gems"] == gems - 2 and guild.status("necropolis", "reroll_1") == "researched"
			and window.state_text("reroll_1") == "Researched.", "a research is paid for and kept")
	_check(not window.research("reroll_1") and not window.research("reroll_2")
			and save.resources()["gold"] == gold - 1000, "once only, and tier 2 waits for a level 2 guild")
	var asked: Control = window.pick("banish_1")
	await _frames(1)
	_check(asked != null and window.question == asked and asked.cancel_button.is_inside_tree(),
			"picking a scroll asks whether to research it")
	asked.ok_button.pressed.emit()
	await _frames(2)
	_check(window.question == null and guild.status("necropolis", "banish_1") == "researched"
			and save.resources()["gold"] == gold - 2000, "OK buys it")
	asked = window.pick("skill_slot_1")
	await _frames(1)
	_check(asked != null and asked.ok_button.disabled, "a research out of reach is only told of")
	asked.ok_button.pressed.emit()
	await _frames(2)
	_check(guild.status("necropolis", "skill_slot_1") == "locked" and save.resources()["gold"] == gold - 2000,
			"and not bought")
	_check(guild.total("necropolis", "rerolls") == 1.0 and guild.total("castle", "rerolls") == 0.0,
			"it serves its own Town only")
	var tome: Control = window.list_buttons["chances"]
	tome.mouse_entered.emit()
	var lit: bool = tome.is_chosen()
	tome.mouse_exited.emit()
	_check(lit and not tome.is_chosen(), "the tome's golden outline lights up while it is pointed at")
	var chances: Control = window.show_list("chances")
	await _frames(1)
	_check(chances != null and chances.table == "skills" and chances.rows.size() == 18 and chances.column_spots.size() == chances.columns.size(),
			"the tome on the desk opens the table of skills by class")
	var own: Rect2 = chances.framed()
	chances.point_at_town("rampart")
	var town_box: Rect2 = chances.framed()
	chances.row_spots[3].mouse_entered.emit()
	var druid: Rect2 = chances.framed()
	chances.column_spots["archery"].mouse_entered.emit()
	var archery: Rect2 = chances.framed()
	chances.column_spots["archery"].mouse_exited.emit()
	_check(town_box != own and druid.size.y < town_box.size.y and archery.size.y > town_box.size.y
			and archery.size.x < druid.size.x and chances.framed() == own,
			"the golden frame goes to the Town, class or skill pointed at, then back to the guild's Town")
	chances.row_spots[8].pressed.emit()
	_check(chances.rows[8]["id"] == "death_knight" and chances.columns[0] == "necromancy" and chances.cell_text(0, 0).is_empty(),
			"picking the Death Knight puts Necromancy first; a Knight never gets it")
	chances.table_buttons["spells"].pressed.emit()
	chances.level_buttons[2].pressed.emit()
	await _frames(1)
	_check(chances.rows.size() == 9 and chances.columns.has("death_ripple") and not chances.columns.has("fireball"),
			"and the spells by Town, a level at a time")
	_check(chances.column_spots["death_ripple"].get_children().any(func(part: Node) -> bool:
			return part is TextureRect and part.texture == root.get_node("AssetDB").get_texture("spell/death_ripple")),
			"with the pictures of the spells' cards")
	_check(chances.page_count() == 1 and not chances.page_buttons[1].visible, "a level's spells fit one page")
	# As if the level had both levels' spells: more than one page holds.
	for i in chances.rows.size():
		chances._shares[i].merge(load("res://scripts/level_up_chances.gd").spell_shares(3, chances.rows[i]["id"]))
	chances._all.append_array(load("res://scripts/level_up_chances.gd").spells(3).map(func(spell: Dictionary) -> String: return spell["id"]))
	chances._show_page()
	var first_page: Array = chances.columns
	chances.page_buttons[1].pressed.emit()
	_check(chances.page_count() == 2 and first_page.size() + chances.columns.size() == chances._all.size()
			and not chances.columns.has(first_page[0]) and chances._cell(0, 0).size.x >= chances.NARROWEST["spells"],
			"more spells than fit go on a second page")
	chances.close_button.pressed.emit()
	await _frames(1)
	_check(window.browser == null and window.list_buttons["chances"].has_focus(), "closing it returns to the tome")
	window.exit_button.pressed.emit()
	_check(screen._mage_guild == null, "Leave returns to the town")
	screen.queue_free()
	await _frames(1)

	_check(rules.build("necropolis", "mage_guild_2") and rules.build("necropolis", "mage_guild_3")
			and guild.level("necropolis") == 3, "the guild is raised to level 3")
	_check(guild.find("favored_skill").is_empty(), "Favored Skill isn't there before Ultimate Skills")
	# Three Grail buildings open Ultimate Skills, and Favored Skill with it.
	for town: String in GRAIL_TOWNS:
		save.add_building(town, "grail", {})
	for entry: Dictionary in guild.all():
		guild.research("necropolis", entry["id"])
	save.load_save()
	_check(guild.researched("necropolis").size() == guild.all().size() and guild.total("necropolis", "rerolls") == 2.0
			and guild.total("necropolis", "banishes") == 2.0, "a level 3 guild can research everything, kept in the save")

	# New Game: the favored skill, for a Town that has researched it.
	save.free_hero("sandro")
	save.free_hero("adelaide")
	var lobby: Control = load("res://ui/hero_select.tscn").instantiate()
	root.add_child(lobby)
	await _frames(3)
	lobby.select("adelaide")
	_check(lobby.favored_button.disabled and lobby.favored_button.hint.contains("Castle")
			and lobby.open_favored_skill() == null, "Castle has not researched Favored Skill: its button is greyed")
	lobby.select("sandro")
	_check(not lobby.favored_button.disabled, "Necropolis has: the button works")
	var picker: Control = lobby.open_favored_skill()
	await _frames(1)
	_check(picker != null and picker.skill_spots.has("wisdom") and not picker.skill_spots.has("first_aid"),
			"it lists the skills of the Hero's class")
	_check_kept_in(picker, "Favored Skill")
	_check(picker.pick("wisdom") and guild.favored("necropolis") == "wisdom" and not picker.pick("first_aid")
			and picker.skill_spots["wisdom"].is_chosen(), "a skill is favored for the Town")
	picker.close_button.pressed.emit()
	await _frames(1)
	_check(not is_instance_valid(picker) and lobby.is_inside_tree(), "Done returns to New Game")
	var lobby_guild: Control = lobby.open_mage_guild()
	await _frames(1)
	_check_kept_in(lobby_guild, "the Mage Guild")
	lobby_guild.closed.emit()
	await _frames(1)
	for town: String in GRAIL_TOWNS:
		save.remove_building(town, "grail")
	lobby.select("adelaide")
	lobby.select("sandro")
	_check(not lobby.favored_button.visible, "without Ultimate Skills New Game has no Favored Skill button")
	# The flag steps through every colour and back.
	var settings: Node = _node("Settings")
	var first: int = settings.player_color
	var seen := {}
	for i: int in settings.PLAYER_COLORS.size():
		lobby.next_player_color()
		await _frames(1)
		seen[settings.player_color] = true
	lobby.random_hero = true
	lobby.select("sandro")
	for random: bool in [true, false]:
		lobby.random_secondary = random
		lobby.next_player_color()
		await _frames(1)
		_check(lobby.random_hero and lobby.random_secondary == random, "and Random's Secondary Hero stays as chosen")
	settings.player_color = first
	lobby.random_hero = false
	lobby.select("sandro")
	_check(seen.size() == settings.PLAYER_COLORS.size() and settings.player_color == first
			and lobby.selected_id == "sandro", "New Game's flag picks each of the eight colours, keeping the Hero")
	lobby.queue_free()
	await _frames(1)

	# In a run.
	var run: Node2D = load("res://scenes/run.tscn").instantiate()
	root.add_child(run)
	run.start("sandro")
	run.set_spawning(false)
	var hero: Node2D = run.hero
	var spell: String = hero.spellbook.ids()[0]
	# No research gives full_start now; the rule itself stays.
	_check((hero.spellbook.charge(spell) == 1.0) == guild.has("necropolis", "full_start"),
			"the run starts with full mana only with a research that gives it")
	_check(run.rerolls_left == 2 and run.banishes_left == 2 and pool.skill_cap(hero) == 8,
			"the run has the Town's rerolls and banishes, and room for eight skills")
	await _frames(2)
	_check(run._hud.skill_row.get_child_count() == 8, "the HUD has eight skill boxes")
	run.experience.drop(int(run.experience.threshold(2)), hero.position + Vector2(20, 0))
	var clock := _node("GameClock")
	var until: float = clock.now() + 3.0
	while run.level_ups._level_screen == null and clock.now() < until:
		await process_frame
	var level_up: Node = run.level_ups._level_screen
	_check(level_up != null and level_up.reroll_button.visible and level_up.reroll_button.text == "Reroll (2)"
			and level_up.banish_button.visible and level_up.banish_button.text == "Banish (2)",
			"the level-up shows Reroll and Banish with what is left")
	var before: Array = run.level_up_offers().duplicate()
	_check(before.size() == 2 and int(before[0]["from"]) > 0, "Steady Study: one skill offered is a rise")
	_check(run.reroll_level_up(1) and run.rerolls_left == 1 and run.level_up_offers()[0] == before[0]
			and run.level_up_offers()[1]["id"] != before[1]["id"] and level_up._cards.size() == 2
			and level_up.reroll_button.text == "Reroll (1)", "Careful Reroll draws only the chosen skill again")
	var gone: String = run.level_up_offers()[0]["id"]
	_check(run.banish_level_up(0) and run.banishes_left == 1 and gone in run.banished
			and run.level_up_offers().all(func(offer: Dictionary) -> bool: return offer["id"] != gone)
			and level_up.banish_button.text == "Banish (1)", "Banish takes a skill out and another comes in")
	_check(range(3, 40).all(func(level: int) -> bool:
			return pool.offers(hero, level, run.banished).all(func(offer: Dictionary) -> bool: return offer["id"] != gone)),
			"a banished skill isn't offered again in the run")
	run.rerolls_left = 0
	_check(not run.reroll_level_up(1), "no reroll without one left")
	run.choose_level_up(run.level_up_offers()[0])
	_check(run.level_ups._level_screen == null, "a choice is still made as before")
	hero.spellbook.get_spell(spell).mana = 0.0
	hero.spellbook.shared_mana = 0.0
	run._on_level_up(run.experience.level)
	_check(hero.spellbook.charge(spell) > 0.0, "Insight: a level-up gives mana")
	await _frames(2)
	run.queue_free()
	await _frames(1)
	_remove_save()
	save.load_save()


# Whether the arrows and Tab stay within a window over New Game, from everything
# in it that takes the keyboard.
func _check_kept_in(window: Control, name: String) -> void:
	var out: Array = []
	for each: Control in window.find_children("*", "Control", true, false):
		if each.focus_mode != Control.FOCUS_ALL or not each.is_visible_in_tree():
			continue
		var reached: Array = [each.find_next_valid_focus(), each.find_prev_valid_focus()]
		for side: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			reached.append(each.find_valid_focus_neighbor(side))
		if reached.any(func(to: Control) -> bool: return to != null and to != window and not window.is_ancestor_of(to)):
			out.append(each.name)
	_check(out.is_empty(), "the keyboard doesn't leave %s for New Game under it: %s" % [name, out])


# The Marketplace trades at the rate for one Marketplace; bought once, it stands in every Town.
func _test_tavern() -> void:
	var save := _node("SaveData")
	var goals: Script = load("res://scripts/tavern_goals.gd")
	_remove_save()
	save.load_save()
	_write_text(_save_path, JSON.stringify({"version": 6,
			"high_scores": [], "resources": {"gold": 900.0}, "towns": {}, "towns_unlocked": ["castle"],
			"heroes_freed": [], "grails": [], "artifacts": {}, "artifact_presets": [[], [], []], "artifact_preset": 0}))
	save.load_save()
	_check(save.resources().get("gold") == 900 and save.tavern_offers().is_empty() and goals.chosen().is_empty(),
			"a version 6 save is carried over with nothing from the Tavern")
	var offers: Array = goals.offers()
	_check(offers.size() == 3 and offers.duplicate().filter(func(id: String) -> bool: return offers.count(id) == 1).size() == 3
			and save.tavern_offers() == offers, "the Tavern offers three different goals, kept in the save")
	_check(not goals.choose("no_such_goal", "instead") and goals.choose(offers[1], "also")
			and goals.chosen()["id"] == offers[1] and goals.chosen()["mode"] == "also",
			"an offered goal is chosen with its mode")
	_check(goals.condition_text("Survive until Month 4") == "Survive until Month 4, and: " + goals.chosen()["name"],
			"New Game names a goal won as well as surviving")
	_check(goals.reroll() and save.resources()["gold"] == 400
			and goals.offers().all(func(id: String) -> bool: return not id in offers),
			"other deeds cost 500 Gold and are all new")
	_check(not goals.reroll() and save.resources()["gold"] == 400, "not without the Gold")
	var played: String = goals.chosen()["id"]
	var before: Array = goals.offers()
	goals.finish_run()
	_check(goals.chosen().is_empty() and goals.offers().all(func(id: String) -> bool:
			return not id in before and id != played), "after a run the goal is used up and new ones are offered")

	save.add_resource("wood", 100)
	save.add_resource("gold", 10000)
	_check(load("res://scripts/town_rules.gd").build("castle", "tavern"), "a Tavern is built")
	_node("SaveData")._last_town = ""
	var screen: Control = load("res://ui/towns.tscn").instantiate()
	root.add_child(screen)
	await _frames(2)
	var window: Control = screen.open_tavern()
	await _frames(1)
	_check(window != null and window.cards.size() == 3 and window.cards.keys() == window.sorted_offers(),
			"a built Tavern shows the goals on offer")
	_check(window.mode == "also" and window.mode_buttons["also"].button_pressed,
			"the Tavern starts on As well as surviving")
	var second: String = window.cards.keys()[2]
	window.pick(second)
	window.pick_mode("instead")
	_check(window.choose() and goals.chosen()["id"] == second and goals.chosen()["mode"] == "instead"
			and window.choose_button.disabled and "Next run: " + goals.chosen()["name"] in window._chosen_text.text,
			"Choose keeps the goal for the next run")
	_check(goals.condition_text("Survive until Month 4") == goals.text(goals.find(second)),
			"New Game names a goal won in place of surviving")
	var gold: int = save.resources()["gold"]
	_check(window.reroll() and save.resources()["gold"] == gold - 500 and not second in window.cards
			and goals.chosen()["id"] == second, "other deeds keep the chosen goal")
	var usual: int = goals.usual_days()
	_check(goals.victory_days() == usual and window.month_buttons.has(goals.months())
			and window.month_buttons[goals.months()].button_pressed,
			"runs last the usual Months until the Tavern sets another length")
	_check(window.pick_months(5) and goals.victory_days() == 140 and save.tavern_months() == 5
			and window.month_buttons[5].button_pressed and not window.month_buttons[goals.month_choices()[0]].button_pressed,
			"the Tavern sets every run's length in Months")
	_check(not window.pick_months(7) and goals.months() == 5, "only the lengths on offer")
	save.load_save()
	_check(save.tavern_months() == 5, "the length is kept in the save")
	var kept: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_save_path))
	kept["version"] = 8
	kept["tavern"].erase("months")
	_write_text(_save_path, JSON.stringify(kept))
	save.load_save()
	_check(save.tavern_months() == 0 and goals.victory_days() == usual and save.resources()["gold"] == gold - 500,
			"a version 8 save is carried over with the usual length")
	window.exit_button.pressed.emit()
	_check(screen._tavern == null, "Leave returns to the town")
	screen.queue_free()
	await _frames(1)

	# New Game's Tavern and Blacksmith: the chosen Hero's Town's, once built there.
	save.free_hero("adelaide")
	save.unlock_town("necropolis")
	save.free_hero("sandro")
	_check(load("res://scripts/town_rules.gd").build("necropolis", "blacksmith"), "a Blacksmith is built")
	var lobby: Control = load("res://ui/hero_select.tscn").instantiate()
	root.add_child(lobby)
	await _frames(3)
	lobby.select("adelaide")
	_check(not lobby.tavern_button.disabled and lobby.blacksmith_button.disabled
			and lobby.blacksmith_button.hint.contains("Castle") and lobby.open_blacksmith() == null,
			"Castle has a Tavern but no Blacksmith: Visit Blacksmith is greyed")
	var lobby_tavern: Control = lobby.open_tavern()
	await _frames(1)
	_check(lobby_tavern != null and lobby_tavern.cards.keys() == lobby_tavern.sorted_offers()
			and lobby_tavern.cards.keys().all(func(id: String) -> bool: return id in goals.offers()),
			"Visit Tavern opens the Tavern")
	var mults: Array = lobby_tavern.cards.keys().map(func(id: String) -> float:
		return float(goals.find(id).get("reward_mult", 1.0)))
	var ordered := mults.duplicate()
	ordered.sort()
	_check(mults == ordered, "its goals stand lowest reward first")
	_check_kept_in(lobby_tavern, "the Tavern")
	var lobby_tavern_goals: Array = lobby_tavern.cards.keys()
	lobby_tavern.exit_button.pressed.emit()
	await _frames(1)
	_check(not is_instance_valid(lobby_tavern) and lobby._victory_text.text == goals.text(goals.find(second)),
			"leaving it shows the chosen goal as the Victory Condition")
	save.add_artifact("castle", "centaurs_axe")
	lobby._show_town_buttons()
	var caption := func() -> String:
		var found: Array = lobby.artifacts_button.find_children("*", "Label", true, false)
		return found[0].text if not found.is_empty() else lobby.artifacts_button.text
	_check(String(caption.call()).contains("{NEW}"), "a new artifact marks the Artifacts button (NEW)")
	var looked: Control = lobby.open_artifacts()
	await _frames(1)
	_check_kept_in(looked, "the Artifacts screen")
	# As one forged there.
	save.add_artifact("castle", "blackshard_of_the_dead_knight")
	looked.closed.emit()
	await _frames(1)
	_check(not String(caption.call()).contains("{new}") and not save.has_unseen_artifacts("castle"),
			"seen in the Artifacts screen, it is new no more")
	# Find the Grail is the Artifact hunt in a Town with its Grail building.
	save.set_tavern_goal("find_grail", "instead")
	save.add_building("castle", "grail", {})
	lobby.select("sandro")
	var grail_words: String = goals.text(goals.find("find_grail"))
	_check(lobby._victory_text.text == grail_words, "New Game names the Grail for a Town that hunts it")
	lobby.select("adelaide")
	_check(lobby._victory_text.text == goals.text(goals.for_hunt(goals.find("find_grail"), true))
			and lobby._victory_text.text != grail_words, "and the artifacts for a Town with its Grail building")
	save.remove_building("castle", "grail")
	save.set_tavern_goal(second, "instead")
	_check(lobby.starting_hero() == "adelaide", "without Random Hero the chosen Hero begins")
	var last: String = lobby_tavern_goals.back()
	save.set_tavern_goal(last, "instead")
	lobby_tavern = lobby.open_tavern()
	await _frames(1)
	_check(lobby_tavern.selected == last, "the Tavern opens on the goal chosen before")
	save.set_tavern_goal(second, "instead")
	_check(not "random_button" in lobby_tavern, "the Tavern has no Random Hero: the Hero pick's Random is it")
	lobby_tavern.exit_button.pressed.emit()
	await _frames(1)
	lobby.random_hero = true
	var castle_heroes: Array = lobby._playable_of("castle").map(func(hero: Dictionary) -> String: return hero["id"])
	_check(lobby.random_hero and lobby.starting_hero() in castle_heroes,
			"with Random Hero a Hero of the same Town begins")
	lobby.random_hero = false
	var begun: Array = []
	lobby.begin_requested.connect(func(id: String) -> void: begun.append(id))
	lobby.begin_button.pressed.emit()
	_check(begun == ["adelaide"] and lobby.goal_question == null, "with a goal picked Begin begins at once")
	var picked: Dictionary = save.tavern_goal()
	save.set_tavern_goal("", "instead")
	lobby.begin_button.pressed.emit()
	_check(begun.size() == 1 and lobby.goal_question != null,
			"a Tavern with no goal picked: Begin asks first")
	lobby.goal_question.cancel_button.pressed.emit()
	await _frames(1)
	_check(begun.size() == 1 and lobby.goal_question == null, "Cancel stays in New Game")
	lobby.begin_button.pressed.emit()
	lobby.goal_question.ok_button.pressed.emit()
	await _frames(1)
	_check(begun == ["adelaide", "adelaide"], "OK begins without a goal")
	save.set_tavern_goal(String(picked.get("goal", "")), String(picked.get("mode", "instead")))
	lobby.select("sandro")
	_check(lobby.tavern_button.disabled and lobby.tavern_button.hint.contains("Necropolis")
			and lobby.open_tavern() == null, "Necropolis has no Tavern: Visit Tavern is greyed")
	_check(not lobby.blacksmith_button.disabled, "Necropolis has a Blacksmith: Visit Blacksmith works")
	var shop: Control = lobby.open_blacksmith()
	await _frames(1)
	_check(shop != null and not shop.slots.is_empty(), "Visit Blacksmith opens the war machine shop")
	_check_kept_in(shop, "the Blacksmith")
	# Show in New Game: the war machine is on New Game, bought or undone there.
	var machine_gold: int = save.resources().get("gold", 0)
	save.add_resource("gold", 10000)
	shop.pick("ballista")
	shop.option_spots["in_new_run"].pressed.emit()
	_check(save.war_machine_option("ballista", "in_new_run") and not lobby.machine_spots["ballista"].visible,
			"the tick box is kept; New Game shows it once the shop closes")
	shop.closed.emit()
	await _frames(1)
	var ballista: Control = lobby.machine_spots["ballista"]
	_check(ballista.visible and not lobby._machine_marks["ballista"].built, "New Game shows the Ballista, not bought")
	lobby._press_war_machine("ballista")
	await _frames(1)
	_check(lobby._shop != null and is_instance_valid(lobby._shop) and lobby._shop.picked == "ballista"
			and not "ballista" in save.war_machines(), "pressing it opens the Blacksmith with the Ballista picked")
	lobby._shop.closed.emit()
	await _frames(1)
	lobby.select("adelaide")
	_check(not ballista.visible and save.war_machine_option("ballista", "in_new_run"),
			"a Hero of a Town without a Blacksmith: the row is hidden, the tick box kept")
	lobby.select("sandro")
	var gold_before: int = save.resources().get("gold", 0)
	_check(lobby.toggle_war_machine("ballista") and "ballista" in save.war_machines()
			and lobby._machine_marks["ballista"].built, "pressed, it is bought for the next run, with a tick")
	_check(lobby.toggle_war_machine("ballista") and not "ballista" in save.war_machines()
			and int(save.resources().get("gold", 0)) == gold_before, "pressed again, undone with all its Gold back")
	# Autobuy each run: bought when New Run opens, and only then.
	save.set_war_machine_option("ballista", "autobuy", true)
	_check(not "ballista" in save.war_machines(), "ticking autobuy buys nothing yet")
	var again: Control = load("res://ui/hero_select.tscn").instantiate()
	root.add_child(again)
	await _frames(1)
	_check("ballista" in save.war_machines() and int(save.resources().get("gold", 0)) == gold_before - 2500,
			"opening New Run buys it for the next run")
	again.queue_free()
	await _frames(1)
	_check(lobby.toggle_war_machine("ballista") and not "ballista" in save.war_machines(), "and it can be undone")
	var colour: int = _node("Settings").player_color
	lobby._autobought = true
	lobby.next_player_color()
	await _frames(1)
	_check(not "ballista" in save.war_machines(), "a new colour doesn't buy it again")
	_node("Settings").player_color = colour
	save.set_war_machine_option("ballista", "autobuy", false)
	save.set_war_machine_option("ballista", "in_new_run", false)
	save.add_resource("gold", machine_gold - int(save.resources().get("gold", 0)))
	shop = lobby.open_blacksmith()
	await _frames(1)
	var escape := InputEventAction.new()
	escape.action = "ui_cancel"
	escape.pressed = true
	lobby._unhandled_input(escape)
	await _frames(1)
	_check(not is_instance_valid(shop) and lobby.is_inside_tree(), "Escape closes the shop, not New Game")
	lobby.queue_free()
	await _frames(1)

	# In a run, in place of surviving: met is a Victory with the reward.
	var ended: Array = []
	var on_end := func(result: String, stats: Dictionary) -> void: ended.append([result, stats])
	_node("Events").run_ended.connect(on_end)
	save.set_tavern_goal("hero_level", "instead")
	var run: Node2D = load("res://scenes/run.tscn").instantiate()
	root.add_child(run)
	run.start("sandro")
	run.set_spawning(false)
	await _frames(2)
	_check(run.victory_goal.is_active() and run.victory_goal.replaces_survival(), "the run plays the Tavern's goal")
	run.resources.add_bonus("gold", 1000)
	var asked: int = run.victory_goal.count()
	run.victory_goal.check({"level": asked - 1})
	_check(not run.victory_goal.is_met and run.victory_goal.progress == asked - 1, "the goal follows the Hero's level")
	run.victory_goal.check({"level": asked})
	await _frames(3)
	var stats: Dictionary = ended[0][1] if not ended.is_empty() else {}
	var gathered: int = stats["resources"]["gold"] - stats["goal"]["gold"] if not stats.is_empty() else 0
	_check(stats.get("days") == _node("Calendar").day, "the run lasted the Day the goal was met on")
	_check(ended.size() == 1 and ended[0][0] == "victory" and stats["goal"]["met"] and gathered >= 1000
			and stats["goal"]["gold"] == roundi(gathered * (1.05 - 1.0)),
			"meeting it is a Victory at once, with x1.05 Gold: " + str(stats.get("goal")))
	_check(save.high_scores()[0].get("goal") == "Seasoned Hero" and save.high_scores()[0]["score"] == roundi(int(stats["days"]) * 1.05),
			"the high score names the goal and counts the Days played, times its reward")
	_check(goals.chosen().is_empty(), "the goal is used up by the run")
	run.queue_free()
	await _frames(2)

	# Not met by the last Day: Defeat.
	ended.clear()
	save.set_tavern_goal("defeat_creatures", "instead")
	run = load("res://scenes/run.tscn").instantiate()
	root.add_child(run)
	run.start("sandro")
	run.set_spawning(false)
	await _frames(2)
	run.victory_goal.on_creature_died(5, [], false)
	_check(run.victory_goal.progress == 1, "a creature defeated counts")
	_node("Calendar").skip_to(85)
	await _frames(3)
	_check(ended.size() == 1 and ended[0][0] == "defeat" and not ended[0][1]["goal"]["met"],
			"the last Day without the goal met is a Defeat")
	_check(ended[0][1]["days"] == 84, "after 84 Days, not 85")
	run.queue_free()
	await _frames(2)

	# As well as surviving: met only pays.
	ended.clear()
	save.set_tavern_goal("defeat_high_level", "also")
	run = load("res://scenes/run.tscn").instantiate()
	root.add_child(run)
	run.start("sandro")
	run.set_spawning(false)
	await _frames(2)
	run.victory_goal.on_creature_died(4, [], false)
	_check(run.victory_goal.progress == 0, "a creature below level 5 doesn't count for Giant Killer")
	_node("DebugConsole").execute("goal met")
	await _frames(3)
	_check(ended.is_empty() and run.victory_goal.is_met, "met as well as surviving doesn't end the run")
	_node("Calendar").skip_to(85)
	await _frames(3)
	_check(ended.size() == 1 and ended[0][0] == "victory" and ended[0][1]["goal"]["mult"] == 1.1,
			"surviving then wins with the goal's reward")
	run.queue_free()
	await _frames(2)

	# A goal the map can't offer is dropped.
	save.set_tavern_goal("free_prison", "instead")
	run = load("res://scenes/run.tscn").instantiate()
	root.add_child(run)
	run.start("sandro")
	run.set_spawning(false)
	await _frames(2)
	var has_prison: bool = run.map_objects.sites.any(func(site: Node) -> bool:
		return site.entry["effect"]["type"] == "free_hero")
	_check(run.victory_goal.is_active() == has_prison and (has_prison or run.victory_goal.dropped == "Prison Break"),
			"a goal is dropped only when the map has nothing to meet it with")
	_node("Events").run_ended.disconnect(on_end)
	run.queue_free()
	await _frames(2)
	_remove_save()
	save.load_save()


func _test_market() -> void:
	var save := _node("SaveData")
	var rules: Script = load("res://scripts/town_rules.gd")
	var market: Script = load("res://scripts/market_rules.gd")
	_remove_save()
	save.load_save()
	_check(market.offer("wood", "gold") == Vector2i(1, 25) and market.offer("gold", "sulfur") == Vector2i(5000, 1)
			and market.offer("wood", "ore") == Vector2i(10, 1) and market.offer("gems", "wood") == Vector2i(5, 1)
			and market.offer("ore", "crystal") == Vector2i(20, 1) and market.offer("gold", "gold") == Vector2i.ZERO,
			"the Marketplace has HoMM3's rates for one Marketplace")
	_check(market.rate_text("wood", "gold") == "25" and market.rate_text("wood", "ore") == "1/10",
			"rates are written as the game writes them")
	for resource: String in ["wood", "gold"]:
		save.add_resource(resource, 20000)
	_check(not market.opens_market("castle", "marketplace") and rules.build("castle", "marketplace")
			and market.opens_market("castle", "marketplace"), "a built Marketplace opens the trade window")
	_check(market.opens_market("necropolis", "marketplace") and rules.status("necropolis", "marketplace") == "built"
			and not rules.build("necropolis", "marketplace") and save.resources()["gold"] == 19500,
			"a Marketplace bought in one Town stands in every Town, paid for once")
	# A Town added later has it too.
	var real: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(rules.PATH))
	var later: Dictionary = real["towns"][1].duplicate(true)
	later["id"] = "rampart"
	real["towns"].append(later)
	var copy := _folder + "market_buildings.json"
	_write_text(copy, JSON.stringify(real))
	rules.path = copy
	_check(rules.is_built("rampart", "marketplace"), "a Town added later has the Marketplace too")
	rules.path = rules.PATH
	DirAccess.remove_absolute(copy)

	_node("SaveData")._last_town = ""
	var screen: Control = load("res://ui/towns.tscn").instantiate()
	root.add_child(screen)
	await _frames(2)
	screen.open_market()
	await _frames(1)
	var window: Control = screen._market
	_check(window != null and window.trade_button.disabled, "nothing to trade before a pick")
	window.pick_give("gold")
	window.pick_get("sulfur")
	var gold: int = save.resources()["gold"]
	_check(window.slider.max_value == gold / 5000 and "1 Sulfur for 5000 Gold" in window.trader_text,
			"picking both shows the offer and how many lots can be paid")
	window.max_button.pressed.emit()
	_check(window.make_trade() and save.resources()["gold"] == gold % 5000
			and save.resources()["sulfur"] == gold / 5000, "Max trades all the Gold the rate allows")
	_check(not window.make_trade(), "nothing more can be traded")
	window.exit_button.pressed.emit()
	_check(screen._market == null, "OK returns to the town")

	# The Blacksmith: four war machines, bought for the next run only.
	var machines: Script = load("res://scripts/war_machines.gd")
	save.add_resource("gold", 3000)
	_check(machines.opens_shop("castle", "blacksmith") == rules.is_built("castle", "blacksmith"),
			"only a built Blacksmith opens the shop")
	if not rules.is_built("castle", "blacksmith"):
		save.add_resource("wood", 5)
		save.add_resource("gold", 1000)
		rules.build("castle", "blacksmith")
	_check(machines.opens_shop("castle", "blacksmith"), "a built Blacksmith opens the shop")
	screen.open_blacksmith()
	await _frames(1)
	var smith: Control = screen._blacksmith
	_check(smith != null and smith.slots.keys() == ["first_aid_tent", "ammo_cart", "ballista", "catapult"],
			"the Blacksmith sells the First Aid Tent, Ammo Cart, Ballista and Catapult, in that order")
	smith.pick("ballista")
	gold = save.resources()["gold"]
	_check(smith.buy() and save.resources()["gold"] == gold - 2500 and save.war_machines() == ["ballista"]
			and "bought" in smith.state_text, "a Ballista costs 2500 Gold, the game's price")
	_check(not smith.buy() and smith.buy_button.disabled, "one of each")
	smith.pick("first_aid_tent")
	_check(smith.buy() and save.war_machines() == ["ballista", "first_aid_tent"], "a First Aid Tent too")
	save.load_save()
	_check(save.war_machines() == ["ballista", "first_aid_tent"], "bought war machines are saved")
	_check(save.take_war_machines() == ["ballista", "first_aid_tent"] and save.war_machines().is_empty(),
			"a run takes them, and they are gone for the one after")
	smith.close_button.pressed.emit()
	_check(screen._blacksmith == null, "Close returns to the town")
	screen.queue_free()
	await _frames(1)
	_remove_save()
	save.load_save()


func _test_towns() -> void:
	var save := _node("SaveData")
	var rules: Script = load("res://scripts/town_rules.gd")
	var town := "necropolis"
	_remove_save()
	_write_text(_save_path, JSON.stringify({"version": 1, "settings": {},
			"high_scores": [{"hero": "sandro", "days": 9, "creatures_defeated": 40, "seed": 1}]}))
	save.load_save()
	_check(save.high_scores().is_empty() and FileAccess.file_exists(_save_path + ".reset.bak"),
			"a save from an older version is backed up and started afresh")
	for id: String in ["necropolis", "castle", "tower"]:
		save.unlock_town(id)
	_check(rules.creatures(town) == ["skeleton"], "a new town gives its tier 1 creature")
	_check(rules.status(town, "dwelling_2") == "unaffordable" and rules.status(town, "dwelling_5") == "locked"
			and not rules.build(town, "dwelling_2"), "nothing is built without resources or requirements")

	_node("SaveData")._last_town = ""
	var screen: Control = load("res://ui/towns.tscn").instantiate()
	root.add_child(screen)
	await _frames(2)
	# A label sized before it is in a window must not keep Godot's own font's
	# taller line, or its text sits low in its box.
	var placed := Label.new()
	placed.theme_type_variation = &"HommOutlinedLabel"
	screen.add_child(placed)
	placed.size = Vector2(10, 1)
	var loose := Label.new()
	loose.theme_type_variation = &"HommOutlinedLabel"
	loose.size = placed.size
	screen.add_child(loose)
	_check(loose.size == placed.size and screen._panel.find_children("*", "Label", true, false).all(
			func(label: Label) -> bool: return label.size.y >= label.get_minimum_size().y),
			"a label sized outside a window measures with the game's font")
	loose.queue_free()
	placed.queue_free()
	var growth: Script = load("res://scripts/allies/ally_growth.gd")
	var texts: Array = screen._panel.find_children("*", "Label", true, false).map(
			func(label: Label) -> String: return label.text)
	_check(str(roundi(rules.standing_total(town, "gold_per_day"))) in texts
			and "+" + growth.text(growth.weekly(town, 1)) in texts,
			"the panel shows the Town's gold a Day and its built dwelling's growth")
	var dialog: Control = screen.show_building("dwelling_2")
	_check(dialog.ok_button.disabled and "Not enough" in dialog.state_text, "what can't be afforded can't be bought")
	dialog.cancel_button.pressed.emit()
	for resource: String in rules.RESOURCES:
		save.add_resource(resource, 90000)
	screen.open_hall()
	await _frames(1)
	var card: Callable = func(id: String) -> Node:
		return screen._hall.cards.filter(func(c: Node) -> bool: return c.building_id == id)[0]
	var labels_of: Callable = func(node: Node) -> Array:
		return node.get_children().filter(func(n: Node) -> bool: return n is Label).map(
				func(n: Label) -> String: return n.text)
	_check("Village Hall" in labels_of.call(screen._hall), "the Town Hall is named after the hall standing")
	_check(screen._hall.cards.size() == 18 and card.call("shipyard").status == "unused"
			and card.call("town_hall").status == "locked" and card.call("citadel").status == "available"
			and card.call("dwelling_5").status == "locked" and root.gui_get_focus_owner() == card.call("town_hall"),
			"the Town Hall lists every building and its state, a built one's box showing its upgrade")
	card.call("shipyard").pressed.emit()
	_check(screen._stage.get_children().filter(func(n: Node) -> bool: return n.get("ok_button") != null).is_empty(),
			"a building with no use opens nothing")
	card.call("dwelling_2").pressed.emit()
	var window: Control = screen._stage.get_child(screen._stage.get_child_count() - 1)
	window.ok_button.pressed.emit()
	await _frames(2)
	save.load_save()
	_check(rules.is_built(town, "dwelling_2") and save.resources()["gold"] == 89000 and screen._hall == null,
			"a bought dwelling is paid for, survives a restart and closes the Town Hall")
	screen.open_hall()
	await _frames(1)
	_check(card.call("dwelling_2_upgraded") != null, "a built dwelling's box offers its upgrade")
	screen.close_hall()
	var beside: String = screen.army_spots.keys()[0]
	screen.army_spots[beside].pressed.emit()
	await _frames(1)
	_check(screen.card_window != null and screen._fort == null, "a creature beside the Hero opens its own window: " + beside)
	if screen.card_window != null:
		screen.card_window.queue_free()
	await _frames(2)
	screen.open_fort()
	await _frames(1)
	_check(screen._fort.boxes.size() == 7 and "Fort" in labels_of.call(screen._fort),
			"the Fort shows every level's creature, under the keep's name")
	var dwellings: Array = rules.dwellings(town)
	_check(dwellings[1]["built"] and not dwellings[2]["built"] and dwellings[1]["creature"] == "walking_dead",
			"and which are built")
	screen.close_fort()
	var asked: Array[String] = ["-"]
	screen.run_requested.connect(func(id: String) -> void: asked[0] = id)
	save.free_hero("sandro")
	screen._run_button.pressed.emit()
	_check(screen.run_hero() != "" and asked[0] == screen.run_hero(), "RUN asks for a run with the Town's Hero")
	var closed := [false]
	screen.closed.connect(func() -> void: closed[0] = true)
	var cancel := InputEventAction.new()
	cancel.action = "ui_cancel"
	cancel.pressed = true
	screen._unhandled_input(cancel)
	_check(closed[0], "Esc leaves the town")
	screen.queue_free()

	_check(growth.weekly(town, 1) == 1.0 and rules.build(town, "unearthed_graves")
			and growth.weekly(town, 1) == 2.0 and growth.weekly(town, 2) == growth.per_keep_level(2),
			"the Fort gives each tier its growth, and a horde adds to its own")
	var drawn: Array = rules.standing(town).filter(func(e: Dictionary) -> bool:
		return e.get("drawn_with", "") == "unearthed_graves")
	_check(drawn.size() == 1 and drawn[0]["id"] == "dwelling_1" and drawn[0]["art"] == "unearthed_graves",
			"a horde is drawn in place of its dwelling")
	rules.build(town, "dwelling_2_upgraded")
	_check(rules.newest_built(town, "dwelling_2") == "dwelling_2_upgraded" and rules.newest_built(town, "fort") == "fort"
			and rules.newest_built(town, "dwelling_3") == "", "the newest building of an upgrade line")
	var run: Node2D = load("res://scenes/run.tscn").instantiate()
	root.add_child(run)
	run.start("sandro")
	run.set_spawning(false)
	var ids: Array = run.allies.all().map(func(a: Node) -> String: return a.creature_id)
	_check(ids == ["skeleton", "zombie"], "a run starts with what has been built: " + str(ids))
	run.queue_free()
	await _frames(1)

	# Halls give gold each Day, the Mage Guild gives its own Town's Hero mana,
	# and the difficulty changes both.
	var settings := _node("Settings")
	var difficulty: String = settings.difficulty
	_check(rules.gold_per_day(town) == 5 and rules.gold_per_day("castle") == 5,
			"a Town's Village Hall gives its own Hero gold each Day")
	for id: String in ["tavern", "town_hall", "mage_guild", "mage_guild_2"]:
		rules.build(town, id)
	_check(rules.gold_per_day(town) == 10 and rules.gold_per_day("castle") == 5
			and rules.standing_total(town, "mana_regen") == 2.0,
			"an upgrade's income takes the place of what it upgrades, in its own Town only")
	for id: String in ["easy", "impossible"]:
		settings.difficulty = id
		run = load("res://scenes/run.tscn").instantiate()
		root.add_child(run)
		run.start("sandro")
		run.set_spawning(false)
		var hero: Node2D = run.hero
		var plain: float = hero.stats.get_stat("mana_regen")
		hero.stats.remove_modifiers("mage_guild")
		var without_guild: float = hero.stats.get_stat("mana_regen")
		var gold: int = save.resources()["gold"]
		_node("Calendar").skip_to(2)
		var multiplier: float = settings.difficulty_multipliers()["gold_mult"]
		_check(save.resources()["gold"] - gold == roundi(10 * multiplier),
				id + ": only the Hero's own Town's hall pays, changed by the difficulty")
		_check(id == "impossible" or plain > without_guild, id + ": the Mage Guild adds mana")
		run.queue_free()
		await _frames(1)
	settings.difficulty = difficulty
	await _frames(1)
	await _test_grail_building(save, rules, town)
	_remove_save()
	save.load_save()


# The Grail building: never in the Town Hall, and unbuildable until the Town
# holds a Grail. Entering the Town then asks to build it, as in HoMM3: No keeps
# the Grail, Yes builds it free, using the Grail up; it pays gold each Day and
# adds half the growth.
func _test_grail_building(save: Node, rules: Script, town: String) -> void:
	var growth: Script = load("res://scripts/allies/ally_growth.gd")
	var in_hall := func() -> bool:
		return rules.hall_slots(town).any(func(slot: Dictionary) -> bool: return slot["id"] == "grail")
	_check(rules.status(town, "grail") == "locked" and not rules.build(town, "grail"),
			"the Grail building can't be built without a Grail")
	_check(_node("DebugConsole").execute("give_grail " + town).contains("holds a Grail") and save.holds_grail(town)
			and rules.status(town, "grail") == "available" and not in_hall.call(),
			"a Grail held makes it free to build, and it stays out of the Town Hall")
	_node("SaveData")._last_town = ""
	var screen: Control = load("res://ui/towns.tscn").instantiate()
	root.add_child(screen)
	await _frames(2)
	_check(screen.grail_question != null, "entering a Town holding a Grail asks to build it")
	screen.grail_question.cancel_button.pressed.emit()
	await _frames(1)
	_check(screen.grail_question == null and save.holds_grail(town), "No keeps the Grail")
	screen.queue_free()
	await _frames(1)
	var gold: int = rules.gold_per_day(town)
	var before: float = growth.weekly(town, 1)
	_node("SaveData")._last_town = ""
	screen = load("res://ui/towns.tscn").instantiate()
	root.add_child(screen)
	await _frames(2)
	_check(screen.grail_question != null, "the Town asks again next time")
	screen.grail_question.ok_button.pressed.emit()
	await _frames(1)
	_check(rules.is_built(town, "grail") and not save.holds_grail(town) and not in_hall.call(),
			"Yes builds it and uses up the Grail")
	_check(rules.gold_per_day(town) == gold + 50 and is_equal_approx(growth.weekly(town, 1), before * 1.5),
			"it pays 50 Gold a Day and adds half the weekly growth")
	_check(rules.standing(town).any(func(entry: Dictionary) -> bool: return entry["id"] == "grail"),
			"it stands in the Town picture")
	await _test_ultimate_scrolls(screen, save, rules, town)
	screen.queue_free()
	await _frames(1)
	await _test_grails_crumble(save, rules, town)


# Ultimate (docs/ULTIMATE-PLAN.md): the first Grail building built unlocks the
# note, whose scroll floats over the building until it is picked and read; every
# Grail building's window keeps the scrolls so far.
func _test_ultimate_scrolls(screen: Control, _save: Node, _rules: Script, _town: String) -> void:
	var ultimate: Script = load("res://scripts/ultimate.gd")
	_check(ultimate.grail_buildings() == 1 and ultimate.is_unlocked("note")
			and _node("DebugConsole").execute("ultimate").contains("note: at 1, unlocked"),
			"one Grail building unlocks Ultimate's note")
	_check(screen.floating_scroll != null and screen.scroll_reader == null,
			"a scroll floats over the Grail building just built")
	var rest: Vector2 = screen.floating_scroll.position
	var moved := false
	for i in 40:
		await _frames(1)
		moved = moved or screen.floating_scroll.position != rest
	_check(moved, "the scroll rises and falls")
	screen.floating_scroll.pressed.emit()
	await _frames(1)
	_check(screen.floating_scroll != null and screen.scroll_reader != null
			and screen.scroll_reader.scrolls.size() == 1,
			"picking it opens the scroll to read, and it stays by the Grail building")
	var words: Label = screen.scroll_reader.scrolls[0].get_child(1)
	_check(words.text.replace("\n", " ") == "BUILD MORE GRAILS", "the first scroll says to build more Grails")
	screen.scroll_reader.close()
	await _frames(1)
	_check(screen.scroll_reader == null, "closing it returns to the Town")
	var window: Control = screen.show_building("grail")
	await _frames(1)
	var logs := window.get_children().filter(func(child: Node) -> bool: return child.get_script() == load("res://ui/ultimate_scrolls.gd"))
	_check(logs.size() == 1 and logs[0].scrolls.size() == 1,
			"the Grail building's window keeps the scrolls so far")
	window.cancel_button.pressed.emit()
	await _frames(1)
	# It is there again the next time the Town is shown.
	var again: Control = load("res://ui/towns.tscn").instantiate()
	root.add_child(again)
	await _frames(2)
	again.select_town(_town)
	await _frames(1)
	_check(_save.grail_scroll_town() == _town and again.floating_scroll != null,
			"the scroll floats by that Grail building on later visits too, until another Town builds one")
	again.queue_free()
	await _frames(1)


# A save from before Ultimate has its Grail buildings unbuilt; the Town screen
# says so once. Here the debug command does what carrying such a save over does.
func _test_grails_crumble(save: Node, rules: Script, town: String) -> void:
	_check(_node("DebugConsole").execute("crumble_grails").contains("unbuilt")
			and not rules.is_built(town, "grail") and save.grails_crumbled(),
			"crumble_grails unbuilds the Grail buildings and leaves the player to be told")
	_node("SaveData")._last_town = ""
	var screen: Control = load("res://ui/towns.tscn").instantiate()
	root.add_child(screen)
	await _frames(2)
	_check(screen.crumbled_notice != null and screen.floating_scroll == null,
			"the Town screen says that the Grail buildings have crumbled")
	screen.crumbled_notice.ok_button.pressed.emit()
	await _frames(2)
	_check(screen.crumbled_notice == null and not save.grails_crumbled(), "it says so only once")
	screen.queue_free()
	await _frames(1)
	# The Grail building stands again for what follows.
	save.add_grail(town)
	rules.build(town, "grail")


# Inferno, Dungeon, Stronghold, Fortress and Conflux have no Heroes or castle
# yet, so only the console's unlock_town shows them. Each: its first creature,
# the Town Hall's boxes, a building with no use here and a requirement.
func _test_more_towns() -> void:
	var save := _node("SaveData")
	var rules: Script = load("res://scripts/town_rules.gd")
	var towns := {
		"inferno": ["imp", 18, "castle_gate", "dwelling_6", ["mage_guild", "dwelling_4"]],
		"dungeon": ["troglodyte", 18, "mana_vortex", "dwelling_7", ["mage_guild_2", "dwelling_5", "dwelling_6"]],
		"stronghold": ["goblin", 18, "ballista_yard", "dwelling_2_upgraded", ["dwelling_2", "dwelling_1_upgraded"]],
		"fortress": ["gnoll", 17, "glyphs_of_fear", "dwelling_5_upgraded", ["dwelling_5", "resource_silo"]],
		"conflux": ["pixie", 17, "magic_university", "dwelling_2", ["mage_guild"]],
	}
	_remove_save()
	save.load_save()
	_node("SaveData")._last_town = ""
	var screen: Control = load("res://ui/towns.tscn").instantiate()
	root.add_child(screen)
	await _frames(2)
	_check(towns.keys().all(func(id: String) -> bool: return id in rules.town_ids() and not id in screen.open_ids()),
			"the Towns that can't be won yet are not shown")
	screen.queue_free()
	await _frames(1)
	for id: String in towns:
		save.unlock_town(id)
	_check(towns.keys().all(func(id: String) -> bool: return rules.gold_per_day(id) == 5),
			"each Village Hall gives 5 Gold a Day, 1/100 of HoMM3's 500")
	_node("SaveData")._last_town = ""
	screen = load("res://ui/towns.tscn").instantiate()
	root.add_child(screen)
	await _frames(2)
	for id: String in towns:
		var expected: Array = towns[id]
		screen.select_town(id)
		await _frames(2)
		screen.open_hall()
		await _frames(1)
		var unused: Array = screen._hall.cards.filter(func(card: Node) -> bool: return card.building_id == expected[2])
		_check(screen._town_id == id and rules.creatures(id) == [expected[0]] and screen._hall.cards.size() == expected[1]
				and unused.size() == 1 and unused[0].status == "unused" and rules.building(id, expected[2]).is_empty()
				and rules.missing_requirements(id, expected[3]) == expected[4],
				"%s has its Town Hall, first creature, a greyed building and requirements" % id.capitalize())
		screen.close_hall()
	screen.queue_free()
	await _frames(1)

	# Scenery that comes with a hall: Conflux's houses, Necropolis's graves.
	var shown: Callable = func(town: String, id: String) -> bool:
		return rules.standing(town).any(func(entry: Dictionary) -> bool: return entry["id"] == id)
	_check(shown.call("conflux", "paths") and not shown.call("conflux", "town_hall_houses")
			and shown.call("necropolis", "graves") and not shown.call("necropolis", "town_hall_graves"),
			"scenery that comes with a hall waits for it; the rest is always there")
	for resource: String in rules.RESOURCES:
		save.add_resource(resource, 100000)
	for id: String in ["tavern", "town_hall", "mage_guild", "marketplace", "blacksmith", "city_hall"]:
		rules.build("conflux", id)
	_check(shown.call("conflux", "town_hall_houses") and shown.call("conflux", "city_hall_houses")
			and not shown.call("conflux", "capitol_houses"), "it stays when the hall is upgraded")
	_remove_save()
	save.load_save()
