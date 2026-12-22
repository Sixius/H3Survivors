shader_type canvas_item;

// HoMM3's shroud: its tiles over every map tile that is white in unseen (one
// pixel a tile). Which edge tile lies where comes from the eight tiles round
// it, looked up in picks (Shroud). The rectangle reaches past the map on every
// side by margin (a share of the map's side); there the map's outermost tiles
// go on. Plain black without the art.
uniform sampler2D unseen : filter_nearest, repeat_disable;
uniform sampler2D picks : filter_nearest, repeat_disable;
uniform sampler2D edge_art : filter_nearest, repeat_disable;
uniform sampler2D full_art : filter_nearest, repeat_disable;
uniform float margin = 0.0;
uniform bool has_art = false;

bool seen(ivec2 cell, ivec2 size) {
	return texelFetch(unseen, clamp(cell, ivec2(0), size - 1), 0).r < 0.5;
}

void fragment() {
	ivec2 size = textureSize(unseen, 0);
	vec2 at = (UV * (1.0 + 2.0 * margin) - margin) * vec2(size);
	ivec2 cell = ivec2(floor(at));
	COLOR = vec4(0.0, 0.0, 0.0, 1.0);
	if (seen(cell, size)) {
		COLOR.a = 0.0;
	} else if (has_art) {
		// The bits of TerrainEdges.AROUND.
		int open = 0;
		open += seen(cell + ivec2(0, -1), size) ? 1 : 0;
		open += seen(cell + ivec2(1, 0), size) ? 2 : 0;
		open += seen(cell + ivec2(0, 1), size) ? 4 : 0;
		open += seen(cell + ivec2(-1, 0), size) ? 8 : 0;
		open += seen(cell + ivec2(-1, -1), size) ? 16 : 0;
		open += seen(cell + ivec2(1, -1), size) ? 32 : 0;
		open += seen(cell + ivec2(1, 1), size) ? 64 : 0;
		open += seen(cell + ivec2(-1, 1), size) ? 128 : 0;
		ivec2 spread = cell + 1000;
		int variant = ((spread.x * 7919) ^ (spread.y * 6151)) / 61 % textureSize(picks, 0).y;
		ivec2 pick = ivec2(round(texelFetch(picks, ivec2(open, variant), 0).rg * 255.0));
		int side = textureSize(full_art, 0).y;
		ivec2 pixel = ivec2(fract(at) * float(side));
		if (pick.y > 0) {
			pixel.x = side - 1 - pixel.x;
		}
		pixel.x += pick.x * side;
		COLOR = open == 0 ? texelFetch(full_art, pixel, 0) : texelFetch(edge_art, pixel, 0);
	}
}
