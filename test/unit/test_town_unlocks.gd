extends GutTest
## Every Town data/town_unlocks.json marks can be won that way, in the game:
## unlockable ones chosen as the first game's Town, siegable ones taken in a
## siege. Runs over the flags, so a Town marked later is checked with no change
## here. (The validator checks the flags are backed by Heroes and a castle.)



## main.gd without its start, which claims the save and opens the menu.
class QuietMain:
	extends "res://scripts/main.gd"

	func _ready() -> void:
		add_child(_importer)
		add_child(_installer)


## Seeds tried for a run that lays the Town's castle.
const SEEDS := 200

## Read once: thousands of picks are tried.
var _castles: Array[String] = []


func before_all() -> void:
	_castles = SiegeRules.castles()


func before_each() -> void:
	SiegeRules.town_choice = ""
	SaveData.reset_towns_unlocked()


func after_each() -> void:
	SaveData.reset_towns_unlocked()


func test_there_are_towns_to_check() -> void:
	assert_gt(TownUnlocks.unlockable().size(), 1, "at least two Towns to start in")
	assert_false(TownUnlocks.siegable().is_empty(), "a castle to take")


func test_the_town_pick_offers_exactly_the_unlockable_towns() -> void:
	var flagged := TownUnlocks.unlockable()
	var offered := HeroData.starting_towns()
	for town: String in flagged:
		assert_true(town in offered, "%s: marked unlockable but not offered" % town)
	for town: String in offered:
		assert_true(town in flagged, "%s: offered but not marked unlockable" % town)


func test_every_unlockable_town_can_be_chosen_first() -> void:
	for town: String in TownUnlocks.unlockable():
		var pick: Control = load("res://ui/town_pick.gd").new()
		add_child(pick)
		assert_true(pick.town_spots.has(town), "%s: an icon on the Town pick" % town)
		assert_true(town in pick._open, "%s: its icon can be chosen" % town)
		var chosen: Array[String] = []
		pick.town_chosen.connect(func(id: String) -> void: chosen.append(id))
		pick.choose(town)
		pick.choose_button.pressed.emit()
		assert_eq(chosen, [town] as Array[String], "%s: Choose starts with it" % town)
		pick.queue_free()

		var heroes: Control = load("res://ui/hero_pick.gd").new()
		heroes.town_id = town
		add_child(heroes)
		assert_false(heroes._open.is_empty(), "%s: Heroes to start with" % town)
		var hero_chosen := [false]
		heroes.hero_chosen.connect(func(_id: String) -> void: hero_chosen[0] = true)
		heroes.choose_button.pressed.emit()
		assert_true(hero_chosen[0], "%s: a Hero can be chosen" % town)
		var hero_id: String = heroes._open[0]
		heroes.queue_free()
		await wait_process_frames(1)

		# main.gd's own Hero pick: the Hero chosen there unlocks the Town.
		var main := QuietMain.new()
		add_child(main)
		main._show_hero_pick(town)
		assert_false(HeroData.is_town_unlocked(town), "%s: locked until the Hero is chosen" % town)
		main._screen.hero_chosen.emit(hero_id)
		await wait_process_frames(2)
		assert_true(HeroData.is_town_unlocked(town), "%s: unlocked by the choice" % town)
		assert_true(HeroData.is_unlocked(HeroData.find(hero_id)), "%s: its Hero too" % hero_id)
		main.queue_free()
		await wait_process_frames(1)
		SaveData.reset_towns_unlocked()
		SaveData.reset_heroes_freed()


func test_every_siegable_castle_can_be_rolled_and_taken_whichever_town_came_first() -> void:
	for first: String in TownUnlocks.unlockable():
		for town: String in TownUnlocks.siegable():
			if town == first:
				continue
			assert_true(_seed_for(town, [first]) > 0,
					"%s first: no run in %d seeds lays a %s castle" % [first, SEEDS, town])
			var rules := SiegeRules.read(town)
			assert_eq(rules.get("town"), town, "%s: siege.json reads its castle" % town)
			var article := "an" if town[0] in "aeiou" else "a"
			assert_string_contains(String(rules["keep"]["won_text"]), " %s %%s" % article, "%s: a won message" % town)
			assert_true(String(rules["keep"]["unlocked_text"]).contains("%s"), "%s: an unlocked message" % town)
			# What Run._on_castle_taken does when the flag goes up.
			SaveData.reset_towns_unlocked()
			SaveData.unlock_town(first)
			assert_true(SaveData.unlock_town(String(rules["town"])), "%s first: taking %s unlocks it" % [first, town])
			assert_true(HeroData.is_town_unlocked(town))


func test_a_run_picks_from_the_castles_in_the_files() -> void:
	for last: String in ["", _castles[0]]:
		for own: String in ["", _castles[-1]]:
			assert_eq(SiegeRules.pick_town(3, [_castles[1]], last, own),
					SiegeRules.pick_from(_castles, 3, [_castles[1]], last, own))
	assert_eq(_castles, SiegeRules.castles(), "picking leaves the list as it was")


