extends SpellBase
## A joke: the Hero casts Town Portal and rides home, which
## ends the run at once as a Tactical retreat, neither Victory nor Defeat (with
## Ultimate Spells the Hero may choose the Town: Run._open_town_portal).
## SpellManager.leave_run does the ending; unset (tests), the spell does nothing.


static func needs(_data: Dictionary) -> Array[String]:
	return []


# Only in a run, which can be left.
func has_target() -> bool:
	return manager.leave_run.is_valid()


# Plays its look and sound and leaves the run.
func fire() -> bool:
	if not manager.leave_run.is_valid():
		return false
	manager.animate(art("hit"), hero.position)
	play_cast_sound()
	manager.leave_run.call()
	return true
