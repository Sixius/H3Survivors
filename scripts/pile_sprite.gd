class_name PileSprite
extends Sprite2D
## A find lying on the map: a chest, a resource pile, an artifact. Art with more
## than one frame (HoMM3's chest, crystal, gems and gold) shimmers, on GameClock,
## so it stops while paused; other art is a still picture.

static var _next_phase := 0.0

var _frames: SpriteFrames
var _count := 0
var _fps := 0.0
## How far into its shimmer it starts (0 to 1), so piles don't glint in step.
var _phase := 0.0


## Shows an asset id's art from now on. A pooled sprite may be given another.
func show_art(id: String) -> void:
	_frames = AssetDB.get_frames(id)
	_count = _frames.get_frame_count("idle")
	_fps = _frames.get_animation_speed("idle")
	_next_phase = fposmod(_next_phase + 0.618034, 1.0)
	_phase = _next_phase
	set_process(_count > 1)
	if _count > 1:
		_shimmer()
	else:
		texture = AssetDB.get_texture(id)


func _process(_delta: float) -> void:
	_shimmer()


# The frame due now.
func _shimmer() -> void:
	texture = _frames.get_frame_texture("idle", posmod(int(GameClock.now() * _fps + _phase * _count), _count))
