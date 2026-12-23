class_name RunDebug
extends Node
## The run's debug console commands and overlay lines. A child of the Run, so
## its commands end with the run.

## How far from the Hero the hitboxes command draws enemies.
const HITBOX_CREATURES := 700.0

var run: Run
## The hitboxes command's drawing, while it is on.
var _hitboxes: Node2D = null


## The commands' run; register() adds them to the console.
func _init(for_run: Run) -> void:
	run = for_run
	set_process(false)


# Redraws the hitboxes each frame while they are shown.
func _process(_delta: float) -> void:
	if _hitboxes != null:
		_hitboxes.queue_redraw()


## Adds every run command to the console and every run line to the overlay.
func register() -> void:
	DebugConsole.register_command("spawn_dummy", _command_spawn_dummy)
	DebugConsole.register_command("zoom", _command_zoom)
	DebugConsole.register_command("pixel_edges", func() -> String:
		var found := PixelEdges.find(run)
		return "no picture's edge on a pixel's centre" if found.is_empty() \
				else "%d on a pixel's centre:\n%s" % [found.size(), "\n".join(found.slice(0, 20))])
	# Whether resources picked up wait to be saved (SaveData.hold_saves); saves them.
	DebugConsole.register_command("save_now", func() -> String:
		var waited := SaveData.has_unsaved()
		SaveData.flush_saves()
		return "Saved what waited." if waited else "Nothing waited to be saved.")
	# Options' Run music: switches it ("combat" or "terrain") and tells what plays.
	DebugConsole.register_command("run_music", _command_run_music)
	DebugConsole.register_command("ground_animation", func() -> String: return run._ground.animation_text())
	DebugConsole.register_command("ground_frames", func() -> String: return run._ground.frames_text())
	DebugConsole.register_command("rivers", _command_rivers)
	DebugConsole.register_command("snow", _command_snow)
	DebugConsole.register_command("chest", _command_chest)
	DebugConsole.register_command("check_invariants", func() -> String:
		var problems: PackedStringArray = Invariants.check(run)
		return "All invariants hold." if problems.is_empty() else "\n".join(problems))
	DebugConsole.register_command("victory", func() -> String:
		run._win()
		return "Victory")
	DebugConsole.register_command("silo", func() -> String:
		var income := TownRules.income_per_week(run.hero.town)
		for resource: String in income:
			run.resources.add_bonus(resource, income[resource])
		return "Resource Silo paid: %s" % income if not income.is_empty() else "No Resource Silo in this Town")
	DebugConsole.register_command("place", _command_place)
	DebugConsole.register_command("hitboxes", _command_hitboxes)
	DebugConsole.register_command("places", _command_places)
	DebugConsole.register_command("place_overlaps", _command_place_overlaps)
	DebugConsole.register_command("ambush", _command_ambush)
	DebugConsole.register_command("damage", _command_damage)
	DebugConsole.register_command("damage_taken", _command_damage_taken)
	DebugConsole.register_command("obelisks", _command_obelisks)
	DebugConsole.register_command("puzzle", _command_puzzle)
	DebugConsole.register_command("seer_spot", _command_seer_spot)
	DebugConsole.register_command("treasure_arrows", _command_treasure_arrows)
	DebugConsole.register_command("minimap_reveal", _command_minimap_reveal)
	DebugConsole.register_command("pandora", _command_pandora)
	DebugConsole.register_command("horde_stacks", _command_horde_stacks)
	DebugConsole.register_command("prison_show", _command_prison_show)
	DebugConsole.register_command("lock_heroes", _command_lock_heroes)
	DebugConsole.register_command("lock_towns", _command_lock_towns)
	DebugConsole.register_command("reset_progress", _command_reset_progress)
	DebugConsole.register_command("unlock_town", _command_unlock_town)
	DebugConsole.register_command("town_unlocks", _command_town_unlocks)
	DebugConsole.register_command("siege", _command_siege)
	DebugConsole.register_command("siege_inside", _command_siege_inside)
	DebugConsole.register_command("siege_town", _command_siege_town)
	DebugConsole.register_command("siege_gate", _command_siege_gate)
	DebugConsole.register_command("siege_breach", _command_siege_breach)
	DebugConsole.register_command("siege_hit", _command_siege_hit)
	DebugConsole.register_command("catapult", _command_catapult)
	DebugConsole.register_command("catapults", _command_catapults)
	DebugConsole.register_command("siege_cells", _command_siege_cells)
	DebugConsole.register_command("siege_dwellings", _command_siege_dwellings)
	DebugConsole.register_command("siege_mines", _command_siege_mines)
	DebugConsole.register_command("garrison", _command_garrison)
	DebugConsole.register_command("siege_flag", _command_siege_flag)
	DebugConsole.register_command("own_towers", _command_own_towers)
	DebugConsole.register_command("siege_reward", _command_siege_reward)
	DebugConsole.register_command("hero_note", _command_hero_note)
	DebugConsole.register_command("boss_music", _command_boss_music)
	DebugConsole.register_command("bank", _command_bank)
	DebugOverlay.register_stat("Places", _places_text)
	DebugConsole.register_command("give_artifact", _command_give_artifact)
	DebugConsole.register_command("collect_artifacts", _command_collect_artifacts)
	DebugConsole.register_command("reset_artifacts", _command_reset_artifacts)
	DebugConsole.register_command("kill_all", _command_kill_all)
	DebugConsole.register_command("give_xp", _command_give_xp)
	DebugConsole.register_command("level_up", _command_level_up)
	DebugConsole.register_command("give_skill", _command_give_skill)
	DebugOverlay.register_stat("Skills", _skill_text)
	DebugOverlay.register_stat("Experience", _experience_text)
	DebugConsole.register_command("give_ally", _command_give_ally)
	DebugConsole.register_command("remove_ally", _command_remove_ally)
	DebugConsole.register_command("give_guest", _command_give_guest)
	DebugConsole.register_command("allies", _command_allies)
	DebugConsole.register_command("specialty", _command_specialty)
	DebugConsole.register_command("defend", _command_defend)
	DebugConsole.register_command("charge", _command_charge)
	DebugOverlay.register_stat("Allies", _ally_text)
	DebugConsole.register_command("god", _command_god)
	DebugConsole.register_command("death_scene", _command_death_scene)
	DebugConsole.register_command("mountain_hop", _command_mountain_hop)
	DebugConsole.register_command("held_no_contact", _command_held_no_contact)
	DebugConsole.register_command("level_up_skip", _command_level_up_skip)
	DebugConsole.register_command("rerolls", _command_rerolls)
	DebugConsole.register_command("banishes", _command_banishes)
	DebugConsole.register_command("overtime", _command_overtime)
	DebugConsole.register_command("far_every", _command_far_every)
	DebugConsole.register_command("recent_runs", func() -> String:
		return "%d recent runs kept" % SaveData.recent_runs().size())
	# export_runs all: every Recent Run, not only those since the last export.
	DebugConsole.register_command("export_runs", func(which := "") -> String:
		if not which in ["", "all"]:
			return "usage: export_runs [all]"
		var file_path := RunExport.write(which == "all")
		return "could not write the runs" if file_path.is_empty() \
				else "%d runs written to %s" % [RunExport.written_runs, ProjectSettings.globalize_path(file_path)], 1)
	DebugConsole.register_command("set_day", _command_set_day)
	DebugConsole.register_command("spawn", _command_spawn)
	DebugConsole.register_command("spawning", _command_spawning)
	DebugConsole.register_command("week_of", _command_week_of)
	DebugConsole.register_command("week_value", _command_week_value)
	DebugConsole.register_command("spawn_boss", _command_spawn_boss)
	DebugConsole.register_command("spawn_mini_boss", _command_spawn_mini_boss)
	DebugConsole.register_command("spawn_stack", _command_spawn_stack)
	DebugOverlay.register_stat("Day / Week / Month", _calendar_text)
	DebugConsole.register_command("hurt", _command_hurt)
	DebugConsole.register_command("enemy_abilities", _command_enemy_abilities)
	DebugConsole.register_command("afflict", _command_afflict)
	DebugConsole.register_command("enemy_ability", _command_enemy_ability)
	DebugConsole.register_command("enemy_luck", _command_enemy_luck)
	DebugConsole.register_command("stat_mod", _command_stat_mod)
	DebugConsole.register_command("stat_clear", _command_stat_clear)
	DebugConsole.register_command("give_spell", _command_give_spell)
	DebugConsole.register_command("level_spell", _command_level_spell)
	DebugConsole.register_command("remove_spell", _command_remove_spell)
	DebugConsole.register_command("spells", _command_spells)
	DebugConsole.register_command("mana_mode", _command_mana_mode)
	DebugConsole.register_command("tactics", _command_tactics)
	DebugConsole.register_command("scroll", _command_scroll)
	DebugConsole.register_command("ballista", _command_ballista)
	DebugConsole.register_command("field_catapult", _command_field_catapult)
	DebugConsole.register_command("war_machine", _command_war_machine)
	DebugConsole.register_command("war_machine_option", _command_war_machine_option)
	DebugConsole.register_command("parley", _command_parley)
	DebugConsole.register_command("flee", _command_flee)
	DebugConsole.register_command("raise", _command_raise)
	DebugOverlay.register_stat("Mana", _mana_text)
	DebugOverlay.register_stat("Spells", _spell_text)
	DebugOverlay.register_stat("Creatures", SpatialGrid.count)
	DebugOverlay.register_stat("Pools", _pool_text)
	DebugOverlay.register_stat("Effects", run.effects.pool_text)
	DebugOverlay.register_stat("Hero stats", _hero_text)
	DebugOverlay.register_stat("Map", _map_text)
	DebugOverlay.register_stat("Goal", run.victory_goal.progress_text)
	DebugConsole.register_command("goal", _command_goal)
	DebugConsole.register_command("tavern", _command_tavern)


