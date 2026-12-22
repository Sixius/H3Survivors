class_name HeroNote
extends Control
## A short outlined text, with no box behind it, floating above the Hero's head
## for a while, then fading: a place's short word that needs no window ("No creatures to
## upgrade"). One at a time: a new note takes the place of the last. Its timing
## is feel.json's hero_note. Lives on the run's UI layer and follows the Hero.

var _hero: Node2D
var _label := EdgedLabel.new()
var _shown_at := -INF
var _rules: Dictionary = {}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	# Its own: the run's UI layer has no theme to pass on.
	_label.theme = UIKit.theme()
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.theme_type_variation = &"HommOutlinedLabel"
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)


## The Hero to float over, and feel.json's timing.
func setup(hero: Node2D) -> void:
	_hero = hero
	_rules = JsonFile.feel("hero_note")


## Shows text over the Hero's head.
func show_text(text: String) -> void:
	_label.text = UIText.t(text)
	_label.reset_size()
	_shown_at = GameClock.now()
	modulate.a = 1.0
	visible = true
	_follow()


# Follows the Hero and fades out at the end of its time.
func _process(_delta: float) -> void:
	if not visible:
		return
	var age := GameClock.now() - _shown_at
	var seconds := float(_rules.get("seconds", 2.5))
	var fade := float(_rules.get("fade", 0.4))
	if age >= seconds or not is_instance_valid(_hero):
		visible = false
		return
	modulate.a = clampf((seconds - age) / fade, 0.0, 1.0) if fade > 0.0 else 1.0
	_follow()


# Centred above the Hero's head, on the screen.
func _follow() -> void:
	if not is_instance_valid(_hero):
		return
	var on_screen := _hero.get_global_transform_with_canvas().origin
	var layer := get_canvas_layer_node()
	if layer != null:
		on_screen = layer.get_final_transform().affine_inverse() * on_screen
	var box := _label.get_combined_minimum_size()
	position = on_screen - Vector2(box.x / 2.0, box.y + float(_rules.get("above", 70.0)))
