extends "res://test/smoke/smoke_group.gd"
## Smoke checks: what a run brings home: the income of its Days and Weeks, a Month
## boss's artifact, what a Victory unlocks, the Grail and the score. Each plays a
## run to its real end, and what is expected comes from data/ and its texts.

## The last Day of the usual run (balance.json victory_days).
var _last_day := int(JsonFile.load_field("res://data/balance.json", "victory_days"))
## balance.json's difficulties.
var _difficulties: Dictionary = JsonFile.load_field("res://data/balance.json", "difficulties")


## The game's main scene without what it does at start, which claims the player's
## save folder and may import.
class QuietMain:
	extends "res://scripts/main.gd"

	func _ready() -> void:
		add_child(_importer)
		add_child(_installer)


# A save as new as _remove_save makes it, on Normal.
func _fresh_save() -> void:
	_remove_save()
	_node("SaveData").load_save()
	_node("Settings").difficulty = "normal"
	_node("Settings").impossible_plus = 0


# A run with nothing in it but the Hero, whom nothing hurts, and no pile but the
# test's own. No level-up, chest or place may open its window, which would pause it.
func _start(hero_id: String) -> Node2D:
	var run: Node2D = load("res://scenes/run.tscn").instantiate()
	root.add_child(run)
	run.start(hero_id)
	run.set_spawning(false)
	for part: Node in [run.resources, run.experience, run.chests, run.map_objects]:
		part.set_process(false)
	run.hero.invulnerable = true
	return run


func _leave(run: Node2D) -> void:
	run.queue_free()
	await _frames(2)


# The save as it is on disk, which is what the next start of the game reads.
func _saved() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(_save_path))


# A field of a building as the game reads it (buildings.json, Gold scaled once).
func _building(town: String, id: String, field: String) -> Variant:
	return TownRules.building(town, id)[field]


# Each Day the Hero's Town's hall, Estates and Gold artifacts pay, each Week the
# Resource Silo, artifacts and a resource specialty. Only the Gold the Hero finds or
# earns goes by the difficulty (gold_mult); what an artifact's card names is exact.
func _test_income() -> void:
	_fresh_save()
	var save := _node("SaveData")
	_node("Settings").difficulty = "hard"
	save.add_building("tower", "town_hall", {})
	save.add_building("tower", "resource_silo", {})
	# Another Town's hall, which pays nothing.
	save.add_building("castle", "capitol", {})
	var worn := ["endless_purse_of_gold", "inexhaustible_cart_of_ore", "eversmoking_ring_of_sulfur"]
	for id: String in worn:
		save.add_artifact("tower", id)
	save.set_artifact_preset("tower", save.chosen_artifact_preset("tower"), worn)
	# Rissa: +1 Mercury each Week.
	var run := _start("rissa")
	run.hero.skills.acquire("estates")
	_check(save.resources().is_empty() and run.resources.collected.is_empty(), "nothing is paid as the first Day begins")
	var estates := float(SkillManager.find("estates")["levels"][0][0]["value"])
	var hall := float(_building("tower", "town_hall", "gold_per_day"))
	var purse := int(ArtifactManager.find("endless_purse_of_gold")["income_per_day"]["gold"])
	var daily := roundi((hall + estates) * float(_difficulties["hard"]["gold_mult"])) + purse
	_node("Calendar").skip_to(2)
	_check(run.resources.collected == {"gold": daily},
			"a Day pays the hall, Estates and the Purse, %d Gold: %s" % [daily, run.resources.collected])
	_node("Calendar").skip_to(8)
	var week := {"gold": daily * 7, "gems": int(_building("tower", "resource_silo", "income_per_week")["gems"]),
			"ore": 1, "sulfur": 1, "mercury": 1}
	_check(run.resources.collected == week, "a Week adds the Silo, the artifacts and the specialty, %s: %s"
			% [week, run.resources.collected])
	_check(save.resources() == week, "and all of it is owned: " + str(save.resources()))
	_node("Calendar").skip_to(15)
	var twice := {}
	for resource: String in week:
		twice[resource] = week[resource] * 2
	_check(run.resources.collected == twice,
			"the second Week as much again: " + str(run.resources.collected))
	await _leave(run)
	save.load_save()
	_check(save.resources().get("gold") == daily * 14, "kept in the save, however the run is left")


