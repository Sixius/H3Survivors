extends Node
## Every texture is loaded here by id, e.g. "creature/skeleton".
## Order: assets/imported/ (or the user folder's, see imported_root()), then any
## stand-in folder (add_stand_in_root()), then assets/placeholder/, then a
## generated square.
##
## Animations are a folder <id>/ holding every frame on one sheet.png, and a
## meta.json: {"idle": {"fps": 8, "anchor": [16, 30], "size": [40, 32],
## "frames": [[x, y, w, h, left, top], ...]}, ...}. A frame is the sheet's
## rectangle (x, y, w, h) placed at (left, top) on an empty frame of that size,
## so see-through edges are not stored. The anchor is the frame pixel that sits
## on the unit's position. Optional directional groups (idle_up, move_down_right
## and so on) face away from the plain ones, which face right. Optional groups in
## OPTIONAL_GROUPS are only there when the art has them, and so are a shooter's
## AIMED_GROUPS (HoMM3's shooting up and down, still facing right), and a
## creature's MELEE_GROUPS (defending, striking up and down). A shooter's
## meta.json may also hold "launch" ({up, middle, down: [x, y]} from the anchor)
## and "climax" (the frame of its shooting, counted from 1, at which the shot
## leaves), kept on the SpriteFrames as the "launch" and "climax" metadata.

const PROJECT_IMPORTED := "res://assets/imported/"
## Where the player's own import goes in GameFolder, in an exported build that ships without art.
const USER_IMPORTED := "imported/"
## The export feature of the bot's own release build (export_presets.cfg's "Bot").
const BOT_BUILD := "bot"
## The environment variable naming the imported art (with a trailing "/") for the
## bot's release build, which has none inside (tools/autoplay-seeds.ps1).
const BOT_ART := "H3_BOT_ART"
const FALLBACK_SIZE := 32
## The game's own icon, from the importer.
const WINDOW_ICON := "ui/app_icon"
const GROUPS: Array[String] = ["idle", "move", "attack", "shoot", "hit", "death"]
const LOOPING_GROUPS: Array[String] = ["idle", "move"]
## Devils' way of getting about: gone from one place, then there in another.
const OPTIONAL_GROUPS: Array[String] = ["vanish", "appear"]
## A shooter's shots up and down; "shoot" is its straight one.
const AIMED_GROUPS: Array[String] = ["shoot_up", "shoot_down"]
## A creature's defending and its blows up and down; "attack" is its straight one.
const MELEE_GROUPS: Array[String] = ["defend", "attack_up", "attack_down"]
## HoMM3's casting, straight, up and down, where the art has it.
const CAST_GROUPS: Array[String] = ["cast", "cast_up", "cast_down"]
## HoMM3's steps into and out of a walk, where the art has them.
const STEP_GROUPS: Array[String] = ["move_start", "move_stop"]
## A creature turning from facing right to facing the player, played by UnitSprite
## as it turns round, then mirrored and backwards.
const TURN_GROUP := "turn"
const DIRECTIONS: Array[String] = ["up", "up_right", "down_right", "down"]
const BALANCE_PATH := "res://data/balance.json"
## Used by single-image art, which has no meta.json.
const STILL_FPS := 8.0
## An Ultimate skill has no picture of its own: its Expert one, marked with a U
## in the lower right corner.
## After the id of art drawn in the player's colour: the same art for players
## 1 to 7 (Settings.player_color), made by the importer. The first player's
## (red) has the plain id, as has art that has no colours.
const PLAYER_SUFFIX := "_player%d"
const SKILL_ART := "skill/"
const ULTIMATE_SUFFIX := "_ultimate"
const EXPERT_SUFFIX := "_expert"
const U_MARK: Array[String] = ["XX...XX", "XX...XX", "XX...XX", "XX...XX", "XX...XX", "XX...XX", "XX...XX", ".XXXXX.", "..XXX.."]
const U_MARGIN := 2
const U_COLOR := Color(1.0, 0.85, 0.3)
const U_EDGE := Color(0.1, 0.05, 0.0)

