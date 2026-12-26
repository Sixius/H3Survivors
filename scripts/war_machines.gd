class_name WarMachines
extends RefCounted
## The Blacksmith's war machines: bought in a Town for the next run only (one of
## each), used up when a run starts. Bought during a run (the War Machine
## Factory on the map, with the run's Hero given), they ride along in that run
## at once instead. They need no skill: the Ballista and the
## Catapult are weaker without Artillery or Ballistics, the First Aid Tent and
## the Ammo Cart add their stats (effects). What is sold is in buildings.json.
## The Weaponsmith on the map sells a second of each in a
## run (most 2), always, into the second slot (a Blacksmith
## still sells the first beside it; Hero.second_war_machines): a second Tent or Cart adds its stats again, a second Ballista
## rides on the Hero's other side, a second Catapult sets up one more. It is not
## sold while the Hero's Ballistics gives as many without it.
## Every buy can be undone for all it cost. Two tick boxes
## per war machine, both off at first: bought again each time New Game opens, and
## shown on New Game with a tick or cross for bought (OPTIONS).

const SOURCE := "war_machine"
## The order of the Hero screen's war machine boxes, as in HoMM3.
const ORDER: Array[String] = ["ballista", "ammo_cart", "first_aid_tent", "catapult"]
const ONE_RUN := "Bought at a Blacksmith: rides with you for one run."
## The Blacksmith's tick boxes for each war machine, kept in the save:
## autobuy: bought for the next run whenever New Game opens, if it can be paid;
## in_new_run: shown on New Game, where it is bought or undone.
const OPTIONS: Array[String] = ["autobuy", "in_new_run"]
## In place of the game's text, which names one war machine for each Town.
const DESCRIPTION := "Sells a {First Aid Tent}, an {Ammo Cart}, a {Ballista} and a {Catapult}. Each rides with you for your {next run only}."


## One Ballista bolt's or Field Catapult stone's damage: roll times the Hero's
## Attack + 1, by the machine's own Attack plus the Hero's against the enemy's
## Defense. The shooting bonuses count as for shooting creatures, but Archery's
## doesn't, except for archers (archery: a taken castle's towers).
static func shot_damage(hero: Hero, machine_attack: float, enemy_defense: float, roll: int, archery := false) -> float:
	var hero_attack := hero.stats.get_stat("attack")
	var shooting := hero.stats.get_stat("ranged_damage_mult") if archery \
			else hero.stats.get_stat_without("ranged_damage_mult", "skill_archery")
	return maxf(roll * (hero_attack + 1.0) * AllyManager.damage_bonus(machine_attack + hero_attack - enemy_defense) * shooting, 1.0)


## Each sold, as {id, name, cost, description, effects}, in the shop's order.
static func sold() -> Array:
	var list: Variant = JsonFile.load_field(TownRules.path, "war_machines")
	return list if list is Array else []


## The shop's entry for a war machine, or {} when it isn't sold.
static func find(id: String) -> Dictionary:
	for entry: Dictionary in sold():
		if entry["id"] == id:
			return entry
	return {}


## Whether a built building in the Town opens the Blacksmith's shop.
static func opens_shop(town_id: String, building_id: String) -> bool:
	return TownRules.building(town_id, building_id).get("war_machines", false) \
			and TownRules.is_built(town_id, building_id)


## "bought" (waiting for the next run; with a run's Hero, riding with them
## now: a Blacksmith's slot, most 1, filled by one not bought at a Weaponsmith,
## Artillery's Ballista counted; a Weaponsmith's, most 2, by one bought there or
## two of them), "no_use" (a Weaponsmith's Catapult that would add none),
## "available" or "unaffordable".
static func status(id: String, hero: Hero = null, most := 1) -> String:
	var have := owned(id, hero) if hero != null else SaveData.war_machines().count(id)
	var second := hero.second_war_machines.count(id) if hero != null else 0
	if (have >= most or second > 0) if most > 1 else have - second >= most:
		return "bought"
	if most > 1 and id == "catapult" and hero != null and not SiegeCatapults.more_would_help(hero):
		return "no_use"
	return "unaffordable" if not TownRules.missing_resources(find(id).get("cost", {})).is_empty() else "available"


