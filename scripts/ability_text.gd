class_name AbilityText
extends RefCounted
## What a creature ability does, in words: its "text" in abilities.json with
## the entry's own numbers put in, so the words follow the tuning.
##
## Placeholders: {key} the number as it is, {key%} as a percentage (0.2: 20%),
## {key+%} what a multiplier adds (1.5: 50%), {key-%} what it takes off
## (0.6: 40%), {a.b} a key inside another. {seconds} is the entry's rounds and
## {every} its every_rounds, in seconds; {round} one round; {target} who the
## entry's lands_on names; {cost} its mana as spells' costs show it, times
## balance.json's cost_mult. One that can't be filled stays as written.

## lands_on -> who that is.
const TARGETS := {
	"hero": "you",
	"creatures": "your creatures nearby",
	"both": "you and your creatures nearby",
}


## template with every placeholder filled from data, an ability's entry.
static func fill(template: String, data: Dictionary, round_seconds: float) -> String:
	var out := ""
	var at := 0
	while at < template.length():
		var open := template.find("{", at)
		var close := template.find("}", open) if open >= 0 else -1
		if close < 0:
			break
		out += template.substr(at, open - at) + _value(template.substr(open + 1, close - open - 1), data, round_seconds)
		at = close + 1
	return out + template.substr(at)


# What one placeholder stands for.
static func _value(key: String, data: Dictionary, round_seconds: float) -> String:
	match key:
		"round":
			return _seconds(round_seconds)
		"seconds":
			return _seconds(float(data.get("rounds", 0.0)) * round_seconds)
		"every":
			return _seconds(float(data.get("every_rounds", 0.0)) * round_seconds)
		"target":
			return TARGETS.get(data.get("lands_on", "hero"), "")
		"cost":
			if data.has("mana"):
				return _number(float(data["mana"]) * SpellManager.cost_mult())
	var form := ""
	var path := key
	for ending: String in ["+%", "-%", "%"]:
		if key.ends_with(ending):
			form = ending
			path = key.trim_suffix(ending)
			break
	var found: Variant = data
	for part: String in path.split("."):
		if found is not Dictionary or not (found as Dictionary).has(part):
			return "{%s}" % key
		found = found[part]
	if found is not float and found is not int:
		return "{%s}" % key
	var number := float(found)
	match form:
		"%":
			number *= 100.0
		"+%":
			number = (number - 1.0) * 100.0
		"-%":
			number = (1.0 - number) * 100.0
	return _number(number) + ("" if form.is_empty() else "%")


# "2 seconds", "1 second".
static func _seconds(seconds: float) -> String:
	return "%s %s" % [_number(seconds), "second" if is_equal_approx(seconds, 1.0) else "seconds"]


# Up to two decimals, without trailing zeros.
static func _number(value: float) -> String:
	var text := "%.2f" % value
	return text.rstrip("0").rstrip(".")
