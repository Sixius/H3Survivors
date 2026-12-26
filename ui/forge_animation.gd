class_name ForgeAnimation
extends Control
## What the Artifact Forge shows when artifacts are forged into one
## (docs/ULTIMATE-PLAN.md): the parts fly from their places on the anvil and
## crash into each other, a spell's blast plays over them, and the new item
## stands where they met. For a Quarterfact two small Heroes at its sides cast as
## well: the Town's own two battle Heroes, with HoMM3's casting animation. Clicks don't pass
## through while it plays; it frees itself when done. The look is forge.animation
## in data/ultimate.json.

signal finished

## The Town's two battle Heroes casting: its man and woman, or for Conflux its
## might and magic Hero.
const CASTER_ART := "ui/forge/caster_%s_%s"
const CASTERS: Array[String] = ["a", "b"]

var _tween: Tween


## parts: the artifacts' ids, with from: where each one's picture starts (its top
## left corner here). to: the middle of where they meet. result: the forged
## item's id. caster_town: the Town whose two Heroes cast; "" for none.
func _init(parts: Array, from: Array, to: Vector2, result: String, caster_town := "") -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var look: Dictionary = _look()
	var fly := float(look.get("fly_seconds", 0.4))
	var hold := float(look.get("hold_seconds", 0.8))
	var grown := float(look.get("result_scale", 2.0))
	_tween = create_tween()
	_tween.set_parallel(true)
	var flying: Array[TextureRect] = []
	for i in parts.size():
		var picture := TextureRect.new()
		picture.texture = AssetDB.get_texture(ArtifactForge.ART + String(parts[i]))
		picture.position = from[i]
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(picture)
		flying.append(picture)
		_tween.tween_property(picture, "position", to - picture.texture.get_size() / 2.0, fly) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	if not caster_town.is_empty():
		_add_casters(to, look, caster_town)
	var made := TextureRect.new()
	made.texture = AssetDB.get_texture(ArtifactForge.ART + result)
	made.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	made.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	made.size = made.texture.get_size() * grown
	made.position = (to - made.size / 2.0).round()
	made.modulate.a = 0.0
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(made)
	_tween.set_parallel(false)
	_tween.tween_callback(func() -> void:
		for picture in flying:
			picture.visible = false
		made.modulate.a = 1.0
		blast(self, to, look))
	_tween.tween_interval(hold)
	_tween.tween_property(self, "modulate:a", 0.0, float(look.get("fade_seconds", 0.25)))
	_tween.tween_callback(func() -> void:
		finished.emit()
		queue_free())


# ultimate.json's forge.animation block, or {}.
static func _look() -> Dictionary:
	var rules: Variant = JsonFile.cached_field(ArtifactForge.PATH, "forge")
	var look: Variant = rules.get("animation", {}) if rules is Dictionary else {}
	return look if look is Dictionary else {}


## A spell's blast in holder, its middle at a point: the frames of look's effect
## at its effect_scale, run through once.
static func blast(holder: Node, at: Vector2, look: Dictionary) -> void:
	var art := String(look.get("effect", ""))
	var frames := AssetDB.get_frames(art) if not art.is_empty() else null
	if frames == null or not frames.has_animation("idle") or frames.get_frame_count("idle") == 0:
		return
	# A copy: the spell's own frames are shared with the run.
	frames = frames.duplicate()
	var sprite := AnimatedSprite2D.new()
	sprite.sprite_frames = frames
	sprite.position = at
	sprite.scale = Vector2.ONE * float(look.get("effect_scale", 1.0))
	holder.add_child(sprite)
	frames.set_animation_loop("idle", false)
	sprite.play("idle")
	sprite.animation_finished.connect(sprite.queue_free)


# A small Hero at each side, facing the anvil, casting once.
func _add_casters(at: Vector2, look: Dictionary, town_id: String) -> void:
	var apart := float(look.get("caster_apart", 110.0))
	for i in CASTERS.size():
		var side := -1.0 if i == 0 else 1.0
		var frames := AssetDB.get_frames(CASTER_ART % [town_id, CASTERS[i]])
		if frames == null or not frames.has_animation("idle") or frames.get_frame_count("idle") <= 1:
			continue
		# A copy: the shared frames are left as they are.
		frames = frames.duplicate()
		frames.set_animation_loop("idle", false)
		var caster := AnimatedSprite2D.new()
		caster.sprite_frames = frames
		caster.scale = Vector2.ONE * float(look.get("caster_scale", 0.6))
		# The art faces right: the one on the right is turned to face the anvil.
		caster.flip_h = side > 0.0
		caster.position = at + Vector2(side * apart, float(look.get("caster_down", 40.0)))
		var anchors: Dictionary = frames.get_meta("anchors", {})
		var first := frames.get_frame_texture("idle", 0)
		var anchor: Vector2 = anchors.get("idle", first.get_size() * Vector2(0.5, 1.0))
		caster.centered = false
		caster.offset = -anchor if side < 0.0 else Vector2(anchor.x - first.get_size().x, -anchor.y)
		add_child(caster)
		caster.play("idle")
