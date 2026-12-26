class_name PrisonShow
extends Control
## "Faces behind bars": the Prison's game-show reveal. The world dims, the
## Prison bounces in, Hero faces flick behind wobbling bars and slow down with
## the jingle, then the bars snap and the freed Hero pops out in a gold frame
## with confetti in the player colours, under the game's own spell art (a
## Prayer beam, Fortune's horseshoe), turning sun rays and twinkling stars,
## while that Hero rides off to the left on the adventure map's mount.
## A rarer jingle (show "rare" or "jackpot") adds a gold flash, Mirth's eagles,
## fireworks and, for the jackpot, lights running through the player colours,
## a shower of gold and a screen shake.
## It plays for as long as the jingle, then waits on its OK (the checkmark),
## which shows from the reveal on; the Hero was rolled before it began.
##
## A Prison may free two or three Heroes: each has a cell of its own, and the
## second and third only pop in part-way through the faces (more_cells_at), so
## the luck isn't given away at the start. Until then every show looks the same.
##
## request: the Prison's window request (free_hero.gd), with heroes (each id,
## name and line), text, music and flash. Set it up before adding it.

## Sent once when OK is pressed (or skip() called); always "".
signal chosen(choice: String)

const PRISON_ART := "ui/map_object/prison"
const GOLD_ART := "ui/resource/gold"
const CLICK_SOUND := "sfx/button"
const SNAP_SOUND := "sfx/prison/snap"
const FREE_SOUND := "sfx/prison/free"
const FIREWORK_SOUND := "sfx/prison/firework"
const COIN_SOUND := "sfx/pickup_1"
const CELL_SOUND := "sfx/prison/treasure"
const SHOWS: Array[String] = ["base", "rare", "jackpot"]

## For tests: seconds the show lasts, and the faces it flicks through, in order.
var length := 0.0
var faces: Array[String] = []
## Seconds into the show at which each face appears.
var face_times: Array[float] = []

var _request: Dictionary = {}
## The Heroes freed, each {id, name, line}; a cell for each.
var _heroes: Array = []
## The faces of the second and third cells, each as long as faces.
var _cell_faces: Array[Array] = []
## Seconds into the show at which each cell appears.
var _cells_at: Array[float] = []
## Cells showing so far, and how far they have moved apart to make room.
var _cells := 0
var _spread := 0.0
## Shockwaves: {at, middle, radius}, at in show seconds.
var _rings: Array[Dictionary] = []
var _riders: Array[AnimatedSprite2D] = []
var _feel: Dictionary = {}
var _flash := "base"
var _time := 0.0
## Seconds since the show began; unlike _time it runs on after the jingle, so
## the lights, rays and stars keep moving while the show waits on its OK.
var _alive := 0.0
var _reveal_at := 0.0
var _revealed := false
var _done := false
var _face := -1
var _face_changed_at := -10.0
var _stage := Control.new()
## Ends the show; shown from the reveal on.
var ok_button: Control
var _banner := VBoxContainer.new()
## The first freed Hero riding away from the Prison, from the reveal on; null
## without the Hero's map art.
var rider: AnimatedSprite2D
var _textures: Dictionary[String, Texture2D] = {}
## Moving bits: {kind, p, v, age, life, color, size, angle, spin}.
var _particles: Array[Dictionary] = []
## Bar pieces flying off after the snap: {p, v, angle, spin}.
var _flying_bars: Array[Dictionary] = []
## Spell animations playing: {frames, anchor, p, scale, start, end, behind},
## start and end in _alive seconds.
var _effects: Array[Dictionary] = []
var _twinkles_due := 0.0
## When each firework rocket goes up, in show seconds.
var _rockets_at: Array[float] = []
var _coin_left := 0
## The part of a coin due, carried to the next frame.
var _coins_due := 0.0
var _noise_count := 0
var _noise_seed := 0


## The Prison's request (see above).
func setup(request: Dictionary) -> void:
	_request = request