## For the debug console's slow_loads: called with (id, true) before art is
## read from disk and with (id, false) after; the same with "size of <id>"
## round measuring a creature's picture.
var load_watcher := Callable()

var _textures: Dictionary[String, Texture2D] = {}
var _frames: Dictionary[String, SpriteFrames] = {}
var _fonts: Dictionary[String, Font] = {}
var _unit_scales: Dictionary = {}
var _body_widths: Dictionary[String, float] = {}
var _body_heights: Dictionary[String, float] = {}
var _body_middles: Dictionary[String, float] = {}
var _solid_rects: Dictionary[String, Rect2] = {}
## has_texture() answers, as asking the disk each time is slow (shots ask every frame).
var _has_art: Dictionary[String, bool] = {}
## Id -> what sheet_folder() found.
var _sheet_folders: Dictionary[String, String] = {}
var _roots: Array[String] = [imported_root(), "res://assets/placeholder/"]
## The player's colour the art now loaded was looked up for.
var _player_color := 0
## Reads art before its first use (load_ahead()).
var _queue := ArtQueue.new()


func _ready() -> void:
	_player_color = Settings.player_color
	add_child(_queue)
	AssetUse.start(imported_root())
	# The windows' words as rewritten (data/ui_texts.json).
	UIText.install()
	# Words in {braces} on any label are written in gold.
	get_tree().node_added.connect(GoldWords.added)
	Settings.changed.connect(_on_settings_changed)
	_show_window_icon()


# Another colour: everything is looked up afresh, the theme's frames too.
# Controls made earlier keep what they show.
func _on_settings_changed() -> void:
	if Settings.player_color == _player_color:
		return
	_player_color = Settings.player_color
	clear_cache()
	UIKit.reload()


# The ids to look for, in turn: the art in the player's colour, then the plain one.
func _colored(id: String) -> Array[String]:
	if _player_color == 0:
		return [id]
	return [id + PLAYER_SUFFIX % _player_color, id]


## The project's imported art, which a build may also carry packed inside. An
## exported build without it reads what the player imported into GameFolder:
## a whole import still loose (newer than any pack), else the art pack (ArtPack).
static func imported_root() -> String:
	if not ArtPack.is_used():
		return PROJECT_IMPORTED
	if OS.has_feature(BOT_BUILD) and OS.has_environment(BOT_ART):
		return OS.get_environment(BOT_ART)
	if ArtPack.has_whole_import():
		return ArtPack.loose_folder()
	var packed := ArtPack.root()
	return ArtPack.loose_folder() if packed.is_empty() else packed


## The texture for an id such as "creature/skeleton", loaded once and kept.
## Never null: missing art comes back as a coloured square.
func get_texture(id: String) -> Texture2D:
	if not _textures.has(id):
		watch(id, true)
		_textures[id] = _load_texture(id)
		watch(id, false)
	return _textures[id]


# Fonts must go before the text server does, or they are reported as leaked.
func _exit_tree() -> void:
	_queue.drop()
	_fonts.clear()
	AssetUse.save()


## A bitmap font by id, or null when there is none to be had.
func get_font(id: String) -> Font:
	if not _fonts.has(id):
		_fonts[id] = _load_font(id)
	return _fonts[id]


## Text imported from the game, as {key: text}; {} when there is none.
func get_texts(id: String) -> Dictionary:
	var path := _roots[0] + id + ".json"
	if not FileAccess.file_exists(path):
		return {}
	AssetUse.seen(path)
	return JsonFile.load_dict(path)


## How large units of this id's kind ("creature/...", "hero/...") are drawn.
func unit_scale(id: String) -> float:
	if _unit_scales.is_empty():
		var scales: Variant = JsonFile.load_field(BALANCE_PATH, "unit_scale")
		if scales is Dictionary:
			_unit_scales = scales
	return _unit_scales.get(id.get_slice("/", 0), 1.0)


