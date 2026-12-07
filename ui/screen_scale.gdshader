shader_type canvas_item;
// Draws the game's finished picture onto the window (see ScreenScaler). With
// prescale above 1 it is "sharp bilinear": as if the picture were first enlarged
// that many times with no smoothing, then smoothed down to the window. Each art
// pixel keeps a hard middle and only the seam between two is blended, so all
// pixels come out the same size. prescale 1 is plain smoothing.

uniform vec2 prescale = vec2(1.0);

void fragment() {
	vec2 size = 1.0 / TEXTURE_PIXEL_SIZE;
	vec2 texel = UV * size;
	vec2 offset = fract(texel) - 0.5;
	// How far from a pixel's middle its colour stays unmixed.
	vec2 flat_part = 0.5 - 0.5 / prescale;
	vec2 blend = (offset - clamp(offset, -flat_part, flat_part)) * prescale + 0.5;
	COLOR = texture(TEXTURE, (floor(texel) + blend) / size);
}