# Dims the world, builds the stage, banner and OK, starts the jingle and plans
# the faces and fireworks to its length.
func _ready() -> void:
	theme = UIKit.theme()
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_feel = JsonFile.feel("prison_show")
	_flash = _request.get("flash", "base")
	_heroes = _request.get("heroes", [])
	if _heroes.is_empty():
		_heroes = [{"id": "", "name": "", "line": ""}]
	# By who is freed and the jingle: each Prison flicks its own faces, the same each time.
	_noise_seed = hash([_heroes.map(func(hero: Dictionary) -> String: return String(hero.get("id", ""))),
			_request.get("music", "")])

	var dim := ColorRect.new()
	dim.color = Color.html(_feel["dim"])
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.draw.connect(_draw_stage)
	add_child(_stage)
	_build_banner()
	ok_button = HommImageButton.new("ui/ok") if AssetDB.has_texture("ui/ok_normal") else HommButton.new("OK")
	ok_button.visible = false
	ok_button.pressed.connect(_finish)
	add_child(ok_button)

	# The music stays silent until OK.
	length = AudioDB.play_jingle(_request.get("music", ""), true, true)
	if length <= 0.0:
		length = _feel["fallback_seconds"]
	_reveal_at = length * _feel["reveal"]
	_plan_faces()
	_plan_fireworks()
	if _flash == "jackpot":
		_coin_left = int(_feel["coins"])


## Ends the show now, as OK does (the autoplay bot, tests).
func skip() -> void:
	_finish()


# The jingle never plays on after the show, and the music comes back.
func _exit_tree() -> void:
	AudioDB.stop_jingle()


# Moves the show on: faces and cells before the reveal, fireworks, coins and
# stars after it; then everything that moves, and a redraw.
func _process(delta: float) -> void:
	if _done:
		return
	_time += delta
	_alive += delta
	if not _revealed:
		var due := face_times.bsearch(_time, false) - 1
		if due > _face:
			_face = due
			_face_changed_at = _time
			AudioDB.play_sfx(CLICK_SOUND)
			_tick_sparks()
		while _cells < _cells_at.size() and _time >= _cells_at[_cells] and _time < _reveal_at:
			_cells += 1
			if _cells > 1:
				_another_cell()
		if _time >= _reveal_at:
			_reveal()
	else:
		while not _rockets_at.is_empty() and _time >= _rockets_at[0]:
			_rockets_at.pop_front()
			_launch_rocket()
		_rain_coins(delta)
		_twinkle(delta)
	_spread = move_toward(_spread, maxf(_cells - 1.0, 0.0), delta * float(_feel["cell_slide"]))
	_effects = _effects.filter(func(effect: Dictionary) -> bool: return effect["end"] > _alive)
	_move_particles(delta)
	_move_rider(delta)
	_move_banner()
	_shake()
	_stage.queue_redraw()
	# The jingle is over: the show holds until OK.
	_time = minf(_time, length)


# Enter or Space after the reveal ends it, as OK does.
func _unhandled_input(event: InputEvent) -> void:
	if _revealed and not _done and event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		_finish()


# Ends the show once: the jingle stops and the Prison is answered.
func _finish() -> void:
	if _done:
		return
	_done = true
	AudioDB.stop_jingle()
	chosen.emit("")


# Every imported Hero portrait, flicking faster at first and slower towards the
# reveal; the last is always the Hero won.
func _plan_faces() -> void:
	var pool: Array[String] = []
	var roster := AssetDB.get_texts("text/heroes")
	for group: Variant in roster.values():
		if group is Array:
			for hero: Dictionary in group:
				pool.append(hero["id"])
	if pool.is_empty():
		for hero: Dictionary in HeroData.all():
			pool.append(hero["id"])
	var start: float = length * _feel["intro"]
	var at: float = start
	while at < _reveal_at:
		var share: float = (at - start) / maxf(_reveal_at - start, 0.001)
		faces.append(pool[int(_noise() * pool.size()) % pool.size()])
		face_times.append(at)
		at += lerpf(_feel["flicker_first"], _feel["flicker_last"], share * share)
	if faces.is_empty():
		faces.append("")
		face_times.append(start)
	faces[-1] = _heroes[0]["id"]
	var shares: Array = _feel["more_cells_at"]
	_cells_at = [start]
	for i in range(1, _heroes.size()):
		var others: Array[String] = []
		for face in faces:
			others.append(pool[int(_noise() * pool.size()) % pool.size()])
		others[-1] = _heroes[i]["id"]
		_cell_faces.append(others)
		_cells_at.append(lerpf(start, _reveal_at, shares[mini(i - 1, shares.size() - 1)]))


## "Orrin is free!", "Orrin and Rion are free!", "Orrin, Rion and Adela are free!".
static func title_of(heroes: Array) -> String:
	var names: Array = heroes.map(func(hero: Dictionary) -> String: return hero["name"])
	if names.size() <= 1:
		return UIText.t("%s is free!") % ("" if names.is_empty() else names[0])
	return UIText.t("%s and %s are free!") % [", ".join(PackedStringArray(names.slice(0, -1))), names[-1]]


