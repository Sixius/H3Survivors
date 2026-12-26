class_name AllyTargeting
extends RefCounted
## Whom one of the Hero's stacks (Ally) goes for: the enemy an attacker or a
## shooter strikes next (pick), and the one a defender stands against
## (pick_threat). The numbers are balance.json's allies.

## Whether an enemy (which may have been freed) is still on the field and alive.
static func alive(enemy: Variant) -> bool:
	return is_instance_valid(enemy) and (enemy as Creature).is_inside_tree() and (enemy as Creature).is_alive()


## Whether enemy lives and is still the creature that had that serial: a pooled
## one may have come back as another.
static func same(enemy: Variant, serial: int) -> bool:
	return alive(enemy) and (enemy as Creature).serial == serial


## Whether ally's enemy is still one to go after, within reach of the Hero.
## Pooled enemies are reused, so a dead or distant one is let go.
static func worth_chasing(ally: Ally, creature: Creature, reach: float) -> bool:
	return creature != null and creature.is_inside_tree() and creature.is_alive() \
			and creature.position.distance_to(ally.hero().position) <= reach and not walled_off(ally, creature)


## Whether enemy stands behind the enemy castle's walls while the Hero's flyers
## stay outside them (AllyManager.flyers_wait): a flyer then leaves it alone.
## Shooters shoot over the walls from beside the Hero, so not for them.
static func walled_off(ally: Ally, enemy: Creature) -> bool:
	if ally.role == "support" or not ally.is_flying():
		return false
	var map := ally.hero().map
	return map != null and map.siege_ground != null and map.siege_ground.is_inside(enemy.position) \
			and ally.manager().flyers_wait.call()


## An attacker's next enemy, within reach of the Hero.
static func pick_prey(ally: Ally, reach: float) -> Creature:
	var near := SpatialGrid.in_radius(ally.hero().position, reach)
	if ally.is_flying():
		near = near.filter(func(enemy: Creature) -> bool: return not walled_off(ally, enemy))
	return pick(ally, near, ally.position, reach)


## The enemies other allies and guests are after that their next blow will fell.
static func felled_by_others(ally: Ally) -> Array[Creature]:
	var result: Array[Creature] = []
	for other in ally.manager().fighters():
		var prey := other.target
		if other != ally and prey != null and is_instance_valid(prey) and prey.is_alive() \
				and other.expected_blow(prey) >= prey.hp:
			result.append(prey)
	return result


## The enemies the other attackers and shooters, guests too, are after. One a
## defender guards against is not taken: defenders hold, the others slay what
## they hold.
static func taken(ally: Ally) -> Array[Creature]:
	var result: Array[Creature] = []
	for other in ally.manager().fighters():
		if other != ally and other.target != null and other.role != "defender":
			result.append(other.target)
	return result