## Width in pixels of what is drawn in the first idle frame, before scaling.
func body_width(id: String) -> float:
	if not _body_widths.has(id):
		var frames := get_frames(id)
		watch("size of " + id, true)
		_measure_size(id, frames)
		watch("size of " + id, false)
	return _body_widths[id]


## Height in pixels of what is drawn in the first idle frame above the art's
## anchor (its feet), before scaling.
func body_height(id: String) -> float:
	if not _body_heights.has(id):
		var frames := get_frames(id)
		watch("size of " + id, true)
		_measure_size(id, frames)
		watch("size of " + id, false)
	return _body_heights[id]


# Works out body_width() and body_height() together. sheet: the picture the
# frames are cut from where it is at hand, as reading a texture back from the
# graphics card holds up the frame (1 to 4 ms).
func _measure_size(id: String, frames: SpriteFrames, sheet: Image = null) -> void:
	var texture := frames.get_frame_texture("idle", 0)
	var image: Image = null
	if sheet != null and texture is AtlasTexture:
		image = sheet.get_region(Rect2i((texture as AtlasTexture).region))
	else:
		image = texture.get_image()
	var used := image.get_used_rect()
	# A frame cut from a sheet keeps the empty space above it as a margin,
	# which its image leaves out; the anchor counts from the top of the whole
	# frame (the boss Air Elemental's bar stood 29 px too high).
	var top := (texture as AtlasTexture).margin.position.y if texture is AtlasTexture else 0.0
	var anchors: Dictionary = frames.get_meta("anchors", {})
	var feet: float = (anchors.get("idle", Vector2(0.0, top + image.get_height())) as Vector2).y
	_body_widths[id] = used.size.x
	_body_heights[id] = maxf(feet - top - used.position.y, 0.0)


## How far in front of its feet the middle of a creature's body is, in pixels
## before scaling (below 0: behind), as the art faces: half of the solid pixels
## between low and high pixels above the feet lie either side of it, so a staff
## or a tail hardly counts. 0 when nothing is there.
func body_middle(id: String, low: float, high: float) -> float:
	var key := "%s|%s|%s" % [id, low, high]
	if not _body_middles.has(key):
		_body_middles[key] = _measure_middle(get_frames(id), low, high)
	return _body_middles[key]


# body_middle() of these frames, measured pixel by pixel.
static func _measure_middle(frames: SpriteFrames, low: float, high: float) -> float:
	var texture := frames.get_frame_texture("idle", 0) if frames.has_animation("idle") else null
	if texture == null:
		return 0.0
	var image := texture.get_image()
	if image == null or image.is_empty():
		return 0.0
	if image.is_compressed():
		image.decompress()
	# A frame cut from a sheet leaves its empty margin out of its image.
	var corner := (texture as AtlasTexture).margin.position if texture is AtlasTexture else Vector2.ZERO
	var anchors: Dictionary = frames.get_meta("anchors", {})
	var size := texture.get_size()
	var feet: Vector2 = (anchors.get("idle", Vector2(size.x / 2.0, size.y)) as Vector2) - corner
	var columns := PackedInt32Array()
	columns.resize(image.get_width())
	var solid := 0
	for y in range(maxi(floori(feet.y - high), 0), mini(ceili(feet.y - low), image.get_height())):
		for x in image.get_width():
			if image.get_pixel(x, y).a > 0.9:
				columns[x] += 1
				solid += 1
	var passed := 0
	for x in columns.size():
		passed += columns[x]
		if solid > 0 and passed * 2 >= solid:
			return x + 0.5 - feet.x
	return 0.0


