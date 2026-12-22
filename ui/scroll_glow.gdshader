shader_type canvas_item;
// Ultimate's open scroll: the parchment is paler behind its words, fading out
// towards its edges, so the ink stands out.

uniform float strength = 0.45;    // how far the middle goes to pale_color
uniform vec4 pale_color : source_color = vec4(0.9, 0.8, 0.6, 1.0);
uniform vec2 reach = vec2(0.46, 0.5);    // from the middle to where it ends, as parts of the picture
uniform float whole = 0.2;    // the part of the reach that has the full strength

void fragment() {
	float away = length((UV - vec2(0.5)) / reach);
	COLOR.rgb = mix(COLOR.rgb, pale_color.rgb, (1.0 - smoothstep(whole, 1.0, away)) * strength);
}
