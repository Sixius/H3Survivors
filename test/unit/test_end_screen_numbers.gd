extends GutTest
## The end screen's tables: an amount or share too small to round to 1 is not
## shown as nothing, and a war machine's row has its picture.

const END_SCREEN := preload("res://ui/end_screen.gd")
const HIGH_SCORES := preload("res://ui/high_scores.gd")
const STATISTICS := preload("res://ui/statistics.gd")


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


func test_a_goal_paid_on_a_retreat_says_what_it_paid() -> void:
	var goal := {"name": "Slayer", "met": true, "won": false, "mult": 1.1, "gold": 50}
	assert_eq(END_SCREEN.goal_text(goal), "Slayer, +50 Gold (x1.1)")
	goal["mult"] = 1.0
	assert_eq(END_SCREEN.goal_text(goal), "Slayer, but the run was lost")


func test_a_kept_run_names_the_town_it_was_played_for() -> void:
	assert_eq(END_SCREEN.run_town({"hero": "sandro", "log": {"start": {"town": "castle"}}}), "castle",
			"not the Town the Hero belongs to today")
	assert_eq(END_SCREEN.run_town({"hero": "sandro"}), "necropolis", "an older High Score keeps neither log nor Town")
	var kept: Dictionary = Run.high_score_review({"hero": "sandro", "log": {"start": {"town": "castle"}}})
	assert_false(kept.has("log"))
	assert_eq(END_SCREEN.run_town(kept), "castle", "a High Score keeps the Town alone")


func test_a_grail_taken_home_names_its_town() -> void:
	var screen: Control = autofree(END_SCREEN.new())
	screen.stats = {"hero": "sandro", "grail": "kept"}
	var panel: Control = autofree(screen._results_panel())
	var texts := panel.find_children("*", "Label", true, false).map(func(label: Label) -> String: return label.text)
	assert_has(texts, "Taken to Necropolis")


func test_the_statistics_mark_only_the_measure_shown() -> void:
	var graphs: Control = add_child_autofree(STATISTICS.new([{"day": 1, "creatures": 3, "level": 1, "hit_points": 90.0, "gold": 5}]))
	# As the keys and gamepads go: the focus moves, nothing is pressed.
	graphs.measure_buttons["level"].grab_focus()
	graphs.measure_buttons["gold"].grab_focus()
	var marked: Array = graphs.measure_buttons.keys().filter(func(id: String) -> bool: return graphs.measure_buttons[id].button_pressed)
	assert_eq(marked, ["gold"])


func test_an_exports_path_breaks_between_folders() -> void:
	var lines := HIGH_SCORES.path_lines("C:/Users/Somebody/AppData/Roaming/H3 Survivors/exports/runs-1.json", 200.0).split("\n")
	assert_eq("".join(lines), "C:/Users/Somebody/AppData/Roaming/H3 Survivors/exports/runs-1.json")
	assert_eq(lines[-1], "runs-1.json")
	assert_gt(lines.size(), 2)
	for i in lines.size() - 1:
		assert_true(lines[i].ends_with("/"), lines[i])

func test_the_hero_page_gives_town_portal_no_level() -> void:
	var screen: Control = autofree(END_SCREEN.new())
	screen.stats = {"end": {"spells": {"town_portal": 1, "slow": 2}}}
	var page: Control = autofree(screen.hero_page())
	var names := page.find_children("*", "", true, false).filter(func(node: Node) -> bool: return node is SpellSlot) \
			.map(func(slot: SpellSlot) -> String: return slot.tooltip_text)
	assert_eq(names, [SpellData.shown_name(SpellData.find("town_portal")), "Advanced Slow"])