# The boss of each Month leaves an artifact of that Month's class (artifacts.json
# boss_classes), which is the Town's once picked up.
func _test_boss_artifact() -> void:
	_fresh_save()
	var save := _node("SaveData")
	var classes: Array = JsonFile.load_field("res://data/artifacts.json", "boss_classes")
	var run := _start("sandro")
	var found: Array = []
	for month in 3:
		# Bosses come as the Month's fourth Week opens.
		_node("Calendar").skip_to(month * 28 + 22)
		for creature: Node2D in _node("SpatialGrid").all():
			if creature.elite == "mini_boss":
				_slay(creature)
		_check(run.artifact_drops.count() == 0, "mini bosses leave no artifact")
		var boss := _boss()
		_check(boss != null, "Month %d has its boss" % (month + 1))
		if boss == null:
			break
		boss.move_to(run.hero.position + Vector2(100, 0))
		_slay(boss)
		_check(run.artifact_drops.count() == 1 and save.artifacts("necropolis").size() == found.size(),
				"the boss leaves one artifact, nobody's until it is picked up")
		_node("DebugConsole").execute("kill_all")
		await _pick_up(run)
		var new_ones: Array = save.artifacts("necropolis").keys().filter(func(id: String) -> bool: return not id in found)
		_check(new_ones.size() == 1 and ArtifactManager.find(new_ones[0])["class"] == classes[month],
				"Month %d's is a %s one: %s" % [month + 1, classes[month], new_ones])
		found.append_array(new_ones)
	await _leave(run)


# A Month's boss that falls only in a later Month leaves the class of the Month it
# came in, and the boss after it that of its own Month.
func _test_late_boss_artifact() -> void:
	_fresh_save()
	var save := _node("SaveData")
	var classes: Array = JsonFile.load_field("res://data/artifacts.json", "boss_classes")
	var run := _start("sandro")
	_node("Calendar").skip_to(22)
	var late := _boss()
	_check(late != null, "Month 1 has its boss")
	# On to Month 2's own boss, with the first still standing.
	_node("Calendar").skip_to(50)
	var second: Node2D = null
	for creature: Node2D in _node("SpatialGrid").all():
		if creature.elite == "boss" and creature != late:
			second = creature
	_check(_node("Calendar").month == 2 and second != null and late.is_alive(), "Month 2 has both bosses")
	var found: Array = []
	for boss: Node2D in [late, second]:
		boss.move_to(run.hero.position + Vector2(100, 0))
		_slay(boss)
		await _pick_up(run)
		var new_ones: Array = save.artifacts("necropolis").keys().filter(func(id: String) -> bool: return not id in found)
		var expected: String = classes[0 if boss == late else 1]
		_check(new_ones.size() == 1 and ArtifactManager.find(new_ones[0])["class"] == expected,
				"the %s boss's is a %s one: %s" % ["late" if boss == late else "second", expected, new_ones])
		found.append_array(new_ones)
	await _leave(run)


# The Month's boss on the field, or null.
func _boss() -> Node2D:
	for creature: Node2D in _node("SpatialGrid").all():
		if creature.elite == "boss" and creature.is_alive():
			return creature
	return null


# Slays a creature for good: a Phoenix may rise again, once (abilities.json rebirth).
func _slay(creature: Node2D) -> void:
	creature.take_damage(1e9, true)
	if creature.is_alive():
		creature.take_damage(1e9, true)