## The box round the solid pixels of a group's first frame, in the frame's
## canvas: HoMM3's shadows are half see-through, so they are left out. trim: the
## share of the solid pixels left off each side, so a thin flagpole or a stray
## sparkle doesn't stretch it. The whole frame when its pixels can't be read.
func solid_rect(id: String, group := "idle", trim := 0.0) -> Rect2:
	var key := "%s|%s|%s" % [id, group, trim]
	if not _solid_rects.has(key):
		var frames := get_frames(id)
		var texture := frames.get_frame_texture(group, 0) if frames.has_animation(group) else null
		_solid_rects[key] = solid_rect_of(texture, trim)
	return _solid_rects[key]


## solid_rect for one frame, not kept. An empty Rect2 for no frame.
static func solid_rect_of(frame: Texture2D, trim := 0.0) -> Rect2:
	if frame == null:
		return Rect2()
	var body := Rect2(Vector2.ZERO, frame.get_size())
	var image: Image = null
	var corner := Vector2i.ZERO
	if frame is AtlasTexture and (frame as AtlasTexture).atlas != null:
		var atlas := frame as AtlasTexture
		var sheet := atlas.atlas.get_image()
		if sheet != null:
			image = sheet.get_region(Rect2i(atlas.region))
			corner = Vector2i(atlas.margin.position)
	else:
		image = frame.get_image()
	if image == null or image.is_empty():
		return body
	if image.is_compressed():
		image.decompress()
	var columns := PackedInt32Array()
	columns.resize(image.get_width())
	var rows := PackedInt32Array()
	rows.resize(image.get_height())
	var solid := 0
	for y in image.get_height():
		for x in image.get_width():
			if image.get_pixel(x, y).a > 0.99:
				columns[x] += 1
				rows[y] += 1
				solid += 1
	if solid == 0:
		return body
	var across := _trimmed_span(columns, solid * trim)
	var down := _trimmed_span(rows, solid * trim)
	return Rect2(Vector2(corner) + Vector2(across.x, down.x), Vector2(across.y - across.x, down.y - down.x))


# The span [low, high) of counts once cut of them are left off each end.
static func _trimmed_span(counts: PackedInt32Array, cut: float) -> Vector2:
	var low := 0
	var seen := 0
	for i in counts.size():
		seen += counts[i]
		if seen > cut:
			low = i
			break
	var high := counts.size()
	seen = 0
	for i in range(counts.size() - 1, -1, -1):
		seen += counts[i]
		if seen > cut:
			high = i + 1
			break
	return Vector2(low, high)


## True when there is real art for the id, not just the generated square.
func has_texture(id: String) -> bool:
	var known: Variant = _has_art.get(id)
	if known != null:
		return known
	var found := _find_texture(id)
	_has_art[id] = found
	return found


# Asks the disk (has_texture() keeps the answer). Forged artifacts and Ultimate
# skills are drawn from other pictures, so they count as found when those are.
func _find_texture(id: String) -> bool:
	if _is_forged(id):
		return ArtifactForge.parts(id.trim_prefix(ArtifactForge.ART)).all(func(part: String) -> bool:
			return has_texture(ArtifactForge.ART + part))
	if _is_ultimate_skill(id):
		return has_texture(id.trim_suffix(ULTIMATE_SUFFIX) + EXPERT_SUFFIX)
	return _roots.any(func(root: String) -> bool:
		var path := root + id + ".png"
		return FileAccess.file_exists(path) or ResourceLoader.exists(path))


## For the data validator: {"found": there is art for the id, "problems": what
## can't be read of it}. Art may be an animation folder or a single image; none
## at all is no problem, as a square is drawn instead.
func inspect_art(id: String) -> Dictionary:
	var problems: PackedStringArray = []
	for root in _roots:
		var base := root + id
		var found := false
		if FileAccess.file_exists(base + "/meta.json"):
			found = true
			var meta: Variant = JSON.parse_string(FileAccess.get_file_as_string(base + "/meta.json"))
			if not meta is Dictionary:
				problems.append("%s/meta.json is not a JSON object" % base)
			if FileAccess.file_exists(base + "/sheet.png") and not _is_png(base + "/sheet.png"):
				problems.append("%s/sheet.png is not a readable PNG" % base)
		if FileAccess.file_exists(base + ".png"):
			found = true
			if not _is_png(base + ".png"):
				problems.append("%s.png is not a readable PNG" % base)
		if found or ResourceLoader.exists(base + ".png"):
			return {"found": true, "problems": problems}
	return {"found": false, "problems": problems}


