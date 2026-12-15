class_name Scouting
extends RefCounted
## Ultimate Scouting (visit_by_click): a click on something on the screen visits
## or takes it from afar. Chests, artifacts and resource piles go before the
## place they lie by; Experience isn't clicked, its range is pickup_radius.


## A click on the map at a point. finds: those with take_at(at, slack), asked in
## turn. True when the click was used.
static func click(hero: Hero, at: Vector2, finds: Array, places: MapObjectManager) -> bool:
	if hero == null or not hero.is_alive() or hero.stats.get_stat("visit_by_click") <= 0.0:
		return false
	var slack := float(JsonFile.cached_field(SpellManager.BALANCE_PATH, "skills")["scouting"]["click_slack"])
	return finds.any(func(find: Variant) -> bool: return find.take_at(at, slack)) or places.call_at(at, slack)
