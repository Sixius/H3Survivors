shader_type canvas_item;
// A slanted band of light that sweeps across a text from left to right, then
// waits: the letters turn glint_color where it passes, their dark outline glows
// faintly. Set on a Label (BuildingCard's name strip).

uniform float width = 152.0;          // the text box's width, in pixels
uniform float band = 28.0;            // the band's width, in pixels
uniform float slant = 0.6;            // pixels the band leans per pixel down
uniform float sweep_seconds = 0.9;    // one pass across
uniform float cycle_seconds = 2.6;    // one pass and the wait after it
uniform vec4 glint_color : source_color = vec4(1.0, 0.8, 0.25, 1.0);
uniform float outline_glow = 0.75;    // how much of the glint the outline takes

varying vec2 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	float t = mod(TIME, cycle_seconds) / sweep_seconds;
	float center = mix(-band, width + band, t) + (local.y - 8.0) * slant;
	float light = 1.0 - smoothstep(0.0, band * 0.5, abs(local.x - center));
	float lit = dot(COLOR.rgb, vec3(0.299, 0.587, 0.114));
	// Bright letters take the glint whole; the dark outline only a glow.
	float share = mix(outline_glow, 1.0, smoothstep(0.2, 0.6, lit)) * light;
	COLOR.rgb = mix(COLOR.rgb, glint_color.rgb * 1.15, share);
}