# Waits for what lies out to land and rides the Hero over it.
func _pick_up(run: Node2D) -> void:
	for frame in 300:
		if run.artifact_drops.count() == 0:
			return
		run.hero.position = run.artifact_drops.spots()[0]
		await process_frame


# The high score of the run just ended: the one with this seed.
func _score_of(seed_: int) -> Dictionary:
	for entry: Dictionary in _node("SaveData").high_scores():
		if int(entry["seed"]) == seed_:
			return entry
	return {}


# Neither a Defeat nor a Tactical retreat unlocks anything or brings the Grail
# home. The Days since Pandora's Box was opened, that Day too, count
# score_mult times in the score.
func _test_no_victory() -> void:
	_fresh_save()
	var save := _node("SaveData")
	var settings := _node("Settings")
	var run := _start("sandro")
	run.grail_hunt.take_grail()
	_node("Calendar").skip_to(43)
	var mult := _open_box(run)
	_node("Calendar").skip_to(50)
	run.hero.invulnerable = false
	run.hero.lose(run.hero.hp + 1.0, "test")
	_check(run._end_screen != null and run._end_screen.stats["grail"] == "lost" and not save.holds_grail("necropolis"),
			"a Defeat loses the Grail")
	_check(not settings.difficulty_unlocked("hard") and not save.won_on("normal"), "and unlocks no difficulty")
	var score := _score_of(_node("Rng").current_seed)
	_check(score.get("score") == 42 + 8 * mult and score["days"] == 50 and not score["victory"],
			"42 Days, and 8 with the Box open at %d times: %s" % [mult, score.get("score")])
	await _leave(run)

	run = _start("sandro")
	run.grail_hunt.take_grail()
	_node("Calendar").skip_to(10)
	run._open_town_portal()
	await _frames(2)
	_check(run._end_screen != null and run._end_screen.stats["retreat"] and not save.holds_grail("necropolis"),
			"a Tactical retreat brings no Grail home")
	_check(not settings.difficulty_unlocked("hard") and not save.won_on("normal"), "and unlocks no difficulty")
	await _leave(run)


# Opens Pandora's Box as its place does; returns how many times a Day then counts.
func _open_box(run: Node2D) -> int:
	var mult := int(MapObjectManager.find("pandoras_box")["effect"]["score_mult"])
	run.open_pandora(float(mult))
	return mult


# A Victory opens the next difficulty and brings the Grail home, and what lies on
# the screen then is taken: Gold, resources, artifacts and the Grail, not Experience.
func _test_victory() -> void:
	_fresh_save()
	var save := _node("SaveData")
	var settings := _node("Settings")
	var run := _start("sandro")
	_node("Calendar").skip_to(_last_day)
	_check(run._end_screen == null, "the last Day is still to be survived")
	run.artifact_drops.set_process(false)
	var at: Vector2 = run.hero.position
	var before: Dictionary = save.resources()
	run.resources.drop("wood", 3, at + Vector2(150, 0))
	run.resources.drop("crystal", 1, at + Vector2(-150, 0))
	# Past the screen's edge: left behind.
	run.resources.drop("gems", 1, at + Vector2(3000, 0))
	run.experience.drop(5, at + Vector2(0, 150))
	var ids: Array[String] = ["centaurs_axe"]
	run.artifact_drops.spawn(at, ids, 1)
	run.artifact_drops.spawn_grail(at, 1)
	_node("Calendar").skip_to(_last_day + 1)
	_check(run._end_screen != null and run._end_screen.stats["days"] == _last_day, "then it is a Victory")
	var owned: Dictionary = save.resources()
	_check(int(owned.get("wood", 0)) - int(before.get("wood", 0)) == 3
			and int(owned.get("crystal", 0)) - int(before.get("crystal", 0)) == 1, "the piles on the screen are swept in: " + str(owned))
	_check(owned.get("gems", 0) == before.get("gems", 0), "one past its edge is not")
	_check(run.experience.pickup_count() == 1, "nor is Experience")
	_check(save.artifacts("necropolis").has("centaurs_axe"), "the artifact goes to the Town's collection")
	_check(run._end_screen.stats["grail"] == "kept" and save.holds_grail("necropolis") and not save.holds_grail("castle"),
			"the Grail goes to the Hero's Town")
	_check(settings.difficulty_unlocked("hard") and not settings.difficulty_unlocked("expert")
			and not settings.impossible_plus_unlocked(), "a Victory on Normal opens Hard, and only Hard")
	var score := _score_of(_node("Rng").current_seed)
	_check(score["victory"] and score["days"] == _last_day and score.get("score", _last_day) == _last_day,
			"a plain Victory scores its Days: " + str(score.get("score", score["days"])))
	# While the end screen still shows: closing the game there loses nothing.
	var saved := _saved()
	_check("necropolis" in saved["grails"] and "hard" in saved["difficulties_unlocked"]
			and saved["artifacts"]["necropolis"].has("centaurs_axe") and saved["high_scores"].size() == 1
			and saved["resources"].get("wood") == float(owned["wood"]), "all of it is on disk as the Victory screen shows")
	await _leave(run)