# Adds an artifact to the Town's collection and puts it on the Hero if it fits.
func _command_give_artifact(id: String) -> String:
	if run.hero == null:
		return "no run"
	if ArtifactManager.find(id).is_empty():
		return "no artifact '%s'; ids are in artifacts.json, e.g. centaurs_axe" % id
	if not ArtifactManager.is_working(id):
		return "%s is only planned; its effect isn't built" % id
	SaveData.add_artifact(run.hero.town, id)
	if not run.hero.artifacts.equip(id):
		return "added to the %s collection; its slot already holds as good" % run.hero.town
	run._announce_artifact(id)
	return "wearing " + id


# For trying the Artifacts screen: one more of every working artifact.
func _command_collect_artifacts() -> String:
	if run.hero == null:
		return "no run: the collection is the Hero's Town's"
	var count := 0
	for artifact: Dictionary in ArtifactManager.all():
		if ArtifactManager.is_working(artifact["id"]):
			SaveData.add_artifact(run.hero.town, artifact["id"])
			count += 1
	return "added %d artifacts to the %s collection" % [count, run.hero.town]


# Empties every Town's collection and presets.
func _command_reset_artifacts() -> String:
	SaveData.reset_artifacts()
	return "every Town's collection and presets emptied"


# Freezes the horde as Tactics does, for that many seconds.
func _command_tactics(seconds := "5") -> String:
	if run.hero == null:
		return "no run"
	run.tactics.freeze(seconds.to_float())
	return "the horde holds still for %s seconds" % seconds


# Drops a Spell Scroll at the Hero's feet.
func _command_scroll() -> String:
	if run.hero == null:
		return "no run"
	run.scrolls.drop(run.hero.position)
	return "a Spell Scroll is at your feet"


# Fires the Ballista now.
func _command_ballista() -> String:
	if run.hero == null:
		return "no run"
	if not run.ballista.is_present():
		return "no Ballista: give_skill artillery or war_machine ballista"
	return "fired" if run.ballista.fire() else "nothing in range"


# Throws the riding catapult's stone now (Expert Ballistics gives the catapult).
func _command_field_catapult() -> String:
	if run.hero == null:
		return "no run"
	if not run.field_catapult.is_present():
		return "no catapult: give_skill ballistics, three times"
	return "thrown" if run.field_catapult.fire() else "nothing in range"


# Brings a Blacksmith's war machine into this run; with no id, says what the
# Hero has and what is bought for the next run.
func _command_war_machine(id := "") -> String:
	if run.hero == null:
		return "no run"
	if id.is_empty():
		return "this run: %s; bought for the next: %s (ids: %s)" % [str(run.hero.war_machines),
				str(SaveData.war_machines()), ", ".join(WarMachines.ORDER)]
	if WarMachines.find(id).is_empty():
		return "no war machine '%s'; ids: %s" % [id, ", ".join(WarMachines.ORDER)]
	WarMachines.equip(run.hero, run.hero.war_machines + [id])
	return "%s rides with you this run" % WarMachines.find(id)["name"]


# A war machine's Blacksmith tick box: "war_machine_option ballista autobuy on".
# With no option, its boxes; "autobuy" in place of an id runs the autobuy now.
func _command_war_machine_option(id := "", option := "", on := "") -> String:
	if id == "autobuy":
		return "bought for the next run: %s" % str(WarMachines.autobuy())
	if WarMachines.find(id).is_empty():
		return "usage: war_machine_option <%s> [%s] [on|off], or war_machine_option autobuy" % [
				"|".join(WarMachines.ORDER), "|".join(WarMachines.OPTIONS)]
	if option.is_empty():
		return ", ".join(WarMachines.OPTIONS.map(func(name: String) -> String:
			return "%s %s" % [name, "on" if SaveData.war_machine_option(id, name) else "off"]))
	if not option in WarMachines.OPTIONS or not on in ["on", "off"]:
		return "options: %s; then on or off" % ", ".join(WarMachines.OPTIONS)
	SaveData.set_war_machine_option(id, option, on == "on")
	return "%s: %s %s" % [WarMachines.find(id)["name"], option, on]


# Necromancy: raises what is owed now (with a count, that many more owed first).
func _command_raise(count := "") -> String:
	if run.hero == null:
		return "no run"
	if not count.is_empty():
		run.necromancy.add_owed(count.to_float())
	var risen := run.necromancy.raise()
	return "%d raised" % risen if risen > 0 else "nothing to raise (owed %.2f; give_skill necromancy?)" % run.necromancy.owed()


# Diplomacy: the nearest weak enemy joins the Hero now.
func _command_parley() -> String:
	if run.hero == null:
		return "no run"
	var creature := run.diplomacy.nearest_candidate()
	if creature == null:
		return "no weak enemy near"
	var named := creature.creature_id
	run.diplomacy.join(creature)
	return "%s fights for you until dawn" % named


# The nearest weak enemy runs from the Hero, as with Ultimate Diplomacy.
func _command_flee() -> String:
	if run.hero == null:
		return "no run"
	var creature := run.diplomacy.nearest_candidate()
	if creature == null:
		return "no weak enemy near"
	var seconds := float(JsonFile.load_field(Diplomacy.BALANCE_PATH, "skills")["diplomacy"]["flee_seconds"])
	creature.flee(seconds)
	return "%s flees for %s seconds" % [creature.creature_id, seconds]


# Drops a treasure chest at the Hero's feet.
func _command_chest() -> String:
	if run.hero == null:
		return "no run"
	run.chests.drop(run.hero.position)
	return "a chest is at your feet"


# Shows or hides where the Hero touches map places: each place's touch area (its
# body grown by reach) in yellow, the Hero's touch box in blue (its whole body
# faint).
func _command_hitboxes() -> String:
	if _hitboxes != null:
		_hitboxes.queue_free()
		_hitboxes = null
		set_process(false)
		return "hitboxes off"
	_hitboxes = Node2D.new()
	_hitboxes.z_index = 100
	_hitboxes.draw.connect(_draw_hitboxes)
	run.add_child(_hitboxes)
	set_process(true)
	return "hitboxes on: places yellow, the Hero blue; enemies near: body orange, where their blow reaches the Hero's feet red"


# The hitboxes command's picture.
func _draw_hitboxes() -> void:
	var place := Color(1.0, 0.85, 0.2)
	for site in run.map_objects.sites:
		var area: Rect2 = site.touch_area()
		_hitboxes.draw_rect(area, Color(place, 0.2))
		_hitboxes.draw_rect(area, place, false, 1.0)
	if run.hero != null:
		var hero := Color(0.3, 0.8, 1.0)
		var box: Rect2 = run.map_objects.hero_touch_box()
		var touching := run.map_objects.sites.any(func(site: MapSite) -> bool: return site.touches(box))
		_hitboxes.draw_rect(box, Color(Color.LIME if touching else hero, 0.25))
		_hitboxes.draw_rect(box, Color.LIME if touching else hero, false, 1.0)
		# The whole body, faint: the part above the touch box doesn't count.
		_hitboxes.draw_rect(run.hero.body_box(), Color(1.0, 1.0, 1.0, 0.4), false, 1.0)
		_hitboxes.draw_circle(run.hero.position, 2.0, Color.WHITE)
		# Each enemy near: its body (radius) and how near the Hero's feet must
		# come for its blow, both round its feet (CreatureBehavior's reach).
		var rules := CreatureBehavior.rules()
		for creature: Creature in SpatialGrid.in_radius(run.hero.position, HITBOX_CREATURES):
			# A flyer's as it stands: it lands to strike.
			var reach: float = creature.radius + float(rules["hero_clearance"]) + creature.ability_reach
			# Round where the creature's feet must be (Creature.contact_spot): drawn
			# from the Hero, it is round their feet moved the other way.
			var spot: Vector2 = creature.position + run.hero.position - creature.contact_spot(run.hero)
			_hitboxes.draw_arc(spot, reach, 0.0, TAU, 48, Color(1.0, 0.2, 0.2, 0.7), 1.0)
			_hitboxes.draw_arc(creature.position, creature.radius, 0.0, TAU, 32, Color(1.0, 0.6, 0.1), 1.0)
			_hitboxes.draw_circle(creature.position, 2.0, Color(1.0, 0.6, 0.1))