func _is_png(path: String) -> bool:
	return Image.new().load_png_from_buffer(FileAccess.get_file_as_bytes(path)) == OK


## The animations for an id, loaded once and kept (sooner by load_ahead()).
## Every group in GROUPS exists in the result. Anchors, where the art has them,
## are in the "anchors" metadata as {group: Vector2}.
func get_frames(id: String) -> SpriteFrames:
	if not _frames.has(id):
		watch(id, true)
		var ahead := _queue.take(id)
		_frames[id] = ahead if ahead != null else _load_frames(id)
		watch(id, false)
	return _frames[id]


## Reads these animations from disk before they are first used, the first ones
## first and at most `most` of them at once, in place of those asked for before
## (none: stop, and let go of what wasn't used). See ArtQueue.
func load_ahead(ids: Array[String], most: int) -> void:
	if ids.is_empty():
		_queue.drop()
	else:
		_queue.want(ids, most)


## Whether an id's animations are loaded and in use.
func has_frames(id: String) -> bool:
	return _frames.has(id)


## The folder with an id's animation sheet that get_frames() would read, or ""
## when it would draw something else (a single picture, a packed resource).
func sheet_folder(id: String) -> String:
	if not _sheet_folders.has(id):
		_sheet_folders[id] = _find_sheet_folder(id)
	return _sheet_folders[id]


## The ids of the animation folders in an id's folder: "spell/haste" gives
## "spell/haste/hit". Asks the disk each time.
func folders_in(id: String) -> Array[String]:
	var ids: Array[String] = []
	for root in _roots:
		if not DirAccess.dir_exists_absolute(root + id):
			continue
		for name in DirAccess.get_directories_at(root + id):
			if not id + "/" + name in ids:
				ids.append(id + "/" + name)
	return ids


# sheet_folder() from the disk: up to a dozen looks for files.
func _find_sheet_folder(id: String) -> String:
	for root in _roots:
		for name: String in _colored(id):
			var folder := root + name
			if FileAccess.file_exists(folder + "/sheet.png"):
				return folder if FileAccess.file_exists(folder + "/meta.json") else ""
			if FileAccess.file_exists(folder + ".png") or ResourceLoader.exists(folder + "/sheet.png") \
					or ResourceLoader.exists(folder + ".png"):
				return ""
	return ""


## Reads into["folder"]'s sheet into "image" and "meta", left out when they
## can't be read. For ArtQueue's worker thread: only files and an Image of its
## own, no textures and nothing else of AssetDB's.
static func read_sheet(into: Dictionary) -> void:
	var image := Image.new()
	if image.load_png_from_buffer(FileAccess.get_file_as_bytes(into["folder"] + "/sheet.png")) != OK:
		return
	var meta: Variant = JSON.parse_string(FileAccess.get_file_as_string(into["folder"] + "/meta.json"))
	if meta is Dictionary:
		into["image"] = image
		into["meta"] = meta


## Counts a sheet read ahead as used (AssetUse), once it is.
func count_sheet(folder: String) -> void:
	AssetUse.seen(folder + "/sheet.png")


## The frames of a sheet already read from folder: ArtQueue's last step.
func frames_from(id: String, folder: String, image: Image, meta: Dictionary) -> SpriteFrames:
	watch("ahead " + id, true)
	var frames := _build_sheet(ImageTexture.create_from_image(image), meta, folder + "/meta.json")
	if frames != null:
		_measure_size(id, frames, image)
	watch("ahead " + id, false)
	return frames


## Tells load_watcher that something the art holds a frame up with starts or ends.
func watch(id: String, starting: bool) -> void:
	if load_watcher.is_valid():
		load_watcher.call(id, starting)


