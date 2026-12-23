class_name TerrainEdges
extends RefCounted
## HoMM3 draws where two terrains meet with edge tiles from each terrain's own
## art: the terrain fraying into dirt or sand along one side, round an outer or
## an inner corner, or at two opposite corners. Each is drawn for one direction
## and mirrored for the others. A terrain counts any other but sand as dirt, so
## two terrains meet through a ragged strip of dirt. Dirt frays only into sand,
## and sand has no edges at all.
##
## A tile's shape comes from which of its eight neighbours are foreign. Some
## layouts have no tile (a strip one tile wide, an edge with a notch beside
## it); WorldMap smooths those away.

const PLAIN := ""
const OUTER := "outer"
const LEFT := "left"
const TOP := "top"
const INNER := "inner"
const OPPOSITE := "opposite"
const INVALID := "invalid"
## Dirt's edges meet only sand; every other terrain's meet dirt or sand.
const DIRT := "dirt"
## The terrain with no edges of its own: the others fray over it.
const SAND := "sand"

## Neighbours by bit: sides, then corners.
const T := 1
const R := 2
const B := 4
const L := 8
const TL := 16
const TR := 32
const BR := 64
const BL := 128
const AROUND: Array[Vector2i] = [
	Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0),
	Vector2i(-1, -1), Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1),
]
## HoMM3's tiles meeting dirt and sand at once, as drawn: name -> [where the
## border is dirt, where it is sand], at the tile's sides and corners. Two rare
## corners, sand only at the tip or only at both ends, aren't imported: their
## tiles are blended (sand_shares).
const MIXED: Dictionary = {
	"side_sand_end": [R | TR, BR],
	"floor_sand_end": [B | BL, BR],
	"opposite": [TL, BR],
	"outer_sand_foot": [R | B | TR | BR, BL],
	"outer_sand_head": [R | B | BR | BL, TR],
	"outer_sand_side": [B | BL, R | TR | BR],
	"outer_sand_floor": [R | TR, B | BR | BL],
}
## Mirrors tried in turn: [left to right, top to bottom].
const MIRRORS: Array = [[false, false], [true, false], [false, true], [true, true]]


static var _shapes: Array = []


## [shape, mirrored left to right, mirrored top to bottom] for the bits of the
## foreign neighbours; shape INVALID when HoMM3 has no tile for it.
static func shape(foreign: int) -> Array:
	if _shapes.is_empty():
		for bits in 256:
			_shapes.append(_find(bits))
	return _shapes[foreign & 255]


# Tries the layout as it is and in each mirror until one matches a drawn shape.
static func _find(foreign: int) -> Array:
	if foreign == 0:
		return [PLAIN, false, false]
	for mirror: Array in MIRRORS:
		var bits := mirrored(foreign, mirror[0], mirror[1])
		var found := _canonical(bits)
		if found != INVALID:
			return [found, mirror[0], mirror[1]]
	return [INVALID, false, false]


# The shape as drawn, unmirrored: dirt on the left, on top, at the top left
# (outer), at the bottom right (inner), or top left and bottom right.
static func _canonical(bits: int) -> String:
	var sides := bits & (T | R | B | L)
	var corners := bits & (TL | TR | BR | BL)
	if sides == L and corners & (TR | BR) == 0:
		return LEFT
	if sides == T and corners & (BL | BR) == 0:
		return TOP
	if sides == T | L and corners & BR == 0:
		return OUTER
	if sides == 0 and corners == BR:
		return INNER
	if sides == 0 and corners == TL | BR:
		return OPPOSITE
	return INVALID


## [name in MIXED, mirrored left to right, mirrored top to bottom] of HoMM3's
## tile for a border of dirt and sand at those points (WorldMap.border_points);
## name PLAIN when it has none.
static func mixed(dirt: int, sand: int) -> Array:
	for mirror: Array in MIRRORS:
		var drawn := [mirrored(dirt, mirror[0], mirror[1]), mirrored(sand, mirror[0], mirror[1])]
		for name: String in MIXED:
			if MIXED[name] == drawn:
				return [name, mirror[0], mirror[1]]
	return [PLAIN, false, false]


## How far a tile's border is sand rather than dirt, 0 or 1, at each point of
## AROUND, to blend a tile MIXED lacks. A side amid the tile's own terrain goes
## by its corners, as the tile across it does.
static func sand_shares(dirt: int, sand: int) -> PackedFloat32Array:
	var shares := PackedFloat32Array()
	for i in AROUND.size():
		var by_corner: bool = i < 4 and dirt & (1 << i) == 0 and sand & [TL | TR, TR | BR, BR | BL, BL | TL][i] != 0
		shares.append(1.0 if by_corner or sand & (1 << i) else 0.0)
	return shares


## The neighbour bits as seen in a mirror: left and right swapped (across),
## top and bottom swapped (down), corners along with them.
static func mirrored(bits: int, across: bool, down: bool) -> int:
	if across:
		bits = _swap(_swap(_swap(bits, L, R), TL, TR), BL, BR)
	if down:
		bits = _swap(_swap(_swap(bits, T, B), TL, BL), TR, BR)
	return bits


# The bits with bit a and bit b exchanged.
static func _swap(bits: int, a: int, b: int) -> int:
	var has_a := bits & a != 0
	var has_b := bits & b != 0
	bits &= ~(a | b)
	if has_a:
		bits |= b
	if has_b:
		bits |= a
	return bits
