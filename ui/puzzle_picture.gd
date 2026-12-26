class_name PuzzlePicture
extends SubViewport
## The land around the buried Grail, as the puzzle window shows it: HoMM3's
## 592 x 544 view at the map's own scale, with the terrain and scenery but no
## roads, places, units or castle. The Grail's tile, where the X goes, is at a
## place picked from the run's seed: near the middle but never on it (feel.json
## grail_puzzle), so the middle of the land uncovered never gives it away. Drawn once, when the run starts; the window greys it and lays
## the pieces over it.
##
## The Seer's map (draw_around) is the same kind of picture, smaller and with
## roads, round a Seer's Hut's dig spot.

const SIZE := Vector2i(592, 544)
## How far the X stays from every edge, in tiles.
const CROSS_MARGIN_TILES := 1.5

## Where the Grail's tile is in the picture, in pixels: where the X goes. The
## middle when the map has no Grail.
var cross_at := Vector2(SIZE) / 2.0

var _ground := TerrainGround.new()


## Draws the land around map.grail_spot. A map with no Grail draws nothing.
func setup(map: WorldMap, run_seed: int) -> void:
	size = SIZE
	transparent_bg = false
	render_target_update_mode = SubViewport.UPDATE_ONCE
	if map.grail_spot == WorldMap.NO_SPOT:
		return
	draw_around(map, run_seed, map.grail_spot, cross_place(run_seed, map.tile))


## Draws the land so that spot's middle is at cross in the picture, at the
## size set before, with roads when asked: the Seer's map.
func draw_around(map: WorldMap, run_seed: int, spot: Vector2i, cross: Vector2, roads := false) -> void:
	transparent_bg = false
	render_target_update_mode = SubViewport.UPDATE_ONCE
	cross_at = cross
	var corner := map.middle_of(spot) - cross_at
	var holder := Node2D.new()
	holder.position = -corner
	add_child(holder)
	holder.add_child(_ground)
	# The tiles the picture covers, and one more all round.
	var first := map.cell_at(corner)
	var last := map.cell_at(corner + Vector2(size))
	_ground.show_area(map, run_seed, Rect2i(first - Vector2i.ONE, last - first + Vector2i.ONE * 3), roads)
	# The ground redraws itself when rivers or snow are switched; the picture is taken anew with it.
	if not Settings.changed.is_connected(_take_anew):
		Settings.changed.connect(_take_anew)


func _take_anew() -> void:
	render_target_update_mode = SubViewport.UPDATE_ONCE


## The X's place for a run: the same for the same seed, off the middle on each
## axis by a share of the size between grail_puzzle's cross_min and cross_max,
## either way; at least CROSS_MARGIN_TILES from every edge, on whole pixels.
static func cross_place(run_seed: int, tile: float) -> Vector2:
	var rules := JsonFile.feel("grail_puzzle")
	var low := float(rules.get("cross_min", 0.0))
	var high := float(rules.get("cross_max", 0.0))
	var at := Vector2(SIZE) / 2.0
	for axis in 2:
		var roll := _roll(run_seed, "xy"[axis])
		var share := lerpf(low, high, fmod(roll * 2.0, 1.0)) * (1.0 if roll < 0.5 else -1.0)
		at[axis] += share * SIZE[axis]
	var margin := Vector2.ONE * tile * CROSS_MARGIN_TILES
	return at.clamp(margin, Vector2(SIZE) - margin).round()


# 0 up to 1, the same for the same seed and axis. A hash, not Rng, so the run's
# other draws stay as they were.
static func _roll(run_seed: int, axis: String) -> float:
	return posmod(hash([run_seed, "puzzle_cross", axis]), 1000000) / 1000000.0