## What the importer wrote about its last complete run, or {} if there was none.
func import_report() -> Dictionary:
	var path := _roots[0] + "import_report.json"
	return JsonFile.load_dict(path) if FileAccess.file_exists(path) else {}


## Looks for the player's import where imported_root() now says, as after
## GameFolder.begin_install() has moved it into the new install, or an import
## or packing has finished. keep_loaded keeps what is loaded, for the same art
## in another place (as once packed).
func refresh_roots(keep_loaded := false) -> void:
	if _roots[0] != imported_root():
		_roots[0] = imported_root()
		_has_art.clear()
		_sheet_folders.clear()
		AssetUse.follow(_roots[0])
		if not keep_loaded:
			clear_cache()
	_show_window_icon()


# The window's and taskbar's icon: HoMM3's own, once imported (the importer
# takes it from Heroes3.exe); until then the project's. The Desktop shortcut
# gets it too (GameFolder.refresh_shortcut_icon).
func _show_window_icon() -> void:
	var image := window_icon()
	if image != null:
		DisplayServer.set_icon(image)
		GameFolder.refresh_shortcut_icon(image)


## HoMM3's icon as imported (WINDOW_ICON), or null before an import.
func window_icon() -> Image:
	for root: String in _roots.slice(0, _roots.size() - 1):
		var path: String = root + WINDOW_ICON + ".png"
		if FileAccess.file_exists(path):
			var image := Image.new()
			return image if image.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) == OK else null
	return null


## Looks in folder (with a trailing "/") after the player's import and before the
## placeholders, as in an earlier install's art for the install screen while
## updating it. Loaded art is dropped, so the next lookups find it.
func add_stand_in_root(folder: String) -> void:
	if folder in _roots:
		return
	_roots.insert(_roots.size() - 1, folder)
	clear_cache()


## Forget loaded files, so replaced art is picked up without a restart.
func clear_cache() -> void:
	_queue.drop()
	ArtifactForge.clear_cache()
	_textures.clear()
	_frames.clear()
	_fonts.clear()
	_unit_scales.clear()
	_body_widths.clear()
	_body_heights.clear()
	_body_middles.clear()
	_solid_rects.clear()
	_has_art.clear()
	_sheet_folders.clear()


# Whether the id is a forged Ultimate Artifact's, whose picture is made from its parts'.
func _is_forged(id: String) -> bool:
	return id.begins_with(ArtifactForge.ART) and ArtifactForge.is_forged(id.trim_prefix(ArtifactForge.ART))


# The first of the roots with a readable font of that id; null for none.
func _load_font(id: String) -> Font:
	for root in _roots:
		var path := root + id + ".fnt"
		if FileAccess.file_exists(path):
			var font := FontFile.new()
			if font.load_bitmap_font(path) != OK:
				push_error("AssetDB: %s is not a readable bitmap font" % path)
				continue
			# Drawn at its own size whatever size is asked for, so it stays sharp.
			font.fixed_size_scale_mode = TextServer.FIXED_SIZE_SCALE_DISABLE
			AssetUse.seen(path)
			return font
	return null


# The imported picture in the player's colour where it has one, else the plain one,
# else what stands in for it.
func _load_texture(id: String) -> Texture2D:
	# An Ultimate Artifact's picture is cut from its parts'.
	if _is_forged(id):
		return ArtifactForge.picture(id.trim_prefix(ArtifactForge.ART))
	for root in _roots:
		for name: String in _colored(id):
			var texture := _load_png(root + name + ".png")
			if texture != null:
				return texture
	if _is_ultimate_skill(id):
		return _ultimate_skill(id)
	return _fallback(id)


func _is_ultimate_skill(id: String) -> bool:
	return id.begins_with(SKILL_ART) and id.ends_with(ULTIMATE_SUFFIX)


