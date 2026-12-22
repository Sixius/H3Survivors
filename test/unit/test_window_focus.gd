extends GutTest
## The keyboard stays in a trade window after an action that turns off, hides or
## redraws the button pressed (UIKit.refocus), and a hint follows what changed.

const MARKET := preload("res://ui/market_window.gd")
const RECRUIT := preload("res://ui/recruit_window.gd")
const BLACKSMITH := preload("res://ui/blacksmith_window.gd")
const TAVERN := preload("res://ui/tavern_window.gd")
const ARTIFACT_MARKET := preload("res://ui/artifact_market_window.gd")
const UNIVERSITY := preload("res://ui/university_window.gd")


func before_each() -> void:
	SaveData.reset_progress()


func after_all() -> void:
	SaveData.reset_progress()


# What has the keyboard; null when nothing has.
func _focus() -> Control:
	return get_viewport().gui_get_focus_owner()


func test_the_marketplace() -> void:
	SaveData.add_resource("wood", 3)
	var window: Control = add_child_autofree(MARKET.new())
	window.pick_give("wood")
	window.pick_get("gold")
	window.slider.set_value(1)
	window.trade_button.grab_focus()
	assert_true(window.make_trade())
	assert_eq(_focus(), window.slider, "more to trade")
	window.slider.set_value(2)
	window.trade_button.grab_focus()
	assert_true(window.make_trade())
	assert_eq(_focus(), window.give_slots["wood"], "nothing left to trade")


func test_the_trader_says_done_until_the_slider_moves() -> void:
	SaveData.add_resource("wood", 3)
	var window: Control = add_child_autofree(MARKET.new())
	window.pick_give("wood")
	window.pick_get("gold")
	var offer: String = window.trader_text
	window.slider.set_value(1)
	assert_eq(window.trader_text, offer)
	window.make_trade()
	assert_eq(window.trader_text, UIText.t(MARKET.HINT_DONE))
	window.slider.set_value(1)
	assert_eq(window.trader_text, offer, "the offer is back")
	window.slider.set_value(0)
	assert_eq(window.trader_text, offer, "and stays")
	window.slider.set_value(2)
	window.make_trade()
	assert_eq(window.trader_text, UIText.t(MARKET.HINT_DONE), "nothing left to trade")
	window.pick_get("ore")
	assert_ne(window.trader_text, UIText.t(MARKET.HINT_DONE), "another pick")


func test_the_recruit_window() -> void:
	SaveData.add_resource("gold", 1000)
	var offer := {"town": "castle", "id": "pikeman", "name": "Pikemen", "available": 3, "price": 10}
	var window: Control = add_child_autofree(RECRUIT.new({"offers": [offer], "buy": func(_id: String, count: int) -> bool:
		offer["available"] -= count
		return true}))
	window.buy_button.grab_focus()
	assert_true(window.recruit())
	assert_eq(_focus(), window.buy_button, "more to hire")
	window.slider.set_value(2)
	assert_true(window.recruit())
	assert_eq(_focus(), window.cards[0], "none left")


func test_the_blacksmith() -> void:
	SaveData.add_resource("gold", 10000)
	var window: Control = add_child_autofree(BLACKSMITH.new())
	window.pick("ballista")
	window.buy_button.grab_focus()
	assert_true(window.buy())
	assert_eq(_focus(), window.undo_button)
	assert_true(window.undo())
	assert_eq(_focus(), window.buy_button)


func test_the_tavern() -> void:
	SaveData.add_resource("gold", 500)
	var window: Control = add_child_autofree(TAVERN.new())
	window.pick(window.cards.keys()[1])
	window.choose_button.grab_focus()
	assert_true(window.choose())
	assert_eq(_focus(), window.cards.values()[1])
	window.reroll_button.grab_focus()
	assert_true(window.reroll())
	assert_eq(_focus(), window.cards.values()[0], "no Gold for another: the first new goal")


func test_the_black_market_and_its_empty_square() -> void:
	var window: Control = add_child_autofree(ARTIFACT_MARKET.new({"title": "Black Market",
			"stock": ["centaurs_axe", "helm_of_the_alabaster_unicorn"],
			"price": func(_id: String, _resource: String) -> int: return 0 if _id.is_empty() else 1,
			"buy": func(_id: String, _resource: String) -> bool: return true}))
	SaveData.add_resource("gold", 10)
	window.pick_wanted(0)
	window.trade_button.grab_focus()
	assert_true(window.buy())
	assert_eq(_focus(), window.give_slots["gold"])
	assert_eq(window.artifact_slots[0].hint, "", "sold: the square offers nothing")
	assert_null(window.artifact_slots[0].get_meta(InfoPopup.CONTENT_META).call(), "and has no card")
	var card: Control = window.artifact_slots[1].get_meta(InfoPopup.CONTENT_META).call()
	assert_not_null(card, "the others do")
	card.free()


func test_the_universitys_hint_follows_the_purchase() -> void:
	var known := []
	var window: Control = UNIVERSITY.new()
	window.setup({"cost": {"gold": 2000}, "choices": [{"id": "wisdom", "icon": "skill/wisdom", "name": "Wisdom"}],
			"status": func(id: String) -> String: return "learned" if id in known else "available",
			"buy": func(id: String) -> bool:
				known.append(id)
				return true})
	add_child_autofree(window)
	var bar: StatusBar = window.find_children("*", "StatusBar", true, false)[0]
	assert_eq(bar.get_hint(), "Learn Basic Wisdom for 2000 Gold")
	assert_true(window.buy("wisdom"))
	assert_eq(bar.get_hint(), "Wisdom: learned")