# The show as it looks so far: no flashier than the cells showing, so a lucky
# Prison looks like any other until its second cell pops in.
func _level() -> String:
	if _revealed:
		return _flash
	return SHOWS[mini(maxi(_cells - 1, 0), maxi(SHOWS.find(_flash), 0))]


# A second or third cell pops in beside the others, out of a spell's burst.
func _another_cell() -> void:
	AudioDB.play_sfx(CELL_SOUND)
	# Where the cell will stand once the others have made room.
	var spread := _spread
	_spread = _cells - 1.0
	var middle := _cell_rect_of(_cells - 1).get_center()
	_spread = spread
	_rings.append({"at": _time, "middle": middle, "radius": _feel["cell_ring_radius"]})
	for entry: Dictionary in _feel["cell_effects"]:
		_add_effect(entry["art"], middle + Vector2(entry["x"], entry["y"]), entry["scale"], entry["delay"],
				int(entry["repeat"]), entry["behind"])
	for i in int(_feel["sparks"]["base"]):
		_burst("spark", middle, _feel["spark_speed"], Color.html(_feel["spark_color"]), _feel["spark_size"])


# When each rocket goes up, spread over the time after the reveal.
func _plan_fireworks() -> void:
	var count := int(_feel["fireworks"][_flash])
	var span: float = length - _reveal_at - float(_feel["rocket_seconds"]) * 2.0
	for i in count:
		_rockets_at.append(_reveal_at + _feel["pop_seconds"] + span * (i + _noise() * 0.5) / maxf(count, 1))
	_rockets_at.sort()


# The title and the Heroes' lines, shown at the reveal.
func _build_banner() -> void:
	_banner.alignment = BoxContainer.ALIGNMENT_CENTER
	_banner.visible = false
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.add_child(_banner)
	var title := Label.new()
	title.name = "title"
	title.text = title_of(_heroes)
	title.theme_type_variation = &"HommTitle"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.add_child(title)
	# Heroes without a joke of their own share one line.
	var lines: Array = []
	for hero: Dictionary in _heroes:
		if not lines.has(hero["line"]):
			lines.append(hero["line"])
	for line: String in lines + [_request.get("text", "")]:
		if line.is_empty():
			continue
		var label := Label.new()
		label.text = line
		label.theme_type_variation = &"HommOutlinedLabel"
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_banner.add_child(label)


# The bars snap and the Hero pops out.
func _reveal() -> void:
	_revealed = true
	_face = faces.size() - 1
	_cells = _heroes.size()
	AudioDB.play_sfx(SNAP_SOUND)
	AudioDB.play_sfx(FREE_SOUND)
	var middle := _cell_rect().get_center()
	_rings.append({"at": _reveal_at, "middle": middle, "radius": _feel["ring_radius"]})
	var bars := int(_feel["bars"])
	for cell in _cells:
		for i in bars:
			var side := (i - (bars - 1) / 2.0) / maxf(bars / 2.0, 1.0)
			var direction := Vector2(side, -0.6 - _noise()).normalized()
			_flying_bars.append({"p": _bar_x(_cell_rect_of(cell), i),
					"v": direction * _feel["bar_fly_speed"] * (0.6 + _noise()),
					"angle": 0.0, "spin": (_noise() - 0.5) * 12.0})
	var colors: Array = _feel["confetti_colors"]
	for i in int(_feel["confetti"][_flash]):
		var color: String = colors[i % colors.size()]
		_burst("confetti", middle, _feel["confetti_speed"], Color.html(color), _feel["confetti_size"])
	for i in int(_feel["sparks"][_flash]):
		_burst("spark", middle, _feel["spark_speed"], Color.html(_feel["spark_color"]), _feel["spark_size"])
	for entry: Dictionary in _feel["reveal_effects"][_flash]:
		_add_effect(entry["art"], middle + Vector2(entry["x"], entry["y"]), entry["scale"], entry["delay"],
				int(entry["repeat"]), entry["behind"])
	_banner.visible = true
	ok_button.visible = true
	ok_button.grab_focus()
	for i in _heroes.size():
		_start_rider(i)


