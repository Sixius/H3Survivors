extends GutTest
## Cure's Spell Power with diminishing returns (data/spells.json cure.base.power_half).

const EFFECT := preload("res://scripts/spells/behaviors/effect.gd")


func test_half_counts_at_power_half_and_less_above() -> void:
	var half := float(SpellData.find("cure")["base"]["power_half"])
	assert_almost_eq(EFFECT.heal_power(half, half), half / 2.0, 0.001, "half of it at power_half")
	assert_lt(EFFECT.heal_power(half * 2.0, half) / (half * 2.0), 0.5, "less than half above")
	assert_gt(EFFECT.heal_power(half * 2.0, half), EFFECT.heal_power(half, half), "more Spell Power still heals more")
	assert_gt(EFFECT.heal_power(1.0, half), 0.9, "a point or two counts nearly in full")
	assert_eq(EFFECT.heal_power(10.0, 0.0), 10.0, "no power_half: all of it")
