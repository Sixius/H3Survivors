shader_type canvas_item;
// The Seer's map lying in the open spell book: its edges fade into the pages,
// its top and bottom dip in at the book's spine, and the fold down the middle
// is shaded.

// The picture's size as shown, in pixels.
uniform vec2 size = vec2(400.0, 304.0);
// How far in from each edge the fade reaches.
uniform float fade = 16.0;
// The dip at the spine, top and bottom: how deep, and how far to each side.
uniform float dip_depth = 12.0;
uniform float dip_width = 26.0;
// The fold's shade: how dark at the spine, and how far to each side.
uniform float fold_dark = 0.45;
uniform float fold_width = 18.0;

// The modulate alone: in fragment() COLOR already holds the texture too, and
// multiplying by it drew the land squared, far too dark.
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec4 color = texture(TEXTURE, UV);
	vec2 at = UV * size;
	float from_spine = abs(at.x - size.x / 2.0);
	float dip = dip_depth * (1.0 - smoothstep(0.0, dip_width, from_spine));
	float edge = min(min(at.x, size.x - at.x), min(at.y - dip, size.y - dip - at.y));
	float shade = 1.0 - fold_dark * (1.0 - smoothstep(0.0, fold_width, from_spine));
	COLOR = vec4(color.rgb * shade, color.a * smoothstep(0.0, fade, edge)) * tint;
}
