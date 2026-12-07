extends Control
## HoMM3's loading screen before a run, while the run's animations are read.
## Set the Hero before adding it.

signal finished

const FEEL_PATH := "res://data/feel.json"
const ART := "ui/loading"
const SIZE := Vector2(800, 600)
## The blocks of the bar on the art.
const BAR_AT := Vector2(395, 548)
const BLOCK_STEP := 18.0
const BLOCKS := 20

var hero_id := ""

## Ids still to read.
var _queue: Array[String] = []
var _total := 1
var _blocks: Array[TextureRect] = []
var _bar: HommBar
var _started := 0.0
## The screen stays at least this long, so it can be seen.
var _least := 0.0


# Lays out the screen and its bar and lists the art to read.
func _ready() -> void:
	theme = UIKit.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var border := ColorRect.new()
	border.color = theme.get_color("menu_border", "UIKit")
	border.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(border)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var stage := ArtWindow.new(ART, SIZE)
	center.add_child(stage)
	_build_bar(stage)
	_fill_queue()
	var rules: Variant = JsonFile.load_field(FEEL_PATH, "loading")
	_least = rules["min_seconds"] if rules is Dictionary else 0.0
	_started = GameClock.now()


## From 0 to 1.
func progress() -> float:
	var read := 1.0 - float(_queue.size()) / _total
	var waited := 1.0 if _least <= 0.0 else clampf((GameClock.now() - _started) / _least, 0.0, 1.0)
	return minf(read, waited)


# Reads one animation a frame, moves the bar on, and says when it is done.
func _process(_delta: float) -> void:
	# One a frame, so the bar can move.
	if not _queue.is_empty():
		AssetDB.get_frames(_queue.pop_back())
	var done := progress()
	for i in _blocks.size():
		_blocks[i].visible = i < roundi(done * BLOCKS)
	if _bar != null:
		_bar.set_value(done, 1.0, "Loading")
	if done >= 1.0:
		set_process(false)
		finished.emit()


# The art's blocks, or a plain bar without them.
func _build_bar(stage: ArtWindow) -> void:
	if not AssetDB.has_texture(ART + "/block_0"):
		_bar = HommBar.new("ui/bar_xp")
		_bar.custom_minimum_size.x = BLOCK_STEP * BLOCKS
		_bar.position = BAR_AT
		_bar.size.x = BLOCK_STEP * BLOCKS
		stage.add_child(_bar)
		return
	for i in BLOCKS:
		var block := stage.picture("%s/block_%d" % [ART, i], BAR_AT + Vector2(i * BLOCK_STEP, 0))
		if block != null:
			block.visible = false
			_blocks.append(block)


# The Hero and their creatures.
func _fill_queue() -> void:
	var data := HeroData.find(hero_id)
	if not data.is_empty():
		_queue.append("hero/" + hero_id)
		for creature: Dictionary in ContentFilter.creatures(data["town"]):
			_queue.append("creature/" + creature["id"])
	_total = maxi(_queue.size(), 1)