# Puts a map place of that id just to the Hero's right.
func _command_place(id: String) -> String:
	if run.hero == null:
		return "no run"
	var entry := MapObjectManager.find(id)
	if entry.is_empty():
		return "choose one of: " + ", ".join(MapObjectManager.entries().map(
				func(e: Dictionary) -> String: return e["id"]))
	# Just out of reach, so riding over visits it.
	var reach: float = entry.get("reach", JsonFile.cached_field(MapObjectManager.PATH, "rules")["reach"])
	var site: MapSite = run.map_objects.place(entry, run.hero.position)
	site.position.x = run.map_objects.hero_touch_box().end.x - site.body().position.x + reach + 40.0
	return "a %s stands to your right" % entry["name"]


# A Gold Mine to the right of the Hero, captured at once, so its Troglodytes
# leap out.
func _command_ambush() -> String:
	var entry := MapObjectManager.find("gold_mine")
	if run.hero == null or entry.is_empty():
		return "no run"
	var site := run.map_objects.place(entry, run.hero.position + Vector2(160.0, 0.0))
	var came: int = run.map_objects.behavior_of(site).spring_ambush(site, entry["effect"]["ambush"])
	site.set_owned()
	site.use_up()
	return "%d Troglodytes leap out of a Gold Mine to your right" % came


# The Prison's show with any of the Town's Heroes, freeing no one: base, rare or jackpot.
func _command_prison_show(flash := "base") -> String:
	var entry := MapObjectManager.find("prison")
	if run.hero == null or entry.is_empty():
		return "no run"
	var jingles: Array = entry["effect"]["jingles"].filter(func(j: Dictionary) -> bool: return j["show"] == flash)
	if jingles.is_empty():
		return "choose one of: base, rare, jackpot"
	var town := HeroData.all().filter(func(h: Dictionary) -> bool: return h["town"] == run.hero.town)
	var first := posmod(hash([Rng.current_seed, GameClock.now()]), town.size())
	var heroes: Array[Dictionary] = []
	for i in mini(int(jingles[0]["heroes"]), town.size()):
		var hero: Dictionary = town[(first + i) % town.size()]
		heroes.append({"id": hero["id"], "name": hero["name"],
				"line": entry["effect"].get("lines", {}).get(hero["id"], entry["effect"]["line"])})
	# A spent Prison far off answers the show, so nothing is freed.
	var site := run.map_objects.place(entry, run.hero.position + Vector2(0.0, -4000.0))
	var request := MapObjectBehavior.message(site, entry["effect"]["text"])
	request.merge({"show": "prison", "heroes": heroes, "music": jingles[0]["music"], "flash": flash}, true)
	site.use_up()
	site.waiting = true
	run.places.request_window(site, request)
	return "the %s show for %s" % [flash, ", ".join(PackedStringArray(heroes.map(
			func(hero: Dictionary) -> String: return hero["name"])))]


# Locks the Heroes freed from Prisons again.
func _command_lock_heroes() -> String:
	SaveData.reset_heroes_freed()
	return "every Hero is locked again; the next New Game asks for a starting Hero"


# Locks every Town again, so the next New Game asks for the starting Town.
func _command_lock_towns() -> String:
	SaveData.reset_towns_unlocked()
	return "every Town is locked; the next New Game asks for a starting Town"


# As Options' Reset Progress on the main menu, without asking. The run goes on.
func _command_reset_progress() -> String:
	SaveData.reset_progress()
	return "all progress is forgotten; the next New Game asks for a starting Town and Hero"


# Unlocks a Town for New Game, as winning it will one day.
func _command_unlock_town(town_id: String = "") -> String:
	var known: Array = ContentFilter.towns().map(func(town: Dictionary) -> String: return town["id"])
	if not town_id in known:
		return "usage: unlock_town <%s>" % "|".join(known)
	return "%s unlocked" % town_id if SaveData.unlock_town(town_id) else "%s was unlocked already" % town_id


# What town_unlocks.json marks, what the game offers and what is unlocked.
func _command_town_unlocks() -> String:
	var unlockable := TownUnlocks.unlockable()
	var siegable := TownUnlocks.siegable()
	var marked := unlockable.duplicate()
	for town in siegable:
		if not town in marked:
			marked.append(town)
	var lines: Array[String] = []
	for town: String in marked:
		var notes: Array[String] = []
		if town in unlockable:
			notes.append("unlockable" if town in HeroData.starting_towns() else "unlockable (not offered: no Hero)")
		if town in siegable:
			notes.append("siegable")
		if HeroData.is_town_unlocked(town):
			notes.append("unlocked")
		lines.append("%s: %s" % [town, ", ".join(notes)])
	lines.append("this run's castle: %s" % SiegeRules.read().get("town", "none"))
	return "\n".join(lines)


# Takes the Hero to the road in front of the enemy castle's west gate.
func _command_siege() -> String:
	if run.hero == null:
		return "no run"
	if not run.map.has_siege():
		return "this map has no castle"
	run.hero.position = run.map.middle_of(run.map.siege_gates()[0]) - Vector2(run.map.tile * 3, 0.0)
	return "at the castle gate"


# Picks the town whose castle the next map lays (siege.json, "towns"). Takes
# effect on the next New Game.
func _command_siege_town(town: String) -> String:
	var towns := SiegeRules.towns()
	if not town in towns:
		return "no castle for %s (choose from %s)" % [town, ", ".join(towns)]
	SiegeRules.town_choice = town
	return "the next New Game lays a %s castle" % town.capitalize()


# Takes the Hero inside the enemy castle's walls, west of the keep.
func _command_siege_inside() -> String:
	if run.hero == null:
		return "no run"
	if run.map.siege_ground == null:
		return "this map has no castle walls"
	var inside: Array = SiegeRules.read()["inside"]
	run.hero.position = run.map.siege_ground.nearest_open(run.map.siege_point(Vector2(inside[0], inside[1])))
	return "inside the castle"


# Opens or shuts the enemy castle's gates: side is west, east or both; state is
# open or shut.
func _command_siege_gate(side: String, state: String) -> String:
	if run.map == null or run.map.siege_ground == null:
		return "this map has no castle walls"
	if not side in ["west", "east", "both"] or not state in ["open", "shut"]:
		return "siege_gate <west|east|both> <open|shut>"
	for each: String in (["west", "east"] if side == "both" else [side]):
		run._siege.set_open("gate_" + each, state == "open")
	return "%s gate %s" % [side, state]


# Breaks one wall section of the enemy castle, all of them, or mends them all
# (none), with their broken pictures.
func _command_siege_breach(section: String) -> String:
	if run.map == null or run.map.siege_ground == null:
		return "this map has no castle walls"
	var walls := run.map.siege_ground.sections.filter(func(name: String) -> bool: return not name.begins_with("gate_"))
	if section == "all" or section == "none":
		for name: String in walls:
			run._siege.set_state(name, SiegeCastle.DESTROYED if section == "all" else SiegeCastle.INTACT)
		return "every section broken" if section == "all" else "every section mended"
	if not section in walls:
		return "choose all, none or one of: " + ", ".join(walls)
	run._siege.set_state(section, SiegeCastle.DESTROYED)
	return section + " broken"


# Takes one point off a gate or section of the enemy castle, as a catapult hit.
func _command_siege_hit(section: String) -> String:
	if run.map == null or run.map.siege_ground == null:
		return "this map has no castle walls"
	if not section in run.map.siege_ground.sections:
		return "choose one of: " + ", ".join(run.map.siege_ground.sections)
	run._siege.damage(section, 1)
	var looks: Array[String] = ["intact", "damaged", "destroyed"]
	return "%s is %s" % [section, looks[run._siege.state_of(section)]]


# Takes the Hero to a catapult site: 0 to 2 west, 3 to 5 east.
func _command_catapult(site: String) -> String:
	if run.hero == null:
		return "no run"
	var points := run._siege.catapults.site_points()
	if points.is_empty():
		return "this map has no catapult sites"
	if not site.is_valid_int() or int(site) < 0 or int(site) >= points.size():
		return "catapult <0-%d>" % (points.size() - 1)
	run.hero.position = points[int(site)]
	return "at catapult site %s" % site


# How many catapults Ballistics gives, and where they stand.
func _command_catapults() -> String:
	if run.hero == null:
		return "no run"
	var points := run._siege.catapults.site_points()
	if points.is_empty():
		return "this map has no catapult sites"
	var standing: Array = range(points.size()).filter(func(i: int) -> bool: return run._siege.catapults.has_catapult(i))
	return "%d of %d catapults set up (Ballistics or the Blacksmith's Catapult gives them), at sites %s" % [
			run._siege.catapults.placed(), run._siege.catapults.allowed(), str(standing)]