## The candidate nearest to from, where one another ally is after counts as
## penalty farther, so several allies spread over the enemies instead of all
## striking the same one. One standing near another ally's enemy counts a little
## farther too (allies.hunt_apart), so they don't all hunt the same way and
## bunch up. One that another ally's next blow, or the shots
## flying at it, will fell counts allies.overkill.penalty farther still, so
## strong stacks near a weak enemy go for different ones.
## A shooter also counts allies.shot_at_penalty farther for each shot of
## another's flying at it, so shooters lean a little toward different enemies
## when there are several. A creature bank's guard counts
## up to allies.bank_pull.pull nearer, the nearer the Hero is to its bank.
## For an attacker or shooter, one a stack has stopped counts
## allies.defend.held_first nearer, and one closing on the Hero up to
## allies.hero_threat.pull nearer, others hunting near it notwithstanding
## (the crowd round the Hero was left to them). One within
## allies.hero_threat.all_within of the Hero is everyone's, however many are on
## it already, unless it is a boss or a bordered stack. For an attacker the
## strongest of the candidates counts allies.strong_first.pull nearer, the
## others by their share of its Hit Points (attackers go for
## the stronger enemies first). A flyer goes first for one it can strike from
## where it stands, then for one a slide away, others on it or not, and only then
## flies to one further off (at_hand_pull). for_shot: it is
## picked for a shot about to leave, so a beam shooter also weighs what its beam
## would do (_best_aim).
static func pick(ally: Ally, candidates: Array[Creature], from: Vector2, penalty: float, for_shot := false) -> Creature:
	# None or one: nothing to weigh up.
	if candidates.size() <= 1:
		return candidates[0] if not candidates.is_empty() else null
	var hero := ally.hero()
	var manager := ally.manager()
	var others := taken(ally)
	var felled := felled_by_others(ally)
	var overkill := float(AllyManager.rules().get("overkill", {}).get("penalty", 0.0))
	var taken_mult := float(AllyManager.rules().get("taken_mult", 1.0))
	var apart: Dictionary = AllyManager.rules().get("hunt_apart", {})
	var within := float(apart.get("within", 0.0))
	var shot_at := float(AllyManager.rules().get("shot_at_penalty", 0.0)) if ally.role == "support" else 0.0
	var bank_pull: Dictionary = AllyManager.rules().get("bank_pull", {})
	# Attackers and shooters strike a stopped enemy first, before its hold breaks.
	var held_first := float(AllyManager.rules()["defend"]["held_first"]) if ally.role != "defender" else 0.0
	var threat_within := float(AllyManager.rules().get("hero_threat", {}).get("within", 0.0))
	var all_within := float(AllyManager.rules().get("hero_threat", {}).get("all_within", 0.0))
	# The strongest an attacker may choose: the others count by their share of it.
	var top := 0.0
	if ally.role == "attacker":
		for creature in candidates:
			top = maxf(top, creature.max_hp)
	var aims := for_shot and aims_beam(ally)
	var scores: Array[float] = []
	var best: Creature = null
	var best_score := INF
	for creature in candidates:
		# Each ally already on it counts again, times allies.taken_mult, so even
		# strong enemies, stacks and bosses don't draw them all.
		var score := from.distance_to(creature.position)
		var at_hand := at_hand_pull(ally, creature)
		if at_hand > 0.0:
			score -= at_hand
		elif creature.is_guarded() or creature.position.distance_to(hero.position) >= all_within:
			score += penalty * taken_mult * others.count(creature) - guarded_pull(ally, creature)
		if creature in felled or manager.doomed(creature):
			score += overkill
		if shot_at > 0.0:
			score += shot_at * manager.shots_at(creature, ally)
		if not bank_pull.is_empty() and creature.behavior is BankGuardBehavior:
			score -= _bank_pull(hero, bank_pull, (creature.behavior as BankGuardBehavior).bank)
		if held_first > 0.0 and creature.held_by_allies():
			score -= held_first
		var threat := hero_threat(ally, creature)
		score -= threat + strong_pull(ally, creature, top)
		# Not kept off the crowd at the Hero by the others fighting it.
		if within > 0.0 and at_hand <= 0.0 and not creature in others \
				and (threat <= 0.0 or creature.position.distance_to(hero.position) >= threat_within):
			for other in others:
				var gap := creature.position.distance_to(other.position)
				if gap < within:
					score += float(apart["penalty"]) * (1.0 - gap / within)
		if aims:
			scores.append(score)
		if score < best_score:
			best = creature
			best_score = score
	return _best_aim(ally, candidates, scores, from) if aims else best


## Whether a shooter weighs up what its beam would do (allies.beam_shooters, and rays).
static func aims_beam(ally: Ally) -> bool:
	return aims_line(ally) or ally.creature_id in AllyManager.rules()["beam_shooters"]


## Whether a shooter's shot strikes all on its way (the Arch Mage's ray): it then
## picks its enemy anew for every shot, for the best line.
static func aims_line(ally: Ally) -> bool:
	return "ray" in AllyAbilities.of(ally.creature_id)