# A Victory on Impossible opens Impossible+ as far as plus.open_above, one on a tier
# opens as many above it, and each tier multiplies the score (plus.score_mult).
func _test_impossible_plus() -> void:
	_fresh_save()
	var save := _node("SaveData")
	var settings := _node("Settings")
	var plus: Dictionary = _difficulties["impossible"]["plus"]
	settings.difficulty = "impossible"
	# A tier chosen before any is open doesn't count.
	settings.impossible_plus = 3
	var run := _start("sandro")
	_node("Calendar").skip_to(_last_day + 1)
	var score := _score_of(_node("Rng").current_seed)
	_check(score["victory"] and score.get("score", _last_day) == _last_day and score["difficulty"] == "Impossible",
			"a locked tier counts for nothing: " + str(score.get("score", score["days"])))
	_check(settings.impossible_plus_unlocked() and settings.impossible_plus_open() == int(plus["open_above"]),
			"a Victory on Impossible opens Impossible+ up to +%d" % settings.impossible_plus_open())
	await _leave(run)

	settings.impossible_plus = 2
	# Seasoned Hero, beside surviving: its reward multiplies the Gold and the score.
	save.set_tavern_goal("hero_level", "also")
	var goal := TavernGoals.find("hero_level")
	run = _start("sandro")
	_node("Calendar").skip_to(43)
	var mult := _open_box(run)
	run.experience.level = int(goal["count"])
	run._check_victory_goal()
	run.resources.gain("gold", 1000)
	_node("Calendar").skip_to(_last_day)
	var gathered := int(run.resources.collected["gold"])
	_node("Calendar").skip_to(_last_day + 1)
	var stats: Dictionary = run._end_screen.stats
	_check(stats["goal"]["met"] and stats["goal"]["gold"] == roundi(gathered * (float(goal["reward_mult"]) - 1.0)),
			"the goal met adds its share of the Gold gathered: %s of %d" % [stats["goal"]["gold"], gathered])
	score = _score_of(_node("Rng").current_seed)
	var worth := roundi((42 + 42 * mult) * pow(float(plus["score_mult"]), 2) * float(goal["reward_mult"]))
	_check(score.get("score") == worth and score["difficulty"] == "Impossible+2",
			"the Box, the goal and two tiers together score %d: %s" % [worth, score.get("score")])
	_check(settings.impossible_plus_open() == 2 + int(plus["open_above"]) and save.plus_won("sandro") == 2,
			"a Victory on +2 opens up to +%d" % settings.impossible_plus_open())
	_check(int(_saved()["plus_won"].get("sandro", -1)) == 2, "and is on disk")
	await _leave(run)
	_fresh_save()