# Shows or hides where the castle blocks (red), the moat (blue) and open gates
# and breaches (green).
func _command_siege_cells() -> String:
	if run.map == null or run.map.siege_ground == null:
		return "this map has no castle walls"
	run._siege.show_cells(not run._siege.cells_shown())
	return "castle cells shown" if run._siege.cells_shown() else "castle cells hidden"


# The land mines in front of the castle's walls (Tower): how many are left. lay
# lays them all again; near takes the Hero beside the nearest one.
func _command_siege_mines(action: String) -> String:
	if run.hero == null or run.map.siege_ground == null:
		return "this map has no castle walls"
	var mines := run._siege.mines
	if mines.laid() == 0:
		return "this castle has no land mines (try siege_town tower and a New Game)"
	if action == "lay":
		mines.lay()
	elif action == "near":
		var index := mines.nearest(run.hero.position)
		if index < 0:
			return "no land mines left"
		run.hero.position = mines.points()[index] - Vector2(40.0, 0.0)
	elif action != "status":
		return "siege_mines status|lay|near"
	return "land mines: %d of %d west, %d of %d east" % [
			mines.left("west"), mines.laid(), mines.left("east"), mines.laid()]


# The flag on the castle's keep: how far up it is. keep takes the Hero to the
# keep, raise takes the castle now.
func _command_siege_flag(action: String = "status") -> String:
	if run.map == null or run.map.siege_ground == null or run._siege.rules().is_empty():
		return "this map has no castle"
	var keep := run._siege.keep
	if action == "raise":
		keep.take()
	elif action == "keep":
		run.hero.position = run.map.siege_ground.nearest_open(run.map.siege_point(run._siege.keep_box().get_center() \
				+ Vector2(0.0, run._siege.keep_box().size.y / 2.0 + 20.0)))
	elif action != "status":
		return "siege_flag status|keep|raise"
	if keep.is_taken():
		return "the flag is up: the castle is taken"
	return "flag %d%% up; Hero %s; catapults %s" % [roundi(keep.progress * 100.0),
			"at the keep" if keep.at_keep() else "away from the keep",
			"can be set up" if run._siege.catapults.in_season() else "wait for Week %d" % int(run._siege.rules()["catapult"]["first_week"])]


# Whether the Hero's own shooters stand in a taken castle's towers.
func _command_own_towers() -> String:
	if run.map == null or run.map.siege_ground == null or run._siege.rules().is_empty():
		return "this map has no castle"
	var garrison := run._siege.garrison
	if not garrison.has_fallen():
		return "the castle isn't taken yet (siege_flag raise)"
	return "your shooters %s the towers" % ("stand in" if garrison.own_manned() else "are not in")


# Shows a short note as plain text over the Hero's head.
func _command_hero_note(text: String = "No creatures to upgrade") -> String:
	run.hero_note.show_text(text)
	return "shown over the Hero: " + text


# Whether the boss tune plays, and when a boss was last on screen.
func _command_boss_music() -> String:
	return "boss music %s, a boss last seen on screen %.1f s ago" % ["on" if run.music._boss_music else "off",
			GameClock.now() - run.music._boss_seen_at]


# The treasury artifact taking the castle gives now: its class order for the
# Week, and with drop, one more dropped at the keep's door.
func _command_siege_reward(action: String = "status") -> String:
	if run.map == null or run.map.siege_ground == null or run._siege.rules().is_empty():
		return "this map has no castle"
	var classes := SiegeRules.reward_classes(run._siege.rules(), Calendar.week)
	if action == "drop":
		var id := run._drop_siege_reward()
		return "dropped %s at the keep" % id if id != "" else "the Hero carries every artifact of %s" % ", ".join(classes)
	if action == "gold":
		return "dropped %d Gold at the keep" % run.resources.worth("gold", run._drop_siege_gold())
	if action != "status":
		return "siege_reward status|drop|gold"
	var value := run._siege.garrison.guarded_value
	return "Week %d: %s first (then %s); %d Gold for a garrison worth %d" % [Calendar.week,
			classes[0] if not classes.is_empty() else "none", ", ".join(classes.slice(1)),
			run.resources.worth("gold", SiegeRules.gold_for(run._siege.rules(), value)), roundi(value)]


# The dwellings in the castle's courtyard: which stand, or with "all" every
# level's at once, to judge the look.
func _command_siege_dwellings(action: String = "status") -> String:
	if run.map == null or run.map.siege_ground == null:
		return "this map has no castle"
	if action == "all":
		run._siege.raise_dwellings(7)
	elif action != "status":
		return "siege_dwellings status|all"
	var levels := run._siege.dwelling_levels()
	if levels.is_empty():
		return "no dwellings stand in this castle (their art is not imported)"
	return "dwellings standing for levels %s (the garrison fields up to level %d)" % [str(levels), run._siege.garrison.top_level()]


# The castle's garrison: how many stand, by role. wake fills it now, clear takes
# every defender away.
func _command_garrison(action: String) -> String:
	if run.map == null or run.map.siege_ground == null:
		return "this map has no castle"
	var garrison := run._siege.garrison
	if action == "wake":
		garrison.wake()
	elif action == "clear":
		garrison.clear()
	elif action == "refresh":
		garrison.refresh(true)
	elif action != "status":
		return "garrison status|wake|clear|refresh"
	var roles := {GarrisonBehavior.SHOOTER: 0, GarrisonBehavior.FLYER: 0, GarrisonBehavior.WALKER: 0}
	for creature in garrison.members():
		roles[(creature.behavior as GarrisonBehavior).role] += 1
	return "garrison %d of %d (%d shooters, %d flyers, %d walkers), %s; waves at %d%%; %s, trickle every %ss" % [
			garrison.members().size(), garrison.full_size(), roles[GarrisonBehavior.SHOOTER],
			roles[GarrisonBehavior.FLYER], roles[GarrisonBehavior.WALKER],
			"awake" if garrison.is_awake() else "asleep", roundi(garrison.wave_share() * 100.0),
			"breached" if run.map.siege_ground.is_breached() else "not breached", garrison.trickle_gap()]


# A creature bank: with no action, a Griffin Conservatory just past its wake
# distance; status tells the nearest one's level, guard and state; beat kills its
# guard; level 1-4 sets the next one placed.
# gdlint: disable=max-returns
func _command_bank(action := "", value := "") -> String:
	if run.hero == null:
		return "no run"
	var banks := run.map_objects.sites.filter(func(site: MapSite) -> bool:
		return site.entry["effect"]["type"] == "creature_bank")
	banks.sort_custom(func(a: MapSite, b: MapSite) -> bool:
		return a.position.distance_to(run.hero.position) < b.position.distance_to(run.hero.position))
	var placing := MapObjectManager.find(action)
	if action.is_empty() or action == "level" or placing.get("effect", {}).get("type", "") == "creature_bank":
		var entry := placing if not placing.is_empty() else MapObjectManager.find("griffin_conservatory")
		if action != "level" and value.is_valid_int():
			action = "level"
		var bank_rules: Dictionary = JsonFile.cached_field(MapObjectManager.PATH, "rules")["bank"]
		var site := run.map_objects.place(entry, run.hero.position + Vector2(float(bank_rules["wake"]) + 120.0, 0.0))
		if action == "level" and value.is_valid_int():
			site.state["level"] = clampi(value.to_int(), 1, (entry["effect"]["levels"] as Array).size()) - 1
			site.state["upgraded"] = false
		return "a %s stands to your right" % entry["name"]
	if banks.is_empty():
		return "no bank on the map"
	var nearest: MapSite = banks[0]
	var state := nearest.state
	if action == "beat":
		var standing: Array = (state.get("guards", []) as Array).duplicate()
		for guard: Creature in standing:
			if guard.is_alive():
				guard.take_damage(guard.hp, true)
		return "no guard standing" if standing.is_empty() else "the guard is beaten"
	var text := "%s %d px away, level %d%s" % [nearest.entry["name"], roundi(nearest.position.distance_to(run.hero.position)),
			int(state.get("level", -1)) + 1, ", upgraded" if state.get("upgraded", false) else ""]
	var guard: Variant = state.get("guard")
	if nearest.used:
		return text + ", taken"
	if state.get("beaten", false):
		return text + ", guard beaten: touch it"
	if guard is Creature:
		for standing: Creature in state.get("guards", []):
			var awake := (standing.behavior as BankGuardBehavior).awake if standing.behavior is BankGuardBehavior else false
			text += ", guard %s x%d (%d/%d HP, %d%% at once), %s" % [standing.creature_id, standing.stack_count(),
					roundi(standing.hp), roundi(standing.max_hp), roundi(standing.burst_share * 100.0),
					"awake" if awake else "at its post"]
		return text
	return text + ", guard not out yet"