# Of the best few candidates by their scores (allies.beam_aim.candidates), the one
# with the lowest score once aim_pull is taken off. The first of them wins a tie.
static func _best_aim(ally: Ally, candidates: Array[Creature], scores: Array[float], from: Vector2) -> Creature:
	var order := range(candidates.size())
	order.sort_custom(func(a: int, b: int) -> bool: return scores[a] < scores[b] or (scores[a] == scores[b] and a < b))
	var best: Creature = null
	var best_score := INF
	for i: int in order.slice(0, int(AllyManager.rules()["beam_aim"]["candidates"])):
		var score := scores[i] - aim_pull(ally, candidates[i], from)
		if score < best_score:
			best = candidates[i]
			best_score = score
	return best


## How much nearer an enemy counts to a beam shooter about to shoot from there
## (allies.beam_aim). A ray: line_pull for each other enemy it would strike on its
## way, line_most of them at most. Another beam: waste_pull when the enemy has the
## Hit Points to take the whole shot, and its share of that when it has fewer.
static func aim_pull(ally: Ally, enemy: Creature, from: Vector2) -> float:
	var rules: Dictionary = AllyManager.rules()["beam_aim"]
	if not aims_line(ally):
		return float(rules["waste_pull"]) * clampf(enemy.hp / maxf(ally.expected_blow(enemy), 0.001), 0.0, 1.0)
	# The line it would draw, from where its art lets the ray go.
	var height := float(AllyManager.rules()["shot_height"])
	var launch := ShotArt.launch(ally.sprite, from, enemy.position, height)
	var line := ShotArt.ray_line(launch["from"], launch["lift"], enemy.position,
			ShotArt.middle_height(enemy, height), ally.shoot_range())
	var struck := 0
	for other in SpatialGrid.across_bodies(line[0], line[1], float(AllyAbilities.entry("ray")["width"]) * 2.0):
		struck += int(other != enemy and other.is_alive())
	return float(rules["line_pull"]) * mini(struck, int(rules["line_most"]))


## How much nearer an enemy counts to an attacker or shooter choosing whom to
## strike for being close to the Hero (allies.hero_threat): its pull at the
## Hero, falling to 0 at within pixels. 0 for defenders, who guard anyway.
static func hero_threat(ally: Ally, enemy: Creature) -> float:
	var rules: Dictionary = AllyManager.rules().get("hero_threat", {})
	if ally.role == "defender" or rules.is_empty() or enemy == null:
		return 0.0
	var within := float(rules["within"])
	if within <= 0.0:
		return 0.0
	return float(rules["pull"]) * clampf(1.0 - enemy.position.distance_to(ally.hero().position) / within, 0.0, 1.0)


## How much nearer an enemy counts to an attacker for being strong
## (allies.strong_first): pull pixels for one with top full Hit Points (a
## stack's whole count), the strongest it chooses among, and its share of that
## for a weaker one. 0 for defenders and shooters.
static func strong_pull(ally: Ally, enemy: Creature, top: float) -> float:
	var rules: Dictionary = AllyManager.rules().get("strong_first", {})
	if ally.role != "attacker" or rules.is_empty() or top <= 0.0 or enemy == null:
		return 0.0
	return float(rules["pull"]) * minf(enemy.max_hp / top, 1.0)


## How much nearer an enemy counts to a flyer for being at hand: allies.stand_pull
## when its blow reaches it from where it stands, allies.slide_pull when it is a
## slide away. 0 for those on foot and shooters.
static func at_hand_pull(ally: Ally, enemy: Creature) -> float:
	if ally.role == "support" or not ally.is_flying():
		return 0.0
	var rules := AllyManager.rules()
	var room := gap(ally, enemy)
	if room <= float(rules["melee_reach"]):
		return float(rules["stand_pull"])
	return float(rules["slide_pull"]) if room <= float(rules["slide_distance"]) else 0.0


