extends GutTest
## 0.6 rebalance step 5: the regeneration shared among the spells still filling
## (mana.split), Attack 1 for 1, and Spell Power cutting bordered creatures'
## resistance to Blind and Berserk.

const HERO := preload("res://scenes/hero.tscn")
const CREATURE := preload("res://scenes/creature.tscn")

var hero: Hero
var book: SpellManager


func before_each() -> void:
	Rng.seed_run(3)
	hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("sandro"))
	hero.set_process(false)
	book = hero.spellbook
	book.set_process(false)
	book.clear()
	book.set_mana_mode("separate")
	for id in ["magic_arrow", "haste", "slow"]:
		book.acquire(id)


func test_the_regeneration_is_shared_among_the_spells_still_filling() -> void:
	var split := float(JsonFile.load_field("res://data/balance.json", "mana")["split"])
	assert_eq(split, 1.0, "equal shares")
	var income := book.mana_per_second() * 0.1
	assert_gt(income, 0.0)
	assert_eq(book.filling_count(), 3)
	book._process(0.1)
	for id in ["magic_arrow", "haste", "slow"]:
		assert_almost_eq(book.get_spell(id).mana, income / 3.0, 0.0001, id + " gets a third")
	# A full spell waiting to be cast takes no share.
	var full := book.get_spell("haste")
	full.mana = full.mana_cost()
	full.last_cast = GameClock.now()
	assert_eq(book.filling_count(), 2)
	assert_almost_eq(book.filling_share(), 0.5, 0.0001)
	var before := book.get_spell("slow").mana
	book._cast_from_own_meters(income)
	assert_almost_eq(book.get_spell("slow").mana, before + income / 2.0, 0.0001, "two filling: a half each")


func test_one_filling_spell_gets_the_whole_regeneration() -> void:
	book.remove("haste")
	book.remove("slow")
	assert_almost_eq(book.filling_share(), 1.0, 0.0001)
	var income := book.mana_per_second() * 0.1
	book._cast_from_own_meters(income)
	assert_almost_eq(book.get_spell("magic_arrow").mana, income, 0.0001)


func test_attack_counts_one_for_one() -> void:
	hero.stats.set_primary_skills({"attack": 0, "defense": 0, "spell_power": 0, "knowledge": 0})
	var none := hero.stats.get_stat("attack")
	hero.stats.set_primary_skills({"attack": 6, "defense": 0, "spell_power": 0, "knowledge": 0})
	assert_almost_eq(hero.stats.get_stat("attack") - none, 6.0, 0.0001, "each point adds 1 to the creatures' Attack")


func test_spell_power_cuts_bordered_resistance_to_blind_and_berserk() -> void:
	var cut: Dictionary = JsonFile.load_field("res://data/balance.json", "enemies")["resist_cut"]
	assert_eq(EnemyFactory.resist_cut(0.0), 0.0)
	assert_almost_eq(EnemyFactory.resist_cut(10.0), minf(10.0 * float(cut["per_spell_power"]), float(cut["most"])), 0.0001)
	assert_almost_eq(EnemyFactory.resist_cut(1000.0), float(cut["most"]), 0.0001, "never past most")
	var enemy: Creature = add_child_autofree(CREATURE.instantiate())
	enemy.launch(EnemyFactory.create(EnemyAbilities.raw_of("pikeman")), hero, null)
	enemy.set_process(false)
	enemy.control_resist = 0.4
	enemy.blind(10.0)
	assert_almost_eq(enemy.effect_left(Creature.BLIND), 6.0, 0.001, "the full resistance")
	enemy.blind(10.0, 0.5)
	assert_almost_eq(enemy.effect_left(Creature.BLIND), 8.0, 0.001, "half the resistance cut")
	enemy.go_berserk(10.0, 100.0, false, 0.5)
	assert_almost_eq(enemy.effect_left(Creature.BERSERK), 8.0, 0.001, "Berserk alike")


func test_with_casting_when_full_off_a_full_spell_waits_for_a_target() -> void:
	var was: bool = Settings.cast_when_full
	Settings.cast_when_full = false
	book.clear()
	book.acquire("fireball")
	var spell := book.get_spell("fireball")
	spell.mana = spell.mana_cost()
	book._cast_from_own_meters(0.0)
	assert_eq(spell.mana, spell.mana_cost(), "nobody near: it keeps its mana")
	var enemy: Creature = add_child_autofree(CREATURE.instantiate())
	enemy.launch(EnemyFactory.create(EnemyAbilities.raw_of("pikeman")), hero, null)
	enemy.set_process(false)
	enemy.move_to(hero.position + Vector2(60, 0))
	book._cast_from_own_meters(0.0)
	assert_eq(spell.mana, 0.0, "one in reach: it is cast")
	Settings.cast_when_full = was


# Haste-like buffs on the Hero, from a scroll: Shield.
func _cast_shield() -> void:
	assert_eq(book.cast_free(["shield"], 0.5), "Shield")


func test_a_second_scroll_of_a_spell_isnt_cut_short_by_the_first() -> void:
	var was: bool = Settings.protection_on_creatures
	Settings.protection_on_creatures = false
	var from := GameClock._elapsed
	GameClock._elapsed = 100.0
	_cast_shield()
	var shield: SpellBase = book._scroll_spells[0]["spell"]
	var stat: String = shield.rules()["hero_stat"]["stat"]
	var shielded := hero.stats.get_stat(stat)
	var lasts := shield.stat("duration")
	assert_gt(lasts, 4.0)
	GameClock._elapsed += 3.0
	_cast_shield()
	assert_eq(book.scroll_spells(), 1, "the same spell, cast again")
	GameClock._elapsed = 100.0 + lasts + 1.0
	book._process(0.0)
	assert_eq(hero.stats.get_stat(stat), shielded, "past the first's end the second still holds")
	GameClock._elapsed = 103.0 + lasts + 0.6
	book._process(0.0)
	assert_ne(hero.stats.get_stat(stat), shielded, "and ends in its own time")
	assert_eq(book.scroll_spells(), 0)
	_cast_shield()
	assert_true(book.acquire("shield"))
	assert_eq(book.scroll_spells(), 0, "learned: the scroll's is let go")
	GameClock._elapsed = from
	Settings.protection_on_creatures = was


func test_dispel_ends_a_scrolls_buff_too() -> void:
	var was: bool = Settings.protection_on_creatures
	Settings.protection_on_creatures = false
	_cast_shield()
	assert_eq(book.dispel(), 1)
	assert_eq(book.dispel(), 0, "once")
	Settings.protection_on_creatures = was