# gdlint: enable=max-returns


# Where the map's places are, nearest first.
func _command_places() -> String:
	if run.hero == null:
		return "no run"
	var sites := run.map_objects.sites.duplicate()
	sites.sort_custom(func(a: MapSite, b: MapSite) -> bool:
		return a.position.distance_to(run.hero.position) < b.position.distance_to(run.hero.position))
	var lines := sites.map(func(site: MapSite) -> String:
		var offset := (site.position - run.hero.position) / run.map.tile
		return "%s %+d, %+d tiles%s" % [site.entry["id"], roundi(offset.x), roundi(offset.y),
				" (used)" if site.used else ""])
	return "\n".join(lines)


# The run's damage so far by creature and spell, most first, as the end screen
# shows it.
func _command_damage() -> String:
	var totals := DamageTally.totals
	if totals.is_empty():
		return "no damage dealt yet"
	var sources := totals.keys()
	sources.sort_custom(func(a: String, b: String) -> bool: return totals[a] > totals[b])
	return "\n".join(sources.map(func(source: String) -> String:
		return "%s %.0f" % [source, totals[source]]))


# The Hero's damage taken so far by source, most first, with what was blocked
# and prevented, then the Hit Points healed by source, as the end screen's
# Damage taken shows them.
func _command_damage_taken() -> String:
	var rows := HurtTally.taken
	var lines: Array[String] = []
	var sources := rows.keys()
	sources.sort_custom(func(a: String, b: String) -> bool: return rows[a]["taken"] > rows[b]["taken"])
	for source: String in sources:
		var row: Dictionary = rows[source]
		lines.append("%s taken %.0f, blocked %.0f, prevented %.0f" % [source, row["taken"], row["blocked"], row["prevented"]])
	for source: String in HurtTally.healed:
		lines.append("healed by %s %.0f" % [source, HurtTally.healed[source]])
	return "\n".join(lines) if not lines.is_empty() else "no damage taken or healed yet"


# Takes the Hero to the nearest Seer's dig spot whose treasure is still buried.
func _command_seer_spot() -> String:
	if run.hero == null:
		return "no run"
	var open := run.map_objects.dig_quests()
	if open.is_empty():
		return "no Seer's treasure buried: touch a Seer's Hut first (place seers_hut)"
	run.hero.position = run.map.middle_of(open[0].state["quest"]["cell"])
	return "the Hero stands on the Seer's X (%d still buried); dig with G" % open.size()


# Where the Obelisks are, nearest first, and where the Grail lies (to check the
# hunt; the game never shows it).
func _command_obelisks() -> String:
	if run.hero == null:
		return "no run"
	var lines: Array = []
	for line: String in _command_places().split("\n"):
		if line.begins_with("obelisk "):
			lines.append(line)
	if lines.is_empty():
		lines.append("no Obelisks in this run (the Town has its Grail building)")
	if run.map.grail_spot != WorldMap.NO_SPOT:
		var offset := (run.map.middle_of(run.map.grail_spot) - run.hero.position) / run.map.tile
		lines.append("Grail %+d, %+d tiles" % [roundi(offset.x), roundi(offset.y)])
	return "\n".join(lines)


# Shows the whole map on the minimap.
func _command_minimap_reveal() -> String:
	if run._hud == null or run.map == null:
		return "no run"
	run._hud.minimap.explore(Rect2i(0, 0, run.map.size, run.map.size))
	run._hud.minimap.refresh_all()
	return "minimap: the whole map is shown"


# Turns the Cartographer's arrows to buried treasure on or off.
func _command_treasure_arrows() -> String:
	if run.hero == null:
		return "no run"
	run.treasure_arrows.on = not run.treasure_arrows.on
	return "arrows to buried treasure %s, %d buried" % ["on" if run.treasure_arrows.on else "off", run.buried_treasures().size()]


# Opens Pandora's Box as the place does: the horde for the rest of the run, with
# the score's multiplier given or the box's own.
func _command_pandora(mult := "") -> String:
	if run.hero == null:
		return "no run"
	var box: Dictionary = MapObjectManager.find("pandoras_box").get("effect", {})
	run.open_pandora(float(mult) if mult.is_valid_float() else float(box.get("score_mult", 1.0)))
	return "Pandora's Box is open from Day %d: up to %d enemies, each Day counts %s times" % [
			run.pandora_day, run._spawner.max_alive(), run.pandora_mult]


# The puzzle window as if visited Obelisks had been seen, the last one's pieces
# fading; with no number, as the Hero has it now.
func _command_puzzle(visited := "") -> String:
	if run.hero == null:
		return "no run"
	var counts := run.map_objects.obelisks()
	if visited.is_empty():
		run.open_puzzle()
		return "puzzle: %d of %d Obelisks" % [counts.x, counts.y]
	if not visited.is_valid_int() or counts.y == 0:
		return "usage: puzzle [visited], in a run with Obelisks"
	var shown := clampi(visited.to_int(), 0, counts.y)
	if run._is_window_open():
		return "close the open window first"
	GameClock.pause(RunPlaces.PUZZLE_SOURCE)
	run.places._open_puzzle_window(shown, counts.y, shown - 1)
	run.places._puzzle_window.closed.connect(run.places._close_puzzle)
	return "puzzle as if %d of %d Obelisks were visited" % [shown, counts.y]


# The overlay's Places line: how many, used and flagged.
func _places_text() -> String:
	var used := run.map_objects.sites.filter(func(site: MapSite) -> bool: return site.used).size()
	return "%d, %d used, %d flagged" % [run.map_objects.sites.size(), used, run.map_objects.owned_count()]


# 1 is the normal view; 0.1 shows the whole map.
func _command_zoom(factor: String) -> String:
	if run.hero == null or not factor.is_valid_float() or factor.to_float() <= 0.0:
		return "usage: zoom <factor>, e.g. zoom 0.1; zoom 1 for normal"
	(run.hero.get_node("Camera2D") as Camera2D).zoom = Vector2.ONE * factor.to_float()
	return "zoom " + factor


# The map's rivers; "on" or "off" switches Settings.rivers, "go" takes the Hero
# to the first river's middle.
# Less white snow on or off, or the Hero to the nearest snow.
func _command_snow(what := "") -> String:
	if run.hero == null:
		return "no run"
	match what:
		"on", "off":
			Settings.less_white_snow = what == "on"
		"go":
			var nearest := Vector2.INF
			for x in run.map.size:
				for y in run.map.size:
					var at := run.map.middle_of(Vector2i(x, y))
					if run.map.terrain_of(Vector2i(x, y)) == "snow" \
							and at.distance_to(run.hero.position) < nearest.distance_to(run.hero.position):
						nearest = at
			if nearest == Vector2.INF:
				return "no snow on this map"
			run.hero.position = nearest
		"":
			pass
		_:
			return "usage: snow [on|off|go]"
	return "Less white snow: %s" % ("on" if Settings.less_white_snow else "off")


func _command_rivers(what := "") -> String:
	if run.hero == null:
		return "no run"
	match what:
		"on", "off":
			Settings.rivers = what == "on"
		"go":
			if run.map.rivers.is_empty():
				return "no rivers on this map"
			var cells: Array = run.map.rivers[0]["cells"]
			run.hero.position = run.map.middle_of(cells[cells.size() / 2])
		"":
			pass
		_:
			return "usage: rivers [on|off|go]"
	return run._ground.rivers_text()


# The overlay's Map line: the tile under the Hero and how fast it rides there.
func _map_text() -> String:
	if run.hero == null:
		return "-"
	var cell := run.map.cell_at(run.hero.position)
	var road := run.map.road_of(cell)
	var river := run.map.river_of(cell)
	return "tile %d, %d: %s %s%s, speed x%.2f" % [cell.x, cell.y, run.map.terrain_of(cell),
			road + " road" if not road.is_empty() else run.map.cover_of(cell),
			" (%s river)" % river if not river.is_empty() else "",
			run.map.speed_factor(run.hero.position, run.hero.stats.get_stat("scenery_cut"))]


# That many still targets round the Hero.
func _command_spawn_dummy(count: String) -> String:
	if not count.is_valid_int() or count.to_int() < 1:
		return "usage: spawn_dummy <count>"
	run.spawn_dummies(count.to_int())
	return "%d creatures" % SpatialGrid.count()


# Defeats every enemy on the field, as if slain.
func _command_kill_all() -> String:
	var targets := SpatialGrid.all()
	for creature in targets:
		creature.take_damage(creature.hp, true)
	return "killed %d" % targets.size()


# Gives that much Experience.
func _command_give_xp(amount: String) -> String:
	if run.hero == null or not amount.is_valid_int():
		return "usage: give_xp <amount>"
	run.experience.gain(amount.to_int())
	return _experience_text()