# A goal in place of surviving wins at once, scores the Days played and
# sweeps in what the winning kill drops: here the second boss's artifact.
func _test_goal_instead() -> void:
	_fresh_save()
	var save := _node("SaveData")
	save.set_tavern_goal("defeat_bosses", "instead")
	var goal := TavernGoals.find("defeat_bosses")
	var run := _start("sandro")
	for month in int(goal["count"]):
		_node("Calendar").skip_to(month * 28 + 22)
		_check(run._end_screen == null, "not won before the last boss falls")
		var boss := _boss()
		boss.move_to(run.hero.position + Vector2(100, 0))
		_slay(boss)
		_node("DebugConsole").execute("kill_all")
		if month < int(goal["count"]) - 1:
			await _pick_up(run)
	await _frames(1)
	_check(run._end_screen != null and run._end_screen.stats["goal"]["won"], "the goal met is a Victory at once")
	_check(save.artifacts("necropolis").size() == int(goal["count"]), "with the last boss's artifact swept in: "
			+ str(save.artifacts("necropolis").keys()))
	var score := _score_of(_node("Rng").current_seed)
	_check(score["victory"] and score["days"] == 50 and score.get("score") == roundi(50 * float(goal["reward_mult"])),
			"it scores the 50 Days played, times its reward: %s" % score.get("score"))
	_check(_node("Settings").difficulty_unlocked("hard"), "and opens the next difficulty")
	await _leave(run)

	# On Impossible such a win opens Impossible+, and on a tier those above it.
	_fresh_save()
	var settings := _node("Settings")
	var before: String = settings.difficulty
	var open_above := int(_difficulties["impossible"]["plus"]["open_above"])
	settings.difficulty = "impossible"
	for tier: int in [0, 3]:
		settings.impossible_plus = tier
		save.set_tavern_goal("hero_level", "instead")
		run = _start("sandro")
		_node("DebugConsole").execute("goal met")
		await _frames(1)
		_check(run._end_screen != null and run._end_screen.stats["goal"]["won"] and save.won_on("impossible")
				and save.plus_won("sandro") == tier and settings.impossible_plus_open() == tier + open_above,
				"a goal in place of surviving won on +%d opens up to +%d" % [tier, settings.impossible_plus_open()])
		await _leave(run)
	settings.impossible_plus = 0
	settings.difficulty = before

	# Its score is found by its seed, which --seed= makes the same for both.
	_fresh_save()
	save.set_tavern_goal("hero_level", "instead")
	run = _start("sandro")
	_node("Calendar").skip_to(_last_day + 1)
	# The Defeat comes once the Day's income is counted.
	await _frames(1)
	score = _score_of(_node("Rng").current_seed)
	_check(not score["victory"] and not run._end_screen.stats["goal"]["met"], "the last Day past without the goal is a Defeat")
	await _leave(run)
	_fresh_save()


# A run won by beating the Dragon Utopia's guards brings home what it holds,
# with the Hero still far from it.
func _test_goal_bank() -> void:
	_fresh_save()
	var save := _node("SaveData")
	var settings := _node("Settings")
	settings.difficulty = "impossible"
	save.set_tavern_goal("clear_utopia", "instead")
	var run := _start("sandro")
	var utopia: Node2D = run.map_objects.sites.filter(func(site: Node2D) -> bool: return site.entry["id"] == "dragon_utopia")[0]
	run.hero.position = utopia.position + utopia.position.direction_to(run.map.bounds.get_center()) * 2000.0
	var bank: RefCounted = run.map_objects.behavior_of(utopia)
	bank.spawn_guard(utopia)
	var gold := int(run.resources.collected.get("gold", 0))
	for guard: Node2D in utopia.state["guards"].duplicate():
		_check(run._end_screen == null, "not won while a Dragon stands")
		_slay(guard)
	await _frames(1)
	_check(run._end_screen != null and run._end_screen.stats["goal"]["won"], "the Dragons beaten are a Victory")
	var level: Dictionary = utopia.entry["effect"]["levels"][utopia.state["level"]]
	var held := 0
	for count: float in level["artifacts"].values():
		held += int(count)
	var brought := 0
	for count: int in save.artifacts("necropolis").values():
		brought += count
	_check(brought == held, "with every artifact of the Utopia: %d of %d" % [brought, held])
	_check(int(run._end_screen.stats["resources"]["gold"]) - gold >= run.resources.worth("gold", int(level["resources"]["gold"])),
			"and its Gold: %s" % run._end_screen.stats["resources"]["gold"])
	await _leave(run)
	_fresh_save()