## How many of a war machine ride with the run's Hero: those brought or bought,
## and the Ballista that Artillery brings (the map's
## Blacksmith doesn't sell what the Hero has). Artillery's Ballista is the one
## already brought, if there is one, except for a Ballista specialist, who has
## both; one from the Weaponsmith rides beside it.
static func owned(id: String, hero: Hero) -> int:
	var count := hero.war_machines.count(id)
	if id == "ballista" and hero.skills.level("artillery") > 0:
		count = count + 1 if "ballista" in hero.skills.specialty_war_machines() \
				else maxi(count, 1 + hero.second_war_machines.count(id))
	return count


## A Hero who starts with Artillery's Ballista gets back what a Ballista bought
## for the run cost; so does a Ballista specialist, who
## rides with two either way. Returns the war machines left
## to bring, and the refund's cost ({} for none).
static func refund_own(hero: Hero, taken: Array) -> Array:
	var cost := {}
	if "ballista" in taken and hero.skills.level("artillery") > 0:
		taken = taken.duplicate()
		taken.erase("ballista")
		cost = find("ballista").get("cost", {})
		for resource: String in cost:
			SaveData.add_resource(resource, int(cost[resource]))
	return [taken, cost]


## Pays for a war machine for the next run; with a run's Hero, for this run,
## riding along at once. False, and nothing changes, if it isn't sold, most are
## bought already or it can't be paid.
static func buy(id: String, hero: Hero = null, most := 1) -> bool:
	if find(id).is_empty() or status(id, hero, most) != "available":
		return false
	if hero == null:
		SaveData.add_war_machine(id, find(id)["cost"])
		return true
	var cost: Dictionary = find(id)["cost"]
	for resource: String in cost:
		SaveData.add_resource(resource, -int(cost[resource]))
	equip(hero, hero.war_machines + [id])
	if most > 1:
		hero.second_war_machines.append(id)
	return true


## The war machines a Hero takes into a run, with those of their specialties:
## their stats go on, and the Ballista and Catapult look at Hero.war_machines.
static func equip(hero: Hero, ids: Array) -> void:
	hero.stats.remove_modifiers(SOURCE)
	hero.war_machines.clear()
	for id: String in ids + hero.skills.specialty_war_machines().filter(func(own: String) -> bool: return not own in ids):
		var entry := find(id)
		if entry.is_empty() or hero.war_machines.count(id) >= 2:
			continue
		hero.war_machines.append(id)
		for effect: Dictionary in entry["effects"]:
			hero.stats.add_modifier(SOURCE, effect["stat"], effect["kind"], float(effect["value"]))


## Takes back a war machine bought, giving back all it cost: for the next run;
## with a run's Hero, one riding with them now (the caller knows it was bought,
## not a specialty's). False, and nothing changes, if there is none to take back.
static func undo(id: String, hero: Hero = null) -> bool:
	var entry := find(id)
	if entry.is_empty():
		return false
	if hero == null:
		return SaveData.refund_war_machine(id, entry["cost"])
	if not id in hero.war_machines:
		return false
	for resource: String in entry["cost"]:
		SaveData.add_resource(resource, int(entry["cost"][resource]))
	var kept := hero.war_machines.duplicate()
	kept.erase(id)
	equip(hero, kept)
	if hero.second_war_machines.count(id) > hero.war_machines.count(id):
		hero.second_war_machines.erase(id)
	return true


## Buys for the next run each war machine ticked for autobuy, not bought yet and
## affordable, in the shop's order. Nothing while no Town has a Blacksmith (after
## a Prestige the ticks stay, and only the shop could clear them). Returns the
## ids bought.
static func autobuy() -> Array[String]:
	var bought: Array[String] = []
	if not TownRules.town_ids().any(func(town_id: String) -> bool: return opens_shop(town_id, "blacksmith")):
		return bought
	for entry: Dictionary in sold():
		var id: String = entry["id"]
		if SaveData.war_machine_option(id, "autobuy") and buy(id):
			bought.append(id)
	return bought


## The ids of the war machines ticked to show on New Game, in the shop's order.
static func in_new_run() -> Array[String]:
	var shown: Array[String] = []
	for entry: Dictionary in sold():
		if SaveData.war_machine_option(entry["id"], "in_new_run"):
			shown.append(entry["id"])
	return shown
