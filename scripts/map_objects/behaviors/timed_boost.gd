extends MapObjectBehavior
## A boost on the Hero for some Days, once: the Sanctuary (no damage taken),
## the Magic Well (more mana) and the Stables (faster riding). "stat" is a
## StatBlock stat raised by "percent", or "invulnerable". No window: text
## (with %d for the Days) rises over the map, and fade_text when the boost
## runs out. Visiting another place of the same kind while it lasts starts its
## Days again, unless what it gives is worse than what lasts: that stays then,
## with its own Days. With warn_text (%d for the seconds
## left) and warn_seconds, that is said shortly before it runs out: the
## Sanctuary's warning.
## "points" in place of "percent" adds that many points flat. With
## "stats_by_weekday" (seven lists of stats, for the Week's Days 1 to 7) in
## place of "stat", each stat of the Day's list is raised: the Idol of Fortune
## (Luck on Days 1, 3 and 5, Morale on 2, 4 and 6, both on 7). "stats" raises
## every stat of its list at once (the Rally Flag's Morale and Luck).
## In place of "points": "points_by_weekday" (seven numbers, the Temple's +2
## on Day 7) or "points_choices" (one picked per visit, the Fountain of
## Fortune's -1 to +3). text names the stats with {stats} and the points, signed,
## with {points}. "regen" {per_second, seconds} heals the Hero that many HP a
## second for a while (wasted at full HP, as hp_regen); "slow" {percent, seconds} slows the Hero's riding by that share for a few
## seconds after it (the Swan Pond's rest). "refresh_weeks" [low, high]: a used
## place is ready again that many Weeks later, rolled per visit.


static func problems(effect: Dictionary) -> PackedStringArray:
	var result := PackedStringArray()
	for field: String in ["days", "text"]:
		if not effect.has(field):
			result.append("needs '%s'" % field)
	var stat_fields := ["stat", "stats", "stats_by_weekday"].filter(
			func(field: String) -> bool: return effect.has(field))
	if stat_fields.size() != 1:
		result.append(UIText.t("needs one of 'stat', 'stats' or 'stats_by_weekday'"))
	if effect.has("stats_by_weekday") and effect["stats_by_weekday"].size() != Calendar.DAYS_PER_WEEK:
		result.append(UIText.t("stats_by_weekday: one list for each Day of the Week"))
	if effect.has("points_by_weekday") and effect["points_by_weekday"].size() != Calendar.DAYS_PER_WEEK:
		result.append(UIText.t("points_by_weekday: one number for each Day of the Week"))
	if effect.has("points_choices") and effect["points_choices"].is_empty():
		result.append(UIText.t("points_choices: at least one number"))
	var amount_fields := ["percent", "points", "points_by_weekday", "points_choices"].filter(
			func(field: String) -> bool: return effect.has(field))
	if effect.get("stat", "") != "invulnerable" and amount_fields.is_empty():
		result.append(UIText.t("needs 'percent' or points for a stat other than invulnerable"))
	if amount_fields.size() > 1:
		result.append(UIText.t("one of 'percent', 'points', 'points_by_weekday' or 'points_choices', not more"))
	if effect.has("warn_text") != effect.has("warn_seconds"):
		result.append(UIText.t("warn_text and warn_seconds go together"))
	if effect.has("refresh") and effect.has("refresh_weeks"):
		result.append(UIText.t("'refresh' or 'refresh_weeks', not both"))
	var weeks_problem := refresh_weeks_problem(effect)
	if not weeks_problem.is_empty():
		result.append(weeks_problem)
	return result


# Puts the boost (and any regen or slow) on the Hero for its Days and says so.
func visit(site: MapSite) -> Dictionary:
	var effect: Dictionary = site.entry["effect"]
	var stats: Array = [effect["stat"]] if effect.has("stat") \
			else effect["stats"] if effect.has("stats") \
			else effect["stats_by_weekday"][Calendar.day_of_week() - 1]
	var flat := effect.has("points") or effect.has("points_by_weekday") or effect.has("points_choices")
	var amount := float(_points(site)) if flat else float(effect.get("percent", 0.0))
	var source := "map_object/" + String(site.entry["id"])
	var better_stays := false
	for i in stats.size():
		# One source a stat, so each can be set again; only the first speaks. Where
		# the Day picks the stats the source names its own, so another Day's boost
		# doesn't take it off.
		var own_source := source + "/" + String(stats[i]) if effect.has("stats_by_weekday") \
				else source if i == 0 else "%s/%d" % [source, i]
		if manager.boost_amount(own_source) > amount:
			better_stays = true
			continue
		manager.boost(own_source, stats[i], amount,
				float(effect["days"]) * Calendar.day_seconds(), effect.get("fade_text", "") if i == 0 else "",
				effect.get("warn_text", "") if i == 0 else "", float(effect.get("warn_seconds", 0.0)),
				"flat" if flat else "percent")
	if flat and not better_stays:
		for stat: String in stats:
			manager.show_stat_change(stat, int(amount))
	if effect.has("regen"):
		manager.boost(source + "/regen", "hp_regen", float(effect["regen"]["per_second"]),
				float(effect["regen"]["seconds"]), "", "", 0.0, "flat")
	if effect.has("slow"):
		manager.boost(source + "/slow", "move_speed", -float(effect["slow"]["percent"]),
				float(effect["slow"]["seconds"]))
	var text: String = effect["text"]
	var names := " and ".join(stats.map(func(stat: String) -> String: return stat.capitalize()))
	text = text.replace("{stats}", names).replace("{points}", "%+d" % int(amount))
	if better_stays:
		text = UIText.t("%s: the better blessing you have stays.") % site.entry["name"]
	manager.announce.call(text % int(effect["days"]) if "%d" in text else text)
	site.use_up()
	if effect.has("refresh_weeks"):
		site.state["ready_week"] = Calendar.week + refresh_weeks(site)
	return {}


# The flat points of this visit: points, the Day's points_by_weekday, or one of
# points_choices rolled by the run's seed.
func _points(site: MapSite) -> int:
	var effect: Dictionary = site.entry["effect"]
	if effect.has("points_by_weekday"):
		return int(effect["points_by_weekday"][Calendar.day_of_week() - 1])
	if effect.has("points_choices"):
		var choices: Array = effect["points_choices"]
		var pick := mini(int(manager.roll(site.number, "points%d" % site.refills) * choices.size()), choices.size() - 1)
		return int(choices[pick])
	return int(effect["points"])
