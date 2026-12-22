extends Node
## Signal bus for all cross-system signals. Names are fixed in docs/CONTRACTS.md; the signatures here bind too.

@warning_ignore_start("unused_signal")
## A run has begun, with this Hero on this difficulty.
signal run_started(hero_id: String, difficulty: String)
## A run is over: result is how it ended ("victory", "defeat" ...), stats what
## the end screen shows.
signal run_ended(result: String, stats: Dictionary)
## An enemy creature was defeated where it stood, worth xp Experience.
signal creature_died(creature_id: String, position: Vector2, xp: int)
## The Hero lost this many Hit Points.
signal hero_damaged(amount: float)
## The Hero reached a new level.
signal level_up(level: int)
## Calendar: a new Day, Week or Month began (sent by Calendar, never for the first one).
signal day_started(day: int)
signal week_started(week: int)
signal month_started(month: int)
## The Hero took a skill or spell, from a level-up or a place that teaches it:
## kind says which sort of choice it was, id which one.
signal upgrade_chosen(kind: String, id: String)
## The player typed this command into the debug console (not one that code ran,
## nor one of DebugConsole.HARMLESS).
signal console_used(command: String)