# Gives the Experience the next level needs.
func _command_level_up() -> String:
	if run.hero == null:
		return "no run"
	run.experience.gain(ceilf(run.experience.threshold(run.experience.level + 1) - run.experience.experience))
	return _experience_text()


# The overlay's Experience line.
func _experience_text() -> String:
	if run.hero == null:
		return "-"
	return "level %d, %.0f of %.0f; pickups %d used, %d idle" % [run.experience.level, run.experience.experience,
			run.experience.threshold(run.experience.level + 1), run.experience.pickup_count(), run.experience.pooled_count()]


# Learns a skill, or raises it a level if known.
func _command_give_skill(id: String) -> String:
	if run.hero == null:
		return "no run"
	if SkillManager.find(id).is_empty():
		return "choose one of: " + ", ".join(SkillManager.all().map(func(s: Dictionary) -> String: return s["id"]))
	if run.hero.skills.acquire(id) or run.hero.skills.level_up(id):
		return "%s level %d" % [id, run.hero.skills.level(id)]
	return "%s is already at its highest level" % id


# The overlay's Skills line.
func _skill_text() -> String:
	if run.hero == null:
		return "-"
	return ", ".join(run.hero.skills.ids().map(func(id: String) -> String: return "%s %d" % [id, run.hero.skills.level(id)]))


# A creature of the Hero's Town joins the army.
func _command_give_ally(creature_id: String) -> String:
	if run.hero == null:
		return "no run"
	var problem := run.allies.add(creature_id)
	return "%s joins you" % creature_id if problem.is_empty() else problem


# Any creature, of another Town or of none, fights beside the Hero for a Week
# as a creature bank's guest does: for trying an ability the Hero's own Town
# doesn't have.
func _command_give_guest(creature_id: String) -> String:
	if run.hero == null:
		return "no run"
	var raw := EnemyAbilities.raw_of(creature_id)
	if raw.is_empty():
		return "no creature with id '%s'" % creature_id
	run.allies.add_week_guest(raw, run.hero.position + Vector2(60, 0), 1.5)
	var names := AllyAbilities.names(creature_id)
	return "%s fights beside you for a Week (%s)" % [raw["name"], ", ".join(names) if not names.is_empty() else "no abilities"]


# Takes a creature out of the army.
func _command_remove_ally(creature_id: String) -> String:
	return "removed" if run.hero != null and run.allies.remove(creature_id) else "not with you"


# The Town's creatures that can be given, with their roles and abilities.
func _command_allies() -> String:
	if run.hero == null:
		return "no run"
	var names := ContentFilter.creatures(run.hero.town).map(
			func(c: Dictionary) -> String: return "%s (%s)" % [c["id"],
					", ".join([AllyManager.role_for(c)] + AllyAbilities.names(c["id"]))])
	return "can be given: " + ", ".join(names)


# Gives every jousting stack a full charge, so its next blow rides on through
# those behind (jousting.ram).
func _command_charge() -> String:
	if run.hero == null:
		return "no run"
	var charged: Array[String] = []
	for ally in run.allies.fighters():
		if not AllyAbilities.ram(ally.creature_id).is_empty():
			ally.movement.travelled = 100000.0
			charged.append(ally.creature_id)
	return "charged: " + ", ".join(charged) if not charged.is_empty() else "no jousting stack in the army"


# Each stack's Defend, whom each defender guards against, the enemies stopped
# now, and where the crowd presses.
func _command_defend() -> String:
	if run.hero == null:
		return "no run"
	var lines: Array[String] = []
	for ally in run.allies.fighters():
		var line := "%s x%d (%s): Defend %.0f" % [ally.creature_id, ally.count(), ally.role, ally.defend()]
		if ally.role == "defender" and ally.target != null:
			line += ", guards against %s %.0f px from the Hero" % [ally.target.creature_id,
					ally.target.position.distance_to(run.hero.position)]
		lines.append(line)
	var held := SpatialGrid.all().filter(func(c: Creature) -> bool: return c.is_alive() and c.held_by_allies()).size()
	var crowd := run.allies.crowd_heading()
	lines.append("stopped now: %d; crowd %.0f degrees, %.0f%% one side" % [held, rad_to_deg(crowd.angle()), crowd.length() * 100.0])
	return "
".join(lines)


# What a creature specialty adds now to each of the Town's creatures it covers.
func _command_specialty() -> String:
	if run.hero == null:
		return "no run"
	var skills := run.hero.skills
	if skills.specialty_creature().is_empty():
		return "no creature specialty: " + str(skills.specialty())
	var lines := ContentFilter.creatures(run.hero.town).filter(skills.is_specialty_creature).map(
			func(c: Dictionary) -> String: return "%s: +%d Attack, +%d Defense, +%d Speed" % [c["id"],
					int(skills.creature_stat_bonus(c, "att")), int(skills.creature_stat_bonus(c, "def")),
					int(skills.creature_speed_bonus(c))])
	return "\n".join(lines)


# The overlay's Allies line.
func _ally_text() -> String:
	var lines := run.allies.all().map(func(a: Ally) -> String: return "\n  %s, %s" % [a.creature_id, a.role])
	return "".join(lines) if not lines.is_empty() else "-"


# The level-up rerolls left in this run, or sets them.
func _command_rerolls(count := "") -> String:
	if count.is_valid_int():
		run.rerolls_left = maxi(int(count), 0)
	return "%d rerolls left (shown on the next level-up)" % run.rerolls_left


# The skill banishes left in this run, or sets them.
func _command_banishes(count := "") -> String:
	if count.is_valid_int():
		run.banishes_left = maxi(int(count), 0)
	return "%d banishes left; banished: %s" % [run.banishes_left, ", ".join(run.banished) if not run.banished.is_empty() else "none"]


# Switches skipping one-choice level-up windows for the rest of the run.
func _command_level_up_skip() -> String:
	run.skip_single_level_ups = not run.skip_single_level_ups
	return "one-choice level-ups " + ("skipped" if run.skip_single_level_ups else "shown")


# Where the spawner stands: Weeks of overtime, the gap between waves and the cap.
func _command_overtime() -> String:
	var spawner: Spawner = run._spawner
	return "Week %d: %d Weeks of overtime, a wave every %.2f s, at most %d enemies" % [
			Calendar.week, spawner.overtime_weeks(), spawner.interval(), spawner.max_alive()]


# The Hero falls now, to watch its last moment (feel.json hero_death).
func _command_death_scene() -> String:
	if run.hero == null or not run.hero.is_alive():
		return "no Hero to fell"
	run.hero.invulnerable = false
	run.hero.hp = 0.0
	run.hero.defeated.emit()
	return "the Hero falls"


# Switches the Hero's invulnerability.
func _command_god() -> String:
	if run.hero == null:
		return "no run"
	run.hero.invulnerable = not run.hero.invulnerable
	return "god mode " + ("on" if run.hero.invulnerable else "off")


# Far enemies hopping over mountains (Settings.mountain_hop): on, off, or with no
# word, switched.
func _command_mountain_hop(state := "") -> String:
	if state == "on" or state == "off":
		Settings.mountain_hop = state == "on"
	elif state.is_empty():
		Settings.mountain_hop = not Settings.mountain_hop
	else:
		return "mountain_hop [on|off]"
	return "far enemies hop mountains: " + ("on" if Settings.mountain_hop else "off")


func _command_held_no_contact(state := "") -> String:
	if state == "on" or state == "off":
		Settings.held_no_contact = state == "on"
	elif state.is_empty():
		Settings.held_no_contact = not Settings.held_no_contact
	else:
		return "held_no_contact [on|off]"
	return "held enemies don't strike: " + ("on" if Settings.held_no_contact else "off")


# Jumps to a later Day, with every Day's, Week's and Month's signal on the way.
func _command_set_day(day: String) -> String:
	if not day.is_valid_int() or day.to_int() <= Calendar.day:
		return "usage: set_day <a later day>"
	Calendar.skip_to(day.to_int())
	return _calendar_text()


# That many of a creature, coming in from the edge of the view.
func _command_spawn(creature_id: String, count: String) -> String:
	var raw := _find_creature(creature_id)
	if not raw.is_empty() and count.is_valid_int():
		for i in count.to_int():
			run.spawn_creature(EnemyFactory.create(raw), run._spawner.edge_position())
		return "spawned"
	return "usage: spawn <creature id> <count>, e.g. spawn griffin 5"


# Makes this the Week of that creature.
func _command_week_of(creature_id: String) -> String:
	var raw := _find_creature(creature_id)
	if run.hero == null or raw.is_empty():
		return "usage: week_of <creature id>, e.g. week_of gremlin"
	run._events.choose(raw)
	return "Week of the %s" % raw["name"]


