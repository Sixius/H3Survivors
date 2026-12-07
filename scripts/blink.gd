class_name Blink
extends RefCounted
## How a unit whose art has no walk but a vanish and an appear (Devils) gets
## about: it stands still, fades out, and comes back further along. The mover
## passes the velocity it wants each frame and moves by what comes back, which is
## nothing except for one frame at the end of each fade-out, when the whole jump
## is made at once. After it appears it waits balance.json blink.wait seconds
## before it can go again; each jump is longer to make up
## for the wait, so over a whole vanish, appear and wait it covers as much ground
## as it would have walking, times blink.range_mult for its creature (the Arch
## Devil's a bit more).
## With a serial (its own number among the units), blink.fuzz keeps a pack from
## vanishing as one: its first fade-out is put off by up to
## fuzz.first seconds, each later wait is up to fuzz.wait (a share) shorter or
## longer, and a jump that doesn't yet reach its goal lands up to
## fuzz.scatter_degrees to a side.

enum State { READY, VANISHING, APPEARING }

const BALANCE_PATH := "res://data/balance.json"

var _state := State.READY
## Where the jump will take it, from where it stands.
var _travel := Vector2.ZERO
## Walking pace is kept: the jump is gathered over the fade-out alone, so it
## counts the fade-in's and the wait's time as well.
var _stretch := 1.0
## Time left to wait for a flinch before fading anyway; below 0 when not waiting.
var _flinch_left := -1.0
## Seconds between appearing and the next fade-out, and how much further than
## walking pace its jumps reach.
var _wait := 0.0
var _range := 1.0
## When it may next fade out, on GameClock.
var _ready_at := 0.0
## Its own number for blink.fuzz, or NO_FUZZ; the fuzz rules; jumps made so far;
## the wait after this jump; whether its first fade-out has been put off yet.
var _serial := NO_FUZZ
var _fuzz: Dictionary = {}
var _jumps := 0
var _this_wait := 0.0
var _first_set := false

const NO_FUZZ := -1


## creature_id: whose range_mult applies; none for "". serial: the unit's own
## number, for blink.fuzz; NO_FUZZ for none.
func _init(creature_id := "", serial := NO_FUZZ) -> void:
	var rules: Variant = JsonFile.cached_field(BALANCE_PATH, "blink")
	if rules is Dictionary:
		_wait = float(rules.get("wait", 0.0))
		_range = float(rules.get("range_mult", {}).get(creature_id, 1.0))
		if serial != NO_FUZZ:
			_fuzz = rules.get("fuzz", {})
	_serial = serial
	_this_wait = _wait


# From 0 up to 1, its own for each unit and jump, without drawing on Rng.
func _roll(key: String) -> float:
	return posmod(hash([Rng.current_seed, "blink_fuzz", key, _serial, _jumps]), 10000) / 10000.0


## Whether art can get about this way.
static func can(sprite: UnitSprite) -> bool:
	return sprite.has_group("vanish") and sprite.has_group("appear")


## True from the start of the fade-out to the end of the fade-in.
func busy() -> bool:
	return _state != State.READY


## The velocity to move by this frame. wanted is the velocity the mover would
## walk at; the jump never goes further than limit, so it doesn't overshoot.
func velocity(sprite: UnitSprite, wanted: Vector2, limit: float, delta: float) -> Vector2:
	match _state:
		State.READY:
			if _flinch_left > 0.0:
				_flinch_left = maxf(_flinch_left - delta, 0.0)
			# A flinch plays out before it fades, but steady blows hold it back
			# for one flinch's length at most.
			if sprite.current_group() in ["hit", "defend"] and not sprite.is_done() and not wanted.is_zero_approx():
				if _flinch_left < 0.0:
					_flinch_left = sprite.group_seconds("hit")
				if _flinch_left > 0.0:
					return Vector2.ZERO
			if not _first_set and not wanted.is_zero_approx():
				_first_set = true
				if not _fuzz.is_empty():
					_ready_at = maxf(_ready_at, GameClock.now() + float(_fuzz.get("first", 0.0)) * _roll("first"))
			if not wanted.is_zero_approx() and GameClock.now() >= _ready_at:
				_flinch_left = -1.0
				_state = State.VANISHING
				_travel = Vector2.ZERO
				_jumps += 1
				_this_wait = _wait
				if not _fuzz.is_empty():
					_this_wait *= 1.0 + float(_fuzz.get("wait", 0.0)) * (_roll("wait") * 2.0 - 1.0)
				var gone := sprite.group_seconds("vanish")
				_stretch = (gone + sprite.group_seconds("appear") + _this_wait) / maxf(gone, 0.001) * _range
				sprite.play("vanish")
		State.VANISHING:
			_travel = (_travel + wanted * delta * _stretch).limit_length(maxf(limit, 0.0))
			# Over, or cut short by death.
			if sprite.current_group() != "vanish" or sprite.is_done():
				_state = State.APPEARING
				sprite.play("appear")
				# Still short of its goal, it lands a little to a side.
				if not _fuzz.is_empty() and _travel.length() < limit - 1.0:
					_travel = _travel.rotated(deg_to_rad(float(_fuzz.get("scatter_degrees", 0.0)))
							* (_roll("scatter") * 2.0 - 1.0))
				return _travel / maxf(delta, 0.001)
		State.APPEARING:
			if sprite.current_group() != "appear":
				_state = State.READY
				_ready_at = GameClock.now() + _this_wait
	return Vector2.ZERO


## Back to standing, for a unit taken from the pool.
func reset() -> void:
	_state = State.READY
	_travel = Vector2.ZERO
	_flinch_left = -1.0
	_ready_at = 0.0
	_first_set = false
	_jumps = 0
