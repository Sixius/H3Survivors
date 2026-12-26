extends GutTest
## SpellManager.helping: the helpful spells on the Hero and their creatures with
## the seconds each has left, as the HUD lists them.

const HERO := preload("res://scenes/hero.tscn")

var hero: Hero
var _elapsed := 0.0
var _on_creatures := false


func before_each() -> void:
	_on_creatures = Settings.protection_on_creatures
	Settings.protection_on_creatures = false
	_elapsed = GameClock._elapsed
	GameClock._elapsed = 100.0
	hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("sandro"))
	hero.set_process(false)
	hero.spellbook.set_process(false)
	for id: String in hero.spellbook.ids():
		hero.spellbook.remove(id)


func after_each() -> void:
	GameClock._elapsed = _elapsed
	Settings.protection_on_creatures = _on_creatures


func _names() -> Array:
	return hero.spellbook.helping().map(func(spell: Dictionary) -> String: return spell["name"])


func test_a_spell_is_listed_until_it_wears_off() -> void:
	assert_eq(_names(), [], "none cast")
	hero.spellbook.acquire("stone_skin")
	hero.spellbook.acquire("fire_shield")
	assert_eq(_names(), [], "known is not cast")
	var skin := hero.spellbook.get_spell("stone_skin")
	skin.cast()
	hero.spellbook.get_spell("fire_shield").cast()
	assert_eq(_names(), ["Stone Skin", "Fire Shield"])
	var lasts := skin.stat("duration")
	assert_almost_eq(float(hero.spellbook.helping()[0]["left"]), lasts, 0.01)
	GameClock._elapsed += lasts - 1.0
	assert_almost_eq(skin.time_left(), 1.0, 0.01)
	GameClock._elapsed += 1.5
	assert_does_not_have(_names(), "Stone Skin", "worn off")


func test_heals_are_not_listed() -> void:
	hero.spellbook.acquire("cure")
	hero.hp = 1.0
	hero.spellbook.get_spell("cure").cast()
	assert_eq(_names(), [])


func test_one_cast_from_a_tome_is_listed() -> void:
	assert_eq(hero.spellbook.cast_free(["stone_skin"], 5.0), "Stone Skin")
	assert_eq(_names(), ["Stone Skin"])
