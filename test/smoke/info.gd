# gdlint: disable=duplicated-load
extends "res://test/smoke/smoke_group.gd"
## Smoke checks: right-click information.


func _test_info() -> void:
	var save := _node("SaveData")
	_remove_save()
	save.load_save()
	var screen: Control = load("res://ui/towns.tscn").instantiate()
	root.add_child(screen)
	await _frames(2)
	screen.open_hall()
	await _frames(2)
	await _info(true)
	_check(_popups().size() == 1 and not paused, "holding info on a building tells about it")
	await _info(false)
	_check(_popups().is_empty() and screen._hall != null, "and letting go closes it, nothing else")
	screen.close_hall()
	screen._resource_spots[6].grab_focus()
	await _info(true)
	_check(_popups().size() == 1, "a resource tells about itself")
	await _info(false)
	screen.queue_free()
	await _frames(1)

	var skills: Control = load("res://ui/skill_browser.gd").new()
	root.add_child(skills)
	await _frames(2)
	await _right_click(skills.skill_spots.values()[1])
	_check(_popups().size() == 1, "right-click on a skill in the browser tells about it")
	await _info(false)
	await _right_click(skills._icons[2])
	_check(_popups().size() == 1, "and so does each of its levels")
	await _info(false)
	_check(_popups().is_empty(), "letting go closes it")
	var spells: Control = load("res://ui/spell_browser.gd").new()
	root.add_child(spells)
	await _frames(1)
	for list: Control in [skills, spells]:
		list.odds_button.grab_focus()
		list.odds_button.pressed.emit()
		await _frames(1)
		var odds: Control = list.get_child(-1)
		_check(odds.get("table") == ("skills" if list == skills else "spells") and not odds.framed().has_area(),
				"the list of %s opens its odds, with no Town framed" % odds.get("table"))
		odds.close_button.pressed.emit()
		await _frames(1)
		_check(list.is_inside_tree() and list.odds_button.has_focus(), "and closing them returns to the list")
	spells.queue_free()
	skills.queue_free()
	await _frames(1)
	var Cards: Script = load("res://ui/info_cards.gd")
	var Spells: Script = load("res://scripts/spells/spell_data.gd")
	var arrow: Control = Cards.spell("magic_arrow", 2)
	var words := "\n".join(arrow.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text))
	_check(words.contains(Spells.level_texts(Spells.find("magic_arrow"))[1])
			and not words.contains(Spells.find("magic_arrow")["description"]),
			"a spell's card says what it does at its level, not its one-line description")
	arrow.free()

	var run: Node2D = load("res://scenes/run.tscn").instantiate()
	root.add_child(run)
	run.start("sandro")
	run.set_spawning(false)
	await _frames(2)
	await _right_click(run._hud.spell_row.get_child(0))
	_check(_popups().size() == 1 and paused, "right-click on a spell tells about it and waits")
	await _info(false)
	_check(_popups().is_empty() and not paused, "letting go resumes the run")
	await _right_click(run._hud._army[0])
	var shown: Array = _popups()[0].find_children("*", "Control", true, false).filter(
			func(c: Node) -> bool: return c.get("values") != null) if _popups().size() == 1 else []
	_check(shown.size() == 1 and shown[0].values["Attack"] == "5 (6)" and shown[0].values["Damage"] == "1 - 3",
			"an army slot shows the creature, with the Hero's Attack added")
	await _info(false)
	run.allies.all()[0].add_buff("smoke_bless", {"max_damage": 1.0, "attack": 2.0}, 60.0)
	await _right_click(run._hud._army[0])
	shown = _popups()[0].find_children("*", "Control", true, false).filter(
			func(c: Node) -> bool: return c.get("values") != null) if _popups().size() == 1 else []
	_check(shown.size() == 1 and shown[0].values["Attack"] == "5 (8)" and shown[0].values["Damage"] == "1-3 (3)",
			"an army slot shows what the stack fights with now: spells on it too")
	await _info(false)
	run.allies.all()[0].remove_buff("smoke_bless")
	var window: Control = load("res://ui/creature_window.gd").new("necropolis", "lich")
	root.add_child(window)
	await _frames(1)
	_check(window.card.values.has("Shots") and window.card.values["Attack"] == "13"
			and root.gui_get_focus_owner() == window.ok_button, "a creature's window, with no Hero to add to it")
	window.ok_button.pressed.emit()
	await _frames(1)
	_check(not is_instance_valid(window), "OK closes it")
	await _right_click(run._hud.spell_row.get_child(5))
	_check(_popups().is_empty() and not paused, "an empty box says nothing")

	await _action("hero_screen")
	var hero_screen: Control = run._hero_screen
	_check(paused and hero_screen != null and hero_screen.primary_spots.size() == 4
			and hero_screen.skill_spots.size() == 2
			and hero_screen.army_spots.size() == run.allies.all().size(), "the Hero screen shows what is owned")
	var screen_words: Array = hero_screen.find_children("*", "Label", true, false).map(
			func(label: Label) -> String: return label.text)
	_check(screen_words.has("Hit Points") and screen_words.has(str(run.allies.all()[0].count())),
			"with the Hit Points and each stack's count")
	hero_screen.skill_spots[0].grab_focus()
	await _info(true)
	_check(_popups().size() == 1, "its boxes tell about themselves")
	await _info(false)
	var stack: String = run.allies.all()[0].creature_id
	var popup: Control = hero_screen._army_card(stack)
	var opened: Control = hero_screen.open_creature(stack)
	_check(opened.card.values == popup.values and opened.card.description == popup.description
			and popup.values.has("Morale"), "a click shows the same numbers as the right-click card")
	popup.free()
	opened.close()
	await _frames(1)
	hero_screen.army_spots[0].pressed.emit()
	await _frames(2)
	await _action("ui_cancel")
	_check(run._hero_screen != null and hero_screen.find_children("*", "Control", true, false).all(
			func(c: Node) -> bool: return c.get("ok_button") == null),
			"an army slot opens the creature's window, and Escape closes only that")
	await _action("ui_cancel")
	_check(not paused and run._hero_screen == null, "then the Hero screen, and the run goes on")
	await _action("spell_book")
	var book: Control = run._spell_book
	_check(paused and book != null and book.spell_spots.size() == 1, "the spell book shows the known spells")
	if book != null and book.spell_spots.size() == 1:
		var BookSpells: Script = load("res://scripts/spells/spell_data.gd")
		var known: String = run.hero.spellbook.ids()[0]
		var line: String = BookSpells.level_texts(BookSpells.find(known))[run.hero.spellbook.get_spell(known).level - 1]
		_check(book.spell_spots[0].hint.ends_with(line), "a spell's hint says what it does at the Hero's level")
	book.select("fire")
	_check(book.spell_spots.is_empty(), "a bookmark shows one school's")
	book.select("all")
	_check(book.spell_spots[0].has_focus(), "the first spell takes the keyboard when the pages change")
	await _action("ui_cancel")
	_check(not paused and run._spell_book == null, "closing it resumes the run")
	run.open_hero_screen()
	run._hero_screen.book_button.pressed.emit()
	await _frames(2)
	await _action("ui_cancel")
	_check(run._hero_screen != null and paused, "from the Hero screen, Escape closes only the book")
	await _action("ui_cancel")
	run.open_system_options()
	run.open_hero_screen()
	_check(run._hero_screen == null, "not over another window")
	run.queue_free()
	await _frames(1)