# The AI value a Week aims at and the creatures it may draw; this Week's
# without a number.
func _command_week_value(week_text := "") -> String:
	if run.hero == null or (not week_text.is_empty() and not week_text.is_valid_int()):
		return "usage: week_value [week], e.g. week_value 12"
	var week := week_text.to_int() if not week_text.is_empty() else Calendar.week
	var limits: Array = run._events.value_range(week)
	var names: Array = run._events.candidates(week).map(func(raw: Dictionary) -> String: return raw["name"])
	return "Week %d aims at AI value %d (%d to %s): %d creatures: %s" % [week, run._events.value_for(week),
			limits[0], "any" if limits[1] == INF else str(int(limits[1])), names.size(), ", ".join(names)]


# A Month's boss of this creature with its escort, to see its outline.
func _command_spawn_boss(creature_id := "") -> String:
	var raw := _find_creature(creature_id)
	if run.hero == null or raw.is_empty():
		return "usage: spawn_boss <creature id>, e.g. spawn_boss angel"
	var upgraded := bool(raw["upgraded"])
	run._events.send_boss(raw, upgraded)
	var blows := EnemyFactory.boss_blows(raw, Calendar.curve_month(), upgraded)
	return "A %s boss approaches: %s; blows x%.2f (AI value's ratio %.2f, the Month's x%.2f); %d red stacks escorting" % [raw["name"],
			_life_text(EnemyFactory.boss_life(raw, Calendar.curve_month(), upgraded, Calendar.curve_week())),
			blows["mult"], blows["ratio"], blows["by_month"], WeekMonthEvents.escort_count(Calendar.curve_month())]


# A boss's or mini boss's Hit Points and how they came about (an answer of
# EnemyFactory.boss_life() or mini_boss_life()).
func _life_text(life: Dictionary) -> String:
	var parts: PackedStringArray = []
	var rule := String(life.get("rule", ""))
	if rule == "life":
		parts.append("by enemies.life: %.1f damage a second x %s s / danger %.2f" % [life["army_dps"], life["seconds"], life["danger"]])
	else:
		parts.append("by %s: its own %.1f x%.2f as an elite" % ["AI value" if rule == "ai_value" else "its elite bonus", life["base"], life["elite"]])
	if life.has("ratio"):
		parts.append("x%.2f AI value's ratio" % life["ratio"])
	if not is_equal_approx(float(life.get("plus", 1.0)), 1.0):
		parts.append("x%.2f Impossible+" % life["plus"])
	if not is_equal_approx(float(life.get("slow", 1.0)), 1.0):
		parts.append("x%.2f for being slow" % life["slow"])
	return "%d Hit Points %s" % [int(life.get("hit_points", 0.0)), ", ".join(parts)]


# The Week's mini bosses of this creature, as many as the difficulty sends.
func _command_spawn_mini_boss(creature_id := "") -> String:
	var raw := _find_creature(creature_id)
	if run.hero == null or raw.is_empty():
		return "usage: spawn_mini_boss <creature id>, e.g. spawn_mini_boss royal_griffin"
	var count: int = run._events.send_mini_bosses(raw)
	return "%d mighty %s approach, each %s" % [count, raw["name"],
			_life_text(EnemyFactory.mini_boss_life(raw, Calendar.curve_week()))]


# A stack of this creature: a blue one, or a red one of the count given (this
# Week's without one).
func _command_spawn_stack(creature_id := "", tier := "blue", count_text := "") -> String:
	var raw := _find_creature(creature_id)
	var week: Dictionary = run._spawner.week_creature if run.hero != null else {}
	var count: int = count_text.to_int() if count_text.is_valid_int() else run._spawner.stack_count(tier) if not week.is_empty() else 0
	var stats := EnemyFactory.create_stack(raw, tier, count, week) if not raw.is_empty() and not week.is_empty() else {}
	if stats.is_empty():
		return "usage: spawn_stack <creature id> [blue|red] [count], e.g. spawn_stack pikeman red 100"
	run.spawn_creature(stats, run._spawner.edge_position())
	return "%s of %s (%d): %d Hit Points, hits for %d" % [(stats["elite"] as String).capitalize(), raw["name"], count,
			stats["hit_points"], stats["damage"]]


# A creature's entry by id, or {} for none.
func _find_creature(creature_id: String) -> Dictionary:
	for raw: Dictionary in ContentFilter.all_creatures():
		if raw["id"] == creature_id:
			return raw
	return {}


# Stops or restarts the waves.
func _command_spawning(state: String) -> String:
	if not state in ["on", "off"]:
		return "usage: spawning on | off"
	run.set_spawning(state == "on")
	return "spawning " + state


# The overlay's Day / Week / Month line.
func _calendar_text() -> String:
	return "Day %d, Week %d, Month %d" % [Calendar.day_of_week(), Calendar.week_of_month(), Calendar.month]


# An enemy creature's abilities, or every creature that has any; with a run
# on, also what is on the Hero now and what the abilities have done so far.
func _command_enemy_abilities(creature_id := "") -> String:
	if not creature_id.is_empty():
		var names := EnemyAbilities.names(creature_id)
		return "%s: %s" % [creature_id, ", ".join(names) if not names.is_empty() else "none"]
	var creatures: Variant = JsonFile.cached_field(EnemyAbilities.PATH, "enemy_creatures")
	var lines: Array[String] = ["with abilities: " + ", ".join((creatures as Dictionary).keys())]
	if run.hero != null:
		lines.append("on the Hero: " + ", ".join(run.hero.effects.active().map(func(effect: Dictionary) -> String:
			return "%s x%d %.1fs" % [effect["name"], effect["times"], effect["left"]])))
		lines.append("on the Hero's creatures: " + ", ".join(run.allies.fighters().filter(
				func(ally: Ally) -> bool: return ally.is_afflicted()).map(func(ally: Ally) -> String:
			return "%s %s" % [ally.creature_id, ", ".join(ally.afflictions().map(
					func(effect: Dictionary) -> String: return "%s %.1fs" % [effect["name"], effect["left"]]))])))
		lines.append("hatred: %s" % [EnemyAbilities.hatred])
		lines.append("landed: %s" % [EnemyAbilities.landed])
		lines.append("landed on creatures: %s" % [EnemyAbilities.landed_creatures])
		lines.append("tally (creatures/times/amount): " + ", ".join(EnemyAbilities.tally.keys().map(func(id: String) -> String:
			var row: Dictionary = EnemyAbilities.tally[id]
			return "%s %d/%d/%.0f" % [id, row["creatures"], row["times"], row["amount"]])))
	var off: Array = (JsonFile.cached_field(EnemyAbilities.PATH, "enemy_abilities") as Dictionary).keys().filter(
			func(id: String) -> bool: return not EnemyAbilities.is_on(id))
	lines.append("off: " + (", ".join(off) if not off.is_empty() else "none"))
	lines.append("changed this session: %s" % [EnemyAbilities.overrides()])
	return "\n".join(lines)


# Switches an enemy ability, or changes one of its numbers, for this session.
func _command_enemy_ability(ability := "", key := "", value := "") -> String:
	const USAGE := "usage: enemy_ability <id|all> on|off, enemy_ability <id> <key> <number> (e.g. enemy_ability curse chance 1), enemy_ability reset"
	if ability == "reset":
		EnemyAbilities.clear_overrides()
		return "every enemy ability is as the data has it"
	if ability == "all" and key in ["on", "off"]:
		EnemyAbilities.switch_all(key == "on")
		return "every enemy ability is %s, for creatures that take the field from now on" % key
	var data := EnemyAbilities.entry(ability)
	if data.is_empty() or key.is_empty():
		return USAGE
	if key in ["on", "off"]:
		EnemyAbilities.override(ability, "off", key == "off")
		return "%s is %s, for creatures that take the field from now on" % [ability, key]
	if not value.is_valid_float() or not (data.get(key) is float or data.get(key) is int):
		return "%s has these numbers: %s" % [ability, ", ".join(data.keys().filter(
				func(name: String) -> bool: return data[name] is float or data[name] is int).map(
				func(name: String) -> String: return "%s %s" % [name, data[name]]))]
	EnemyAbilities.override(ability, key, value.to_float())
	return "%s %s is %s (the data has %s)" % [ability, key, value, data[key]]


# Leaves an enemy ability's effect on the Hero, as its blow would.
func _command_afflict(ability := "", on := "") -> String:
	if run.hero == null or EnemyAbilities.entry(ability).is_empty():
		return "usage: afflict <ability> [creatures], e.g. afflict curse (disease, aging, poison, weakness, acid_breath, binding, paralyze, fear); with 'creatures' it lands on the Hero's creatures near them"
	if on == "creatures":
		var reached: Array = EnemyAbilities.creatures_near(run.hero, run.hero.position).filter(
				func(ally: Ally) -> bool: return EnemyAbilities.afflict_creature(ally, ability))
		return "on %d of the Hero's creatures: %s" % [reached.size(), ", ".join(reached.map(
				func(ally: Ally) -> String: return ally.creature_id))]
	EnemyAbilities.afflict(run.hero, ability)
	return "on the Hero: " + ", ".join(run.hero.effects.active().map(func(effect: Dictionary) -> String:
		return String(effect["name"])))