# A freed Hero on the mount it rides on the map, galloping left from the
# Prison's foot, under the banner; the second and third follow the first.
func _start_rider(index: int) -> void:
	var id: String = "hero/%s" % _heroes[index]["id"]
	if not AssetDB.has_texture(id):
		return
	var frames := AssetDB.get_frames(id)
	if not frames.has_animation("move"):
		return
	var sprite := AnimatedSprite2D.new()
	_riders.append(sprite)
	if index == 0:
		rider = sprite
	sprite.sprite_frames = frames
	sprite.centered = false
	var anchors: Dictionary = frames.get_meta("anchors", {})
	var foot: Vector2 = anchors.get("move", Vector2.ZERO)
	# The art rides to the right; mirrored, its foot is measured from the other side.
	var width := frames.get_frame_texture("move", 0).get_size().x
	sprite.offset = -Vector2(width - foot.x, foot.y)
	sprite.flip_h = true
	sprite.scale = Vector2.ONE * float(_feel["rider_scale"])
	var art := _texture(PRISON_ART)
	var prison_height: float = art.get_height() * float(_feel["prison_scale"]) if art != null else 0.0
	sprite.position = _stage.size / 2.0 + Vector2(index * float(_feel["rider_gap"]), prison_height / 2.0)
	# Behind the Prison and the freed Hero's portrait, which the stage draws
	# itself, so it rides out from behind them.
	sprite.show_behind_parent = true
	_stage.add_child(sprite)
	_stage.move_child(sprite, _banner.get_index())
	sprite.play("move")


# The riders gallop left until they leave the screen.
func _move_rider(delta: float) -> void:
	for sprite in _riders:
		if not sprite.visible:
			continue
		sprite.position.x -= float(_feel["rider_speed"]) * delta
		if sprite.position.x < -float(_feel["rider_scale"]) * 120.0:
			sprite.visible = false
			sprite.stop()


# One particle flung from a point in a random direction, somewhat upward.
func _burst(kind: String, at: Vector2, speed: float, color: Color, size: float) -> void:
	var direction := Vector2.from_angle(_noise() * TAU)
	_particles.append({"kind": kind, "p": at, "v": direction * speed * (0.35 + _noise()) + Vector2.UP * speed * 0.4,
			"age": 0.0, "life": _feel["particle_seconds"] * (0.6 + _noise() * 0.6), "color": color,
			"size": size * (0.7 + _noise() * 0.6), "angle": _noise() * TAU, "spin": (_noise() - 0.5) * 14.0})


# One of the game's spell animations, played repeat times at a spot on the
# stage, behind the cell or in front of it. Nothing without its art.
func _add_effect(art: String, at: Vector2, art_scale: float, delay := 0.0, repeat := 1, behind := false) -> void:
	if not AssetDB.has_texture(art):
		return
	var frames := AssetDB.get_frames(art)
	var count := frames.get_frame_count("idle")
	if count == 0:
		return
	var anchors: Dictionary = frames.get_meta("anchors", {})
	var anchor: Vector2 = anchors.get("idle", frames.get_frame_texture("idle", 0).get_size() / 2.0)
	var start := _alive + delay
	_effects.append({"frames": frames, "anchor": anchor, "p": at, "scale": art_scale, "start": start,
			"end": start + count * maxi(repeat, 1) / frames.get_animation_speed("idle"), "behind": behind})


# Sparks leak through the bars at each new face, more as the reveal nears.
func _tick_sparks() -> void:
	var eager: float = clampf(_time / maxf(_reveal_at, 0.001), 0.0, 1.0)
	for i in int(_feel["tick_sparks"] * eager):
		_burst("spark", _cell_rect().get_center(), _feel["spark_speed"] * 0.5, Color.html(_feel["bar_glow"]),
				_feel["spark_size"])


# Stars twinkle around the freed Hero for as long as the show stays up.
func _twinkle(delta: float) -> void:
	_twinkles_due += delta * float(_feel["twinkles"])
	while _twinkles_due >= 1.0:
		_twinkles_due -= 1.0
		var at := _cell_rect().get_center() + Vector2.from_angle(_noise() * TAU) \
				* float(_feel["twinkle_radius"]) * (0.35 + 0.65 * _noise())
		_particles.append({"kind": "twinkle", "p": at, "v": Vector2.ZERO, "age": 0.0,
				"life": _feel["twinkle_seconds"] * (0.7 + _noise() * 0.6), "color": Color.html(_feel["twinkle_color"]),
				"size": _feel["twinkle_size"] * (0.5 + _noise()), "angle": 0.0, "spin": 0.0})


