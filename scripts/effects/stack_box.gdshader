shader_type canvas_item;

// HoMM3's stack-size box: its grey inside takes the tint, its gold frame stays.
uniform vec4 tint : source_color = vec4(0.7, 0.45, 0.95, 1.0);

void fragment() {
	float grey = 1.0 - step(0.06, max(max(COLOR.r, COLOR.g), COLOR.b) - min(min(COLOR.r, COLOR.g), COLOR.b));
	COLOR.rgb = mix(COLOR.rgb, COLOR.rgb * tint.rgb, grey);
}
