class_name VictorySweep
extends RefCounted
## The winning moment's sweep: Gold, resources and artifacts
## on the screen fly into the Hero (Experience stays). Each pickup kind takes its
## own out of play (ResourceManager.sweep, ArtifactDrops.sweep) and
## hands the picture here to fly. The flight keeps real time, as the winning
## moment slows the game (feel.json hero_victory.sweep_seconds). It is drawn
## over the creatures, so the crowd round the Hero doesn't hide it landing.

## Over the creatures and the Hero while it flies.
const FLIGHT_Z := 100


## Flies a picture from where it is to the Hero, then calls done (which gives it
## back to its pool). owner: the node the tween belongs to.
static func fly(owner: Node, picture: Node2D, hero: Node2D, seconds: float, done: Callable) -> void:
	picture.visible = true
	if seconds <= 0.0 or not owner.is_inside_tree():
		done.call()
		return
	var start := picture.position
	var size := picture.scale
	var z := picture.z_index
	picture.z_index = FLIGHT_Z
	var tween := owner.create_tween().set_ignore_time_scale(true)
	tween.tween_method(func(t: float) -> void:
		if is_instance_valid(picture) and is_instance_valid(hero):
			picture.position = start.lerp(hero.position, t)
			picture.scale = size * lerpf(1.0, 0.5, t), 0.0, 1.0, seconds) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(func() -> void:
		if is_instance_valid(picture):
			picture.scale = size
			picture.z_index = z
			done.call())
