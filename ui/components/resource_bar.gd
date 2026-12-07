class_name ResourceBar
extends HBoxContainer
## HoMM3's row of resource icons with amounts.

const ART := "ui/resource/"


func _init() -> void:
	theme = UIKit.theme()
	alignment = BoxContainer.ALIGNMENT_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", UIKit.size("resource_separation"))


## amounts is {resource: amount}. Every resource is listed, 0 if absent, unless
## only_given. Resources in short are written in the "not enough" color.
func show_amounts(amounts: Dictionary, only_given := false, short := {}) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	for resource in TownRules.RESOURCES:
		if only_given and not amounts.has(resource):
			continue
		var entry := HBoxContainer.new()
		entry.name = resource
		var icon := TextureRect.new()
		icon.texture = AssetDB.get_texture(ART + resource)
		icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		var label := Label.new()
		label.text = str(int(amounts.get(resource, 0)))
		if short.has(resource):
			label.add_theme_color_override("font_color", theme.get_color("town_unaffordable", "UIKit"))
		entry.add_child(icon)
		entry.add_child(label)
		add_child(entry)
