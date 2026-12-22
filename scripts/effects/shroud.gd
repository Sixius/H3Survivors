class_name Shroud
extends Node2D
## HoMM3's shroud over the run's map, drawn with its own tiles where the Hero
## has not been. The run draws no shroud while riding; it shows only while the player
## looks around with the minimap (Minimap), which may look at unseen land.

const SHADER := preload("res://scripts/effects/shroud.gdshader")
## Above everything on the map; the HUD has a layer of its own.
const OVER_ALL := 4000

const FULL_ART := "ui/ground/shroud"
const EDGE_ART := "ui/ground/shroud_edge"
const T := TerrainEdges.T
const R := TerrainEdges.R
const B := TerrainEdges.B
const L := TerrainEdges.L
const TL := TerrainEdges.TL
const TR := TerrainEdges.TR
const BR := TerrainEdges.BR
const BL := TerrainEdges.BL
## Toward which seen neighbours each tile of EDGE_ART is open, as drawn. A corner
## beside an open side is open with it. The rest are these in a mirror.
const EDGES: Array[int] = [
	T, T, R, R, B, B, R | B | L, T | B | L, T | R | L, R | L, T | R | B | L, T | R, R | B, T | R, R | B,
	TR, TR | BR, TR | BL, TR | TL, TR | BR | BL, TR | BR | TL, TR | BR | BL | TL, BR, BR | BL,
	T | BR, R | BL, R | TL, T | R | BL, R | B | TL, T | B, B | TR, B | TR | TL, L | TR | BR, T | BR | BL,
]
## How many tiles of FULL_ART there are, and variants of a pick at most.
const VARIANTS := 4

var _map: WorldMap
var _image: Image
var _texture: ImageTexture
var _reach := 0


func _init() -> void:
	visible = false
	z_as_relative = false
	z_index = OVER_ALL
	material = ShaderMaterial.new()
	(material as ShaderMaterial).shader = SHADER


## Covers map, and reach tiles of the mountains round it.
func setup(map: WorldMap, reach: int) -> void:
	_map = map
	_reach = reach
	_image = Image.create_empty(map.size, map.size, false, Image.FORMAT_L8)
	_texture = ImageTexture.create_from_image(_image)
	(material as ShaderMaterial).set_shader_parameter("margin", float(reach) / map.size)
	(material as ShaderMaterial).set_shader_parameter("unseen", _texture)
	var has_art := AssetDB.has_texture(FULL_ART) and AssetDB.has_texture(EDGE_ART)
	(material as ShaderMaterial).set_shader_parameter("has_art", has_art)
	if has_art:
		(material as ShaderMaterial).set_shader_parameter("picks", ImageTexture.create_from_image(picks()))
		(material as ShaderMaterial).set_shader_parameter("full_art", AssetDB.get_texture(FULL_ART))
		(material as ShaderMaterial).set_shader_parameter("edge_art", AssetDB.get_texture(EDGE_ART))
	queue_redraw()


## Which tile lies on an unseen map tile: a column for the bits of its seen
## neighbours (TerrainEdges.AROUND), a row for each variant; red is the tile's
## number, green whether it is mirrored left to right.
static func picks() -> Image:
	var image := Image.create_empty(256, VARIANTS, false, Image.FORMAT_RG8)
	for bits in 256:
		var fitting := tiles_for(bits)
		for row in VARIANTS:
			var pick := fitting[row % fitting.size()]
			image.set_pixel(bits, row, Color8(pick.x, 255 * pick.y, 0))
	return image


## The tiles that fit the bits of the seen neighbours, as [tile, mirrored 0 or 1]:
## of EDGE_ART, or of FULL_ART when none is seen. As drawn before mirrored.
static func tiles_for(bits: int) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	if bits == 0:
		for tile in VARIANTS:
			found.append(Vector2i(tile, 0))
		return found
	for across: int in [0, 1]:
		var open := _without_corners(TerrainEdges.mirrored(bits, across == 1, false))
		for tile in EDGES.size():
			if EDGES[tile] == open:
				found.append(Vector2i(tile, across))
		if not found.is_empty():
			break
	return found


# The bits less the corners beside an open side.
static func _without_corners(bits: int) -> int:
	for side: Array in [[T, TL | TR], [R, TR | BR], [B, BR | BL], [L, BL | TL]]:
		if bits & int(side[0]):
			bits &= ~int(side[1])
	return bits


## Shows the shroud over every tile that is 0 in explored (row by row).
func cover(explored: PackedByteArray) -> void:
	if _map == null:
		return
	var unseen := PackedByteArray()
	unseen.resize(explored.size())
	for i in explored.size():
		unseen[i] = 0 if explored[i] else 255
	_image.set_data(_map.size, _map.size, false, Image.FORMAT_L8, unseen)
	_texture.update(_image)
	visible = true


# One rectangle over the map and the mountains round it; the shader cuts it.
func _draw() -> void:
	if _texture != null:
		draw_texture_rect(_texture, _map.bounds.grow(float(_reach * _map.tile)), false)