# A firework rocket rising from the foot of the screen.
func _launch_rocket() -> void:
	var screen := _stage.size
	var from := Vector2(screen.x * (0.15 + _noise() * 0.7), screen.y)
	var colors: Array = _feel["confetti_colors"]
	var color: String = colors[int(_noise() * colors.size()) % colors.size()]
	_particles.append({"kind": "rocket", "p": from, "v": Vector2(( _noise() - 0.5) * 120.0, -_feel["rocket_speed"]),
			"age": 0.0, "life": _feel["rocket_seconds"] * (0.8 + _noise() * 0.4), "color": Color.html(color),
			"size": _feel["spark_size"], "angle": 0.0, "spin": 0.0})


# A rocket bursts: a spell's flash and a ring of sparks in its colour.
func _explode(rocket: Dictionary) -> void:
	AudioDB.play_sfx(FIREWORK_SOUND)
	_add_effect(_feel["burst_art"], rocket["p"], _feel["burst_art_scale"])
	var count := int(_feel["burst_particles"])
	for i in count:
		var direction := Vector2.from_angle(TAU * i / count)
		_particles.append({"kind": "spark", "p": rocket["p"], "v": direction * _feel["burst_speed"],
				"age": 0.0, "life": _feel["particle_seconds"] * 0.6, "color": rocket["color"],
				"size": _feel["spark_size"], "angle": 0.0, "spin": 0.0})


# The jackpot's shower of gold, spread over the time after the reveal.
func _rain_coins(delta: float) -> void:
	if _coin_left <= 0:
		return
	var rest: float = maxf(length - _time, delta)
	_coins_due += _coin_left * delta / rest
	var due := floori(_coins_due)
	_coins_due -= due
	for i in mini(due, _coin_left):
		_coin_left -= 1
		_particles.append({"kind": "coin", "p": Vector2(_stage.size.x * _noise(), -20.0),
				"v": Vector2((_noise() - 0.5) * 60.0, _feel["coin_speed"] * (0.5 + _noise())), "age": 0.0,
				"life": length, "color": Color.WHITE, "size": _feel["coin_scale"], "angle": _noise() * TAU,
				"spin": (_noise() - 0.5) * 8.0})
	if due > 0:
		AudioDB.play_sfx(COIN_SOUND)


# Particles fall (confetti slower), age and go; rockets burst at their end;
# the flying bars fall and spin.
func _move_particles(delta: float) -> void:
	var gravity: float = _feel["gravity"]
	var kept: Array[Dictionary] = []
	for particle in _particles:
		particle["age"] += delta
		particle["angle"] += particle["spin"] * delta
		if particle["kind"] == "rocket":
			if particle["age"] >= particle["life"]:
				_explode(particle)
				continue
		elif particle["kind"] != "twinkle":
			# Confetti flutters down slower than sparks fall.
			var weight := 0.35 if particle["kind"] == "confetti" else 1.0
			particle["v"] += Vector2.DOWN * gravity * weight * delta
			if particle["kind"] == "confetti":
				var velocity: Vector2 = particle["v"]
				velocity.x *= 0.985
				particle["v"] = velocity
		particle["p"] += particle["v"] * delta
		if particle["age"] < particle["life"] and particle["p"].y < _stage.size.y + 40.0:
			kept.append(particle)
	_particles = kept
	# The bars bend first, and fly once that is over.
	if _time - _reveal_at < float(_feel["bend_seconds"]):
		return
	for bar in _flying_bars:
		bar["v"] += Vector2.DOWN * gravity * delta
		bar["p"] += bar["v"] * delta
		bar["angle"] += bar["spin"] * delta


# The banner pops in with a boing, under the freed Hero.
func _move_banner() -> void:
	if not _banner.visible:
		return
	_banner.reset_size()
	var cell := _cell_rect()
	_banner.position = Vector2((_stage.size.x - _banner.size.x) / 2.0,
			cell.end.y + _feel["banner_gap"] + _portrait_size().y * 0.4)
	_banner.pivot_offset = _banner.size / 2.0
	var grow: float = _boing((_time - _reveal_at) / _feel["banner_seconds"])
	_banner.scale = Vector2(grow, grow)
	ok_button.reset_size()
	ok_button.position = Vector2((size.x - ok_button.size.x) / 2.0,
			_banner.position.y + _banner.size.y + float(_feel["banner_gap"]))


# The jackpot shakes the screen after the reveal, less and less.
func _shake() -> void:
	_stage.position = Vector2.ZERO
	if _flash != "jackpot" or not _revealed:
		return
	var left: float = 1.0 - (_time - _reveal_at) / _feel["shake_seconds"]
	if left > 0.0:
		_stage.position = Vector2(_noise() - 0.5, _noise() - 0.5) * 2.0 * _feel["shake"] * left