# The Expert picture with a U drawn in its lower right corner.
func _ultimate_skill(id: String) -> Texture2D:
	# A copy: the Expert picture itself stays unmarked.
	var image: Image = get_texture(id.trim_suffix(ULTIMATE_SUFFIX) + EXPERT_SUFFIX).get_image().duplicate()
	if image.is_compressed():
		image.decompress()
	image.convert(Image.FORMAT_RGBA8)
	var at := image.get_size() - Vector2i(U_MARK[0].length(), U_MARK.size()) - Vector2i(U_MARGIN, U_MARGIN)
	var inside := Rect2i(Vector2i.ZERO, image.get_size())
	for color: Color in [U_EDGE, U_COLOR]:
		for row in U_MARK.size():
			for column in U_MARK[row].length():
				if U_MARK[row][column] != "X":
					continue
				var reach := 1 if color == U_EDGE else 0
				for dy in range(-reach, reach + 1):
					for dx in range(-reach, reach + 1):
						var pixel := at + Vector2i(column + dx, row + dy)
						if inside.has_point(pixel):
							image.set_pixelv(pixel, color)
	return ImageTexture.create_from_image(image)


# Reads the PNG itself when it is on disk, so art written or replaced outside
# the editor shows up without a reimport. Exported builds only have the resource.
func _load_png(path: String) -> Texture2D:
	if FileAccess.file_exists(path):
		var image := Image.new()
		if image.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) != OK:
			push_error("AssetDB: %s is not a readable PNG" % path)
			return null
		AssetUse.seen(path)
		return ImageTexture.create_from_image(image)
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null


# A plain square for art that is missing. Its colour comes from the id, so the
# same missing art always looks the same and two missing pieces look different.
func _fallback(id: String) -> Texture2D:
	var image := Image.create_empty(FALLBACK_SIZE, FALLBACK_SIZE, false, Image.FORMAT_RGBA8)
	image.fill(Color.from_hsv(float(absi(id.hash()) % 360) / 360.0, 0.6, 0.8))
	return ImageTexture.create_from_image(image)


# Looks in each root in turn for an animation folder, then a single picture;
# a coloured square if neither is found anywhere.
func _load_frames(id: String) -> SpriteFrames:
	for root in _roots:
		for name: String in _colored(id):
			var folder := root + name
			if DirAccess.dir_exists_absolute(folder):
				var animated := _load_sheet(folder)
				if animated != null:
					return animated
			var still := _load_png(folder + ".png")
			if still != null:
				return _still_frames(still)
	return _still_frames(_fallback(id))


# One picture standing in for every animation group, for art that doesn't move.
func _still_frames(texture: Texture2D) -> SpriteFrames:
	var frames := _empty_frames()
	for group in GROUPS:
		frames.add_frame(group, texture)
		frames.set_animation_speed(group, STILL_FPS)
	return frames


# Every animation group with no frames in it yet, the looping ones set to loop.
func _empty_frames() -> SpriteFrames:
	var frames := SpriteFrames.new()
	frames.remove_animation("default")
	for group in GROUPS:
		frames.add_animation(group)
		frames.set_animation_loop(group, group in LOOPING_GROUPS)
	return frames


# Null when the folder has no sheet. A group without frames borrows idle's,
# except shoot, which borrows attack's where there is one.
func _load_sheet(folder: String) -> SpriteFrames:
	var sheet := _load_png(folder + "/sheet.png")
	if sheet == null:
		return null
	var meta_path := folder + "/meta.json"
	return _build_sheet(sheet, _load_meta(meta_path), meta_path)


