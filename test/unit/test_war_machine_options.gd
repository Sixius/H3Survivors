extends GutTest
## The Blacksmith's tick boxes (autobuy each run, show on New Game) and Undo,
## which gives back all a war machine cost.

const BLACKSMITH := preload("res://ui/blacksmith_window.gd")
const HERO := preload("res://scenes/hero.tscn")

var _resources_before: Dictionary
var _machines_before: Array
var _options_before: Dictionary
var _towns_before: Dictionary


func before_each() -> void:
	_resources_before = SaveData.resources()
	_machines_before = SaveData.war_machines()
	_options_before = SaveData._war_machine_options.duplicate(true)
	_towns_before = SaveData._towns.duplicate(true)
	SaveData._war_machines.clear()
	SaveData._war_machine_options.clear()
	_set_gold(50000)


func after_each() -> void:
	SaveData._resources = _resources_before
	SaveData._war_machines = _machines_before
	SaveData._war_machine_options = _options_before
	SaveData._towns = _towns_before
	SaveData.save()


# Exactly that much Gold.
func _set_gold(amount: int) -> void:
	SaveData.add_resource("gold", amount - int(SaveData.resources().get("gold", 0)))


func _gold() -> int:
	return int(SaveData.resources().get("gold", 0))


func _cost(id: String) -> int:
	return int(WarMachines.find(id)["cost"]["gold"])


func test_both_boxes_start_off_and_are_kept() -> void:
	for option: String in WarMachines.OPTIONS:
		assert_false(SaveData.war_machine_option("ballista", option), option + " starts off")
	SaveData.set_war_machine_option("ballista", "autobuy", true)
	assert_true(SaveData.war_machine_option("ballista", "autobuy"))
	assert_false(SaveData.war_machine_option("ballista", "in_new_run"), "the other box stays off")
	assert_eq(WarMachines.in_new_run(), [] as Array[String])
	SaveData.set_war_machine_option("ammo_cart", "in_new_run", true)
	assert_eq(WarMachines.in_new_run(), ["ammo_cart"] as Array[String])


func test_undo_gives_back_all_it_cost() -> void:
	assert_true(WarMachines.buy("ballista"))
	assert_eq(_gold(), 50000 - _cost("ballista"))
	assert_true(WarMachines.undo("ballista"))
	assert_eq(_gold(), 50000, "all the Gold back")
	assert_false("ballista" in SaveData.war_machines())
	assert_false(WarMachines.undo("ballista"), "nothing left to undo")
	assert_eq(_gold(), 50000)


func test_autobuy_buys_only_those_ticked_and_affordable() -> void:
	SaveData.set_war_machine_option("ballista", "autobuy", true)
	SaveData.set_war_machine_option("ammo_cart", "autobuy", true)
	SaveData.set_war_machine_option("first_aid_tent", "in_new_run", true)
	assert_true(WarMachines.buy("ammo_cart"))
	SaveData._towns = {}
	assert_eq(WarMachines.autobuy(), [] as Array[String], "nothing without a Blacksmith (after a Prestige)")
	SaveData.add_building("castle", "blacksmith", {})
	var gold := _gold()
	assert_eq(WarMachines.autobuy(), ["ballista"] as Array[String], "the cart was bought already; the tent isn't ticked")
	assert_eq(_gold(), gold - _cost("ballista"))
	_set_gold(0)
	SaveData._war_machines.clear()
	assert_eq(WarMachines.autobuy(), [] as Array[String], "nothing without the Gold")
	assert_eq(SaveData.war_machines(), [])


func test_a_run_s_hero_undoes_a_buy() -> void:
	var hero: Hero = HERO.instantiate()
	add_child_autofree(hero)
	hero.setup(HeroData.find("adelaide"))
	var before := hero.war_machines.size()
	assert_true(WarMachines.buy("first_aid_tent", hero))
	assert_true(WarMachines.undo("first_aid_tent", hero))
	assert_eq(hero.war_machines.size(), before)
	assert_eq(_gold(), 50000)


func test_the_shop_ticks_boxes_and_undoes() -> void:
	var shop: Control = BLACKSMITH.new()
	add_child_autofree(shop)
	shop.pick("ballista")
	assert_true(shop.buy_button.visible and not shop.undo_button.visible, "nothing bought to undo: Buy")
	shop.option_spots["autobuy"].pressed.emit()
	assert_true(SaveData.war_machine_option("ballista", "autobuy"))
	shop.option_spots["autobuy"].pressed.emit()
	assert_false(SaveData.war_machine_option("ballista", "autobuy"), "pressed again, off")
	assert_true(shop.buy())
	assert_true(shop.undo_button.visible and not shop.buy_button.visible, "bought: Undo in Buy's place")
	assert_true(shop.undo())
	assert_eq(_gold(), 50000)
	assert_true(shop.buy_button.visible and not shop.buy_button.disabled, "it can be bought again")


func test_in_a_run_there_is_no_undo_and_no_tick_box() -> void:
	var hero: Hero = HERO.instantiate()
	add_child_autofree(hero)
	hero.setup(HeroData.find("adelaide"))
	WarMachines.equip(hero, ["ammo_cart"])
	var shop: Control = BLACKSMITH.new("Close", hero, 2)
	add_child_autofree(shop)
	shop.pick("ammo_cart")
	assert_true(shop.option_spots.is_empty(), "no tick boxes during a run")
	assert_true(shop.buy())
	assert_false(shop.undo_button.visible, "no Undo during a run")
	assert_false(shop.undo())
	assert_eq(hero.war_machines.count("ammo_cart"), 2)


func test_an_older_save_gains_no_ticks() -> void:
	var result: Dictionary = SaveData._migrate({"version": 19.0, "difficulties_won": []})
	assert_eq(int(result["version"]), SaveData.VERSION)
	assert_eq(result["war_machine_options"], {})


func test_a_ballista_specialist_is_paid_back_the_one_bought() -> void:
	var hero: Hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("christian"))
	hero.set_process(false)
	var gold := _gold()
	var brought := WarMachines.refund_own(hero, ["ballista", "ammo_cart"])
	assert_eq(brought[0], ["ammo_cart"])
	assert_eq(int(brought[1]["gold"]), _cost("ballista"))
	assert_eq(_gold(), gold + _cost("ballista"))
	WarMachines.equip(hero, brought[0])
	assert_eq(WarMachines.owned("ballista", hero), 2, "two ride all the same")


func test_nothing_is_paid_back_with_no_ballista_of_their_own() -> void:
	var hero: Hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("sandro"))
	hero.set_process(false)
	var gold := _gold()
	assert_eq(WarMachines.refund_own(hero, ["ballista"]), [["ballista"], {}])
	assert_eq(_gold(), gold)