# Everything on the stage, back to front.
func _draw_stage() -> void:
	_draw_spotlights()
	if _revealed:
		_draw_rays()
	_draw_prison()
	_draw_effects(true)
	_draw_cell()
	_draw_rings()
	_draw_effects(false)
	_draw_particles()
	_draw_flash()


# Gold sun rays turning slowly behind the Prison, from the reveal on.
func _draw_rays() -> void:
	var count := int(_feel["rays"])
	if count <= 0:
		return
	var color := Color.html(_feel["ray_color"])
	color.a *= clampf((_time - _reveal_at) / maxf(_feel["ray_seconds"], 0.001), 0.0, 1.0)
	var middle := _cell_rect().get_center()
	var reach: float = _feel["ray_length"]
	var half := TAU / count / 4.0
	for i in count:
		var angle: float = TAU * i / count + _alive * _feel["ray_speed"]
		_stage.draw_colored_polygon(PackedVector2Array([middle, middle + Vector2.from_angle(angle - half) * reach,
				middle + Vector2.from_angle(angle + half) * reach]), color)


# The spell animations playing behind the cell, or in front of it.
func _draw_effects(behind: bool) -> void:
	for effect in _effects:
		if effect["behind"] != behind or _alive < effect["start"]:
			continue
		var frames: SpriteFrames = effect["frames"]
		var frame := int((_alive - effect["start"]) * frames.get_animation_speed("idle"))
		_stage.draw_set_transform(effect["p"], 0.0, Vector2.ONE * effect["scale"])
		_stage.draw_texture(frames.get_frame_texture("idle", frame % frames.get_frame_count("idle")), -effect["anchor"])
		_stage.draw_set_transform_matrix(Transform2D.IDENTITY)


# Coloured cones sweeping down from above; the jackpot's change colour.
func _draw_spotlights() -> void:
	var count := int(_feel["spotlights"])
	var colors: Array = _feel["spotlight_colors"]
	var screen := _stage.size
	for i in count:
		var apex := Vector2(screen.x * (i + 0.5) / count, -screen.y * 0.1)
		var swing: float = sin(_alive * _feel["spotlight_speed"] + i * 1.7) * _feel["spotlight_swing"]
		var half: float = _feel["spotlight_width"] / 2.0
		var reach := screen.length()
		var left := apex + Vector2.DOWN.rotated(swing - half) * reach
		var right := apex + Vector2.DOWN.rotated(swing + half) * reach
		var color := Color.html(colors[i % colors.size()])
		if _level() == "jackpot":
			# Each light runs through all the lights' colours.
			var at: float = fposmod(_alive * _feel["rainbow_speed"] * colors.size() + i, colors.size())
			color = Color.html(colors[int(at)]).lerp(Color.html(colors[(int(at) + 1) % colors.size()]), at - int(at))
		_stage.draw_colored_polygon(PackedVector2Array([apex, left, right]), color)


# The Prison, bouncing in, then hopping as if something wants out.
func _draw_prison() -> void:
	var art := _texture(PRISON_ART)
	if art == null:
		return
	var scale: float = _feel["prison_scale"] * _boing(_time / maxf(length * _feel["intro"], 0.001))
	var hop: float = 0.0
	var tilt: float = 0.0
	if not _revealed and _face >= 0:
		var eager: float = clampf(_time / maxf(_reveal_at, 0.001), 0.0, 1.0)
		hop = -absf(sin(_time * _feel["hop_speed"])) * _feel["hop_height"] * eager
		tilt = sin(_time * _feel["hop_speed"] * 0.5) * _feel["wobble"] * eager
	var squash: float = 1.0 + sin(_time * _feel["hop_speed"]) * 0.04 if not _revealed else 1.0
	# Off to the right of the middle (prison_shift), so the cell doesn't hide it.
	var foot: Vector2 = _stage.size / 2.0 + Vector2(float(_feel.get("prison_shift", 0.0)),
			art.get_height() * _feel["prison_scale"] / 2.0 + hop)
	_stage.draw_set_transform(foot, tilt, Vector2(scale * squash, scale / squash))
	_stage.draw_texture(art, Vector2(-art.get_width() / 2.0, -art.get_height()))
	_stage.draw_set_transform_matrix(Transform2D.IDENTITY)