# The groups meta names, cut from the sheet. Null, with an error, when it names
# none.
func _build_sheet(sheet: Texture2D, meta: Dictionary, meta_path: String) -> SpriteFrames:
	var known := GROUPS + _directional_groups() + OPTIONAL_GROUPS + AIMED_GROUPS + MELEE_GROUPS \
			+ CAST_GROUPS + STEP_GROUPS + [TURN_GROUP]
	var found: Array = meta.keys().filter(func(group: Variant) -> bool: return group in known)
	if found.is_empty():
		push_error("AssetDB: %s names no animation" % meta_path)
		return null
	var frames := _empty_frames()
	var anchors: Dictionary[String, Vector2] = {}
	var stand_in: String = "idle" if found.has("idle") else found[0]
	var wanted := GROUPS.duplicate()
	for group in _directional_groups() + OPTIONAL_GROUPS + AIMED_GROUPS + MELEE_GROUPS + CAST_GROUPS + STEP_GROUPS \
			+ [TURN_GROUP]:
		if found.has(group):
			wanted.append(group)
			frames.add_animation(group)
			frames.set_animation_loop(group, group in _directional_groups())
	for group: String in wanted:
		var source: String = group if found.has(group) else stand_in
		if group == "shoot" and not found.has(group) and found.has("attack"):
			source = "attack"
		var info: Variant = meta[source]
		if not info is Dictionary:
			push_error("AssetDB: %s: field '%s' must be an object" % [meta_path, source])
			info = {}
		for texture in _sheet_frames(sheet, info, "%s: field '%s'" % [meta_path, source]):
			frames.add_frame(group, texture)
		var fps: Variant = info.get("fps")
		if (fps is float or fps is int) and fps > 0:
			frames.set_animation_speed(group, fps)
		else:
			push_error("AssetDB: %s: field '%s.fps' must be a positive number" % [meta_path, source])
			frames.set_animation_speed(group, STILL_FPS)
		var anchor: Variant = info.get("anchor")
		if anchor is Array and anchor.size() == 2:
			anchors[group] = Vector2(anchor[0], anchor[1])
		else:
			push_error("AssetDB: %s: field '%s.anchor' must be [x, y]" % [meta_path, source])
	frames.set_meta("anchors", anchors)
	# A shooter's launch points from HoMM3, as {aim: Vector2} from the anchor.
	var launch: Variant = meta.get("launch")
	if launch is Dictionary:
		var points: Dictionary[String, Vector2] = {}
		for aim: String in launch:
			var point: Variant = launch[aim]
			if point is Array and point.size() == 2:
				points[aim] = Vector2(point[0], point[1])
		frames.set_meta("launch", points)
	var climax: Variant = meta.get("climax")
	if (climax is int or climax is float) and climax >= 1:
		frames.set_meta("climax", int(climax))
	return frames


# One group's frames, cut from the sheet without copying it.
func _sheet_frames(sheet: Texture2D, info: Dictionary, where: String) -> Array[Texture2D]:
	var result: Array[Texture2D] = []
	var size: Variant = info.get("size")
	var places: Variant = info.get("frames")
	if not (size is Array and size.size() == 2):
		push_error("AssetDB: %s.size must be [w, h]" % where)
		return result
	if not places is Array:
		push_error("AssetDB: %s.frames must be a list" % where)
		return result
	for place: Variant in places:
		if not (place is Array and place.size() == 6):
			push_error("AssetDB: %s.frames: each must be [x, y, w, h, left, top]" % where)
			continue
		var frame := AtlasTexture.new()
		frame.atlas = sheet
		frame.region = Rect2(place[0], place[1], place[2], place[3])
		# Empty space around the region, so the frame keeps its whole size.
		frame.margin = Rect2(place[4], place[5], size[0] - place[2], size[1] - place[3])
		result.append(frame)
	return result


# "idle_up", "idle_up_right", ... "move_down": the looping groups in each direction.
func _directional_groups() -> Array[String]:
	var result: Array[String] = []
	for group in LOOPING_GROUPS:
		for direction in DIRECTIONS:
			result.append(group + "_" + direction)
	return result


# A sheet's meta.json; {} and an error when it is missing or broken.
func _load_meta(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("AssetDB: %s is missing" % path)
		return {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary:
		push_error("AssetDB: %s is not a JSON object" % path)
		return {}
	return data
