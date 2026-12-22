extends GutTest
## The words written over the map in a run: the messages at the top, the Tactics
## count over them, and the words of enemies' abilities in rows.

const HERO := preload("res://scenes/hero.tscn")


func after_each() -> void:
	Tactics.frozen_until = 0.0


func test_a_long_message_breaks_into_lines_that_fit() -> void:
	var message: RunMessage = add_child_autofree(RunMessage.new())
	var words := "Victory goal: Raise your flag on the enemy castle's keep (in place of surviving to the last Day)"
	message.say(words, 640.0)
	assert_eq(message.said, words)
	assert_eq(message.text.split("\n").size(), 2, "one break, no more")
	message.say("Week of the Skeleton", 640.0)
	assert_eq(message.text, "Week of the Skeleton", "a short one stays a line")


func test_the_edge_says_what_the_label_says() -> void:
	var label: EdgedLabel = add_child_autofree(EdgedLabel.new())
	label.text = "9884"
	await wait_process_frames(2)
	for edge: Label in label.get_children(true):
		assert_eq(edge.text, "9884")


func test_the_tactics_count_goes_while_a_window_is_open() -> void:
	var hero: Hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("sandro"))
	var tactics: Tactics = add_child_autofree(Tactics.new())
	var open := [false]
	tactics.setup(hero, self, 40.0)
	tactics.window_open = func() -> bool: return open[0]
	tactics.keep_clear(200.0)
	tactics.freeze(5.0)
	await wait_process_frames(2)
	assert_true(tactics._label.visible)
	assert_eq(tactics._label.offset_right, -200.0, "centred on the map, not under the panel")
	open[0] = true
	await wait_process_frames(2)
	assert_false(tactics._label.visible)
	var label := tactics._label
	remove_child(tactics)
	await wait_process_frames(2)
	assert_false(is_instance_valid(label), "the countdown goes with Tactics")


func test_abilities_words_at_one_spot_stand_in_rows() -> void:
	var hero: Hero = add_child_autofree(HERO.instantiate())
	hero.setup(HeroData.find("sandro"))
	var effects: FeelEffects = add_child_autofree(FeelEffects.new())
	effects.setup(hero)
	var rows := int(JsonFile.feel("hero_effect_text")["rows"])
	for i in rows:
		effects._effect_word("Cursed", hero.position)
	var words := effects._shown_words
	assert_eq(words.size(), rows)
	for i in rows:
		for other in i:
			assert_false(words[i].lies_over(words[other]), "word %d clear of word %d" % [i, other])
	effects._effect_word("Cursed", hero.position + Vector2(400, 0))
	assert_eq(words[-1].position.y, words[0].position.y, "one further off stays at its height")