# The barred windows with the faces; after the reveal the freed Heroes spring forward.
func _draw_cell() -> void:
	if _face < 0:
		return
	var bent: bool = _revealed and _time - _reveal_at < _feel["bend_seconds"]
	if _revealed and not bent:
		var half: float = _cell_rect().size.y / 2.0
		for bar in _flying_bars:
			var along := Vector2.DOWN.rotated(bar["angle"]) * half
			_stage.draw_line(bar["p"] - along, bar["p"] + along, Color.html(_feel["bar_color"]), _feel["bar_width"])
	for index in _cells:
		var cell := _cell_rect_of(index)
		var id: String = faces[_face] if index == 0 else _cell_faces[index - 1][_face]
		var portrait := _texture("hero/%s/portrait" % id)
		if _revealed:
			if bent:
				_draw_bars(cell)
			_draw_freed(cell, portrait)
			continue
		# A later cell pops in with a boing.
		var pop: float = 1.0 if index == 0 else _boing((_time - _cells_at[index]) / _feel["pop_seconds"])
		if pop <= 0.05:
			continue
		cell = Rect2(cell.get_center() - cell.size * pop / 2.0, cell.size * pop)
		_stage.draw_rect(cell.grow(4.0), Color.html(_feel["cell_frame"]))
		_stage.draw_rect(cell, Color.html(_feel["cell_color"]))
		if portrait != null:
			# Each new face lands with a squash and stretch.
			var since: float = (_time - _face_changed_at) / _feel["squash_seconds"]
			var squash: float = 1.0 + _feel["squash"] * maxf(1.0 - since, 0.0) * cos(since * PI * 2.0)
			_stage.draw_set_transform(cell.get_center(), 0.0, Vector2(1.0 / squash, squash))
			_stage.draw_texture_rect(portrait, Rect2(-cell.size / 2.0, cell.size), false)
			_stage.draw_set_transform_matrix(Transform2D.IDENTITY)
		_draw_bars(cell)


# A freed Hero's portrait, grown, in a gold frame that is dark at its rims.
func _draw_freed(cell: Rect2, portrait: Texture2D) -> void:
	if portrait == null:
		return
	var size := cell.size * _grow()
	var freed := Rect2(cell.get_center() - size / 2.0, size)
	var frame: float = _feel["frame_width"]
	var shade := Color.html(_feel["frame_shade"])
	_stage.draw_rect(freed.grow(frame + 2.0), shade)
	_stage.draw_rect(freed.grow(frame), Color.html(_feel["frame_color"]))
	_stage.draw_rect(freed.grow(2.0), shade)
	_stage.draw_texture_rect(portrait, freed, false)


# Rubbery bars: they wobble and glow, then bend outward before they fly off.
func _draw_bars(cell: Rect2) -> void:
	var width: float = _feel["bar_width"]
	var color := Color.html(_feel["bar_color"])
	var glow := Color.html(_feel["bar_glow"])
	var pulse := 0.5 + 0.5 * sin(_time * 6.0)
	for i in int(_feel["bars"]):
		var x: float = _bar_x(cell, i).x
		var bow: float
		if _revealed:
			var bend := clampf((_time - _reveal_at) / _feel["bend_seconds"], 0.0, 1.0)
			bow = signf(x - cell.get_center().x) * _feel["bend"] * bend
		else:
			bow = sin(_time * 9.0 + i * 1.3) * _feel["bar_wobble"] * clampf(_time / _reveal_at, 0.0, 1.0)
		_bar_line(Vector2(x, cell.position.y), Vector2(x, cell.end.y), bow, width, color, glow,
				1.0 if _revealed else pulse)


# A bar from top to bottom, bowed sideways by bow pixels at its middle.
func _bar_line(top: Vector2, bottom: Vector2, bow: float, width: float, color: Color, glow: Color,
		glow_strength: float) -> void:
	var points := PackedVector2Array()
	var steps := 8
	for step in steps + 1:
		var share: float = float(step) / steps
		points.append(top.lerp(bottom, share) + Vector2(sin(share * PI) * bow, 0.0))
	var halo := glow
	halo.a *= 0.5 * glow_strength
	_stage.draw_polyline(points, halo, width * 2.0)
	_stage.draw_polyline(points, color, width)


# The shockwaves, widening and fading.
func _draw_rings() -> void:
	for ring in _rings:
		var share: float = (_time - ring["at"]) / _feel["ring_seconds"]
		if share < 0.0 or share >= 1.0:
			continue
		var color := Color.html(_feel["ring_color"])
		color.a = 1.0 - share
		_stage.draw_arc(ring["middle"], share * ring["radius"], 0.0, TAU, 48, color,
				_feel["ring_width"] * (1.0 - share) + 1.0)


