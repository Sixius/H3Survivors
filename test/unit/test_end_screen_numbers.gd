extends GutTest
## The end screen's tables: an amount or share too small to round to 1 is not
## shown as nothing, and a war machine's row has its picture.

const END_SCREEN := preload("res://ui/end_screen.gd")


func test_small_amounts_and_shares_are_not_shown_as_nothing() -> void:
	assert_eq(END_SCREEN.amount_text(0.0), "0")
	assert_eq(END_SCREEN.amount_text(0.3), "<1")
	assert_eq(END_SCREEN.amount_text(0.5), "1")
	assert_eq(END_SCREEN.amount_text(41200.4), "41200")
	assert_eq(END_SCREEN.share_text(0.0), "0%")
	assert_eq(END_SCREEN.share_text(0.003), "<1%")
	assert_eq(END_SCREEN.share_text(0.005), "1%")
	assert_eq(END_SCREEN.share_text(0.39), "39%")


func test_a_war_machine_row_has_a_picture_id() -> void:
	assert_eq(END_SCREEN.source_art("creature/lich"), "ui/creature_small/lich")
	assert_eq(END_SCREEN.source_art("other"), "", "nothing to show for what has no art")
	if AssetDB.has_texture("artifact/ballista"):
		assert_eq(END_SCREEN.source_art("ballista"), "artifact/ballista")