func test_only_siegable_castles_are_rolled() -> void:
	var flagged := TownUnlocks.siegable()
	for unlocked: Array in [[], TownUnlocks.unlockable().slice(0, 1), flagged]:
		for run_seed in range(1, SEEDS + 1):
			var town := SiegeRules.pick_from(_castles, run_seed, unlocked)
			if not town in flagged:
				fail_test("seed %d lays %s's castle, which isn't marked siegable" % [run_seed, town])
				return
	pass_test("every roll is a siegable castle")


func test_an_unlocked_town_is_not_rolled_while_others_are_locked() -> void:
	var flagged := TownUnlocks.siegable()
	if flagged.size() < 2:
		pass_test("only one siegable castle")
		return
	for town: String in flagged:
		for run_seed in range(1, SEEDS + 1):
			if SiegeRules.pick_from(_castles, run_seed, [town]) == town:
				fail_test("seed %d lays %s's castle though it is unlocked" % [run_seed, town])
				return
	assert_true(SiegeRules.pick_from(_castles, 1, flagged) in flagged, "all unlocked: any siegable castle")


func test_the_same_castle_is_never_laid_twice_running() -> void:
	var flagged := TownUnlocks.siegable()
	if flagged.size() < 2:
		pass_test("only one siegable castle")
		return
	for unlocked: Array in [[], flagged, flagged.slice(1)]:
		for last: String in flagged:
			for run_seed in range(1, SEEDS + 1):
				if SiegeRules.pick_from(_castles, run_seed, unlocked, last) == last:
					fail_test("seed %d lays %s's castle again" % [run_seed, last])
					return
	pass_test("another castle each run")


func test_the_heros_own_town_is_never_besieged() -> void:
	var flagged := TownUnlocks.siegable()
	if flagged.size() < 2:
		pass_test("only one siegable castle")
		return
	for unlocked: Array in [[], flagged, flagged.slice(1)]:
		for own: String in flagged:
			for run_seed in range(1, SEEDS + 1):
				if SiegeRules.pick_from(_castles, run_seed, unlocked, "", own) == own:
					fail_test("seed %d lays the Hero's own %s castle" % [run_seed, own])
					return
	pass_test("never the Hero's own castle")


func test_sieges_grow_with_the_towns_unlocked_and_no_further() -> void:
	var every: Array[String] = TownUnlocks.unlockable()
	for town in TownUnlocks.siegable():
		if not town in every:
			every.append(town)
	assert_eq(SiegeRules.unlock_share([]), 0.0)
	assert_eq(SiegeRules.unlock_share(every.slice(0, 1)), 0.0, "the first Town adds nothing")
	assert_eq(SiegeRules.unlock_share(every), 1.0)
	assert_eq(SiegeRules.unlock_share(every + ["nowhere"]), 1.0, "never past every Town")
	var half := SiegeRules.unlock_share(every.slice(0, every.size() / 2 + 1))
	assert_true(half > 0.0 and half < 1.0)
	var by_towns: Dictionary = SiegeRules.read()["garrison"]["by_towns"]
	assert_gt(float(by_towns["size"]), float(by_towns["tower_damage"]), "the garrison's size grows more than the arrows")
	assert_gt(float(by_towns["upgraded"]), float(by_towns["tower_damage"]))


# The first seed whose run lays the town's castle, or 0.
func _seed_for(town: String, unlocked: Array) -> int:
	for run_seed in range(1, SEEDS + 1):
		if SiegeRules.pick_from(_castles, run_seed, unlocked) == town:
			return run_seed
	return 0


func test_the_bots_town_profiles_unlock_more_and_more_towns() -> void:
	const BOT := preload("res://scripts/debug/autoplay_bot.gd")
	var every := TownUnlocks.unlockable()
	var profiles: Dictionary = JsonFile.load_field("res://data/balance.json", "autoplay")["towns"]
	var shares: Array[float] = []
	for profile: String in ["new", "half", "built", "built_finds"]:
		var count := int(profiles[profile]["towns_unlocked"])
		var towns := BOT.towns_to_unlock("necropolis", count, 7)
		assert_eq(towns.size(), mini(count, every.size()), profile)
		assert_eq(towns[0], "necropolis", "%s: the Hero's own Town" % profile)
		for town in towns:
			assert_eq(towns.count(town), 1, "%s: %s once" % [profile, town])
			assert_has(every, town)
		assert_eq(BOT.towns_to_unlock("necropolis", count, 7), towns, "%s: the same for the same seed" % profile)
		shares.append(SiegeRules.unlock_share(towns))
	assert_eq(shares[0], 0.0, "new: the garrison as for a first game")
	assert_lt(shares[0], shares[1])
	assert_lt(shares[1], shares[2])
	assert_eq(shares[3], 1.0, "built_finds: every Town")
	var picks := {}
	for run_seed in 20:
		picks[BOT.towns_to_unlock("necropolis", 6, run_seed)] = true
	assert_gt(picks.size(), 1, "which Towns goes by the seed")
