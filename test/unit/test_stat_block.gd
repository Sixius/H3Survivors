extends GutTest
## StatBlock on rules of its own, so tuning balance.json can't break these.

var stats: StatBlock


func before_each() -> void:
	stats = StatBlock.new()
	stats._base = {"damage": 10.0, "reduction": 0.0}
	stats._limits = {"reduction": {"max": 0.75}}
	stats._primary_map = {"attack": [{"stat": "damage", "per_point": 2.0, "soft_cap": 5, "beyond_factor": 0.5}]}


func test_flat_is_added_before_percent_multiplies() -> void:
	stats.add_modifier("a", "damage", "flat", 5.0)
	stats.add_modifier("b", "damage", "percent", 0.2)
	stats.add_modifier("c", "damage", "percent", 0.3)
	assert_almost_eq(stats.get_stat("damage"), 22.5, 0.001)


func test_removing_a_source_leaves_the_others() -> void:
	stats.add_modifier("a", "damage", "flat", 5.0)
	stats.add_modifier("a", "damage", "percent", 1.0)
	stats.add_modifier("b", "damage", "flat", 1.0)
	stats.remove_modifiers("a")
	assert_eq(stats.get_stat("damage"), 11.0)


func test_a_filtered_modifier_needs_a_matching_query() -> void:
	stats.add_modifier("a", "damage", "percent", 0.5, {"school": "water"})
	assert_eq(stats.get_stat("damage"), 10.0)
	assert_eq(stats.get_stat("damage", {"school": "fire"}), 10.0)
	assert_eq(stats.get_stat("damage", {"school": "water", "behavior": "line"}), 15.0)


func test_a_filter_with_two_keys_needs_both() -> void:
	stats.add_modifier("a", "damage", "flat", 3.0, {"school": "air", "behavior": "line"})
	assert_eq(stats.get_stat("damage", {"school": "air"}), 10.0)
	assert_eq(stats.get_stat("damage", {"school": "air", "behavior": "line"}), 13.0)


func test_a_spell_of_all_schools_takes_only_the_best_school() -> void:
	stats.add_modifier("a", "damage", "percent", 0.1, {"school": "air"})
	stats.add_modifier("b", "damage", "percent", 0.3, {"school": "fire"})
	stats.add_modifier("c", "damage", "percent", 0.2)
	assert_almost_eq(stats.get_stat("damage", {"school": "all"}), 15.0, 0.001)


func test_limits_apply_to_the_result() -> void:
	stats.add_modifier("a", "reduction", "flat", 2.0)
	assert_eq(stats.get_stat("reduction"), 0.75)


func test_primary_skills_count_for_less_past_the_soft_cap() -> void:
	stats.set_primary_skills({"attack": 9})
	assert_eq(stats.get_stat("damage"), 10.0 + (5.0 + 4.0 * 0.5) * 2.0)


func test_setting_primary_skills_again_replaces_them() -> void:
	stats.set_primary_skills({"attack": 3})
	stats.set_primary_skills({"attack": 1})
	assert_eq(stats.get_stat("damage"), 12.0)


func test_changes_are_announced() -> void:
	watch_signals(stats)
	stats.add_modifier("a", "damage", "flat", 1.0)
	stats.remove_modifiers("a")
	assert_signal_emit_count(stats, "changed", 2)


func test_an_unknown_stat_is_refused_loudly() -> void:
	stats.add_modifier("a", "nonsense", "flat", 1.0)
	assert_push_error("unknown stat")
