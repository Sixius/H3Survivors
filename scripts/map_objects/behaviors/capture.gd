extends MapObjectBehavior
## A mine: the Hero stays within reach while the ring fills, and it drains back
## slowly while they are away. Once full, it is theirs for the run, and each one
## held adds run_bonus of the run's total of its resource when the run ends.
## A click from afar (Ultimate Scouting) fills the ring as the Hero's presence
## does, until the mine is taken or off the screen.
## With an ambush (the Gold Mine), its guards jump out of the door on capture.


static func problems(effect: Dictionary) -> PackedStringArray:
	var result := PackedStringArray()
	for field: String in ["seconds", "drain", "resource", "run_bonus", "text"]:
		if not effect.has(field):
			result.append("needs '%s'" % field)
	var ambush: Variant = effect.get("ambush")
	if ambush is Dictionary and int(ambush["count"][0]) > int(ambush["count"][1]):
		result.append(UIText.t("ambush count runs high to low"))
	return result


# Fills the ring while the Hero is near (faster with Intelligence) and drains it
# while away; once full the mine is theirs, and its guards may jump out.
func update(site: MapSite, near: bool, delta: float) -> void:
	site.flagged = true
	if site.state.get("called", false):
		if manager.on_screen(site):
			near = true
		else:
			site.state.erase("called")
	var effect: Dictionary = site.entry["effect"]
	var rate := 1.0 / maxf(effect["seconds"], 0.001) * delta
	# Intelligence raises the flag faster; it sinks as fast as ever.
	var rise := rate * (manager.hero.stats.get_stat("interact_speed") if manager.hero != null else 1.0)
	site.set_progress(site.progress + rise if near else site.progress - rate * effect["drain"])
	if site.progress >= 1.0:
		site.set_owned()
		site.use_up()
		if site.entry.has("sound"):
			AudioDB.play_sfx(site.entry["sound"])
		var ambush: Variant = effect.get("ambush")
		if ambush is Dictionary and spring_ambush(site, ambush) > 0:
			manager.announce.call(ambush.get("text", effect["text"]) + _specialty_note(effect))
		else:
			manager.announce.call(effect["text"] + _specialty_note(effect))


## Clicked from afar: its flag starts to rise.
func called(site: MapSite) -> void:
	site.state["called"] = true


## Puts the ambush's creatures on the map, each jumping out of the place's door
## to a spot round it on the Hero's side. They hit and shoot as the waves' do on
## the difficulty. Returns how many came out.
func spring_ambush(site: MapSite, ambush: Dictionary) -> int:
	if manager.spawn.is_null():
		return 0
	var raw := {}
	for creature: Dictionary in ContentFilter.all_creatures():
		if creature["id"] == ambush["creature"]:
			raw = creature
	if raw.is_empty():
		return 0
	var key := "ambush/%d" % site.number
	var low := int(ambush["count"][0])
	var count := low + mini(int(manager.roll(0, key) * (int(ambush["count"][1]) - low + 1)),
			int(ambush["count"][1]) - low)
	var toward := Vector2.DOWN
	if manager.hero != null and not manager.hero.position.is_equal_approx(site.position):
		toward = site.position.direction_to(manager.hero.position)
	var spread := float(ambush["spread"])
	var came := 0
	for i in count:
		# A fan facing the Hero, a little uneven so they don't land in a row.
		var fan := lerpf(-1.1, 1.1, (i + 0.5) / count) + (manager.roll(i + 1, key) - 0.5) * 0.4
		var far := spread * lerpf(0.7, 1.2, manager.roll(i + 101, key))
		var landing := site.position + Vector2.from_angle(toward.angle() + fan) * far
		landing = _clear_of_hero(landing, float(ambush.get("hero_gap", 0.0)), toward)
		var stats := EnemyFactory.create(raw)
		EnemyFactory.join_crowd(stats)
		var creature: Creature = manager.spawn.call(stats, site.position)
		if creature == null:
			continue
		came += 1
		creature.behavior = AmbushHopBehavior.new(creature, landing, float(ambush["hop_height"]),
				float(ambush["hop_seconds"]))
	return came


# Pushed out to gap from the Hero when it would land nearer (the ambush landed too close).
func _clear_of_hero(landing: Vector2, gap: float, toward: Vector2) -> Vector2:
	if manager.hero == null or gap <= 0.0:
		return landing
	var off := landing - manager.hero.position
	if off.length() >= gap:
		return landing
	var way := off.normalized() if off.length() > 0.5 else -toward
	return manager.hero.position + way * gap


# What a mine specialty (Elleshar's Intelligence) makes of this mine's share, said
# after the mine's own text; "" without one.
func _specialty_note(effect: Dictionary) -> String:
	var mult := _mine_mult()
	if mult <= 1.0:
		return ""
	return ". " + UIText.t("Your specialty makes it %d%%.") % roundi(float(effect["run_bonus"]) * mult * 100.0)


# What the Hero's specialty multiplies a mine's share by.
func _mine_mult() -> float:
	return manager.hero.skills.mine_mult() if manager != null and manager.hero != null else 1.0


# Each mine held adds its run_bonus share of the run's total of its resource,
# more with a mine specialty (as the Hero's level is when the run ends).
func run_bonus(sites: Array[MapSite], collected: Dictionary) -> Dictionary:
	var bonus := {}
	var mult := _mine_mult()
	for site in sites:
		if site.owned:
			var effect: Dictionary = site.entry["effect"]
			var resource: String = effect["resource"]
			bonus[resource] = float(bonus.get(resource, 0.0)) + effect["run_bonus"] * mult
	for resource: String in bonus:
		bonus[resource] = roundi(int(collected.get(resource, 0)) * bonus[resource])
	return bonus