# Waits for the loading screen to make way for the run; returns the screen then.
func _loaded(main: Node) -> Node:
	for frame in 1200:
		if main._screen.get("hero") != null:
			break
		await process_frame
	return main._screen


# The whole way a new player takes: New Game, Town, Hero, Begin, loading, the run,
# Restart from System Options, the run's end and back to the menu.
func _test_main() -> void:
	if _skip_without_art("the way from the main menu to a run"):
		return
	_fresh_save()
	var save := _node("SaveData")
	save.reset_towns_unlocked()
	UpdateCheck.checked_this_session = true
	var main := QuietMain.new()
	root.add_child(main)
	main._show_main_menu()
	await _frames(3)
	main._screen.find_child("new_game", true, false).pressed.emit()
	await _frames(3)
	_check(main._screen.has_signal("town_chosen"), "the first New Game asks for a Town")
	main._screen.choose("castle")
	main._screen.choose_button.pressed.emit()
	await _frames(3)
	_check(main._screen.get("town_id") == "castle" and save.towns_unlocked().is_empty(),
			"then for its Hero, with nothing unlocked yet")
	main._screen.choose("adelaide")
	main._screen.choose_button.pressed.emit()
	await _frames(3)
	_check(save.towns_unlocked() == ["castle"] and save.heroes_freed() == ["adelaide"]
			and main._screen.get("selected_id") == "adelaide", "the choice is unlocked, alone, and picked on New Game")
	main._screen.begin_button.pressed.emit()
	await _frames(3)
	_check(main._screen.get("hero_id") == "adelaide" and main._screen.has_method("progress"), "Begin loads first")
	var run: Node = await _loaded(main)
	_check(run.get("hero") != null and run.hero.hero_id == "adelaide" and not paused, "then the run starts with that Hero")
	run.set_spawning(false)
	_node("Calendar").skip_to(3)
	run.open_system_options()
	await _frames(2)
	run._options.options.buttons["restart"].pressed.emit()
	await _frames(2)
	run._options._asking.cancel_button.pressed.emit()
	await _frames(3)
	_check(main._screen == run and paused and run._options != null, "Restart asks first, and Cancel stays in the run")
	run._options.options.buttons["restart"].pressed.emit()
	await _frames(2)
	run._options._asking.ok_button.pressed.emit()
	await _frames(3)
	_check(main._screen.get("hero_id") == "adelaide" and main._screen.has_method("progress"), "OK loads the run again")
	run = await _loaded(main)
	_check(run.get("hero") != null and run.hero.hero_id == "adelaide" and not paused and _node("Calendar").day == 1,
			"and it starts over on Day 1 with the same Hero")
	run.set_spawning(false)
	run.hero.lose(run.hero.hp + 1.0, "test")
	await _frames(3)
	_check(paused and run._end_screen != null, "its end shows")
	run._end_screen.new_game_requested.emit()
	await _frames(3)
	_check(main._screen.has_signal("begin_requested") and not paused, "New Game from there goes straight to the Heroes")
	_check(_node("AudioDB")._music_id == "music/main_menu", "with the menu's music, not the silence the run left")
	main._screen.closed.emit()
	await _frames(3)
	_check(main._is_menu_shown(), "and Back to the main menu")
	main.queue_free()
	await _frames(2)
	_fresh_save()
