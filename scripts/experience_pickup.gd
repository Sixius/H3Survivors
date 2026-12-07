class_name ExperiencePickup
extends Node2D
## Experience lying on the ground. Pooled; ExperienceManager moves and collects it.
## Its worth shows in its color (feel.json's experience_pickup tiers) and size.
## Its picture is experience_pickup.art (HoMM3's small crystal), or the
## placeholder ART without it.

const ART := "ui/experience"
const HUE := preload("res://scripts/effects/hue.gdshader")

## One shared material per tint, so crystals of a color still draw together.
static var _materials: Dictionary = {}

var value := 0
## Set once the Hero's pull has caught it; it then flies to them.
var pulled := false
var speed := 0.0
## How much further out than the edge it lies while dragged along, or below 0
## until first dragged.
var drag_depth := -1.0

@onready var _sprite: Sprite2D = $Sprite


## Makes a pooled pickup fresh, worth amount Experience.
func setup(amount: int) -> void:
	value = amount
	pulled = false
	speed = 0.0
	drag_depth = -1.0
	var art := String(JsonFile.feel("experience_pickup").get("art", ART))
	_sprite.texture = AssetDB.get_texture(art if AssetDB.has_texture(art) else ART)
	_sprite.flip_h = bool(JsonFile.feel("experience_pickup").get("mirror", false))
	_refresh()


## Takes in another pickup's worth.
func add(amount: int) -> void:
	value += amount
	_refresh()


## The index of the tier its worth falls in: 0 for the smallest.
func tier() -> int:
	return tier_of(value)


## The tier an amount of Experience falls in: the last whose "from" it reaches.
static func tier_of(amount: int) -> int:
	var tiers: Array = JsonFile.feel("experience_pickup")["tiers"]
	var result := 0
	for i in tiers.size():
		if amount >= int(tiers[i]["from"]):
			result = i
	return result


# Worth more, looks bigger, and past a tier's start takes its color.
func _refresh() -> void:
	var rules := JsonFile.feel("experience_pickup")
	var tier_rules: Dictionary = rules["tiers"][tier()]
	var above := maxf(value, 1.0) / maxf(float(tier_rules["from"]), 1.0)
	var size := clampf(tier_rules["min_size"] + log(above) * rules["size_per_log"],
			tier_rules["min_size"], tier_rules["max_size"])
	_sprite.scale = Vector2.ONE * size / _sprite.texture.get_width()
	_sprite.material = _material(tier_rules["tint"])


# The shared hue-shift material for a tint; null for no tint (the art's own colour).
static func _material(tint: String) -> ShaderMaterial:
	if tint.is_empty():
		return null
	if not _materials.has(tint):
		var tinted := ShaderMaterial.new()
		tinted.shader = HUE
		tinted.set_shader_parameter("hue_color", Color(tint))
		_materials[tint] = tinted
	return _materials[tint]
