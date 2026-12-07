class_name ArtWindow
extends Control
## A window drawn on one of HoMM3's pictures, with things placed at the
## picture's own positions. Without the art it is a plain panel, and with no
## id it has nothing behind it.


func _init(background_id: String, extent: Vector2) -> void:
	theme = UIKit.theme()
	size = extent
	custom_minimum_size = extent
	if background_id.is_empty():
		return
	var back: Control
	if AssetDB.has_texture(background_id):
		var art := TextureRect.new()
		art.texture = AssetDB.get_texture(background_id)
		back = art
	else:
		var panel := Panel.new()
		panel.add_theme_stylebox_override("panel", theme.get_stylebox("panel", "HommPanel"))
		back = panel
		back.size = extent
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(back)


## A line of text in a box of the picture, cut off where it runs over.
func label(rect: Rect2, text: String, variation := &"HommOutlinedLabel",
		align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var line := Label.new()
	line.text = text
	line.theme_type_variation = variation
	line.horizontal_alignment = align
	line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.clip_text = true
	# Sized once in the window, so it measures with the window's font.
	add_child(line)
	line.position = rect.position
	line.size = rect.size
	return line


## The picture at its own size; null if there is no art for the id.
func picture(id: String, at: Vector2) -> TextureRect:
	if not AssetDB.has_texture(id):
		return null
	var art := TextureRect.new()
	art.texture = AssetDB.get_texture(id)
	art.position = at
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(art)
	return art


## A place that can be picked, over something already drawn or a picture of its own.
func hotspot(rect: Rect2, hint: String, action: Callable, art_id := "") -> ChoiceIcon:
	var art: Texture2D = AssetDB.get_texture(art_id) if AssetDB.has_texture(art_id) else null
	var spot := ChoiceIcon.new(art, rect.size, hint)
	spot.position = rect.position
	spot.focus_entered.connect(spot.set_chosen.bind(true))
	spot.focus_exited.connect(spot.set_chosen.bind(false))
	spot.pressed.connect(action)
	add_child(spot)
	return spot


## The game's picture button <art>_normal and so on, or a plain one reading text.
func image_button(art: String, text: String, rect: Rect2, hint := "") -> HommButton:
	var button: HommButton
	if AssetDB.has_texture(art + "_normal"):
		button = HommImageButton.new(art, hint)
	else:
		button = HommButton.new(text, hint)
		button.custom_minimum_size = rect.size
	button.position = rect.position
	button.size = rect.size
	add_child(button)
	return button


## A hint line along the given strip of the picture.
func status_bar(rect: Rect2) -> StatusBar:
	var bar := StatusBar.new()
	add_child(bar)
	bar.place(rect)
	return bar