## How much nearer a boss or a bordered stack counts to a flyer from afar: as much
## as one at hand, so weak ones beside it don't keep it from the strong.
static func guarded_pull(ally: Ally, enemy: Creature) -> float:
	if ally.role != "attacker" or not ally.is_flying() or not enemy.is_guarded():
		return 0.0
	return float(AllyManager.rules()["stand_pull"])


## The room between a stack and an enemy, body to body; INF without a living one.
static func gap(ally: Ally, enemy: Creature) -> float:
	if not alive(enemy):
		return INF
	return ally.position.distance_to(enemy.position) - ally.radius - enemy.radius


## The enemy a defender guards against: of those within guard_radius of the
## Hero, the one that would reach them soonest at its own pace, measured to
## where the Hero will be allies.guard.look_ahead seconds on, so those they ride
## into count sooner than those they ride away from. Seconds are added for one
## it can't stop (unheld_seconds) and for one on the side another defender
## guards (apart_seconds, fading over defender_spread), and taken off for one on
## the side the crowd presses from (crowd_seconds) and for the one it guards
## against already (switch_seconds), so it doesn't turn back and forth. Those it
## can't touch (flyers overhead) and those another stack has stopped are left.
static func pick_threat(ally: Ally) -> Creature:
	var hero := ally.hero()
	var manager := ally.manager()
	var rules := AllyManager.rules()
	var guard: Dictionary = rules["guard"]
	var holds: Dictionary = rules["defend"]
	var hero_at := hero.position
	if hero.moving_for() > 0.0:
		hero_at += hero.facing * hero.stats.get_stat("move_speed") * float(guard["look_ahead"])
	var guarded: Array[Creature] = []
	for other in manager.fighters():
		if other != ally and other.role == "defender" and alive(other.target):
			guarded.append(other.target)
	var crowd := manager.crowd_heading()
	var full := ally.defend()
	var spread := float(rules["defender_spread"])
	var own_reach: float = ally.radius + float(rules["slow_reach"]) + float(holds["zone"])
	var best: Creature = null
	var best_score := INF
	for enemy in SpatialGrid.in_radius(hero.position, rules["guard_radius"]):
		if not enemy.is_alive() or (enemy.airborne and not ally.is_flying()) or walled_off(ally, enemy):
			continue
		var apart := enemy.position - hero.position
		var score := 0.0
		if enemy.held_by_allies():
			# Stopped by another stack: theirs. By this one: it stays on it.
			if ally.position.distance_to(enemy.position) > own_reach + enemy.radius:
				continue
		else:
			var clear: float = enemy.radius + float(rules["hero_clearance"])
			score = maxf(enemy.position.distance_to(hero_at) - clear, 0.0) / maxf(enemy.speed, 1.0)
			if full <= 0.0 or enemy.weight() > full or not ally.may_hold(enemy, holds):
				score += float(guard["unheld_seconds"])
		for other in guarded:
			if other == enemy:
				score += 2.0 * float(guard["apart_seconds"])
			elif spread > 0.0:
				var angle := absf(apart.angle_to(other.position - hero.position))
				score += float(guard["apart_seconds"]) * maxf(1.0 - angle / spread, 0.0)
		if not apart.is_zero_approx():
			score -= float(guard["crowd_seconds"]) * maxf(crowd.dot(apart.normalized()), 0.0)
		if enemy == ally.target:
			score -= float(guard["switch_seconds"])
		if score < best_score:
			best = enemy
			best_score = score
	return best


# How much nearer a guard of the bank at bank counts: bank_pull's pull with the
# Hero at the bank, nothing from within pixels away.
static func _bank_pull(hero: Hero, bank_pull: Dictionary, bank: Vector2) -> float:
	var within := float(bank_pull["within"])
	if within <= 0.0:
		return 0.0
	var closeness := 1.0 - hero.position.distance_to(bank) / within
	return float(bank_pull["pull"]) * clampf(closeness, 0.0, 1.0)