# Hurts the Hero by that much, as a blow.
func _command_hurt(amount: String) -> String:
	if run.hero == null or not amount.is_valid_float():
		return "usage: hurt <amount>"
	run.hero.take_damage(amount.to_float())
	return "HP %.1f" % run.hero.hp


# Gives every enemy within about a screen luck and morale for seconds; above 0
# only counts with the option Enemy luck and morale on.
func _command_enemy_luck(luck: String, morale: String, seconds: String) -> String:
	if run.hero == null or not luck.is_valid_int() or not morale.is_valid_int() or not seconds.is_valid_float():
		return "usage: enemy_luck <luck> <morale> <seconds>"
	var enemies := SpatialGrid.in_radius(run.hero.position, Diplomacy.PARLEY_RADIUS)
	for creature in enemies:
		creature.change_luck(luck.to_int(), seconds.to_float())
		creature.change_morale(morale.to_int(), seconds.to_float())
	return "%d enemies: luck %s, morale %s for %s s%s" % [enemies.size(), luck, morale, seconds,
			"" if Settings.enemy_morale_luck else " (not above 0: the option is off)"]


# Adds a percent modifier to one of the Hero's stats.
func _command_stat_mod(stat: String, percent: String) -> String:
	if run.hero == null or not stat in run.hero.stats.stat_names() or not percent.is_valid_float():
		return "usage: stat_mod <stat> <percent>, e.g. stat_mod damage_mult 20"
	run.hero.stats.add_modifier(Run.DEBUG_SOURCE, stat, "percent", percent.to_float() / 100.0)
	return "%s = %.3f" % [stat, run.hero.stats.get_stat(stat)]


# Takes the stat_mod modifiers off.
func _command_stat_clear() -> String:
	if run.hero != null:
		run.hero.stats.remove_modifiers(Run.DEBUG_SOURCE)
	return "debug modifiers removed"


# Learns a spell.
func _command_give_spell(id: String) -> String:
	if run.hero == null:
		return "no run"
	if run.hero.spellbook.acquire(id):
		return "learned " + id
	var data := SpellData.find(id)
	if data.is_empty():
		return "no spell '%s'; type spells for the list" % id
	return "already known" if data["status"] == "enabled" else "%s is disabled (%s)" % [id, data["status"]]


# Raises a known spell a level.
func _command_level_spell(id: String) -> String:
	if run.hero == null or run.hero.spellbook.get_spell(id) == null:
		return "give_spell %s first" % id
	var raised := run.hero.spellbook.level_up(id)
	return "%s is %s level %d" % [id, "now" if raised else "already at", run.hero.spellbook.get_spell(id).level]


# Forgets a spell.
func _command_remove_spell(id: String) -> String:
	return "removed" if run.hero != null and run.hero.spellbook.remove(id) else "not known"


# Every enabled spell, for give_spell.
func _command_spells() -> String:
	var enabled := SpellData.all().filter(func(s: Dictionary) -> bool: return s["status"] == "enabled")
	return "can be given: " + ", ".join(enabled.map(func(s: Dictionary) -> String: return s["id"]))


# Switches between separate and shared mana.
func _command_mana_mode(mode: String) -> String:
	if run.hero == null or not run.hero.spellbook.set_mana_mode(mode):
		return "usage: mana_mode " + " | ".join(SpellManager.MANA_MODES)
	return "mana is now " + mode


# The overlay's Mana line: the mode, income and each spell's cost and rate.
func _mana_text() -> String:
	if run.hero == null:
		return "-"
	var book := run.hero.spellbook
	var text := "%s, %.1f/s" % [book.mana_mode, book.mana_per_second()]
	if book.mana_mode == "shared":
		text += ", meter %.0f" % book.shared_mana
	else:
		text += ", %d filling, %.0f%% each" % [book.filling_count(), 100.0 * book.filling_share()]
	for id: String in book.ids():
		var spell := book.get_spell(id)
		text += "\n  %s: cost %.0f, %.2f casts/s" % [id, spell.mana_cost(), spell.casts_per_second()]
	return text


# The overlay's Spells line.
func _spell_text() -> String:
	if run.hero == null:
		return "-"
	return ", ".join(run.hero.spellbook.ids().map(func(id: String) -> String:
		return "%s %d" % [id, run.hero.spellbook.get_spell(id).level]))


# The overlay's Pools line: creatures and spell effects in use and idle.
func _pool_text() -> String:
	var text := "creatures %d used, %d idle" % [run._creatures.in_use(), run._creatures.idle()]
	if run.hero != null:
		text += "; spell effects %d used, %d idle" % [
				run.hero.spellbook.effects_in_use(), run.hero.spellbook.effects_idle()]
	return text


# The overlay's Hero stats lines.
func _hero_text() -> String:
	if run.hero == null:
		return "-"
	var lines: PackedStringArray = ["HP %.0f/%.0f" % [run.hero.hp, run.hero.max_hp()]]
	for stat: String in run.hero.stats.stat_names():
		lines.append("  %s %.2f" % [stat, run.hero.stats.get_stat(stat)])
	return "\n" + "\n".join(lines)


# goal: what it is and how far along; goal met: meets it now.
func _command_goal(action := "") -> String:
	if run.hero == null:
		return "no run"
	if action == "met":
		if not run.victory_goal.is_active():
			return "no goal this run; choose one in a Tavern (or: tavern choose <id> [instead|also])"
		run.victory_goal.progress = run.victory_goal.count()
		run.victory_goal.is_met = true
		run.victory_goal.met.emit()
		return "met"
	var mode: String = run.victory_goal.goal.get("mode", "")
	return "%s%s" % [run.victory_goal.progress_text(), "" if mode == "" else " (%s)" % mode]


# tavern: what is on offer and chosen for the next run; tavern reroll draws anew
# (free); tavern choose <id> [instead|also] picks any goal; tavern clear drops it.
func _command_tavern(action := "", goal_id := "", mode := TavernGoals.INSTEAD) -> String:
	match action:
		"reroll":
			SaveData.set_tavern_offers(TavernGoals.draw(TavernGoals.offers()))
		"choose":
			if TavernGoals.find(goal_id).is_empty():
				return "no goal '%s'; ids are in tavern.json" % goal_id
			if not mode in TavernGoals.MODES:
				return "mode is instead or also"
			SaveData.set_tavern_goal(goal_id, mode)
		"clear":
			SaveData.set_tavern_goal("", TavernGoals.INSTEAD)
		"":
			pass
		_:
			return "tavern [reroll | choose <id> [instead|also] | clear]"
	var chosen := TavernGoals.chosen()
	return "offers: %s; next run: %s" % [", ".join(PackedStringArray(TavernGoals.offers())),
			"none" if chosen.is_empty() else "%s (%s)" % [chosen["id"], chosen["mode"]]]


# The places on the map standing on each other's ground; there should be none.
func _command_place_overlaps() -> String:
	var pairs: Array = run.map_objects.overlapping()
	if pairs.is_empty():
		return "No places overlap (%d on the map)" % run.map_objects.sites.size()
	var lines: PackedStringArray = []
	for pair: Array in pairs:
		lines.append("%s at %s and %s at %s" % [pair[0].entry["id"], pair[0].position, pair[1].entry["id"], pair[1].position])
	return "%d overlap: %s" % [pairs.size(), "; ".join(lines)]


# Enemies off screen updated every n frames (enemy_behavior.far_every_frames),
# until balance.json is read again.
func _command_far_every(frames: String) -> String:
	if not frames.is_valid_int() or frames.to_int() < 1:
		return "usage: far_every <frames, 1 or more>"
	var rules := CreatureBehavior.rules()
	rules["far_every_frames"] = frames.to_int()
	return "enemies past %d px off screen updated every %d frames; %d enemies driven" % [
			int(rules.get("far_margin", 0)), frames.to_int(), run._driver.count()]


# Pandora's horde stacks (spawner.pandora.stacks): the chances at the Hero's pace now.
func _command_horde_stacks() -> String:
	var spawner: Spawner = run._spawner
	return "%.1f defeated a second%s: each of the horde's creatures a stack: blue %.1f%%, red %.1f%%; stacks x%.2f size, x%.2f damage" % [
			spawner.defeat_pace(), "" if spawner.pandora else " (Pandora's Box not open)",
			100.0 * spawner.horde_stack_chance("blue"), 100.0 * spawner.horde_stack_chance("red"),
			spawner.horde_growth("size"), spawner.horde_growth("damage")]


# Options' Run music: switches it ("combat" or "terrain") and tells what plays.
func _command_run_music(choice: String = "") -> String:
	if not choice.is_empty():
		Settings.run_music = choice
		run.music.follow_run_music()
	return "Run music: %s, playing %s (Hero on %s)" % [Settings.run_music, run.music._run_music,
			run.map.terrain_of(run.map.cell_at(run.hero.position))]