# Confetti, coins, rockets, stars and sparks, fading as they age.
func _draw_particles() -> void:
	var coin := _texture(GOLD_ART)
	for particle in _particles:
		var color: Color = particle["color"]
		color.a = clampf((1.0 - particle["age"] / particle["life"]) * 1.5, 0.0, 1.0)
		var size: float = particle["size"]
		match particle["kind"]:
			"confetti":
				_stage.draw_set_transform(particle["p"], particle["angle"], Vector2(1.0, absf(cos(particle["angle"]))))
				_stage.draw_rect(Rect2(Vector2(-size, -size / 2.0), Vector2(size * 2.0, size)), color)
				_stage.draw_set_transform_matrix(Transform2D.IDENTITY)
			"coin":
				if coin != null:
					# Spinning coins narrow and widen.
					_stage.draw_set_transform(particle["p"], 0.0, Vector2(absf(cos(particle["angle"])) * size, size))
					_stage.draw_texture(coin, -coin.get_size() / 2.0)
					_stage.draw_set_transform_matrix(Transform2D.IDENTITY)
			"rocket":
				_stage.draw_line(particle["p"], particle["p"] - particle["v"] * 0.05, color, size)
			"twinkle":
				# A four-pointed star that swells and shrinks away.
				var reach: float = size * sin(particle["age"] / particle["life"] * PI)
				var at: Vector2 = particle["p"]
				color.a = 1.0
				# Too small to draw as a shape.
				if reach < 2.0:
					continue
				for arm: Vector2 in [Vector2(reach, reach * 0.14), Vector2(reach * 0.14, reach)]:
					_stage.draw_colored_polygon(PackedVector2Array([at - Vector2(arm.x, 0.0), at - Vector2(0.0, arm.y),
							at + Vector2(arm.x, 0.0), at + Vector2(0.0, arm.y)]), color)
			_:
				_stage.draw_circle(particle["p"], size, color)


# The flash at the reveal, gold for the rarer shows, fading.
func _draw_flash() -> void:
	if not _revealed:
		return
	var share: float = (_time - _reveal_at) / _feel["flash_seconds"]
	if share >= 1.0:
		return
	var color := Color.html(_feel["gold_flash"] if _flash != "base" else _feel["flash"])
	color.a *= 1.0 - share
	_stage.draw_rect(Rect2(Vector2.ZERO, _stage.size), color)


# A cell's size: the first Hero's portrait, scaled.
func _portrait_size() -> Vector2:
	var portrait := _texture("hero/%s/portrait" % _heroes[0]["id"])
	var size := portrait.get_size() if portrait != null else Vector2(58, 64)
	return size * _feel["portrait_scale"]


# The first cell's rect, in the middle of the stage.
func _cell_rect() -> Rect2:
	var size := _portrait_size()
	var middle := _stage.size / 2.0 + Vector2(0.0, _feel["cell_offset"])
	return Rect2(middle - size / 2.0, size)


# One Hero's cell: the cells stand side by side around the middle, and move
# apart as they grow at the reveal.
func _cell_rect_of(index: int) -> Rect2:
	var cell := _cell_rect()
	cell.position.x += (index - _spread / 2.0) * (cell.size.x * _grow() + float(_feel["cell_gap"]))
	return cell


# How much the freed portraits have grown: 1 until the reveal.
func _grow() -> float:
	if not _revealed:
		return 1.0
	return lerpf(1.0, _feel["freed_scale"] / _feel["portrait_scale"], _boing((_time - _reveal_at) / _feel["pop_seconds"]))


# The middle of a cell's bar, the bars spread evenly across it.
func _bar_x(cell: Rect2, index: int) -> Vector2:
	var bars := int(_feel["bars"])
	return Vector2(cell.position.x + cell.size.x * (index + 1) / (bars + 1), cell.get_center().y)


# A texture, looked up once; null without its art.
func _texture(id: String) -> Texture2D:
	if not _textures.has(id):
		_textures[id] = AssetDB.get_texture(id) if AssetDB.has_texture(id) else null
	return _textures[id]


# Overshoots past 1 and settles back: 0 at the start, 1 from share 1 on.
static func _boing(share: float) -> float:
	if share <= 0.0:
		return 0.0
	if share >= 1.0:
		return 1.0
	return 1.0 + pow(2.0, -10.0 * share) * sin((share - 0.075) * TAU / 0.3)


# From 0 up to 1, the same for the same show; not Rng, whose sequence drives the creatures.
func _noise() -> float:
	_noise_count += 1
	return posmod(hash([_noise_seed, _noise_count]), 100000) / 100000.0
